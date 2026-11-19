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
procedure AddLPKCommands(const Filename, PackageName: string; Commands: TJSONArray);
procedure LPKRequires(const Filename: string; Names: TStrings);

implementation

uses zipper, XMLRead, DOM, DateUtils, StrUtils;

type
  TCappedFile = class(TFileStream)
  private
    FLimit, FWritten: int64;
  public
    constructor Create(const APath: string; Limit: int64);
    function Write(const Buffer; Count: longint): longint; override;
  end;

  TSafeExtractor = class
  public
    Root, Top: string;
    procedure CreateStream(Sender: TObject; var Stream: TStream; Item: TFullZipFileEntry);
    procedure DoneStream(Sender: TObject; var Stream: TStream; Item: TFullZipFileEntry);
    function RelativeName(Item: TFullZipFileEntry): string;
  end;

constructor TCappedFile.Create(const APath: string; Limit: int64);
begin
  inherited Create(APath, fmCreate);
  FLimit := Limit;
end;

function TCappedFile.Write(const Buffer; Count: longint): longint;
begin
  if (Count < 0) or (FWritten + Count > FLimit) then raise EPkgError.Create('Expanded ZIP size exceeds declared size');
  Result := inherited Write(Buffer, Count);
  Inc(FWritten, Result);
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
    Stream := TCappedFile.Create(Dest, Item.Size);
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
  Names, Keep: TStringList;
begin
  if DirectoryExists(Destination) then raise EPkgError.Create('Extraction folder already exists');
  CheckNoLinks(Destination);
  Z := TUnZipper.Create;
  Guard := TSafeExtractor.Create;
  Names := TStringList.Create;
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
    Names.CaseSensitive := False;
    Total := 0;
    for I := 0 to Z.Entries.Count - 1 do
    begin
      Rel := Guard.RelativeName(Z.Entries[I]);
      // A link in an archive (an app bundle, a shortcut to a license) is
      // never made here: a link could point anywhere.
      if Z.Entries[I].IsLink or ((Z.Entries[I].Attributes and $F000) = $A000) then Continue;
      Keep.Add(Z.Entries[I].ArchiveFileName);
      if Names.IndexOf(ExcludeTrailingPathDelimiter(Rel)) >= 0 then raise EPkgError.Create('Duplicate ZIP path: ' + Rel);
      Names.Add(ExcludeTrailingPathDelimiter(Rel));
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
begin
  SafeComponent(E.Name);
  if Length(E.Commit) < 12 then raise EPkgError.Create('Pinned commit must have at least 12 hex digits');
  for C in E.Commit do if not (C in ['a'..'f', 'A'..'F', '0'..'9']) then raise EPkgError.Create('Invalid pinned commit');
  Result := Root + '/' + E.Name + '/' + LowerCase(Copy(E.Commit, 1, 12));
end;

function TPackageStore.FetchEntry(E: TCatalogEntry): string;
var
  Temp, Stage, ETag: string;
  Stream: TFileStream;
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
    Data := ReadJSON(Result + '/' + ManifestName);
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
  Temp := GetTempFileName(ExtractFileDir(Result), '.download-');
  Stage := Temp + '.stage';
  try
    Log('Fetch ' + E.ZipURL);
    Stream := TFileStream.Create(Temp, fmCreate);
    try
      Status := Fetcher.Fetch(E.ZipURL, '', Stream, E.Size, ETag);
      if Status <> 200 then raise EPkgError.CreateFmt('Archive request failed: HTTP %d', [Status]);
      if Stream.Size <> E.Size then raise EPkgError.Create('Archive size mismatch for ' + E.Name);
    finally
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
      WriteJSON(Stage + '/' + ManifestName, O);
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
    if FindFirst(Root + '/*', faDirectory, Names) = 0 then
    try
      repeat
        if (Names.Name = '.') or (Names.Name = '..') or (Names.Attr and faDirectory = 0) then Continue;
        Base := Root + '/' + Names.Name;
        CheckNoLinks(Base);
        if FindFirst(Base + '/*', faDirectory, Versions) = 0 then
        try
          repeat
            if (Versions.Name = '.') or (Versions.Name = '..') or (Versions.Attr and faDirectory = 0) then Continue;
            Folder := Base + '/' + Versions.Name;
            CheckNoLinks(Folder);
            if FileExists(Folder + '/' + ManifestName) then Result.Add(Folder + '/' + ManifestName);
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
  Filename := EntryFolder(E) + '/' + ManifestName;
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
      Notes.Add('Unmapped search path in ' + Filename + ': ' + Raw);
      Exit;
    end;
    if (Pos(#10, P) > 0) or (Pos(#13, P) > 0) or (Pos('"', P) > 0) then raise EPkgError.Create('Invalid compiler search path');
    Resolved := AbsoluteFrom(P, ExtractFileDir(Filename));
    if not AnsiStartsStr(IncludeTrailingPathDelimiter(ExpandFileName(PackageRoot)), IncludeTrailingPathDelimiter(Resolved)) then
      raise EPkgError.Create('Compiler search path leaves package folder: ' + Raw);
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

{ The commands a package file tells Lazarus to run before and after it
  compiles the package: CompilerOptions/Other/ExecuteBefore and
  ExecuteAfter, each with a Command element holding a Value. }
procedure AddLPKCommands(const Filename, PackageName: string; Commands: TJSONArray);
var
  Doc: TXMLDocument;
  Other: TDOMNode;
  Command, Moment: string;
begin
  ReadXMLFile(Doc, Filename);
  try
    Other := Child(Doc.DocumentElement, 'Package/CompilerOptions/Other');
    for Moment in ['before', 'after'] do
    begin
      if Moment = 'before' then Command := Trim(XMLValue(Other, 'ExecuteBefore/Command'))
      else
        Command := Trim(XMLValue(Other, 'ExecuteAfter/Command'));
      if Command <> '' then Commands.Add(TJSONObject.Create(['package', PackageName, 'file', Filename, 'when', Moment, 'command', Command]));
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
          AddLPKPaths(ExtractFileDir(FilePath) + '/' + S, ExtractFileDir(FilePath), Lines, Notes);
        end;
      finally
        D.Free;
      end;
    end;
    for S in Notes do Log(S);
    WriteText(Root + '/fpc-units.cfg', Lines.Text);
    Log('Add this line to fpc.cfg:');
    Log('#INCLUDE ' + Root + '/fpc-units.cfg');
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
        if K.Linked and AnsiStartsStr(IncludeTrailingPathDelimiter(Folder), K.Filename) then Exit(True);
      end;
    finally
      Known.Free;
    end;
  end;
end;

end.
