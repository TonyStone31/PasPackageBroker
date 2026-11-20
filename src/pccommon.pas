{ PasPackageBroker
  Copyright (C) 2026 Tony Stone
  SPDX-License-Identifier: 0BSD (the text is in the file LICENSE) }

unit pcCommon;
{$mode objfpc}{$H+}
interface

uses Classes, SysUtils, fpjson, DOM;

const
  ProductName = 'PasPackageBroker';
  // The release, the same as the file VERSION (a check of the tests holds them equal).
  ProductVersion = '0.1.0';
  // The short form of the name, for where the long one does not fit.
  ShortName = 'PPB';
  // The command line program.  The state folders carry this name too.
  CommandName = 'ppb';
  // The window program's file.
  WindowName = 'PasPackageBroker';
  // Where the source code, the releases and the issues are.
  ProjectAddress = 'https://github.com/TonyStone31/PasPackageBroker';
  // The catalog site offered on first start.
  DefaultSite = 'https://pascal.chat';
  // Whether a site added in the window also lists packages it has not
  // reviewed yet, and whether the list shows them.  On while few are reviewed.
  ListUnreviewedByDefault = True;
  StateName = CommandName;
  ManifestName = '.' + StateName + '.json';
  // The site recorded for a package that came from no catalog.
  UnlistedSite = 'unlisted';
  {$push}{$warn 5044 off}
  // The attribute of a link or reparse point.  It is on every system this
  // program runs on; the compiler calls it not portable.
  LinkAttribute = faSymLink;
  {$pop}
  IndexLimit = 32 * 1024 * 1024;
  ArchiveLimit = 512 * 1024 * 1024;

type
  // What an antivirus did, when that made an operation fail.
  TAntivirusHit = (ahNone, ahBlocked, ahGone);

  EPkgError = class(Exception)
  public
    Antivirus: TAntivirusHit;
    // The HTTP status of a site's answer that made it fail, 0 for none.
    Status: integer;
    constructor CreateAntivirus(Hit: TAntivirusHit; const Msg: string);
    constructor CreateStatus(AStatus: integer; const Msg: string);
  end;

  EUsage = class(EPkgError);
  // A file written a moment ago is gone or cannot be opened: an antivirus took it.
  EVanished = class(EPkgError)
  public
    Path: string;
  end;

  TLogEvent = procedure(const S: string) of object;
  { What a log line says, for a log that shows it in a color.  The tool
    kinds are lines of lazbuild and the compiler passed through. }
  TLogKind = (lkInfo, lkStep, lkCommand, lkSuccess, lkWarning, lkError, lkTool, lkToolError, lkToolWarning, lkToolHint, lkToolQuiet);
  TLogKindEvent = procedure(Kind: TLogKind; const S: string) of object;

var
  // The most an archive may unpack to.  A test can lower it.
  ExpandedLimit: int64 = int64(2) * 1024 * 1024 * 1024;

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
{ A new file in Folder that no other program has: its name starts with
  Prefix and ends in random letters.  The caller frees the stream. }
function NewPrivateFile(const Folder, Prefix: string; OwnerOnly: boolean; out Filename: string): THandleStream;
{ A new empty folder in Parent with a random name that starts with Prefix. }
function NewPrivateFolder(const Parent, Prefix: string): string;
{ Puts Source in the place of Target, also when Target exists. }
function MoveOver(const Source, Target: string): boolean;
{ One program at a time changes the settings, site list and results files.
  Each LockState needs its UnlockState. }
procedure LockState;
procedure UnlockState;
function StateLockFolder: string;
{ Whether a program with this process number is running now. }
function ProcessAlive(PID: int64): boolean;
{ A lock folder that names its owner: MakeLock fails when the folder
  exists, LockOwner gives the process number written in it (0 when none
  is written) and DropLock removes the folder. }
function MakeLock(const Folder: string): boolean;
function LockOwner(const Folder: string): int64;
function DropLock(const Folder: string): boolean;
{ Whether standard input is a terminal a person can answer on. }
function StdinIsTerminal: boolean;
{ Lets only the user who owns the file read and write it.  False where
  that could not be done. }
function RestrictToOwner(const Filename: string): boolean;
{ Whether only its owner may read the file, on systems with file modes.
  True elsewhere. }
function RestrictedToOwner(const Filename: string): boolean;
{ The bytes of every file in a folder and below it. }
function FolderSize(const Path: string): int64;
{ Text for a terminal or a log: control characters, and the characters
  that reverse or hide text, are shown as codes.  KeepLines leaves line
  ends as they are, for output that has several lines. }
function Printable(const S: string; KeepLines: boolean = False): string;
{ Whether a system error says an antivirus blocked or removed the file:
  ERROR_VIRUS_INFECTED (225) and ERROR_VIRUS_DELETED (226) on Windows. }
function AntivirusError(Code: integer): boolean;
{ Whether a program's output says that a file it wanted was blocked or
  removed by an antivirus, in the words of this system. }
function AntivirusOutput(const Output: string): boolean;
{ Who takes such a file away, in the words of this system. }
function AntivirusName: string;
{ The sentence after a report of such a file: where the user sees more. }
function AntivirusMore: string;
{ S cut into lines at CR LF, LF or a lone CR.  A line end at the very end
  makes no empty last line. }
