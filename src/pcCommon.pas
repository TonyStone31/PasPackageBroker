unit pcCommon;
{$mode objfpc}{$H+}
interface

uses Classes, SysUtils, fpjson, DOM;

const
  ProductName = 'Package Companion';
  CommandName = 'paspkg';
  // The window program is the command's name with this added.
  WindowSuffix = '-gui';
  WindowName = CommandName + WindowSuffix;
  // The catalog site offered on first start. None is built in yet.
  DefaultSite = '';
  StateName = CommandName;
  ManifestName = '.' + StateName + '.json';
  IndexLimit = 32 * 1024 * 1024;
  ArchiveLimit = 512 * 1024 * 1024;
  ExpandedLimit = int64(2) * 1024 * 1024 * 1024;

type
  EPkgError = class(Exception);
  EUsage = class(EPkgError);
  TLogEvent = procedure(const S: string) of object;

function ConfigRoot: string;
function DataRoot: string;
function CacheRoot: string;
function UserHome: string;
function SettingsFile: string;
function ResultsFile: string;
function SystemPath(const Path: string): string;
function RealPath(const Path: string): string;
function ReadText(const Filename: string): string;
procedure WriteText(const Filename, Content: string; OwnerOnly: boolean = False);
function LoadSettings: TJSONObject;
procedure SaveSettings(Settings: TJSONObject);
function ReadJSON(const Filename: string): TJSONData;
procedure WriteJSON(const Filename: string; Data: TJSONData);
function HashText(const S: string): string;
function HashFile(const Filename: string): string;
function CompareVersions(const A, B: string): integer;
function Child(Node: TDOMNode; const Path: string): TDOMNode;
function Attr(Node: TDOMNode; const Name: string; const Default: string = ''): string;
function XMLValue(Node: TDOMNode; const Path: string; const Default: string = ''): string;
function NativePath(const S: string): string;
function AbsoluteFrom(const S, Base: string): string;
procedure SafeRelative(const S: string; AllowEmpty: boolean = False);
procedure SafeComponent(const S: string);
procedure CheckNoLinks(const Path: string);
procedure DeleteTree(const Path: string);
function RunCommand(const Exe: string; Args: TStrings; out Output: string; const WorkDir: string = ''; TimeoutMS: integer = 0): integer;
function CommandText(const Exe: string; Args: TStrings): string;
function ExeSuffix: string;
procedure SplitArguments(const Text: string; Args: TStrings);

implementation

uses jsonparser, fpsha256, Process, StrUtils, {$ifdef unix}BaseUnix,{$endif} DateUtils;

procedure SplitArguments(const Text: string; Args: TStrings);
var
  I: integer;
  Quote: char;
  Token: string;
  Started: boolean;
