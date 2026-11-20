{ PasPackageBroker
  Copyright (C) 2026 Tony Stone
  SPDX-License-Identifier: 0BSD (the text is in the file LICENSE) }

unit pcwAddBuild;

{$mode objfpc}{$H+}

{ Asks for the folders of a Lazarus build to add by hand. }

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, Dialogs;

type
  TPcwAddBuildForm = class(TForm)
    BrowseConfig, BrowseLazarus, CancelButton, OKButton: TButton;
    ConfigEdit, LazarusEdit, NameEdit: TEdit;
    ConfigLabel, LazarusLabel, NameLabel, NoteLabel: TLabel;
    FolderDialog: TSelectDirectoryDialog;
    procedure BrowseClick(Sender: TObject);
    procedure LazarusChange(Sender: TObject);
  end;

{ True when the user chose a build to add. }
function AskBuild(Owner: TComponent; out Directory, Config, BuildName: string): boolean;

implementation

uses
  pcwStrings;

  {$R *.lfm}

function AskBuild(Owner: TComponent; out Directory, Config, BuildName: string): boolean;
var
  Form: TPcwAddBuildForm;
begin
  Form := TPcwAddBuildForm.Create(Owner);
  try
    Form.LazarusChange(nil);
    Result := Form.ShowModal = mrOk;
    Directory := Trim(Form.LazarusEdit.Text);
    Config := Trim(Form.ConfigEdit.Text);
    BuildName := Trim(Form.NameEdit.Text);
  finally
    Form.Free;
  end;
end;

procedure TPcwAddBuildForm.BrowseClick(Sender: TObject);
var
  Edit: TEdit;
begin
  if Sender = BrowseLazarus then
  begin
    Edit := LazarusEdit;
    FolderDialog.Title := rswChooseLazarusFolder;
  end
  else
  begin
    Edit := ConfigEdit;
    FolderDialog.Title := rswChooseBuildConfigFolder;
  end;
  if Trim(Edit.Text) <> '' then FolderDialog.InitialDir := Trim(Edit.Text)
  else if Trim(LazarusEdit.Text) <> '' then FolderDialog.InitialDir := Trim(LazarusEdit.Text)
  else
    FolderDialog.InitialDir := GetUserDir;
  if FolderDialog.Execute then Edit.Text := FolderDialog.FileName;
end;

procedure TPcwAddBuildForm.LazarusChange(Sender: TObject);
begin
  OKButton.Enabled := Trim(LazarusEdit.Text) <> '';
end;

end.