procedure SplitLines(const S: string; Lines: TStrings);
{ The kind of a line of lazbuild or compiler output, from its words. }
function ToolLineKind(const Line: string): TLogKind;
{ The line of tool output that says best why it failed: the first error,
  else the last line that is not empty. }
function ToolFailure(const Output: string): string;
function HasControls(const S: string): boolean;
{ A text as a sentence: with a period at its end unless it ends in one, or
  in a question or exclamation mark.  WithoutStop takes those away. }
function WithStop(const S: string): string;
function WithoutStop(const S: string): string;
{ S without mail addresses, for text that is shown: "<name@host>" and a
  bare name@host are taken out, with brackets left empty by that. }
function WithoutAddresses(const S: string): string;
{ Whether Path is Folder or lies inside it.  Both are compared as this
  system compares file names. }
function PathInside(const Folder, Path: string): boolean;
function SamePath(const A, B: string): boolean;
{ The same with the rules given: Windows takes both slashes and drive
  letters, FoldCase ignores letter case. }
function PathInsideBy(const Folder, Path: string; WindowsRules, FoldCase: boolean): boolean;
{ S in lower case for every script the run-time library knows. }
function FoldCase(const S: string): string;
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
{ Runs Exe and returns its exit code, with its output and errors in
  Output.  PathFirst, when given, is put in front of PATH for that program
  alone: the environment of this program is not changed.  OnLine, when
  given, gets each line of the output as it comes.  A program without a
  console of its own (the window on Windows) starts it with none either. }
function RunCommand(const Exe: string; Args: TStrings; out Output: string; const WorkDir: string = ''; TimeoutMS: integer = 0;
  const PathFirst: string = ''; OnLine: TLogEvent = nil): integer;
function CommandText(const Exe: string; Args: TStrings): string;
function ExeSuffix: string;
procedure SplitArguments(const Text: string; Args: TStrings);

implementation

uses jsonparser, fpsha256, Process, StrUtils, Character, {$ifdef unix}BaseUnix, termio,{$endif} DateUtils, pcStrings;

  {$ifdef windows}
// Declared here: the Windows unit has its own DeleteFile and CreateDir.
function MoveFileExW(Existing, Replacement: pwidechar; Flags: longword): longbool; stdcall; external 'kernel32' Name 'MoveFileExW';
function CreateFileW(Name: pwidechar; Access, Share: longword; Security: pointer; Creation, Flags: longword; Template: THandle): THandle;
  stdcall; external 'kernel32' Name 'CreateFileW';
function OpenProcess(Access: longword; Inherit: longbool; PID: longword): THandle; stdcall; external 'kernel32' Name 'OpenProcess';
function GetExitCodeProcess(Process: THandle; out Code: longword): longbool; stdcall; external 'kernel32' Name 'GetExitCodeProcess';
function CloseHandle(H: THandle): longbool; stdcall; external 'kernel32' Name 'CloseHandle';
function GetCurrentProcess: THandle; stdcall; external 'kernel32' Name 'GetCurrentProcess';
function GetStdHandle(Which: longword): THandle; stdcall; external 'kernel32' Name 'GetStdHandle';
function GetFileType(H: THandle): longword; stdcall; external 'kernel32' Name 'GetFileType';
function GetConsoleOutputCP: longword; stdcall; external 'kernel32' Name 'GetConsoleOutputCP';
function SetConsoleOutputCP(CodePage: longword): longbool; stdcall; external 'kernel32' Name 'SetConsoleOutputCP';
function LocalFree(P: pointer): pointer; stdcall; external 'kernel32' Name 'LocalFree';
function OpenProcessToken(Process: THandle; Access: longword; out Token: THandle): longbool; stdcall; external 'advapi32' Name 'OpenProcessToken';
function GetTokenInformation(Token: THandle; InfoClass: longword; Info: pointer; Size: longword; out Needed: longword): longbool;
  stdcall; external 'advapi32' Name 'GetTokenInformation';
function ConvertSidToStringSidW(Sid: pointer; out Text: pwidechar): longbool; stdcall; external 'advapi32' Name 'ConvertSidToStringSidW';
function ConvertStringSecurityDescriptorToSecurityDescriptorW(Text: pwidechar; Revision: longword; out Descriptor: pointer; Size: pointer): longbool;
  stdcall; external 'advapi32' Name 'ConvertStringSecurityDescriptorToSecurityDescriptorW';
function GetSecurityDescriptorDacl(Descriptor: pointer; out Present: longbool; out List: pointer; out Defaulted: longbool): longbool;
  stdcall; external 'advapi32' Name 'GetSecurityDescriptorDacl';
function SetNamedSecurityInfoW(Name: pwidechar; Kind, Info: longword; Owner, Group, List, Audit: pointer): longword;
  stdcall; external 'advapi32' Name 'SetNamedSecurityInfoW';
  {$endif}

var
  StateGuard: TRTLCriticalSection;
  StateDepth: integer;

constructor EPkgError.CreateAntivirus(Hit: TAntivirusHit; const Msg: string);
begin
  inherited Create(Msg);
  Antivirus := Hit;
end;

constructor EPkgError.CreateStatus(AStatus: integer; const Msg: string);
begin
  inherited Create(Msg);
  Status := AStatus;
end;

