{ PasPackageBroker
  Copyright (C) 2026 Tony Stone
  SPDX-License-Identifier: 0BSD (the text is in the file LICENSE) }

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
    // Where the entry was found, the compiler's target and the fpc.cfg it reads.
    Source, CompilerCPU, CompilerOS, CompilerConfig: string;
    // True once lazbuild and the compiler were asked for their versions.
    Asked: boolean;
    function Identity: string;
    function DefaultWidgetset: string;
    function ToJSON: TJSONObject;
    function Inventory(const PackagesRoot: string): TObjectList;
  end;

const
  SourceByHand = 'added by hand';
  SourceSaved = 'saved';
  SourceScan = 'scan folder';
  SourceFpcupdeluxe = 'fpcupdeluxe';
  SourceStandard = 'standard folder';
  SourceInstaller = 'installer';
  SourceLauncher = 'launcher';
  SourcePath = 'PATH';
  SourceConfig = 'config folder';
  SourceBuild = 'used by';

var
  // How long a found program may take to answer a version query.
  QueryTimeout: integer = 10000;

{ The builds and compilers on this computer.  Nothing found is run:
  versions come from files, or from an earlier answer that was kept.
  Only a build added by hand is asked. }
function DiscoverBuilds: TObjectList;
{ The build in a folder the user names.  It is asked for its versions. }
function ManualBuild(const Directory, Config: string): TBuild;
function CompilerBuild(const Filename: string): TBuild;
{ Runs the build's lazbuild and compiler for their versions and target,
  and keeps the answers for later.  For a build the user added or chose:
  it starts the programs the build's folders hold. }
procedure AskBuild(B: TBuild);
{ Version and target of a compiler from where it lies and from the
  version file of its sources.  '' for what cannot be told. }
procedure CompilerFromFiles(const Compiler: string; out Version, CPU, OS: string);
{ Drops the kept answers of programs that are gone.  Returns how many
  there were.  A dry run only counts them. }
function PruneAnswers(DryRun: boolean): integer;
function ConfigOf(const Executable, Arguments, Directory: string): string;
function DefaultLazarusConfig: string;
function CompilerConfigFile(const Compiler: string): string;
function ReadShortcut(const Filename: string; out Target, Arguments, WorkDir: string): boolean;
procedure AddBuildByHand(const Directory, Config, Name: string);
{ Adds the Lazarus build in the install folder an fpcupdeluxe.ini names,
  with the config_lazarus folder beside it.  Returns the name it was given. }
function AddFromFpcupdeluxe(const IniFile, Name: string): string;
function RemoveBuildByHand(const Name: string): boolean;
function LPKVersion(Node: TDOMNode): string;

implementation

uses IniFiles, XMLRead, StrUtils, {$ifdef unix}BaseUnix,{$endif} {$ifdef windows}Registry,{$endif} pcIndex, pcStrings;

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
    'compiler', Compiler, 'compiler_version', CompilerVersion, 'compiler_cpu', CompilerCPU, 'compiler_os', CompilerOS, 'compiler_config', CompilerConfig, 'source', Source]);
end;

function TBuild.DefaultWidgetset: string;
var
  Text, TargetOS: string;
  P, Q: integer;
begin
  TargetOS := LowerCase(CompilerOS);
  if TargetOS = '' then TargetOS := LowerCase({$I %FPCTARGETOS%});
  if AnsiStartsStr('win', TargetOS) then Exit('win32');
  if TargetOS = 'darwin' then Exit('cocoa');
  Result := 'gtk2';
  // Newer Lazarus sources name the widgetset used on other systems.
  if not FileExists(Directory + NativePath('/components/lazutils/lazversion.pas')) then Exit;
  Text := ReadText(Directory + NativePath('/components/lazutils/lazversion.pas'));
  P := Pos('{$IFNDEF WidgetSetDefined}', Text);
  if P = 0 then Exit;
  P := PosEx('lp', Text, P);
  if P = 0 then Exit;
  Q := P + 2;
  while (Q <= Length(Text)) and (Text[Q] in ['A'..'Z', 'a'..'z', '0'..'9']) do Inc(Q);
  if Q > P + 2 then Result := LowerCase(Copy(Text, P + 2, Q - P - 2));
end;

function DefaultLazarusConfig: string;
begin
  {$ifdef windows}
  Result := GetEnvironmentVariable('LOCALAPPDATA') + '\lazarus';
  {$else}
  Result := UserHome + '.lazarus';
  {$endif}
end;

function RealExecutable(const Filename: string): string;
  {$ifdef unix}
var
  S: string;
  I: integer;
  {$endif}
begin
  Result := Filename;
  {$ifdef unix}
  for I := 1 to 32 do
  begin
    S := fpReadLink(Result);
    if S = '' then Break;
    Result := AbsoluteFrom(S, ExtractFileDir(Result));
  end;
  {$endif}
end;

{ The config folder a lazarus.cfg beside the program or the launch
  arguments name.  False when neither names one. }
