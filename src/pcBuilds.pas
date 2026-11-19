unit pcBuilds;
{$mode objfpc}{$H+}
interface

uses Classes, SysUtils, Contnrs, DOM, fpjson, pcCommon;

type
  TKnownPackage = class
  public
    Name, Version, Filename: string;
    Linked, Installed, Shipped, Managed: boolean;
    function ToJSON: TJSONObject;
  end;

  TBuild = class
  public
    ID, Name, Directory, Config, Lazbuild, Version, Compiler, CompilerVersion: string;
    function Identity: string;
    function ToJSON: TJSONObject;
    function Inventory(const PackagesRoot: string): TObjectList;
  end;

function DiscoverBuilds: TObjectList;
function ManualBuild(const Directory, Config: string): TBuild;
function CompilerBuild(const Filename: string): TBuild;
function ConfigOf(const Executable, Arguments, Directory: string): string;
function DefaultLazarusConfig: string;
function LPKVersion(Node: TDOMNode): string;

implementation

uses IniFiles, XMLRead, StrUtils, {$ifdef unix}BaseUnix,{$endif} pcIndex;

function TKnownPackage.ToJSON: TJSONObject;
begin
  Result := TJSONObject.Create(['name', Name, 'version', Version, 'file', Filename, 'linked', Linked, 'installed_ide', Installed, 'shipped', Shipped, 'managed', Managed]);
end;

function TBuild.Identity: string;
begin
  if Directory = '' then Result := 'fpc:' + Compiler
  else
    Result := Directory + '|' + Config;
end;

function TBuild.ToJSON: TJSONObject;
begin
  Result := TJSONObject.Create(['id', ID, 'name', Name, 'directory', Directory, 'config', Config, 'lazbuild', Lazbuild, 'version', Version,
    'compiler', Compiler, 'compiler_version', CompilerVersion]);
end;

function DefaultLazarusConfig: string;
begin
  {$ifdef windows}
Result := GetEnvironmentVariable('LOCALAPPDATA') + '/lazarus';
  {$else}
  Result := UserHome + '.lazarus';
  {$endif}
end;

function RealExecutable(const Filename: string): string;
  {$ifdef unix}
var S: string; I: integer;
  {$endif}
begin
  Result := Filename;
  {$ifdef unix}
  for I := 1 to 32 do begin
    S := fpReadLink(Result); if S = '' then Break;
    Result := AbsoluteFrom(S,ExtractFileDir(Result));
  end;
  {$endif}
end;

