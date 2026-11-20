{ PasPackageBroker
  Copyright (C) 2026 Tony Stone
  SPDX-License-Identifier: 0BSD (the text is in the file LICENSE) }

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

const
  // What a site takes of a log from someone not signed in, and with a token.
  LogSendLimit = 56 * 1024;
  LogSendLimitSigned = 240 * 1024;

{ A log as it may leave the computer: the home folder written as ~, lines
  that name an Authorization header or a bearer token left out, and every
  stored site token replaced.  Line ends become LF. }
function LogForSending(const Text: string): string;
{ Any text that leaves the computer, cleaned the same way: the note, the
  system line, the log.  A text that ended with a line end still does. }
function CleanForSending(const Text: string): string;
{ The end of Text, at most Limit bytes, starting at a line. }
function LogTail(const Text: string; Limit: integer): string;
{ The log shown for a site that takes Room bytes.  Text the user edited
  (Shown) is kept, only its start cut to fit; otherwise the end of the
  whole cleaned log (Log) that fits.  Cut says whether the start is gone. }
function LogForSite(const Log, Shown: string; Edited: boolean; Room: integer; out Cut: boolean): string;
{ How many bytes of log Site takes beside the note and the system line:
  more with a token the site can be sent. }
function LogRoom(const Site: string): integer;
{ Sends a log to Site's /api/catalog/logs with the program, the system and
  the user's note.  A stored token goes along to an https site.  Returns ''
  when the site saved it, else its reason. }
function SendLog(Fetcher: TFetcher; const Site, System, Note, LogText: string): string;

implementation

uses DateUtils, jsonparser, StrUtils;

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

{ Text with each whole path Home in it written as ~: where it is not part
  of a longer name on either side.  A compiler switch written against the
  path, as in -Fu/home/me/units or -k-L/home/me, is no longer name. }
