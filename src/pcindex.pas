{ PasPackageBroker
  Copyright (C) 2026 Tony Stone
  SPDX-License-Identifier: 0BSD (the text is in the file LICENSE) }

unit pcIndex;
{$mode objfpc}{$H+}
interface

uses Classes, SysUtils, Contnrs, fpjson, pcCommon;

type
  TRequirement = record
    Name, Minimum: string;
  end;
  TRequirements = array of TRequirement;
  TCatalogEntry = class;

  // One virus scanner's result for a release's archive, as its site reports
  // it.  Outcome is clean, error or found.
  TArchiveScan = record
    Scanner, Version, Outcome, When: string;
  end;
  TArchiveScans = array of TArchiveScan;

  { Whether the site names a package's entry as the home of its name:
    unknown when the site does not say, home, or a copy of a package whose
    home is another entry. }
  TPackageHome = (phUnknown, phHome, phCopy);

  TCatalogPackage = class
  public
    Entry: TCatalogEntry;
    Home: TPackageHome;
    // The key of the entry that is the home of this name on the entry's site, '' when none.
    HomeKey: string;
    Filename, Path, Name, Version, Description, Author, License: string;
    Kind: integer;
    // How many units the site found in the package.
    Units: int64;
    Requires: TRequirements;
  end;

  TCatalogEntry = class
  public
    Site, Key, Name, Title, Summary, URL, Forge, License, Categories, Page: string;
    // The folder the entry's releases are kept in, made from Name.
    Folder: string;
    Tag, Commit, Released, ZipURL, SHA256: string;
    // The code host's own address of the archive, tried when ZipURL, the
    // site's copy, cannot be had.  '' when the site names none.
    Upstream: string;
    ID, Size: int64;
    Moved: boolean;
    // False when the site lists the entry without having reviewed it.
    Offered: boolean;
    // What the site says the project is: package, library, application,
    // other or unknown, in lower case.  '' when the site does not say.
    Kind: string;
    // Build results the site has collected for the latest release, or nil.
    Results: TJSONArray;
    // Stars on the code host, members who rated, their average as text
    // ('' when none) and members who marked it interesting.
    Stars, Ratings, Interest: int64;
    Rating: string;
    // Installs the site has counted and members who asked for the entry.
    Installs, Requests: int64;
    Packages: TObjectList;
    // The scans of the archive, none when the site has not scanned it.
    Scans: TArchiveScans;
    // Programs and scripts in the archive, -1 when the site has not counted
    // them, and the paths of the first of them.
    Programs: int64;
    ProgramFiles: TStringArray;
    constructor Create;
    destructor Destroy; override;
    function Identity: string;
    { True when the site says the project is an application.  Their
      package files are mostly copies of other projects' packages. }
    function IsApplication: boolean;
    { The categories the site gave, one name each, in the site's order,
      each as CategoryTitle gives it. }
    function CategoryNames: TStringArray;
    { True when Wanted is one of them, compared without letter case.  The
      site's own name and the readable one both match. }
    function InCategory(const Wanted: string): boolean;
    function Mark: string;
    { "Scanned by ClamAV on 19 Nov 2026: no known malware found.", what
      could not be scanned, or "Not scanned yet." }
    function ScanText: string;
    { "Contains 7 program files (doc/dot.bat, ...).", '' when none are known. }
    function ProgramsText: string;
    { True when ProgramsText names every program file. }
    function ProgramsAllNamed: boolean;
    procedure ResultLines(Lines: TStrings);
    function ToJSON: TJSONObject;
  end;

  // The README of one entry as its site holds it.  URL is where the site
  // read it from: relative links in Markdown resolve against it.
  TReadme = class
  public
    Markdown, URL, Fetched: string;
  end;

  { A name that several entries answer to.  Candidates holds them, as
    TCatalogEntry, owned by the catalog. }
  EAmbiguous = class(EPkgError)
  public
    Wanted: string;
    Candidates: TFPList;
    destructor Destroy; override;
  end;

  TFetcher = class
  public
    // The headers of the last answer Fetch received, as name: value lines.
    Headers: TStringList;
    // Set around a request whose answer may come compressed with gzip.
    AcceptGzip: boolean;
    constructor Create;
    destructor Destroy; override;
    // One header of the last answer, '' when it had none.
    function Header(const Name: string): string;
    function Fetch(const URL, ETag: string; Dest: TStream; Limit: int64; out NewETag: string): integer; virtual; abstract;
    // Sends a JSON body with a bearer token and returns the status and answer.
    function Post(const URL, Token, Body: string; out Answer: string): integer; virtual; abstract;
    // Sends form fields with no token and nothing else about the sender.
    function PostForm(const URL, Fields: string; out Answer: string): integer; virtual; abstract;
  end;

  THTTPFetcher = class(TFetcher)
  public
    // Raises when a request that started on https is sent on to http.
    procedure CheckRedirect(Sender: TObject; const ASrc: string; var ADest: string);
    function Fetch(const URL, ETag: string; Dest: TStream; Limit: int64; out NewETag: string): integer; override;
    function Post(const URL, Token, Body: string; out Answer: string): integer; override;
    function PostForm(const URL, Fields: string; out Answer: string): integer; override;
  end;

  TCatalog = class
  public
    Entries: TObjectList;
    // Entries left out because they cannot be used, each with the reason.
    Skipped: TStringList;
    // Releases the sites pulled: objects with site, key, commit, tag, note, when.
    Withdrawn: TJSONArray;
    // Entries the sites no longer offer, each as site, a tab and the key.
    Removed: TStringList;
    // Whether Search, Installable and the category lists take in
    // applications.  They are left out unless this is set.
    Applications: boolean;
    // The homes the sites name: lines of site, a tab, the package name in
    // lower case, a tab and the key of its home entry.
    Homes: TStringList;
    // When each site's index expires: site, a tab and the time as the index gives it.
    Expires: TStringList;
    // Names a site decided have no home: site, a tab and the name in lower case.
    NoHomes: TStringList;
    // The sites whose index says which names have a home (it has "homes").
    HomeSites: TStringList;
    // Notes about a refresh: a signing key kept, an index not signed, an index gone stale.
    OnLogKind: TLogKindEvent;
    { Whether a site pulled this release of an entry.  Commits match when
      one starts with the other. }
    function IsWithdrawn(const Site, Key, Commit: string; out Note, When: string): boolean;
    function IsRemoved(const Site, Key: string): boolean;
    constructor Create;
    destructor Destroy; override;
    { Reads an index.  Signed: it was checked against the site's key, so it
      must carry a valid expiry time; ESignature is raised when it does not. }
    procedure Parse(const Text, Site: string; Signed: boolean = False);
    { Reads the saved index of a site, when it is still checked against the
      key kept for the site and has a valid expiry time.  Otherwise it is
      left out with a warning. }
    procedure LoadCache(const Site: string);
    { Reads the site's index again.  The index must carry the signature of
      the key kept for the site.  When it does not, the saved copy stays in
      use and ESignature is raised.  A site without a kept key must serve
      one that signs the index, unless it is allowed without a key. }
    procedure Refresh(const Site: string; Fetcher: TFetcher; AllEntries: boolean = False);
    { The ETag a refresh sends: that of the saved copy when it was checked,
      else ''. }
    function SavedETag(const Site: string): string;
    { The key of the home entry of a package name, '' when no site names one.
      The site Prefer is asked first, then the others in the order read.
      HomeSite is the site that names it. }
    function HomeOf(const Name, Prefer: string; out HomeSite: string): string;
    { The site that decided a package name has no home, Prefer first, ''
      when none did. }
    function NoHomeAt(const Name, Prefer: string): string;
    { The site whose index names homes and carries a package Name it has
      not decided about yet, Prefer first, '' when there is none. }
    function UndecidedAt(const Name, Prefer: string): string;
    { Whether the index of Site has an expiry time that has passed. }
    function IsStale(const Site: string): boolean;
    { Whether a saved index (body and signature) carries the signature of
      the key kept for Site.  Without a kept key, whether the site is
      allowed without one. }
    function SavedIsSound(const Site: string; Saved: TJSONObject): boolean;
    function Search(const Words: string): TFPList;
    { Entries with a package file: what Search finds and can be installed.
      Applications count only when Applications is set. }
    function Installable: integer;
    { True when an entry has the category Name. }
    function HasCategory(const Name: string): boolean;
    { Every category of the entries, as CategoryTitle gives it, sorted. }
    function CategoryList: TStringArray;
    { The entry a name stands for.  A key, or site|key, comes first, then
      an entry's own name, then the name of a package, of an application
      only when no other entry has it.  Of several that carry a package,
      the home a site names for it.  Several entries at the same step
      raise EAmbiguous. }
    function FindEntry(const Name: string): TCatalogEntry;
    { Every package named Name at Minimum or newer, one per entry. }
    procedure FindProviders(const Name, Minimum: string; List: TFPList);
    { The package that meets a requirement, or nil.  With a site, that
      site's reviewed entries are looked at first, then its other entries,
      then the other sites.  Two entries at the same step raise. }
    function FindPackage(const Name, Minimum: string; const Site: string = ''): TCatalogPackage;
  end;

  { The index a site sent does not carry the signature of the key kept for
    it, has no valid expiry time, or the site has no key. }
  ESignature = class(EPkgError);

  // README texts read from catalog sites, kept while the program runs.
  TReadmes = class
  private
    FItems: TStringList;
  public
    constructor Create;
    destructor Destroy; override;
    // Asks the entry's site once.  The answer belongs to this object.
    function Get(E: TCatalogEntry; Fetcher: TFetcher): TReadme;
  end;

const
  ReadmeLimit = 4 * 1024 * 1024;
  // The most a releases or units answer may hold.
  AnswerLimit = 8 * 1024 * 1024;

{ The scans and program files of a release as the index and the releases
  route give them, kept on E.  Missing or odd values count as not known. }
procedure ReadArchiveFacts(E: TCatalogEntry; Release: TJSONObject);
{ The packages of a release as the index and the releases route give
  them, added to E.  Raises for one that cannot be used. }
procedure ReadPackages(E: TCatalogEntry; Packages: TJSONArray);
{ The releases of an entry from its site, newest first: an object with
  offered and releases.  Each release has tag, commit, released, zip,
  size, sha256, moved, withdrawn, withdrawn_note, packages and installable.
  Text that is shown is made printable.  The caller frees it. }
function FetchReleases(E: TCatalogEntry; Fetcher: TFetcher): TJSONObject;
{ A copy of E that stands for one of its releases.  The caller frees it. }
function ReleaseEntry(E: TCatalogEntry; Release: TJSONObject): TCatalogEntry;
{ The packages a site knows to hold a unit: objects with unit, package,
  entry (id, key, name, offered) and site.  At most 50, exact names first. }
function FetchUnits(const Site, Query: string; AllEntries: boolean; Fetcher: TFetcher): TJSONArray;
{ Tells the site that a release was installed.  True when it was counted. }
function CountInstall(E: TCatalogEntry; Fetcher: TFetcher): boolean;
{ Text for a query or a form field. }
function URLEncoded(const S: string): string;
{ The file a site's index is kept in between runs. }
function CacheFile(const Site: string): string;
{ A category as a reader names it.  Some names of the Lazarus package
  manager's list are run together: DataControls is "Data controls". }
function CategoryTitle(const Name: string): string;

function NormalizeSite(const URL: string): string;
function LoadSites: TStringList;
procedure SaveSites(Sites: TStrings);
{ Adds a site to the saved list or takes it out, with its settings. }
procedure AddSite(const Site: string; AllEntries: boolean; const Key: string = '');
procedure RemoveSite(const Site: string);
{ The signing key kept for a site, base64, '' when none is kept. }
function SiteKey(const Site: string): string;
procedure SetSiteKey(const Site, Key: string);
{ Keeps Key for the site when it has none yet, under the settings lock.
  The key kept afterward: Key, or the one another program kept meanwhile. }
function KeepFirstKey(const Site, Key: string): string;
{ Whether the site's index may be used without a signing key, for a local
  or private catalog.  Off unless set; a kept key is always checked. }
function SiteAllowsUnsigned(const Site: string): boolean;
procedure SetSiteAllowsUnsigned(const Site: string; Value: boolean);
{ Whether new installs may come from the site's index after it expired. }
function SiteAllowsExpired(const Site: string): boolean;
procedure SetSiteAllowsExpired(const Site: string; Value: boolean);
{ An answer's body as the site sent it before compression: gzip is
  unpacked, to at most Limit bytes.  Raises for another encoding. }
function Uncompressed(const Data, Encoding: string; Limit: int64): string;
{ Asks the site for its public key (/catalog-key.pub).  '' when it sends
  none or a text that is not a key; Problem then says why. }
function FetchSiteKey(const Site: string; Fetcher: TFetcher; out Problem: string): string;
{ Whether the site's address starts with https. }
function SiteIsSecure(const Site: string): boolean;
{ Whether the site is this computer or on a private network: localhost,
  127.x, 10.x, 172.16 to 172.31, 192.168.x. }
function SiteIsPrivate(const Site: string): boolean;
{ What to tell the user about a site that is not https, or ''. }
function SiteWarning(const Site: string): string;
{ Whether a token may be kept for the site and sent to it: https, or a
  private address used for testing. }
function TokenAllowed(const Site: string): boolean;
{ A folder name for an entry: letters, digits, dot, dash and underscore. }
function FolderName(const Name: string; ID: int64): string;
function SiteToken(const Site: string): string;
procedure SetSiteToken(const Site, Token: string);
function SiteWantsAll(const Site: string): boolean;
procedure SetSiteWantsAll(const Site: string; Value: boolean);
{ A package kind in words, for people. }
function KindName(Kind: integer): string;
{ The same in fixed English, for JSON output. }
function KindCode(Kind: integer): string;
function EnvironmentText(Data: TJSONData): string;

implementation

{$if defined(windows) and (FPC_FULLVERSION < 30301)}
{$error On Windows, build with FPC 3.3.1 or newer: older compilers have no unit for the Windows TLS and would need OpenSSL DLLs beside the program.}
{$endif}

uses fphttpclient, pcSign, pcStrings,
  // HTTPS: on Windows the system's own TLS and certificate store, in a
  // unit that came with FPC 3.3.1, so nothing has to be shipped beside the
  // program.  Elsewhere the system's OpenSSL.
  {$ifdef windows}schannelsslsockets{$else}opensslsockets{$endif},
  jsonparser, StrUtils, DateUtils, zstream;

type
  TLimitedStream = class(TStream)
  private
    FDest: TStream;
    FLimit, FWritten: int64;
  public
    constructor Create(Dest: TStream; Limit: int64);
    function Write(const Buffer; Count: longint): longint; override;
    function Read(var Buffer; Count: longint): longint; override;
    function Seek(const Offset: int64; Origin: TSeekOrigin): int64; override;
  end;

constructor TLimitedStream.Create(Dest: TStream; Limit: int64);
begin
  inherited Create;
  FDest := Dest;
  FLimit := Limit;
end;

function TLimitedStream.Write(const Buffer; Count: longint): longint;
begin
  if (Count < 0) or (FWritten + Count > FLimit) then raise EPkgError.Create(rsDownloadExceedsSizeCap);
  Result := FDest.Write(Buffer, Count);
  Inc(FWritten, Result);
end;

function TLimitedStream.Read(var Buffer; Count: longint): longint;
begin
  Result := FDest.Read(Buffer, Count);
end;

function TLimitedStream.Seek(const Offset: int64; Origin: TSeekOrigin): int64;
begin
  Result := FDest.Seek(Offset, Origin);
end;

constructor TFetcher.Create;
begin
  inherited Create;
  Headers := TStringList.Create;
  Headers.NameValueSeparator := ':';
end;

destructor TFetcher.Destroy;
begin
  Headers.Free;
  inherited Destroy;
end;

function TFetcher.Header(const Name: string): string;
var
  I: integer;
begin
  Result := '';
  for I := 0 to Headers.Count - 1 do
    if SameText(Trim(Headers.Names[I]), Name) then Exit(Trim(Headers.ValueFromIndex[I]));
end;

function THTTPFetcher.Fetch(const URL, ETag: string; Dest: TStream; Limit: int64; out NewETag: string): integer;
var
  Client: TFPHTTPClient;
  Bounded: TLimitedStream;
begin
  Headers.Clear;
  if not (AnsiStartsText('https://', URL) or AnsiStartsText('http://', URL)) then
    raise EPkgError.Create(rsOnlyHttpUrls);
  Client := TFPHTTPClient.Create(nil);
  Bounded := TLimitedStream.Create(Dest, Limit);
  try
    Client.AllowRedirect := True;
    Client.OnRedirect := @CheckRedirect;
    Client.MaxRedirects := 5;
    Client.ConnectTimeout := 15000;
    Client.IOTimeout := 30000;
    Client.VerifySSLCertificate := True;
    Client.AddHeader('User-Agent', CommandName + '/1');
    if ETag <> '' then Client.AddHeader('If-None-Match', ETag);
    if AcceptGzip then Client.AddHeader('Accept-Encoding', 'gzip');
    // Every answer is passed back: each caller says what its status means.
    Client.HTTPMethod('GET', URL, Bounded, []);
    Result := Client.ResponseStatusCode;
    NewETag := Client.GetHeader(Client.ResponseHeaders, 'ETag');
    Headers.Assign(Client.ResponseHeaders);
  finally
    Bounded.Free;
    Client.Free;
  end;
end;

procedure THTTPFetcher.CheckRedirect(Sender: TObject; const ASrc: string; var ADest: string);
begin
  if AnsiStartsText('https://', ASrc) and AnsiStartsText('http://', ADest) then
    raise EPkgError.CreateFmt(rsRefusedHttpsToHttp, [Printable(ADest)]);
end;

function THTTPFetcher.Post(const URL, Token, Body: string; out Answer: string): integer;
var
  Client: TFPHTTPClient;
  Request, Response: TStringStream;
  Bounded: TLimitedStream;
begin
  if not (AnsiStartsText('https://', URL) or AnsiStartsText('http://', URL)) then
    raise EPkgError.Create(rsOnlyHttpUrls);
  Client := TFPHTTPClient.Create(nil);
  Request := TStringStream.Create(Body);
  Response := TStringStream.Create('');
  Bounded := TLimitedStream.Create(Response, 1024 * 1024);
  try
    // The token goes only to the address it was stored for.
    Client.AllowRedirect := False;
    Client.ConnectTimeout := 15000;
    Client.IOTimeout := 30000;
    Client.VerifySSLCertificate := True;
    Client.AddHeader('User-Agent', CommandName + '/1');
    Client.AddHeader('Content-Type', 'application/json');
    if Token <> '' then Client.AddHeader('Authorization', 'Bearer ' + Token);
    Client.RequestBody := Request;
    Client.HTTPMethod('POST', URL, Bounded, []);
    Result := Client.ResponseStatusCode;
    Answer := Response.DataString;
  finally
    Bounded.Free;
    Response.Free;
    Request.Free;
    Client.Free;
  end;
end;

function THTTPFetcher.PostForm(const URL, Fields: string; out Answer: string): integer;
var
  Client: TFPHTTPClient;
  Request, Response: TStringStream;
  Bounded: TLimitedStream;
begin
  if not (AnsiStartsText('https://', URL) or AnsiStartsText('http://', URL)) then
    raise EPkgError.Create(rsOnlyHttpUrls);
  Client := TFPHTTPClient.Create(nil);
  Request := TStringStream.Create(Fields);
  Response := TStringStream.Create('');
  Bounded := TLimitedStream.Create(Response, 64 * 1024);
  try
    // No token, no cookie, no redirect: the form fields are all that is sent.
    Client.AllowRedirect := False;
    Client.ConnectTimeout := 15000;
    Client.IOTimeout := 30000;
    Client.VerifySSLCertificate := True;
    Client.AddHeader('User-Agent', CommandName + '/1');
    Client.AddHeader('Content-Type', 'application/x-www-form-urlencoded');
    Client.RequestBody := Request;
    Client.HTTPMethod('POST', URL, Bounded, []);
    Result := Client.ResponseStatusCode;
    Answer := Response.DataString;
  finally
    Bounded.Free;
    Response.Free;
    Request.Free;
    Client.Free;
  end;
end;

function URLEncoded(const S: string): string;
var
  C: char;
begin
  Result := '';
  for C in S do
    if C in ['A'..'Z', 'a'..'z', '0'..'9', '-', '_', '.', '~'] then Result := Result + C
    else
      Result := Result + '%' + IntToHex(Ord(C), 2);
end;

function KindCode(Kind: integer): string;
begin
  case Kind of
    0: Result := 'run and design time';
    1: Result := 'design time';
    3: Result := 'run time only';
    else
      Result := 'run time';
  end;
end;

function KindName(Kind: integer): string;
begin
  case Kind of
    0: Result := rsKindRunAndDesignTime;
    1: Result := rsKindDesignTime;
    3: Result := rsKindRunTimeOnly;
    else
      Result := rsKindRunTime;
  end;
end;

function EnvironmentText(Data: TJSONData): string;
var
  O: TJSONObject;
begin
  if Data = nil then Exit('');
  if not (Data is TJSONObject) then Exit(Data.AsString);
  O := TJSONObject(Data);
  Result := 'Lazarus ' + O.Get('lazarus', '?') + ' / FPC ' + O.Get('fpc', '?') + ' / ' + O.Get('os', '?') + ' ' + O.Get('cpu', '?') + ' / ' + O.Get('widgetset', '?');
end;

{ One member of the settings file that maps a site to a value. }
function SiteSetting(const Group, Site: string): TJSONData;
var
  Settings: TJSONObject;
  Map: TJSONObject;
begin
  Result := nil;
  Settings := LoadSettings;
  try
    Map := Settings.Get(Group, TJSONObject(nil));
    if (Map <> nil) and (Map.Find(Site) <> nil) then Result := Map.Find(Site).Clone;
  finally
    Settings.Free;
  end;
end;

procedure SetSiteSetting(const Group, Site: string; Value: TJSONData);
var
  Settings: TJSONObject;
  Map: TJSONObject;
begin
  try
    LockState;
  except
    Value.Free;
    raise;
  end;
  Settings := nil;
  try
    try
      Settings := LoadSettings;
    except
      Value.Free;
      raise;
    end;
    Map := Settings.Get(Group, TJSONObject(nil));
    if Map = nil then
    begin
      Map := TJSONObject.Create;
      Settings.Add(Group, Map);
    end;
    if Map.Find(Site) <> nil then Map.Delete(Site);
    if Value <> nil then Map.Add(Site, Value);
    SaveSettings(Settings);
  finally
    Settings.Free;
    UnlockState;
  end;
end;

function SiteHost(const Site: string): string;
var
  P: integer;
begin
  Result := Site;
  P := Pos('://', Result);
  if P > 0 then Delete(Result, 1, P + 2);
  P := Pos('/', Result);
  if P > 0 then Result := Copy(Result, 1, P - 1);
  P := RPos('@', Result);
  if P > 0 then Delete(Result, 1, P);
  if (Result <> '') and (Result[1] = '[') then Result := Copy(Result, 2, Pos(']', Result) - 2)
  else if Pos(':', Result) > 0 then Result := Copy(Result, 1, Pos(':', Result) - 1);
  Result := LowerCase(Result);
end;

function SiteIsSecure(const Site: string): boolean;
begin
  Result := AnsiStartsText('https://', Site);
end;

function SiteIsPrivate(const Site: string): boolean;
var
  Host: string;
  Parts: TStringArray;
  A, B, I, N: integer;
begin
  Host := SiteHost(Site);
  if (Host = 'localhost') or (Host = '::1') then Exit(True);
  Result := False;
  Parts := Host.Split('.');
  if Length(Parts) <> 4 then Exit;
  for I := 0 to 3 do if not TryStrToInt(Parts[I], N) or (N < 0) or (N > 255) or (Length(Parts[I]) > 3) then Exit;
  A := StrToInt(Parts[0]);
  B := StrToInt(Parts[1]);
  Result := (A = 127) or (A = 10) or ((A = 172) and (B >= 16) and (B <= 31)) or ((A = 192) and (B = 168));
end;

function SiteWarning(const Site: string): string;
begin
  if SiteIsSecure(Site) then Exit('');
  if SiteIsPrivate(Site) then Result := Format(rsPrivateSiteNotHttps, [Site])
  else
    Result := Format(rsPublicSiteNotHttps, [Site]);
end;

function TokenAllowed(const Site: string): boolean;
begin
  Result := SiteIsSecure(Site) or SiteIsPrivate(Site);
end;

function FolderName(const Name: string; ID: int64): string;
var
  C: char;
begin
  Result := '';
  for C in Name do
    if C in ['a'..'z', 'A'..'Z', '0'..'9', '.', '_'] then Result := Result + C
    else if (Result <> '') and (Result[Length(Result)] <> '-') then Result := Result + '-';
  while (Result <> '') and (Result[1] in ['.', '-']) do Delete(Result, 1, 1);
  while (Result <> '') and (Result[Length(Result)] in ['.', '-']) do Delete(Result, Length(Result), 1);
  Result := Copy(Result, 1, 100);
  // A name Windows keeps for a device, or nothing left: the number names it.
  try
    SafeComponent(Result);
  except
    on EPkgError do Result := 'entry-' + IntToStr(ID);
  end;
end;

function SiteToken(const Site: string): string;
var
  D: TJSONData;
begin
  Result := '';
  D := SiteSetting('tokens', Site);
  if D <> nil then
  try
    Result := D.AsString;
  finally
    D.Free;
  end;
end;

procedure SetSiteToken(const Site, Token: string);
begin
  if (Token <> '') and not TokenAllowed(Site) then
    raise EPkgError.CreateFmt(rsTokenOnlyForHttps, [Site]);
  if Token = '' then SetSiteSetting('tokens', Site, nil)
  else
    SetSiteSetting('tokens', Site, TJSONString.Create(Token));
end;

function SiteWantsAll(const Site: string): boolean;
var
  D: TJSONData;
begin
  D := SiteSetting('all_entries', Site);
  Result := D <> nil;
  D.Free;
end;

procedure SetSiteWantsAll(const Site: string; Value: boolean);
begin
  if Value then SetSiteSetting('all_entries', Site, TJSONBoolean.Create(True))
  else if SiteWantsAll(Site) then SetSiteSetting('all_entries', Site, nil);
end;

function NormalizeSite(const URL: string): string;
begin
  Result := Trim(URL);
  while AnsiEndsStr('/', Result) do Delete(Result, Length(Result), 1);
  if not (AnsiStartsText('https://', Result) or AnsiStartsText('http://', Result)) or (Pos(#10, Result) > 0) or (Pos(#13, Result) > 0) or
    (Pos('?', Result) > 0) or (Pos('#', Result) > 0) then
    raise EUsage.Create(rsSiteMustBeHttpUrl);
end;

function LoadSites: TStringList;
var
  Data: TJSONData;
  I: integer;
begin
  Result := TStringList.Create;
  if not FileExists(ConfigRoot + PathDelim + 'sites.json') then Exit;
  try
    Data := ReadJSON(ConfigRoot + PathDelim + 'sites.json');
    try
      if not (Data is TJSONArray) then raise EPkgError.Create(rsInvalidSiteSettings);
      for I := 0 to Data.Count - 1 do Result.Add(NormalizeSite(Data.Items[I].AsString));
    finally
      Data.Free;
    end;
  except
    Result.Free;
    raise;
  end;
end;

procedure SaveSites(Sites: TStrings);
var
  Data: TJSONArray;
  S: string;
begin
  Data := TJSONArray.Create;
  try
    for S in Sites do Data.Add(S);
    WriteJSON(ConfigRoot + PathDelim + 'sites.json', Data);
  finally
    Data.Free;
  end;
end;

procedure AddSite(const Site: string; AllEntries: boolean; const Key: string);
var
  Sites: TStringList;
begin
  LockState;
  try
    Sites := LoadSites;
    try
      if Sites.IndexOf(Site) < 0 then
      begin
        Sites.Add(Site);
        SaveSites(Sites);
      end;
    finally
      Sites.Free;
    end;
    SetSiteWantsAll(Site, AllEntries);
    if Key <> '' then SetSiteKey(Site, Key);
  finally
    UnlockState;
  end;
end;

procedure RemoveSite(const Site: string);
var
  Sites: TStringList;
begin
  LockState;
  try
    Sites := LoadSites;
    try
      if Sites.IndexOf(Site) >= 0 then
      begin
        Sites.Delete(Sites.IndexOf(Site));
        SaveSites(Sites);
      end;
    finally
      Sites.Free;
    end;
    SetSiteWantsAll(Site, False);
    if SiteToken(Site) <> '' then SetSiteToken(Site, '');
    if SiteKey(Site) <> '' then SetSiteKey(Site, '');
    SetSiteAllowsUnsigned(Site, False);
    SetSiteAllowsExpired(Site, False);
  finally
    UnlockState;
  end;
end;

function SiteKey(const Site: string): string;
var
  D: TJSONData;
begin
  Result := '';
  D := SiteSetting('keys', Site);
  if D <> nil then
  try
    if D.JSONType = jtString then Result := D.AsString;
  finally
    D.Free;
  end;
end;

procedure SetSiteKey(const Site, Key: string);
begin
  if Key = '' then SetSiteSetting('keys', Site, nil)
  else if not IsSiteKey(Key) then raise EUsage.CreateFmt(rsNotASigningKey, [Printable(Key)])
  else
    SetSiteSetting('keys', Site, TJSONString.Create(CleanKey(Key)));
end;

function KeepFirstKey(const Site, Key: string): string;
begin
  // Read again under the lock: another program may have kept one since.
  LockState;
  try
    Result := SiteKey(Site);
    if Result = '' then
    begin
      SetSiteKey(Site, Key);
      Result := SiteKey(Site);
    end;
  finally
    UnlockState;
  end;
end;

function SiteAllowsUnsigned(const Site: string): boolean;
var
  D: TJSONData;
begin
  D := SiteSetting('unsigned', Site);
  Result := (D <> nil) and (D.JSONType = jtBoolean) and D.AsBoolean;
  D.Free;
end;

procedure SetSiteAllowsUnsigned(const Site: string; Value: boolean);
begin
  if Value then SetSiteSetting('unsigned', Site, TJSONBoolean.Create(True))
  else if SiteAllowsUnsigned(Site) then SetSiteSetting('unsigned', Site, nil);
end;

function SiteAllowsExpired(const Site: string): boolean;
var
  D: TJSONData;
begin
  D := SiteSetting('allow_expired', Site);
  Result := (D <> nil) and (D.JSONType = jtBoolean) and D.AsBoolean;
  D.Free;
end;

procedure SetSiteAllowsExpired(const Site: string; Value: boolean);
begin
  if Value then SetSiteSetting('allow_expired', Site, TJSONBoolean.Create(True))
  else if SiteAllowsExpired(Site) then SetSiteSetting('allow_expired', Site, nil);
end;

{ The bytes inside a gzip member (RFC 1952), unpacked to at most Limit. }
function Gunzipped(const Data: string; Limit: int64): string;
var
  Flags: byte;
  P, Got: integer;
  Source: TStringStream;
  Output: TStringStream;
  Inflater: TDecompressionStream;
  Buffer: array[0..65535] of byte;
begin
  if (Length(Data) < 18) or (Data[1] <> #$1F) or (Data[2] <> #$8B) or (Data[3] <> #8) then raise EPkgError.Create(rsCompressedAnswerBroken);
  Flags := Ord(Data[4]);
  P := 11;
  // Extra fields, a file name and a comment come before the data.
  if Flags and 4 <> 0 then P := P + 2 + Ord(Data[P]) + Ord(Data[P + 1]) shl 8;
  if Flags and 8 <> 0 then
  begin
    while (P <= Length(Data)) and (Data[P] <> #0) do Inc(P);
    Inc(P);
  end;
  if Flags and 16 <> 0 then
  begin
    while (P <= Length(Data)) and (Data[P] <> #0) do Inc(P);
    Inc(P);
  end;
  if Flags and 2 <> 0 then Inc(P, 2);
  // The compressed data, then 8 bytes of checksum and size.
  if P > Length(Data) - 8 then raise EPkgError.Create(rsCompressedAnswerBroken);
  Source := TStringStream.Create(Copy(Data, P, Length(Data) - 8 - P + 1));
  Output := TStringStream.Create('');
  Inflater := nil;
  try
    try
      Inflater := TDecompressionStream.Create(Source, True);
      repeat
        Got := Inflater.Read(Buffer, SizeOf(Buffer));
        if Output.Size + Got > Limit then raise EPkgError.Create(rsUnpackedAnswerTooLarge);
        if Got > 0 then Output.WriteBuffer(Buffer, Got);
      until Got < SizeOf(Buffer);
    except
      on EPkgError do raise;
      on Exception do raise EPkgError.Create(rsCompressedAnswerBroken);
    end;
    Result := Output.DataString;
  finally
    Inflater.Free;
    Output.Free;
    Source.Free;
  end;
end;

function Uncompressed(const Data, Encoding: string; Limit: int64): string;
var
  Kind: string;
begin
  Kind := LowerCase(Trim(Encoding));
  if (Kind = '') or (Kind = 'identity') then Result := Data
  else if (Kind = 'gzip') or (Kind = 'x-gzip') then Result := Gunzipped(Data, Limit)
  else
    raise EPkgError.CreateFmt(rsAnswerEncodingUnknown, [Printable(Encoding)]);
end;

function FetchSiteKey(const Site: string; Fetcher: TFetcher; out Problem: string): string;
var
  Body: TStringStream;
  Status: integer;
  ETag: string;
begin
  Result := '';
  Problem := '';
  Body := TStringStream.Create('');
  try
    try
      Status := Fetcher.Fetch(Site + '/catalog-key.pub', '', Body, 4096, ETag);
    except
      on E: Exception do
      begin
        Problem := Trim(E.Message);
        while (Problem <> '') and (Problem[Length(Problem)] = ':') do SetLength(Problem, Length(Problem) - 1);
        Problem := Format(rsSigningKeyNotAsked, [Site, WithStop(Problem)]);
        Exit;
      end;
    end;
    if Status = 404 then Problem := Format(rsNoSigningKeyServed, [Site])
    else if Status <> 200 then Problem := Format(rsSigningKeyNotSent, [Site, Status])
    else if not IsSiteKey(Body.DataString) then Problem := Format(rsSigningKeyNotOne, [Site])
    else
      Result := CleanKey(Body.DataString);
  finally
    Body.Free;
  end;
end;

constructor TCatalogEntry.Create;
begin
  inherited Create;
  Offered := True;
  Programs := -1;
  Packages := TObjectList.Create(True);
end;

destructor TCatalogEntry.Destroy;
begin
  Results.Free;
  Packages.Free;
  inherited Destroy;
end;

function TCatalogEntry.Identity: string;
begin
  Result := Site + '|' + Key;
end;

function TCatalogEntry.IsApplication: boolean;
begin
  Result := Kind = 'application';
end;

function CategoryTitle(const Name: string): string;
const
  // The site's name, then the one shown.
  Titles: array[0..7] of string = ('DataControls', 'Data controls', 'GUIContainers', 'GUI containers', 'LazIDEPlugins', 'IDE plugins',
    'ListViews and TreeViews', 'List views and tree views');
var
  I: integer;
begin
  Result := Trim(Name);
  I := 0;
  while I < High(Titles) do
  begin
    if SameText(Result, Titles[I]) then Exit(Titles[I + 1]);
    Inc(I, 2);
  end;
end;

function TCatalogEntry.CategoryNames: TStringArray;
var
  Part: string;
  N: integer;
begin
  Result := nil;
  N := 0;
  for Part in Categories.Split([',']) do
    if Trim(Part) <> '' then
    begin
      SetLength(Result, N + 1);
      Result[N] := CategoryTitle(Part);
      Inc(N);
    end;
end;

function TCatalogEntry.InCategory(const Wanted: string): boolean;
var
  Part: string;
begin
  Result := False;
  for Part in CategoryNames do
    if SameText(Part, CategoryTitle(Wanted)) then Exit(True);
end;

function TCatalogEntry.Mark: string;
begin
  if Offered then Result := ''
  else
    Result := ' ' + rsNotReviewedMark;
end;

{ "A", "A and B", "A, B and C". }
function JoinedNames(const Names: TStringArray): string;
var
  I: integer;
begin
  Result := '';
  for I := 0 to High(Names) do
    if I = 0 then Result := Names[I]
    else if I = High(Names) then Result := Format(rsNameListPair, [Result, Names[I]])
    else
      Result := Format(rsNameListNext, [Result, Names[I]]);
end;

function TCatalogEntry.ScanText: string;
var
  Clean, Failed, Found: TStringArray;
  Scan: TArchiveScan;
  Latest, When: TDateTime;
  Words: string;
  Months: array[1..12] of string;

  procedure Add(var Names: TStringArray; const Name: string);
  begin
    SetLength(Names, Length(Names) + 1);
    Names[High(Names)] := Name;
  end;

begin
  Clean := nil;
  Failed := nil;
  Found := nil;
  Latest := 0;
  for Scan in Scans do
    if Scan.Outcome = 'clean' then
    begin
      Add(Clean, Scan.Scanner);
      if TryISO8601ToDate(Scan.When, When, True) and (When > Latest) then Latest := When;
    end
    else if Scan.Outcome = 'error' then Add(Failed, Scan.Scanner)
    else
      Add(Found, Scan.Scanner);
  Result := '';
  if Found <> nil then Result := Format(rsScanFoundMalware, [JoinedNames(Found)]);
  if Clean <> nil then
  begin
    if Latest > 0 then
    begin
      Months[1] := rsMonthJan;
      Months[2] := rsMonthFeb;
      Months[3] := rsMonthMar;
      Months[4] := rsMonthApr;
      Months[5] := rsMonthMay;
      Months[6] := rsMonthJun;
      Months[7] := rsMonthJul;
      Months[8] := rsMonthAug;
      Months[9] := rsMonthSep;
      Months[10] := rsMonthOct;
      Months[11] := rsMonthNov;
      Months[12] := rsMonthDec;
      Words := Format(rsScanDate, [DayOf(Latest), Months[MonthOf(Latest)], YearOf(Latest)]);
      Words := Format(rsScannedCleanOn, [JoinedNames(Clean), Words]);
    end
    else
      Words := Format(rsScannedClean, [JoinedNames(Clean)]);
    Result := Trim(Result + ' ' + Words);
  end;
  if Failed <> nil then Result := Trim(Result + ' ' + Format(rsScanIncomplete, [JoinedNames(Failed)]));
  if Result = '' then Result := rsNotScannedYet;
end;

function TCatalogEntry.ProgramsAllNamed: boolean;
begin
  Result := (Programs = Length(ProgramFiles)) and (Length(ProgramFiles) <= 2);
end;

function TCatalogEntry.ProgramsText: string;
begin
  Result := '';
  if Programs <= 0 then Exit;
  if ProgramsAllNamed and (ProgramFiles <> nil) then
    if Programs = 1 then Result := Format(rsContainsOneProgramFileNamed, [ProgramFiles[0]])
    else
      Result := Format(rsContainsProgramFilesNamed, [Programs, string.Join(', ', ProgramFiles)])
  else if (ProgramFiles <> nil) and (Programs > 1) then Result := Format(rsContainsProgramFilesFirst, [Programs, ProgramFiles[0]])
  else if Programs = 1 then Result := rsContainsOneProgramFile
  else
    Result := Format(rsContainsProgramFiles, [Programs]);
end;

procedure ReadArchiveFacts(E: TCatalogEntry; Release: TJSONObject);
const
  // The site sends the first 20 paths.
  MostFiles = 100;
var
  List: TJSONArray;
  Item: TJSONData;
  Scan: TArchiveScan;
  I: integer;
begin
  E.Scans := nil;
  E.Programs := -1;
  E.ProgramFiles := nil;
  List := TJSONArray(Release.Find('scans', jtArray));
  if List <> nil then
    for I := 0 to List.Count - 1 do
    begin
      if not (List[I] is TJSONObject) then Continue;
      Scan.Scanner := Trim(Printable(TJSONObject(List[I]).Get('scanner', '')));
      Scan.Version := Printable(TJSONObject(List[I]).Get('version', ''));
      Scan.Outcome := LowerCase(TJSONObject(List[I]).Get('result', ''));
      Scan.When := Printable(TJSONObject(List[I]).Get('when', ''));
      // A result of another kind is not understood: it counts as no scan.
      if (Scan.Scanner = '') or not AnsiMatchStr(Scan.Outcome, ['clean', 'error', 'found']) then Continue;
      SetLength(E.Scans, Length(E.Scans) + 1);
      E.Scans[High(E.Scans)] := Scan;
    end;
  Item := Release.Find('programs', jtNumber);
  if (Item <> nil) and (TJSONNumber(Item).NumberType <> ntFloat) and (Item.AsInt64 >= 0) then E.Programs := Item.AsInt64;
  if E.Programs < 0 then Exit;
  List := TJSONArray(Release.Find('program_files', jtArray));
  if List <> nil then
    for I := 0 to List.Count - 1 do
      if (List[I].JSONType = jtString) and (Trim(List[I].AsString) <> '') and (Length(E.ProgramFiles) < MostFiles) then
      begin
        SetLength(E.ProgramFiles, Length(E.ProgramFiles) + 1);
        E.ProgramFiles[High(E.ProgramFiles)] := Printable(List[I].AsString);
      end;
  if E.Programs < Length(E.ProgramFiles) then E.Programs := Length(E.ProgramFiles);
end;

procedure TCatalogEntry.ResultLines(Lines: TStrings);
var
  I, N: integer;
  O: TJSONObject;
  Where, Outcome: string;
begin
  if Results = nil then Exit;
  for I := 0 to Results.Count - 1 do
  begin
    if not (Results[I] is TJSONObject) then Continue;
    O := TJSONObject(Results[I]);
    Where := Printable(EnvironmentText(O.Find('environment')));
    for Outcome in ['built', 'failed'] do
    begin
      N := O.Get(Outcome, 0);
      if (Outcome = 'built') and (N = 1) then Lines.Add(Format(rsBuiltOnOneReport, [Where]))
      else if (Outcome = 'built') and (N > 1) then Lines.Add(Format(rsBuiltOnReports, [Where, N]))
      else if N = 1 then Lines.Add(Format(rsFailedOnOneReport, [Where]))
      else if N > 1 then Lines.Add(Format(rsFailedOnReports, [Where, N]));
    end;
  end;
end;

function TCatalogEntry.ToJSON: TJSONObject;
var
  A, R: TJSONArray;
  P: TCatalogPackage;
  Q: TRequirement;
  Scan: TArchiveScan;
  S: string;
  O, L: TJSONObject;
  I: integer;
begin
  Result := TJSONObject.Create(['site', Site, 'id', ID, 'key', Key, 'name', Name, 'title', Title, 'summary', Summary, 'url', URL, 'forge',
    Forge, 'license', License, 'categories', Categories, 'page', Page, 'offered', Offered, 'stars', Stars, 'ratings', Ratings, 'rating',
    Rating, 'interest', Interest, 'installs', Installs, 'requests', Requests]);
  if Kind <> '' then Result.Add('kind', Kind);
  L := TJSONObject.Create(['tag', Tag, 'commit', Commit, 'released', Released, 'zip', ZipURL, 'size', Size, 'sha256', SHA256, 'moved', Moved]);
  Result.Add('latest', L);
  if Upstream <> '' then L.Add('upstream', Upstream);
  if Results <> nil then L.Add('results', Results.Clone);
  // As the site gives them: absent when not scanned or not counted.
  if Scans <> nil then
  begin
    R := TJSONArray.Create;
    L.Add('scans', R);
    for Scan in Scans do R.Add(TJSONObject.Create(['scanner', Scan.Scanner, 'version', Scan.Version, 'result', Scan.Outcome, 'when', Scan.When]));
  end;
  if Programs >= 0 then
  begin
    L.Add('programs', Programs);
    R := TJSONArray.Create;
    L.Add('program_files', R);
    for S in ProgramFiles do R.Add(S);
  end;
  A := TJSONArray.Create;
  L.Add('packages', A);
  for I := 0 to Packages.Count - 1 do
  begin
    P := TCatalogPackage(Packages[I]);
    O := TJSONObject.Create(['file', P.Filename, 'path', P.Path, 'name', P.Name, 'version', P.Version, 'kind', P.Kind, 'description',
      P.Description, 'author', P.Author, 'license', P.License, 'units', P.Units]);
    A.Add(O);
    // As the site says it: absent when it names no homes.
    case P.Home of
      phHome: O.Add('home', True);
      phCopy: O.Add('home', False);
      else
        ;
    end;
    if P.HomeKey <> '' then O.Add('home_key', P.HomeKey);
    R := TJSONArray.Create;
    O.Add('requires', R);
    for Q in P.Requires do R.Add(TJSONObject.Create(['name', Q.Name, 'min', Q.Minimum]));
  end;
end;

constructor TReadmes.Create;
begin
  inherited Create;
  FItems := TStringList.Create;
  FItems.OwnsObjects := True;
end;

destructor TReadmes.Destroy;
begin
  FItems.Free;
  inherited Destroy;
end;

function TReadmes.Get(E: TCatalogEntry; Fetcher: TFetcher): TReadme;
var
  N, Status: integer;
  Body: TStringStream;
  Data: TJSONData;
  ETag: string;
begin
  N := FItems.IndexOf(E.Identity);
  if N >= 0 then Exit(TReadme(FItems.Objects[N]));
  Data := nil;
  Body := TStringStream.Create('');
  try
    Status := Fetcher.Fetch(E.Site + '/api/catalog/' + IntToStr(E.ID) + '/readme', '', Body, ReadmeLimit, ETag);
    if Status <> 200 then raise EPkgError.CreateStatus(Status, Format(rsReadmeRequestFailed, [Status]));
    try
      Data := GetJSON(Body.DataString);
    except
      on EJSON do raise EPkgError.Create(rsReadmeNotJSON);
      on EParserError do raise EPkgError.Create(rsReadmeNotJSON);
    end;
    if not (Data is TJSONObject) then raise EPkgError.Create(rsReadmeNotJSONObject);
    Result := TReadme.Create;
    FItems.AddObject(E.Identity, Result);
    Result.Markdown := TJSONObject(Data).Get('markdown', '');
    Result.URL := TJSONObject(Data).Get('url', '');
    Result.Fetched := TJSONObject(Data).Get('fetched', '');
  finally
    Data.Free;
    Body.Free;
  end;
end;

constructor TCatalog.Create;
begin
  inherited Create;
  Entries := TObjectList.Create(True);
  Skipped := TStringList.Create;
  Withdrawn := TJSONArray.Create;
  Removed := TStringList.Create;
  Homes := TStringList.Create;
  Expires := TStringList.Create;
  NoHomes := TStringList.Create;
  HomeSites := TStringList.Create;
end;

function TCatalog.IsWithdrawn(const Site, Key, Commit: string; out Note, When: string): boolean;
var
  I: integer;
  O: TJSONObject;
  Theirs, Ours: string;
begin
  Result := False;
  Note := '';
  When := '';
  Ours := LowerCase(Commit);
  if Ours = '' then Exit;
  for I := 0 to Withdrawn.Count - 1 do
  begin
    O := Withdrawn.Objects[I];
    Theirs := O.Get('commit', '');
    if (O.Get('site', '') = Site) and (O.Get('key', '') = Key) and ((Pos(Theirs, Ours) = 1) or (Pos(Ours, Theirs) = 1)) then
    begin
      Note := O.Get('note', '');
      When := O.Get('when', '');
      Exit(True);
    end;
  end;
end;

function TCatalog.IsRemoved(const Site, Key: string): boolean;
begin
  Result := Removed.IndexOf(Site + #9 + Key) >= 0;
end;

destructor TCatalog.Destroy;
begin
  HomeSites.Free;
  NoHomes.Free;
  Expires.Free;
  Homes.Free;
  Removed.Free;
  Withdrawn.Free;
  Entries.Free;
  Skipped.Free;
  inherited Destroy;
end;

// Text that is only shown: control characters become visible codes.
function Shown(O: TJSONObject; const Member: string): string;
begin
  Result := Printable(O.Get(Member, ''));
end;

// A name that is typed, compared or sent: one with control characters is refused with Refusal.
function Plain(O: TJSONObject; const Member, Refusal: string): string;
begin
  Result := O.Get(Member, '');
  if HasControls(Result) then raise EPkgError.Create(Refusal);
end;

function IsHex(const S: string; Least, Most: integer): boolean;
var
  C: char;
begin
  Result := (Length(S) >= Least) and (Length(S) <= Most);
  for C in S do if not (C in ['0'..'9', 'a'..'f', 'A'..'F']) then Result := False;
end;

procedure ReadPackages(E: TCatalogEntry; Packages: TJSONArray);
var
  Requires: TJSONArray;
  PO, RO: TJSONObject;
  P: TCatalogPackage;
  J, K: integer;
begin
  for J := 0 to Packages.Count - 1 do
  begin
    if not (Packages[J] is TJSONObject) then raise EPkgError.Create(rsInvalidPackage);
    PO := TJSONObject(Packages[J]);
    P := TCatalogPackage.Create;
    E.Packages.Add(P);
    P.Entry := E;
    P.Filename := PO.Get('file', '');
    P.Path := PO.Get('path', '');
    P.Name := Plain(PO, 'name', rsControlInPackageName);
    P.Version := PO.Get('version', '');
    P.Kind := PO.Get('kind', 2);
    P.Units := PO.Get('units', int64(0));
    P.Description := Shown(PO, 'description');
    P.Author := Shown(PO, 'author');
    P.License := Shown(PO, 'license');
    // Absent on sites that do not name homes.
    if PO.Find('home', jtBoolean) <> nil then
      if PO.Booleans['home'] then P.Home := phHome
      else
        P.Home := phCopy;
    if (P.Name = '') or (P.Filename = '') then raise EPkgError.Create(rsPackageNeedsNameAndFile);
    if (Pos('/', P.Name) > 0) or (Pos('\', P.Name) > 0) then raise EPkgError.Create(rsPathSeparatorInPackageName);
    SafeRelative(P.Path, True);
    SafeComponent(P.Filename);
    if ExtractFileExt(LowerCase(P.Filename)) <> '.lpk' then raise EPkgError.Create(rsPackageFileMustBeLpk);
    if (P.Kind < 0) or (P.Kind > 3) then raise EPkgError.Create(rsInvalidPackageKind);
    CompareVersions(P.Version, '');
    Requires := PO.Get('requires', TJSONArray(nil));
    if Requires <> nil then
    begin
      SetLength(P.Requires, Requires.Count);
      for K := 0 to Requires.Count - 1 do
      begin
        if not (Requires[K] is TJSONObject) then raise EPkgError.Create(rsInvalidDependency);
        RO := TJSONObject(Requires[K]);
        P.Requires[K].Name := Plain(RO, 'name', rsControlInDependencyName);
        if P.Requires[K].Name = '' then raise EPkgError.Create(rsDependencyNeedsName);
        if (Pos('/', P.Requires[K].Name) > 0) or (Pos('\', P.Requires[K].Name) > 0) then
          raise EPkgError.Create(rsPathSeparatorInDependencyName);
        P.Requires[K].Minimum := RO.Get('min', '');
        CompareVersions(P.Requires[K].Minimum, '');
      end;
    end;
  end;
end;

{ The home key of Name in Lines of site, tab, name, tab, key, '' when none. }
function HomeIn(Lines: TStrings; const Site, Name: string): string;
var
  Line, Start: string;
begin
  Result := '';
  Start := Site + #9 + LowerCase(Name) + #9;
  for Line in Lines do
    if Pos(Start, Line) = 1 then Exit(Copy(Line, Length(Start) + 1, MaxInt));
end;

function TCatalog.HomeOf(const Name, Prefer: string; out HomeSite: string): string;
var
  Line: string;
  Parts: TStringArray;
begin
  HomeSite := '';
  Result := '';
  if Prefer <> '' then Result := HomeIn(Homes, Prefer, Name);
  if Result <> '' then
  begin
    HomeSite := Prefer;
    Exit;
  end;
  for Line in Homes do
  begin
    Parts := Line.Split([#9]);
    if (Length(Parts) = 3) and (Parts[1] = LowerCase(Name)) then
    begin
      HomeSite := Parts[0];
      Exit(Parts[2]);
    end;
  end;
end;

function TCatalog.NoHomeAt(const Name, Prefer: string): string;
var
  Line, Wanted: string;
begin
  Wanted := #9 + LowerCase(Name);
  if (Prefer <> '') and (NoHomes.IndexOf(Prefer + Wanted) >= 0) then Exit(Prefer);
  for Line in NoHomes do
    if AnsiEndsStr(Wanted, Line) and (Pos(#9, Line) = Length(Line) - Length(Wanted) + 1) then Exit(Copy(Line, 1, Pos(#9, Line) - 1));
  Result := '';
end;

function TCatalog.UndecidedAt(const Name, Prefer: string): string;
var
  I, J: integer;
  E: TCatalogEntry;
begin
  Result := '';
  for I := 0 to Entries.Count - 1 do
  begin
    E := TCatalogEntry(Entries[I]);
    if (HomeSites.IndexOf(E.Site) < 0) or ((Result <> '') and (E.Site <> Prefer)) then Continue;
    if (HomeIn(Homes, E.Site, Name) <> '') or (NoHomes.IndexOf(E.Site + #9 + LowerCase(Name)) >= 0) then Continue;
    for J := 0 to E.Packages.Count - 1 do
      if SameText(TCatalogPackage(E.Packages[J]).Name, Name) then
      begin
        Result := E.Site;
        if E.Site = Prefer then Exit;
        Break;
      end;
  end;
end;

function TCatalog.IsStale(const Site: string): boolean;
var
  Line: string;
  When: TDateTime;
begin
  Result := False;
  for Line in Expires do
    if (Pos(Site + #9, Line) = 1) and TryISO8601ToDate(Copy(Line, Length(Site) + 2, MaxInt), When, True) then
      Exit(When < LocalTimeToUniversal(Now));
end;

procedure TCatalog.Parse(const Text, Site: string; Signed: boolean);
var
  Root: TJSONData;
  Items: TJSONArray;
  O: TJSONObject;
  E: TCatalogEntry;
  I: integer;
  Temp: TObjectList;
  Left, SiteHomes, SiteNoHomes: TStringList;
  Keys, Folders: TFPStringHashTable;
  Name, Here: string;
  HomeMap: TJSONObject;
  NoHomeList: TJSONArray;
  J: integer;
  P: TCatalogPackage;
  Ends: TDateTime;

{ One entry of the index.  Raises when it cannot be used. }
  procedure ReadEntry(O: TJSONObject);
  var
    Packages: TJSONArray;
    L: TJSONObject;
  begin
    E.Site := NormalizeSite(Site);
    E.ID := O.Get('id', int64(0));
    E.Key := Plain(O, 'key', rsControlInKey);
    E.Name := Plain(O, 'name', rsControlInName);
    E.Title := Shown(O, 'title');
    E.Summary := Shown(O, 'summary');
    E.URL := Shown(O, 'url');
    E.Forge := Shown(O, 'forge');
    E.License := Shown(O, 'license');
    E.Categories := Shown(O, 'categories');
    E.Page := Shown(O, 'page');
    E.Offered := O.Get('offered', True);
    // Absent from older sites: then the kind is not known.
    E.Kind := LowerCase(Trim(Shown(O, 'kind')));
    E.Stars := O.Get('stars', int64(0));
    E.Ratings := O.Get('ratings', int64(0));
    E.Interest := O.Get('interest', int64(0));
    E.Rating := Shown(O, 'rating');
    E.Installs := O.Get('installs', int64(0));
    E.Requests := O.Get('requests', int64(0));
    if (E.Key = '') or (E.Name = '') then raise EPkgError.Create(rsEntryNeedsKeyAndName);
    if Keys.Find(E.Key) <> nil then raise EPkgError.CreateFmt(rsDuplicateCatalogEntry, [E.Identity]);
    L := O.Get('latest', TJSONObject(nil));
    if L = nil then Exit;
    E.Tag := Plain(L, 'tag', rsControlInTag);
    E.Commit := L.Get('commit', '');
    E.Released := Shown(L, 'released');
    E.ZipURL := Plain(L, 'zip', rsControlInArchiveAddress);
    E.Upstream := Plain(L, 'upstream', rsControlInUpstreamAddress);
    E.Size := L.Get('size', int64(0));
    E.SHA256 := L.Get('sha256', '');
    E.Moved := L.Get('moved', False);
    if not IsHex(E.Commit, 12, 64) then raise EPkgError.Create(rsCommitNotHex);
    if E.SHA256 = '' then raise EPkgError.Create(rsNoArchiveChecksum);
    if not IsHex(E.SHA256, 64, 64) then raise EPkgError.Create(rsChecksumMalformed);
    if L.Get('results', TJSONArray(nil)) <> nil then E.Results := TJSONArray(L.Arrays['results'].Clone);
    ReadArchiveFacts(E, L);
    Packages := L.Get('packages', TJSONArray(nil));
    if Packages = nil then Exit;
    ReadPackages(E, Packages);
  end;

begin
  if Length(Text) > IndexLimit then raise EPkgError.Create(rsIndexExceedsSizeCap);
  Root := GetJSON(Text);
  Here := NormalizeSite(Site);
  Temp := TObjectList.Create(True);
  Left := TStringList.Create;
  SiteHomes := TStringList.Create;
  SiteNoHomes := TStringList.Create;
  // Hash tables: a key or folder is looked up without reading every entry.
  Keys := TFPStringHashTable.Create;
  Folders := TFPStringHashTable.Create;
  try
    if not (Root is TJSONObject) then raise EPkgError.Create(rsIndexNotJSONObject);
    O := TJSONObject(Root);
    if O.Get('format', 0) > 1 then raise EPkgError.CreateFmt(rsCatalogFormatTooNew, [ProductName]);
    if O.Get('format', 0) <> 1 then raise EPkgError.Create(rsCatalogFormatMustBe1);
    // A signed index without an end to its time could be sent again forever.
    if Signed and ((O.Find('expires', jtString) = nil) or not TryISO8601ToDate(O.Strings['expires'], Ends, True)) then
      raise ESignature.CreateFmt(rsIndexWithoutExpiry, [Here]);
    Items := O.Get('entries', TJSONArray(nil));
    if Items = nil then raise EPkgError.Create(rsCatalogHasNoEntries);
    for I := 0 to Items.Count - 1 do
    begin
      if not (Items[I] is TJSONObject) then raise EPkgError.Create(rsInvalidCatalogEntry);
      E := TCatalogEntry.Create;
      Temp.Add(E);
      // An entry that cannot be used is left out. It does not cost the whole index.
      try
        ReadEntry(TJSONObject(Items[I]));
        Keys.Add(E.Key, '');
        // Two entries of a site never share a folder, also on a disk that ignores case.
        E.Folder := FolderName(E.Name, E.ID);
        if Folders.Find(LowerCase(E.Folder)) <> nil then E.Folder := Copy(E.Folder, 1, 80) + '-' + IntToStr(E.ID);
        while Folders.Find(LowerCase(E.Folder)) <> nil do E.Folder := E.Folder + '-';
        Folders.Add(LowerCase(E.Folder), '');
      except
        on X: EPkgError do
        begin
          Name := TJSONObject(Items[I]).Get('name', '');
          if Name = '' then Name := TJSONObject(Items[I]).Get('key', '?');
          Left.Add(NormalizeSite(Site) + #9 + Printable(Name) + ': ' + Printable(X.Message));
          Temp.Delete(Temp.Count - 1);
        end;
      end;
    end;
    // The homes: the index's map, and a package the index marks as its home.
    HomeMap := O.Get('homes', TJSONObject(nil));
    if HomeMap <> nil then
      for I := 0 to HomeMap.Count - 1 do
        if (HomeMap.Items[I].JSONType = jtString) and (HomeMap.Items[I].AsString <> '') and not HasControls(HomeMap.Names[I]) and not
          HasControls(HomeMap.Items[I].AsString) then
          SiteHomes.Add(Here + #9 + LowerCase(HomeMap.Names[I]) + #9 + HomeMap.Items[I].AsString);
    // The names the site decided have no home.
    NoHomeList := O.Get('nohome', TJSONArray(nil));
    if NoHomeList <> nil then
      for I := 0 to NoHomeList.Count - 1 do
        if (NoHomeList.Items[I].JSONType = jtString) and not HasControls(NoHomeList.Items[I].AsString) then
          SiteNoHomes.Add(Here + #9 + LowerCase(NoHomeList.Items[I].AsString));
    for I := 0 to Temp.Count - 1 do
      for J := 0 to TCatalogEntry(Temp[I]).Packages.Count - 1 do
      begin
        P := TCatalogPackage(TCatalogEntry(Temp[I]).Packages[J]);
        if (P.Home = phHome) and (HomeIn(SiteHomes, Here, P.Name) = '') then
          SiteHomes.Add(Here + #9 + LowerCase(P.Name) + #9 + P.Entry.Key);
      end;
    for I := 0 to Temp.Count - 1 do
      for J := 0 to TCatalogEntry(Temp[I]).Packages.Count - 1 do
      begin
        P := TCatalogPackage(TCatalogEntry(Temp[I]).Packages[J]);
        P.HomeKey := HomeIn(SiteHomes, Here, P.Name);
        if (P.Home = phUnknown) and (P.HomeKey <> '') then
          if P.HomeKey = P.Entry.Key then P.Home := phHome
          else
            P.Home := phCopy;
        // Not a home, and no other project is one: not a copy either.
        if (P.Home = phCopy) and (P.HomeKey = '') then P.Home := phUnknown;
      end;
    for I := Homes.Count - 1 downto 0 do
      if Pos(Here + #9, Homes[I]) = 1 then Homes.Delete(I);
    Homes.AddStrings(SiteHomes);
    for I := NoHomes.Count - 1 downto 0 do
      if Pos(Here + #9, NoHomes[I]) = 1 then NoHomes.Delete(I);
    NoHomes.AddStrings(SiteNoHomes);
    if HomeSites.IndexOf(Here) >= 0 then HomeSites.Delete(HomeSites.IndexOf(Here));
    if O.Find('homes', jtObject) <> nil then HomeSites.Add(Here);
    for I := Expires.Count - 1 downto 0 do
      if Pos(Here + #9, Expires[I]) = 1 then Expires.Delete(I);
    if O.Find('expires', jtString) <> nil then Expires.Add(Here + #9 + O.Strings['expires']);
    for I := Entries.Count - 1 downto 0 do
      if TCatalogEntry(Entries[I]).Site = NormalizeSite(Site) then Entries.Delete(I);
    // The entries change owner in one pass.
    Temp.OwnsObjects := False;
    for I := 0 to Temp.Count - 1 do Entries.Add(Temp[I]);
    Temp.Clear;
    Temp.OwnsObjects := True;
    for I := Skipped.Count - 1 downto 0 do
      if Pos(NormalizeSite(Site) + #9, Skipped[I]) = 1 then Skipped.Delete(I);
    Skipped.AddStrings(Left);
    // What the site pulled or no longer offers replaces what it said before.
    for I := Withdrawn.Count - 1 downto 0 do
      if Withdrawn.Objects[I].Get('site', '') = NormalizeSite(Site) then Withdrawn.Delete(I);
    for I := Removed.Count - 1 downto 0 do
      if Pos(NormalizeSite(Site) + #9, Removed[I]) = 1 then Removed.Delete(I);
    Items := TJSONObject(Root).Get('withdrawn', TJSONArray(nil));
    if Items <> nil then
      for I := 0 to Items.Count - 1 do
        if (Items[I] is TJSONObject) and IsHex(TJSONObject(Items[I]).Get('commit', ''), 7, 64) and (TJSONObject(Items[I]).Get('key', '') <> '') then
          Withdrawn.Add(TJSONObject.Create(['site', NormalizeSite(Site), 'key', Printable(TJSONObject(Items[I]).Get('key', '')), 'commit',
            LowerCase(TJSONObject(Items[I]).Get('commit', '')), 'tag', Shown(TJSONObject(Items[I]), 'tag'), 'note', Shown(TJSONObject(Items[I]), 'note'),
            'when', Shown(TJSONObject(Items[I]), 'when')]));
    Items := TJSONObject(Root).Get('removed', TJSONArray(nil));
    if Items <> nil then
      for I := 0 to Items.Count - 1 do
        if Items[I].JSONType = jtString then Removed.Add(NormalizeSite(Site) + #9 + Items[I].AsString);
  finally
    Folders.Free;
    Keys.Free;
    SiteNoHomes.Free;
    SiteHomes.Free;
    Left.Free;
    Temp.Free;
    Root.Free;
  end;
end;

{ A JSON answer of a site route, or an error that names the route.  With
  SignedBy, the answer must carry the signature of the key kept for that
  site, unless the site is allowed without a key. }
function FetchJSON(const Address, What: string; Fetcher: TFetcher; const SignedBy: string = ''): TJSONData;
var
  Body: TStringStream;
  Status: integer;
  ETag, Text, Key: string;
begin
  Result := nil;
  Body := TStringStream.Create('');
  try
    Fetcher.AcceptGzip := True;
    try
      Status := Fetcher.Fetch(Address, '', Body, AnswerLimit, ETag);
    finally
      Fetcher.AcceptGzip := False;
    end;
    if Status <> 200 then raise EPkgError.CreateFmt(rsRouteRequestFailed, [What, Status]);
    Text := Uncompressed(Body.DataString, Fetcher.Header('Content-Encoding'), AnswerLimit);
    // Nothing of a signed answer is read before its signature is checked.
    if SignedBy <> '' then
    begin
      Key := SiteKey(SignedBy);
      if Key <> '' then
      begin
        if not SignatureMatches(Text, Fetcher.Header('X-Catalog-Signature'), Key) then
          raise ESignature.CreateFmt(rsAnswerSignatureMismatch, [What, SignedBy, KeyFingerprint(Key)]);
      end
      else if not SiteAllowsUnsigned(SignedBy) then
        raise ESignature.CreateFmt(rsAnswerWithoutKey, [What, SignedBy]);
    end;
    try
      Result := GetJSON(Text);
    except
      on EJSON do raise EPkgError.CreateFmt(rsRouteAnswerNotJSON, [What]);
      on EParserError do raise EPkgError.CreateFmt(rsRouteAnswerNotJSON, [What]);
    end;
  finally
    Body.Free;
  end;
end;

function FetchReleases(E: TCatalogEntry; Fetcher: TFetcher): TJSONObject;
var
  Data: TJSONData;
  List, Packages: TJSONArray;
  I: integer;
  Member: string;
  R, Row: TJSONObject;
begin
  if E.ID <= 0 then raise EPkgError.CreateFmt(rsNoNumberForReleases, [E.Name]);
  Data := FetchJSON(E.Site + '/api/catalog/' + IntToStr(E.ID) + '/releases', 'releases', Fetcher, E.Site);
  try
    if not (Data is TJSONObject) then raise EPkgError.Create(rsReleasesNotJSONObject);
    Result := TJSONObject.Create(['offered', TJSONObject(Data).Get('offered', True), 'releases', TJSONArray.Create]);
    List := TJSONObject(Data).Get('releases', TJSONArray(nil));
    if List = nil then Exit;
    for I := 0 to List.Count - 1 do
    begin
      if not (List[I] is TJSONObject) then Continue;
      R := TJSONObject(List[I]);
      // A release with a commit that is not one, or control characters in what is typed, is left out.
      if not IsHex(R.Get('commit', ''), 7, 64) or HasControls(R.Get('tag', '')) or HasControls(R.Get('zip', '')) or HasControls(R.Get('upstream', '')) then Continue;
      Row := TJSONObject.Create(['tag', R.Get('tag', ''), 'commit', LowerCase(R.Get('commit', '')), 'released', Shown(R, 'released'), 'zip',
        R.Get('zip', ''), 'size', R.Get('size', int64(0)), 'sha256', LowerCase(R.Get('sha256', '')), 'moved', R.Get('moved', False),
        'withdrawn', R.Get('withdrawn', False), 'withdrawn_note', Shown(R, 'withdrawn_note')]);
      if R.Get('upstream', '') <> '' then Row.Add('upstream', R.Get('upstream', ''));
      // The scans and program files, read by ReleaseEntry.
      for Member in ['scans', 'programs', 'program_files'] do
        if R.Find(Member) <> nil then Row.Add(Member, R.Find(Member).Clone);
      Packages := R.Get('packages', TJSONArray(nil));
      if Packages <> nil then Row.Add('packages', Packages.Clone)
      else
        Row.Add('packages', TJSONArray.Create);
      // Only a release whose archive the site has read can be installed.
      Row.Add('installable', (Row.Get('size', int64(0)) > 0) and IsHex(Row.Get('sha256', ''), 64, 64) and (Row.Get('zip', '') <> '') and
        IsHex(Row.Get('commit', ''), 12, 64));
      Result.Arrays['releases'].Add(Row);
    end;
  finally
    Data.Free;
  end;
end;

function ReleaseEntry(E: TCatalogEntry; Release: TJSONObject): TCatalogEntry;
begin
  Result := TCatalogEntry.Create;
  try
    Result.Site := E.Site;
    Result.Key := E.Key;
    Result.Name := E.Name;
    Result.Folder := E.Folder;
    Result.ID := E.ID;
    Result.Title := E.Title;
    Result.Summary := E.Summary;
    Result.URL := E.URL;
    Result.License := E.License;
    Result.Offered := E.Offered;
    Result.Kind := E.Kind;
    Result.Tag := Release.Get('tag', '');
    Result.Commit := Release.Get('commit', '');
    Result.Released := Release.Get('released', '');
    Result.ZipURL := Release.Get('zip', '');
    Result.Upstream := Release.Get('upstream', '');
    Result.Size := Release.Get('size', int64(0));
    Result.SHA256 := Release.Get('sha256', '');
    Result.Moved := Release.Get('moved', False);
    if not IsHex(Result.Commit, 12, 64) then raise EPkgError.Create(rsCommitNotHex);
    if not IsHex(Result.SHA256, 64, 64) or (Result.Size <= 0) or (Result.ZipURL = '') then
      raise EPkgError.CreateFmt(rsNoArchiveDataForRelease, [Printable(Result.Tag), E.Name]);
    if HasControls(Result.Tag) or HasControls(Result.ZipURL) then raise EPkgError.Create(rsControlInRelease);
    ReadArchiveFacts(Result, Release);
    if Release.Get('packages', TJSONArray(nil)) <> nil then ReadPackages(Result, Release.Arrays['packages']);
  except
    Result.Free;
    raise;
  end;
end;

function FetchUnits(const Site, Query: string; AllEntries: boolean; Fetcher: TFetcher): TJSONArray;
var
  Data: TJSONData;
  Address: string;
  I: integer;
  O, EO: TJSONObject;
begin
  Address := Site + '/api/catalog/units?q=' + URLEncoded(Query);
  if AllEntries then Address := Address + '&scope=all';
  Data := FetchJSON(Address, 'units', Fetcher);
  try
    if not (Data is TJSONArray) then raise EPkgError.Create(rsUnitsNotJSONArray);
    Result := TJSONArray.Create;
    for I := 0 to Data.Count - 1 do
    begin
      if (Result.Count >= 50) or not (Data.Items[I] is TJSONObject) then Continue;
      O := TJSONObject(Data.Items[I]);
      EO := O.Get('entry', TJSONObject(nil));
      if EO = nil then Continue;
      Result.Add(TJSONObject.Create(['unit', Shown(O, 'unit'), 'package', Shown(O, 'package'), 'site', Site, 'entry',
        TJSONObject.Create(['id', EO.Get('id', int64(0)), 'key', Shown(EO, 'key'), 'name', Shown(EO, 'name'), 'offered', EO.Get('offered', True)])]));
    end;
  finally
    Data.Free;
  end;
end;

function CountInstall(E: TCatalogEntry; Fetcher: TFetcher): boolean;
var
  Answer: string;
  Data: TJSONData;
begin
  Result := False;
  if (E.ID <= 0) or (E.Site = '') then Exit;
  if Fetcher.PostForm(E.Site + '/api/catalog/' + IntToStr(E.ID) + '/installed', 'commit=' + URLEncoded(E.Commit), Answer) <> 200 then Exit;
  try
    Data := GetJSON(Answer);
    try
      Result := (Data is TJSONObject) and TJSONObject(Data).Get('counted', False);
    finally
      Data.Free;
    end;
  except
    on Exception do Result := False;
  end;
end;

function CacheFile(const Site: string): string;
begin
  Result := CacheRoot + PathDelim + HashText(Site) + '.json';
end;

procedure TCatalog.LoadCache(const Site: string);
var
  D: TJSONData;
  O: TJSONObject;
begin
  if not FileExists(CacheFile(Site)) then Exit;
  D := ReadJSON(CacheFile(Site));
  try
    if not (D is TJSONObject) then raise EPkgError.Create(rsInvalidCache);
    O := TJSONObject(D);
    // A saved copy must still carry the signature of the kept key.
    if not SavedIsSound(Site, O) then
    begin
      if Assigned(OnLogKind) then OnLogKind(lkWarning, Format(rsSavedIndexNotSigned, [Site]));
      Exit;
    end;
    try
      Parse(O.Get('body', ''), Site, SiteKey(Site) <> '');
    except
      on E: ESignature do
      begin
        if Assigned(OnLogKind) then OnLogKind(lkWarning, E.Message + ' ' + rsSavedIndexLeftOut);
        Exit;
      end;
    end;
    if IsStale(NormalizeSite(Site)) and Assigned(OnLogKind) then OnLogKind(lkWarning, Format(rsSavedIndexStale, [Site]));
  finally
    D.Free;
  end;
end;

function TCatalog.SavedIsSound(const Site: string; Saved: TJSONObject): boolean;
var
  Key: string;
begin
  Key := SiteKey(Site);
  if Key = '' then Result := SiteAllowsUnsigned(Site)
  else
    Result := SignatureMatches(Saved.Get('body', ''), Saved.Get('signature', ''), Key);
end;

{ The saved index of Site with its ETag, when it is sound.  A file that
  cannot be read counts as none. }
function ReadSaved(Catalog: TCatalog; const Site: string; out Body, ETag: string; Warn: boolean): boolean;
var
  D: TJSONData;
begin
  Body := '';
  ETag := '';
  Result := False;
  if not FileExists(CacheFile(Site)) then Exit;
  try
    D := ReadJSON(CacheFile(Site));
  except
    on Exception do Exit;
  end;
  try
    if not (D is TJSONObject) then Exit;
    // A copy saved before the site was checked, or changed since, is not
    // used: the index is asked for in full.
    if not Catalog.SavedIsSound(Site, TJSONObject(D)) then
    begin
      if Warn and (TJSONObject(D).Get('signature', '') <> '') and Assigned(Catalog.OnLogKind) then
        Catalog.OnLogKind(lkWarning, Format(rsSavedIndexNotSigned, [Site]));
      Exit;
    end;
    Body := TJSONObject(D).Get('body', '');
    ETag := TJSONObject(D).Get('etag', '');
    Result := True;
  finally
    D.Free;
  end;
end;

function TCatalog.SavedETag(const Site: string): string;
var
  Body: string;
begin
  ReadSaved(Self, Site, Body, Result, False);
end;

{ An ETag without W/ and quotes, as a query names it. }
function BareETag(const ETag: string): string;
begin
  Result := Trim(ETag);
  if AnsiStartsText('W/', Result) then Delete(Result, 1, 2);
  if (Length(Result) >= 2) and (Result[1] = '"') and (Result[Length(Result)] = '"') then Result := Copy(Result, 2, Length(Result) - 2);
end;

procedure TCatalog.Refresh(const Site: string; Fetcher: TFetcher; AllEntries: boolean);
var
  O: TJSONObject;
  OldETag, NewETag, SigETag, Body, Address, Query, Signature, Key, Served, Problem, Saved: string;
  S, SigText: TStringStream;
  Status: integer;
  HasSaved, Unsigned: boolean;

  procedure Note(Kind: TLogKind; const Text: string);
  begin
    if Assigned(OnLogKind) then OnLogKind(Kind, Text);
  end;

  procedure SayIfStale;
  begin
    if IsStale(NormalizeSite(Site)) then
      Note(lkWarning, Format(rsIndexStale, [Site]));
  end;

  { The new index cannot be trusted: the saved copy stays, and the reason is raised. }
  procedure Refuse(const Why: string);
  begin
    if HasSaved then
    begin
      Parse(Saved, Site, Key <> '');
      SayIfStale;
      raise ESignature.CreateFmt(rsSavedIndexUsed, [Why]);
    end;
    raise ESignature.CreateFmt(rsNothingListedFromSite, [Why]);
  end;

begin
  Key := SiteKey(Site);
  // A kept key is always checked.  Without one, the site must serve a key
  // that signs its index, unless it is set to be used without a key.
  Unsigned := (Key = '') and SiteAllowsUnsigned(Site);
  Served := '';
  if (Key = '') and not Unsigned then
  begin
    Served := FetchSiteKey(Site, Fetcher, Problem);
    if Served = '' then raise ESignature.CreateFmt(rsSiteNeedsKey, [Problem, CommandName, Site]);
  end;
  // The saved copy's ETag is sent only when that copy was checked.
  HasSaved := ReadSaved(Self, Site, Saved, OldETag, True);
  S := TStringStream.Create('');
  try
    Query := '';
    // The whole index includes entries the site has not reviewed.
    if AllEntries then Query := '?scope=all';
    Address := Site + '/catalog-index.json' + Query;
    Fetcher.AcceptGzip := True;
    try
      Status := Fetcher.Fetch(Address, OldETag, S, IndexLimit, NewETag);
    finally
      Fetcher.AcceptGzip := False;
    end;
    if Status = 304 then
    begin
      if not HasSaved or (OldETag = '') then raise EPkgError.Create(rsNotModifiedWithoutCache);
      Parse(Saved, Site, Key <> '');
      SayIfStale;
      Exit;
    end;
    if Status <> 200 then raise EPkgError.CreateFmt(rsIndexRequestFailed, [Status]);
    // The signature is of the bytes before compression.
    Body := Uncompressed(S.DataString, Fetcher.Header('Content-Encoding'), IndexLimit);
    // The header first.  A static copy of the site has the signature of
    // each revision beside the index, named by the revision's ETag.
    Signature := Fetcher.Header('X-Catalog-Signature');
    if (Signature = '') and (BareETag(NewETag) <> '') and not Unsigned then
    begin
      SigText := TStringStream.Create('');
      try
        try
          if Query = '' then Address := Site + '/catalog-index.json.sig?etag=' + URLEncoded(BareETag(NewETag))
          else
            Address := Site + '/catalog-index.json.sig' + Query + '&etag=' + URLEncoded(BareETag(NewETag));
          if Fetcher.Fetch(Address, '', SigText, 4096, SigETag) = 200 then Signature := Trim(SigText.DataString);
        except
          on Exception do Signature := '';
        end;
      finally
        SigText.Free;
      end;
    end;
    if Unsigned then Note(lkWarning, Format(rsIndexUsedUnsignedAllowed, [Site]))
    else if Key = '' then
    begin
      // The first key: kept only when it signs this index, and only when no
      // other program kept one meanwhile.  Then that one decides.
      if not SignatureMatches(Body, Signature, Served) then Refuse(Format(rsIndexNotSignedByServedKey, [Site, KeyFingerprint(Served)]));
      Key := KeepFirstKey(Site, Served);
      if Key = Served then Note(lkSuccess, Format(rsKeptSigningKey, [Site, KeyFingerprint(Key)]))
      else if not SignatureMatches(Body, Signature, Key) then
        Refuse(Format(rsIndexSignatureMismatch, [Site, KeyFingerprint(Key)]));
    end
    else if Signature = '' then Refuse(Format(rsIndexSignatureMissing, [Site]))
    else if not SignatureMatches(Body, Signature, Key) then
      Refuse(Format(rsIndexSignatureMismatch, [Site, KeyFingerprint(Key)]));
    try
      Parse(Body, Site, not Unsigned);
    except
      on E: ESignature do Refuse(E.Message);
    end;
    SayIfStale;
    O := TJSONObject.Create(['etag', NewETag, 'body', Body]);
    try
      if not Unsigned then O.Add('signature', Signature);
      WriteJSON(CacheFile(Site), O);
    finally
      O.Free;
    end;
  finally
    S.Free;
  end;
end;

function TCatalog.HasCategory(const Name: string): boolean;
var
  I: integer;
begin
  Result := False;
  for I := 0 to Entries.Count - 1 do
    if (Applications or not TCatalogEntry(Entries[I]).IsApplication) and TCatalogEntry(Entries[I]).InCategory(Name) then Exit(True);
end;

function TCatalog.CategoryList: TStringArray;
var
  Names: TStringList;
  Name: string;
  I: integer;
begin
  Names := TStringList.Create;
  try
    Names.Sorted := True;
    Names.CaseSensitive := False;
    Names.Duplicates := dupIgnore;
    for I := 0 to Entries.Count - 1 do
      if Applications or not TCatalogEntry(Entries[I]).IsApplication then
        for Name in TCatalogEntry(Entries[I]).CategoryNames do Names.Add(Name);
    Result := nil;
    SetLength(Result, Names.Count);
    for I := 0 to Names.Count - 1 do Result[I] := Names[I];
  finally
    Names.Free;
  end;
end;

function TCatalog.Installable: integer;
var
  I: integer;
begin
  Result := 0;
  for I := 0 to Entries.Count - 1 do
    if (TCatalogEntry(Entries[I]).Packages.Count > 0) and (Applications or not TCatalogEntry(Entries[I]).IsApplication) then Inc(Result);
end;

function TCatalog.Search(const Words: string): TFPList;
var
  I, J: integer;
  E: TCatalogEntry;
  Haystack, word: string;
  Matches: boolean;
begin
  Result := TFPList.Create;
  for I := 0 to Entries.Count - 1 do
  begin
    E := TCatalogEntry(Entries[I]);
    // A project without a package file has nothing to install: a program,
    // or a library of loose units.  The site lists it; a search here does not.
    if E.Packages.Count = 0 then Continue;
    // An application's package files are mostly copies of other projects'.
    if E.IsApplication and not Applications then Continue;
    Haystack := LowerCase(E.Name + ' ' + E.Title + ' ' + E.Summary);
    for J := 0 to E.Packages.Count - 1 do Haystack := Haystack + ' ' + LowerCase(TCatalogPackage(E.Packages[J]).Name);
    Matches := True;
    for word in LowerCase(Words).Split([' ', #9]) do
      if (word <> '') and (Pos(word, Haystack) = 0) then Matches := False;
    if Matches then Result.Add(E);
  end;
end;

destructor EAmbiguous.Destroy;
begin
  Candidates.Free;
  inherited Destroy;
end;

function TCatalog.FindEntry(const Name: string): TCatalogEntry;
var
  I, J, Step: integer;
  E: TCatalogEntry;
  Match: boolean;
  Found: TFPList;
  Failure: EAmbiguous;
  Text, Review: string;
begin
  Found := TFPList.Create;
  try
    // The key says exactly which entry.  A name comes before a package that happens to be called the same.
    // Step 3: a package name only applications carry.
    for Step := 0 to 3 do
    begin
      for I := 0 to Entries.Count - 1 do
      begin
        E := TCatalogEntry(Entries[I]);
        Match := False;
        case Step of
          0: Match := (Name = E.Identity) or (Name = E.Key);
          1: Match := SameText(Name, E.Name);
          2, 3: if (Step = 3) = E.IsApplication then
              for J := 0 to E.Packages.Count - 1 do if SameText(Name, TCatalogPackage(E.Packages[J]).Name) then Match := True;
        end;
        if Match then Found.Add(E);
      end;
      // Of the projects that carry a package, the one the site names its home.
      if (Step >= 2) and (Found.Count > 1) then
      begin
        Text := HomeOf(Name, '', Review);
        for I := 0 to Found.Count - 1 do
          if (TCatalogEntry(Found[I]).Key = Text) and (TCatalogEntry(Found[I]).Site = Review) then Exit(TCatalogEntry(Found[I]));
      end;
      if Found.Count > 0 then Break;
    end;
    if Found.Count = 0 then raise EPkgError.CreateFmt(rsPackageNotFound, [Name]);
    if Found.Count = 1 then Exit(TCatalogEntry(Found[0]));
    Text := Format(rsEntriesAnswerTo, [Found.Count, Name]);
    for I := 0 to Found.Count - 1 do
    begin
      if I = 20 then
      begin
        if Found.Count - 20 = 1 then Text := Text + LineEnding + rsAndOneMoreEntry
        else
          Text := Text + LineEnding + Format(rsAndMoreEntries, [Found.Count - 20]);
        Break;
      end;
      E := TCatalogEntry(Found[I]);
      if E.Offered then Text := Text + LineEnding + Format(rsAnswerLineReviewed, [E.Name, E.Key, E.Stars, E.Site])
      else
        Text := Text + LineEnding + Format(rsAnswerLineNotReviewed, [E.Name, E.Key, E.Stars, E.Site]);
    end;
    // Two sites can use the same key: then the site goes in front of it.
    Review := TCatalogEntry(Found[0]).Key;
    for I := 1 to Found.Count - 1 do
      if TCatalogEntry(Found[I]).Key = Review then Review := TCatalogEntry(Found[0]).Identity;
    Text := Text + LineEnding + Format(rsNameTheOneByKey, [Review]);
    Failure := EAmbiguous.Create(Text);
    Failure.Wanted := Name;
    Failure.Candidates := Found;
    Found := nil;
    raise Failure;
  finally
    Found.Free;
  end;
end;

procedure TCatalog.FindProviders(const Name, Minimum: string; List: TFPList);
var
  I, J: integer;
  P: TCatalogPackage;
begin
  for I := 0 to Entries.Count - 1 do
    for J := 0 to TCatalogEntry(Entries[I]).Packages.Count - 1 do
    begin
      P := TCatalogPackage(TCatalogEntry(Entries[I]).Packages[J]);
      if SameText(P.Name, Name) and (CompareVersions(P.Version, Minimum) >= 0) then
      begin
        List.Add(P);
        Break;
      end;
    end;
end;

function TCatalog.FindPackage(const Name, Minimum: string; const Site: string): TCatalogPackage;
var
  I, J, Step, First: integer;
  P: TCatalogPackage;
  E: TCatalogEntry;
begin
  Result := nil;
  // Without a site every entry is looked at in one step.
  First := 2;
  if Site <> '' then First := 0;
  for Step := First to 2 do
  begin
    for I := 0 to Entries.Count - 1 do
    begin
      E := TCatalogEntry(Entries[I]);
      if (Step = 0) and not ((E.Site = Site) and E.Offered) then Continue;
      if (Step = 1) and not ((E.Site = Site) and not E.Offered) then Continue;
      if (Step = 2) and (Site <> '') and (E.Site = Site) then Continue;
      for J := 0 to E.Packages.Count - 1 do
      begin
        P := TCatalogPackage(E.Packages[J]);
        if SameText(P.Name, Name) and (CompareVersions(P.Version, Minimum) >= 0) then
        begin
          if (Result <> nil) and (Result.Entry.Identity <> P.Entry.Identity) then
            raise EPkgError.CreateFmt(rsAmbiguousDependency, [Name]);
          Result := P;
        end;
      end;
    end;
    if Result <> nil then Exit;
  end;
end;

end.
