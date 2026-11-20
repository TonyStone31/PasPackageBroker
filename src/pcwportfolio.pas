{ PasPackageBroker
  Copyright (C) 2026 Tony Stone
  SPDX-License-Identifier: 0BSD (the text is in the file LICENSE) }

unit pcwPortfolio;

{$mode objfpc}{$H+}

{ The portfolio dialog.  A portfolio is a list of packages with their
  exact versions, in a file.  It belongs to no installation.  The dialog
  shows what an installation holds before it is saved to such a file, or
  how the packages of a file stand with the installation they would be
  installed into, before anything is fetched. }

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, Menus, LCLType, fpjson, pcwLook;

type
  TPcwPortfolioForm = class(TForm)
    ArrowButton, CloseButton, InstallButton, SaveButton: TButton;
    ExplainLabel, NoteLabel, SummaryLabel: TLabel;
    OfferImage: TImage;
    Rows: TListBox;
    TargetMenu: TPopupMenu;
    procedure ArrowClick(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure RowsDrawItem(Control: TWinControl; Index: integer; ARect: TRect; State: TOwnerDrawState);
  private
    FData: TJSONArray;
    FChosen: integer;
    FSaving: boolean;
    procedure TargetClick(Sender: TObject);
    function RowHeight: integer;
  end;

const
  // What a portfolio is, in the words every place of the window uses.
  PortfolioMeaning = 'A portfolio is a list of installed packages with their exact versions.';
  PortfolioUse = 'Save it to set up another Lazarus, another machine or a teammate the same way.';

{ Shows how the packages of a portfolio file stand with one installation.
  Rows are the rows of the engine's portfolio check.  Targets are the
  installations to choose from, Current the one the rows are about.
  mrOk: install into it.  mrRetry: another one was chosen, NewTarget says
  which, and the caller asks again for that one.  CanInstall False leaves
  the install button disabled, and Note says why. }
function ShowPortfolioPlan(Owner: TComponent; const Filename, Target, Summary, Note: string; Rows: TJSONArray; CanInstall: boolean;
  Targets: TStrings; Current: integer; out NewTarget: integer): TModalResult;
{ Shows what an installation holds before it is saved: one object per
  row with name, tag and commit, and left True for a package that cannot
  be written to a portfolio.  True when the user wants to save. }
function ShowPortfolioSave(Owner: TComponent; const Target, Note: string; Rows: TJSONArray): boolean;

implementation

{$R *.lfm}

function ShowPortfolioPlan(Owner: TComponent; const Filename, Target, Summary, Note: string; Rows: TJSONArray; CanInstall: boolean;
  Targets: TStrings; Current: integer; out NewTarget: integer): TModalResult;
var
  Form: TPcwPortfolioForm;
  I: integer;
  Item: TMenuItem;
begin
  NewTarget := Current;
  Form := TPcwPortfolioForm.Create(Owner);
  try
    Form.Caption := 'Install from a portfolio: ' + ExtractFileName(Filename);
    Form.ExplainLabel.Caption := PortfolioMeaning + ' It belongs to no installation until you install it into one. ' +
      'Below is how each package stands with the installation on the button. Choose another with the arrow.';
    Form.InstallButton.Caption := 'Install into ' + Target;
    Form.InstallButton.Enabled := CanInstall;
    Form.SummaryLabel.Caption := Summary;
    Form.NoteLabel.Caption := Note;
    Form.SaveButton.Visible := False;
    Form.FData := Rows;
    Form.FChosen := Current;
    for I := 0 to Targets.Count - 1 do
    begin
      Item := TMenuItem.Create(Form.TargetMenu);
      Item.Caption := Targets[I];
      Item.Tag := I;
      Item.Checked := I = Current;
      Item.OnClick := @Form.TargetClick;
      Form.TargetMenu.Items.Add(Item);
    end;
    Form.ArrowButton.Enabled := Targets.Count > 1;
    for I := 0 to Rows.Count - 1 do Form.Rows.Items.Add(Rows.Objects[I].Get('name', ''));
    Result := Form.ShowModal;
    NewTarget := Form.FChosen;
  finally
    Form.Free;
  end;
end;

function ShowPortfolioSave(Owner: TComponent; const Target, Note: string; Rows: TJSONArray): boolean;
var
  Form: TPcwPortfolioForm;
  I, Kept: integer;
begin
  Form := TPcwPortfolioForm.Create(Owner);
  try
    Form.FSaving := True;
    Form.Caption := 'Save portfolio';
    Form.ExplainLabel.Caption := PortfolioMeaning + ' ' + PortfolioUse + ' The file belongs to no installation: it can be installed into any Lazarus or FPC later.';
    Form.InstallButton.Visible := False;
    Form.ArrowButton.Visible := False;
    Kept := 0;
    for I := 0 to Rows.Count - 1 do if not Rows.Objects[I].Get('left', False) then Inc(Kept);
    if Kept = 1 then Form.SummaryLabel.Caption := Target + ' has 1 package from a catalog.'
    else
      Form.SummaryLabel.Caption := Target + ' has ' + IntToStr(Kept) + ' packages from catalogs.';
    Form.NoteLabel.Caption := Note;
    Form.SaveButton.Enabled := Kept > 0;
    Form.FData := Rows;
    for I := 0 to Rows.Count - 1 do Form.Rows.Items.Add(Rows.Objects[I].Get('name', ''));
    Result := Form.ShowModal = mrOk;
  finally
    Form.Free;
  end;
end;

{ What depends on the scale is set here, after the form was scaled. }
procedure TPcwPortfolioForm.FormShow(Sender: TObject);
var
  Shift: integer;
begin
  if not LoadPicture(OfferImage, 'PCWOFFER') then
  begin
    // Without the picture the words start at the left edge.
    ExplainLabel.Width := ExplainLabel.Width + ExplainLabel.Left - OfferImage.Left;
    ExplainLabel.Left := OfferImage.Left;
  end;
  Rows.ItemHeight := RowHeight;
  if FSaving then
  begin
    // No install button: the summary and the list move up into its place.
    Shift := SummaryLabel.Top - InstallButton.Top;
    SummaryLabel.Top := InstallButton.Top;
    Rows.SetBounds(Rows.Left, Rows.Top - Shift, Rows.Width, Rows.Height + Shift);
  end
  else
    ArrowButton.Left := InstallButton.Left + InstallButton.Width;
end;

procedure TPcwPortfolioForm.ArrowClick(Sender: TObject);
var
  P: TPoint;
begin
  P := InstallButton.ClientToScreen(Point(0, InstallButton.Height));
  TargetMenu.PopUp(P.X, P.Y);
end;

{ Another installation: the dialog closes and comes back with the rows for that one. }
procedure TPcwPortfolioForm.TargetClick(Sender: TObject);
begin
  if TMenuItem(Sender).Tag = FChosen then Exit;
  FChosen := TMenuItem(Sender).Tag;
  ModalResult := mrRetry;
end;

function TPcwPortfolioForm.RowHeight: integer;
var
  Bitmap: TBitmap;
begin
  Bitmap := TBitmap.Create;
  try
    Bitmap.Canvas.Font.Assign(Font);
    Bitmap.Canvas.Font.Style := [fsBold];
    Result := Scale96ToFont(9) + Bitmap.Canvas.TextHeight('Ag') + Scale96ToFont(6);
    Bitmap.Canvas.Font.Style := [];
    Bitmap.Canvas.Font.Height := -Scale96ToFont(11);
    Result := Result + Bitmap.Canvas.TextHeight('Ag') + Scale96ToFont(4) + Scale96ToFont(10);
  finally
    Bitmap.Free;
  end;
end;

{ One package: its name and release, then badges as in the main list. }
procedure TPcwPortfolioForm.RowsDrawItem(Control: TWinControl; Index: integer; ARect: TRect; State: TOwnerDrawState);
var
  Row: TJSONObject;
  C: TCanvas;
  Selected: boolean;
  Fore, Muted: TColor;
  Pad, X, Y, Right, W, H: integer;
  Words, Tested, Newest, Stands: string;
begin
  if (FData = nil) or (Index < 0) or (Index >= FData.Count) then Exit;
  Row := FData.Objects[Index];
  C := Rows.Canvas;
  // The list is for reading: no row is shown as chosen.
  Selected := False;
  if odSelected in State then C.Brush.Style := bsSolid;
  C.Brush.Style := bsSolid;
  if Selected then
  begin
    C.Brush.Color := clHighlight;
    Fore := clHighlightText;
    Muted := Mix(clHighlightText, clHighlight, 0.25);
  end
  else
  begin
    C.Brush.Color := clWindow;
    Fore := clWindowText;
    Muted := Mix(clWindowText, clWindow, 0.42);
  end;
  C.FillRect(ARect);
  if not Selected then
  begin
    C.Pen.Color := Mix(clWindow, clWindowText, 0.09);
    C.Line(ARect.Left, ARect.Bottom - 1, ARect.Right, ARect.Bottom - 1);
  end;
  C.Brush.Style := bsClear;
  Pad := Scale96ToFont(12);
  X := ARect.Left + Pad;
  Right := ARect.Right - Pad;
  Y := ARect.Top + Scale96ToFont(9);
  C.Font.Assign(Font);
  // The release at the right of the first line.
  C.Font.Color := Muted;
  Words := Copy(Row.Get('commit', ''), 1, 12);
  if Row.Get('tag', '') <> '' then Words := Row.Get('tag', '') + ' · ' + Words;
  W := C.TextWidth(Words);
  C.TextOut(Right - W, Y, Words);
  C.Font.Style := [fsBold];
  C.Font.Color := Fore;
  C.TextOut(X, Y, Fit(C, Row.Get('name', ''), Right - W - Scale96ToFont(12) - X));
  Inc(Y, C.TextHeight('Ag') + Scale96ToFont(6));
  C.Font.Style := [];
  C.Font.Height := -Scale96ToFont(11);
  H := C.TextHeight('Ag') + Scale96ToFont(4);
  if FSaving then
  begin
    if Row.Get('left', False) then DrawPill(C, Self, X, Y, H, Right, 'not saved: it comes from no catalog', GrayBase, Selected)
    else
      DrawPill(C, Self, X, Y, H, Right, 'saved with this exact version', GreenBase, Selected);
    Exit;
  end;
  // Whether it is known to build with the chosen installation.
  Tested := Row.Get('tested', '');
  Newest := Row.Get('newest', '');
  if Tested = 'works' then DrawPill(C, Self, X, Y, H, Right, 'works with yours', GreenBase, Selected)
  else if Tested = 'fails' then DrawPill(C, Self, X, Y, H, Right, 'fails with yours', RedBase, Selected)
  else if Newest = 'works' then
  begin
    DrawPill(C, Self, X, Y, H, Right, 'this version not tested', GrayBase, Selected);
    DrawPill(C, Self, X, Y, H, Right, 'newest works with yours', GreenBase, Selected);
  end
  else if Newest = 'fails' then
  begin
    DrawPill(C, Self, X, Y, H, Right, 'this version not tested', GrayBase, Selected);
    DrawPill(C, Self, X, Y, H, Right, 'newest fails with yours', RedBase, Selected);
  end
  else
    DrawPill(C, Self, X, Y, H, Right, 'not tested with yours', GrayBase, Selected);
  // What installing would do with it.
  Stands := Row.Get('state', '');
  Words := '';
  if Stands = 'ok' then DrawPill(C, Self, X, Y, H, Right, 'already installed', GreenBase, Selected)
  else if Stands = 'withdrawn' then
  begin
    DrawPill(C, Self, X, Y, H, Right, 'withdrawn', RedBase, Selected);
    Words := Row.Get('text', '');
  end
  else if Stands = 'different' then
  begin
    DrawPill(C, Self, X, Y, H, Right, 'will be installed', clHighlight, Selected);
    Words := Row.Get('text', '');
  end
  else if Row.Get('text', '') = 'not installed' then DrawPill(C, Self, X, Y, H, Right, 'will be installed', clHighlight, Selected)
  else
  begin
    DrawPill(C, Self, X, Y, H, Right, 'will be linked', clHighlight, Selected);
    Words := Row.Get('text', '');
  end;
  if Words <> '' then
  begin
    C.Font.Color := Muted;
    C.TextOut(X + Scale96ToFont(2), Y + (H - C.TextHeight(Words)) div 2, Fit(C, Words, Right - X));
  end;
end;

end.
