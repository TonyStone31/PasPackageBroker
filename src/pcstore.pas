{ PasPackageBroker
  Copyright (C) 2026 Tony Stone
  SPDX-License-Identifier: 0BSD (the text is in the file LICENSE) }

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
    // When set, lines go here with their kind instead of to OnLog.
    OnLogKind: TLogKindEvent;
    constructor Create(const PackagesRoot: string; AFetcher: TFetcher);
    procedure Log(const S: string);
    procedure LogAs(Kind: TLogKind; const S: string);
    function EntryFolder(E: TCatalogEntry): string;
    function FetchEntry(E: TCatalogEntry): string;
    { Brings in a package that is in no catalog, from a zip address, a zip
      file or a folder, with every archive rule.  Fills E with the folder,
      the SHA-256 (also used where a commit is needed), the size and the
      package files found.  Name is the entry's name, '' for the source's own. }
    function FetchUnlisted(const Source, Name: string; E: TCatalogEntry): string;
    function Manifests: TStringList;
    // Records that a build, or compiler-only use for nil, uses a package.  False when that was recorded already.
    function RecordUse(E: TCatalogEntry; P: TCatalogPackage; Build: TBuild): boolean;
    // Whether the release of E on disk records a use by UserID (a build's identity, or fpc).
    function UsedBy(E: TCatalogEntry; const UserID: string): boolean;
    procedure WriteCompilerConfig;
    function IsReferenced(const Folder: string; Builds: TObjectList): boolean;
  end;

{ Unpacks an archive with every check.  The archive needs one top folder,
  which is left out.  AnyLayout also takes an archive without one. }
procedure ExtractSafe(const ZipFile, Destination: string; AnyLayout: boolean = False);
{ Unpacks an archive whose SHA-256 is Expected, or any when Expected is
  empty, and returns the SHA-256.  Nothing is unpacked before the sum is
  right.  A file an antivirus takes away while or right after it is
  written stops it, with nothing kept, and is said in plain words; What
  names the package and its release. }
function UnpackChecked(const ZipFile, Destination: string; AnyLayout: boolean; const What, Expected: string): string;
{ Copies a folder with the rules for archives: no links, safe names, the
  size limit.  Version control folders are left out. }
procedure CopyTreeSafe(const Source, Destination: string);
{ One SHA-256 for a folder: the names and contents of all its files. }
function HashTree(const Folder: string): string;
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
{ The package files a package file's requirements name with a
  DefaultFilename, as full paths.  Lazarus opens such a file when it has
  no link for the requirement.  A path with a macro that cannot be filled
  in is left out. }
procedure LPKDefaultFiles(const Filename: string; Files: TStrings);

implementation

uses zipper, XMLRead, DOM, DateUtils, StrUtils;

const
  // The most entries an archive may have.
  ZipEntryLimit = 100000;
  // How long a file another program holds open is waited for, in ms.
  SharingWait = 5000;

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
    // The archive has no single top folder to leave out.
    NoTop: boolean;
    // Bytes written for the whole archive so far.
    Written: int64;
    // Name and size of each entry as the central directory gives them.
    CentralNames: array of string;
    CentralSizes: array of int64;
    // Each file written, with its size in the object slot.
    Files: TStringList;
    procedure CreateStream(Sender: TObject; var Stream: TStream; Item: TFullZipFileEntry);
    procedure DoneStream(Sender: TObject; var Stream: TStream; Item: TFullZipFileEntry);
    function RelativeName(Item: TFullZipFileEntry): string;
    procedure Vanished(const Rel: string);
    procedure CheckWritten;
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
  if NoTop then Result := Name
  else
  begin
    if Copy(Name, 1, Length(Top) + 1) <> Top + '/' then raise EPkgError.Create('ZIP must have a single top folder');
    Result := Copy(Name, Length(Top) + 2, MaxInt);
  end;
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
    try
      Stream := TCappedFile.Create(Dest, Item.Size, Self);
    except
      on EStreamError do
        if AntivirusError(GetLastOSError) then Vanished(Rel)
        else
          raise;
    end;
    Files.AddObject(Rel, TObject(PtrInt(Item.Size)));
  end;