function ReplaceHome(const Text, Home: string): string;
const
  NameChars = ['A'..'Z', 'a'..'z', '0'..'9', '_', '-', '.', '/', '\'];
  Letters = ['A'..'Z', 'a'..'z'];
var
  At, From, After: integer;
  Hay, Needle: string;
  Whole: boolean;

{ True when the letters before At are a switch: a dash and letters, maybe several such, after a space or the start. }
  function AfterSwitch(At: integer): boolean;
  var
    K: integer;
  begin
    Result := False;
    K := At - 1;
    while (K >= 1) and (Text[K] in Letters) do Dec(K);
    if (K < 1) or (K = At - 1) or (Text[K] <> '-') then Exit;
    while (K >= 1) and (Text[K] in Letters + ['-']) do Dec(K);
    Result := ((K < 1) or not (Text[K] in NameChars)) and (Text[K + 1] = '-');
  end;

begin
  Result := '';
  if Home = '' then Exit(Text);
  // Windows and macOS do not tell letter case apart in file names.
  {$if defined(windows) or defined(darwin)}
  Hay := LowerCase(Text);
  Needle := LowerCase(Home);
  {$else}
  Hay := Text;
  Needle := Home;
  {$endif}
  From := 1;
  At := PosEx(Needle, Hay, 1);
  while At > 0 do
  begin
    After := At + Length(Needle);
    Whole := (At = 1) or not (Text[At - 1] in NameChars) or AfterSwitch(At);
    // After it a folder separator, the end, or a character no name has.
    if Whole and (After <= Length(Text)) and (Text[After] in NameChars) and not (Text[After] in ['/', '\']) then
      // A full stop that ends a sentence still ends the path.
      Whole := (Text[After] = '.') and ((After = Length(Text)) or not (Text[After + 1] in NameChars));
    if Whole then
    begin
      Result := Result + Copy(Text, From, At - From) + '~';
      From := After;
      At := PosEx(Needle, Hay, After);
    end
    else
      At := PosEx(Needle, Hay, At + 1);
  end;
  Result := Result + Copy(Text, From, MaxInt);
end;

function CleanForSending(const Text: string): string;
var
  Lines, Tokens: TStringList;
  Homes: array of string;
  Home, Line, Low: string;
  Settings: TJSONObject;
  Stored: TJSONData;
  I, J: integer;
begin
  Result := '';
  SetLength(Homes, 2);
  Homes[0] := ExcludeTrailingPathDelimiter(UserHome);
  Homes[1] := ExcludeTrailingPathDelimiter(GetUserDir);
  Settings := LoadSettings;
  Lines := TStringList.Create;
  Tokens := TStringList.Create;
  try
    Stored := Settings.Find('tokens');
    SplitLines(Text, Lines);
    J := 0;
    for I := 0 to Lines.Count - 1 do
    begin
      Line := Lines[I];
      Low := LowerCase(Line);
      if (Pos('authorization', Low) > 0) or (Pos('bearer ', Low) > 0) then Continue;
      if J > 0 then Result := Result + #10;
      Result := Result + Line;
      Inc(J);
    end;
    // A text that ended with a line end still does.
    if (J > 0) and (Text <> '') and (Text[Length(Text)] in [#10, #13]) then Result := Result + #10;
    // Every token stored, the longest first so one inside another goes whole.
    if Stored is TJSONObject then
      for I := 0 to Stored.Count - 1 do
        if (Stored.Items[I].JSONType = jtString) and (Stored.Items[I].AsString <> '') then Tokens.Add(Stored.Items[I].AsString);
    for I := 0 to Tokens.Count - 1 do
      for J := I + 1 to Tokens.Count - 1 do
        if Length(Tokens[J]) > Length(Tokens[I]) then Tokens.Exchange(I, J);
    for I := 0 to Tokens.Count - 1 do Result := StringReplace(Result, Tokens[I], '[token]', [rfReplaceAll]);
    for J := 0 to High(Homes) do
    begin
      Home := Homes[J];
      if (Home = '') or (Home = PathDelim) then Continue;
      Result := ReplaceHome(Result, Home);
      {$ifdef windows}
      Result := ReplaceHome(Result, StringReplace(Home, '\', '/', [rfReplaceAll]));
      {$endif}
    end;
  finally
    Tokens.Free;
    Lines.Free;
    Settings.Free;
  end;
end;

function LogForSending(const Text: string): string;
begin
  Result := CleanForSending(Text);
end;

function LogTail(const Text: string; Limit: integer): string;
var
  Start: integer;
begin
  if Length(Text) <= Limit then Exit(Text);
  Start := Length(Text) - Limit + 1;
  // From the next line on, so no line is cut in two.
  while (Start <= Length(Text)) and (Text[Start - 1] <> #10) do Inc(Start);
  Result := Copy(Text, Start, MaxInt);
end;

function LogForSite(const Log, Shown: string; Edited: boolean; Room: integer; out Cut: boolean): string;
begin
  if Edited then
  begin
    Cut := Length(Shown) > Room;
    Result := LogTail(Shown, Room);
  end
  else
  begin
    Cut := Length(Log) > Room;
    Result := LogTail(Log, Room);
  end;
end;

function LogRoom(const Site: string): integer;
begin
  // The note is cut at 2000 bytes, the system line at 300.
  if TokenAllowed(Site) and (SiteToken(Site) <> '') then Result := LogSendLimitSigned - 3000
  else
    Result := LogSendLimit - 3000;
end;

function SendLog(Fetcher: TFetcher; const Site, System, Note, LogText: string): string;
var
  Body: TJSONObject;
  Token, Answer, Address: string;
  Status: integer;
begin
  Token := '';
  if TokenAllowed(Site) then Token := SiteToken(Site);
  Address := Site;
  while (Address <> '') and (Address[Length(Address)] = '/') do Delete(Address, Length(Address), 1);
  // Cleaned here as well: every field goes through the same rules, whatever the caller did.
  Body := TJSONObject.Create(['program', ProductName + ' ' + ProductVersion, 'system', Copy(CleanForSending(System), 1, 300), 'note',
    Copy(CleanForSending(Note), 1, 2000), 'log', LogTail(CleanForSending(LogText), LogRoom(Site))]);
  try
    Status := Fetcher.Post(Address + '/api/catalog/logs', Token, Body.AsJSON, Answer);
  finally
    Body.Free;
  end;
  if (Status = 200) and Saved(Answer) then Result := ''
  else
    Result := Refusal(Status, Answer);
end;

end.
