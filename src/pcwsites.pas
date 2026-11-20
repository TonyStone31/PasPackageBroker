{ PasPackageBroker
  Copyright (C) 2026 Tony Stone
  SPDX-License-Identifier: 0BSD (the text is in the file LICENSE) }

unit pcwSites;

{$mode objfpc}{$H+}

{ The catalog sites dialog.  It edits a copy and stores it on OK. }

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, Dialogs, LCLType, LCLIntf, IniPropStorage, pcCommon, pcIndex, pcEngine, pcSign,
  pcwLook;

type
  TPcwSite = record
    Address, Token: string;
    All: boolean;
    // The signing key: the one kept, or the one the site sent when it was
    // added here.  Problem says why there is none.
    Key, Problem: string;
    // Used without a signing key; new installs after its index expired.
    Unsigned, Expired: boolean;
  end;

  TPcwSitesForm = class(TForm)
    AddButton, CancelButton, CheckButton, OKButton, RemoveButton: TButton;
    CountCombo: TComboBox;
    AddressEdit, TokenEdit: TEdit;
    AllCheck, ExpiredCheck, OfferLogCheck, UnsignedCheck: TCheckBox;
    SiteList: TListBox;
    AllNote, AuthorsLink, CountLabel, CountNote, ErrorLabel, KeyLabel, SitesLabel, TokenLabel, TokenNote: TLabel;
    SitesGeometry: TIniPropStorage;
    procedure AuthorsClick(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure AddClick(Sender: TObject);
    procedure AddressChange(Sender: TObject);
    procedure AddressKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
    procedure RemoveClick(Sender: TObject);
    procedure SiteClick(Sender: TObject);
    procedure AllChange(Sender: TObject);
    procedure ExpiredChange(Sender: TObject);
    procedure UnsignedChange(Sender: TObject);
    procedure TokenChange(Sender: TObject);
    procedure OKClick(Sender: TObject);
  private
    FSites: array of TPcwSite;
    FRemoved: TStringList;
    FUpdating: boolean;
    procedure LoadAll;
    procedure ShowSelected;
  protected
    procedure Loaded; override;
  public
    destructor Destroy; override;
  end;

{ Shows the dialog.  True when the user pressed OK. }
{ CheckSetup comes back True when the user asked for the setup check. The dialog was closed without storing then. }
function EditSites(Owner: TComponent; out CheckSetup: boolean): boolean;

implementation

uses
  pcwStrings;

  {$R *.lfm}

function EditSites(Owner: TComponent; out CheckSetup: boolean): boolean;
var
  Form: TPcwSitesForm;
  Answer: TModalResult;
begin
  Form := TPcwSitesForm.Create(Owner);
  try
    Answer := Form.ShowModal;
    Result := Answer = mrOk;
    CheckSetup := Answer = mrRetry;
  finally
    Form.Free;
  end;
end;

destructor TPcwSitesForm.Destroy;
begin
  FRemoved.Free;
  inherited Destroy;
end;

procedure TPcwSitesForm.LoadAll;
var
  Sites: TStringList;
  I: integer;
begin
  Sites := LoadSites;
  try
    SetLength(FSites, Sites.Count);
    for I := 0 to Sites.Count - 1 do
    begin
      FSites[I].Address := Sites[I];
      FSites[I].All := SiteWantsAll(Sites[I]);
      FSites[I].Token := SiteToken(Sites[I]);
      FSites[I].Key := SiteKey(Sites[I]);
      FSites[I].Problem := '';
      FSites[I].Unsigned := SiteAllowsUnsigned(Sites[I]);
      FSites[I].Expired := SiteAllowsExpired(Sites[I]);
      SiteList.Items.Add(Sites[I]);
    end;
  finally
    Sites.Free;
  end;
end;

{ The dialog's size is kept with the window's in the settings folder.  The
  file is named before the form's creation restores the size. }
procedure TPcwSitesForm.Loaded;
begin
  inherited Loaded;
  ForceDirectories(ConfigRoot);
  SitesGeometry.IniFileName := ConfigRoot + PathDelim + 'window.ini';
end;

procedure TPcwSitesForm.FormShow(Sender: TObject);
begin
  AuthorsLink.Font.Color := LinkColor;
  FRemoved := TStringList.Create;
  LoadAll;
  if SiteList.Count > 0 then SiteList.ItemIndex := 0;
  AddressEdit.Text := '';
  if SiteList.Count = 0 then AddressEdit.Text := DefaultSite;
  AddressChange(nil);
  ShowSelected;
  // Counting installs: not decided yet, yes, or no.
  if CountMode = 'on' then CountCombo.ItemIndex := 1
  else if CountMode = 'off' then CountCombo.ItemIndex := 2
  else
    CountCombo.ItemIndex := 0;
  OfferLogCheck.Checked := OfferSendLog;
  AddressEdit.SetFocus;
end;

procedure TPcwSitesForm.ShowSelected;
var
  N: integer;
begin
  FUpdating := True;
  try
    N := SiteList.ItemIndex;
    RemoveButton.Enabled := N >= 0;
    AllCheck.Enabled := N >= 0;
    TokenLabel.Enabled := N >= 0;
    TokenEdit.Enabled := N >= 0;
    AllCheck.Checked := (N >= 0) and FSites[N].All;
    // A kept key is always checked: the box is for a site without one.
    UnsignedCheck.Enabled := (N >= 0) and (FSites[N].Key = '');
    UnsignedCheck.Checked := (N >= 0) and FSites[N].Unsigned;
    ExpiredCheck.Enabled := N >= 0;
    ExpiredCheck.Checked := (N >= 0) and FSites[N].Expired;
    if N >= 0 then TokenEdit.Text := FSites[N].Token
    else
      TokenEdit.Text := '';
    if N < 0 then KeyLabel.Caption := ''
    else if FSites[N].Key = '' then
      if FSites[N].Problem <> '' then KeyLabel.Caption := FSites[N].Problem + ' ' + rswKeyAskedAgain
      else
        KeyLabel.Caption := rswNoSigningKeyYet
    else if SiteKey(FSites[N].Address) = FSites[N].Key then
      KeyLabel.Caption := Format(rswSigningKeyChecked, [KeyFingerprint(FSites[N].Key)])
    else
      KeyLabel.Caption := Format(rswSigningKeyCompare, [KeyFingerprint(FSites[N].Key)]);
  finally
    FUpdating := False;
  end;
end;

procedure TPcwSitesForm.AddressChange(Sender: TObject);
begin
  ErrorLabel.Caption := '';
  AddButton.Enabled := Trim(AddressEdit.Text) <> '';
end;

{ Enter in the address box adds the site and keeps the dialog open. }
procedure TPcwSitesForm.AddressKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
begin
  if (Key = VK_RETURN) and AddButton.Enabled then
  begin
    Key := 0;
    AddClick(nil);
  end;
end;

procedure TPcwSitesForm.AddClick(Sender: TObject);
var
  Address: string;
  N: integer;
  Fetcher: THTTPFetcher;
begin
  try
    Address := NormalizeSite(AddressEdit.Text);
  except
    on E: Exception do
    begin
      ErrorLabel.Caption := E.Message;
      Exit;
    end;
  end;
  ErrorLabel.Caption := '';
  N := SiteList.Items.IndexOf(Address);
  if N < 0 then
  begin
    N := Length(FSites);
    SetLength(FSites, N + 1);
    FSites[N].Address := Address;
    FSites[N].All := ListUnreviewedByDefault;
    FSites[N].Token := '';
    FSites[N].Key := SiteKey(Address);
    FSites[N].Problem := '';
    FSites[N].Unsigned := False;
    FSites[N].Expired := False;
    // The key is asked for now, so its fingerprint can be compared before it is kept.
    if FSites[N].Key = '' then
    begin
      Fetcher := THTTPFetcher.Create;
      Screen.BeginWaitCursor;
      try
        FSites[N].Key := FetchSiteKey(Address, Fetcher, FSites[N].Problem);
      finally
        Screen.EndWaitCursor;
        Fetcher.Free;
      end;
    end;
    SiteList.Items.Add(Address);
  end;
  SiteList.ItemIndex := N;
  AddressEdit.Text := '';
  AddressChange(nil);
  ShowSelected;
  // A site that is not https is added with a word about what that means.
  if not SiteIsSecure(Address) then
    if SiteIsPrivate(Address) then ErrorLabel.Caption := rswNotHttpsTesting
    else
      ErrorLabel.Caption := rswNotHttpsChanged;
end;

procedure TPcwSitesForm.RemoveClick(Sender: TObject);
var
  N, I: integer;
begin
  N := SiteList.ItemIndex;
  if N < 0 then Exit;
  FRemoved.Add(FSites[N].Address);
  for I := N to High(FSites) - 1 do FSites[I] := FSites[I + 1];
  SetLength(FSites, Length(FSites) - 1);
  SiteList.Items.Delete(N);
  if N >= SiteList.Count then N := SiteList.Count - 1;
  SiteList.ItemIndex := N;
  ShowSelected;
end;

{ The one thing here for authors: the directions the catalog site keeps for them. }
procedure TPcwSitesForm.AuthorsClick(Sender: TObject);
var
  Address: string;
begin
  if SiteList.Items.Count = 0 then
  begin
    ErrorLabel.Caption := rswAddSiteFirst;
    Exit;
  end;
  if SiteList.ItemIndex >= 0 then Address := SiteList.Items[SiteList.ItemIndex]
  else
    Address := SiteList.Items[0];
  while (Address <> '') and (Address[Length(Address)] = '/') do Delete(Address, Length(Address), 1);
  Address := Address + '/catalog-how';
  if not OpenURL(Address) then ErrorLabel.Caption := Format(rswNoBrowserPageAt, [Address]);
end;

procedure TPcwSitesForm.SiteClick(Sender: TObject);
begin
  ShowSelected;
end;

procedure TPcwSitesForm.AllChange(Sender: TObject);
begin
  if FUpdating or (SiteList.ItemIndex < 0) then Exit;
  FSites[SiteList.ItemIndex].All := AllCheck.Checked;
end;

procedure TPcwSitesForm.UnsignedChange(Sender: TObject);
begin
  if FUpdating or (SiteList.ItemIndex < 0) then Exit;
  FSites[SiteList.ItemIndex].Unsigned := UnsignedCheck.Checked;
end;

procedure TPcwSitesForm.ExpiredChange(Sender: TObject);
begin
  if FUpdating or (SiteList.ItemIndex < 0) then Exit;
  FSites[SiteList.ItemIndex].Expired := ExpiredCheck.Checked;
end;

procedure TPcwSitesForm.TokenChange(Sender: TObject);
begin
  if FUpdating or (SiteList.ItemIndex < 0) then Exit;
  FSites[SiteList.ItemIndex].Token := Trim(TokenEdit.Text);
end;

procedure TPcwSitesForm.OKClick(Sender: TObject);
var
  Sites: TStringList;
  I: integer;
  C: char;
begin
  // An address typed but not added yet is added with OK.
  if Trim(AddressEdit.Text) <> '' then
  begin
    AddClick(nil);
    if Trim(AddressEdit.Text) <> '' then Exit;
  end;
  for I := 0 to High(FSites) do
    for C in FSites[I].Token do
      if Ord(C) <= 32 then
      begin
        SiteList.ItemIndex := I;
        ShowSelected;
        ErrorLabel.Caption := rswTokenHasSpace;
        Exit;
      end;
  for I := 0 to High(FSites) do
    if (FSites[I].Token <> '') and not TokenAllowed(FSites[I].Address) then
    begin
      SiteList.ItemIndex := I;
      ShowSelected;
      ErrorLabel.Caption := rswTokenHttpsOnly;
      Exit;
    end;
  Sites := TStringList.Create;
  try
    try
      LockState;
      try
        for I := 0 to High(FSites) do Sites.Add(FSites[I].Address);
        SaveSites(Sites);
        for I := 0 to FRemoved.Count - 1 do
          if Sites.IndexOf(FRemoved[I]) < 0 then
          begin
            SetSiteWantsAll(FRemoved[I], False);
            if SiteToken(FRemoved[I]) <> '' then SetSiteToken(FRemoved[I], '');
            if SiteKey(FRemoved[I]) <> '' then SetSiteKey(FRemoved[I], '');
            SetSiteAllowsUnsigned(FRemoved[I], False);
            SetSiteAllowsExpired(FRemoved[I], False);
          end;
        for I := 0 to High(FSites) do
        begin
          if SiteWantsAll(FSites[I].Address) <> FSites[I].All then SetSiteWantsAll(FSites[I].Address, FSites[I].All);
          if SiteToken(FSites[I].Address) <> FSites[I].Token then SetSiteToken(FSites[I].Address, FSites[I].Token);
          if (FSites[I].Key <> '') and (SiteKey(FSites[I].Address) = '') then SetSiteKey(FSites[I].Address, FSites[I].Key);
          if SiteAllowsUnsigned(FSites[I].Address) <> FSites[I].Unsigned then SetSiteAllowsUnsigned(FSites[I].Address, FSites[I].Unsigned);
          if SiteAllowsExpired(FSites[I].Address) <> FSites[I].Expired then SetSiteAllowsExpired(FSites[I].Address, FSites[I].Expired);
        end;
      finally
        UnlockState;
      end;
    except
      on E: Exception do
      begin
        ErrorLabel.Caption := E.Message;
        Exit;
      end;
    end;
  finally
    Sites.Free;
  end;
  try
    case CountCombo.ItemIndex of
      1: if CountMode <> 'on' then SetCountMode('on');
      2: if CountMode <> 'off' then SetCountMode('off');
      else
        if CountMode <> 'ask' then SetCountMode('ask');
    end;
    if OfferLogCheck.Checked <> OfferSendLog then SetOfferSendLog(OfferLogCheck.Checked);
  except
    on E: Exception do
    begin
      ErrorLabel.Caption := E.Message;
      Exit;
    end;
  end;
  ModalResult := mrOk;
end;

end.
