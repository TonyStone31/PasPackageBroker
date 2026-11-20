{ PasPackageBroker
  Copyright (C) 2026 Tony Stone
  SPDX-License-Identifier: 0BSD (the text is in the file LICENSE) }

unit pcwLook;

{$mode objfpc}{$H+}

{ What the forms of the window share for their look: the badge colors,
  the drawing of a badge, and the loading of a picture in the size that
  fits the screen. }

interface

uses
  Classes, SysUtils, LCLType, LCLIntf, Graphics, Controls, ExtCtrls, pcCommon;

const
  // Base colors of the badges.  Each is mixed with the system's window
  // and text colors, so a badge reads in a light and in a dark theme.
  GreenBase = TColor($0043A02E);
  RedBase = TColor($003336DA);
  AmberBase = TColor($00148CD2);

  // The log is dark in either theme, as a terminal is.  Its colors by kind of line.
  LogBackground = TColor($00211E1E);
  LogText = TColor($00D4D4D4);

{ A line of the log as one line of HTML for the log control: in the color
  of its kind, web addresses in their own. }
function LogLineHTML(Kind: TLogKind; const Line: string): string;
{ A color between A and B: T = 0 gives A, T = 1 gives B. }
function Mix(A, B: TColor; T: double): TColor;
{ The base of a gray badge: halfway between the window's text and its
  background, so it reads in a light and a dark theme.  clGrayText is
  nearly the background in some dark themes. }
function GrayBase: TColor;
{ The color of a label that works as a link: the selection color moved
  toward the text, so it reads on a light and on a dark window. }
function LinkColor: TColor;
{ Draws a rounded badge at X, Y with height H when it fits before Right,
  and moves X past it.  Owner gives the scale. }
procedure DrawPill(C: TCanvas; Owner: TControl; var X: integer; Y, H, Right: integer; const Words: string; Base: TColor; Selected: boolean);
{ The width the badge would take, with the gap after it. }
function PillWidth(C: TCanvas; Owner: TControl; const Words: string): integer;
{ S, cut and ended with three dots when it is wider than Width. }
function Fit(C: TCanvas; const S: string; Width: integer): string;
{ Loads the picture kept under Name in the program's resources.  On a
  dense screen the larger file, Name with a 2 at its end, is taken when
  it is there.  Call it after the form was scaled.  Pictures are
  optional: False when there is none, and the place stays empty. }
function LoadPicture(Image: TImage; const Name: string): boolean;
{ The same for drawing on a canvas.  nil when there is none. }
function PictureOf(Owner: TControl; const Name: string): TPortableNetworkGraphic;

implementation

uses InkDraw;

function LogColor(Kind: TLogKind): TColor;
begin
  case Kind of
    lkStep: Result := TColor($00FFFFFF);
    lkCommand: Result := TColor($00C8C94E);
    lkSuccess: Result := TColor($0068CF6E);
    lkWarning: Result := TColor($0050C0F0);
    lkError: Result := TColor($006060F4);
    lkTool: Result := TColor($00A8A8A8);
    lkToolError: Result := TColor($007474F2);
    lkToolWarning: Result := TColor($007DBAD7);
    lkToolHint: Result := TColor($00C49A7F);
    lkToolQuiet: Result := TColor($00787878);
    else
      Result := LogText;
  end;
end;

function HexColor(C: TColor): string;
begin
  C := ColorToRGB(C);
  Result := '#' + IntToHex(Red(C), 2) + IntToHex(Green(C), 2) + IntToHex(Blue(C), 2);
end;

