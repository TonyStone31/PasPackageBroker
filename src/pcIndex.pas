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

  TCatalogPackage = class
  public
    Entry: TCatalogEntry;
    Filename, Path, Name, Version, Description, Author, License: string;
    Kind: integer;
    Requires: TRequirements;
  end;

  TCatalogEntry = class
  public
    Site, Key, Name, Title, Summary, URL, Forge, License, Categories, Page: string;
    Tag, Commit, Released, ZipURL, SHA256: string;
    ID, Size: int64;
    Moved: boolean;
    // False when the site lists the entry without having reviewed it.
    Offered: boolean;
    // Build results the site has collected for the latest release, or nil.
    Results: TJSONArray;
    // Stars on the code host, members who rated, their average as text
    // ('' when none) and members who marked it interesting.
    Stars, Ratings, Interest: int64;
    Rating: string;
    Packages: TObjectList;
    constructor Create;
    destructor Destroy; override;
    function Identity: string;
    function Mark: string;
    procedure ResultLines(Lines: TStrings);
    function ToJSON: TJSONObject;
  end;

  // The README of one entry as its site holds it.  URL is where the site
  // read it from: relative links in Markdown resolve against it.
  TReadme = class
  public
    Markdown, URL, Fetched: string;
  end;

  TFetcher = class
  public
    function Fetch(const URL, ETag: string; Dest: TStream; Limit: int64; out NewETag: string): integer; virtual; abstract;
    // Sends a JSON body with a bearer token and returns the status and answer.
    function Post(const URL, Token, Body: string; out Answer: string): integer; virtual; abstract;
  end;

  THTTPFetcher = class(TFetcher)
  public
    function Fetch(const URL, ETag: string; Dest: TStream; Limit: int64; out NewETag: string): integer; override;
    function Post(const URL, Token, Body: string; out Answer: string): integer; override;
  end;

  TCatalog = class
  public
    Entries: TObjectList;
    // Names of entries left out because they cannot be used as a folder name.
    Skipped: TStringList;
    constructor Create;
    destructor Destroy; override;
    procedure Parse(const Text, Site: string);
    procedure LoadCache(const Site: string);
    procedure Refresh(const Site: string; Fetcher: TFetcher; AllEntries: boolean = False);
    function Search(const Words: string): TFPList;
    function FindEntry(const Name: string): TCatalogEntry;
    function FindPackage(const Name, Minimum: string): TCatalogPackage;
  end;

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

function NormalizeSite(const URL: string): string;
function LoadSites: TStringList;
procedure SaveSites(Sites: TStrings);
function SiteToken(const Site: string): string;
procedure SetSiteToken(const Site, Token: string);
function SiteWantsAll(const Site: string): boolean;
procedure SetSiteWantsAll(const Site: string; Value: boolean);
function KindName(Kind: integer): string;
function EnvironmentText(Data: TJSONData): string;

implementation

uses fphttpclient, opensslsockets, jsonparser, StrUtils;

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
  if (Count < 0) or (FWritten + Count > FLimit) then raise EPkgError.Create('Download exceeds size cap');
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

function THTTPFetcher.Fetch(const URL, ETag: string; Dest: TStream; Limit: int64; out NewETag: string): integer;
var
  Client: TFPHTTPClient;
  Bounded: TLimitedStream;
begin
  if not (AnsiStartsText('https://', URL) or AnsiStartsText('http://', URL)) then
    raise EPkgError.Create('Only HTTP and HTTPS URLs are supported');
  Client := TFPHTTPClient.Create(nil);
  Bounded := TLimitedStream.Create(Dest, Limit);
  try
    Client.AllowRedirect := True;
    Client.MaxRedirects := 5;
    Client.ConnectTimeout := 15000;
    Client.IOTimeout := 30000;
    Client.VerifySSLCertificate := True;
    Client.AddHeader('User-Agent', CommandName + '/1');
    if ETag <> '' then Client.AddHeader('If-None-Match', ETag);
    Client.HTTPMethod('GET', URL, Bounded, [200, 304]);
    Result := Client.ResponseStatusCode;
    NewETag := Client.GetHeader(Client.ResponseHeaders, 'ETag');
  finally
    Bounded.Free;
    Client.Free;
  end;
end;

function THTTPFetcher.Post(const URL, Token, Body: string; out Answer: string): integer;
var
  Client: TFPHTTPClient;
  Request, Response: TStringStream;
  Bounded: TLimitedStream;