begin
  Args.Clear;
  I := 1;
  Quote := #0;
  Token := '';
  Started := False;
  while I <= Length(Text) do
  begin
    if (Text[I] = '\') and (Quote <> '''') and (I < Length(Text)) and (Text[I + 1] in ['\', '"']) then
    begin
      Inc(I);
      Token := Token + Text[I];
      Started := True;
    end
    else if (Quote = #0) and (Text[I] in ['"', '''']) then
    begin
      Quote := Text[I];
      Started := True;
    end
    else if (Quote <> #0) and (Text[I] = Quote) then Quote := #0
    else if (Quote = #0) and (Text[I] in [' ', #9]) then
    begin
      if Started then Args.Add(Token);
      Token := '';
      Started := False;
    end
    else
    begin
      Token := Token + Text[I];
      Started := True;
    end;
    Inc(I);
  end;
  if Quote <> #0 then raise EPkgError.Create('Unmatched quote in launch arguments');
  if Started then Args.Add(Token);
end;

function UserHome: string;
begin
  Result := GetEnvironmentVariable('HOME');
  if Result = '' then Result := GetUserDir;
  Result := IncludeTrailingPathDelimiter(Result);
end;

function BaseFolder(const VariableName, Fallback: string): string;
begin
  Result := GetEnvironmentVariable(VariableName);
  if Result = '' then Result := UserHome + Fallback;
  Result := IncludeTrailingPathDelimiter(Result);
end;

function ConfigRoot: string;
begin
  {$ifdef windows}
Result := BaseFolder('LOCALAPPDATA', 'AppData/Local');
  {$else}
  {$ifdef darwin}
Result := UserHome + 'Library/Application Support/';
  {$else}
  Result := BaseFolder('XDG_CONFIG_HOME', '.config');
  {$endif}
  {$endif}
  Result := Result + StateName;
end;

function DataRoot: string;
begin
  {$ifdef windows}
Result := BaseFolder('LOCALAPPDATA', 'AppData/Local');
  {$else}
  {$ifdef darwin}
Result := UserHome + 'Library/Application Support/';
  {$else}
  Result := BaseFolder('XDG_DATA_HOME', '.local/share');
  {$endif}
  {$endif}
  Result := Result + StateName + PathDelim + 'packages';
end;

function CacheRoot: string;
begin
  {$ifdef windows}
Result := BaseFolder('LOCALAPPDATA', 'AppData/Local') + StateName + '/cache';
  {$else}
  {$ifdef darwin}
Result := UserHome + 'Library/Caches/' + StateName;
  {$else}
  Result := BaseFolder('XDG_CACHE_HOME', '.cache') + StateName;
  {$endif}
  {$endif}
end;

function SettingsFile: string;
begin
  Result := ConfigRoot + PathDelim + 'settings.json';
end;

function ResultsFile: string;
begin
  Result := ExtractFileDir(DataRoot) + PathDelim + 'results.json';
end;

function SystemPath(const Path: string): string;
begin
  // A test can point the system folders at a tree of its own.
  Result := GetEnvironmentVariable(UpperCase(StateName) + '_SYSTEM_ROOT') + Path;
end;

function RealPath(const Path: string): string;
  {$ifdef unix}
var
  Rest, Done, Part, Target: string;
  P, Hops: integer;
  {$endif}
begin
  Result := ExcludeTrailingPathDelimiter(ExpandFileName(Path));
  {$ifdef unix}
  Hops := 0;
  Rest := Result;
  Done := '';
  while Rest <> '' do
  begin
    P := PosEx('/', Rest, 2);
    if P = 0 then P := Length(Rest) + 1;
    Part := Copy(Rest, 1, P - 1);
    Rest := Copy(Rest, P, MaxInt);
    Target := fpReadLink(Done + Part);
    if (Target <> '') and (Hops < 40) then
    begin
      Inc(Hops);
      if Target[1] <> '/' then Target := Done + '/' + Target;
      Rest := ExcludeTrailingPathDelimiter(ExpandFileName(Target + Rest));
      Done := '';
    end
    else
      Done := Done + Part;
  end;
  if Done <> '' then Result := Done;
  {$endif}
end;

function LoadSettings: TJSONObject;
var
  Data: TJSONData;
begin
  if not FileExists(SettingsFile) then Exit(TJSONObject.Create);
  Data := ReadJSON(SettingsFile);
  if not (Data is TJSONObject) then
  begin
    Data.Free;
    raise EPkgError.Create('Invalid settings file: ' + SettingsFile);
  end;
  Result := TJSONObject(Data);
end;

procedure SaveSettings(Settings: TJSONObject);
begin
  // The file can hold site tokens, so only its owner may read it.
  WriteText(SettingsFile, Settings.FormatJSON, True);
end;

function ReadText(const Filename: string): string;
var
  S: TFileStream;
begin
  S := TFileStream.Create(Filename, fmOpenRead or fmShareDenyWrite);
  try
    if S.Size > ArchiveLimit then raise EPkgError.Create('File exceeds size cap: ' + Filename);
    SetLength(Result, S.Size);
    if Length(Result) > 0 then S.ReadBuffer(Result[1], Length(Result));
  finally
    S.Free;
  end;
end;

procedure WriteText(const Filename, Content: string; OwnerOnly: boolean);
var
  S: TFileStream;
  Temp: string;
begin
  CheckNoLinks(ExtractFileDir(ExpandFileName(Filename)));
  if not ForceDirectories(ExtractFileDir(ExpandFileName(Filename))) then
    raise EPkgError.Create('Cannot create folder for ' + Filename);
  Temp := GetTempFileName(ExtractFileDir(ExpandFileName(Filename)), '.write-');
  try
    if OwnerOnly then S := TFileStream.Create(Temp, fmCreate, &600)
    else
      S := TFileStream.Create(Temp, fmCreate);
    try
      {$ifdef unix}
      if OwnerOnly then fpChmod(Temp, &600);
      {$endif}
      if Content <> '' then S.WriteBuffer(Content[1], Length(Content));
    finally
      S.Free;
    end;
    if not RenameFile(Temp, Filename) then raise EPkgError.Create('Cannot replace ' + Filename);
  finally
    if FileExists(Temp) then DeleteFile(Temp);
  end;
end;

function ReadJSON(const Filename: string): TJSONData;
begin
  Result := GetJSON(ReadText(Filename));
end;

procedure WriteJSON(const Filename: string; Data: TJSONData);
begin
  WriteText(Filename, Data.FormatJSON);
end;

function HashText(const S: string): string;
var
  Stream: TStringStream;
begin
  Stream := TStringStream.Create(S);
  try
    Result := LowerCase(TSHA256.StreamHexa(Stream));
  finally
    Stream.Free;
  end;
end;

function HashFile(const Filename: string): string;
var
  Stream: TFileStream;
begin
  Stream := TFileStream.Create(Filename, fmOpenRead or fmShareDenyWrite);
  try
    Result := LowerCase(TSHA256.StreamHexa(Stream));
  finally
    Stream.Free;
  end;
end;

function CompareVersions(const A, B: string): integer;
var
  AA, BB: TStringArray;
  I, N: integer;
  X, Y: string;

  function Part(const P: string): string;
  var
    C: char;
  begin
    Result := P;
    for C in P do if not (C in ['0'..'9']) then raise EPkgError.Create('Invalid numeric version: ' + P);
    while (Length(Result) > 0) and (Result[1] = '0') do Delete(Result, 1, 1);
  end;

begin
  AA := A.Split('.');
  BB := B.Split('.');
  N := Length(AA);
  if Length(BB) > N then N := Length(BB);
  for I := 0 to N - 1 do
  begin
    X := '';
    Y := '';
    if I < Length(AA) then X := Part(AA[I]);
    if I < Length(BB) then Y := Part(BB[I]);
    if Length(X) < Length(Y) then Exit(-1);
    if Length(X) > Length(Y) then Exit(1);
    if X < Y then Exit(-1);
    if X > Y then Exit(1);
  end;
  Result := 0;
end;

function Child(Node: TDOMNode; const Path: string): TDOMNode;
var
  P: string;
begin
  Result := Node;
  for P in Path.Split('/') do
  begin
    if Result = nil then Exit;
    if P <> '' then Result := Result.FindNode(unicodestring(P));
  end;
end;

function Attr(Node: TDOMNode; const Name: string; const Default: string): string;
begin
  Result := Default;
  if (Node <> nil) and (Node is TDOMElement) and TDOMElement(Node).HasAttribute(unicodestring(Name)) then
    Result := UTF8Encode(TDOMElement(Node).GetAttribute(unicodestring(Name)));
end;

function XMLValue(Node: TDOMNode; const Path: string; const Default: string): string;
begin
  Result := Attr(Child(Node, Path), 'Value', Default);
end;

function NativePath(const S: string): string;
begin
  Result := StringReplace(S, '\', PathDelim, [rfReplaceAll]);
end;

function AbsoluteFrom(const S, Base: string): string;
var
  P: string;
begin
  P := NativePath(S);
  if (P = '~') then P := UserHome
  else if AnsiStartsStr('~/', P) then P := UserHome + Copy(P, 3, MaxInt);
  if not ((ExtractFileDrive(P) <> '') or ((P <> '') and (P[1] = PathDelim))) then P := IncludeTrailingPathDelimiter(Base) + P;
  Result := ExcludeTrailingPathDelimiter(ExpandFileName(P));
end;

procedure SafeRelative(const S: string; AllowEmpty: boolean);
var
  P, Stem: string;
  C: char;
begin
  if (S = '') and AllowEmpty then Exit;
  if (S = '') or (S[1] in ['/', '\']) or (Pos(':', S) > 0) or (Pos('\', S) > 0) then
    raise EPkgError.Create('Unsafe relative path: ' + S);
  for C in S do if Ord(C) < 32 then raise EPkgError.Create('Control character in path');
  for P in S.Split('/') do
  begin
    if (P = '..') or (P = '.') then raise EPkgError.Create('Unsafe path component: ' + S);
    if P = '' then Continue;
    if (P[Length(P)] in ['.', ' ']) or (Length(P) > 255) then raise EPkgError.Create('Unsafe path component: ' + S);
    Stem := UpperCase(P.Split('.')[0]);
    if (Stem = 'CON') or (Stem = 'PRN') or (Stem = 'AUX') or (Stem = 'NUL') or ((Length(Stem) = 4) and ((Copy(Stem, 1, 3) = 'COM') or
      (Copy(Stem, 1, 3) = 'LPT')) and (Stem[4] in ['1'..'9'])) then raise EPkgError.Create('Reserved device name in path: ' + S);
  end;
end;

procedure SafeComponent(const S: string);
var
  C: char;
begin
  SafeRelative(S);
  for C in S do if not (C in ['a'..'z', 'A'..'Z', '0'..'9', '-', '_', '.']) then
      raise EPkgError.Create('Unsafe folder name: ' + S);
  if S[Length(S)] = '.' then raise EPkgError.Create('Unsafe folder name: ' + S);
end;

procedure CheckNoLinks(const Path: string);
var
  P: string;
  {$ifdef unix}
 Info: Stat; 
  {$endif}
begin
  P := ExpandFileName(Path);
  while P <> '' do
  begin
    {$ifdef unix}
    if (fpLStat(P, Info) = 0) and FPS_ISLNK(Info.st_mode) then
      raise EPkgError.Create('Symbolic link in storage path: ' + P);
    {$else}
    if (FileGetAttr(P) <> -1) and ((FileGetAttr(P) and faSymLink) <> 0) then
      raise EPkgError.Create('Link in storage path: ' + P);
    {$endif}
    if ExtractFileDir(P) = P then Break;
    P := ExtractFileDir(P);
  end;
end;

procedure DeleteTree(const Path: string);
var
  SR: TSearchRec;
  P: string;
begin
  CheckNoLinks(Path);
  if FindFirst(IncludeTrailingPathDelimiter(Path) + '*', faAnyFile, SR) = 0 then
  try
    repeat
      if (SR.Name = '.') or (SR.Name = '..') then Continue;
      P := IncludeTrailingPathDelimiter(Path) + SR.Name;
      CheckNoLinks(P);
      if (SR.Attr and faDirectory) <> 0 then DeleteTree(P)
      else if not DeleteFile(P) then raise EPkgError.Create('Cannot delete ' + P);
    until FindNext(SR) <> 0;
  finally
    FindClose(SR);
  end;
  if DirectoryExists(Path) and not RemoveDir(Path) then raise EPkgError.Create('Cannot remove ' + Path);
end;

function CommandText(const Exe: string; Args: TStrings): string;
var
  S: string;
begin
  Result := AnsiQuotedStr(Exe, '"');
  for S in Args do Result := Result + ' ' + AnsiQuotedStr(S, '"');
end;

function RunCommand(const Exe: string; Args: TStrings; out Output: string; const WorkDir: string; TimeoutMS: integer): integer;
var
  P: TProcess;
  Buffer: array[0..8191] of byte;
  N: longint;
  Chunk: string;
  Started: QWord;
begin
  Output := '';
  P := TProcess.Create(nil);
  try
    P.Executable := Exe;
    P.Parameters.Assign(Args);
    P.Options := [poUsePipes, poStderrToOutPut];
    if WorkDir <> '' then P.CurrentDirectory := WorkDir;
    P.Execute;
    P.CloseInput;
    Started := GetTickCount64;
    repeat
      // A program that outlives its time limit is stopped and counts as failed.
      if (TimeoutMS > 0) and (GetTickCount64 - Started > QWord(TimeoutMS)) then
      begin
        P.Terminate(1);
        P.WaitOnExit;
        Exit(-1);
      end;
      while P.Output.NumBytesAvailable > 0 do
      begin
        N := P.Output.Read(Buffer, SizeOf(Buffer));
        SetString(Chunk, pansichar(@Buffer[0]), N);
        Output := Output + Chunk;
        if Length(Output) > IndexLimit then Delete(Output, 1, Length(Output) - IndexLimit);
      end;
      if not P.Running then
      begin
        if P.Output.NumBytesAvailable = 0 then Break;
      end
      else
        Sleep(10);
    until False;
    P.WaitOnExit;
    Result := P.ExitCode;
  finally
    P.Free;
  end;
end;

function ExeSuffix: string;
begin
  {$ifdef windows}
 Result := '.exe'; 
  {$else}
  Result := '';
  {$endif}
end;

end.