{ Text for HTML, a tab as four spaces. }
function Kept(const Text: string): string;
begin
  Result := HTMLEscape(StringReplace(Text, #9, '    ', [rfReplaceAll]));
end;

function LogLineHTML(Kind: TLogKind; const Line: string): string;
var
  Rest, Part: string;
  At, Stop: integer;
begin
  Result := '';
  Rest := Line;
  // Each web address in the line in its own color; the rest in the kind's.
  repeat
    At := Pos('https://', Rest);
    if (At = 0) or ((Pos('http://', Rest) > 0) and (Pos('http://', Rest) < At)) then At := Pos('http://', Rest);
    if At = 0 then Part := Rest
    else
      Part := Copy(Rest, 1, At - 1);
    if Part <> '' then Result := Result + Kept(Part);
    if At = 0 then Break;
    Stop := At;
    while (Stop <= Length(Rest)) and not (Rest[Stop] in [' ', #9, '"', '''', '<', '>', ')', ']']) do Inc(Stop);
    Result := Result + '<font color="' + HexColor(TColor($00EFAF61)) + '">' + Kept(Copy(Rest, At, Stop - At)) + '</font>';
    Delete(Rest, 1, Stop - 1);
  until Rest = '';
  // An empty line keeps its height, and spaces are kept as they are.
  if Result = '' then Result := ' ';
  Result := '<span style="white-space: pre-wrap; color: ' + HexColor(LogColor(Kind)) + '">' + Result + '</span>';
  if Kind = lkStep then Result := '<b>' + Result + '</b>';
end;

function Mix(A, B: TColor; T: double): TColor;
var
  X, Y: longint;
begin
  X := ColorToRGB(A);
  Y := ColorToRGB(B);
  Result := RGBToColor(Round(Red(X) + (Red(Y) - Red(X)) * T), Round(Green(X) + (Green(Y) - Green(X)) * T), Round(Blue(X) + (Blue(Y) - Blue(X)) * T));
end;

function LinkColor: TColor;
begin
  Result := Mix(clHighlight, clWindowText, 0.5);
end;

function GrayBase: TColor;
begin
  Result := Mix(clWindowText, clWindow, 0.5);
end;

function PillWidth(C: TCanvas; Owner: TControl; const Words: string): integer;
begin
  Result := C.TextWidth(Words) + Owner.Scale96ToFont(16) + Owner.Scale96ToFont(6);
end;

procedure DrawPill(C: TCanvas; Owner: TControl; var X: integer; Y, H, Right: integer; const Words: string; Base: TColor; Selected: boolean);
var
  W: integer;
begin
  W := C.TextWidth(Words) + Owner.Scale96ToFont(16);
  if X + W > Right then Exit;
  if Selected then
  begin
    C.Brush.Color := Mix(clHighlight, clHighlightText, 0.2);
    C.Font.Color := clHighlightText;
  end
  else
  begin
    C.Brush.Color := Mix(clWindow, Base, 0.16);
    C.Font.Color := Mix(clWindowText, Base, 0.7);
  end;
  C.Pen.Color := C.Brush.Color;
  C.Brush.Style := bsSolid;
  C.RoundRect(Rect(X, Y, X + W, Y + H), H, H);
  C.Brush.Style := bsClear;
  C.TextOut(X + Owner.Scale96ToFont(8), Y + (H - C.TextHeight(Words)) div 2, Words);
  Inc(X, W + Owner.Scale96ToFont(6));
end;

function Fit(C: TCanvas; const S: string; Width: integer): string;
var
  Low, High, Middle: integer;
begin
  if C.TextWidth(S) <= Width then Exit(S);
  Low := 0;
  High := Length(S);
  while Low < High do
  begin
    Middle := (Low + High + 1) div 2;
    // not inside a UTF-8 character
    while (Middle > Low + 1) and (Middle < Length(S)) and (Ord(S[Middle + 1]) and $C0 = $80) do Dec(Middle);
    if C.TextWidth(Copy(S, 1, Middle) + '...') <= Width then Low := Middle
    else
      High := Middle - 1;
  end;
  while (Low > 0) and (Low < Length(S)) and (Ord(S[Low + 1]) and $C0 = $80) do Dec(Low);
  Result := TrimRight(Copy(S, 1, Low)) + '...';
end;

function ResourceFor(Owner: TControl; const Name: string): string;
begin
  Result := Name;
  if (Owner.Scale96ToFont(100) > 100) and (FindResource(HInstance, Name + '2', RT_RCDATA) <> 0) then Result := Name + '2';
  if FindResource(HInstance, Result, RT_RCDATA) = 0 then Result := '';
end;

function LoadPicture(Image: TImage; const Name: string): boolean;
var
  Found: string;
begin
  Found := ResourceFor(Image, Name);
  Result := Found <> '';
  if Result then Image.Picture.LoadFromResourceName(HInstance, Found, TPortableNetworkGraphic)
  else
    Image.Picture.Clear;
end;

function PictureOf(Owner: TControl; const Name: string): TPortableNetworkGraphic;
var
  Found: string;
begin
  Result := nil;
  Found := ResourceFor(Owner, Name);
  if Found = '' then Exit;
  Result := TPortableNetworkGraphic.Create;
  try
    Result.LoadFromResourceName(HInstance, Found);
  except
    FreeAndNil(Result);
  end;
end;

end.
