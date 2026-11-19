unit pcStore;
{$mode objfpc}{$H+}
interface

uses Classes, SysUtils, Contnrs, fpjson, pcCommon, pcIndex, pcBuilds;

type
  TPackageStore = class
  public
    Root: string;
    Fetcher: TFetcher;
    OnLog: TLogEvent;
    constructor Create(const PackagesRoot: string; AFetcher: TFetcher);
    procedure Log(const S: string);
    function EntryFolder(E: TCatalogEntry): string;
    function FetchEntry(E: TCatalogEntry): string;
    function Manifests: TStringList;
    procedure RecordUse(E: TCatalogEntry; P: TCatalogPackage; Build: TBuild);
    procedure WriteCompilerConfig;
    function IsReferenced(const Folder: string; Builds: TObjectList): boolean;
  end;

procedure ExtractSafe(const ZipFile, Destination: string);
procedure AddLPKPaths(const Filename, PackageRoot: string; Lines, Notes: TStrings);
{ What the package file at Filename asks of a build, one object each in
  Items: kind is command (run before or after compiling), compiler (a
  compiler program of its own), conditionals (build macros, which can add
  any option) or options (custom compiler options).  The first three have
  consent set: they need the user's permission before a compile.  Raises
  for what is refused outright: control characters and, when Folder is
  given, a required package file or an output folder outside Folder and
  options that move tools or outputs. }