begin
  if not (AnsiStartsText('https://', URL) or AnsiStartsText('http://', URL)) then
    raise EPkgError.Create('Only HTTP and HTTPS URLs are supported');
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
    Client.AddHeader('Authorization', 'Bearer ' + Token);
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

function KindName(Kind: integer): string;
begin
  case Kind of
    0: Result := 'run and design time';
    1: Result := 'design time';
    3: Result := 'run time only';
    else
      Result := 'run time';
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
    Settings := LoadSettings;
  except
    Value.Free;
    raise;
  end;
  try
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
    raise EUsage.Create('Site must be an HTTP or HTTPS URL without a query or fragment');
end;

function LoadSites: TStringList;
var
  Data: TJSONData;
  I: integer;
begin
  Result := TStringList.Create;
  if not FileExists(ConfigRoot + '/sites.json') then Exit;
  try
    Data := ReadJSON(ConfigRoot + '/sites.json');
    try
      if not (Data is TJSONArray) then raise EPkgError.Create('Invalid site settings');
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
    WriteJSON(ConfigRoot + '/sites.json', Data);
  finally
    Data.Free;
  end;
end;

constructor TCatalogEntry.Create;
begin
  inherited Create;
  Offered := True;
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

function TCatalogEntry.Mark: string;
begin
  if Offered then Result := ''
  else
    Result := ' (not reviewed)';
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
    Where := EnvironmentText(O.Find('environment'));
    for Outcome in ['built', 'failed'] do
    begin
      N := O.Get(Outcome, 0);
      if N = 1 then Lines.Add(Outcome + ' on ' + Where + ' (1 report)')
      else if N > 1 then Lines.Add(Outcome + ' on ' + Where + ' (' + IntToStr(N) + ' reports)');
    end;
  end;
end;

function TCatalogEntry.ToJSON: TJSONObject;
var
  A, R: TJSONArray;
  P: TCatalogPackage;
  Q: TRequirement;
  O, L: TJSONObject;
  I: integer;
begin
  Result := TJSONObject.Create(['site', Site, 'id', ID, 'key', Key, 'name', Name, 'title', Title, 'summary', Summary, 'url', URL, 'forge',
    Forge, 'license', License, 'categories', Categories, 'page', Page, 'offered', Offered, 'stars', Stars, 'ratings', Ratings, 'rating', Rating, 'interest', Interest]);
  L := TJSONObject.Create(['tag', Tag, 'commit', Commit, 'released', Released, 'zip', ZipURL, 'size', Size, 'sha256', SHA256, 'moved', Moved]);
  Result.Add('latest', L);
  if Results <> nil then L.Add('results', Results.Clone);
  A := TJSONArray.Create;
  L.Add('packages', A);
  for I := 0 to Packages.Count - 1 do
  begin
    P := TCatalogPackage(Packages[I]);
    O := TJSONObject.Create(['file', P.Filename, 'path', P.Path, 'name', P.Name, 'version', P.Version, 'kind', P.Kind, 'description',
      P.Description, 'author', P.Author, 'license', P.License]);
    A.Add(O);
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
    if Status <> 200 then raise EPkgError.CreateFmt('README request failed: HTTP %d', [Status]);
    try
      Data := GetJSON(Body.DataString);
    except
      on EJSON do raise EPkgError.Create('The site sent a README answer that is not JSON');
      on EParserError do raise EPkgError.Create('The site sent a README answer that is not JSON');
    end;
    if not (Data is TJSONObject) then raise EPkgError.Create('The site sent a README answer that is not a JSON object');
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
end;

destructor TCatalog.Destroy;
begin
  Entries.Free;
  Skipped.Free;
  inherited Destroy;
end;

procedure TCatalog.Parse(const Text, Site: string);
var
  Root: TJSONData;
  Items: TJSONArray;
  O: TJSONObject;
  E: TCatalogEntry;
  I: integer;
  Temp: TObjectList;
  Left: TStringList;
  Name: string;

