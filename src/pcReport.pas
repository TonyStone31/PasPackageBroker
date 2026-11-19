unit pcReport;
{$mode objfpc}{$H+}
interface

uses Classes, SysUtils, fpjson, pcCommon, pcIndex, pcBuilds;

const
  // How much of a failed run's output a result keeps.
  ResultLogLimit = 8000;
  // Results kept in the file, sent ones included.
  ResultKeepLimit = 200;

type
  // What the site's build reports say for one installation.
  TTestedState = (tsUntested, tsWorks, tsFails);

  TTestedInfo = record
    State: TTestedState;
    // Reports on matching environments.
    Built, Failed: integer;
    // No report has exactly these versions, so reports with the same
    // major and minor versions were counted.
    Loose: boolean;
  end;

{ Whether a report's environment is the build's: the same Lazarus and FPC
  versions, and the same system, processor and widgetset where both sides
  name them.  A compiler alone is compared by its own version.  Loose
  compares major and minor versions only, so 4.0RC1 matches 4.0. }
function EnvironmentMatches(Environment: TJSONData; Build: TBuild; const Widgetset: string; Loose: boolean): boolean;
{ Whether the entry's latest release was reported to build with Build.
  Works needs one matching report that built.  Widgetset is the build's own. }
function TestedWith(E: TCatalogEntry; Build: TBuild; const Widgetset: string): TTestedInfo;

{ Keeps what one compile or IDE install did, to be sent later if the user
  asks.  Outcome is built, failed, installed or install-failed. }
procedure KeepResult(E: TCatalogEntry; const Package, Outcome, Output: string; Build: TBuild; const Widgetset: string);
function LoadResults: TJSONArray;
function UnsentResults: integer;
{ Sends unsent results to their sites.  Newest > 0 limits it to that many
  of the newest.  Returns how many remain unsent among those tried. }
function SendResults(Fetcher: TFetcher; Newest: integer; DryRun: boolean; Log: TLogEvent): integer;

implementation

uses DateUtils, jsonparser;

{ The leading "major.minor" of a version text, '' when it has none. }
function MajorMinor(const Version: string): string;
var
  I, Dots: integer;
begin
  Result := '';
  Dots := 0;
  for I := 1 to Length(Version) do
    if Version[I] in ['0'..'9'] then Result := Result + Version[I]
    else if (Version[I] = '.') and (Dots = 0) and (Result <> '') then
    begin
      Inc(Dots);
      Result := Result + '.';
    end
    else
      Break;
  if (Result <> '') and (Result[Length(Result)] = '.') then Delete(Result, Length(Result), 1);
  if (Result <> '') and (Dots = 0) then Result := Result + '.0';
end;

function SameVersion(const A, B: string; Loose: boolean): boolean;
begin
  if (A = '') or (B = '') then Exit(False);
  if Loose then Exit((MajorMinor(A) <> '') and (MajorMinor(B) <> '') and (CompareVersions(MajorMinor(A), MajorMinor(B)) = 0));
  if SameText(A, B) then Exit(True);
  try
    Result := CompareVersions(A, B) = 0;
  except
    // a version with letters in it only matches itself
    on EPkgError do Result := False;
  end;
end;

function EnvironmentMatches(Environment: TJSONData; Build: TBuild; const Widgetset: string; Loose: boolean): boolean;
var
  O: TJSONObject;

  function Differs(const Theirs, Ours: string): boolean;
  begin
    Result := (Theirs <> '') and (Ours <> '') and not SameText(Theirs, Ours);
  end;

begin
  Result := False;
  if (Build = nil) or not (Environment is TJSONObject) then Exit;
  O := TJSONObject(Environment);
  if (Build.Directory <> '') and not SameVersion(O.Get('lazarus', ''), Build.Version, Loose) then Exit;
  if not SameVersion(O.Get('fpc', ''), Build.CompilerVersion, Loose) then Exit;
  if Differs(O.Get('os', ''), Build.CompilerOS) or Differs(O.Get('cpu', ''), Build.CompilerCPU) then Exit;
  if (Build.Directory <> '') and Differs(O.Get('widgetset', ''), Widgetset) then Exit;
  Result := True;
end;

function TestedWith(E: TCatalogEntry; Build: TBuild; const Widgetset: string): TTestedInfo;
var
  Loose: boolean;
  I, Matched: integer;
  O: TJSONObject;
begin
  Result.State := tsUntested;
  Result.Built := 0;
  Result.Failed := 0;
  Result.Loose := False;
  if (E.Results = nil) or (Build = nil) then Exit;
  for Loose in [False, True] do
  begin
    Matched := 0;
    for I := 0 to E.Results.Count - 1 do
    begin
      if not (E.Results[I] is TJSONObject) then Continue;
      O := TJSONObject(E.Results[I]);
      if not EnvironmentMatches(O.Find('environment'), Build, Widgetset, Loose) then Continue;
      Inc(Matched);
      Inc(Result.Built, O.Get('built', 0));
      Inc(Result.Failed, O.Get('failed', 0));
    end;
    if Matched > 0 then
    begin
      Result.Loose := Loose;
      Break;
    end;
  end;
  if Result.Built > 0 then Result.State := tsWorks
  else if Result.Failed > 0 then Result.State := tsFails;
end;


function LoadResults: TJSONArray;
var
  Data: TJSONData;
begin
  if not FileExists(ResultsFile) then Exit(TJSONArray.Create);
  Data := ReadJSON(ResultsFile);
  if not (Data is TJSONArray) then
  begin
    Data.Free;
    raise EPkgError.Create('Invalid results file: ' + ResultsFile);
  end;
  Result := TJSONArray(Data);
end;

function UnsentResults: integer;
var
  List: TJSONArray;
  I: integer;
begin
  Result := 0;
  List := LoadResults;
  try
    for I := 0 to List.Count - 1 do
      if (List[I] is TJSONObject) and not List.Objects[I].Get('sent', False) then Inc(Result);
  finally
    List.Free;
  end;
end;

procedure KeepResult(E: TCatalogEntry; const Package, Outcome, Output: string; Build: TBuild; const Widgetset: string);
var
  List: TJSONArray;
  Row, Environment: TJSONObject;
  Log, Used: string;
begin
  Log := Output;
  if Length(Log) > ResultLogLimit then Log := Copy(Log, Length(Log) - ResultLogLimit + 1, ResultLogLimit);
  Used := Widgetset;
  if Used = '' then Used := Build.DefaultWidgetset;
  Environment := TJSONObject.Create(['lazarus', Build.Version, 'fpc', Build.CompilerVersion, 'os', Build.CompilerOS, 'cpu', Build.CompilerCPU, 'widgetset', Used]);
  Row := TJSONObject.Create(['site', E.Site, 'key', E.Key, 'id', E.ID, 'commit', E.Commit, 'package', Package, 'outcome', Outcome,
    'environment', Environment, 'log', Log, 'when', DateToISO8601(LocalTimeToUniversal(Now), True), 'sent', False]);
  List := nil;
  LockState;
  try
    List := LoadResults;
    List.Add(Row);
    while List.Count > ResultKeepLimit do List.Delete(0);
    WriteJSON(ResultsFile, List);
  finally
    List.Free;
    UnlockState;
  end;
end;

{ Marks the rows of Sent as sent in the results file as it is now, so a
  result another program kept in the meantime stays. }
procedure MarkSent(Sent: TJSONArray);
var
  List: TJSONArray;
  I, J: integer;
  A, B: TJSONObject;
begin
  List := nil;
  LockState;
  try
    List := LoadResults;
    for I := 0 to Sent.Count - 1 do
    begin
      A := Sent.Objects[I];
      for J := 0 to List.Count - 1 do
      begin
        if not (List[J] is TJSONObject) then Continue;
        B := List.Objects[J];
        if (A.Get('site', '') = B.Get('site', '')) and (A.Get('key', '') = B.Get('key', '')) and (A.Get('commit', '') = B.Get('commit', '')) and
          (A.Get('package', '') = B.Get('package', '')) and (A.Get('outcome', '') = B.Get('outcome', '')) and (A.Get('when', '') = B.Get('when', '')) then
          B.Booleans['sent'] := True;
      end;
    end;
    WriteJSON(ResultsFile, List);
  finally
    List.Free;
    UnlockState;
  end;
end;

{ What a server said when it did not save a report. }
function Refusal(Status: integer; const Answer: string): string;
var
  Data: TJSONData;
  S: string;
begin
  Result := '';
  try
    Data := GetJSON(Answer);
    try
      if Data is TJSONObject then
        for S in ['error', 'message'] do
          if (Result = '') and (TJSONObject(Data).Find(S) <> nil) then Result := TJSONObject(Data).Find(S).AsString;
    finally
      Data.Free;
    end;
  except
    on Exception do Result := '';
  end;
  if Result = '' then Result := Trim(Copy(Answer, 1, 300));
  if Result = '' then Result := 'no message';
  // The site's words go to the screen: no control characters, and not too long.
  Result := Printable(Copy(Result, 1, 300)) + ' (HTTP ' + IntToStr(Status) + ')';
end;

function Saved(const Answer: string): boolean;
var
  Data: TJSONData;
begin
  Result := False;
  try
    Data := GetJSON(Answer);
    try
      Result := (Data is TJSONObject) and (TJSONObject(Data).Find('saved') <> nil) and (TJSONObject(Data).Find('saved').JSONType = jtBoolean) and
        TJSONObject(Data).Find('saved').AsBoolean;
    finally
      Data.Free;
    end;
  except
    on Exception do Result := False;
  end;
end;

function SendResults(Fetcher: TFetcher; Newest: integer; DryRun: boolean; Log: TLogEvent): integer;
var
  List: TJSONArray;
  Row, Body: TJSONObject;
  I, First, Status: integer;
  Site, Token, Address, Answer, Title: string;
  NoToken: TStringList;
  Sent: TJSONArray;

  procedure Say(const S: string);
  begin
    if Assigned(Log) then Log(S);
  end;

begin
  Result := 0;
  List := LoadResults;
  NoToken := TStringList.Create;
  Sent := TJSONArray.Create;
  try
    First := 0;
    if Newest > 0 then First := List.Count - Newest;
    if First < 0 then First := 0;
    for I := First to List.Count - 1 do
    begin
      if not (List[I] is TJSONObject) then Continue;
      Row := List.Objects[I];
      if Row.Get('sent', False) then Continue;
      Inc(Result);
      Site := Row.Get('site', '');
      Title := Row.Get('package', '') + ' ' + Row.Get('outcome', '');
      if Row.Get('id', int64(0)) <= 0 then
      begin
        Say('Report kept for later: ' + Title + '. The index gives no id for this entry. Run refresh and install again.');
        Continue;
      end;
      // A token never travels to a site that is not https, also one stored earlier.
      if not TokenAllowed(Site) then
      begin
        if NoToken.IndexOf(Site) < 0 then
        begin
          NoToken.Add(Site);
          Say('Nothing was sent to ' + Site + ': a token is sent only to an https site.');
        end;
        Continue;
      end;
      if not SiteIsSecure(Site) and (NoToken.IndexOf('!' + Site) < 0) then
      begin
        NoToken.Add('!' + Site);
        Say(SiteWarning(Site));
      end;
      Token := SiteToken(Site);
      if Token = '' then
      begin
        if NoToken.IndexOf(Site) < 0 then
        begin
          NoToken.Add(Site);
          Say('No API token is stored for ' + Site + '. Nothing was sent. Store your token with: ' + CommandName + ' site token ' + Site + ' <token>');
        end;
        Continue;
      end;
      Address := Site + '/api/catalog/' + IntToStr(Row.Get('id', int64(0))) + '/results';
      Say('POST ' + Address + ' (' + Title + ')');
      if DryRun then Continue;
      Body := TJSONObject.Create(['commit', Row.Get('commit', ''), 'package', Row.Get('package', ''), 'outcome', Row.Get('outcome', ''),
        'environment', Row.Objects['environment'].Clone, 'log', Row.Get('log', '')]);
      try
        try
          Status := Fetcher.Post(Address, Token, Body.AsJSON, Answer);
          if Saved(Answer) then
          begin
            Row.Booleans['sent'] := True;
            Sent.Add(Row.Clone);
            Dec(Result);
            Say('Report saved: ' + Title);
          end
          else
            Say('Report kept for later: ' + Title + '. The site answered: ' + Refusal(Status, Answer));
        except
          on X: Exception do Say('Report kept for later: ' + Title + '. ' + X.Message);
        end;
      finally
        Body.Free;
      end;
    end;
    if Sent.Count > 0 then MarkSent(Sent);
  finally
    Sent.Free;
    NoToken.Free;
    List.Free;
  end;
end;

end.