function ConfigOf(const Executable, Arguments, Directory: string): string;
var
  Lines, Args: TStringList;
  S, Folder, Cfg: string;

  function Option(const Token, Base: string; Dequote: boolean): boolean;
  var
    Prefix: string;
  begin
    Result := False;
    for Prefix in ['--pcp=', '--primary-config-path='] do
      if AnsiStartsText(Prefix, Token) then
      begin
        Folder := Copy(Token, Length(Prefix) + 1, MaxInt);
        if Dequote then Folder := AnsiDequotedStr(AnsiDequotedStr(Folder, ''''), '"');
        ConfigOf := AbsoluteFrom(Folder, Base);
        Exit(True);
      end;
  end;

begin
  Result := DefaultLazarusConfig;
  Lines := TStringList.Create;
  Args := TStringList.Create;
  try
    Cfg := ExtractFilePath(RealExecutable(Executable)) + 'lazarus.cfg';
    if FileExists(Cfg) then
    begin
      Lines.LoadFromFile(Cfg);
      for S in Lines do if (S <> '') and (S[1] = '-') then Option(Trim(S), ExtractFileDir(Cfg), True);
    end;
    SplitArguments(Arguments, Args);
    for S in Args do Option(S, Directory, False);
  finally
    Lines.Free;
    Args.Free;
  end;
end;

function LPKVersion(Node: TDOMNode): string;
var
  S: string;
begin
  Result := '';
  for S in ['Major', 'Minor', 'Release', 'Build'] do
  begin
    if Result <> '' then Result := Result + '.';
    Result := Result + Attr(Node, S, '0');
  end;
end;

procedure BuildDetails(B: TBuild);
var
  Doc: TXMLDocument;
  Args: TStringList;
  Output, Relative, S: string;
begin
  if B.Directory <> '' then
  begin
    B.Lazbuild := B.Directory + '/lazbuild' + ExeSuffix;
    for Relative in ['ide/packages/ideconfig/version.inc', 'ide/version.inc'] do
      if FileExists(B.Directory + '/' + Relative) then
      begin
        S := Trim(ReadText(B.Directory + '/' + Relative));
        if Pos('''', S) > 0 then
        begin
          S := Copy(S, Pos('''', S) + 1, MaxInt);
          B.Version := Copy(S, 1, Pos('''', S) - 1);
        end;
        if B.Version <> '' then Break;
      end;
    if (B.Version = '') and FileExists(B.Lazbuild) then
    begin
      Args := TStringList.Create;
      try
        Args.Add('--version');
        if RunCommand(B.Lazbuild, Args, Output) = 0 then B.Version := Trim(Output);
      finally
        Args.Free;
      end;
    end;
    if FileExists(B.Config + '/environmentoptions.xml') then
    begin
      ReadXMLFile(Doc, B.Config + '/environmentoptions.xml');
      try
        B.Compiler := XMLValue(Doc.DocumentElement, 'EnvironmentOptions/CompilerFilename');
        B.Compiler := StringReplace(B.Compiler, '$(LazarusDir)', B.Directory, [rfReplaceAll, rfIgnoreCase]);
        B.Compiler := StringReplace(B.Compiler, '$(FPC)', ExeSearch('fpc', GetEnvironmentVariable('PATH')), [rfReplaceAll, rfIgnoreCase]);
      finally
        Doc.Free;
      end;
    end;
    S := ExtractFileDir(B.Directory) + '/fpc/bin/' + {$I %FPCTARGETCPU%} + '-' + {$I %FPCTARGETOS%} + '/fpc' + ExeSuffix;
    if (B.Compiler = '') and FileExists(S) then B.Compiler := S;
  end;
  if B.Compiler = '' then B.Compiler := ExeSearch('fpc' + ExeSuffix, GetEnvironmentVariable('PATH'));
  if (B.Compiler <> '') and (Pos('$(', B.Compiler) = 0) then
  begin
    if ExtractFilePath(B.Compiler) = '' then B.Compiler := ExeSearch(B.Compiler, GetEnvironmentVariable('PATH'));
    Args := TStringList.Create;
    try
      Args.Add('-iV');
      if FileExists(B.Compiler) and (RunCommand(B.Compiler, Args, Output) = 0) then B.CompilerVersion := Trim(Output);
    finally
      Args.Free;
    end;
  end;
end;

function ManualBuild(const Directory, Config: string): TBuild;
begin
  Result := TBuild.Create;
  try
    Result.Directory := ExpandFileName(Directory);
    Result.Name := ExtractFileName(Result.Directory);
    Result.ID := Result.Name;
    if Config <> '' then Result.Config := ExpandFileName(Config)
    else
      Result.Config := ConfigOf(Result.Directory + '/lazarus' + ExeSuffix, '', Result.Directory);
    if not FileExists(Result.Directory + '/lazbuild' + ExeSuffix) then raise EPkgError.Create('No lazbuild in ' + Directory);
    BuildDetails(Result);
  except
    Result.Free;
    raise;
  end;
end;

function CompilerBuild(const Filename: string): TBuild;
begin
  Result := TBuild.Create;
  try
    Result.Compiler := Filename;
    BuildDetails(Result);
    Result.ID := 'fpc-' + Copy(HashText(Result.Compiler), 1, 8);
    Result.Name := 'FPC ' + Result.Compiler;
  except
    Result.Free;
    raise;
  end;
end;

function DiscoverBuilds: TObjectList;
var
  Settings, Desktop, ScanSettings: TIniFile;
  I, J: integer;
  Roots, Paths, Tokens: TStringList;
  S, Section, Exe, Config, Base, Launch, InstallRoot: string;
  SR: TSearchRec;

  procedure AddBuild(const Filename, Arguments, WorkDir, Name, ID: string);
  var
    N: integer;
    NewBuild: TBuild;
  begin
    if not FileExists(Filename) then Exit;
    Base := ExtractFileDir(RealExecutable(ExpandFileName(Filename)));
    if WorkDir <> '' then Launch := WorkDir
    else
      Launch := Base;
    Config := ConfigOf(Filename, Arguments, Launch);
    if (Arguments = '') and not FileExists(Base + '/lazarus.cfg') then
      if DirectoryExists(Base + '/config_lazarus') then Config := Base + '/config_lazarus'
      else if DirectoryExists(ExtractFileDir(Base) + '/config_lazarus') then Config := ExtractFileDir(Base) + '/config_lazarus';
    for N := 0 to Result.Count - 1 do
    begin
      NewBuild := TBuild(Result[N]);
      if (NewBuild.Directory = Base) and (NewBuild.Config = Config) then Exit;
    end;
    NewBuild := TBuild.Create;
    Result.Add(NewBuild);
    NewBuild.Directory := Base;
    NewBuild.Config := Config;
    NewBuild.Name := Name;
    NewBuild.ID := ID;
    if NewBuild.ID = '' then NewBuild.ID := ExtractFileName(Base) + '-' + Copy(HashText(Config), 1, 8);
    BuildDetails(NewBuild);
  end;

  procedure AddCompiler(const Filename: string);
  var
    N: integer;
    CompilerPath: string;
    NewBuild: TBuild;
  begin
    if not FileExists(Filename) then Exit;
    CompilerPath := RealExecutable(ExpandFileName(Filename));
    for N := 0 to Result.Count - 1 do
      if RealExecutable(TBuild(Result[N]).Compiler) = CompilerPath then Exit;
    NewBuild := TBuild.Create;
    Result.Add(NewBuild);
    NewBuild.Compiler := CompilerPath;
    NewBuild.ID := 'fpc-' + Copy(HashText(CompilerPath), 1, 8);
    NewBuild.Name := 'FPC ' + CompilerPath;
    BuildDetails(NewBuild);
  end;

  procedure AddInstall(const Root: string);
  var
    E: string;
  begin
    E := IncludeTrailingPathDelimiter(Root) + 'lazarus/lazarus' + ExeSuffix;
    if not FileExists(E) then E := IncludeTrailingPathDelimiter(Root) + 'lazarus' + ExeSuffix;
    AddBuild(E, '', '', 'Lazarus ' + ExtractFileName(ExcludeTrailingPathDelimiter(Root)), '');
    AddCompiler(IncludeTrailingPathDelimiter(Root) + 'fpc' + ExeSuffix);
    AddCompiler(IncludeTrailingPathDelimiter(Root) + 'bin/fpc' + ExeSuffix);
    AddCompiler(IncludeTrailingPathDelimiter(Root) + 'fpc/bin/' + {$I %FPCTARGETCPU%} + '-' + {$I %FPCTARGETOS%} + '/fpc' + ExeSuffix);
  end;

  procedure ScanLaunchers(const Root: string);
  var
    Rec: TSearchRec;
    J: integer;
    Command, Arguments: string;
  begin
    if FindFirst(IncludeTrailingPathDelimiter(Root) + '*.desktop', faAnyFile, Rec) <> 0 then Exit;
    try
      repeat
        Desktop := TIniFile.Create(IncludeTrailingPathDelimiter(Root) + Rec.Name);
      try
        if Desktop.ReadString('Desktop Entry', 'Type', '') <> 'Application' then Continue;
        if Desktop.ReadBool('Desktop Entry', 'Hidden', False) then Continue;
        Command := Desktop.ReadString('Desktop Entry', 'Exec', '');
        Tokens.Clear;
        SplitArguments(Command, Tokens);
        if Tokens.Count = 0 then Continue;
        Exe := Tokens[0];
        if not (SameText(ExtractFileName(Exe), 'lazarus' + ExeSuffix) or SameText(ExtractFileName(Exe), 'startlazarus' + ExeSuffix) or
          AnsiStartsText('lazarus-', ExtractFileName(Exe))) then Continue;
        if ExtractFilePath(Exe) = '' then Exe := ExeSearch(Exe, GetEnvironmentVariable('PATH'));
        Arguments := '';
        for J := 1 to Tokens.Count - 1 do if (Pos('%', Tokens[J]) = 0) then
            Arguments := Arguments + ' ' + AnsiQuotedStr(Tokens[J], '"');
        AddBuild(Exe, Arguments, Desktop.ReadString('Desktop Entry', 'Path', ''),
          Desktop.ReadString('Desktop Entry', 'Name', 'Lazarus'), '');
      finally
        Desktop.Free;
      end;
      until FindNext(Rec) <> 0;
    finally
      FindClose(Rec);
    end;
  end;

begin
  Result := TObjectList.Create(True);
  Roots := TStringList.Create;
  Paths := TStringList.Create;
  Tokens := TStringList.Create;
  {$ifdef windows}
S := GetEnvironmentVariable('LOCALAPPDATA');
  {$else}
  S := GetEnvironmentVariable('XDG_CONFIG_HOME');
  if S = '' then S := UserHome + '.config';
  {$endif}
  Settings := TIniFile.Create(S + '/lazasspicker/settings.ini');
  try
    try
      for I := 0 to Settings.ReadInteger('Settings', 'Count', 0) - 1 do
      begin
        Section := 'Build' + IntToStr(I);
        AddBuild(Settings.ReadString(Section, 'Executable', ''), Settings.ReadString(Section, 'Arguments', ''),
          Settings.ReadString(Section, 'WorkingDirectory', ''), Settings.ReadString(Section, 'Name', 'Lazarus'),
          Settings.ReadString(Section, 'ID', ''));
      end;
      Roots.CommaText := Settings.ReadString('Settings', 'ScanRoots', '');
      Roots.Add(ExtractFileDir(ExpandFileName(ParamStr(0))));
      Paths.StrictDelimiter := True;
      Paths.Delimiter := PathSeparator;
      Paths.DelimitedText := GetEnvironmentVariable('PATH');
      for S in Paths do
      begin
        AddInstall(S);
        AddCompiler(IncludeTrailingPathDelimiter(S) + 'fpc' + ExeSuffix);
      end;
      for S in Roots do if DirectoryExists(S) then
        begin
          AddInstall(ExpandFileName(S));
          ScanSettings := TIniFile.Create(IncludeTrailingPathDelimiter(S) + 'fpcupdeluxe.ini');
          try
            InstallRoot := ScanSettings.ReadString('General', 'InstallDirectory', '');
            if InstallRoot <> '' then AddInstall(AbsoluteFrom(InstallRoot, S));
          finally
            ScanSettings.Free;
          end;
          if FindFirst(IncludeTrailingPathDelimiter(S) + '*', faDirectory, SR) = 0 then
          try
            repeat
              if (SR.Attr and faDirectory <> 0) and (SR.Name <> '.') and (SR.Name <> '..') then
                AddInstall(IncludeTrailingPathDelimiter(S) + SR.Name);
            until FindNext(SR) <> 0;
          finally
            FindClose(SR);
          end;
          ScanLaunchers(S);
        end;
      ScanLaunchers(UserHome + 'Desktop');
      S := GetEnvironmentVariable('XDG_DATA_HOME');
      if S = '' then S := UserHome + '.local/share';
      ScanLaunchers(S + '/applications');
      S := GetEnvironmentVariable('XDG_DATA_DIRS');
      if S = '' then S := '/usr/local/share:/usr/share';
      Paths.Delimiter := PathSeparator;
      Paths.DelimitedText := S;
      for S in Paths do ScanLaunchers(S + '/applications');
      for I := Result.Count - 1 downto 0 do
        if TBuild(Result[I]).Directory = '' then
          for J := 0 to Result.Count - 1 do
            if (TBuild(Result[J]).Directory <> '') and (RealExecutable(TBuild(Result[J]).Compiler) = TBuild(Result[I]).Compiler) then
            begin
              Result.Delete(I);
              Break;
            end;
    except
      Result.Free;
      raise;
    end;
  finally
    Roots.Free;
    Paths.Free;
    Tokens.Free;
    Settings.Free;
  end;
end;

function TBuild.Inventory(const PackagesRoot: string): TObjectList;
var
  Doc: TXMLDocument;
  N, Item, Pkg: TDOMNode;
  SR: TSearchRec;
  K: TKnownPackage;
  S, Filename, NameText, IncText: string;
  I: integer;

  procedure AddLPK(const Path: string; Shipped: boolean);
  var
    D: TXMLDocument;
    P: TDOMNode;
    Known: TKnownPackage;
  begin
    if not FileExists(Path) then Exit;
    ReadXMLFile(D, Path);
    try
      P := Child(D.DocumentElement, 'Package');
      if P = nil then Exit;
      Known := TKnownPackage.Create;
      Result.Add(Known);
      Known.Name := XMLValue(P, 'Name');
      Known.Version := LPKVersion(Child(P, 'Version'));
      Known.Filename := Path;
      Known.Shipped := Shipped;
    finally
      D.Free;
    end;
  end;

  procedure MarkInstalled(const Name: string);
  var
    J: integer;
    Found: boolean;
  begin
    Found := False;
    for J := 0 to Result.Count - 1 do if SameText(TKnownPackage(Result[J]).Name, Name) then
      begin
        TKnownPackage(Result[J]).Installed := True;
        Found := True;
      end;
    if not Found and (Name <> '') then
    begin
      K := TKnownPackage.Create;
      K.Name := Name;
      K.Installed := True;
      Result.Add(K);
    end;
  end;

begin
  Result := TObjectList.Create(True);
  try
    if Directory = '' then
    begin
      // FCL and RTL ship with the compiler and have no catalog package version.
      for S in ['FCL', 'RTL'] do
      begin
        K := TKnownPackage.Create;
        K.Name := S;
        K.Version := CompilerVersion;
        K.Shipped := True;
        K.Filename := Compiler;
        Result.Add(K);
      end;
      Exit;
    end;
    if FileExists(Config + '/packagefiles.xml') then
    begin
      ReadXMLFile(Doc, Config + '/packagefiles.xml');
      try
        N := Child(Doc.DocumentElement, 'UserPkgLinks');
        if N <> nil then
        begin
          Item := N.FirstChild;
          while Item <> nil do
          begin
            NameText := XMLValue(Item, 'Name');
            Filename := XMLValue(Item, 'Filename');
            if NameText <> '' then
            begin
              K := TKnownPackage.Create;
              Result.Add(K);
              K.Name := NameText;
              K.Version := LPKVersion(Child(Item, 'Version'));
              K.Linked := True;
              Filename := StringReplace(Filename, '$(LazarusDir)', Directory, [rfReplaceAll, rfIgnoreCase]);
              K.Filename := AbsoluteFrom(Filename, Directory);
            end;
            Item := Item.NextSibling;
          end;
        end;
      finally
        Doc.Free;
      end;
    end;
    if FindFirst(Directory + '/packager/globallinks/*.lpl', faAnyFile, SR) = 0 then
    try
      repeat
        S := Trim(ReadText(Directory + '/packager/globallinks/' + SR.Name));
        S := StringReplace(S, '$(LazarusDir)', Directory, [rfReplaceAll, rfIgnoreCase]);
        AddLPK(AbsoluteFrom(S, Directory), True);
      until FindNext(SR) <> 0;
    finally
      FindClose(SR);
    end;
    if FileExists(Config + '/miscellaneousoptions.xml') then
    begin
      ReadXMLFile(Doc, Config + '/miscellaneousoptions.xml');
      try
        Pkg := Child(Doc.DocumentElement, 'MiscellaneousOptions/BuildLazarusOptions/StaticAutoInstallPackages');
        if Pkg <> nil then
        begin
          Item := Pkg.FirstChild;
          while Item <> nil do
          begin
            NameText := Attr(Item, 'Value');
            if NameText <> '' then MarkInstalled(NameText);
            Item := Item.NextSibling;
          end;
        end;
      finally
        Doc.Free;
      end;
    end;
    if FileExists(Config + '/staticpackages.inc') then
    begin
      IncText := ReadText(Config + '/staticpackages.inc');
      for S in IncText.Split([#10, #13]) do
      begin
        NameText := Trim(S);
        I := Pos('//', NameText);
        if I > 0 then NameText := Trim(Copy(NameText, 1, I - 1));
        if (NameText <> '') and (NameText[Length(NameText)] = ',') then
        begin
          Delete(NameText, Length(NameText), 1);
          MarkInstalled(Trim(NameText));
        end;
        I := Pos('RegisterPackage(''', S);
        if I > 0 then
        begin
          NameText := Copy(S, I + 17, MaxInt);
          I := Pos('''', NameText);
          if I > 0 then MarkInstalled(Copy(NameText, 1, I - 1));
        end;
      end;
    end;
    for I := 0 to Result.Count - 1 do
    begin
      K := TKnownPackage(Result[I]);
      // A path alone does not establish ownership.
      S := ExtractFileDir(K.Filename);
      while AnsiStartsStr(IncludeTrailingPathDelimiter(ExpandFileName(PackagesRoot)), IncludeTrailingPathDelimiter(S)) do
      begin
        if FileExists(S + '/' + ManifestName) then
        begin
          K.Managed := True;
          Break;
        end;
        if S = ExtractFileDir(S) then Break;
        S := ExtractFileDir(S);
      end;
    end;
  except
    Result.Free;
    raise;
  end;
end;

end.
