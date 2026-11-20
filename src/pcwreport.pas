{ PasPackageBroker
  Copyright (C) 2026 Tony Stone
  SPDX-License-Identifier: 0BSD (the text is in the file LICENSE) }

unit pcwReport;

{$mode objfpc}{$H+}

{ A dialog that shows rows of text in columns: a plan, a list of versions,
  the result of a check.  It can offer one action for the rows or for the
  selected row, check boxes, and a copy of its text. }

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, ComCtrls, Dialogs, Clipbrd, LCLIntf, LCLType, pcwLook;

type
  TPcwReportForm = class(TForm)
    ActionButton, CloseButton, CopyButton: TButton;
    DetailLabel, IntroLabel, NoteLabel: TLabel;
    Picture: TImage;
    Rows: TListView;
    procedure CopyClick(Sender: TObject);
    procedure FormResize(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure RowsSelect(Sender: TObject; Item: TListItem; Selected: boolean);
    procedure RowsDblClick(Sender: TObject);
  private
    FNeedsRow: boolean;
    FNote, FPlain, FPicture: string;
    procedure ActionState;
  end;

{ Shows the rows.  Each line of Lines is one row with its cells separated
  by tabs.  Action is the caption of the action button, '' for none.
  NeedsRow: the action is for the selected row, whose index comes back in
  Chosen.  With Checked given, every row has a check box, all checked at
  first, and the first cells of the checked rows come back in it.  Note is
  a line under the list.  Picture names a picture of the program's
  resources to show beside the introduction, '' for none.  True when the
  action was chosen. }
function ShowReport(Owner: TComponent; const Title, Intro: string; const Columns: array of string; Lines: TStrings; const Note, Action: string;
  NeedsRow: boolean; out Chosen: integer; Checked: TStrings = nil; const Picture: string = ''): boolean;

implementation

{$R *.lfm}

function ShowReport(Owner: TComponent; const Title, Intro: string; const Columns: array of string; Lines: TStrings; const Note, Action: string;
  NeedsRow: boolean; out Chosen: integer; Checked: TStrings; const Picture: string): boolean;
var
  Form: TPcwReportForm;
  I, J: integer;
  Cells: TStringList;
  Item: TListItem;
begin
  Chosen := -1;
  Form := TPcwReportForm.Create(Owner);
  Cells := TStringList.Create;
  try
    Cells.StrictDelimiter := True;
    Cells.Delimiter := #9;
    Form.Caption := Title;
    Form.IntroLabel.Caption := Intro;
    Form.NoteLabel.Caption := Note;
    Form.FNote := Note;
    Form.FNeedsRow := NeedsRow;
    Form.FPicture := Picture;
    Form.ActionButton.Visible := Action <> '';
    Form.ActionButton.Caption := Action;
    Form.Rows.Checkboxes := Checked <> nil;
    Form.FPlain := Intro + LineEnding;
    for I := 0 to High(Columns) do
      with Form.Rows.Columns.Add do
      begin
        Caption := Columns[I];
        Width := Form.Scale96ToFont(120);
      end;
    for I := 0 to Lines.Count - 1 do
    begin
      Cells.DelimitedText := Lines[I];
      Item := Form.Rows.Items.Add;
      if Cells.Count > 0 then Item.Caption := Cells[0];
      for J := 1 to Cells.Count - 1 do Item.SubItems.Add(Cells[J]);
      Item.Checked := Checked <> nil;
      Form.FPlain := Form.FPlain + StringReplace(Lines[I], #9, '  ', [rfReplaceAll]) + LineEnding;
    end;
    if Note <> '' then Form.FPlain := Form.FPlain + Note + LineEnding;
    if NeedsRow and (Form.Rows.Items.Count > 0) then Form.Rows.ItemIndex := 0;
    Form.ActionState;
    Result := Form.ShowModal = mrOk;
    Chosen := Form.Rows.ItemIndex;
    if Result and (Checked <> nil) then
      for I := 0 to Form.Rows.Items.Count - 1 do
        if Form.Rows.Items[I].Checked then Checked.Add(Form.Rows.Items[I].Caption);
  finally
    Cells.Free;
    Form.Free;
  end;
end;

{ The picture stands at the left of the introduction, and the list moves down by what it needs. }
procedure TPcwReportForm.FormShow(Sender: TObject);
var
  Shift: integer;
begin
  {$IFDEF LCLCocoa}
  // The last column is cut rather than scrolled: the selected row's last cell is shown whole below.
  Rows.ScrollBars := ssAutoVertical;
  {$ENDIF}
  if (FPicture <> '') and LoadPicture(Picture, FPicture) then
  begin
    FPicture := '';
    Picture.Visible := True;
    Shift := Picture.Height - IntroLabel.Height;
    // The words start after the picture and stand at its middle.
    IntroLabel.AnchorSideLeft.Control := Picture;
    IntroLabel.AnchorSideLeft.Side := asrRight;
    IntroLabel.BorderSpacing.Left := Scale96ToFont(16);
    IntroLabel.Top := Picture.Top;
    IntroLabel.Height := Picture.Height;
    IntroLabel.Layout := tlCenter;
    Rows.SetBounds(Rows.Left, Rows.Top + Shift, Rows.Width, Rows.Height - Shift);
  end;
  FormResize(Sender);
  // A table of findings starts with its first row shown whole.
  if (Rows.Columns.Count > 1) and (Rows.ItemIndex < 0) and (Rows.Items.Count > 0) then Rows.ItemIndex := 0;
  // Not every widgetset reports a selection made in code.
  if Rows.Selected <> nil then RowsSelect(Rows, Rows.Selected, True);
  if Rows.Columns.Count <= 1 then
  begin
    // A list of one column has nothing more to show for a row.
    NoteLabel.Top := DetailLabel.Top;
    Rows.Height := Rows.Height + DetailLabel.Height + Scale96ToFont(6);
    DetailLabel.Visible := False;
  end;
end;

procedure TPcwReportForm.ActionState;
begin
  ActionButton.Enabled := not FNeedsRow or (Rows.ItemIndex >= 0);
end;

{ The last cell of the selected row is shown whole under the list,
  wrapped, when its column may cut it.  The list's own font can be wider
  than the form's on some systems, so the measure leaves a quarter more. }
procedure TPcwReportForm.RowsSelect(Sender: TObject; Item: TListItem; Selected: boolean);
var
  Words: string;
begin
  ActionState;
  Words := '';
  if Selected and (Item <> nil) and (Rows.Columns.Count > 1) and (Item.SubItems.Count >= Rows.Columns.Count - 1) then
    Words := Item.SubItems[Rows.Columns.Count - 2];
  if (Words <> '') and (Canvas.TextWidth(Words) * 5 div 4 + Scale96ToFont(12) > Rows.Columns[Rows.Columns.Count - 1].Width) then DetailLabel.Caption := Words
  else if (Item <> nil) and Selected or (Rows.Selected = nil) then
    DetailLabel.Caption := '';
end;

procedure TPcwReportForm.RowsDblClick(Sender: TObject);
begin
  if FNeedsRow and ActionButton.Visible and ActionButton.Enabled then ModalResult := mrOk;
end;

procedure TPcwReportForm.CopyClick(Sender: TObject);
begin
  Clipboard.AsText := FPlain;
end;

{ Each column is as wide as its longest text, up to two fifths of the
  list.  The last column takes the width the others leave. }
procedure TPcwReportForm.FormResize(Sender: TObject);
var
  I, J, Rest, Wide, Most: integer;
  Words: string;
begin
  if Rows.Columns.Count = 0 then Exit;
  // Room for a vertical scroll bar, so the last column never asks for a horizontal one.
  Rest := Rows.ClientWidth - Scale96ToFont(8) - GetSystemMetrics(SM_CXVSCROLL);
  {$IFDEF LCLCocoa}
  // The Cocoa table pads its rows at both ends, which ClientWidth leaves in.
  Dec(Rest, Scale96ToFont(32));
  {$ENDIF}
  Most := Rest * 2 div 5;
  for I := 0 to Rows.Columns.Count - 2 do
  begin
    Wide := Canvas.TextWidth(Rows.Columns[I].Caption);
    for J := 0 to Rows.Items.Count - 1 do
    begin
      if I = 0 then Words := Rows.Items[J].Caption
      else if I - 1 < Rows.Items[J].SubItems.Count then Words := Rows.Items[J].SubItems[I - 1]
      else
        Words := '';
      if Canvas.TextWidth(Words) > Wide then Wide := Canvas.TextWidth(Words);
    end;
    Inc(Wide, Scale96ToFont(28));
    if Rows.Checkboxes and (I = 0) then Inc(Wide, Scale96ToFont(24));
    if Wide > Most then Wide := Most;
    Rows.Columns[I].Width := Wide;
    Dec(Rest, Wide);
  end;
  if Rest < Scale96ToFont(120) then Rest := Scale96ToFont(120);
  Rows.Columns[Rows.Columns.Count - 1].Width := Rest;
  // The first row is the chosen one until another is picked.
  if FNeedsRow and (Rows.ItemIndex < 0) and (Rows.Items.Count > 0) then
  begin
    Rows.ItemIndex := 0;
    ActionState;
  end;
end;

end.
