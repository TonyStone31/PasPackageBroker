{ PasPackageBroker
  Copyright (C) 2026 Tony Stone
  SPDX-License-Identifier: 0BSD (the text is in the file LICENSE) }

unit pcwBuilds;

{$mode objfpc}{$H+}

{ The list of found Lazarus builds and compilers.  The main window does
  the work: this dialog shows the list it is given and passes on clicks. }

interface

uses
  Classes, SysUtils, Contnrs, Forms, Controls, Graphics, StdCtrls, ComCtrls, Dialogs, pcBuilds;

type
  TPcwBuildsForm = class(TForm)
    AddButton, AddIniButton, CloseButton, RemoveButton, RescanButton: TButton;
    BuildList: TListView;
    NoteLabel: TLabel;
    procedure BuildListSelect(Sender: TObject; Item: TListItem; Selected: boolean);
    procedure ButtonClick(Sender: TObject);
    procedure FormResize(Sender: TObject);
  private
    FBuilds: TObjectList;
    FBusy: boolean;
    procedure UpdateButtons;
  public
    OnAdd, OnAddIni, OnRescan: TNotifyEvent;
    // Sender is the TBuild to remove.
    OnRemove: TNotifyEvent;
    // Builds stays the caller's.
    procedure ShowList(Builds: TObjectList; Busy: boolean);
  end;

implementation

{$R *.lfm}

{ Where a build was found, with the name of a build in place of its ID:
  "used by Lazarus 4.0" for a compiler that build uses. }
function SourceText(const Source: string; Builds: TObjectList): string;
var
  I: integer;
begin
  Result := Source;
  if Pos('used by ', Source) <> 1 then Exit;
  for I := 0 to Builds.Count - 1 do
    if TBuild(Builds[I]).ID = Copy(Source, 9, MaxInt) then Exit('used by ' + TBuild(Builds[I]).Name);
end;

procedure TPcwBuildsForm.ShowList(Builds: TObjectList; Busy: boolean);
var
  I: integer;
  B: TBuild;
  Item: TListItem;
  Keep: string;
begin
  FBuilds := Builds;
  FBusy := Busy;
  Keep := '';
  if BuildList.Selected <> nil then Keep := BuildList.Selected.Caption;
  BuildList.Items.BeginUpdate;
  try
    BuildList.Items.Clear;
    for I := 0 to Builds.Count - 1 do
    begin
      B := TBuild(Builds[I]);
      Item := BuildList.Items.Add;
      if B.Directory <> '' then Item.Caption := B.Name
      else
        Item.Caption := 'Compiler only';
      if B.Directory <> '' then Item.SubItems.Add(B.Version)
      else
        Item.SubItems.Add('');
      Item.SubItems.Add(B.CompilerVersion);
      if B.Directory <> '' then Item.SubItems.Add(B.Directory)
      else
        Item.SubItems.Add(B.Compiler);
      Item.SubItems.Add(B.Config);
      Item.SubItems.Add(SourceText(B.Source, Builds));
      if (Keep <> '') and (Item.Caption = Keep) then Item.Selected := True;
    end;
  finally
    BuildList.Items.EndUpdate;
  end;
  if Busy then NoteLabel.Caption := 'Looking for Lazarus builds and compilers.'
  else if Builds.Count = 0 then NoteLabel.Caption := 'Nothing was found. Add a Lazarus build by its folder or from an fpcupdeluxe.ini.'
  else
    NoteLabel.Caption := 'Only this list changes here. Nothing in a Lazarus folder is touched.';
  UpdateButtons;
end;

procedure TPcwBuildsForm.UpdateButtons;
var
  N: integer;
begin
  N := BuildList.ItemIndex;
  AddButton.Enabled := not FBusy;
  AddIniButton.Enabled := not FBusy;
  RescanButton.Enabled := not FBusy;
  RemoveButton.Enabled := not FBusy and (FBuilds <> nil) and (N >= 0) and (N < FBuilds.Count) and (TBuild(FBuilds[N]).Source = SourceByHand);
end;

procedure TPcwBuildsForm.BuildListSelect(Sender: TObject; Item: TListItem; Selected: boolean);
begin
  UpdateButtons;
end;

procedure TPcwBuildsForm.ButtonClick(Sender: TObject);
var
  N: integer;
begin
  if (Sender = AddButton) and Assigned(OnAdd) then OnAdd(Self)
  else if (Sender = AddIniButton) and Assigned(OnAddIni) then OnAddIni(Self)
  else if (Sender = RescanButton) and Assigned(OnRescan) then OnRescan(Self)
  else if Sender = RemoveButton then
  begin
    N := BuildList.ItemIndex;
    if (N >= 0) and (N < FBuilds.Count) and Assigned(OnRemove) then OnRemove(FBuilds[N]);
  end;
end;

{ The folder columns share the width the short ones leave. }
procedure TPcwBuildsForm.FormResize(Sender: TObject);
var
  Rest: integer;
begin
  if BuildList.Columns.Count < 6 then Exit;
  Rest := BuildList.ClientWidth - BuildList.Columns[0].Width - BuildList.Columns[1].Width - BuildList.Columns[2].Width - BuildList.Columns[5].Width - Scale96ToFont(8);
  if Rest < Scale96ToFont(240) then Rest := Scale96ToFont(240);
  BuildList.Columns[3].Width := Rest div 2;
  BuildList.Columns[4].Width := Rest div 2;
end;

end.