{ One entry of the index.  Raises when it cannot be used. }
  procedure ReadEntry(O: TJSONObject);
  var
    Packages, Requires: TJSONArray;
    L, PO, RO: TJSONObject;
    P: TCatalogPackage;
    J, K: integer;
  begin
    E.Site := NormalizeSite(Site);
    E.ID := O.Get('id', int64(0));
    E.Key := O.Get('key', '');
    E.Name := O.Get('name', '');
    E.Title := O.Get('title', '');
    E.Summary := O.Get('summary', '');
    E.URL := O.Get('url', '');
    E.Forge := O.Get('forge', '');
    E.License := O.Get('license', '');
    E.Categories := O.Get('categories', '');
    E.Page := O.Get('page', '');
    E.Offered := O.Get('offered', True);
    E.Stars := O.Get('stars', int64(0));
    E.Ratings := O.Get('ratings', int64(0));
    E.Interest := O.Get('interest', int64(0));
    E.Rating := O.Get('rating', '');
    if (E.Key = '') or (E.Name = '') then raise EPkgError.Create('Entry needs key and name');
    SafeComponent(E.Name);
    for J := 0 to Temp.Count - 2 do
      if TCatalogEntry(Temp[J]).Identity = E.Identity then raise EPkgError.Create('Duplicate catalog entry: ' + E.Identity);
    L := O.Get('latest', TJSONObject(nil));
    if L = nil then Exit;
    E.Tag := L.Get('tag', '');
    E.Commit := L.Get('commit', '');
    E.Released := L.Get('released', '');
    E.ZipURL := L.Get('zip', '');
    E.Size := L.Get('size', int64(0));
    E.SHA256 := L.Get('sha256', '');
    E.Moved := L.Get('moved', False);
    if L.Get('results', TJSONArray(nil)) <> nil then E.Results := TJSONArray(L.Arrays['results'].Clone);
    Packages := L.Get('packages', TJSONArray(nil));
    if Packages = nil then Exit;
    for J := 0 to Packages.Count - 1 do
    begin
      if not (Packages[J] is TJSONObject) then raise EPkgError.Create('Invalid package');
      PO := TJSONObject(Packages[J]);
      P := TCatalogPackage.Create;
      E.Packages.Add(P);
      P.Entry := E;
      P.Filename := PO.Get('file', '');
      P.Path := PO.Get('path', '');
      P.Name := PO.Get('name', '');
      P.Version := PO.Get('version', '');
      P.Kind := PO.Get('kind', 2);
      P.Description := PO.Get('description', '');
      P.Author := PO.Get('author', '');
      P.License := PO.Get('license', '');
      if (P.Name = '') or (P.Filename = '') then raise EPkgError.Create('Package needs name and file');
      SafeRelative(P.Path, True);
      SafeComponent(P.Filename);
      if ExtractFileExt(LowerCase(P.Filename)) <> '.lpk' then raise EPkgError.Create('Package file must end in .lpk');
      if (P.Kind < 0) or (P.Kind > 3) then raise EPkgError.Create('Invalid package kind');
      CompareVersions(P.Version, '');
      Requires := PO.Get('requires', TJSONArray(nil));
      if Requires <> nil then
      begin
        SetLength(P.Requires, Requires.Count);
        for K := 0 to Requires.Count - 1 do
        begin
          if not (Requires[K] is TJSONObject) then raise EPkgError.Create('Invalid dependency');
          RO := TJSONObject(Requires[K]);
          P.Requires[K].Name := RO.Get('name', '');
          if P.Requires[K].Name = '' then raise EPkgError.Create('Dependency needs a name');
          P.Requires[K].Minimum := RO.Get('min', '');
          CompareVersions(P.Requires[K].Minimum, '');
        end;
      end;
    end;
  end;