end;

procedure TSafeExtractor.DoneStream(Sender: TObject; var Stream: TStream; Item: TFullZipFileEntry);
begin
  try
    FreeAndNil(Stream);
  except
    on EStreamError do
      if AntivirusError(GetLastOSError) then Vanished(RelativeName(Item))
      else
        raise;
  end;
end;

procedure TSafeExtractor.Vanished(const Rel: string);
var
  X: EVanished;
begin
  X := EVanished.Create('A file was taken away while it was written: ' + Rel);
  X.Path := Rel;
  raise X;
end;

{ Every file written can still be opened and has its size.  An antivirus
  can take one away, or refuse to open it, a moment after it was closed.
  Only the errors that say so are called that; another program that holds
  a file for a moment is waited for. }
procedure TSafeExtractor.CheckWritten;
var
  I, Code: integer;
  H: THandle;
  Size: int64;
  Path: string;
  Started: QWord;
begin
  {$ifdef windows}
  if Files.Count > 0 then Sleep(300);
  {$endif}
  for I := 0 to Files.Count - 1 do
  begin
    Path := IncludeTrailingPathDelimiter(Root) + Files[I];
    Started := GetTickCount64;
    repeat
      // Opening a file is what makes a scanner look at it again.
      H := FileOpen(Path, fmOpenRead or fmShareDenyNone);
      Code := 0;
      if H = feInvalidHandle then Code := GetLastOSError;
      // ERROR_SHARING_VIOLATION and ERROR_LOCK_VIOLATION: a scanner or an indexer has it open.
      if (H <> feInvalidHandle) or not (Code in [32, 33]) or (GetTickCount64 - Started > SharingWait) then Break;
      Sleep(100);
    until False;
    if H = feInvalidHandle then
    begin
      if AntivirusError(Code) then Vanished(Files[I]);
      if not FileExists(Path) then
        raise EPkgError.Create('A file was gone right after it was unpacked: ' + Printable(Files[I]) + '. An antivirus may have removed it.');
      raise EPkgError.Create('A file cannot be opened right after it was unpacked: ' + Printable(Files[I]) + ': ' + SysErrorMessage(Code));
    end;
    try
      Size := FileSeek(H, int64(0), fsFromEnd);
    finally
      FileClose(H);
    end;
    if Size < 0 then raise EPkgError.Create('The size of an unpacked file cannot be read: ' + Printable(Files[I]));
    if Size <> int64(PtrInt(Files.Objects[I])) then
      raise EPkgError.Create('An unpacked file has ' + IntToStr(Size) + ' bytes where the archive says ' + IntToStr(int64(PtrInt(Files.Objects[I]))) +
        ': ' + Printable(Files[I]) + '. The archive may be damaged, or another program changed the file.');
  end;
end;

{ The number of entries the end of the central directory declares, or -1
  when it has none.  The ZIP64 count is taken when there is one, as
  TUnZipper does. }
type
  TZipCounter = class(TUnZipper)
  public
    function Declared: int64;
  end;

function TZipCounter.Declared: int64;
var
  EndHdr: End_of_Central_Dir_Type;
  EndZip64Hdr: Zip64_End_of_Central_Dir_type;
  EndPos, Zip64Pos: int64;
