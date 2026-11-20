{ PasPackageBroker
  Copyright (C) 2026 Tony Stone
  SPDX-License-Identifier: 0BSD (the text is in the file LICENSE) }

unit pcwTheme;

{ Light or dark colors for the window, or the ones the system has.  The
  window draws with the system's colors everywhere, so the choice is
  given to the widget set and the window only repaints.

  GTK3: the theme's dark variant is asked for, and when the system's
  theme is itself a light or a dark one (Mint-Y-Dark-Aqua, Yaru-dark),
  its counterpart is looked for among the installed themes.  "Auto" gives
  both settings back to the system.

  Other widget sets: no choice yet; LookChoiceWorks says so and the
  window does not offer it. }

{$mode objfpc}{$H+}

interface

type
  TLookChoice = (lcAuto, lcLight, lcDark);

{ Whether this build can change the colors. }
function LookChoiceWorks: boolean;
{ Applies the choice now; safe to call again with another.  The widget set
  takes the new colors a moment later (in its idle time): what a window
  draws itself is to be drawn again after that. }
procedure ApplyLookChoice(Choice: TLookChoice);
{ Has the widget set read the system's colors once more: GTK loads a theme
  a moment after it is named, so the first reading can be the old colors. }
procedure ReadLookAgain;
{ The word kept in the settings for a choice, and back; anything unknown is lcAuto. }
function LookChoiceName(Choice: TLookChoice): string;
function LookChoiceOf(const Name: string): TLookChoice;

implementation

uses
  {$IFDEF LCLGTK3}LazGObject2, LazGLib2, LazGtk3,{$ENDIF} SysUtils;

function LookChoiceName(Choice: TLookChoice): string;
begin
  case Choice of
    lcLight: Result := 'light';
    lcDark: Result := 'dark';
    else
      Result := '';
  end;
end;

function LookChoiceOf(const Name: string): TLookChoice;
begin
  if Name = 'light' then
    Result := lcLight
  else if Name = 'dark' then
    Result := lcDark
  else
    Result := lcAuto;
end;

{$IFDEF LCLGTK3}
var
  { The theme the system gave, read before the first change. }
  SystemTheme: string;
  SystemThemeRead: boolean;

function ThemeInstalled(const Name: string): boolean;
var
  Folder: string;
  Folders: array of string;
begin
  // built into GTK
  if SameText(Name, 'Adwaita') or SameText(Name, 'HighContrast') then
    Exit(True);
  Folders := [GetEnvironmentVariable('HOME') + '/.themes', GetEnvironmentVariable('XDG_DATA_HOME') + '/themes',
    GetEnvironmentVariable('HOME') + '/.local/share/themes', '/usr/local/share/themes', '/usr/share/themes'];
  Result := False;
  for Folder in Folders do
    if DirectoryExists(Folder + '/' + Name + '/gtk-3.0') then
      Exit(True);
end;

function NamesDark(const Name: string): boolean;
begin
  Result := Pos('dark', LowerCase(Name)) > 0;
end;

{ The light counterpart of a dark theme: its name without "-dark", when
  such a theme is installed; else the name as it is. }
function LightOf(const Name: string): string;
var
  At: integer;
begin
  Result := Name;
  At := Pos('-dark', LowerCase(Name));
  if At = 0 then
    Exit;
  Delete(Result, At, 5);
  if (Result = '') or not ThemeInstalled(Result) then
    Result := Name;
end;

{ The dark counterpart of a light theme: "-dark" or "-Dark" at its end or
  before one of its parts (Mint-Y-Aqua: Mint-Y-Dark-Aqua), when such a
  theme is installed; else the name as it is. }
function DarkOf(const Name: string): string;
var
  At: integer;
  Word, Candidate: string;
begin
  Result := Name;
  if NamesDark(Name) then
    Exit;
  for Word in ['-dark', '-Dark'] do
  begin
    if ThemeInstalled(Name + Word) then
      Exit(Name + Word);
    for At := Length(Name) downto 2 do
      if Name[At] = '-' then
      begin
        Candidate := Copy(Name, 1, At - 1) + Word + Copy(Name, At, Length(Name));
        if ThemeInstalled(Candidate) then
          Exit(Candidate);
      end;
  end;
end;

function LookChoiceWorks: boolean;
begin
  Result := gtk_settings_get_default <> nil;
end;

procedure ApplyLookChoice(Choice: TLookChoice);
var
  Settings: PGtkSettings;
  Given: Pgchar;
  Wanted: string;
begin
  Settings := gtk_settings_get_default;
  if Settings = nil then
    Exit;
  if not SystemThemeRead then
  begin
    Given := nil;
    g_object_get(PGObject(Settings), 'gtk-theme-name', [@Given, nil]);
    if Given <> nil then
    begin
      SystemTheme := Given;
      g_free(Given);
    end;
    SystemThemeRead := True;
  end;
  if Choice = lcAuto then
  begin
    gtk_settings_reset_property(Settings, 'gtk-theme-name');
    gtk_settings_reset_property(Settings, 'gtk-application-prefer-dark-theme');
    g_object_notify(PGObject(Settings), 'gtk-theme-name');
    Exit;
  end;
  if Choice = lcDark then
    Wanted := DarkOf(SystemTheme)
  else
    Wanted := LightOf(SystemTheme);
  if (Wanted <> '') and (Wanted <> SystemTheme) then
    g_object_set(PGObject(Settings), 'gtk-theme-name', [Pgchar(Wanted), nil])
  else
    gtk_settings_reset_property(Settings, 'gtk-theme-name');
  g_object_set(PGObject(Settings), 'gtk-application-prefer-dark-theme', [Ord(Choice = lcDark), nil]);
  // the LCL reads the system's colors again when the theme's name is said to have changed;
  // said every time, since the dark variant alone changes the colors and not the name
  g_object_notify(PGObject(Settings), 'gtk-theme-name');
end;

procedure ReadLookAgain;
var
  Settings: PGtkSettings;
begin
  Settings := gtk_settings_get_default;
  if Settings <> nil then
    g_object_notify(PGObject(Settings), 'gtk-theme-name');
end;

{$ELSE}

procedure ReadLookAgain;
begin
end;

function LookChoiceWorks: boolean;
begin
  Result := False;
end;

procedure ApplyLookChoice(Choice: TLookChoice);
begin
  // no way to change the colors with this widget set yet
  if Choice = lcAuto then
    Exit;
end;

{$ENDIF}

end.