procedure AddLPKReview(const Filename, PackageName, Folder: string; Items: TJSONArray);
{ Every package file in Folder and below it, sorted. }
procedure FindPackageFiles(const Folder: string; Files: TStrings);
{ The package's own name in a package file, made printable. }
function LPKName(const Filename: string): string;
procedure LPKRequires(const Filename: string; Names: TStrings);

implementation

uses zipper, XMLRead, DOM, DateUtils, StrUtils;

type
  TSafeExtractor = class;

  TCappedFile = class(TFileStream)
  private
    FLimit, FWritten: int64;
    FOwner: TSafeExtractor;
  public
    constructor Create(const APath: string; Limit: int64; Owner: TSafeExtractor);
    function Write(const Buffer; Count: longint): longint; override;
  end;

  TSafeExtractor = class
  public
    Root, Top: string;
    // Bytes written for the whole archive so far.
    Written: int64;
    // Name and size of each entry as the central directory gives them.
    CentralNames: array of string;
    CentralSizes: array of int64;
    procedure CreateStream(Sender: TObject; var Stream: TStream; Item: TFullZipFileEntry);
    procedure DoneStream(Sender: TObject; var Stream: TStream; Item: TFullZipFileEntry);
    function RelativeName(Item: TFullZipFileEntry): string;
  end;

constructor TCappedFile.Create(const APath: string; Limit: int64; Owner: TSafeExtractor);
begin
  inherited Create(APath, fmCreate);
  FLimit := Limit;
  FOwner := Owner;
end;

function TCappedFile.Write(const Buffer; Count: longint): longint;
begin
  if (Count < 0) or (FWritten + Count > FLimit) then raise EPkgError.Create('Expanded ZIP size exceeds declared size');
  // One count for the whole archive, whatever each entry claims.
  if FOwner.Written + Count > ExpandedLimit then raise EPkgError.Create('Expanded ZIP exceeds size cap');
  Result := inherited Write(Buffer, Count);
  Inc(FWritten, Result);
  Inc(FOwner.Written, Result);
end;

function TSafeExtractor.RelativeName(Item: TFullZipFileEntry): string;
var
  Name: string;
  Mode: longword;
begin
  Name := Item.ArchiveFileName;
  SafeRelative(Name);
  Mode := Item.Attributes and $F000;
  // links are left out by the caller; devices and the like refuse the archive
  if not Item.IsLink and (Mode <> 0) and (Mode <> $8000) and (Mode <> $4000) and (Mode <> $A000) then
    raise EPkgError.Create('ZIP contains a special file: ' + Name);
  if Copy(Name, 1, Length(Top) + 1) <> Top + '/' then raise EPkgError.Create('ZIP must have a single top folder');
  Result := Copy(Name, Length(Top) + 2, MaxInt);
  SafeRelative(Result, True);
  if SameText(Result, ManifestName) then raise EPkgError.Create('ZIP contains reserved manifest name');
end;

procedure TSafeExtractor.CreateStream(Sender: TObject; var Stream: TStream; Item: TFullZipFileEntry);
var
  Rel, Dest: string;
begin
  // The entry's own header was just read: it has to say what the directory said.
  if (Item.Index < 0) or (Item.Index > High(CentralNames)) or (Item.ArchiveFileName <> CentralNames[Item.Index]) or (Item.Size <> CentralSizes[Item.Index]) then
    raise EPkgError.Create('ZIP entry differs from the central directory');
  Rel := RelativeName(Item);
  Dest := IncludeTrailingPathDelimiter(Root) + Rel;
  if (Rel = '') or Item.IsDirectory then
  begin
    if not ForceDirectories(Dest) then raise EPkgError.Create('Cannot create ' + Dest);
    Stream := TMemoryStream.Create;
  end
  else
  begin
    CheckNoLinks(Dest);
    if not ForceDirectories(ExtractFileDir(Dest)) then raise EPkgError.Create('Cannot create folder');
    Stream := TCappedFile.Create(Dest, Item.Size, Self);
  end;
end;

procedure TSafeExtractor.DoneStream(Sender: TObject; var Stream: TStream; Item: TFullZipFileEntry);
begin
  FreeAndNil(Stream);
end;

procedure ExtractSafe(const ZipFile, Destination: string);
var
  Z: TUnZipper;
  Guard: TSafeExtractor;
  I, Slash: integer;
  Total: int64;
  Name, Rel: string;
  Keep: TStringList;
  Names: TFPStringHashTable;
begin
  if DirectoryExists(Destination) then raise EPkgError.Create('Extraction folder already exists');
  CheckNoLinks(Destination);
  Z := TUnZipper.Create;
  Guard := TSafeExtractor.Create;
  Names := TFPStringHashTable.Create;
  Keep := TStringList.Create;
  try
    Z.FileName := ZipFile;
    Z.Examine;
    if (Z.Entries.Count = 0) or (Z.Entries.Count > 100000) then raise EPkgError.Create('Invalid ZIP entry count');
    Name := Z.Entries[0].ArchiveFileName;
    SafeRelative(Name);
    Slash := Pos('/', Name);
    if Slash < 2 then raise EPkgError.Create('ZIP has no top folder');
    Guard.Top := Copy(Name, 1, Slash - 1);
    Guard.Root := Destination;
    Total := 0;
    SetLength(Guard.CentralNames, Z.Entries.Count);
    SetLength(Guard.CentralSizes, Z.Entries.Count);
    for I := 0 to Z.Entries.Count - 1 do
    begin
      Guard.CentralNames[I] := Z.Entries[I].ArchiveFileName;
      Guard.CentralSizes[I] := Z.Entries[I].Size;
      Rel := Guard.RelativeName(Z.Entries[I]);
      // Two names that differ only in letter case are one file on Windows and macOS.
      if Names.Find(FoldCase(ExcludeTrailingPathDelimiter(Rel))) <> nil then raise EPkgError.Create('Duplicate ZIP path: ' + Printable(Rel));
      Names.Add(FoldCase(ExcludeTrailingPathDelimiter(Rel)), '');
      // A link in an archive (an app bundle, a shortcut to a license) is
      // never made here: a link could point anywhere.
      if Z.Entries[I].IsLink or ((Z.Entries[I].Attributes and $F000) = $A000) then Continue;
      Keep.Add(Z.Entries[I].ArchiveFileName);
      if (Z.Entries[I].Size < 0) or (Z.Entries[I].Size > ExpandedLimit - Total) then
        raise EPkgError.Create('Expanded ZIP exceeds size cap');
      Inc(Total, Z.Entries[I].Size);
    end;
    Z.OnCreateStream := @Guard.CreateStream;
    Z.OnDoneStream := @Guard.DoneStream;
    if not ForceDirectories(Destination) then raise EPkgError.Create('Cannot create extraction folder');
    try
      if Keep.Count > 0 then Z.UnZipFiles(Keep);
    except
      DeleteTree(Destination);
      raise;
    end;
  finally
    Keep.Free;
    Names.Free;
    Guard.Free;
    Z.Free;
  end;
end;

constructor TPackageStore.Create(const PackagesRoot: string; AFetcher: TFetcher);
begin
  inherited Create;
  Root := ExpandFileName(PackagesRoot);
  Fetcher := AFetcher;
end;

procedure TPackageStore.Log(const S: string);
begin
  if Assigned(OnLog) then OnLog(S);
end;

function TPackageStore.EntryFolder(E: TCatalogEntry): string;
var
  C: char;
  Name: string;
begin
  // The index reader makes the folder name.  An entry made elsewhere gets one here.
  Name := E.Folder;
  if Name = '' then Name := FolderName(E.Name, E.ID);
  SafeComponent(Name);
  if Length(E.Commit) < 12 then raise EPkgError.Create('Pinned commit must have at least 12 hex digits');
  for C in E.Commit do if not (C in ['a'..'f', 'A'..'F', '0'..'9']) then raise EPkgError.Create('Invalid pinned commit');
  Result := Root + PathDelim + Name + PathDelim + LowerCase(Copy(E.Commit, 1, 12));
end;

function TPackageStore.FetchEntry(E: TCatalogEntry): string;
var
  Temp, Stage, ETag: string;
  Stream: THandleStream;
  Status: integer;
  Data: TJSONData;
  O: TJSONObject;
  C: char;
begin
  Result := EntryFolder(E);
  CheckNoLinks(Result);
  if (E.Size <= 0) or (E.Size > ArchiveLimit) then raise EPkgError.Create('Invalid archive size');
  if Length(E.SHA256) <> 64 then raise EPkgError.Create('Invalid SHA-256');
  for C in LowerCase(E.SHA256) do if not (C in ['a'..'f', '0'..'9']) then raise EPkgError.Create('Invalid SHA-256');
  if DirectoryExists(Result) then
  begin
    Data := ReadJSON(Result + PathDelim + ManifestName);
    try
      if not (Data is TJSONObject) then raise EPkgError.Create('Invalid manifest');
      O := TJSONObject(Data);
      if (O.Get('site', '') <> E.Site) or (O.Get('key', '') <> E.Key) or (O.Get('commit', '') <> E.Commit) or not SameText(O.Get('sha256', ''), E.SHA256) then
        raise EPkgError.Create('Existing folder belongs to a different entry or archive: ' + Result);
    finally
      Data.Free;
    end;
    Exit;
  end;
  if not ForceDirectories(ExtractFileDir(Result)) then raise EPkgError.Create('Cannot create packages root');
  Stream := NewPrivateFile(ExtractFileDir(Result), '.download-', False, Temp);
  Stage := Temp + '.stage';
  try
    try
      Log('Fetch ' + E.ZipURL);
      Status := Fetcher.Fetch(E.ZipURL, '', Stream, E.Size, ETag);
      if Status <> 200 then raise EPkgError.CreateFmt('Archive request failed: HTTP %d', [Status]);
      if Stream.Size <> E.Size then raise EPkgError.Create('Archive size mismatch for ' + E.Name);
    finally
      FileClose(Stream.Handle);
      Stream.Free;
    end;
    if not SameText(HashFile(Temp), E.SHA256) then raise EPkgError.Create('SHA-256 mismatch for ' + E.Name);
    Log('Verify size and SHA-256, then unpack ' + Result);
    ExtractSafe(Temp, Stage);
    O := E.ToJSON;
    try
      O.Add('tag', E.Tag);
      O.Add('commit', E.Commit);
      O.Add('sha256', E.SHA256);
      O.Add('when', DateToISO8601(LocalTimeToUniversal(Now), True));
      O.Add('users', TJSONArray.Create);
      WriteJSON(Stage + PathDelim + ManifestName, O);
    finally
      O.Free;
    end;
    if not RenameFile(Stage, Result) then raise EPkgError.Create('Cannot publish package folder: ' + Result);
  finally
    if FileExists(Temp) then DeleteFile(Temp);
    if DirectoryExists(Stage) then DeleteTree(Stage);
  end;
end;

function TPackageStore.Manifests: TStringList;
var
  Names, Versions: TSearchRec;
  Base, Folder: string;
begin
  Result := TStringList.Create;
  try
    if FindFirst(Root + PathDelim + '*', faDirectory, Names) = 0 then
    try
      repeat
        if (Names.Name = '.') or (Names.Name = '..') or (Names.Attr and faDirectory = 0) then Continue;
        Base := Root + PathDelim + Names.Name;
        CheckNoLinks(Base);
        if FindFirst(Base + PathDelim + '*', faDirectory, Versions) = 0 then
        try
          repeat
            if (Versions.Name = '.') or (Versions.Name = '..') or (Versions.Attr and faDirectory = 0) then Continue;
            Folder := Base + PathDelim + Versions.Name;
            CheckNoLinks(Folder);
            if FileExists(Folder + PathDelim + ManifestName) then Result.Add(Folder + PathDelim + ManifestName);
          until FindNext(Versions) <> 0;
        finally
          FindClose(Versions);
        end;
      until FindNext(Names) <> 0;
    finally
      FindClose(Names);
    end;
    Result.Sort;
  except
    Result.Free;
    raise;
  end;
end;

procedure TPackageStore.RecordUse(E: TCatalogEntry; P: TCatalogPackage; Build: TBuild);
var
  Data: TJSONData;
  O, U: TJSONObject;
  Users: TJSONArray;
  I: integer;
  ID, Filename: string;
begin
  Filename := EntryFolder(E) + PathDelim + ManifestName;
  Data := ReadJSON(Filename);
  try
    O := TJSONObject(Data);
    Users := O.Arrays['users'];
    if Build = nil then ID := 'fpc'
    else
      ID := Build.Identity;
    for I := 0 to Users.Count - 1 do
    begin
      U := Users.Objects[I];
      if (U.Get('id', '') = ID) and SameText(U.Get('package', ''), P.Name) then Exit;
    end;
    U := TJSONObject.Create(['id', ID, 'package', P.Name, 'file', P.Path + '/' + P.Filename]);
    if Build <> nil then
    begin
      U.Add('directory', Build.Directory);
      U.Add('config', Build.Config);
    end;
    Users.Add(U);
    WriteJSON(Filename, O);
  finally
    Data.Free;
  end;
end;

procedure AddLPKPaths(const Filename, PackageRoot: string; Lines, Notes: TStrings);
var
  Doc: TXMLDocument;
  Paths: TDOMNode;
  Value, Item, Resolved, Prefix, Field: string;

  procedure AddPath(const Raw, Flag: string);
  var
    P: string;
  begin
    P := NativePath(Raw);
    P := StringReplace(P, '$(TargetCPU)', '$FPCCPU', [rfReplaceAll, rfIgnoreCase]);
    P := StringReplace(P, '$(TargetOS)', '$FPCOS', [rfReplaceAll, rfIgnoreCase]);
    if Pos('$(', P) > 0 then
    begin
      Notes.Add('Unmapped search path in ' + Filename + ': ' + Printable(Raw));
      Exit;
    end;
    if (Pos(#10, P) > 0) or (Pos(#13, P) > 0) or (Pos('"', P) > 0) then raise EPkgError.Create('Invalid compiler search path');
    Resolved := AbsoluteFrom(P, ExtractFileDir(Filename));
    if not PathInside(PackageRoot, Resolved) then raise EPkgError.Create('Compiler search path leaves package folder: ' + Printable(Raw));
    P := Flag + '"' + Resolved + '"';
    if Lines.IndexOf(P) < 0 then Lines.Add(P);
  end;

begin
  ReadXMLFile(Doc, Filename);
  try
    Paths := Child(Doc.DocumentElement, 'Package/CompilerOptions/SearchPaths');
    AddPath('.', '-Fu');
    AddPath('.', '-Fi');
    for Field in ['OtherUnitFiles', 'IncludeFiles'] do
    begin
      if Field = 'OtherUnitFiles' then Prefix := '-Fu'
      else
        Prefix := '-Fi';
      Value := XMLValue(Paths, Field);
      for Item in Value.Split(';') do if Trim(Item) <> '' then AddPath(Trim(Item), Prefix);
    end;
  finally
    Doc.Free;
  end;
end;

function LPKName(const Filename: string): string;
var
  Doc: TXMLDocument;
begin
  ReadXMLFile(Doc, Filename);
  try
    Result := Printable(XMLValue(Doc.DocumentElement, 'Package/Name'));
  finally
    Doc.Free;
  end;
end;

procedure FindPackageFiles(const Folder: string; Files: TStrings);
var
  Found: TStringList;

  procedure Walk(const Dir: string; Depth: integer);
  var
    Rec: TSearchRec;
    Path: string;
  begin
    if Depth > 40 then raise EPkgError.Create('Folders nested too deeply in ' + Folder);
    if FindFirst(IncludeTrailingPathDelimiter(Dir) + '*', faAnyFile, Rec) <> 0 then Exit;
    try
      repeat
        if (Rec.Name = '.') or (Rec.Name = '..') or (Rec.Attr and faSymLink <> 0) then Continue;
        Path := IncludeTrailingPathDelimiter(Dir) + Rec.Name;
        if Rec.Attr and faDirectory <> 0 then Walk(Path, Depth + 1)
        else if LowerCase(ExtractFileExt(Rec.Name)) = '.lpk' then Found.Add(Path);
      until FindNext(Rec) <> 0;
    finally
      FindClose(Rec);
    end;
  end;

begin
  Found := TStringList.Create;
  try
    Walk(Folder, 0);
    Found.Sort;
    Files.AddStrings(Found);
  finally
    Found.Free;
  end;
end;

{ Where a path in a package file leads, with the macros Lazarus fills in
  for the package's own folder and for the target.  '' when another macro
  is left, because that can lead anywhere. }
function PackagePath(const Raw, PackageDir: string): string;
var
  P, Macro: string;
begin
  P := NativePath(Raw);
  P := StringReplace(P, '$(PkgOutDir)', PackageDir + PathDelim + 'lib', [rfReplaceAll, rfIgnoreCase]);
  P := StringReplace(P, '$(PkgDir)', PackageDir, [rfReplaceAll, rfIgnoreCase]);
  for Macro in ['$(TargetCPU)', '$(TargetOS)', '$(FPCVer)', '$(LCLWidgetType)', '$(BuildMode)', '$(SrcOS)'] do
    P := StringReplace(P, Macro, 'x', [rfReplaceAll, rfIgnoreCase]);
  if (Pos('$', P) > 0) or (Pos('~', P) = 1) then Exit('');
  Result := AbsoluteFrom(P, PackageDir);
end;

{ Refuses the custom options that point the compiler at other tools or
  write its output outside Folder. }
procedure CheckOptions(const Options, PackageDir, Folder, Filename: string);
var
  Tokens: TStringList;
  T, Prefix, Target: string;

  procedure Refuse(const Why: string);
  begin
    raise EPkgError.Create('Refused: ' + Filename + ' has the compiler option ' + Printable(T) + ', which ' + Why + '.');
  end;

begin
  Tokens := TStringList.Create;
  try
    SplitArguments(Options, Tokens);
    for T in Tokens do
    begin
      if T = '' then Continue;
      if T[1] = '@' then Refuse('reads more options from a file');
      for Prefix in ['-FD', '-FC', '-FR', '-XP', '-e'] do
        if Copy(T, 1, Length(Prefix)) = Prefix then Refuse('names the folder or program of a tool the compiler runs');
      for Prefix in ['-o', '-Fe', '-FW'] do
        if Copy(T, 1, Length(Prefix)) = Prefix then Refuse('names a file the compiler writes');
      for Prefix in ['-FU', '-FE'] do
        if Copy(T, 1, Length(Prefix)) = Prefix then
        begin
          Target := PackagePath(Copy(T, 4, MaxInt), PackageDir);
          if (Target = '') or not PathInside(Folder, Target) then Refuse('writes compiled files outside the package folder');
        end;
    end;
  finally
    Tokens.Free;
  end;
end;

procedure AddLPKReview(const Filename, PackageName, Folder: string; Items: TJSONArray);
var
  Doc: TXMLDocument;
  Options, Other, Item: TDOMNode;
  Text, Moment, Target, Dir: string;

  procedure Add(const Kind, What, Value: string; Consent: boolean);
  begin
    if HasControls(Value) then
      raise EPkgError.Create('Refused: the ' + What + ' in ' + Filename + ' holds control characters: ' + Printable(Value));
    Items.Add(TJSONObject.Create(['kind', Kind, 'package', PackageName, 'file', Filename, 'what', What, 'text', Value, 'consent', Consent]));
  end;

begin
  Dir := ExtractFileDir(Filename);
  ReadXMLFile(Doc, Filename);
  try
    Options := Child(Doc.DocumentElement, 'Package/CompilerOptions');
    Other := Child(Options, 'Other');
    for Moment in ['before', 'after'] do
    begin
      if Moment = 'before' then Text := Trim(XMLValue(Other, 'ExecuteBefore/Command'))
      else
        Text := Trim(XMLValue(Other, 'ExecuteAfter/Command'));
      if Text <> '' then
      begin
        Add('command', 'build command run ' + Moment + ' compiling', Text, True);
        Items.Objects[Items.Count - 1].Add('when', Moment);
        Items.Objects[Items.Count - 1].Add('command', Text);
      end;
    end;
    // Lazarus runs this program in place of the compiler.
    Text := Trim(XMLValue(Other, 'CompilerPath'));
    if (Text <> '') and not SameText(Text, '$(CompPath)') then Add('compiler', 'compiler program', Text, True);
    // Build macros are a script that can add any option.
    Text := Trim(XMLValue(Options, 'Conditionals'));
    if Text <> '' then Add('conditionals', 'build macros', Text, True);
    Text := Trim(XMLValue(Other, 'CustomOptions'));
    if Text <> '' then
    begin
      if Folder <> '' then CheckOptions(Text, Dir, Folder, Filename);
      Add('options', 'compiler options', Text, False);
    end;
    Text := Trim(XMLValue(Options, 'SearchPaths/UnitOutputDirectory'));
    if (Text <> '') and (Folder <> '') then
    begin
      Target := PackagePath(Text, Dir);
      if (Target = '') or not PathInside(Folder, Target) then
        raise EPkgError.Create('Refused: ' + Filename + ' writes compiled files outside the package folder: ' + Printable(Text));
    end;
    // Lazarus opens the file a requirement names when it has no link for it.
    Item := Child(Doc.DocumentElement, 'Package/RequiredPkgs');
    if Item <> nil then Item := Item.FirstChild;
    while Item <> nil do
    begin
      Text := Trim(XMLValue(Item, 'DefaultFilename'));
      if (Text <> '') and (Folder <> '') then
      begin
        Target := PackagePath(Text, Dir);
        if (Target = '') or not PathInside(Folder, Target) then
          raise EPkgError.Create('Refused: ' + Filename + ' requires a package file outside its own folder: ' + Printable(Text));
      end;
      Item := Item.NextSibling;
    end;
  finally
    Doc.Free;
  end;
end;

{ The package names a package file requires. }
procedure LPKRequires(const Filename: string; Names: TStrings);
var
  Doc: TXMLDocument;
  Item: TDOMNode;
  Name: string;
begin
  ReadXMLFile(Doc, Filename);
  try
    Item := Child(Doc.DocumentElement, 'Package/RequiredPkgs');
    if Item <> nil then Item := Item.FirstChild;
    while Item <> nil do
    begin
      Name := XMLValue(Item, 'PackageName');
      if Name <> '' then Names.Add(Name);
      Item := Item.NextSibling;
    end;
  finally
    Doc.Free;
  end;
end;

procedure TPackageStore.WriteCompilerConfig;
var
  Files, Lines, Notes: TStringList;
  FilePath, S: string;
  D: TJSONData;
  O, U: TJSONObject;
  Users: TJSONArray;
  I: integer;
begin
  Files := Manifests;
  Lines := TStringList.Create;
  Notes := TStringList.Create;
  try
    for FilePath in Files do
    begin
      D := ReadJSON(FilePath);
      try
        O := TJSONObject(D);
        Users := O.Arrays['users'];
        for I := 0 to Users.Count - 1 do
        begin
          U := Users.Objects[I];
          if U.Get('id', '') <> 'fpc' then Continue;
          S := U.Get('file', '');
          while AnsiStartsStr('/', S) do Delete(S, 1, 1);
          SafeRelative(S);
          AddLPKPaths(ExtractFileDir(FilePath) + PathDelim + NativePath(S), ExtractFileDir(FilePath), Lines, Notes);
        end;
      finally
        D.Free;
      end;
    end;
    for S in Notes do Log(S);
    WriteText(Root + PathDelim + 'fpc-units.cfg', Lines.Text);
    Log('Add this line to fpc.cfg:');
    Log('#INCLUDE ' + Root + PathDelim + 'fpc-units.cfg');
  finally
    Notes.Free;
    Lines.Free;
    Files.Free;
  end;
end;

function TPackageStore.IsReferenced(const Folder: string; Builds: TObjectList): boolean;
var
  I, J: integer;
  Known: TObjectList;
  K: TKnownPackage;
begin
  Result := False;
  for I := 0 to Builds.Count - 1 do
  begin
    Known := TBuild(Builds[I]).Inventory(Root);
    try
      for J := 0 to Known.Count - 1 do
      begin
        K := TKnownPackage(Known[J]);
        if K.Linked and PathInside(Folder, K.Filename) then Exit(True);
      end;
    finally
      Known.Free;
    end;
  end;
end;

end.