begin
  OpenInput;
  try
    FindEndHeaders(EndHdr, EndPos, EndZip64Hdr, Zip64Pos);
  finally
    CloseInput;
  end;
  if EndPos = 0 then Exit(-1);
  Result := EndHdr.Total_Entries;
  if EndHdr.Entries_This_Disk > Result then Result := EndHdr.Entries_This_Disk;
  if (Zip64Pos > 0) and (EndZip64Hdr.Entries_This_Disk > 0) then
  begin
    if EndZip64Hdr.Entries_This_Disk > QWord(High(int64)) then Exit(High(int64));
    Result := EndZip64Hdr.Entries_This_Disk;
    if EndZip64Hdr.Total_Entries > QWord(High(int64)) then Exit(High(int64));
    if int64(EndZip64Hdr.Total_Entries) > Result then Result := EndZip64Hdr.Total_Entries;
  end;
end;

procedure ExtractSafe(const ZipFile, Destination: string; AnyLayout: boolean);
var
  Z: TUnZipper;
  Guard: TSafeExtractor;
  I, Slash: integer;
  Total: int64;
  Name, Rel: string;
  Keep: TStringList;
  Names: TFPStringHashTable;
  Code: integer;
  Counter: TZipCounter;
  Declared: int64;
begin
  if DirectoryExists(Destination) then raise EPkgError.Create('Extraction folder already exists');
  CheckNoLinks(Destination);
  Z := TUnZipper.Create;
  Guard := TSafeExtractor.Create;
  Guard.Files := TStringList.Create;
  Names := TFPStringHashTable.Create;
  Keep := TStringList.Create;
  try
    Z.FileName := ZipFile;
    // The count first: Examine reads every entry the directory declares into memory.
    Counter := TZipCounter.Create;
    try
      Counter.FileName := ZipFile;
      Declared := Counter.Declared;
    finally
      Counter.Free;
    end;
    if Declared > ZipEntryLimit then raise EPkgError.Create('The ZIP declares ' + IntToStr(Declared) + ' entries, more than ' + IntToStr(ZipEntryLimit));
    Z.Examine;
    if (Z.Entries.Count = 0) or (Z.Entries.Count > ZipEntryLimit) then raise EPkgError.Create('Invalid ZIP entry count');
    Name := Z.Entries[0].ArchiveFileName;
    SafeRelative(Name);
    Slash := Pos('/', Name);
    if Slash >= 2 then Guard.Top := Copy(Name, 1, Slash - 1)
    else if not AnyLayout then raise EPkgError.Create('ZIP has no top folder')
    else
      Guard.NoTop := True;
    // Without one folder that holds everything, the names are kept whole.
    if AnyLayout and not Guard.NoTop then
      for I := 0 to Z.Entries.Count - 1 do
        if Copy(Z.Entries[I].ArchiveFileName, 1, Length(Guard.Top) + 1) <> Guard.Top + '/' then Guard.NoTop := True;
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
      // A link could point anywhere, so none is made, and an install
      // without the file it stands for would be incomplete: refused.
      if Z.Entries[I].IsLink or ((Z.Entries[I].Attributes and $F000) = $A000) then
        raise EPkgError.Create('The archive holds a link, which is not unpacked: ' + Printable(Z.Entries[I].ArchiveFileName) + '. Nothing was installed.');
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
      Guard.CheckWritten;
    except
      on X: Exception do
      begin
        Code := GetLastOSError;
        DeleteTree(Destination);
        if (X is EStreamError) and AntivirusError(Code) then Guard.Vanished('a file of the archive');
        raise;
      end;
    end;
  finally
    Keep.Free;
    Names.Free;
    Guard.Files.Free;
    Guard.Free;
    Z.Free;
  end;
end;

function UnpackChecked(const ZipFile, Destination: string; AnyLayout: boolean; const What, Expected: string): string;

  procedure Gone(const Words: string);
  begin
    if DirectoryExists(Destination) then DeleteTree(Destination);
    raise EPkgError.Create(AntivirusName + ' blocked or removed ' + Words + ': it may carry malware. Nothing was installed.' + AntivirusMore);
  end;

  // Gone without an error that names an antivirus: one may have done it.
  procedure Missing;
  begin
    if DirectoryExists(Destination) then DeleteTree(Destination);
    raise EPkgError.Create('The archive of ' + What + ' was gone right after it was downloaded. An antivirus may have removed it. Nothing was installed.');
  end;

