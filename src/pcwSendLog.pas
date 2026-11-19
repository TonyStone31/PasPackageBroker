unit pcwSendLog;

{$mode objfpc}{$H+}

{ Shows what of the log would be sent to a catalog site, with a note, and
  lets the user cut from it before it goes. }

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, pcCommon, pcReport;

type
  TPcwSendLogForm = class(TForm)
    CancelButton, SendButton: TButton;
    SiteCombo: TComboBox;
    NoteEdit, TextMemo: TMemo;
    IntroLabel, NoteLabel, SiteLabel, SizeLabel, TextLabel: TLabel;
    procedure FormShow(Sender: TObject);
    procedure SiteChange(Sender: TObject);
    procedure TextChange(Sender: TObject);
  private
    FLog: string;
  end;

{ True when the user pressed Send.  Sites lists the sites to choose from,
  Site is the one chosen first.  Note and Text come back as the user left
  them, Text with LF line ends. }
function AskSendLog(Owner: TComponent; Sites: TStrings; var Site, Note: string; const Log: string; out Text: string): boolean;

implementation

{$R *.lfm}

function AskSendLog(Owner: TComponent; Sites: TStrings; var Site, Note: string; const Log: string; out Text: string): boolean;
var
  Form: TPcwSendLogForm;
begin
  Text := '';
  Form := TPcwSendLogForm.Create(Owner);
  try
    Form.FLog := LogForSending(Log);
    Form.SiteCombo.Items.Assign(Sites);
    Form.SiteCombo.ItemIndex := Form.SiteCombo.Items.IndexOf(Site);
    if (Form.SiteCombo.ItemIndex < 0) and (Form.SiteCombo.Items.Count > 0) then Form.SiteCombo.ItemIndex := 0;
    Form.NoteEdit.Text := Note;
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

{ The end of the log that the chosen site takes, in the box. }
procedure TPcwSendLogForm.SiteChange(Sender: TObject);
begin
  TextMemo.Lines.Text := LogTail(FLog, LogRoom(SiteCombo.Text));
  TextMemo.SelStart := Length(TextMemo.Text);
  TextChange(nil);
end;

procedure TPcwSendLogForm.TextChange(Sender: TObject);
begin
  SizeLabel.Caption := IntToStr((Length(TextMemo.Text) + 1023) div 1024) + ' KB of log. Your home folder is written as ~.';
  SendButton.Enabled := (SiteCombo.Text <> '') and ((Trim(TextMemo.Text) <> '') or (Trim(NoteEdit.Text) <> ''));
end;

end.
