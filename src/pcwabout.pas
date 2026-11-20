{ PasPackageBroker
  Copyright (C) 2026 Tony Stone
  SPDX-License-Identifier: 0BSD (the text is in the file LICENSE) }

unit pcwAbout;

{$mode objfpc}{$H+}

{ The About box: what the program is, its version and license, where to
  report a fault, and what it is built with. }

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, LCLIntf, LCLType;

type
  TPcwAboutForm = class(TForm)
    CloseButton: TButton;
    Picture: TImage;
    BuiltLabel, IssuesLink, LicenseLabel, NameLabel, ProjectLink, SummaryLabel, VersionLabel: TLabel;
    procedure FormShow(Sender: TObject);
    procedure LinkClick(Sender: TObject);
  end;

{ Shows the box.  Version is the text the window shows, "Version 0.1.0". }
procedure ShowAbout(Owner: TComponent; const Version: string);

implementation

uses
  Math, pcCommon, pcwLook;

  {$R *.lfm}

procedure ShowAbout(Owner: TComponent; const Version: string);
var
  Form: TPcwAboutForm;
begin
  Form := TPcwAboutForm.Create(Owner);
  try
    Form.NameLabel.Caption := ProductName;
    Form.VersionLabel.Caption := Version;
    Form.ProjectLink.Caption := ProjectAddress;
    Form.ProjectLink.Hint := 'Opens the source code and the releases in your browser.';
    Form.IssuesLink.Caption := 'Report a fault or ask for a feature';
    Form.IssuesLink.Hint := 'Opens ' + ProjectAddress + '/issues in your browser.';
    Form.ShowModal;
  finally
    Form.Free;
  end;
end;

procedure TPcwAboutForm.FormShow(Sender: TObject);
begin
  ProjectLink.Font.Color := LinkColor;
  IssuesLink.Font.Color := LinkColor;
  // After scaling, so the larger picture is taken on a dense screen.
  if LoadPicture(Picture, 'PCWHEADER') then Picture.Width := MulDiv(Picture.Height, Picture.Picture.Width, Max(1, Picture.Picture.Height));
  CloseButton.SetFocus;
end;

procedure TPcwAboutForm.LinkClick(Sender: TObject);
var
  Address: string;
begin
  Address := ProjectAddress;
  if Sender = IssuesLink then Address := ProjectAddress + '/issues';
  if not OpenURL(Address) then BuiltLabel.Caption := 'Could not open a browser. The page is at ' + Address;
end;

end.