var
  Code: integer;
begin
  Result := '';
  if not FileExists(ZipFile) then Missing;
  try
    Result := HashFile(ZipFile);
  except
    on EStreamError do
    begin
      Code := GetLastOSError;
      if AntivirusError(Code) then Gone('the archive of ' + What + ' right after it was downloaded')
      else if not FileExists(ZipFile) then Missing
      else
        raise;
    end;
  end;
  if (Expected <> '') and not SameText(Result, Expected) then raise EPkgError.Create('SHA-256 mismatch for ' + What);
  try
    ExtractSafe(ZipFile, Destination, AnyLayout);
  except
    on X: EVanished do Gone(X.Path + ' from ' + What + ' while unpacking');
  end;
end;

procedure CopyTreeSafe(const Source, Destination: string);
var
  Count: integer;
  Total: int64;

  procedure Walk(const Rel: string; Depth: integer);
  var
    Rec: TSearchRec;
    From, Into, Name: string;
    Input, Output: TFileStream;
  begin
    if Depth > 40 then raise EPkgError.Create('Folders nested too deeply in ' + Source);
    From := Source;
    Into := Destination;
    if Rel <> '' then
    begin
      From := From + PathDelim + NativePath(Rel);
      Into := Into + PathDelim + NativePath(Rel);
    end;
    if not ForceDirectories(Into) then raise EPkgError.Create('Cannot create ' + Into);
    if FindFirst(From + PathDelim + '*', faAnyFile, Rec) <> 0 then Exit;
    try
      repeat
        if (Rec.Name = '.') or (Rec.Name = '..') then Continue;
        // A link could point anywhere, as in an archive: it is left out.
        if Rec.Attr and LinkAttribute <> 0 then Continue;
        if (Rec.Attr and faDirectory <> 0) and ((Rec.Name = '.git') or (Rec.Name = '.svn') or (Rec.Name = '.hg')) then Continue;
        Name := Rec.Name;
        if Rel <> '' then Name := Rel + '/' + Name;
        SafeRelative(Name);
        if SameText(Name, ManifestName) then raise EPkgError.Create('The folder holds the reserved manifest name');
        Inc(Count);
        if Count > ZipEntryLimit then raise EPkgError.Create('Too many files in ' + Source);
        if Rec.Attr and faDirectory <> 0 then Walk(Name, Depth + 1)
        else
        begin
          if (Rec.Size < 0) or (Rec.Size > ExpandedLimit - Total) then raise EPkgError.Create('The folder exceeds the size cap');
          Inc(Total, Rec.Size);
          Input := TFileStream.Create(From + PathDelim + Rec.Name, fmOpenRead or fmShareDenyNone);
          try
            Output := TFileStream.Create(Into + PathDelim + Rec.Name, fmCreate);
            try
              if Input.Size > 0 then Output.CopyFrom(Input, 0);
            finally
              Output.Free;
            end;
          finally
            Input.Free;
          end;
        end;
      until FindNext(Rec) <> 0;
    finally
      FindClose(Rec);
    end;
  end;

begin
  if DirectoryExists(Destination) then raise EPkgError.Create('Extraction folder already exists');
  CheckNoLinks(Destination);
  Count := 0;
  Total := 0;
  try
    Walk('', 0);
  except
    if DirectoryExists(Destination) then DeleteTree(Destination);
    raise;
  end;
end;