function FoldCase(const S: string): string;
begin
  Result := UTF8Encode(TCharacter.ToLower(UTF8Decode(S)));
end;

function WithoutStop(const S: string): string;
begin
  Result := Trim(S);
  while (Result <> '') and (Result[Length(Result)] in ['.', '!', '?', ' ']) do Delete(Result, Length(Result), 1);
end;

function WithStop(const S: string): string;
begin
  Result := Trim(S);
  if (Result <> '') and not (Result[Length(Result)] in ['.', '!', '?']) then Result := Result + '.';
end;

function HasControls(const S: string): boolean;
begin
  Result := Printable(S) <> S;
end;

function WithoutAddresses(const S: string): string;
const
  Ends = [' ', #9, '<', '>', '(', ')', '[', ']', ',', ';', '"'];
var
  I, First, Last: integer;
begin
  Result := S;
  I := Pos('@', Result);
  while I > 0 do
  begin
    First := I;
    while (First > 1) and not (Result[First - 1] in Ends) do Dec(First);
    Last := I;
    while (Last < Length(Result)) and not (Result[Last + 1] in Ends) do Inc(Last);
    // An address has something on both sides of the sign.
    if (First < I) and (Last > I) then
    begin
      // Its own pair of brackets goes with it.
      if (First > 1) and (Last < Length(Result)) and (((Result[First - 1] = '<') and (Result[Last + 1] = '>')) or
        ((Result[First - 1] = '(') and (Result[Last + 1] = ')'))) then
      begin
        Dec(First);
        Inc(Last);
      end;
      Delete(Result, First, Last - First + 1);
      I := First - 1;
    end;
    repeat
      Inc(I);
    until (I > Length(Result)) or (Result[I] = '@');
    if I > Length(Result) then I := 0;
  end;
  while Pos('  ', Result) > 0 do Result := StringReplace(Result, '  ', ' ', [rfReplaceAll]);
  Result := StringReplace(Result, ' ,', ',', [rfReplaceAll]);
  Result := Trim(Result);
end;

function Printable(const S: string; KeepLines: boolean): string;
var
  I, N: integer;
  C: char;
  Source: string;
begin
  Result := '';
  Source := S;
  // A lone CR ends a line as well: the log shows each line as one.
  if KeepLines then Source := StringReplace(StringReplace(Source, #13#10, #10, [rfReplaceAll]), #13, #10, [rfReplaceAll]);
  N := Length(Source);
  I := 1;
  while I <= N do
  begin
    C := Source[I];
    if KeepLines and (C in [#9, #10]) then Result := Result + C
    else if C = #9 then Result := Result + '\t'
    else if C = #10 then Result := Result + '\n'
    else if C = #13 then Result := Result + '\r'
    else if (C < #32) or (C = #127) then Result := Result + '\x' + IntToHex(Ord(C), 2)
    // U+0080 to U+009F: the second set of control characters.
    else if (C = #$C2) and (I < N) and (Source[I + 1] in [#$80..#$9F]) then
    begin
      Result := Result + '\u00' + IntToHex(Ord(Source[I + 1]), 2);
      Inc(I);
    end
    // U+200E, U+200F, U+202A to U+202E and U+2066 to U+2069 change the direction of text.
    else if (C = #$E2) and (I + 1 < N) and (((Source[I + 1] = #$80) and (Source[I + 2] in [#$8E, #$8F, #$AA..#$AE])) or
      ((Source[I + 1] = #$81) and (Source[I + 2] in [#$A6..#$A9]))) then
    begin
      Result := Result + '\u20' + IntToHex(((Ord(Source[I + 1]) and $3F) shl 6) or (Ord(Source[I + 2]) and $3F), 2);
      Inc(I, 2);
    end
    else
      Result := Result + C;
    Inc(I);
  end;
end;

function AntivirusError(Code: integer): boolean;
begin
  {$ifdef windows}
  Result := (Code = 225) or (Code = 226);
  {$else}
  Result := False;
  {$endif}
end;

function AntivirusOutput(const Output: string): boolean;
begin
  {$ifdef windows}
  Result := (Pos(WithoutStop(SysErrorMessage(225)), Output) > 0) or (Pos(WithoutStop(SysErrorMessage(226)), Output) > 0);
  {$else}
  Result := False;
  {$endif}
end;

function AntivirusName: string;
begin
  {$ifdef windows}
  Result := rsAntivirusWindows;
  {$else}
  Result := rsAntivirusOther;
  {$endif}
end;

function AntivirusMore: string;
begin
  {$ifdef windows}
  Result := ' ' + rsProtectionHistory;
  {$else}
  Result := '';
  {$endif}
end;

procedure SplitLines(const S: string; Lines: TStrings);
var
  I, Start: integer;
begin
  Lines.Clear;
  Start := 1;
  I := 1;
  while I <= Length(S) do
  begin
    if S[I] in [#10, #13] then
    begin
      Lines.Add(Copy(S, Start, I - Start));
      if (S[I] = #13) and (I < Length(S)) and (S[I + 1] = #10) then Inc(I);
      Start := I + 1;
    end;
    Inc(I);
  end;
  if Start <= Length(S) then Lines.Add(Copy(S, Start, MaxInt))
  else if S = '' then Lines.Add('');
end;

function ToolLineKind(const Line: string): TLogKind;
var
  L: string;
begin
  L := LowerCase(Line);
  // The compiler writes "file(12,3) Error: ...", lazbuild "Error: (lazarus) ...".
  if (Pos('error:', L) > 0) or (Pos('fatal:', L) > 0) then Result := lkToolError
  else if Pos('warning:', L) > 0 then Result := lkToolWarning
  else if (Pos('hint:', L) > 0) or (Pos('note:', L) > 0) then Result := lkToolHint
  // What every compile says, of no news.
  else if (Trim(L) = '') or (Pos('lines compiled', L) > 0) or (Pos(' issued', L) > 0) or (Pos('target os:', L) > 0) or (Pos('copyright (c)', L) > 0) or
    (Pos('free pascal compiler version', L) > 0) or (Pos('compiling ', L) > 0) or (Pos('assembling ', L) > 0) or (Pos('linking ', L) > 0) or (Pos('info: (lazarus)', L) > 0) then
    Result := lkToolQuiet
  else
    Result := lkTool;
end;

function ToolFailure(const Output: string): string;
var
  Lines: TStringList;
  I: integer;
begin
  Result := '';
  Lines := TStringList.Create;
  try
    SplitLines(Output, Lines);
    for I := 0 to Lines.Count - 1 do
      if ToolLineKind(Lines[I]) = lkToolError then Exit(Trim(Lines[I]));
    for I := Lines.Count - 1 downto 0 do
      if Trim(Lines[I]) <> '' then Exit(Trim(Lines[I]));
  finally
    Lines.Free;
  end;
end;

function PathParts(const Path: string; WindowsRules, Fold: boolean): string;
var
  S, Part: string;
begin
  S := Path;
  if WindowsRules then S := StringReplace(S, '\', '/', [rfReplaceAll]);
  if Fold then S := FoldCase(S);
  // One slash between parts, one in front and one behind.
  Result := '/';
  for Part in S.Split('/') do
    if (Part <> '') and (Part <> '.') then Result := Result + Part + '/';
end;

function PathInsideBy(const Folder, Path: string; WindowsRules, FoldCase: boolean): boolean;
var
  F, P: string;
begin
  F := PathParts(Folder, WindowsRules, FoldCase);
  P := PathParts(Path, WindowsRules, FoldCase);
  Result := (Folder <> '') and (Copy(P, 1, Length(F)) = F);
end;

function PathInside(const Folder, Path: string): boolean;
begin
  {$ifdef windows}
  Result := PathInsideBy(ExpandFileName(Folder), ExpandFileName(Path), True, True);
  {$else}
  Result := PathInsideBy(ExpandFileName(Folder), ExpandFileName(Path), False, {$ifdef darwin}True{$else}False{$endif});
  {$endif}
end;

function SamePath(const A, B: string): boolean;
begin
  Result := PathInside(A, B) and PathInside(B, A);
end;

function RandomLetters: string;
var
  G: TGUID;
begin
  CreateGUID(G);
  Result := LowerCase(StringReplace(Copy(GUIDToString(G), 2, 36), '-', '', [rfReplaceAll]));
end;

function NewPrivateFile(const Folder, Prefix: string; OwnerOnly: boolean; out Filename: string): THandleStream;
var
  Tries: integer;
  H: THandle;
begin
  for Tries := 1 to 20 do
  begin
    Filename := IncludeTrailingPathDelimiter(Folder) + Prefix + RandomLetters + '.tmp';
    // The file must not exist: nothing another program put there is opened.
    {$ifdef unix}
    if OwnerOnly then H := fpOpen(Filename, O_WRONLY or O_CREAT or O_EXCL, &600)
    else
      H := fpOpen(Filename, O_WRONLY or O_CREAT or O_EXCL, &666);
    if H <> -1 then Exit(THandleStream.Create(H));
  {$else}
    // Write access, no sharing, fail when the file exists.
    H := CreateFileW(pwidechar(unicodestring(Filename)), $40000000, 0, nil, 1, $80, 0);
    if H <> THandle(-1) then Exit(THandleStream.Create(H));
  {$endif}
  end;
  Filename := '';
  raise EPkgError.CreateFmt(rsCannotCreateFileIn, [Folder]);
end;

function NewPrivateFolder(const Parent, Prefix: string): string;
var
  Tries: integer;
begin
  for Tries := 1 to 20 do
  begin
    Result := IncludeTrailingPathDelimiter(Parent) + Prefix + RandomLetters;
    if CreateDir(Result) then Exit;
  end;
  raise EPkgError.CreateFmt(rsCannotCreateFolderIn, [Parent]);
end;

function MoveOver(const Source, Target: string): boolean;
  {$ifdef windows}
var
  Tries: integer;
  {$endif}
begin
  {$ifdef windows}
  // Replace an existing file, and return when the change is on the disk.
  // Windows refuses while another program has Target open to read it, so
  // this waits up to two seconds for that reader to finish.
  for Tries := 1 to 100 do
  begin
    Result := MoveFileExW(pwidechar(unicodestring(Source)), pwidechar(unicodestring(Target)), 1 or 8);
    // 5 is "access denied" and 32 "used by another process".
    if Result or not (GetLastOSError in [5, 32]) then Break;
    Sleep(20);
  end;
  {$else}
  Result := RenameFile(Source, Target);
  {$endif}
end;

function StateLockFolder: string;
begin
  Result := ConfigRoot + PathDelim + '.' + StateName + '-settings-lock';
end;

function ProcessAlive(PID: int64): boolean;
{$ifdef windows}
var
  H: THandle;
  Code: longword;
begin
  if PID <= 0 then Exit(False);
  // Leave to ask for the exit code only.
  H := OpenProcess($1000, False, longword(PID));
  // Access refused means there is such a process, owned by somebody else.
  if H = 0 then Exit(GetLastOSError = 5);
  Result := GetExitCodeProcess(H, Code) and (Code = 259);
  CloseHandle(H);
end;
  {$else}
begin
  if PID <= 0 then Exit(False);
  // Signal 0 sends nothing and tells whether the process is there.
  Result := (fpKill(PID, 0) = 0) or (fpGetErrno = ESysEPERM);
end;
{$endif}

function MakeLock(const Folder: string): boolean;
begin
  Result := CreateDir(Folder);
  if Result then
  try
    WriteText(Folder + PathDelim + 'owner', IntToStr(GetProcessID));
  except
    on Exception do ;
  end;
end;

function LockOwner(const Folder: string): int64;
begin
  Result := 0;
  try
    if FileExists(Folder + PathDelim + 'owner') then Result := StrToInt64Def(Trim(ReadText(Folder + PathDelim + 'owner')), 0);
  except
    on Exception do Result := 0;
  end;
end;

function DropLock(const Folder: string): boolean;
begin
  if FileExists(Folder + PathDelim + 'owner') then DeleteFile(Folder + PathDelim + 'owner');
  Result := RemoveDir(Folder);
end;

function StdinIsTerminal: boolean;
begin
  {$ifdef windows}
  // 2 is a character device: the console.
  Result := GetFileType(GetStdHandle(longword(-10))) = 2;
  {$else}
  Result := IsATTY(StdInputHandle) = 1;
  {$endif}
end;

function RestrictToOwner(const Filename: string): boolean;
{$ifdef windows}
var
  Token: THandle;
  Buffer: array[0..255] of byte;
  Needed: longword;
  SidText: pwidechar;
  Descriptor, List: pointer;
  Present, Defaulted: longbool;
  Rule: unicodestring;
begin
  Result := False;
  // The user this program runs as, from its own token.
  if not OpenProcessToken(GetCurrentProcess, 8, Token) then Exit;
  try
    if not GetTokenInformation(Token, 1, @Buffer[0], SizeOf(Buffer), Needed) then Exit;
  finally
    CloseHandle(Token);
  end;
  if not ConvertSidToStringSidW(PPointer(@Buffer[0])^, SidText) then Exit;
  // One rule: full access for that user.  P: nothing is taken over from the folder.
  Rule := 'D:P(A;;FA;;;' + unicodestring(SidText) + ')';
  LocalFree(SidText);
  if not ConvertStringSecurityDescriptorToSecurityDescriptorW(pwidechar(Rule), 1, Descriptor, nil) then Exit;
  try
    if GetSecurityDescriptorDacl(Descriptor, Present, List, Defaulted) and Present then
      // A file, its access list, and the list is not to be widened by the folder's.
      Result := SetNamedSecurityInfoW(pwidechar(unicodestring(Filename)), 1, 4 or $80000000, nil, nil, List, nil) = 0;
  finally
    LocalFree(Descriptor);
  end;
end;
  {$else}
begin
  {$ifdef unix}
  Result := fpChmod(Filename, &600) = 0;
  {$else}
  Result := False;
  {$endif}
end;
{$endif}

function RestrictedToOwner(const Filename: string): boolean;
{$ifdef unix}
var
  Info: Stat;
begin
  Result := (fpStat(Filename, Info) = 0) and (Info.st_mode and &077 = 0);
end;
  {$else}
begin
  Result := True;
end;
{$endif}

function FolderSize(const Path: string): int64;
var
  Rec: TSearchRec;
begin
  Result := 0;
  if FindFirst(IncludeTrailingPathDelimiter(Path) + '*', faAnyFile, Rec) <> 0 then Exit;
  try
    repeat
      if (Rec.Name = '.') or (Rec.Name = '..') then Continue;
      if (Rec.Attr and faDirectory <> 0) and (Rec.Attr and LinkAttribute = 0) then Inc(Result, FolderSize(IncludeTrailingPathDelimiter(Path) + Rec.Name))
      else
        Inc(Result, Rec.Size);
    until FindNext(Rec) <> 0;
  finally
    FindClose(Rec);
  end;
end;

{ Seconds since the settings lock was made, or -1 when there is none. }
function StateLockAge: int64;
var
  Rec: TSearchRec;
begin
  Result := -1;
  // The name starts with a dot, which makes the folder a hidden one.
  if FindFirst(StateLockFolder, faAnyFile, Rec) = 0 then
  begin
    Result := SecondsBetween(Now, Rec.TimeStamp);
    FindClose(Rec);
  end;
end;

procedure LockState;
var
  Started: QWord;
begin
  EnterCriticalSection(StateGuard);
  try
    if StateDepth = 0 then
    begin
      if not ForceDirectories(ConfigRoot) then raise EPkgError.CreateFmt(rsCannotCreate, [ConfigRoot]);
      Started := GetTickCount64;
      while not CreateDir(StateLockFolder) do
      begin
        // A change takes a moment.  A lock a minute old was left by a program that stopped.
        if StateLockAge > 60 then RemoveDir(StateLockFolder)
        else if GetTickCount64 - Started > 10000 then
          raise EPkgError.CreateFmt(rsAnotherChangesSettings, [ProductName, StateLockFolder])
        else
          Sleep(20);
      end;
    end;
    Inc(StateDepth);
  except
    LeaveCriticalSection(StateGuard);
    raise;
  end;
end;

procedure UnlockState;
begin
  Dec(StateDepth);
  if StateDepth = 0 then RemoveDir(StateLockFolder);
  LeaveCriticalSection(StateGuard);
end;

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
  if Quote <> #0 then raise EPkgError.Create(rsUnmatchedQuote);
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
Result := BaseFolder('LOCALAPPDATA', 'AppData\Local');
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
Result := BaseFolder('LOCALAPPDATA', 'AppData\Local');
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
Result := BaseFolder('LOCALAPPDATA', 'AppData\Local') + StateName + '\cache';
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
    raise EPkgError.CreateFmt(rsInvalidSettingsFile, [SettingsFile]);
  end;
  Result := TJSONObject(Data);
end;

procedure SaveSettings(Settings: TJSONObject);
begin
  // The file can hold site tokens, so only its owner may read it.
  WriteText(SettingsFile, Settings.FormatJSON, True);
end;

{ Opens a file for reading.  On Windows a file cannot be opened for the
  moment in which another program replaces it, so this tries for two seconds. }
function OpenForReading(const Filename: string): TFileStream;
  {$ifdef windows}
var
  Tries: integer;
  {$endif}
begin
  {$ifdef windows}
  for Tries := 1 to 100 do
  try
    Exit(TFileStream.Create(Filename, fmOpenRead or fmShareDenyWrite));
  except
    on EFOpenError do
      if FileExists(Filename) then Sleep(20)
      else
        raise;
  end;
  {$endif}
  Result := TFileStream.Create(Filename, fmOpenRead or fmShareDenyWrite);
end;

function ReadText(const Filename: string): string;
var
  S: TFileStream;
begin
  S := OpenForReading(Filename);
  try
    if S.Size > ArchiveLimit then raise EPkgError.CreateFmt(rsFileExceedsSizeCap, [Filename]);
    SetLength(Result, S.Size);
    if Length(Result) > 0 then S.ReadBuffer(Result[1], Length(Result));
  finally
    S.Free;
  end;
end;

procedure WriteText(const Filename, Content: string; OwnerOnly: boolean);
var
  S: THandleStream;
  Temp: string;
begin
  CheckNoLinks(ExtractFileDir(ExpandFileName(Filename)));
  if not ForceDirectories(ExtractFileDir(ExpandFileName(Filename))) then
    raise EPkgError.CreateFmt(rsCannotCreateFolderFor, [Filename]);
  S := NewPrivateFile(ExtractFileDir(ExpandFileName(Filename)), '.write-', OwnerOnly, Temp);
  try
    try
      // The file takes its access rules along when it is moved into place.
      if OwnerOnly then RestrictToOwner(Temp);
      if Content <> '' then S.WriteBuffer(Content[1], Length(Content));
    finally
      FileClose(S.Handle);
      S.Free;
    end;
    if not MoveOver(Temp, Filename) then raise EPkgError.CreateFmt(rsCannotReplace, [Filename]);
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

{ SHA-256 of a stream in lower-case hexadecimal.  The stream is fed in
  pieces here, because TSHA256.Stream of FPC 3.2 reads into the wrong place. }
function HashStream(Stream: TStream): string;
var
  Hash: TSHA256;
  Buffer: array[0..65535] of byte;
  N, I: integer;
begin
  Hash.Init;
  repeat
    N := Stream.Read(Buffer, SizeOf(Buffer));
    if N > 0 then Hash.Update(@Buffer[0], N);
  until N <= 0;
  Hash.Final;
  Result := '';
  for I := Low(Hash.Digest) to High(Hash.Digest) do Result := Result + LowerCase(IntToHex(Hash.Digest[I], 2));
end;

function HashText(const S: string): string;
var
  Stream: TStringStream;
begin
  Stream := TStringStream.Create(S);
  try
    Result := HashStream(Stream);
  finally
    Stream.Free;
  end;
end;

function HashFile(const Filename: string): string;
var
  Stream: TFileStream;
begin
  Stream := OpenForReading(Filename);
  try
    Result := HashStream(Stream);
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
    for C in P do if not (C in ['0'..'9']) then raise EPkgError.CreateFmt(rsInvalidNumericVersion, [P]);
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
  // Both slashes become the one this system uses.
  Result := StringReplace(StringReplace(S, '\', PathDelim, [rfReplaceAll]), '/', PathDelim, [rfReplaceAll]);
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
    raise EPkgError.CreateFmt(rsUnsafeRelativePath, [S]);
  for C in S do if Ord(C) < 32 then raise EPkgError.Create(rsControlCharacterInPath);
  for P in S.Split('/') do
  begin
    if (P = '..') or (P = '.') then raise EPkgError.CreateFmt(rsUnsafePathComponent, [S]);
    if P = '' then Continue;
    if (P[Length(P)] in ['.', ' ']) or (Length(P) > 255) then raise EPkgError.CreateFmt(rsUnsafePathComponent, [S]);
    Stem := UpperCase(P.Split('.')[0]);
    if (Stem = 'CON') or (Stem = 'PRN') or (Stem = 'AUX') or (Stem = 'NUL') or ((Length(Stem) = 4) and ((Copy(Stem, 1, 3) = 'COM') or
      (Copy(Stem, 1, 3) = 'LPT')) and (Stem[4] in ['1'..'9'])) then raise EPkgError.CreateFmt(rsReservedDeviceName, [S]);
  end;
end;

procedure SafeComponent(const S: string);
var
  C: char;
begin
  SafeRelative(S);
  for C in S do if not (C in ['a'..'z', 'A'..'Z', '0'..'9', '-', '_', '.']) then
      raise EPkgError.CreateFmt(rsUnsafeFolderName, [S]);
  if S[Length(S)] = '.' then raise EPkgError.CreateFmt(rsUnsafeFolderName, [S]);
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
      raise EPkgError.CreateFmt(rsSymbolicLinkInStorage, [P]);
    {$else}
    if (FileGetAttr(P) <> -1) and ((FileGetAttr(P) and LinkAttribute) <> 0) then
      raise EPkgError.CreateFmt(rsLinkInStorage, [P]);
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
      else if not DeleteFile(P) then raise EPkgError.CreateFmt(rsCannotDelete, [P]);
    until FindNext(SR) <> 0;
  finally
    FindClose(SR);
  end;
  if DirectoryExists(Path) and not RemoveDir(Path) then raise EPkgError.CreateFmt(rsCannotRemove, [Path]);
end;

function CommandText(const Exe: string; Args: TStrings): string;
var
  S: string;
begin
  Result := AnsiQuotedStr(Exe, '"');
  for S in Args do Result := Result + ' ' + AnsiQuotedStr(S, '"');
end;

{$ifdef windows}
// A job holds the program and everything it starts, so a compiler that
// lazbuild started ends with it.
function CreateJobObjectW(Security: pointer; Name: pwidechar): THandle; stdcall; external 'kernel32' Name 'CreateJobObjectW';
function AssignProcessToJobObject(Job, Process: THandle): longbool; stdcall; external 'kernel32' Name 'AssignProcessToJobObject';
function TerminateJobObject(Job: THandle; Code: longword): longbool; stdcall; external 'kernel32' Name 'TerminateJobObject';
function SetInformationJobObject(Job: THandle; InfoClass: longword; Info: pointer; Size: longword): longbool; stdcall;
  external 'kernel32' Name 'SetInformationJobObject';
function GetConsoleWindow: THandle; stdcall; external 'kernel32' Name 'GetConsoleWindow';

type
  {$packrecords c}
  // JOBOBJECT_EXTENDED_LIMIT_INFORMATION, of which only LimitFlags is set.
  TJobLimits = record
    UserTimePerProcess, UserTimePerJob: int64;
    LimitFlags: longword;
    MinimumWorkingSet, MaximumWorkingSet: PtrUInt;
    ActiveProcessLimit: longword;
    Affinity: PtrUInt;
    PriorityClass, SchedulingClass: longword;
    IoCounters: array[0..5] of QWord;
    ProcessMemoryLimit, JobMemoryLimit, PeakProcessMemoryUsed, PeakJobMemoryUsed: PtrUInt;
  end;
  {$packrecords default}

// The job ends what it holds also when this program ends without
// cleaning up.  0 when it cannot be made so.
function NewJob: THandle;
var
  Limits: TJobLimits;
begin
  Result := CreateJobObjectW(nil, nil);
  if Result = 0 then Exit;
  Limits := Default(TJobLimits);
  // JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE, given as JobObjectExtendedLimitInformation
  Limits.LimitFlags := $2000;
  if not SetInformationJobObject(Result, 9, @Limits, SizeOf(Limits)) then
  begin
    CloseHandle(Result);
    Result := 0;
  end;
end;
{$endif}

const
  // A line longer than this is passed on in pieces of this size.
  ToolLineLimit = 16384;

function RunCommand(const Exe: string; Args: TStrings; out Output: string; const WorkDir: string; TimeoutMS: integer; const PathFirst: string; OnLine: TLogEvent): integer;
var
  P: TProcess;
  I: integer;
  Pair, Old: string;
  Found: boolean;
  Buffer: array[0..8191] of byte;
  N: longint;
  Chunk, Pending: string;
  // How much of Pending is known to hold no line end.
  Scanned: integer;
  Started: QWord;
{$ifdef windows}
  Job: THandle;
{$endif}

// The complete lines of the output so far go to OnLine, the rest waits.
// A CR at the end waits too: an LF in the next piece belongs to it.
  procedure PassLines(Last: boolean);
  var
    K, Start, Cut: integer;
  begin
    Start := 1;
    K := Scanned + 1;
    while K <= Length(Pending) do
    begin
      if Pending[K] = #10 then
      begin
        OnLine(Copy(Pending, Start, K - Start));
        Start := K + 1;
      end
      else if Pending[K] = #13 then
      begin
        if (K = Length(Pending)) and not Last then Break;
        OnLine(Copy(Pending, Start, K - Start));
        if (K < Length(Pending)) and (Pending[K + 1] = #10) then Inc(K);
        Start := K + 1;
      end
      else if K - Start >= ToolLineLimit then
      begin
        // The limit's worth before K, cut where no UTF-8 character goes on.
        Cut := Start + ToolLineLimit - 1;
        while (Cut > Start) and ((Ord(Pending[Cut + 1]) and $C0) = $80) do Dec(Cut);
        OnLine(Copy(Pending, Start, Cut - Start + 1));
        Start := Cut + 1;
        Continue;
      end;
      Inc(K);
    end;
    Delete(Pending, 1, Start - 1);
    Scanned := K - Start;
    if Last and (Pending <> '') then
    begin
      OnLine(Pending);
      Pending := '';
    end;
    if Scanned > Length(Pending) then Scanned := Length(Pending);
  end;

begin
  Output := '';
  Pending := '';
  Scanned := 0;
  P := TProcess.Create(nil);
  {$ifdef windows}
  Job := NewJob;
  {$endif}
  try
    {$ifdef windows}
    if Job = 0 then raise EPkgError.CreateFmt(rsCannotMakeJobObject, [ExtractFileName(Exe), SysErrorMessage(GetLastOSError)]);
    {$endif}
    P.Executable := Exe;
    P.Parameters.Assign(Args);
    P.Options := [poUsePipes, poStderrToOutPut];
    {$ifdef windows}
    // Started suspended: in the job before it can start anything of its own.
    P.Options := P.Options + [poRunSuspended];
    {$endif}
    {$ifdef windows}
    // Without a console of this program's own, Windows would open one for
    // lazbuild, and leave it standing after a failure.
    if GetConsoleWindow = 0 then
    begin
      P.Options := P.Options + [poNoConsole];
      P.ShowWindow := swoHide;
    end;
    {$endif}
    if WorkDir <> '' then P.CurrentDirectory := WorkDir;
    if PathFirst <> '' then
    begin
      // The whole environment, with the folder first on PATH (Path on Windows, any letter case).
      Found := False;
      for I := 1 to GetEnvironmentVariableCount do
      begin
        Pair := GetEnvironmentString(I);
        if SameText(Copy(Pair, 1, 5), 'PATH=') then
        begin
          Old := Copy(Pair, 6, MaxInt);
          if Old = '' then Pair := Copy(Pair, 1, 5) + PathFirst
          else
            Pair := Copy(Pair, 1, 5) + PathFirst + PathSeparator + Old;
          Found := True;
        end;
        if Pair <> '' then P.Environment.Add(Pair);
      end;
      if not Found then P.Environment.Add('PATH=' + PathFirst);
    end;
    try
      P.Execute;
    except
      on X: Exception do
        if AntivirusError(GetLastOSError) then
          raise EPkgError.CreateAntivirus(ahBlocked, Format(rsBlockedMayCarryMalware, [AntivirusName, Exe]) + AntivirusMore)
        else
          raise;
    end;
    {$ifdef windows}
    if not AssignProcessToJobObject(Job, P.ProcessHandle) then
    begin
      Pair := SysErrorMessage(GetLastOSError);
      P.Terminate(1);
      P.WaitOnExit;
      raise EPkgError.CreateFmt(rsCannotHoldInJobObject, [ExtractFileName(Exe), Pair]);
    end;
    P.Resume;
    {$endif}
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
        if Assigned(OnLine) then
        begin
          Pending := Pending + Chunk;
          PassLines(False);
        end;
      end;
      if not P.Running then
      begin
        if P.Output.NumBytesAvailable = 0 then Break;
      end
      else
        Sleep(10);
    until False;
    P.WaitOnExit;
    if Assigned(OnLine) then PassLines(True);
    Result := P.ExitCode;
  finally
    {$ifdef windows}
    // What the program started and left running ends with it.
    if Job <> 0 then
    begin
      TerminateJobObject(Job, 1);
      CloseHandle(Job);
    end;
    {$endif}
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

{$ifdef windows}
var
  // The console's code page before this program, given back at its end.
  ConsoleCodePage: longword = 0;
{$endif}

initialization
  InitCriticalSection(StateGuard);
  // Names and text here are UTF-8.  Windows would read them as its own code
  // page, and macOS and Linux as ASCII when no locale is set (over ssh).
  SetMultiByteConversionCodePage(CP_UTF8);
  SetMultiByteRTLFileSystemCodePage(CP_UTF8);
  // Output is written as UTF-8 to a console, a pipe or a file alike.  The
  // RTL gave the standard files the system's code page before this ran.
  if IsConsole then
  begin
    {$ifdef windows}
    ConsoleCodePage := GetConsoleOutputCP;
    if (ConsoleCodePage <> 0) and (ConsoleCodePage <> CP_UTF8) then SetConsoleOutputCP(CP_UTF8)
    else
      ConsoleCodePage := 0;
    {$endif}
    SetTextCodePage(Output, CP_UTF8);
    SetTextCodePage(StdOut, CP_UTF8);
    SetTextCodePage(ErrOutput, CP_UTF8);
    SetTextCodePage(StdErr, CP_UTF8);
  end;

finalization
  {$ifdef windows}
  if ConsoleCodePage <> 0 then SetConsoleOutputCP(ConsoleCodePage);
  {$endif}
  DoneCriticalSection(StateGuard);
end.