begin
  if Length(Text) > IndexLimit then raise EPkgError.Create('Index exceeds size cap');
  Root := GetJSON(Text);
  Temp := TObjectList.Create(True);
  Left := TStringList.Create;
  try
    if not (Root is TJSONObject) then raise EPkgError.Create('Index must be a JSON object');
    O := TJSONObject(Root);
    if O.Get('format', 0) > 1 then raise EPkgError.Create('Unsupported catalog format above 1. Upgrade ' + ProductName + '.');
    if O.Get('format', 0) <> 1 then raise EPkgError.Create('Catalog format must be 1');
    Items := O.Get('entries', TJSONArray(nil));
    if Items = nil then raise EPkgError.Create('Catalog has no entries array');
    for I := 0 to Items.Count - 1 do
    begin
      if not (Items[I] is TJSONObject) then raise EPkgError.Create('Invalid catalog entry');
      E := TCatalogEntry.Create;
      Temp.Add(E);
      // An entry that cannot be used is left out. It does not cost the whole index.
      try
        ReadEntry(TJSONObject(Items[I]));
      except
        on X: EPkgError do
        begin
          Name := TJSONObject(Items[I]).Get('name', '');
          if Name = '' then Name := TJSONObject(Items[I]).Get('key', '?');
          Left.Add(NormalizeSite(Site) + #9 + Name + ': ' + X.Message);
          Temp.Remove(E);
        end;
      end;
    end;
    for I := Entries.Count - 1 downto 0 do
      if TCatalogEntry(Entries[I]).Site = NormalizeSite(Site) then Entries.Delete(I);
    while Temp.Count > 0 do Entries.Add(Temp.Extract(Temp[0]));
    for I := Skipped.Count - 1 downto 0 do
      if Pos(NormalizeSite(Site) + #9, Skipped[I]) = 1 then Skipped.Delete(I);
    Skipped.AddStrings(Left);
  finally
    Left.Free;
    Temp.Free;
    Root.Free;
  end;
end;

function CacheFile(const Site: string): string;
begin
  Result := CacheRoot + '/' + HashText(Site) + '.json';
end;

procedure TCatalog.LoadCache(const Site: string);
var
  D: TJSONData;
  O: TJSONObject;
begin
  if not FileExists(CacheFile(Site)) then Exit;
  D := ReadJSON(CacheFile(Site));
  try
    if not (D is TJSONObject) then raise EPkgError.Create('Invalid cache');
    O := TJSONObject(D);
    Parse(O.Get('body', ''), Site);
  finally
    D.Free;
  end;
end;

procedure TCatalog.Refresh(const Site: string; Fetcher: TFetcher; AllEntries: boolean);
var
  D: TJSONData;
  O: TJSONObject;
  OldETag, NewETag, Body, Address: string;
  S: TStringStream;
  Status: integer;
begin
  OldETag := '';
  D := nil;
  if FileExists(CacheFile(Site)) then
  begin
    D := ReadJSON(CacheFile(Site));
    if D is TJSONObject then OldETag := TJSONObject(D).Get('etag', '');
  end;
  S := TStringStream.Create('');
  try
    Address := Site + '/catalog-index.json';
    // The whole index includes entries the site has not reviewed.
    if AllEntries then Address := Address + '?scope=all';
    Status := Fetcher.Fetch(Address, OldETag, S, IndexLimit, NewETag);
    if Status = 304 then
    begin
      if not (D is TJSONObject) then raise EPkgError.Create('Server returned 304 without a cached index');
      Parse(TJSONObject(D).Get('body', ''), Site);
      Exit;
    end;
    if Status <> 200 then raise EPkgError.CreateFmt('Index request failed: HTTP %d', [Status]);
    Body := S.DataString;
    Parse(Body, Site);
    O := TJSONObject.Create(['etag', NewETag, 'body', Body]);
    try
      WriteJSON(CacheFile(Site), O);
    finally
      O.Free;
    end;
  finally
    S.Free;
    D.Free;
  end;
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
    Haystack := LowerCase(E.Name + ' ' + E.Title + ' ' + E.Summary);
    for J := 0 to E.Packages.Count - 1 do Haystack := Haystack + ' ' + LowerCase(TCatalogPackage(E.Packages[J]).Name);
    Matches := True;
    for word in LowerCase(Words).Split([' ', #9]) do
      if (word <> '') and (Pos(word, Haystack) = 0) then Matches := False;
    if Matches then Result.Add(E);
  end;
end;

function TCatalog.FindEntry(const Name: string): TCatalogEntry;
var
  I, J: integer;
  E: TCatalogEntry;
  Match: boolean;
begin
  Result := nil;
  for I := 0 to Entries.Count - 1 do
  begin
    E := TCatalogEntry(Entries[I]);
    Match := SameText(Name, E.Name) or (Name = E.Key) or (Name = E.Identity);
    for J := 0 to E.Packages.Count - 1 do if SameText(Name, TCatalogPackage(E.Packages[J]).Name) then Match := True;
    if Match then
    begin
      if Result <> nil then raise EPkgError.Create('Ambiguous package. Use site|key: ' + Name);
      Result := E;
    end;
  end;
  if Result = nil then raise EPkgError.Create('Package not found: ' + Name);
end;

function TCatalog.FindPackage(const Name, Minimum: string): TCatalogPackage;
var
  I, J: integer;
  P: TCatalogPackage;
begin
  Result := nil;
  for I := 0 to Entries.Count - 1 do
    for J := 0 to TCatalogEntry(Entries[I]).Packages.Count - 1 do
    begin
      P := TCatalogPackage(TCatalogEntry(Entries[I]).Packages[J]);
      if SameText(P.Name, Name) and (CompareVersions(P.Version, Minimum) >= 0) then
      begin
        if (Result <> nil) and (Result.Entry.Identity <> P.Entry.Identity) then
          raise EPkgError.Create('Ambiguous dependency across entries: ' + Name);
        Result := P;
      end;
    end;
end;

end.