function HashTree(const Folder: string): string;
var
  Lines: TStringList;

  procedure Walk(const Rel: string);
  var
    Rec: TSearchRec;
    Name, Dir: string;
  begin
    Dir := Folder;
    if Rel <> '' then Dir := Dir + PathDelim + NativePath(Rel);
    if FindFirst(Dir + PathDelim + '*', faAnyFile, Rec) <> 0 then Exit;
    try
      repeat
        if (Rec.Name = '.') or (Rec.Name = '..') or (Rec.Attr and LinkAttribute <> 0) then Continue;
        Name := Rec.Name;
        if Rel <> '' then Name := Rel + '/' + Name;
        if Rec.Attr and faDirectory <> 0 then Walk(Name)
        else if Name <> ManifestName then Lines.Add(Name + #9 + HashFile(Dir + PathDelim + Rec.Name));
      until FindNext(Rec) <> 0;
    finally
      FindClose(Rec);
    end;
  end;

begin
  Lines := TStringList.Create;
  try
    Lines.CaseSensitive := True;
    Walk('');
    // The same folder gives the same sum on every system.
    Lines.Sort;
    Lines.LineBreak := #10;
    Result := HashText(Lines.Text);
  finally
    Lines.Free;
  end;
end;

{ The package files of an unpacked folder as packages of E.  A file whose
  name or place cannot be used is named in Skipped. }
procedure ReadPackageFiles(const Folder: string; E: TCatalogEntry; Skipped: TStrings);
var
  Files: TStringList;
  S, Rel, Kind: string;
  P: TCatalogPackage;
  Doc: TXMLDocument;
begin
  Files := TStringList.Create;
  try
    FindPackageFiles(Folder, Files);
    for S in Files do
    begin
      Rel := StringReplace(Copy(S, Length(IncludeTrailingPathDelimiter(Folder)) + 1, MaxInt), PathDelim, '/', [rfReplaceAll]);
      P := TCatalogPackage.Create;
      try
        P.Entry := E;
        P.Filename := ExtractFileName(S);
        P.Path := '';
        if Pos('/', Rel) > 0 then P.Path := Copy(Rel, 1, RPos('/', Rel) - 1);
        SafeRelative(P.Path, True);
        SafeComponent(P.Filename);
        ReadXMLFile(Doc, S);
        try
          P.Name := XMLValue(Doc.DocumentElement, 'Package/Name');
          P.Version := LPKVersion(Child(Doc.DocumentElement, 'Package/Version'));
          Kind := LowerCase(XMLValue(Doc.DocumentElement, 'Package/Type'));
        finally
          Doc.Free;
        end;
        if (P.Name = '') or HasControls(P.Name) or (Pos('/', P.Name) > 0) or (Pos('\', P.Name) > 0) then
          raise EPkgError.Create('the package has no usable name');
        CompareVersions(P.Version, '');
        if Kind = 'runanddesigntime' then P.Kind := 0
        else if Kind = 'designtime' then P.Kind := 1
        else if Kind = 'runtimeonly' then P.Kind := 3
        else
          P.Kind := 2;
        E.Packages.Add(P);
      except
        on X: Exception do
        begin
          if Skipped <> nil then Skipped.Add(Printable(Rel) + ': ' + Printable(X.Message));
          P.Free;
        end;
      end;
    end;
  finally
    Files.Free;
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
  LogAs(lkInfo, S);
end;

procedure TPackageStore.LogAs(Kind: TLogKind; const S: string);
begin
  if Assigned(OnLogKind) then OnLogKind(Kind, S)
  else if Assigned(OnLog) then OnLog(S);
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
  Temp, Stage, ETag, Problem: string;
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
      // The site's copy first.  When it is not there or cannot be reached,
      // the code host's archive; the size and the SHA-256 are checked the same.
      Problem := '';
      Status := 0;
      try
        Status := Fetcher.Fetch(E.ZipURL, '', Stream, E.Size, ETag);
        if Status = 404 then Problem := 'HTTP 404';
      except
        on X: EPkgError do raise;
        on X: Exception do Problem := X.Message;
      end;
      if (Problem <> '') and (E.Upstream <> '') and (E.Upstream <> E.ZipURL) then
      begin
        LogAs(lkWarning, Format('The site''s copy of %s could not be had (%s). Fetching %s from its code host instead.', [E.Name, Problem, E.Upstream]));
        Stream.Size := 0;
        Stream.Position := 0;
        Status := Fetcher.Fetch(E.Upstream, '', Stream, E.Size, ETag);
      end
      else if Problem <> '' then
        if Status = 404 then raise EPkgError.CreateFmt('Archive request failed: HTTP %d', [Status])
        else
          raise EPkgError.Create('The archive of ' + E.Name + ' could not be fetched: ' + Problem);
      if Status <> 200 then raise EPkgError.CreateFmt('Archive request failed: HTTP %d', [Status]);
      if Stream.Size <> E.Size then raise EPkgError.Create('Archive size mismatch for ' + E.Name);
    finally
      FileClose(Stream.Handle);
      Stream.Free;
    end;
    UnpackChecked(Temp, Stage, False, Trim(E.Name + ' ' + E.Tag), E.SHA256);
    // The plan named the address, the sum and the folder.  This line says it is done.
    LogAs(lkSuccess, 'Got ' + E.Name + ': ' + IntToStr(E.Size) + ' bytes, the SHA-256 is right, unpacked.');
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

function TPackageStore.FetchUnlisted(const Source, Name: string; E: TCatalogEntry): string;
var
  Parent, Temp, Stage, ETag, From, Given: string;
  Stream: THandleStream;
  Status: integer;
  Data: TJSONData;
  O: TJSONObject;
  Skipped: TStringList;
  S: string;
  IsAddress: boolean;
begin
  IsAddress := AnsiStartsText('https://', Source) or AnsiStartsText('http://', Source);
  if HasControls(Source) then raise EPkgError.Create('Control character in the source');
  From := Source;
  if not IsAddress then
  begin
    From := ExpandFileName(Source);
    if not (FileExists(From) or DirectoryExists(From)) then raise EPkgError.Create('No such file or folder: ' + From);
  end;
  Given := Name;
  if Given = '' then
  begin
    Given := From;
    if Pos('?', Given) > 0 then Given := Copy(Given, 1, Pos('?', Given) - 1);
    Given := ExtractFileName(ExcludeTrailingPathDelimiter(StringReplace(Given, '/', PathDelim, [rfReplaceAll])));
    if SameText(ExtractFileExt(Given), '.zip') then Given := ChangeFileExt(Given, '');
  end;
  E.Site := UnlistedSite;
  E.Key := From;
  E.Name := Given;
  E.Title := Given;
  E.ZipURL := From;
  E.ID := 0;
  E.Offered := False;
  E.Folder := FolderName(Given, 0);
  if Copy(E.Folder, 1, 6) = 'entry-' then E.Folder := 'unlisted';
  Parent := Root + PathDelim + E.Folder;
  CheckNoLinks(Parent);
  if not ForceDirectories(Parent) then raise EPkgError.Create('Cannot create packages root');
  Temp := '';
  Stage := NewPrivateFolder(Parent, '.stage-');
  RemoveDir(Stage);
  Skipped := TStringList.Create;
  try
    if IsAddress then
    begin
      Stream := NewPrivateFile(Parent, '.download-', False, Temp);
      try
        LogAs(lkCommand, 'Fetch ' + From);
        Status := Fetcher.Fetch(From, '', Stream, ArchiveLimit, ETag);
        if Status <> 200 then raise EPkgError.CreateFmt('Archive request failed: HTTP %d', [Status]);
        E.Size := Stream.Size;
      finally
        FileClose(Stream.Handle);
        Stream.Free;
      end;
      E.SHA256 := UnpackChecked(Temp, Stage, True, Given, '');
    end
    else if DirectoryExists(From) then
    begin
      CopyTreeSafe(From, Stage);
      E.SHA256 := HashTree(Stage);
      E.Size := FolderSize(Stage);
    end
    else
    begin
      E.Size := Length(ReadText(From));
      E.SHA256 := UnpackChecked(From, Stage, True, Given, '');
    end;
    // No commit comes with it: the SHA-256 names the release.
    E.Commit := E.SHA256;
    Log('SHA-256 ' + E.SHA256);
    ReadPackageFiles(Stage, E, Skipped);
    for S in Skipped do Log('Left out: ' + S);
    Result := EntryFolder(E);
    CheckNoLinks(Result);
    if DirectoryExists(Result) then
    begin
      // The same content was brought in before.
      Data := ReadJSON(Result + PathDelim + ManifestName);
      try
        if not (Data is TJSONObject) or (TJSONObject(Data).Get('site', '') <> UnlistedSite) or not SameText(TJSONObject(Data).Get('sha256', ''), E.SHA256) then
          raise EPkgError.Create('Existing folder belongs to a different entry or archive: ' + Result);
        E.Key := TJSONObject(Data).Get('key', E.Key);
      finally
        Data.Free;
      end;
      Exit;
    end;
    O := E.ToJSON;
    try
      O.Add('tag', '');
      O.Add('commit', E.Commit);
      O.Add('sha256', E.SHA256);
      O.Add('when', DateToISO8601(LocalTimeToUniversal(Now), True));
      O.Add('unlisted', True);
      O.Add('source', From);
      O.Add('users', TJSONArray.Create);
      WriteJSON(Stage + PathDelim + ManifestName, O);
    finally
      O.Free;
    end;
    if not RenameFile(Stage, Result) then raise EPkgError.Create('Cannot publish package folder: ' + Result);
  finally
    Skipped.Free;
    if (Temp <> '') and FileExists(Temp) then DeleteFile(Temp);
    if DirectoryExists(Stage) then DeleteTree(Stage);
    // A folder made for this source and left empty goes too.
    RemoveDir(Parent);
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
            // A folder being unpacked has a name that starts with a dot.
            if Versions.Name[1] = '.' then Continue;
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

function TPackageStore.RecordUse(E: TCatalogEntry; P: TCatalogPackage; Build: TBuild): boolean;
var
  Data: TJSONData;
  O, U: TJSONObject;
  Users: TJSONArray;
  I: integer;
  ID, Filename: string;
begin
  Result := False;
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
    Result := True;
  finally
    Data.Free;
  end;
end;

function TPackageStore.UsedBy(E: TCatalogEntry; const UserID: string): boolean;
var
  Data: TJSONData;
  Users: TJSONArray;
  I: integer;
  Filename: string;
begin
  Result := False;
  Filename := EntryFolder(E) + PathDelim + ManifestName;
  if not FileExists(Filename) then Exit;
  Data := ReadJSON(Filename);
  try
    Users := TJSONObject(Data).Arrays['users'];
    for I := 0 to Users.Count - 1 do if Users.Objects[I].Get('id', '') = UserID then Exit(True);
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
        if (Rec.Name = '.') or (Rec.Name = '..') or (Rec.Attr and LinkAttribute <> 0) then Continue;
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

procedure LPKDefaultFiles(const Filename: string; Files: TStrings);
var
  Doc: TXMLDocument;
  Item: TDOMNode;
  Text, Target: string;
begin
  ReadXMLFile(Doc, Filename);
  try
    Item := Child(Doc.DocumentElement, 'Package/RequiredPkgs');
    if Item <> nil then Item := Item.FirstChild;
    while Item <> nil do
    begin
      Text := Trim(XMLValue(Item, 'DefaultFilename'));
      if Text <> '' then
      begin
        Target := PackagePath(Text, ExtractFileDir(Filename));
        if Target <> '' then Files.Add(Target);
      end;
      Item := Item.NextSibling;
    end;
  finally
    Doc.Free;
  end;
end;

end.
