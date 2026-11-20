{ PasPackageBroker
  Copyright (C) 2026 Tony Stone
  SPDX-License-Identifier: 0BSD (the text is in the file LICENSE) }

unit pcwFrom;

{$mode objfpc}{$H+}

{ Asks for a package that is in no catalog: an archive, a folder or an
  address. }

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, Dialogs;

type
  TPcwFromForm = class(TForm)
    CancelButton, FileButton, FolderButton, OKButton: TButton;
    FileDialog: TOpenDialog;
    FolderDialog: TSelectDirectoryDialog;
    SourceEdit: TEdit;
    SourceLabel, TargetLabel, WarnLabel: TLabel;
    procedure FileClick(Sender: TObject);
    procedure FolderClick(Sender: TObject);
    procedure SourceChange(Sender: TObject);
  end;

{ True when the user chose a source.  Target names the installation it goes into. }
function AskSource(Owner: TComponent; const Target: string; out Source: string): boolean;

implementation

uses
  pcwStrings;

  {$R *.lfm}

function AskSource(Owner: TComponent; const Target: string; out Source: string): boolean;
var
  Form: TPcwFromForm;
begin
  Form := TPcwFromForm.Create(Owner);
  try
    Form.TargetLabel.Caption := Format(rswInstalledInto, [Target]);
    Form.SourceChange(nil);
    Result := Form.ShowModal = mrOk;
    Source := Trim(Form.SourceEdit.Text);
  finally
    Form.Free;
  end;
end;

procedure TPcwFromForm.FileClick(Sender: TObject);
begin
  if FileDialog.InitialDir = '' then FileDialog.InitialDir := GetUserDir;
  if FileDialog.Execute then SourceEdit.Text := FileDialog.FileName;
end;

procedure TPcwFromForm.FolderClick(Sender: TObject);
begin
  if FolderDialog.InitialDir = '' then FolderDialog.InitialDir := GetUserDir;
  if FolderDialog.Execute then SourceEdit.Text := FolderDialog.FileName;
end;

procedure TPcwFromForm.SourceChange(Sender: TObject);
begin
  OKButton.Enabled := Trim(SourceEdit.Text) <> '';
end;

end.
