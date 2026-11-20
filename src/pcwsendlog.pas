{ PasPackageBroker
  Copyright (C) 2026 Tony Stone
  SPDX-License-Identifier: 0BSD (the text is in the file LICENSE) }

unit pcwSendLog;

{$mode objfpc}{$H+}

{ Shows what of the log would be sent to a catalog site, with a note, and
  lets the user cut from it before it goes. }

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, pcCommon, pcIndex, pcReport;

type
  TPcwSendLogForm = class(TForm)
    CancelButton, SendButton: TButton;
    SiteCombo: TComboBox;
    NoteEdit, TextMemo: TMemo;
    IntroLabel, MetaLabel, NoteLabel, SiteLabel, SizeLabel, TextLabel: TLabel;
    procedure FormShow(Sender: TObject);
    procedure SendButtonClick(Sender: TObject);
    procedure SiteChange(Sender: TObject);
    procedure TextChange(Sender: TObject);
  private
    FLog, FSystem: string;
    // The user changed the text; FFilling is set while the program does.
    FEdited, FFilling: boolean;
    // The start of the text was cut to what the chosen site takes.
    FCut: boolean;
    FNotice: string;
    procedure Fill(const Lines: string);
  end;

{ True when the user pressed Send.  Sites lists the sites to choose from,
  Site is the one chosen first.  System is the line about this computer
  that goes along, shown as it is sent.  Note and Text come back as the
  user left them, cleaned, Text with LF line ends. }
function AskSendLog(Owner: TComponent; Sites: TStrings; var Site, Note: string; const System, Log: string; out Text: string): boolean;

implementation

uses
  pcwStrings;

  {$R *.lfm}

function AskSendLog(Owner: TComponent; Sites: TStrings; var Site, Note: string; const System, Log: string; out Text: string): boolean;
var
  Form: TPcwSendLogForm;
begin
  Text := '';
  Form := TPcwSendLogForm.Create(Owner);
  try
    Form.FLog := CleanForSending(Log);
    Form.FSystem := CleanForSending(System);
    Form.SiteCombo.Items.Assign(Sites);
    Form.SiteCombo.ItemIndex := Form.SiteCombo.Items.IndexOf(Site);
    if (Form.SiteCombo.ItemIndex < 0) and (Form.SiteCombo.Items.Count > 0) then Form.SiteCombo.ItemIndex := 0;
    // A note filled in from an error can hold a path or a token as well.
    Form.FFilling := True;
    Form.NoteEdit.Text := CleanForSending(Note);
    Form.FFilling := False;
    Form.SiteChange(nil);
    Result := Form.ShowModal = mrOk;
    if Result then
    begin
      Site := Form.SiteCombo.Text;
      Note := Trim(Form.NoteEdit.Text);
      Text := StringReplace(Form.TextMemo.Text, LineEnding, #10, [rfReplaceAll]);
    end;
  finally
    Form.Free;
  end;
end;

procedure TPcwSendLogForm.FormShow(Sender: TObject);
begin
  // A font of fixed width, as in the log.
  {$IFDEF WINDOWS}
  TextMemo.Font.Name := 'Consolas';
  {$ELSE}
  {$IFDEF DARWIN}
  TextMemo.Font.Name := 'Menlo';
  {$ELSE}
  TextMemo.Font.Name := 'Monospace';
  {$ENDIF}
  {$ENDIF}
  TextMemo.Font.Size := 9;
  NoteEdit.SetFocus;
end;

procedure TPcwSendLogForm.Fill(const Lines: string);
begin
  FFilling := True;
  try
    TextMemo.Lines.Text := Lines;
    TextMemo.SelStart := Length(TextMemo.Text);
  finally
    FFilling := False;
  end;
end;

{ What goes along with the log to the chosen site, and the end of the log
  that site takes.  Text the user edited is kept, cut only to fit. }
procedure TPcwSendLogForm.SiteChange(Sender: TObject);
var
  Room: integer;
  Body, Signed: string;
  Cut: boolean;
begin
  Room := LogRoom(SiteCombo.Text);
  Body := StringReplace(TextMemo.Text, LineEnding, #10, [rfReplaceAll]);
  Fill(LogForSite(FLog, Body, FEdited, Room, Cut));
  // Once cut for one site, the text stays cut for the next.
  FCut := FCut and FEdited or Cut;
  if TokenAllowed(SiteCombo.Text) and (SiteToken(SiteCombo.Text) <> '') then
    Signed := Format(rswTokenGoesWithLog, [SiteCombo.Text])
  else
    Signed := rswNoTokenGoesWithLog;
  MetaLabel.Caption := Format(rswSentWithNote, [ProductName, ProductVersion, Printable(FSystem)]) + ' ' + Signed + ' ' + rswNothingElseSent;
  TextChange(nil);
end;

procedure TPcwSendLogForm.TextChange(Sender: TObject);
var
  Words: string;
begin
  if (Sender = TextMemo) and not FFilling then FEdited := True;
  Words := Format(rswLogSize, [(Length(TextMemo.Text) + 1023) div 1024]);
  if FCut then Words := Words + ' ' + Format(rswLogCut, [LogRoom(SiteCombo.Text) div 1024]);
  if FNotice <> '' then Words := FNotice + ' ' + Words;
  SizeLabel.Caption := Words;
  SendButton.Enabled := (SiteCombo.Text <> '') and ((Trim(TextMemo.Text) <> '') or (Trim(NoteEdit.Text) <> ''));
end;

{ The note and the text are cleaned again before they go: something typed
  or pasted can hold a path or a token too.  When that changes anything,
  the dialog stays open so the user sees what would go. }
procedure TPcwSendLogForm.SendButtonClick(Sender: TObject);
var
  Note, Body, Clean: string;
  Cleaned: boolean;
begin
  Note := NoteEdit.Text;
  Body := StringReplace(TextMemo.Text, LineEnding, #10, [rfReplaceAll]);
  Cleaned := False;
  Clean := CleanForSending(Note);
  if Clean <> StringReplace(StringReplace(Note, #13#10, #10, [rfReplaceAll]), #13, #10, [rfReplaceAll]) then
  begin
    FFilling := True;
    NoteEdit.Text := StringReplace(Clean, #10, LineEnding, [rfReplaceAll]);
    FFilling := False;
    Cleaned := True;
  end;
  Clean := CleanForSending(Body);
  if Clean <> StringReplace(Body, #13, #10, [rfReplaceAll]) then
  begin
    Fill(Clean);
    Cleaned := True;
  end;
  if Cleaned then
  begin
    FNotice := rswTypedTextCleaned;
    TextChange(nil);
    Exit;
  end;
  ModalResult := mrOk;
end;

end.