function NamedConfig(const Executable, Arguments, Directory: string; out Config: string): boolean;
var
  Lines, Args: TStringList;
  S, Cfg, Found: string;

  procedure Option(const Token, Base: string; Dequote: boolean);
  var
    Prefix, Folder: string;
  begin
    for Prefix in ['--pcp=', '--primary-config-path='] do
      if AnsiStartsText(Prefix, Token) then
      begin
        Folder := Copy(Token, Length(Prefix) + 1, MaxInt);
        if Dequote then Folder := AnsiDequotedStr(AnsiDequotedStr(Folder, ''''), '"');
        Found := AbsoluteFrom(Folder, Base);
      end;
  end;

begin
  Found := '';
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
  Config := Found;
  Result := Found <> '';
end;

function ConfigOf(const Executable, Arguments, Directory: string): string;
begin
  if not NamedConfig(Executable, Arguments, Directory, Result) then Result := DefaultLazarusConfig;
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

{ One short answer from a found program, run inside WorkDir with a time
  limit.  Only version and target queries go through here. }
function Query(const Exe, Option, WorkDir: string): string;
var
  Args: TStringList;
  Output: string;
begin
  Result := '';
  Args := TStringList.Create;
  try
    Args.Add(Option);
    try
      if RunCommand(Exe, Args, Output, WorkDir, QueryTimeout) = 0 then Result := Trim(Output);
    except
      on Exception do Result := '';
    end;
    if Pos(#10, Result) > 0 then Result := Trim(Copy(Result, 1, Pos(#10, Result) - 1));
    if (Length(Result) > 60) or HasControls(Result) then Result := '';
  finally
    Args.Free;
  end;
end;

{ The fpc.cfg a compiler reads, from the compiler's documented search
  order.  The current folder comes first in that order and is left out
  here.  '' when no file is found. }
function CompilerConfigFile(const Compiler: string): string;
var
  Text, Token, Folder: string;
  Tokens, Candidates: TStringList;
  Stream: TFileStream;
begin
  Result := '';
  if not FileExists(Compiler) then Exit;
  // A wrapper script can name its own file with @, as fpcupdeluxe writes it.
  Tokens := TStringList.Create;
  try
    try
      Text := '';
      Stream := TFileStream.Create(Compiler, fmOpenRead or fmShareDenyNone);
      try
        if Stream.Size <= 4096 then
        begin
          SetLength(Text, Stream.Size);
          if Stream.Size > 0 then Stream.ReadBuffer(Text[1], Stream.Size);
        end;
      finally
        Stream.Free;
      end;
      if AnsiStartsStr('#!', Text) and (Pos(' -n ', Text) > 0) then
      begin
        Tokens.Delimiter := ' ';
        Tokens.StrictDelimiter := True;
        Tokens.DelimitedText := StringReplace(StringReplace(Text, #10, ' ', [rfReplaceAll]), #13, ' ', [rfReplaceAll]);
        for Token in Tokens do
          if (Length(Token) > 1) and (Token[1] = '@') then Exit(AbsoluteFrom(Copy(Token, 2, MaxInt), ExtractFileDir(Compiler)));
      end;
    except
      on EStreamError do ;
    end;
  finally
    Tokens.Free;
  end;
  Candidates := TStringList.Create;
  try
    Folder := GetEnvironmentVariable('PPC_CONFIG_PATH');
    {$ifdef unix}
    Candidates.Add(UserHome + '.fpc.cfg');
    if Folder <> '' then Candidates.Add(IncludeTrailingPathDelimiter(Folder) + 'fpc.cfg')
    else
    begin
      Candidates.Add(ExpandFileName(ExtractFilePath(Compiler) + '../etc/fpc.cfg'));
      Candidates.Add(ExpandFileName(ExtractFilePath(RealExecutable(Compiler)) + '../etc/fpc.cfg'));
    end;
    Candidates.Add(SystemPath('/etc/fpc.cfg'));
  {$else}
    if Folder <> '' then Candidates.Add(IncludeTrailingPathDelimiter(Folder) + 'fpc.cfg');
    for Token in ['USERPROFILE', 'ALLUSERSPROFILE'] do
      if GetEnvironmentVariable(Token) <> '' then
        Candidates.Add(IncludeTrailingPathDelimiter(GetEnvironmentVariable(Token)) + 'fpc.cfg');
    Candidates.Add(ExtractFilePath(Compiler) + 'fpc.cfg');
  {$endif}
    for Token in Candidates do if FileExists(Token) then Exit(Token);
  finally
    Candidates.Free;
  end;
end;

{ Reads a Windows shortcut file without the shell: the program it starts,
  its arguments and its working folder. }
function ReadShortcut(const Filename: string; out Target, Arguments, WorkDir: string): boolean;
var
  Data: string;
  Flags, P, Start: cardinal;
  Unicode: boolean;

  function U16(At: cardinal): cardinal;
  begin
    if At + 2 > cardinal(Length(Data)) then Exit(0);
    Result := Ord(Data[At + 1]) or (Ord(Data[At + 2]) shl 8);
  end;

  function U32(At: cardinal): cardinal;
  begin
    Result := U16(At) or (U16(At + 2) shl 16);
  end;

  function Wide(At, Count: cardinal): string;
  var
    W: unicodestring;
    I: cardinal;
  begin
    W := '';
    I := 0;
    while (I < Count) and (U16(At + I * 2) <> 0) do
    begin
      W := W + widechar(U16(At + I * 2));
      Inc(I);
    end;
    Result := UTF8Encode(W);
  end;

  function Narrow(At: cardinal): string;
  begin
    Result := '';
    while (At < cardinal(Length(Data))) and (Data[At + 1] <> #0) do
    begin
      Result := Result + Data[At + 1];
      Inc(At);
    end;
  end;

  function Counted: string;
  var
    Count: cardinal;
  begin
    Count := U16(P);
    Inc(P, 2);
    if Unicode then
    begin
      Result := Wide(P, Count);
      Inc(P, Count * 2);
    end
    else
    begin
      Result := Copy(Data, P + 1, Count);
      Inc(P, Count);
    end;
  end;

begin
  Result := False;
  Target := '';
  Arguments := '';
  WorkDir := '';
  try
    Data := ReadText(Filename);
  except
    on Exception do Exit;
  end;
  if (Length(Data) < 76) or (Length(Data) > 1024 * 1024) or (U32(0) <> $4C) then Exit;
  Flags := U32($14);
  Unicode := Flags and $80 <> 0;
  P := $4C;
  if Flags and 1 <> 0 then P := P + 2 + U16(P);
  if Flags and 2 <> 0 then
  begin
    Start := P;
    if U32(Start) < 4 then Exit;
    if U32(Start + 8) and 1 <> 0 then
      if (U32(Start + 4) >= $24) and (U32(Start + $1C) <> 0) then Target := Wide(Start + U32(Start + $1C), 32768)
      else
        Target := Narrow(Start + U32(Start + $10));
    P := Start + U32(Start);
  end;
  if Flags and 4 <> 0 then Counted;
  if Flags and 8 <> 0 then Counted;
  if Flags and $10 <> 0 then WorkDir := Counted;
  if Flags and $20 <> 0 then Arguments := Counted;
  Result := Target <> '';
end;

function IsVersion(const S: string): boolean;
var
  C: char;
  Dots: integer;
begin
  Dots := 0;
  for C in S do
    if C = '.' then Inc(Dots)
    else if not (C in ['0'..'9']) then Exit(False);
  Result := (Dots >= 1) and (Dots <= 3) and (S[1] <> '.') and (S[Length(S)] <> '.');
end;

procedure CompilerFromFiles(const Compiler: string; out Version, CPU, OS: string);
var
  Dir, Name, Up, Text, Part, Found: string;
  I, P, Count: integer;
  Rec: TSearchRec;
begin
  Version := '';
  CPU := '';
  OS := '';
  Dir := ExtractFileDir(RealExecutable(ExpandFileName(Compiler)));
  // bin/x86_64-linux/fpc names its target in the folder.
  Name := ExtractFileName(Dir);
  P := RPos('-', Name);
  if (P > 1) and SameText(ExtractFileName(ExtractFileDir(Dir)), 'bin') then
  begin
    CPU := LowerCase(Copy(Name, 1, P - 1));
    OS := LowerCase(Copy(Name, P + 1, MaxInt));
  end;
  // The compiler binary names its processor: ppcx64, ppc386, ppca64.
  Name := LowerCase(ChangeFileExt(ExtractFileName(RealExecutable(ExpandFileName(Compiler))), ''));
  if (CPU = '') and (Copy(Name, 1, 3) = 'ppc') then
  begin
    Name := Copy(Name, Length(Name) - 2, 3);
    if Name = 'x64' then CPU := 'x86_64'
    else if Name = '386' then CPU := 'i386'
    else if Name = 'a64' then CPU := 'aarch64'
    else if Name = 'arm' then CPU := 'arm';
  end;
  // A folder above it named as a version: lib/fpc/3.2.2/ppcx64, FPC\3.2.2\bin\...
  Up := Dir;
  for I := 1 to 4 do
  begin
    if IsVersion(ExtractFileName(Up)) then
    begin
      Version := ExtractFileName(Up);
      Exit;
    end;
    Up := ExtractFileDir(Up);
  end;
  // bin/fpc or bin/<target>/fpc with one version folder under lib/fpc beside bin.
  Up := Dir;
  for I := 1 to 2 do
  begin
    Up := ExtractFileDir(Up);
    Count := 0;
    Found := '';
    if FindFirst(Up + PathDelim + 'lib' + PathDelim + 'fpc' + PathDelim + '*', faAnyFile, Rec) = 0 then
    try
      repeat
        if (Rec.Attr and faDirectory <> 0) and IsVersion(Rec.Name) then
        begin
          Inc(Count);
          Found := Rec.Name;
        end;
      until FindNext(Rec) <> 0;
    finally
      FindClose(Rec);
    end;
    if Count = 1 then
    begin
      Version := Found;
      Exit;
    end;
    // The compiler's sources beside it say which version they are.
    for Part in [Up + NativePath('/../fpcsrc/compiler/version.pas'), Up + NativePath('/fpcsrc/compiler/version.pas')] do
      if (Version = '') and FileExists(Part) then
      try
        Text := ReadText(Part);
        for Name in ['version_nr', 'release_nr', 'patch_nr'] do
        begin
          P := Pos(Name, Text);
          if P > 0 then P := PosEx('''', Text, P);
          if (P = 0) or (P + 2 > Length(Text)) or not (Text[P + 1] in ['0'..'9']) or (Text[P + 2] <> '''') then
          begin
            Version := '';
            Break;
          end;
          if Version <> '' then Version := Version + '.';
          Version := Version + Text[P + 1];
        end;
      except
        on Exception do Version := '';
      end;
    if Version <> '' then Exit;
  end;
end;

{ Answers found programs gave earlier, in one file in the cache folder.
  An answer holds while the program's size and time stay the same. }
function KeptFile: string;
begin
  Result := CacheRoot + PathDelim + 'answers.json';
end;

function ProgramStamp(const Filename: string): string;
var
  Rec: TSearchRec;
begin
  Result := '';
  if FindFirst(RealExecutable(Filename), faAnyFile, Rec) = 0 then
  begin
    Result := IntToStr(Rec.Size) + '/' + FormatDateTime('yyyymmddhhnnss', Rec.TimeStamp);
    FindClose(Rec);
  end;
end;

function Kept(const Filename, Member: string): string;
var
  Data: TJSONData;
  O: TJSONObject;
begin
  Result := '';
  if not FileExists(KeptFile) then Exit;
  try
    Data := ReadJSON(KeptFile);
    try
      if not (Data is TJSONObject) then Exit;
      O := TJSONObject(Data).Get(RealExecutable(Filename), TJSONObject(nil));
      if (O <> nil) and (O.Get('stamp', '') = ProgramStamp(Filename)) then Result := O.Get(Member, '');
      // What a program printed is shown later: keep it to plain text.
      if HasControls(Result) or (Length(Result) > 60) then Result := '';
    finally
      Data.Free;
    end;
  except
    on Exception do Result := '';
  end;
end;

procedure Keep(const Filename: string; const Pairs: array of string);
var
  Data: TJSONData;
  All, O: TJSONObject;
  I: integer;
begin
  LockState;
  try
    Data := nil;
    try
      if FileExists(KeptFile) then Data := ReadJSON(KeptFile);
    except
      on Exception do Data := nil;
    end;
    if not (Data is TJSONObject) then
    begin
      Data.Free;
      Data := TJSONObject.Create;
    end;
    All := TJSONObject(Data);
    try
      if All.Find(RealExecutable(Filename)) <> nil then All.Delete(RealExecutable(Filename));
      O := TJSONObject.Create(['stamp', ProgramStamp(Filename)]);
      All.Add(RealExecutable(Filename), O);
      I := 0;
      while I < High(Pairs) do
      begin
        O.Add(Pairs[I], Pairs[I + 1]);
        Inc(I, 2);
      end;
      WriteJSON(KeptFile, All);
    finally
      All.Free;
    end;
  finally
    UnlockState;
  end;
end;

function PruneAnswers(DryRun: boolean): integer;
var
  Data: TJSONData;
  All: TJSONObject;
  I: integer;
begin
  Result := 0;
  if not FileExists(KeptFile) then Exit;
  LockState;
  try
    try
      Data := ReadJSON(KeptFile);
    except
      on Exception do Exit;
    end;
    try
      if not (Data is TJSONObject) then Exit;
      All := TJSONObject(Data);
      for I := All.Count - 1 downto 0 do
        if not FileExists(All.Names[I]) then
        begin
          Inc(Result);
          if not DryRun then All.Delete(I);
        end;
      if (Result > 0) and not DryRun then WriteJSON(KeptFile, All);
    finally
      Data.Free;
    end;
  finally
    UnlockState;
  end;
end;

procedure BuildDetails(B: TBuild);
var
  Doc: TXMLDocument;
  Relative, S, Folder: string;
begin
  if B.Directory <> '' then
  begin
    B.Lazbuild := B.Directory + PathDelim + 'lazbuild' + ExeSuffix;
    for Relative in ['ide/packages/ideconfig/version.inc', 'ide/version.inc'] do
      if FileExists(B.Directory + PathDelim + NativePath(Relative)) then
      begin
        S := Trim(ReadText(B.Directory + PathDelim + NativePath(Relative)));
        if Pos('''', S) > 0 then
        begin
          S := Copy(S, Pos('''', S) + 1, MaxInt);
          B.Version := Copy(S, 1, Pos('''', S) - 1);
        end;
        if B.Version <> '' then Break;
      end;
    if (B.Version = '') and FileExists(B.Lazbuild) then B.Version := Kept(B.Lazbuild, 'version');
    if FileExists(B.Config + PathDelim + 'environmentoptions.xml') then
    try
      ReadXMLFile(Doc, B.Config + PathDelim + 'environmentoptions.xml');
      try
        B.Compiler := Trim(XMLValue(Doc.DocumentElement, 'EnvironmentOptions/CompilerFilename'));
        B.Compiler := StringReplace(B.Compiler, '$(LazarusDir)', B.Directory, [rfReplaceAll, rfIgnoreCase]);
        B.Compiler := StringReplace(B.Compiler, '$(FPC)', ExeSearch('fpc' + ExeSuffix, GetEnvironmentVariable('PATH')), [rfReplaceAll, rfIgnoreCase]);
        // The IDE looks for a bare name on PATH unless the Lazarus folder
        // holds it, and resolves any other relative name against that folder.
        if (B.Compiler <> '') and (Pos('$(', B.Compiler) = 0) then
          if (ExtractFilePath(B.Compiler) = '') and not FileExists(B.Directory + PathDelim + B.Compiler) then
            B.Compiler := ExeSearch(B.Compiler, GetEnvironmentVariable('PATH'))
          else
            B.Compiler := AbsoluteFrom(B.Compiler, B.Directory);
      finally
        Doc.Free;
      end;
    except
      on EXMLReadError do B.Compiler := '';
    end;
    if B.Compiler = '' then
    begin
      // fpcupdeluxe names the folder in lower case: x86_64-linux.
      Folder := ExtractFileDir(B.Directory) + NativePath('/fpc/bin/') + LowerCase({$I %FPCTARGETCPU%} + '-' + {$I %FPCTARGETOS%}) + PathDelim;
      if FileExists(Folder + 'fpc' + ExeSuffix) then B.Compiler := Folder + 'fpc' + ExeSuffix;
    end;
  end;
  if B.Compiler = '' then B.Compiler := ExeSearch('fpc' + ExeSuffix, GetEnvironmentVariable('PATH'));
  if (B.Compiler <> '') and (Pos('$(', B.Compiler) = 0) and FileExists(B.Compiler) then
  begin
    // An answer the compiler gave before counts for more than its folder names.
    B.CompilerVersion := Kept(B.Compiler, 'version');
    if B.CompilerVersion <> '' then
    begin
      B.CompilerCPU := Kept(B.Compiler, 'cpu');
      B.CompilerOS := Kept(B.Compiler, 'os');
    end
    else
      CompilerFromFiles(B.Compiler, B.CompilerVersion, B.CompilerCPU, B.CompilerOS);
    B.CompilerConfig := CompilerConfigFile(B.Compiler);
  end;
end;

procedure AskBuild(B: TBuild);
var
  Folder, Version: string;
begin
  if B.Asked then Exit;
  B.Asked := True;
  if (B.Directory <> '') and (B.Version = '') and FileExists(B.Lazbuild) then
  begin
    B.Version := Query(B.Lazbuild, '--version', B.Directory);
    if B.Version <> '' then Keep(B.Lazbuild, ['version', B.Version]);
  end;
  if (B.Compiler = '') or (Pos('$(', B.Compiler) > 0) or not FileExists(B.Compiler) then Exit;
  if Kept(B.Compiler, 'version') <> '' then Exit;
  Folder := ExtractFileDir(B.Compiler);
  Version := Query(B.Compiler, '-iV', Folder);
  if Version = '' then Exit;
  B.CompilerVersion := Version;
  B.CompilerCPU := Query(B.Compiler, '-iTP', Folder);
  B.CompilerOS := Query(B.Compiler, '-iTO', Folder);
  Keep(B.Compiler, ['version', B.CompilerVersion, 'cpu', B.CompilerCPU, 'os', B.CompilerOS]);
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
      Result.Config := ConfigOf(Result.Directory + PathDelim + 'lazarus' + ExeSuffix, '', Result.Directory);
    if not FileExists(Result.Directory + PathDelim + 'lazbuild' + ExeSuffix) then raise EPkgError.CreateFmt(rsNoLazbuildIn, [Directory]);
    BuildDetails(Result);
    AskBuild(Result);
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
    AskBuild(Result);
    Result.ID := 'fpc-' + Copy(HashText(Result.Compiler), 1, 8);
    Result.Name := 'FPC ' + Result.Compiler;
  except
    Result.Free;
    raise;
  end;
end;

procedure AddBuildByHand(const Directory, Config, Name: string);
var
  Settings: TJSONObject;
  List: TJSONArray;
  B: TBuild;
  I: integer;
  Entry: TJSONObject;
begin
  B := ManualBuild(Directory, Config);
  Settings := nil;
  LockState;
  try
    Settings := LoadSettings;
    if Name <> '' then B.Name := Name
    else
      B.Name := 'Lazarus ' + ExtractFileName(B.Directory);
    List := Settings.Get('builds', TJSONArray(nil));
    if List = nil then
    begin
      List := TJSONArray.Create;
      Settings.Add('builds', List);
    end;
    for I := List.Count - 1 downto 0 do
    begin
      Entry := List.Objects[I];
      if SameText(Entry.Get('name', ''), B.Name) or ((Entry.Get('lazarus', '') = B.Directory) and (Entry.Get('config', '') = B.Config)) then
        List.Delete(I);
    end;
    List.Add(TJSONObject.Create(['name', B.Name, 'lazarus', B.Directory, 'config', B.Config]));
    SaveSettings(Settings);
  finally
    UnlockState;
    Settings.Free;
    B.Free;
  end;
end;

function AddFromFpcupdeluxe(const IniFile, Name: string): string;
var
  Settings: TIniFile;
  Root: string;
begin
  if not FileExists(IniFile) then raise EPkgError.CreateFmt(rsNoSuchFile, [IniFile]);
  Settings := TIniFile.Create(IniFile);
  try
    Root := Trim(Settings.ReadString('General', 'InstallDirectory', ''));
  finally
    Settings.Free;
  end;
  if Root = '' then raise EPkgError.CreateFmt(rsNoInstallDirectoryIn, [IniFile]);
  Root := IncludeTrailingPathDelimiter(AbsoluteFrom(Root, ExtractFileDir(ExpandFileName(IniFile))));
  if not DirectoryExists(Root + 'lazarus') then raise EPkgError.CreateFmt(rsNoLazarusFolderIn, [ExcludeTrailingPathDelimiter(Root)]);
  Result := Name;
  if Result = '' then Result := 'Lazarus ' + ExtractFileName(ExcludeTrailingPathDelimiter(Root));
  // The compiler is the one that config folder names, else the fpc folder beside it.
  AddBuildByHand(Root + 'lazarus', Root + 'config_lazarus', Result);
end;

function RemoveBuildByHand(const Name: string): boolean;
var
  Settings: TJSONObject;
  List: TJSONArray;
  I: integer;
begin
  Result := False;
  Settings := nil;
  LockState;
  try
    Settings := LoadSettings;
    List := Settings.Get('builds', TJSONArray(nil));
    if List = nil then Exit;
    for I := List.Count - 1 downto 0 do
      if SameText(List.Objects[I].Get('name', ''), Name) then
      begin
        List.Delete(I);
        Result := True;
      end;
    if Result then SaveSettings(Settings);
  finally
    UnlockState;
    Settings.Free;
  end;
end;

type
  { Collects builds and compilers.  Each public method looks in one kind
    of place.  The first place that finds a build names its source. }
  TFinder = class
  private
    Found: TObjectList;
    Keys: TStringList;
    procedure Subfolders(const Parent, Mask: string; Names: TStrings);
    procedure AddFolder(const Folder, Arguments, WorkDir, GivenConfig, Name, ID, Source: string);
    procedure AddExecutable(const Filename, Arguments, WorkDir, Name, ID, Source: string);
    procedure AddCompiler(const Filename, Source: string);
    procedure AddInstall(const Root, Source: string);
    procedure AddEach(const Parent, Mask, Source: string);
    procedure AddPackaged(const Parent, Inner: string);
    procedure FpcupdeluxeSettings(const Folder: string);
    procedure FpcupdeluxeUnder(const Parent: string);
    procedure LaunchersIn(const Folder: string);
    procedure ShortcutsIn(const Folder: string);
    procedure ConfigFolder(const Config: string);
    procedure CompilersIn(const Parent: string);
  public
    constructor Create(List: TObjectList);
    destructor Destroy; override;
    procedure ByHand;
    procedure Saved;
    procedure ScanFolders;
    procedure Fpcupdeluxe;
    procedure StandardFolders;
    procedure Installer;
    procedure Launchers;
    procedure OnPath;
    procedure ConfigFolders;
    procedure Compilers;
  end;

constructor TFinder.Create(List: TObjectList);
begin
  inherited Create;
  Found := List;
  Keys := TStringList.Create;
end;

destructor TFinder.Destroy;
begin
  Keys.Free;
  inherited Destroy;
end;

{ Names of the folders in Parent that match Mask, sorted.  A folder that
  cannot be read gives none. }
procedure TFinder.Subfolders(const Parent, Mask: string; Names: TStrings);
var
  Rec: TSearchRec;
  Sorted: TStringList;
begin
  Sorted := TStringList.Create;
  try
    if FindFirst(IncludeTrailingPathDelimiter(Parent) + Mask, faAnyFile, Rec) = 0 then
    try
      repeat
        if (Rec.Attr and faDirectory <> 0) and (Rec.Name <> '.') and (Rec.Name <> '..') then Sorted.Add(Rec.Name);
      until FindNext(Rec) <> 0;
    finally
      FindClose(Rec);
    end;
    Sorted.Sort;
    Names.Assign(Sorted);
  finally
    Sorted.Free;
  end;
end;

{ Adds the Lazarus folder once per resolved folder and config folder.
  GivenConfig wins.  Otherwise lazarus.cfg or the launch arguments name
  the config folder, then a config_lazarus folder beside the build, then
  the default. }
procedure TFinder.AddFolder(const Folder, Arguments, WorkDir, GivenConfig, Name, ID, Source: string);
var
  Base, Config, Launch, Key: string;
  B: TBuild;
  I: integer;
begin
  if Folder = '' then Exit;
  Base := ExcludeTrailingPathDelimiter(ExpandFileName(Folder));
  if not (FileExists(Base + PathDelim + 'lazbuild' + ExeSuffix) or FileExists(Base + PathDelim + 'lazarus' + ExeSuffix)) then Exit;
  if WorkDir <> '' then Launch := WorkDir
  else
    Launch := Base;
  if GivenConfig <> '' then Config := ExcludeTrailingPathDelimiter(ExpandFileName(GivenConfig))
  else if not NamedConfig(Base + PathDelim + 'lazarus' + ExeSuffix, Arguments, Launch, Config) then
    if DirectoryExists(Base + PathDelim + 'config_lazarus') then Config := Base + PathDelim + 'config_lazarus'
    else if DirectoryExists(ExtractFileDir(Base) + PathDelim + 'config_lazarus') then Config := ExtractFileDir(Base) + PathDelim + 'config_lazarus'
    else
      Config := DefaultLazarusConfig;
  Key := RealPath(Base) + '|' + RealPath(Config);
  if Keys.IndexOf(Key) >= 0 then Exit;
  Keys.Add(Key);
  B := TBuild.Create;
  Found.Add(B);
  B.Directory := Base;
  B.Config := Config;
  B.Source := Source;
  B.Name := Name;
  B.ID := ID;
  if B.ID = '' then B.ID := ExtractFileName(Base) + '-' + Copy(HashText(Config), 1, 8);
  for I := 0 to Found.Count - 2 do
    if TBuild(Found[I]).ID = B.ID then
    begin
      B.ID := ExtractFileName(Base) + '-' + Copy(HashText(Key), 1, 8);
      Break;
    end;
  BuildDetails(B);
  // The user vouched for a build added by hand.  Nothing else found is run.
  if Source = SourceByHand then AskBuild(B);
  if B.Name = '' then
    if B.Version <> '' then B.Name := 'Lazarus ' + B.Version
    else
      B.Name := 'Lazarus ' + ExtractFileName(Base);
end;

procedure TFinder.AddExecutable(const Filename, Arguments, WorkDir, Name, ID, Source: string);
begin
  if (Filename = '') or not FileExists(Filename) then Exit;
  AddFolder(ExtractFileDir(RealExecutable(ExpandFileName(Filename))), Arguments, WorkDir, '', Name, ID, Source);
end;

procedure TFinder.AddCompiler(const Filename, Source: string);
var
  CompilerPath, Key: string;
  B: TBuild;
begin
  if (Filename = '') or not FileExists(Filename) then Exit;
  CompilerPath := RealExecutable(ExpandFileName(Filename));
  Key := 'fpc:' + RealPath(CompilerPath);
  if Keys.IndexOf(Key) >= 0 then Exit;
  Keys.Add(Key);
  B := TBuild.Create;
  Found.Add(B);
  B.Compiler := CompilerPath;
  B.Source := Source;
  B.ID := 'fpc-' + Copy(HashText(CompilerPath), 1, 8);
  B.Name := 'FPC ' + CompilerPath;
  BuildDetails(B);
end;

{ A folder that holds a Lazarus folder, is one, or holds a compiler. }
procedure TFinder.AddInstall(const Root, Source: string);
var
  R, Title, S: string;
  Names: TStringList;
begin
  R := IncludeTrailingPathDelimiter(Root);
  if not DirectoryExists(R) then Exit;
  Title := 'Lazarus ' + ExtractFileName(ExcludeTrailingPathDelimiter(Root));
  if DirectoryExists(R + 'lazarus') then AddFolder(R + 'lazarus', '', '', '', Title, '', Source)
  else
    AddExecutable(R + 'lazarus' + ExeSuffix, '', '', '', '', Source);
  AddFolder(R, '', '', '', '', '', Source);
  AddCompiler(R + 'fpc' + ExeSuffix, Source);
  AddCompiler(R + 'bin' + PathDelim + 'fpc' + ExeSuffix, Source);
  Names := TStringList.Create;
  try
    Subfolders(R + 'fpc' + PathDelim + 'bin', '*', Names);
    for S in Names do AddCompiler(R + 'fpc' + PathDelim + 'bin' + PathDelim + S + PathDelim + 'fpc' + ExeSuffix, Source);
  finally
    Names.Free;
  end;
end;

procedure TFinder.AddEach(const Parent, Mask, Source: string);
var
  Names: TStringList;
  S: string;
begin
  Names := TStringList.Create;
  try
    Subfolders(Parent, Mask, Names);
    for S in Names do AddInstall(IncludeTrailingPathDelimiter(Parent) + S, Source);
  finally
    Names.Free;
  end;
end;

{ Application stores keep each application in a folder of its own under
  Parent, with its files in Inner below that. }
procedure TFinder.AddPackaged(const Parent, Inner: string);
var
  Names: TStringList;
  S, Sub, Base: string;
begin
  Names := TStringList.Create;
  try
    Subfolders(Parent, '*', Names);
    for S in Names do if Pos('lazarus', LowerCase(S)) > 0 then
      begin
        Base := IncludeTrailingPathDelimiter(Parent) + S + PathDelim + Inner;
        AddInstall(Base, SourceStandard);
        for Sub in ['lib', 'share', 'usr/lib', 'usr/share'] do
        begin
          AddInstall(Base + PathDelim + Sub, SourceStandard);
          AddEach(Base + PathDelim + Sub + PathDelim + 'lazarus', '*', SourceStandard);
        end;
      end;
  finally
    Names.Free;
  end;
end;

{ Builds added with the builds add command. }
procedure TFinder.ByHand;
var
  Settings: TJSONObject;
  List: TJSONArray;
  I: integer;
begin
  Settings := LoadSettings;
  try
    List := Settings.Get('builds', TJSONArray(nil));
    if List = nil then Exit;
    for I := 0 to List.Count - 1 do
      if List[I] is TJSONObject then
        AddFolder(List.Objects[I].Get('lazarus', ''), '', '', List.Objects[I].Get('config', ''), List.Objects[I].Get('name', ''), '', SourceByHand);
  finally
    Settings.Free;
  end;
end;

function PickerSettings: string;
begin
  {$ifdef windows}
  Result := GetEnvironmentVariable('LOCALAPPDATA');
  {$else}
  Result := GetEnvironmentVariable('XDG_CONFIG_HOME');
  if Result = '' then Result := UserHome + '.config';
  {$endif}
  Result := Result + NativePath('/lazasspicker/settings.ini');
end;

{ Profiles saved by LazAssPicker. }
procedure TFinder.Saved;
var
  Settings: TIniFile;
  I: integer;
  Section: string;
begin
  Settings := TIniFile.Create(PickerSettings);
  try
    for I := 0 to Settings.ReadInteger('Settings', 'Count', 0) - 1 do
    begin
      Section := 'Build' + IntToStr(I);
      AddExecutable(Settings.ReadString(Section, 'Executable', ''), Settings.ReadString(Section, 'Arguments', ''),
        Settings.ReadString(Section, 'WorkingDirectory', ''), Settings.ReadString(Section, 'Name', 'Lazarus'),
        Settings.ReadString(Section, 'ID', ''), SourceSaved);
    end;
  finally
    Settings.Free;
  end;
end;

{ The install folder an fpcupdeluxe.ini in Folder names. }
procedure TFinder.FpcupdeluxeSettings(const Folder: string);
var
  Settings: TIniFile;
  InstallRoot: string;
begin
  if not FileExists(IncludeTrailingPathDelimiter(Folder) + 'fpcupdeluxe.ini') then Exit;
  Settings := TIniFile.Create(IncludeTrailingPathDelimiter(Folder) + 'fpcupdeluxe.ini');
  try
    InstallRoot := Settings.ReadString('General', 'InstallDirectory', '');
    if InstallRoot <> '' then AddInstall(AbsoluteFrom(InstallRoot, Folder), SourceFpcupdeluxe);
  finally
    Settings.Free;
  end;
end;

{ The scan folders saved by LazAssPicker: each folder, the folders in it, its fpcupdeluxe.ini and its launchers. }
procedure TFinder.ScanFolders;
var
  Settings: TIniFile;
  Roots: TStringList;
  S: string;
begin
  Roots := TStringList.Create;
  Settings := TIniFile.Create(PickerSettings);
  try
    Roots.CommaText := Settings.ReadString('Settings', 'ScanRoots', '');
    for S in Roots do if DirectoryExists(S) then
      begin
        AddInstall(ExpandFileName(S), SourceScan);
        FpcupdeluxeSettings(S);
        AddEach(S, '*', SourceScan);
        LaunchersIn(S);
      end;
  finally
    Settings.Free;
    Roots.Free;
  end;
end;

{ fpcupdeluxe folders in Parent, and an fpcupdeluxe.ini in Parent or one
  level below it. }
procedure TFinder.FpcupdeluxeUnder(const Parent: string);
var
  Names: TStringList;
  S: string;
begin
  if not DirectoryExists(Parent) then Exit;
  AddEach(Parent, 'fpcupdeluxe*', SourceFpcupdeluxe);
  FpcupdeluxeSettings(Parent);
  Names := TStringList.Create;
  try
    Subfolders(Parent, '*', Names);
    for S in Names do FpcupdeluxeSettings(IncludeTrailingPathDelimiter(Parent) + S);
  finally
    Names.Free;
  end;
end;

{$ifdef windows}
{ The system drive with its backslash.  A test names a folder of its own. }
function SystemDriveRoot: string;
begin
  Result := SystemPath('');
  if Result = '' then Result := GetEnvironmentVariable('SystemDrive');
  Result := IncludeTrailingPathDelimiter(Result);
end;

{$endif}

procedure TFinder.Fpcupdeluxe;
begin
  FpcupdeluxeUnder(UserHome);
  {$ifdef windows}
  FpcupdeluxeUnder(SystemDriveRoot);
  {$endif}
end;

{ The folders installers and distribution packages use. }
procedure TFinder.StandardFolders;
{$if not defined(windows) and not defined(darwin)}
var
  S: string;
{$endif}
begin
  {$ifdef windows}
  AddInstall(SystemDriveRoot + 'lazarus', SourceStandard);
  {$else}
  {$ifdef darwin}
  // Untested on macOS.
  AddInstall(SystemPath('/Applications/Lazarus'), SourceStandard);
  AddExecutable(SystemPath('/Applications/Lazarus.app/Contents/MacOS/lazarus'), '', '', '', '', SourceStandard);
  AddExecutable(SystemPath('/Applications/Lazarus/lazarus.app/Contents/MacOS/lazarus'), '', '', '', '', SourceStandard);
  {$else}
  for S in ['/usr/lib/lazarus', '/usr/share/lazarus', '/usr/lib64/lazarus'] do
  begin
    AddEach(SystemPath(S), '*', SourceStandard);
    AddInstall(SystemPath(S), SourceStandard);
  end;
  AddEach(SystemPath('/opt'), 'lazarus*', SourceStandard);
  AddPackaged(SystemPath('/var/lib/flatpak/app'), 'current/active/files');
  AddPackaged(UserHome + '.local/share/flatpak/app', 'current/active/files');
  AddPackaged(SystemPath('/snap'), 'current');
  {$endif}
  AddInstall(UserHome + 'lazarus', SourceStandard);
  {$endif}
end;

{ The uninstall entries the Lazarus installer for Windows writes: the
  main install and any secondary ones.  Untested on Windows. }
procedure TFinder.Installer;
{$ifdef windows}
const
  Uninstall = 'Software\Microsoft\Windows\CurrentVersion\Uninstall';
  Roots: array[0..1] of HKEY = (HKEY_LOCAL_MACHINE, HKEY_CURRENT_USER);
  Views: array[0..1] of longword = (KEY_WOW64_64KEY, KEY_WOW64_32KEY);
var
  Reg: TRegistry;
  Names: TStringList;
  Root: HKEY;
  View: longword;
  S, Folder: string;
begin
  // The registry cannot be pointed at a test's own tree.
  if SystemPath('') <> '' then Exit;
  Names := TStringList.Create;
  try
    for Root in Roots do
      for View in Views do
      begin
        Reg := TRegistry.Create(KEY_READ or View);
        try
          Reg.RootKey := Root;
          Names.Clear;
          if Reg.OpenKey(Uninstall, False) then
          begin
            Reg.GetKeyNames(Names);
            Reg.CloseKey;
          end;
          for S in Names do
            if SameText(S, 'lazarus_is1') or (AnsiStartsText('lazarus_sec_', S) and AnsiEndsText('_is1', S)) then
              if Reg.OpenKey(Uninstall + '\' + S, False) then
              begin
                Folder := '';
                if Reg.ValueExists('Inno Setup: App Path') then Folder := Reg.ReadString('Inno Setup: App Path');
                if (Folder = '') and Reg.ValueExists('InstallLocation') then Folder := Reg.ReadString('InstallLocation');
                Reg.CloseKey;
                AddFolder(AnsiDequotedStr(Folder, '"'), '', '', '', '', '', SourceInstaller);
              end;
        finally
          Reg.Free;
        end;
      end;
  finally
    Names.Free;
  end;
end;
{$else}
begin
end;
{$endif}

function IsLazarusProgram(const Filename: string): boolean;
var
  Name: string;
begin
  Name := ExtractFileName(Filename);
  Result := SameText(Name, 'lazarus' + ExeSuffix) or SameText(Name, 'startlazarus' + ExeSuffix) or AnsiStartsText('lazarus-', Name);
end;

{ Desktop launcher files in Folder that start Lazarus. }
procedure TFinder.LaunchersIn(const Folder: string);
var
  Rec: TSearchRec;
  Desktop: TIniFile;
  Tokens: TStringList;
  J: integer;
  Exe, Arguments: string;
begin
  if FindFirst(IncludeTrailingPathDelimiter(Folder) + '*.desktop', faAnyFile, Rec) <> 0 then Exit;
  Tokens := TStringList.Create;
  try
    repeat
      Desktop := TIniFile.Create(IncludeTrailingPathDelimiter(Folder) + Rec.Name);
    try
      if Desktop.ReadString('Desktop Entry', 'Type', '') <> 'Application' then Continue;
      if Desktop.ReadBool('Desktop Entry', 'Hidden', False) then Continue;
      Tokens.Clear;
      try
        SplitArguments(Desktop.ReadString('Desktop Entry', 'Exec', ''), Tokens);
      except
        on EPkgError do Continue;
      end;
      if Tokens.Count = 0 then Continue;
      Exe := Tokens[0];
      if not IsLazarusProgram(Exe) then Continue;
      if ExtractFilePath(Exe) = '' then Exe := ExeSearch(Exe, GetEnvironmentVariable('PATH'));
      Arguments := '';
      for J := 1 to Tokens.Count - 1 do if (Pos('%', Tokens[J]) = 0) then
          Arguments := Arguments + ' ' + AnsiQuotedStr(Tokens[J], '"');
      AddExecutable(Exe, Arguments, Desktop.ReadString('Desktop Entry', 'Path', ''),
        Desktop.ReadString('Desktop Entry', 'Name', 'Lazarus'), '', SourceLauncher);
    finally
      Desktop.Free;
    end;
    until FindNext(Rec) <> 0;
  finally
    FindClose(Rec);
    Tokens.Free;
  end;
end;

{ Windows shortcuts in Folder that start Lazarus. }
procedure TFinder.ShortcutsIn(const Folder: string);
var
  Rec: TSearchRec;
  Target, Arguments, WorkDir: string;
begin
  if FindFirst(IncludeTrailingPathDelimiter(Folder) + '*.lnk', faAnyFile, Rec) <> 0 then Exit;
  try
    repeat
      if ReadShortcut(IncludeTrailingPathDelimiter(Folder) + Rec.Name, Target, Arguments, WorkDir) and IsLazarusProgram(Target) then
        AddExecutable(Target, Arguments, WorkDir, ChangeFileExt(Rec.Name, ''), '', SourceLauncher);
    until FindNext(Rec) <> 0;
  finally
    FindClose(Rec);
  end;
end;

{ Launchers on the desktop and in the application menus. }
procedure TFinder.Launchers;
var
  S: string;
  Folders, Names: TStringList;
  Sub: string;
begin
  Folders := TStringList.Create;
  Names := TStringList.Create;
  try
    {$ifdef windows}
    // Start menu shortcuts are read from their files.  Untested on Windows.
    for S in ['APPDATA', 'ProgramData'] do
      if GetEnvironmentVariable(S) <> '' then
        Folders.Add(GetEnvironmentVariable(S) + '\Microsoft\Windows\Start Menu\Programs');
    Folders.Add(UserHome + 'Desktop');
    for S in Folders do
    begin
      ShortcutsIn(S);
      Subfolders(S, '*', Names);
      for Sub in Names do ShortcutsIn(IncludeTrailingPathDelimiter(S) + Sub);
    end;
    {$else}
    LaunchersIn(UserHome + 'Desktop');
    S := GetEnvironmentVariable('XDG_DATA_HOME');
    if S = '' then S := UserHome + '.local/share';
    LaunchersIn(S + PathDelim + 'applications');
    S := GetEnvironmentVariable('XDG_DATA_DIRS');
    if S = '' then S := SystemPath('/usr/local/share') + PathSeparator + SystemPath('/usr/share');
    Folders.StrictDelimiter := True;
    Folders.Delimiter := PathSeparator;
    Folders.DelimitedText := S;
    for Sub in Folders do LaunchersIn(Sub + PathDelim + 'applications');
    {$endif}
  finally
    Names.Free;
    Folders.Free;
  end;
end;

{ Lazarus programs in the folders of PATH. }
procedure TFinder.OnPath;
var
  Paths: TStringList;
  S, Name: string;
begin
  Paths := TStringList.Create;
  try
    Paths.StrictDelimiter := True;
    Paths.Delimiter := PathSeparator;
    Paths.DelimitedText := GetEnvironmentVariable('PATH');
    for S in Paths do if S <> '' then
        for Name in ['lazarus', 'startlazarus', 'lazarus-ide', 'lazbuild'] do
          AddExecutable(IncludeTrailingPathDelimiter(S) + Name + ExeSuffix, '', '', '', '', SourcePath);
  finally
    Paths.Free;
  end;
end;

{ The build a config folder's environmentoptions.xml names.  A relative
  Lazarus folder resolves against the config folder, as in the IDE. }
procedure TFinder.ConfigFolder(const Config: string);
var
  Doc: TXMLDocument;
  Folder: string;
begin
  if not FileExists(Config + PathDelim + 'environmentoptions.xml') then Exit;
  try
    ReadXMLFile(Doc, Config + PathDelim + 'environmentoptions.xml');
    try
      Folder := Trim(XMLValue(Doc.DocumentElement, 'EnvironmentOptions/LazarusDirectory'));
    finally
      Doc.Free;
    end;
  except
    on EXMLReadError do Exit;
  end;
  if (Folder = '') or (Pos('$(', Folder) > 0) then Exit;
  AddFolder(AbsoluteFrom(Folder, Config), '', '', Config, '', '', SourceConfig);
end;

{ Config folders in the usual places, each read for the build it names. }
procedure TFinder.ConfigFolders;
var
  Names: TStringList;
  S, Home: string;
begin
  Home := UserHome;
  Names := TStringList.Create;
  try
    ConfigFolder(DefaultLazarusConfig);
    Subfolders(Home, '.lazarus*', Names);
    for S in Names do ConfigFolder(Home + S);
    ConfigFolder(Home + 'config_lazarus');
    Subfolders(Home, '*', Names);
    for S in Names do ConfigFolder(Home + S + PathDelim + 'config_lazarus');
    {$ifdef darwin}
    // Untested on macOS.
    ConfigFolder(Home + 'Library/Application Support/lazarus');
    {$endif}
  finally
    Names.Free;
  end;
end;

{ Compilers under a lib/fpc folder: Parent/<version>/ppc*.  One that the
  fpc program beside that folder already stands for is left out. }
procedure TFinder.CompilersIn(const Parent: string);
var
  Versions: TStringList;
  Rec: TSearchRec;
  S, Folder, Driver: string;
begin
  Driver := 'fpc:' + RealPath(ExpandFileName(IncludeTrailingPathDelimiter(Parent) + '../../bin/fpc' + ExeSuffix));
  Versions := TStringList.Create;
  try
    Subfolders(Parent, '*', Versions);
    for S in Versions do
    begin
      Folder := IncludeTrailingPathDelimiter(Parent) + S + PathDelim;
      if FindFirst(Folder + 'ppc*', faAnyFile, Rec) = 0 then
      try
        repeat
          if (Rec.Attr and faDirectory = 0) and (Keys.IndexOf(Driver) < 0) then AddCompiler(Folder + Rec.Name, SourceStandard);
        until FindNext(Rec) <> 0;
      finally
        FindClose(Rec);
      end;
    end;
  finally
    Versions.Free;
  end;
end;

{ Compilers on their own: on PATH, in the usual folders, and the ones
  the found Lazarus builds use. }
procedure TFinder.Compilers;
var
  Paths, Names: TStringList;
  S, Home: string;
  I: integer;
begin
  Home := UserHome;
  Paths := TStringList.Create;
  Names := TStringList.Create;
  try
    Paths.StrictDelimiter := True;
    Paths.Delimiter := PathSeparator;
    Paths.DelimitedText := GetEnvironmentVariable('PATH');
    for S in Paths do if S <> '' then AddCompiler(IncludeTrailingPathDelimiter(S) + 'fpc' + ExeSuffix, SourcePath);
    {$ifdef unix}
    AddCompiler(SystemPath('/usr/bin/fpc'), SourceStandard);
    AddCompiler(SystemPath('/usr/local/bin/fpc'), SourceStandard);
    CompilersIn(SystemPath('/usr/lib/fpc'));
    CompilersIn(SystemPath('/usr/local/lib/fpc'));
    {$endif}
    Subfolders(Home, '.fpc*', Names);
    for S in Names do
    begin
      AddInstall(Home + S, SourceStandard);
      CompilersIn(Home + S + PathDelim + 'lib' + PathDelim + 'fpc');
    end;
    for I := 0 to Found.Count - 1 do
      if TBuild(Found[I]).Directory <> '' then AddCompiler(TBuild(Found[I]).Compiler, SourceBuild + ' ' + TBuild(Found[I]).ID);
  finally
    Names.Free;
    Paths.Free;
  end;
end;

function DiscoverBuilds: TObjectList;
var
  Finder: TFinder;
begin
  Result := TObjectList.Create(True);
  Finder := TFinder.Create(Result);
  try
    try
      Finder.ByHand;
      Finder.Saved;
      Finder.ScanFolders;
      Finder.Fpcupdeluxe;
      Finder.StandardFolders;
      Finder.Installer;
      Finder.Launchers;
      Finder.OnPath;
      Finder.ConfigFolders;
      Finder.Compilers;
    except
      Result.Free;
      raise;
    end;
  finally
    Finder.Free;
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
    J: integer;
  begin
    if not FileExists(Path) then Exit;
    // Lazarus can hold two global links to one package file (lazllms-1.lpl and lazllms-1.0.lpl).
    for J := 0 to Result.Count - 1 do
      if TKnownPackage(Result[J]).Shipped and SamePath(TKnownPackage(Result[J]).Filename, Path) then Exit;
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
    if FileExists(Config + PathDelim + 'packagefiles.xml') then
    begin
      ReadXMLFile(Doc, Config + PathDelim + 'packagefiles.xml');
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
    if FindFirst(Directory + NativePath('/packager/globallinks/*.lpl'), faAnyFile, SR) = 0 then
    try
      repeat
        S := Trim(ReadText(Directory + NativePath('/packager/globallinks/') + SR.Name));
        S := StringReplace(S, '$(LazarusDir)', Directory, [rfReplaceAll, rfIgnoreCase]);
        AddLPK(AbsoluteFrom(S, Directory), True);
      until FindNext(SR) <> 0;
    finally
      FindClose(SR);
    end;
    if FileExists(Config + PathDelim + 'miscellaneousoptions.xml') then
    begin
      ReadXMLFile(Doc, Config + PathDelim + 'miscellaneousoptions.xml');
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
    if FileExists(Config + PathDelim + 'staticpackages.inc') then
    begin
      IncText := ReadText(Config + PathDelim + 'staticpackages.inc');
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
      while (S <> '') and PathInside(PackagesRoot, S) do
      begin
        if FileExists(S + PathDelim + ManifestName) then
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
