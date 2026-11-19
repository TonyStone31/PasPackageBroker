unit pcwMain;

{$mode objfpc}{$H+}

{ The main window: a package explorer.  It keeps a catalog copy of its own
  for the list and hands every engine call that can take time to the
  worker thread. }

interface

uses
  Classes, SysUtils, Contnrs, Forms, Controls, Graphics, StdCtrls, ExtCtrls, ComCtrls, Dialogs, Menus, Buttons, Grids,
  IniPropStorage, LCLType, fpjson, InfoBar, Toast, InkPage, pcCommon, pcIndex, pcBuilds, pcResolve, pcReport, pcEngine,
  pcwWorker, pcwBuilds;

type
  TPcwMark = (pmNone, pmGood, pmBad);

  // One line of the requirements view.
  TPcwLine = record
    Indent: integer;
    Mark: TPcwMark;
    Bold: boolean;
    Body, Dim: string;
  end;

  // A README as the site sent it.
  TPcwReadme = class
  public
    Markdown, Address: string;
  end;

  // A question the notice bar is asking.
  TPcwAsk = record
    Entry, Title: string;
    Compile: boolean;
  end;

  TPcwMainForm = class(TForm)
    AboutTab, CatalogTab, InstalledTab, ReadmeTab, TestedTab: TTabSheet;
    AddSiteButton, CompileButton, IDEButton, InstalledTarget, PrimaryButton, RefreshButton, RemoveButton, ReportButton, SitesButton,
    TargetButton, UpdateAllButton, UpdateButton: TButton;
    Badge, BusyImage, DetailEmptyImage, EmptyImage, InstalledImage: TImage;
    BodyPanel, BottomPanel, ContentPanel, DetailEmpty, DetailEmptyBox, DetailHeader, DetailPanel, EmptyBox, EmptyPanel, FilterPanel,
    HeaderPanel, InstalledButtons, InstalledEmpty, InstalledEmptyBox, InstalledHost, InstalledTop, ListFooter, ListPanel, ProgressPanel, ReadmeTop: TPanel;
    NoticeSpace: TBevel;
    CatalogList: TListBox;
    CatalogSplitter, LogSplitter: TSplitter;
    CountLabel, DetailEmptyLabel, DetailTitle, EmptyLabel, InstalledEmptyLabel, InstalledLabel, IntroLabel, ListEmptyLabel, MetaLabel,
    OutdatedLabel, PageLink, RateLink, RatingLabel, ReadmeNote, ReadmeSource, SecondLabel, SummaryLabel, TestedEmpty, TestedLegend, TestedNote, TitleLabel, VersionLabel: TLabel;
    DetailBox: TScrollBox;
    DetailPages, Pages: TPageControl;
    DetailPaint: TPaintBox;
    Geometry: TIniPropStorage;
    IniDialog: TOpenDialog;
    InstalledList: TListView;
    Log: TMemo;
    NoticeBar: TInfoBar;
    NoticeToast: TToast;
    PicturesCheck, UnreviewedCheck: TCheckBox;
    Progress: TProgressBar;
    ReadmePage: TInkPage;
    SearchEdit: TEdit;
    SearchTimer: TTimer;
    SortCombo, TestedCombo: TComboBox;
    TargetMenu: TPopupMenu;
    TestedGrid: TStringGrid;
    TestedHelp, UnreviewedHelp: TSpeedButton;
    procedure FormCreate(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: boolean);
    procedure FormKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
    procedure GeometryRestore(Sender: TObject);
    procedure NoticeAnswer(Sender: TObject; const Key: string; Answer: TModalResult);
    procedure ContentResize(Sender: TObject);
    procedure SitesClick(Sender: TObject);
    procedure RefreshClick(Sender: TObject);
    procedure SearchChange(Sender: TObject);
    procedure SearchTimerTimer(Sender: TObject);
    procedure FilterChange(Sender: TObject);
    procedure HelpClick(Sender: TObject);
    procedure CatalogListDrawItem(Control: TWinControl; Index: integer; ARect: TRect; State: TOwnerDrawState);
    procedure CatalogListSelect(Sender: TObject; User: boolean);
    procedure CatalogListMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: integer);
    procedure CatalogListDblClick(Sender: TObject);
    procedure CatalogListKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
    procedure DetailResize(Sender: TObject);
    procedure DetailPagesChange(Sender: TObject);
    procedure DetailPaintPaint(Sender: TObject);
    procedure DetailBoxResize(Sender: TObject);
    procedure PageLinkClick(Sender: TObject);
    procedure PrimaryClick(Sender: TObject);
    procedure TargetClick(Sender: TObject);
    procedure InstallClick(Sender: TObject);
    procedure PicturesChange(Sender: TObject);
    procedure ReadmeLink(Sender: TObject; const Link: TInkLinkInfo; var Handled: boolean);
    procedure ReadmeResource(Sender: TObject; const URL: string; Destination: TStream; var Handled: boolean);
    procedure TestedPrepare(Sender: TObject; aCol, aRow: integer; aState: TGridDrawState);
    procedure InstalledListSelect(Sender: TObject; Item: TListItem; Selected: boolean);
    procedure ListResize(Sender: TObject);
    procedure UpdateClick(Sender: TObject);
    procedure UpdateAllClick(Sender: TObject);
    procedure RemoveClick(Sender: TObject);
    procedure ReportClick(Sender: TObject);
  private
    FWorker: TPcwWorker;
    FCatalog: TCatalog;
    FShown: TFPList;
    FSelected: TCatalogEntry;
    FBuilds, FKnown: TObjectList;
    FCurrent: integer;
    FWidgetset: string;
    FInstalled, FOutdated: TJSONArray;
    FLines: array of TPcwLine;
    FMatches: array of boolean;
    FPending, FUnsent, FSiteCount, FToldUpdates: integer;
    FWantedBuild: string;
    // Set when the user picks an installation from the menu.
    FAskChosen: boolean;
    FClosing, FUpdating, FHasBusyPicture, FFilterChosen, FPicturesQueued, FNoticeQueued: boolean;
    FManage: TPcwBuildsForm;
    FInstallAsk, FRemoveAsk: TPcwAsk;
    FReadmes, FReadmeAsked, FPictures, FPicturesWanted: TStringList;
    function Busy: boolean;
    function SelectedBuild: TBuild;
    function SelectedRow: TJSONObject;
    function OutdatedRow(Row: TJSONObject): TJSONObject;
    function TargetText(B: TBuild): string;
    function LoadPicture(Image: TImage; const ResName: string): boolean;
    function NewJob(Kind: TPcwJobKind): TPcwJob;
    procedure Start(Job: TPcwJob);
    procedure JobDone(Job: TPcwJob);
    function ConfirmCommands(Commands: TJSONArray): boolean;
    function ConfirmSources(Items: TJSONArray): boolean;
    procedure AddLog(const S: string);
    procedure Ask(const Message: string; Kind: TMsgDlgType; const Buttons: array of const; const Key: string);
    procedure Tell(const Message: string; Kind: TMsgDlgType; const Key: string);
    procedure NoticeChanged(Data: PtrInt);
    procedure QueueNoticeChanged;
    procedure ReportError(const Message: string);
    procedure LoadCatalog;
    procedure ApplyFilter;
    procedure ShowBuilds;
    procedure BuildMenu;
    procedure BuildChosen;
    procedure TargetItemClick(Sender: TObject);
    procedure AddBuildClick(Sender: TObject);
    procedure AddIniClick(Sender: TObject);
    procedure RescanClick(Sender: TObject);
    procedure ManageClick(Sender: TObject);
    procedure RemoveBuildClick(Sender: TObject);
    procedure ShowDetail;
    procedure LayoutDetail;
    procedure ShowTested;
    procedure ShowReadme;
    procedure FetchPictures(Data: PtrInt);
    procedure ShowInstalled;
    procedure UpdateControls;
    procedure AddLine(Indent: integer; Mark: TPcwMark; Bold: boolean; const Body, Note: string);
    function LineHeight: integer;
    function TextHeightOf(FontHeight: integer; Style: TFontStyles): integer;
    function RowHeight: integer;
    procedure StartInstall(Compile, IDE, Confirm: boolean);
    procedure RunInstall(const Entry, Title: string; Compile, IDE: boolean);
    procedure RunRemove(const Entry, Title: string);
  end;

var
  PcwMainForm: TPcwMainForm;

implementation

uses
  LCLIntf, Math, pcwSites, pcwAddBuild;

  {$R *.lfm}

const
  GreenBase = TColor($0043A02E);
  RedBase = TColor($003336DA);
  AmberBase = TColor($00148CD2);
  CheckMark = '✓';
  CrossMark = '✗';
  Star = '★';
  Arrow = '▾';
  Dot = ' · ';
  FilterWorks = 0;
  FilterAll = 1;
  FilterUntested = 2;
  FilterFails = 3;
  // "Works with mine" is the first view once this many entries qualify.
  EnoughReports = 10;

{ A color between A and B: 0 gives A, 1 gives B. }
function Mix(A, B: TColor; T: double): TColor;
var
  X, Y: longint;
begin
  X := ColorToRGB(A);
  Y := ColorToRGB(B);
  Result := RGBToColor(Round(Red(X) + (Red(Y) - Red(X)) * T), Round(Green(X) + (Green(Y) - Green(X)) * T), Round(Blue(X) + (Blue(Y) - Blue(X)) * T));
end;

function Plural(N: int64; const One, Many: string): string;
begin
  if N = 1 then Result := '1 ' + One
  else
    Result := IntToStr(N) + ' ' + Many;
end;

function BuildHint(B: TBuild): string;
begin
  Result := 'Found: ' + B.Source;
  if B.Directory <> '' then Result := Result + LineEnding + 'Lazarus folder: ' + B.Directory + LineEnding + 'Config folder: ' + B.Config;
  if B.Compiler <> '' then Result := Result + LineEnding + 'Compiler: ' + B.Compiler;
  if (B.Directory = '') and (B.CompilerConfig <> '') then Result := Result + LineEnding + 'Reads: ' + B.CompilerConfig;
end;

{ How many setups the latest release was reported to build and fail on. }
procedure CountSetups(E: TCatalogEntry; out Built, Failed: integer);
var
  I: integer;
  O: TJSONObject;
begin
  Built := 0;
  Failed := 0;
  if E.Results = nil then Exit;
  for I := 0 to E.Results.Count - 1 do
  begin
    if not (E.Results[I] is TJSONObject) then Continue;
    O := TJSONObject(E.Results[I]);
    if O.Get('built', 0) > 0 then Inc(Built);
    if O.Get('failed', 0) > 0 then Inc(Failed);
  end;
end;

function VersionText(E: TCatalogEntry): string;
begin
  Result := E.Tag;
  if (Result = '') and (E.Packages.Count > 0) then Result := TCatalogPackage(E.Packages[0]).Version;
end;

function ReleaseText(E: TCatalogEntry): string;
begin
  if E.Tag <> '' then Result := 'Release ' + E.Tag
  else
    Result := 'Release without a tag';
  if E.Released <> '' then Result := Result + Dot + Copy(E.Released, 1, 10);
  if E.Commit <> '' then Result := Result + Dot + 'commit ' + Copy(E.Commit, 1, 12);
end;

{ "★ 4.5 from 12 members · 226 stars on its code host · 3 find it interesting" }
function RatingText(E: TCatalogEntry): string;
begin
  if E.Rating <> '' then Result := Star + ' ' + E.Rating + ' from ' + Plural(E.Ratings, 'member', 'members')
  else
    Result := 'Not rated yet';
  if E.Stars > 0 then Result := Result + Dot + Plural(E.Stars, 'star', 'stars') + ' on its code host';
  if E.Interest = 1 then Result := Result + Dot + '1 finds it interesting'
  else if E.Interest > 1 then Result := Result + Dot + IntToStr(E.Interest) + ' find it interesting';
end;

function RatingValue(E: TCatalogEntry): double;
var
  Code: integer;
begin
  Val(E.Rating, Result, Code);
  if Code <> 0 then Result := 0;
end;

function ByName(A, B: Pointer): integer;
begin
  Result := CompareText(TCatalogEntry(A).Name, TCatalogEntry(B).Name);
  if Result = 0 then Result := CompareStr(TCatalogEntry(A).Identity, TCatalogEntry(B).Identity);
end;

function ByRating(A, B: Pointer): integer;
begin
  Result := CompareValue(RatingValue(TCatalogEntry(B)), RatingValue(TCatalogEntry(A)));
  if Result = 0 then Result := CompareValue(TCatalogEntry(B).Ratings, TCatalogEntry(A).Ratings);
  if Result = 0 then Result := ByName(A, B);
end;

function ByStars(A, B: Pointer): integer;
begin
  Result := CompareValue(TCatalogEntry(B).Stars, TCatalogEntry(A).Stars);
  if Result = 0 then Result := ByName(A, B);
end;

function ByRelease(A, B: Pointer): integer;
begin
  Result := CompareStr(TCatalogEntry(B).Released, TCatalogEntry(A).Released);
  if Result = 0 then Result := ByName(A, B);
end;

function FirstLine(const S: string): string;
var
  P: integer;
begin
  Result := S;
  P := Pos(#10, Result);
  if P > 0 then Result := Copy(Result, 1, P - 1);
  Result := Trim(Result);
end;

{ S cut to fit Width, with three dots when something was left out. }
function Fit(C: TCanvas; const S: string; Width: integer): string;
var
  Low, High, Middle: integer;
begin
  if C.TextWidth(S) <= Width then Exit(S);
  Low := 0;
  High := Length(S);
  while Low < High do
  begin
    Middle := (Low + High + 1) div 2;
    // not inside a UTF-8 character
    while (Middle > Low + 1) and (Middle < Length(S)) and (Ord(S[Middle + 1]) and $C0 = $80) do Dec(Middle);
    if C.TextWidth(Copy(S, 1, Middle) + '...') <= Width then Low := Middle
    else
      High := Middle - 1;
  end;
  while (Low > 0) and (Low < Length(S)) and (Ord(S[Low + 1]) and $C0 = $80) do Dec(Low);
  Result := TrimRight(Copy(S, 1, Low)) + '...';
end;

procedure TPcwMainForm.FormCreate(Sender: TObject);
var
  Stream: TResourceStream;
  Picture: TPortableNetworkGraphic;
  Body: string;
begin
  Caption := ProductName;
  TitleLabel.Caption := ProductName;
  VersionLabel.Caption := '';
  if FindResource(HInstance, 'PCWVERSION', RT_RCDATA) <> 0 then
  begin
    Stream := TResourceStream.Create(HInstance, 'PCWVERSION', RT_RCDATA);
    try
      Body := '';
      SetLength(Body, Stream.Size);
      if Stream.Size > 0 then Stream.ReadBuffer(Body[1], Stream.Size);
      VersionLabel.Caption := 'Version ' + Trim(Body);
    finally
      Stream.Free;
    end;
  end;
  if FindResource(HInstance, 'PCWICON', RT_RCDATA) <> 0 then
  begin
    Picture := TPortableNetworkGraphic.Create;
    try
      Picture.LoadFromResourceName(HInstance, 'PCWICON');
      Icon.Assign(Picture);
      Application.Icon.Assign(Icon);
    finally
      Picture.Free;
    end;
  end;
  LoadPicture(EmptyImage, 'PCWEMPTY');
  LoadPicture(DetailEmptyImage, 'PCWEMPTY');
  LoadPicture(InstalledImage, 'PCWINSTALLED');
  FHasBusyPicture := LoadPicture(BusyImage, 'PCWBUILDING');
  FShown := TFPList.Create;
  FBuilds := TObjectList.Create(True);
  FCurrent := -1;
  FToldUpdates := -1;
  FReadmes := TStringList.Create;
  FReadmes.OwnsObjects := True;
  FReadmeAsked := TStringList.Create;
  FPictures := TStringList.Create;
  FPictures.OwnsObjects := True;
  FPicturesWanted := TStringList.Create;
  ForceDirectories(ConfigRoot);
  Geometry.IniFileName := ConfigRoot + '/window.ini';
  FWantedBuild := Geometry.ReadString('Installation', '');
  FUpdating := True;
  try
    UnreviewedCheck.Checked := Geometry.ReadString('ShowNotReviewed', '0') = '1';
    Body := Geometry.ReadString('Tested', '');
    FFilterChosen := Body <> '';
    TestedCombo.ItemIndex := EnsureRange(StrToIntDef(Body, FilterAll), 0, TestedCombo.Items.Count - 1);
    SortCombo.ItemIndex := EnsureRange(StrToIntDef(Geometry.ReadString('Sort', '0'), 0), 0, SortCombo.Items.Count - 1);
    ListPanel.Width := EnsureRange(Scale96ToFont(StrToIntDef(Geometry.ReadString('ListWidth', ''), 370)), Scale96ToFont(260), Scale96ToFont(700));
  finally
    FUpdating := False;
  end;
  Pages.ActivePage := CatalogTab;
  DetailPages.ActivePage := AboutTab;
  FWorker := TPcwWorker.Create;
  FWorker.OnLog := @AddLog;
  FWorker.OnDone := @JobDone;
  FWorker.OnConfirmCommands := @ConfirmCommands;
  FWorker.OnConfirmSources := @ConfirmSources;
  LoadCatalog;
  ShowInstalled;
  BuildMenu;
  if FSiteCount = 0 then Ask('No catalog site yet. A site lists the packages you can install.', mtInformation, [mrYes, 'Add a catalog site...'], 'nosite');
  AddLog('Looking for Lazarus builds and compilers.');
  Start(NewJob(jkRescan));
end;

{ What depends on the screen's density is set here, after the form was scaled. }
procedure TPcwMainForm.FormShow(Sender: TObject);
begin
  // The larger mascot is for screens where the badge covers more pixels.
  if (Badge.Width <= 144) or not LoadPicture(Badge, 'PCWMASCOT288') then LoadPicture(Badge, 'PCWMASCOT144');
  CatalogList.ItemHeight := RowHeight;
  LayoutDetail;
end;

procedure TPcwMainForm.FormDestroy(Sender: TObject);
begin
  Application.RemoveAsyncCalls(Self);
  if FWorker <> nil then
  begin
    FWorker.OnLog := nil;
    FWorker.OnDone := nil;
    FWorker.Stop;
    FWorker.Free;
  end;
  FShown.Free;
  FCatalog.Free;
  FBuilds.Free;
  FKnown.Free;
  FInstalled.Free;
  FOutdated.Free;
  FReadmes.Free;
  FReadmeAsked.Free;
  FPictures.Free;
  FPicturesWanted.Free;
end;

procedure TPcwMainForm.FormCloseQuery(Sender: TObject; var CanClose: boolean);
begin
  if Busy then
  begin
    CanClose := False;
    if FClosing then Exit;
    FClosing := True;
    AddLog('The window closes when the current step ends.');
    Ask('A step is still running and cannot be stopped halfway. The window closes when it ends.', mtInformation, [mrCancel, 'Keep open'], 'closing');
    UpdateControls;
    Exit;
  end;
  try
    if SelectedBuild <> nil then Geometry.WriteString('Installation', SelectedBuild.ID);
    Geometry.WriteString('ShowNotReviewed', BoolToStr(UnreviewedCheck.Checked, '1', '0'));
    if FFilterChosen then Geometry.WriteString('Tested', IntToStr(TestedCombo.ItemIndex));
    Geometry.WriteString('Sort', IntToStr(SortCombo.ItemIndex));
    Geometry.WriteString('ListWidth', IntToStr(MulDiv(ListPanel.Width, 96, Font.PixelsPerInch)));
  except
    on E: Exception do AddLog('Error: ' + E.Message);
  end;
end;

procedure TPcwMainForm.FormKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
begin
  if (Key = VK_F) and (Shift = [ssCtrl]) then
  begin
    Key := 0;
    Pages.ActivePage := CatalogTab;
    SearchEdit.SetFocus;
    SearchEdit.SelectAll;
  end
  else if (Key = VK_F5) and (Shift = []) then
  begin
    Key := 0;
    if RefreshButton.Enabled then RefreshClick(nil);
  end;
end;

{ The size was saved in screen pixels and the form is scaled for the
  screen's density after this, so the size is taken back to design units. }
procedure TPcwMainForm.GeometryRestore(Sender: TObject);
begin
  if (PixelsPerInch > 0) and (Screen.PixelsPerInch <> PixelsPerInch) then
    SetBounds(Left, Top, MulDiv(Width, PixelsPerInch, Screen.PixelsPerInch), MulDiv(Height, PixelsPerInch, Screen.PixelsPerInch));
  MakeFullyVisible;
end;

function TPcwMainForm.Busy: boolean;
begin
  Result := FPending > 0;
end;

function TPcwMainForm.SelectedBuild: TBuild;
begin
  if (FCurrent >= 0) and (FCurrent < FBuilds.Count) then Result := TBuild(FBuilds[FCurrent])
  else
    Result := nil;
end;

function TPcwMainForm.SelectedRow: TJSONObject;
begin
  if (FInstalled <> nil) and (InstalledList.ItemIndex >= 0) and (InstalledList.ItemIndex < FInstalled.Count) then
    Result := FInstalled.Objects[InstalledList.ItemIndex]
  else
    Result := nil;
end;

{ The newer release the catalog has for an installed row, or nil. }
function TPcwMainForm.OutdatedRow(Row: TJSONObject): TJSONObject;
var
  I: integer;
begin
  Result := nil;
  if (FOutdated = nil) or (Row = nil) then Exit;
  for I := 0 to FOutdated.Count - 1 do
    if FOutdated.Objects[I].Get('manifest', '') = Row.Get('manifest', '-') then Exit(FOutdated.Objects[I]);
end;

{ "Lazarus 4.0 (FPC 3.2.2)", or the build's own name when two share that. }
function TPcwMainForm.TargetText(B: TBuild): string;
var
  I, Same: integer;
  Other: TBuild;
begin
  if B = nil then Exit('');
  if B.Directory = '' then
  begin
    if B.CompilerVersion <> '' then Result := 'FPC ' + B.CompilerVersion
    else
      Result := B.Name;
  end
  else
  begin
    Result := 'Lazarus ' + B.Version;
    if B.CompilerVersion <> '' then Result := Result + ' (FPC ' + B.CompilerVersion + ')';
  end;
  Same := 0;
  for I := 0 to FBuilds.Count - 1 do
  begin
    Other := TBuild(FBuilds[I]);
    if ((Other.Directory = '') = (B.Directory = '')) and (Other.Version = B.Version) and (Other.CompilerVersion = B.CompilerVersion) then Inc(Same);
  end;
  if Same > 1 then Result := B.Name;
end;

{ Pictures are optional: a missing one leaves its place empty. }
function TPcwMainForm.LoadPicture(Image: TImage; const ResName: string): boolean;
begin
  Result := FindResource(HInstance, ResName, RT_RCDATA) <> 0;
  if Result then Image.Picture.LoadFromResourceName(HInstance, ResName, TPortableNetworkGraphic);
end;

procedure TPcwMainForm.AddLog(const S: string);
begin
  // Control characters are shown as codes, as on the command line.
  Log.Lines.Add(Printable(S, True));
  Log.SelStart := Length(Log.Text);
end;

{ A notice across the top of the content with buttons to answer it. }
procedure TPcwMainForm.Ask(const Message: string; Kind: TMsgDlgType; const Buttons: array of const; const Key: string);
begin
  if NoticeBar.Has(Key) then NoticeBar.Hide(Key);
  NoticeBar.ShowQuestion(Message, Kind, Buttons, Key);
  QueueNoticeChanged;
end;

procedure TPcwMainForm.Tell(const Message: string; Kind: TMsgDlgType; const Key: string);
begin
  if NoticeBar.Has(Key) then NoticeBar.Hide(Key);
  NoticeBar.Show(Message, Kind, [], Key);
  QueueNoticeChanged;
end;

procedure TPcwMainForm.QueueNoticeChanged;
begin
  if FNoticeQueued then Exit;
  FNoticeQueued := True;
  Application.QueueAsyncCall(@NoticeChanged, 0);
end;

{ The notices lie over NoticeSpace: it is given their height, so they push
  the content down and cover nothing. }
procedure TPcwMainForm.NoticeChanged(Data: PtrInt);
var
  I, Bottom: integer;
  C: TControl;
begin
  FNoticeQueued := False;
  Bottom := 0;
  for I := 0 to ContentPanel.ControlCount - 1 do
  begin
    C := ContentPanel.Controls[I];
    if C.Visible and (C.ClassName = 'TInfoBarStrip') then Bottom := Max(Bottom, C.Top + C.Height);
  end;
  if Bottom > 0 then Inc(Bottom, Scale96ToFont(8));
  if NoticeSpace.Height <> Bottom then NoticeSpace.Height := Bottom;
end;

procedure TPcwMainForm.ContentResize(Sender: TObject);
begin
  QueueNoticeChanged;
end;

procedure TPcwMainForm.NoticeAnswer(Sender: TObject; const Key: string; Answer: TModalResult);
begin
  QueueNoticeChanged;
  if (Key = 'nosite') and (Answer = mrYes) then SitesClick(nil)
  else if (Key = 'updates') and (Answer = mrYes) then UpdateAllClick(nil)
  else if (Key = 'reports') and (Answer = mrYes) then SitesClick(nil)
  else if ((Key = 'failed') and (Answer = mrYes)) or ((Key = 'reports') and (Answer = mrNo)) then
  begin
    Log.SetFocus;
    Log.SelStart := Length(Log.Text);
  end
  else if (Key = 'install') and (Answer = mrYes) then RunInstall(FInstallAsk.Entry, FInstallAsk.Title, FInstallAsk.Compile, False)
  else if (Key = 'remove') and (Answer = mrYes) then RunRemove(FRemoveAsk.Entry, FRemoveAsk.Title)
  else if Key = 'closing' then
  begin
    FClosing := False;
    UpdateControls;
  end;
end;

procedure TPcwMainForm.ReportError(const Message: string);
begin
  AddLog('Error: ' + Message);
  Ask(FirstLine(Message), mtError, [mrYes, 'Show log'], 'failed');
end;

function TPcwMainForm.NewJob(Kind: TPcwJobKind): TPcwJob;
begin
  Result := TPcwJob.Create(Kind);
  Result.Options := Default(TInstallOptions);
  if not (Kind in [jkRescan, jkReadme, jkPictures]) then Result.Build := CopyBuild(SelectedBuild);
  Result.Target := TargetText(SelectedBuild);
end;

procedure TPcwMainForm.Start(Job: TPcwJob);
begin
  if not Job.Light then
  begin
    Inc(FPending);
    NoticeBar.Hide('failed');
    NoticeBar.Hide('reports');
    QueueNoticeChanged;
  end;
  FWorker.Add(Job);
  UpdateControls;
end;

procedure TPcwMainForm.JobDone(Job: TPcwJob);
var
  Current: TBuild;
  I, N: integer;
  R: TPcwReadme;
begin
  if not Job.Light then Dec(FPending);
  if Job.Kind = jkReadme then
  begin
    N := FReadmeAsked.IndexOf(Job.Entry);
    if N >= 0 then FReadmeAsked.Delete(N);
    if Job.Error = '' then
    begin
      R := TPcwReadme.Create;
      R.Markdown := Job.Markdown;
      R.Address := Job.Address;
      FReadmes.AddObject(Job.Entry, R);
    end
    else
      AddLog('Error: ' + Job.Error);
    if (FSelected <> nil) and (FSelected.Identity = Job.Entry) then
      if Job.Error = '' then ShowReadme
      else
      begin
        ReadmePage.Visible := False;
        ReadmeNote.Visible := True;
        ReadmeNote.Caption := 'The README could not be read: ' + FirstLine(Job.Error);
      end;
    Exit;
  end;
  if Job.Kind = jkPictures then
  begin
    FPicturesQueued := False;
    // An address that gave nothing is remembered too, so it is not asked for again.
    for I := 0 to Job.Addresses.Count - 1 do
      if FPictures.IndexOf(Job.Addresses[I]) < 0 then
      begin
        N := Job.Pictures.IndexOf(Job.Addresses[I]);
        if N >= 0 then
        begin
          FPictures.AddObject(Job.Addresses[I], Job.Pictures.Objects[N]);
          Job.Pictures.Objects[N] := nil;
        end
        else
          FPictures.AddObject(Job.Addresses[I], nil);
      end;
    ShowReadme;
    Exit;
  end;
  FUnsent := Job.Unsent;
  if Job.Kind = jkRefresh then LoadCatalog;
  if Job.Builds <> nil then
  begin
    Current := SelectedBuild;
    if Current <> nil then FWantedBuild := Current.ID;
    FBuilds.Free;
    FBuilds := Job.Builds;
    Job.Builds := nil;
    // A build just added becomes the chosen one.
    if (Job.Kind in [jkAddBuild, jkAddIni]) and (Job.Error = '') then
      for I := 0 to FBuilds.Count - 1 do
        if (TBuild(FBuilds[I]).Source = SourceByHand) and ((Job.Name = '') or (TBuild(FBuilds[I]).Name = Job.Name)) then
          FWantedBuild := TBuild(FBuilds[I]).ID;
    ShowBuilds;
    if FBuilds.Count = 0 then AddLog('No Lazarus build or compiler was found.')
    else
      AddLog('Found ' + Plural(FBuilds.Count, 'installation', 'installations') + '.');
  end
  else
  begin
    Current := SelectedBuild;
    if (Job.Known <> nil) and (Current <> nil) and (Job.Build <> nil) and (Current.Identity = Job.Build.Identity) then
    begin
      // The versions the installation gave when it was asked.
      if Job.Build.Asked and not Current.Asked then
      begin
        Current.Asked := True;
        Current.Version := Job.Build.Version;
        Current.CompilerVersion := Job.Build.CompilerVersion;
        Current.CompilerCPU := Job.Build.CompilerCPU;
        Current.CompilerOS := Job.Build.CompilerOS;
        BuildMenu;
        ApplyFilter;
      end;
      FKnown.Free;
      FKnown := Job.Known;
      Job.Known := nil;
      FInstalled.Free;
      FInstalled := Job.Installed;
      Job.Installed := nil;
      FOutdated.Free;
      FOutdated := Job.Outdated;
      Job.Outdated := nil;
    end;
  end;
  ShowInstalled;
  ShowDetail;
  CatalogList.Invalidate;
  UpdateControls;
  if Job.Error <> '' then
  begin
    if Job.Declined and (Job.DeclinedWhat = 'sources') then AddLog('Canceled: the entries listed were not allowed. Nothing was fetched.')
    else if Job.Declined then AddLog('Canceled: the build commands were not allowed. Nothing was linked or compiled.')
    else
      ReportError(Job.Error);
  end
  else
    case Job.Kind of
      jkRefresh:
      begin
        AddLog('The catalog lists ' + Plural(FCatalog.Entries.Count, 'package', 'packages') + '.');
        // Entries the engine could not use, each with its reason.
        for I := 0 to FCatalog.Skipped.Count - 1 do AddLog('Left out: ' + Copy(FCatalog.Skipped[I], Pos(#9, FCatalog.Skipped[I]) + 1, MaxInt));
        if FCatalog.Skipped.Count = 0 then NoticeToast.Show('The catalog lists ' + Plural(FCatalog.Entries.Count, 'package', 'packages') + '.')
        else
          NoticeToast.Show('The catalog lists ' + Plural(FCatalog.Entries.Count, 'package', 'packages') + '. ' + IntToStr(FCatalog.Skipped.Count) + ' left out, see the log.');
      end;
      jkInstall:
      begin
        AddLog('Done.');
        if (Job.Build <> nil) and (Job.Build.Directory = '') then NoticeToast.Show(Job.Title + ' added to the compiler paths of ' + Job.Target)
        else if Job.Options.InstallIDE then NoticeToast.Show(Job.Title + ' installed into the IDE of ' + Job.Target)
        else if Job.Options.Compile then NoticeToast.Show(Job.Title + ' installed into ' + Job.Target + ' and compiled')
        else
          NoticeToast.Show(Job.Title + ' installed into ' + Job.Target);
      end;
      jkUpdate:
      begin
        AddLog('Done.');
        NoticeToast.Show('Updated.');
      end;
      jkRemove:
      begin
        AddLog('Done.');
        if Job.Notes.Count = 0 then NoticeToast.Show(Job.Title + ' removed from ' + Job.Target);
      end;
      jkReport:
        if Job.Left = 0 then
        begin
          AddLog('Done.');
          NoticeToast.Show('Build reports sent.');
        end
        else
        begin
          AddLog(Plural(Job.Left, 'report was', 'reports were') + ' not sent and kept for later.');
          Ask(Plural(Job.Left, 'report was', 'reports were') + ' not sent and kept for later. Sending needs your API token for the site, set under Sites.',
            mtWarning, [mrYes, 'Sites...', mrNo, 'Show log'], 'reports');
        end;
      jkAddBuild, jkAddIni: if SelectedBuild <> nil then NoticeToast.Show('Added ' + SelectedBuild.Name + '.');
      else
        ;
    end;
  // Lazarus still links the package: its lazbuild cannot take a link away.
  if Job.Notes.Count > 0 then
    Tell(Job.Title + ' is still linked in ' + Job.Target + ', so its files are kept. Remove the link in Lazarus under Package, Package Links. Then press Remove again.',
      mtWarning, 'retained');
  // Newer releases are announced once per count.
  if (FOutdated <> nil) and (FOutdated.Count <> FToldUpdates) and not Busy then
  begin
    FToldUpdates := FOutdated.Count;
    NoticeBar.Hide('updates');
    if FOutdated.Count > 0 then Ask(Plural(FOutdated.Count, 'package', 'packages') + ' can be updated.', mtInformation, [mrYes, 'Update all'], 'updates');
    QueueNoticeChanged;
  end;
  if FClosing and not Busy then Close;
end;

{ Called by the worker, on the main thread, before lazbuild may run the
  commands that package files name. }
function TPcwMainForm.ConfirmCommands(Commands: TJSONArray): boolean;
var
  Body: string;
  I: integer;
  O: TJSONObject;
begin
  Body := 'Compiling runs what these package files name:' + LineEnding;
  // What needs permission first, then the options that are only shown.
  for I := 0 to Commands.Count - 1 do
  begin
    O := Commands.Objects[I];
    if not O.Get('consent', False) then Continue;
    Body := Body + LineEnding + Printable(O.Get('package', '')) + ', ' + O.Get('what', '') + ':' + LineEnding + '    ' + Printable(O.Get('text', '')) + LineEnding;
  end;
  for I := 0 to Commands.Count - 1 do
  begin
    O := Commands.Objects[I];
    if O.Get('consent', False) then Continue;
    Body := Body + LineEnding + Printable(O.Get('package', '')) + ', ' + O.Get('what', '') + ' (shown, not asked about):' + LineEnding +
      '    ' + Printable(O.Get('text', '')) + LineEnding;
  end;
  Body := Body + LineEnding + 'A build command and a compiler program run with your rights. Build macros can add any compiler option. ' +
    'Allow them only if you trust these packages.';
  Result := QuestionDlg(ProductName, Body, mtWarning, [mrYes, 'Run them and compile', mrCancel, 'Cancel', 'IsDefault'], 0) = mrYes;
end;

{ Called by the worker, on the main thread, before anything is fetched
  for entries the site has not reviewed or that come from another site. }
function TPcwMainForm.ConfirmSources(Items: TJSONArray): boolean;
var
  Body: string;
  I: integer;
  O: TJSONObject;
begin
  Body := 'This install also fetches:' + LineEnding;
  for I := 0 to Items.Count - 1 do
  begin
    O := Items.Objects[I];
    Body := Body + LineEnding + Printable(O.Get('name', '')) + ': ' + O.Get('reason', '') + LineEnding + '    ' +
      Printable(O.Get('site', '') + '|' + O.Get('key', '')) + LineEnding;
  end;
  Body := Body + LineEnding + 'Fetch them only if you trust where they come from.';
  Result := QuestionDlg(ProductName, Body, mtWarning, [mrYes, 'Fetch and install', mrCancel, 'Cancel', 'IsDefault'], 0) = mrYes;
end;

{ Reads the cached index of every site into the window's own catalog. }
procedure TPcwMainForm.LoadCatalog;
var
  Sites: TStringList;
  S: string;
begin
  FSelected := nil;
  FShown.Clear;
  CatalogList.Items.Clear;
  FreeAndNil(FCatalog);
  FCatalog := TCatalog.Create;
  Sites := LoadSites;
  try
    FSiteCount := Sites.Count;
    for S in Sites do
    try
      FCatalog.LoadCache(S);
    except
      on E: Exception do AddLog('Error: ' + S + ': ' + E.Message);
    end;
  finally
    Sites.Free;
  end;
  if FSiteCount > 0 then
  begin
    NoticeBar.Hide('nosite');
    QueueNoticeChanged;
  end;
  ApplyFilter;
end;

procedure TPcwMainForm.ApplyFilter;
var
  Found: TFPList;
  I, N, Works: integer;
  Keep: string;
  E: TCatalogEntry;
  B: TBuild;
  State: TTestedState;
begin
  Keep := '';
  if FSelected <> nil then Keep := FSelected.Identity;
  FSelected := nil;
  B := SelectedBuild;
  FUpdating := True;
  try
    // Until a view is chosen: what works, once enough entries are reported to.
    if not FFilterChosen and (B <> nil) then
    begin
      Works := 0;
      for I := 0 to FCatalog.Entries.Count - 1 do
      begin
        E := TCatalogEntry(FCatalog.Entries[I]);
        if (E.Offered or UnreviewedCheck.Checked) and (TestedWith(E, B, FWidgetset).State = tsWorks) then Inc(Works);
      end;
      if Works >= EnoughReports then TestedCombo.ItemIndex := FilterWorks
      else
        TestedCombo.ItemIndex := FilterAll;
    end;
    FShown.Clear;
    Found := FCatalog.Search(SearchEdit.Text);
    try
      for I := 0 to Found.Count - 1 do
      begin
        E := TCatalogEntry(Found[I]);
        if not (E.Offered or UnreviewedCheck.Checked) then Continue;
        if TestedCombo.ItemIndex <> FilterAll then
        begin
          State := TestedWith(E, B, FWidgetset).State;
          if (TestedCombo.ItemIndex = FilterWorks) and (State <> tsWorks) then Continue;
          if (TestedCombo.ItemIndex = FilterUntested) and (State <> tsUntested) then Continue;
          if (TestedCombo.ItemIndex = FilterFails) and (State <> tsFails) then Continue;
        end;
        FShown.Add(E);
      end;
    finally
      Found.Free;
    end;
    case SortCombo.ItemIndex of
      1: FShown.Sort(@ByRating);
      2: FShown.Sort(@ByStars);
      3: FShown.Sort(@ByRelease);
      else
        FShown.Sort(@ByName);
    end;
    CatalogList.Items.BeginUpdate;
    try
      CatalogList.Items.Clear;
      N := -1;
      for I := 0 to FShown.Count - 1 do
      begin
        CatalogList.Items.Add(TCatalogEntry(FShown[I]).Name);
        if TCatalogEntry(FShown[I]).Identity = Keep then N := I;
      end;
    finally
      CatalogList.Items.EndUpdate;
    end;
    if N >= 0 then
    begin
      FSelected := TCatalogEntry(FShown[N]);
      CatalogList.ItemIndex := N;
    end;
  finally
    FUpdating := False;
  end;
  // Nothing to explore yet: one prompt instead of an empty list and detail.
  EmptyPanel.Visible := FCatalog.Entries.Count = 0;
  BodyPanel.Visible := FCatalog.Entries.Count > 0;
  AddSiteButton.Visible := FSiteCount = 0;
  if FSiteCount = 0 then EmptyLabel.Caption := 'Add a catalog site to see the packages it lists.'
  else
    EmptyLabel.Caption := 'The catalog has not been read yet. Press Refresh.';
  ListEmptyLabel.Visible := FShown.Count = 0;
  CatalogList.Visible := FShown.Count > 0;
  if Trim(SearchEdit.Text) <> '' then ListEmptyLabel.Caption := 'No package matches the search.'
  else if TestedCombo.ItemIndex <> FilterAll then ListEmptyLabel.Caption := 'No package in this view. Choose "All" above.'
  else
    ListEmptyLabel.Caption := 'Every package here is waiting for review. Check the box below to list them.';
  N := 0;
  for I := 0 to FCatalog.Entries.Count - 1 do
    if TCatalogEntry(FCatalog.Entries[I]).Offered or UnreviewedCheck.Checked then Inc(N);
  if FShown.Count = N then CountLabel.Caption := Plural(N, 'package', 'packages')
  else
    CountLabel.Caption := IntToStr(FShown.Count) + ' of ' + IntToStr(N);
  ShowDetail;
  UpdateControls;
end;

procedure TPcwMainForm.ShowBuilds;
var
  I, N: integer;
begin
  N := -1;
  for I := 0 to FBuilds.Count - 1 do
    if TBuild(FBuilds[I]).ID = FWantedBuild then N := I;
  // Nothing remembered: a Lazarus build before a compiler alone.
  if N < 0 then
    for I := FBuilds.Count - 1 downto 0 do
      if TBuild(FBuilds[I]).Directory <> '' then N := I;
  if (N < 0) and (FBuilds.Count > 0) then N := 0;
  FCurrent := N;
  BuildChosen;
end;

{ The menu of the split buttons: every installation, then the commands. }
procedure TPcwMainForm.BuildMenu;
var
  I: integer;
  B: TBuild;

  function Add(const Words: string; Handler: TNotifyEvent): TMenuItem;
  begin
    Result := TMenuItem.Create(TargetMenu);
    Result.Caption := Words;
    Result.OnClick := Handler;
    TargetMenu.Items.Add(Result);
  end;

begin
  TargetMenu.Items.Clear;
  for I := 0 to FBuilds.Count - 1 do
  begin
    B := TBuild(FBuilds[I]);
    with Add('', @TargetItemClick) do
    begin
      if B.Directory = '' then Caption := TargetText(B) + ', compiler only'
      else if (B.Name <> TargetText(B)) and (B.Name <> 'Lazarus ' + B.Version) then Caption := TargetText(B) + Dot + B.Name
      else
        Caption := TargetText(B);
      Hint := BuildHint(B);
      Tag := I;
      Checked := I = FCurrent;
    end;
  end;
  if FBuilds.Count > 0 then Add('-', nil);
  Add('Add a Lazarus build...', @AddBuildClick);
  Add('Add from an fpcupdeluxe.ini...', @AddIniClick);
  Add('Rescan this computer', @RescanClick);
  Add('Manage installations...', @ManageClick);
end;

{ The chosen installation changed: what it holds is read again. }
procedure TPcwMainForm.BuildChosen;
var
  B: TBuild;
  Job: TPcwJob;
begin
  B := SelectedBuild;
  FWidgetset := '';
  if (B <> nil) and (B.Directory <> '') then FWidgetset := B.DefaultWidgetset;
  FreeAndNil(FKnown);
  FreeAndNil(FInstalled);
  FreeAndNil(FOutdated);
  FToldUpdates := -1;
  NoticeBar.Hide('updates');
  QueueNoticeChanged;
  BuildMenu;
  ShowInstalled;
  ApplyFilter;
  if FManage <> nil then FManage.ShowList(FBuilds, Busy);
  if B <> nil then
  begin
    try
      Geometry.WriteString('Installation', B.ID);
    except
      on E: Exception do AddLog('Error: ' + E.Message);
    end;
    Job := NewJob(jkState);
    Job.Ask := FAskChosen;
    FAskChosen := False;
    Start(Job);
  end
  else
    UpdateControls;
end;

procedure TPcwMainForm.TargetItemClick(Sender: TObject);
begin
  if TMenuItem(Sender).Tag = FCurrent then Exit;
  FCurrent := TMenuItem(Sender).Tag;
  // The user picked it, so its programs may be asked for their versions.
  FAskChosen := True;
  BuildChosen;
end;

procedure TPcwMainForm.TargetClick(Sender: TObject);
var
  P: TPoint;
begin
  P := TControl(Sender).ClientToScreen(Point(0, TControl(Sender).Height));
  TargetMenu.PopUp(P.X, P.Y);
end;

procedure TPcwMainForm.RescanClick(Sender: TObject);
begin
  if Busy then Exit;
  AddLog('Looking for Lazarus builds and compilers.');
  Start(NewJob(jkRescan));
end;

procedure TPcwMainForm.AddBuildClick(Sender: TObject);
var
  Job: TPcwJob;
  Directory, Config, BuildName: string;
begin
  if Busy or not AskBuild(Self, Directory, Config, BuildName) then Exit;
  Job := NewJob(jkAddBuild);
  Job.Directory := Directory;
  Job.Config := Config;
  Job.Name := BuildName;
  AddLog('Add the build in ' + Directory + '.');
  Start(Job);
end;

procedure TPcwMainForm.AddIniClick(Sender: TObject);
var
  Job: TPcwJob;
begin
  if Busy then Exit;
  if IniDialog.InitialDir = '' then IniDialog.InitialDir := GetUserDir;
  if not IniDialog.Execute then Exit;
  Job := NewJob(jkAddIni);
  Job.Directory := IniDialog.FileName;
  AddLog('Add the build that ' + IniDialog.FileName + ' names.');
  Start(Job);
end;

procedure TPcwMainForm.RemoveBuildClick(Sender: TObject);
var
  B: TBuild;
begin
  // Sender is the build, passed on by the installations dialog.
  B := TBuild(Sender);
  if Busy or (B = nil) or (B.Source <> SourceByHand) then Exit;
  try
    if not RemoveBuildByHand(B.Name) then raise EPkgError.Create('No build added by hand has the name ' + B.Name);
    AddLog('Removed "' + B.Name + '" from the list. Its folders are kept.');
  except
    on E: Exception do ReportError(E.Message);
  end;
  Start(NewJob(jkRescan));
end;

procedure TPcwMainForm.ManageClick(Sender: TObject);
begin
  FManage := TPcwBuildsForm.Create(Self);
  try
    FManage.OnAdd := @AddBuildClick;
    FManage.OnAddIni := @AddIniClick;
    FManage.OnRescan := @RescanClick;
    FManage.OnRemove := @RemoveBuildClick;
    FManage.ShowList(FBuilds, Busy);
    FManage.ShowModal;
  finally
    FreeAndNil(FManage);
  end;
end;

procedure TPcwMainForm.SitesClick(Sender: TObject);
begin
  if Busy or not EditSites(Self) then Exit;
  LoadCatalog;
  if FSiteCount > 0 then RefreshClick(nil)
  else
    Ask('No catalog site yet. A site lists the packages you can install.', mtInformation, [mrYes, 'Add a catalog site...'], 'nosite');
end;

procedure TPcwMainForm.RefreshClick(Sender: TObject);
begin
  if Busy then Exit;
  if FSiteCount = 0 then
  begin
    SitesClick(nil);
    Exit;
  end;
  AddLog('Read the catalog.');
  Start(NewJob(jkRefresh));
end;

procedure TPcwMainForm.SearchChange(Sender: TObject);
begin
  SearchTimer.Enabled := False;
  SearchTimer.Enabled := True;
end;

procedure TPcwMainForm.SearchTimerTimer(Sender: TObject);
begin
  SearchTimer.Enabled := False;
  ApplyFilter;
end;

procedure TPcwMainForm.FilterChange(Sender: TObject);
begin
  if FUpdating then Exit;
  if Sender = TestedCombo then FFilterChosen := True;
  ApplyFilter;
end;

{ The "?" buttons say their hint in the notice bar too, for the keyboard. }
procedure TPcwMainForm.HelpClick(Sender: TObject);
begin
  Tell(TControl(Sender).Hint, mtInformation, 'help');
end;

function TPcwMainForm.TextHeightOf(FontHeight: integer; Style: TFontStyles): integer;
var
  Bitmap: TBitmap;
begin
  Bitmap := TBitmap.Create;
  try
    Bitmap.Canvas.Font.Assign(Font);
    if FontHeight <> 0 then Bitmap.Canvas.Font.Height := FontHeight;
    Bitmap.Canvas.Font.Style := Style;
    Result := Bitmap.Canvas.TextHeight('Ag');
  finally
    Bitmap.Free;
  end;
end;

{ Three lines: name, summary, badges. }
function TPcwMainForm.RowHeight: integer;
begin
  Result := Scale96ToFont(9) + TextHeightOf(0, [fsBold]) + Scale96ToFont(2) + TextHeightOf(0, []) + Scale96ToFont(7) + TextHeightOf(-Scale96ToFont(11), []) +
    Scale96ToFont(4) + Scale96ToFont(10);
end;

procedure TPcwMainForm.CatalogListDrawItem(Control: TWinControl; Index: integer; ARect: TRect; State: TOwnerDrawState);
var
  E: TCatalogEntry;
  C: TCanvas;
  Selected: boolean;
  Back, Fore, Muted: TColor;
  Pad, X, Y, Right, W, H, Built, Failed: integer;
  Words: string;
  Info: TTestedInfo;

  procedure Pill(const Caption: string; Base: TColor);
  var
    Box: TRect;
  begin
    W := C.TextWidth(Caption) + Scale96ToFont(16);
    if X + W > Right then Exit;
    Box := Rect(X, Y, X + W, Y + H);
    if Selected then
    begin
      C.Brush.Color := Mix(Back, Fore, 0.2);
      C.Font.Color := Fore;
    end
    else
    begin
      C.Brush.Color := Mix(clWindow, Base, 0.16);
      C.Font.Color := Mix(clWindowText, Base, 0.7);
    end;
    C.Pen.Color := C.Brush.Color;
    C.Brush.Style := bsSolid;
    C.RoundRect(Box, H, H);
    C.Brush.Style := bsClear;
    C.TextOut(X + Scale96ToFont(8), Y + (H - C.TextHeight(Caption)) div 2, Caption);
    Inc(X, W + Scale96ToFont(6));
  end;

begin
  if (Index < 0) or (Index >= FShown.Count) then Exit;
  E := TCatalogEntry(FShown[Index]);
  C := CatalogList.Canvas;
  Selected := odSelected in State;
  if Selected then
  begin
    Back := clHighlight;
    Fore := clHighlightText;
    Muted := Mix(clHighlightText, clHighlight, 0.25);
  end
  else
  begin
    Back := clWindow;
    Fore := clWindowText;
    Muted := Mix(clWindowText, clWindow, 0.42);
  end;
  C.Brush.Style := bsSolid;
  C.Brush.Color := Back;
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
  // The rating at the right of the first line.
  if E.Rating <> '' then
  begin
    Words := Star + ' ' + E.Rating;
    if Selected then C.Font.Color := Fore
    else
      C.Font.Color := Mix(clWindowText, AmberBase, 0.8);
    W := C.TextWidth(Words);
    C.TextOut(Right - W, Y, Words);
    Dec(Right, W + Scale96ToFont(10));
  end;
  C.Font.Style := [fsBold];
  C.Font.Color := Fore;
  Words := Fit(C, E.Name, Right - X);
  C.TextOut(X, Y, Words);
  W := C.TextWidth(Words) + Scale96ToFont(8);
  H := C.TextHeight('Ag');
  C.Font.Style := [];
  C.Font.Color := Muted;
  Words := VersionText(E);
  if (Words <> '') and (X + W + C.TextWidth(Words) <= Right) then C.TextOut(X + W, Y, Words);
  Inc(Y, H + Scale96ToFont(2));
  Right := ARect.Right - Pad;
  C.TextOut(X, Y, Fit(C, E.Summary, Right - X));
  Inc(Y, C.TextHeight('Ag') + Scale96ToFont(7));
  C.Font.Height := -Scale96ToFont(11);
  H := C.TextHeight('Ag') + Scale96ToFont(4);
  if SelectedBuild <> nil then
  begin
    Info := TestedWith(E, SelectedBuild, FWidgetset);
    case Info.State of
      tsWorks: Pill('works with yours', GreenBase);
      tsFails: Pill('fails with yours', RedBase);
      else
        Pill('not tested with yours', clGrayText);
    end;
  end;
  CountSetups(E, Built, Failed);
  // The short forms when the long ones would push a badge out of the row.
  Words := '';
  if Built > 0 then Words := 'builds on ' + Plural(Built, 'setup', 'setups');
  W := 0;
  if Built > 0 then Inc(W, C.TextWidth(Words) + Scale96ToFont(22));
  if Failed > 0 then Inc(W, C.TextWidth('fails on ' + IntToStr(Failed)) + Scale96ToFont(22));
  if not E.Offered then Inc(W, C.TextWidth('not reviewed') + Scale96ToFont(22));
  if X + W > Right + Scale96ToFont(6) then
  begin
    if Built > 0 then Pill(IntToStr(Built) + ' built', GreenBase);
    if Failed > 0 then Pill(IntToStr(Failed) + ' failed', RedBase);
  end
  else
  begin
    if Built > 0 then Pill(Words, GreenBase);
    if Failed > 0 then Pill('fails on ' + IntToStr(Failed), RedBase);
  end;
  if not E.Offered then Pill('not reviewed', clGrayText);
  C.Brush.Style := bsSolid;
end;

procedure TPcwMainForm.CatalogListSelect(Sender: TObject; User: boolean);
var
  N: integer;
begin
  if FUpdating then Exit;
  N := CatalogList.ItemIndex;
  if (N >= 0) and (N < FShown.Count) then FSelected := TCatalogEntry(FShown[N])
  else
    FSelected := nil;
  NoticeBar.Hide('install');
  QueueNoticeChanged;
  ShowDetail;
  UpdateControls;
end;

{ A click on the first row of a list that was just filled again is not
  reported as a selection change by every widgetset. }
procedure TPcwMainForm.CatalogListMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: integer);
var
  N: integer;
begin
  if Button <> mbLeft then Exit;
  N := CatalogList.ItemAtPos(Point(X, Y), True);
  if (N < 0) or (N >= FShown.Count) or (FSelected = TCatalogEntry(FShown[N])) then Exit;
  CatalogList.ItemIndex := N;
  CatalogListSelect(CatalogList, True);
end;

procedure TPcwMainForm.CatalogListDblClick(Sender: TObject);
begin
  if PrimaryButton.Enabled then StartInstall(False, False, True);
end;

procedure TPcwMainForm.CatalogListKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
begin
  if (Key = VK_RETURN) and (Shift = []) then
  begin
    Key := 0;
    CatalogListDblClick(nil);
  end;
end;

procedure TPcwMainForm.AddLine(Indent: integer; Mark: TPcwMark; Bold: boolean; const Body, Note: string);
var
  N: integer;
begin
  N := Length(FLines);
  SetLength(FLines, N + 1);
  FLines[N].Indent := Indent;
  FLines[N].Mark := Mark;
  FLines[N].Bold := Bold;
  FLines[N].Body := Body;
  FLines[N].Dim := Note;
end;

function TPcwMainForm.LineHeight: integer;
begin
  Result := TextHeightOf(0, []) + Scale96ToFont(6);
end;

procedure TPcwMainForm.ShowDetail;
var
  E: TCatalogEntry;
  B: TBuild;
  P: TCatalogPackage;
  R: TRequirement;
  I: integer;
  S, Needs: string;
  CompilerOnly: boolean;
begin
  SetLength(FLines, 0);
  E := FSelected;
  B := SelectedBuild;
  DetailEmpty.Visible := E = nil;
  DetailHeader.Visible := E <> nil;
  DetailPages.Visible := E <> nil;
  if E = nil then
  begin
    LayoutDetail;
    Exit;
  end;
  if E.Title <> '' then DetailTitle.Caption := E.Title
  else
    DetailTitle.Caption := E.Name;
  SummaryLabel.Caption := E.Summary;
  S := ReleaseText(E);
  // Some entries carry a whole copyright line as their license.
  if Length(E.License) > 28 then S := 'License: ' + TrimRight(Copy(E.License, 1, 25)) + '...' + Dot + S
  else if E.License <> '' then S := 'License: ' + E.License + Dot + S;
  MetaLabel.Caption := S;
  RatingLabel.Caption := RatingText(E);
  PageLink.Visible := (E.Page <> '') or (E.URL <> '');
  RateLink.Visible := E.Page <> '';
  CompilerOnly := (B <> nil) and (B.Directory = '');
  if FInstalled <> nil then
    for I := 0 to FInstalled.Count - 1 do
      if (FInstalled.Objects[I].Get('site', '') = E.Site) and (FInstalled.Objects[I].Get('key', '') = E.Key) then
      begin
        if FInstalled.Objects[I].Get('commit', '') = E.Commit then S := 'this release'
        else
          S := 'commit ' + Copy(FInstalled.Objects[I].Get('commit', ''), 1, 12);
        AddLine(0, pmGood, False, 'Installed in ' + TargetText(B), S);
        Break;
      end;
  if not E.Offered then AddLine(0, pmNone, False, 'Not reviewed by the site yet', 'listed because you asked for those too');
  AddLine(0, pmNone, True, 'Packages', '');
  if E.Packages.Count = 0 then AddLine(1, pmNone, False, '', 'This entry has no package file.');
  for I := 0 to E.Packages.Count - 1 do
  begin
    P := TCatalogPackage(E.Packages[I]);
    AddLine(1, pmNone, False, P.Name + ' ' + P.Version, KindName(P.Kind));
    for R in P.Requires do
    begin
      Needs := R.Name;
      if R.Minimum <> '' then Needs := Needs + ' ' + R.Minimum + ' or newer';
      if FKnown = nil then AddLine(2, pmNone, False, 'needs ' + Needs, '')
      else
        case RequirementState(FCatalog, FKnown, R, CompilerOnly, E.Site) of
          rsPresent: AddLine(2, pmGood, False, Needs, 'in ' + TargetText(B));
          rsCatalog: AddLine(2, pmGood, False, Needs, 'in the catalog, installed with it');
          rsAmbiguous: AddLine(2, pmBad, False, Needs, 'offered by more than one site');
          else
            AddLine(2, pmBad, False, Needs, 'missing');
        end;
    end;
  end;
  LayoutDetail;
  DetailBoxResize(nil);
  DetailPaint.Invalidate;
  ShowTested;
  ShowReadme;
end;

{ Places the title, the summary and the buttons.  The buttons take a
  second row when the panel is too narrow for one. }
procedure TPcwMainForm.LayoutDetail;
var
  W, X, Y, H, Gap, Line: integer;
  Bitmap: TBitmap;

  procedure Place(Button: TButton; Width: integer; Glue: boolean);
  begin
    if not Button.Visible then Exit;
    if not Glue and (X > 0) and (X + Width > W) then
    begin
      X := 0;
      Inc(Y, H + Scale96ToFont(8));
    end;
    Button.SetBounds(X, Y, Width, H);
    Inc(X, Width);
    if not Glue then Inc(X, Gap);
  end;

begin
  if not DetailHeader.Visible then Exit;
  W := DetailHeader.ClientWidth;
  Gap := Scale96ToFont(8);
  H := Scale96ToFont(34);
  Line := TextHeightOf(0, []);
  DetailTitle.SetBounds(0, 0, W, DetailTitle.Height);
  X := 0;
  Bitmap := TBitmap.Create;
  try
    Bitmap.Canvas.Font.Assign(Font);
    // One line for a short summary, two for a long one.
    if Bitmap.Canvas.TextWidth(SummaryLabel.Caption) <= W then SummaryLabel.SetBounds(0, DetailTitle.Height + Scale96ToFont(4), W, Line + Scale96ToFont(2))
    else
      SummaryLabel.SetBounds(0, DetailTitle.Height + Scale96ToFont(4), W, 2 * Line + Scale96ToFont(2));
    Y := SummaryLabel.Top + SummaryLabel.Height + Scale96ToFont(12);
    Bitmap.Canvas.Font.Style := [fsBold];
    // The primary button and its arrow are one unit.
    PrimaryButton.SetBounds(X, Y, Min(Bitmap.Canvas.TextWidth(PrimaryButton.Caption) + Scale96ToFont(40), W - Scale96ToFont(34)), H);
    Inc(X, PrimaryButton.Width);
    TargetButton.SetBounds(X + Scale96ToFont(1), Y, Scale96ToFont(32), H);
    Inc(X, Scale96ToFont(33) + Gap);
    Bitmap.Canvas.Font.Style := [];
    Place(CompileButton, Bitmap.Canvas.TextWidth(CompileButton.Caption) + Scale96ToFont(36), False);
    Place(IDEButton, Bitmap.Canvas.TextWidth(IDEButton.Caption) + Scale96ToFont(36), False);
  finally
    Bitmap.Free;
  end;
  DetailHeader.Height := Y + H + Scale96ToFont(12);
end;

procedure TPcwMainForm.DetailResize(Sender: TObject);
begin
  LayoutDetail;
end;

procedure TPcwMainForm.DetailPagesChange(Sender: TObject);
begin
  ShowReadme;
end;

procedure TPcwMainForm.DetailBoxResize(Sender: TObject);
begin
  DetailPaint.SetBounds(0, 0, Max(DetailBox.ClientWidth, Scale96ToFont(200)), Max(Length(FLines) * LineHeight + Scale96ToFont(12), DetailBox.ClientHeight));
end;

procedure TPcwMainForm.DetailPaintPaint(Sender: TObject);
var
  C: TCanvas;
  I, X, Y, H, Step, MarkWidth: integer;
begin
  C := DetailPaint.Canvas;
  C.Font.Assign(Font);
  C.Brush.Color := clWindow;
  C.FillRect(DetailPaint.ClientRect);
  C.Brush.Style := bsClear;
  H := LineHeight;
  Step := Scale96ToFont(20);
  MarkWidth := C.TextWidth(CheckMark + ' ');
  Y := Scale96ToFont(8);
  for I := 0 to High(FLines) do
  begin
    X := Scale96ToFont(12) + FLines[I].Indent * Step;
    case FLines[I].Mark of
      pmGood:
      begin
        C.Font.Color := Mix(clWindowText, GreenBase, 0.75);
        C.TextOut(X, Y, CheckMark);
        Inc(X, MarkWidth);
      end;
      pmBad:
      begin
        C.Font.Color := Mix(clWindowText, RedBase, 0.75);
        C.TextOut(X, Y, CrossMark);
        Inc(X, MarkWidth);
      end;
      else
        ;
    end;
    C.Font.Color := clWindowText;
    if FLines[I].Bold then C.Font.Style := [fsBold]
    else
      C.Font.Style := [];
    if FLines[I].Body <> '' then
    begin
      C.TextOut(X, Y, FLines[I].Body);
      Inc(X, C.TextWidth(FLines[I].Body) + Scale96ToFont(12));
    end;
    C.Font.Style := [];
    if FLines[I].Dim <> '' then
    begin
      C.Font.Color := Mix(clWindowText, clWindow, 0.42);
      C.TextOut(X, Y, FLines[I].Dim);
    end;
    Inc(Y, H);
  end;
end;

{ One row per reported environment, the chosen installation's in bold. }
procedure TPcwMainForm.ShowTested;
var
  E: TCatalogEntry;
  B: TBuild;
  Info: TTestedInfo;
  I, Row, Marked: integer;
  O, Env: TJSONObject;
begin
  E := FSelected;
  B := SelectedBuild;
  SetLength(FMatches, 0);
  TestedGrid.RowCount := 1;
  if (E = nil) or (E.Results = nil) or (E.Results.Count = 0) then
  begin
    TestedGrid.Visible := False;
    TestedEmpty.Visible := True;
    TestedLegend.Caption := '';
    Exit;
  end;
  Info := TestedWith(E, B, FWidgetset);
  Marked := 0;
  SetLength(FMatches, E.Results.Count + 1);
  for I := 0 to E.Results.Count - 1 do
  begin
    if not (E.Results[I] is TJSONObject) then Continue;
    O := TJSONObject(E.Results[I]);
    Row := TestedGrid.RowCount;
    TestedGrid.RowCount := Row + 1;
    FMatches[Row] := EnvironmentMatches(O.Find('environment'), B, FWidgetset, Info.Loose);
    if FMatches[Row] then Inc(Marked);
    if O.Find('environment') is TJSONObject then
    begin
      Env := TJSONObject(O.Find('environment'));
      TestedGrid.Cells[0, Row] := Env.Get('lazarus', '');
      TestedGrid.Cells[1, Row] := Env.Get('fpc', '');
      TestedGrid.Cells[2, Row] := Env.Get('os', '');
      TestedGrid.Cells[3, Row] := Env.Get('cpu', '');
      TestedGrid.Cells[4, Row] := Env.Get('widgetset', '');
    end
    else
      TestedGrid.Cells[0, Row] := EnvironmentText(O.Find('environment'));
    TestedGrid.Cells[5, Row] := IntToStr(O.Get('built', 0));
    TestedGrid.Cells[6, Row] := IntToStr(O.Get('failed', 0));
  end;
  TestedGrid.Visible := True;
  TestedEmpty.Visible := False;
  if B = nil then TestedLegend.Caption := ''
  else if Marked = 0 then TestedLegend.Caption := 'No report matches ' + TargetText(B) + ' yet.'
  else if Info.Loose then
    TestedLegend.Caption := 'No report has exactly ' + TargetText(B) + '. Rows in bold have the same major and minor versions.'
  else
    TestedLegend.Caption := 'Rows in bold match ' + TargetText(B) + '.';
  TestedGrid.Invalidate;
end;

procedure TPcwMainForm.TestedPrepare(Sender: TObject; aCol, aRow: integer; aState: TGridDrawState);
begin
  if aRow < 1 then Exit;
  // The grid is for reading: no row looks selected.
  TestedGrid.Canvas.Brush.Color := clWindow;
  TestedGrid.Canvas.Font.Color := clWindowText;
  if (aRow > High(FMatches)) or not FMatches[aRow] then Exit;
  TestedGrid.Canvas.Font.Style := [fsBold];
  TestedGrid.Canvas.Brush.Color := Mix(clWindow, GreenBase, 0.14);
end;

{ The README of the selected entry, asked for when its tab is first shown. }
procedure TPcwMainForm.ShowReadme;
var
  E: TCatalogEntry;
  N: integer;
  R: TPcwReadme;
  Job: TPcwJob;
begin
  E := FSelected;
  if (E = nil) or (DetailPages.ActivePage <> ReadmeTab) then Exit;
  N := FReadmes.IndexOf(E.Identity);
  if N < 0 then
  begin
    ReadmePage.Visible := False;
    ReadmeNote.Visible := True;
    ReadmeNote.Caption := 'Reading the README.';
    ReadmeSource.Caption := '';
    if FReadmeAsked.IndexOf(E.Identity) >= 0 then Exit;
    FReadmeAsked.Add(E.Identity);
    Job := NewJob(jkReadme);
    Job.Entry := E.Identity;
    Job.Site := E.Site;
    Job.Key := E.Key;
    Job.ID := E.ID;
    Start(Job);
    Exit;
  end;
  R := TPcwReadme(FReadmes.Objects[N]);
  if Trim(R.Markdown) = '' then
  begin
    ReadmePage.Visible := False;
    ReadmeNote.Visible := True;
    ReadmeNote.Caption := 'The site has no README for this package.';
    ReadmeSource.Caption := '';
    Exit;
  end;
  ReadmeNote.Visible := False;
  ReadmePage.Visible := True;
  ReadmeSource.Caption := R.Address;
  ReadmeSource.Hint := 'Where the site read this README: ' + R.Address;
  ReadmePage.LoadMarkdown(R.Markdown, R.Address);
end;

procedure TPcwMainForm.PicturesChange(Sender: TObject);
begin
  ShowReadme;
end;

{ Links leave for the browser.  Nothing else in a README is followed. }
procedure TPcwMainForm.ReadmeLink(Sender: TObject; const Link: TInkLinkInfo; var Handled: boolean);
var
  Address: string;
begin
  Handled := True;
  if Copy(Link.Href, 1, 1) = '#' then
  begin
    ReadmePage.JumpToAnchor(Copy(Link.Href, 2, MaxInt));
    Exit;
  end;
  Address := LowerCase(Copy(Link.URL, 1, 8));
  if (Copy(Address, 1, 8) <> 'https://') and (Copy(Address, 1, 7) <> 'http://') then Exit;
  if not OpenURL(Link.URL) then AddLog('Could not open a browser. The link is ' + Link.URL);
end;

{ The page asks here for each picture.  Only https ones are fetched, and
  only with "Show pictures" checked.  Without one the page shows its text. }
procedure TPcwMainForm.ReadmeResource(Sender: TObject; const URL: string; Destination: TStream; var Handled: boolean);
var
  N: integer;
  Data: TStream;
begin
  if LowerCase(Copy(URL, 1, 8)) <> 'https://' then
  begin
    // Nothing is read from this computer or over plain http either.
    Handled := LowerCase(Copy(URL, 1, 5)) = 'file:';
    Exit;
  end;
  if not PicturesCheck.Checked then Exit;
  N := FPictures.IndexOf(URL);
  if N >= 0 then
  begin
    Data := TStream(FPictures.Objects[N]);
    if Data = nil then Exit;
    Data.Position := 0;
    Destination.CopyFrom(Data, 0);
    Handled := True;
    Exit;
  end;
  if FPicturesWanted.IndexOf(URL) < 0 then FPicturesWanted.Add(URL);
  if FPicturesQueued then Exit;
  FPicturesQueued := True;
  Application.QueueAsyncCall(@FetchPictures, 0);
end;

procedure TPcwMainForm.FetchPictures(Data: PtrInt);
var
  Job: TPcwJob;
begin
  if FPicturesWanted.Count = 0 then
  begin
    FPicturesQueued := False;
    Exit;
  end;
  Job := NewJob(jkPictures);
  Job.Addresses.Assign(FPicturesWanted);
  FPicturesWanted.Clear;
  Start(Job);
end;

procedure TPcwMainForm.PageLinkClick(Sender: TObject);
var
  Address: string;
begin
  if FSelected = nil then Exit;
  Address := FSelected.Page;
  if Address = '' then Address := FSelected.URL;
  if not OpenURL(Address) then AddLog('Could not open a browser. The page is at ' + Address);
end;

procedure TPcwMainForm.ShowInstalled;
var
  I: integer;
  Row, Newer: TJSONObject;
  Item: TListItem;
  Keep, Body, Line: string;
  B: TBuild;
  Chosen: integer;
begin
  B := SelectedBuild;
  Chosen := -1;
  Keep := '';
  if InstalledList.Selected <> nil then Keep := InstalledList.Selected.Caption;
  Body := '';
  InstalledList.Items.BeginUpdate;
  try
    InstalledList.Items.Clear;
    if FInstalled <> nil then
      for I := 0 to FInstalled.Count - 1 do
      begin
        Row := FInstalled.Objects[I];
        Item := InstalledList.Items.Add;
        Item.Caption := Row.Get('name', '');
        Item.SubItems.Add(Row.Get('version', ''));
        Item.SubItems.Add(Copy(Row.Get('commit', ''), 1, 12));
        Item.SubItems.Add(Row.Get('folder', ''));
        Newer := OutdatedRow(Row);
        if Newer = nil then Item.SubItems.Add('')
        else
        begin
          if Newer.Get('latest_tag', '') <> '' then Item.SubItems.Add(Newer.Get('latest_tag', ''))
          else
            Item.SubItems.Add('yes');
          if (Newer.Get('installed_tag', '') <> '') and (Newer.Get('latest_tag', '') <> '') then
            Line := Newer.Get('name', '') + ': ' + Newer.Get('installed_tag', '') + ' is installed, ' + Newer.Get('latest_tag', '') + ' is available.'
          else
            Line := Newer.Get('name', '') + ': a newer release is available.';
          if Pos(Line, Body) = 0 then
          begin
            if Body <> '' then Body := Body + LineEnding;
            Body := Body + Line;
          end;
        end;
        if Item.Caption = Keep then Chosen := I;
      end;
  finally
    InstalledList.Items.EndUpdate;
  end;
  if Chosen >= 0 then InstalledList.ItemIndex := Chosen;
  OutdatedLabel.Caption := Body;
  OutdatedLabel.Visible := Body <> '';
  InstalledEmpty.Visible := InstalledList.Items.Count = 0;
  InstalledList.Visible := InstalledList.Items.Count > 0;
  if B = nil then InstalledEmptyLabel.Caption := 'Choose an installation above to see what it holds.'
  else if FInstalled = nil then InstalledEmptyLabel.Caption := 'Reading what ' + TargetText(B) + ' holds.'
  else
    InstalledEmptyLabel.Caption := 'Nothing from the catalog is installed in ' + TargetText(B) + ' yet.';
  if (FInstalled = nil) or (FInstalled.Count = 0) then InstalledTab.Caption := 'Installed'
  else
    InstalledTab.Caption := 'Installed (' + IntToStr(FInstalled.Count) + ')';
end;

procedure TPcwMainForm.InstalledListSelect(Sender: TObject; Item: TListItem; Selected: boolean);
begin
  UpdateControls;
end;

{ The files column takes the width the others leave. }
procedure TPcwMainForm.ListResize(Sender: TObject);
var
  I, Rest: integer;
begin
  if InstalledList.Columns.Count < 5 then Exit;
  Rest := InstalledList.ClientWidth - Scale96ToFont(8);
  for I := 0 to InstalledList.Columns.Count - 1 do
    if I <> 3 then Dec(Rest, InstalledList.Columns[I].Width);
  InstalledList.Columns[3].Width := Max(Rest, Scale96ToFont(160));
end;

procedure TPcwMainForm.UpdateControls;
var
  B: TBuild;
  E: TCatalogEntry;
  Idle, Lazarus, Design, CanInstall: boolean;
  I: integer;
  Words: string;
begin
  B := SelectedBuild;
  E := FSelected;
  Idle := not Busy and not FClosing;
  Lazarus := (B <> nil) and (B.Directory <> '');
  CanInstall := Idle and (B <> nil) and (E <> nil) and (E.Packages.Count > 0);
  Design := False;
  if E <> nil then
    for I := 0 to E.Packages.Count - 1 do
      if TCatalogPackage(E.Packages[I]).Kind in [0, 1] then Design := True;
  SitesButton.Enabled := Idle;
  AddSiteButton.Enabled := Idle;
  RefreshButton.Enabled := Idle;
  if B = nil then Words := 'Choose where to install...'
  else if Lazarus then Words := 'Install into ' + TargetText(B)
  else
    Words := 'Add to compiler paths of ' + TargetText(B);
  if PrimaryButton.Caption <> Words then
  begin
    PrimaryButton.Caption := Words;
    if B = nil then PrimaryButton.Hint := 'Choose the Lazarus build or compiler that packages install into.'
    else if Lazarus then PrimaryButton.Hint := 'Download the package and add its link with that build''s own lazbuild. Nothing is compiled.' + LineEnding + BuildHint(B)
    else
      PrimaryButton.Hint := 'Download the package and write its unit paths to this program''s own fpc-units.cfg. Your fpc.cfg is not changed.' + LineEnding + BuildHint(B);
    CompileButton.Visible := (B = nil) or Lazarus;
    IDEButton.Visible := (B = nil) or Lazarus;
    LayoutDetail;
  end;
  PrimaryButton.Enabled := Idle and ((B = nil) or CanInstall);
  TargetButton.Enabled := Idle;
  CompileButton.Enabled := CanInstall and Lazarus;
  IDEButton.Enabled := CanInstall and Lazarus and Design;
  if B = nil then Words := 'Choose an installation...'
  else
    Words := TargetText(B) + '  ' + Arrow;
  InstalledTarget.Caption := Words;
  if B <> nil then InstalledTarget.Hint := BuildHint(B)
  else
    InstalledTarget.Hint := '';
  InstalledTarget.Enabled := Idle;
  UpdateButton.Enabled := Idle and (OutdatedRow(SelectedRow) <> nil);
  UpdateAllButton.Enabled := Idle and (FOutdated <> nil) and (FOutdated.Count > 0);
  RemoveButton.Enabled := Idle and (SelectedRow <> nil);
  ReportButton.Enabled := Idle and (FUnsent > 0);
  if FUnsent > 0 then ReportButton.Caption := 'Send build reports (' + IntToStr(FUnsent) + ')'
  else
    ReportButton.Caption := 'Send build reports';
  Progress.Visible := Busy;
  if Busy then Progress.Style := pbstMarquee
  else
    Progress.Style := pbstNormal;
  BusyImage.Visible := Busy and FHasBusyPicture;
  if FManage <> nil then FManage.ShowList(FBuilds, Busy);
end;

procedure TPcwMainForm.PrimaryClick(Sender: TObject);
begin
  if SelectedBuild = nil then TargetClick(PrimaryButton)
  else
    StartInstall(False, False, False);
end;

procedure TPcwMainForm.InstallClick(Sender: TObject);
begin
  StartInstall(Sender = CompileButton, Sender = IDEButton, False);
end;

{ Confirm asks first in the notice bar, as does an entry the site has not
  reviewed.  An IDE install always asks in a dialog of its own. }
procedure TPcwMainForm.StartInstall(Compile, IDE, Confirm: boolean);
var
  E: TCatalogEntry;
  B: TBuild;
  Body: string;
begin
  E := FSelected;
  B := SelectedBuild;
  if (E = nil) or (B = nil) or Busy then Exit;
  if IDE then
  begin
    Body := 'This adds the design-time packages of ' + E.Name + ' to ' + TargetText(B) + ' and rebuilds that IDE.' + LineEnding + LineEnding;
    if not E.Offered then Body := Body + 'The site has not reviewed ' + E.Name + ' yet.' + LineEnding + LineEnding;
    Body := Body + 'Lazarus folder: ' + B.Directory + LineEnding + 'Config folder: ' + B.Config + LineEnding + LineEnding +
      'The rebuild can take several minutes. Close that IDE first.';
    if QuestionDlg(ProductName, Body, mtWarning, [mrYes, 'Rebuild the IDE', mrCancel, 'Cancel', 'IsDefault'], 0) <> mrYes then Exit;
    RunInstall(E.Identity, E.Name, False, True);
    Exit;
  end;
  if Confirm or not E.Offered then
  begin
    FInstallAsk.Entry := E.Identity;
    FInstallAsk.Title := E.Name;
    FInstallAsk.Compile := Compile;
    if not E.Offered then Ask('The site has not reviewed ' + E.Name + ' yet. Install it into ' + TargetText(B) + ' anyway?', mtWarning,
        [mrYes, 'Install', mrCancel, 'Cancel'], 'install')
    else
      Ask('Install ' + E.Name + ' into ' + TargetText(B) + '?', mtConfirmation, [mrYes, 'Install', mrCancel, 'Cancel'], 'install');
    Exit;
  end;
  RunInstall(E.Identity, E.Name, Compile, False);
end;

procedure TPcwMainForm.RunInstall(const Entry, Title: string; Compile, IDE: boolean);
var
  B: TBuild;
  Job: TPcwJob;
begin
  B := SelectedBuild;
  if (B = nil) or Busy then Exit;
  Job := NewJob(jkInstall);
  Job.Entry := Entry;
  Job.Title := Title;
  Job.Options.Compile := Compile;
  Job.Options.InstallIDE := IDE;
  // An entry the site has not reviewed was asked about before this point.
  Job.Options.WantedAsked := True;
  if B.Directory = '' then AddLog('Add ' + Title + ' to the compiler paths of ' + TargetText(B) + '.')
  else
    AddLog('Install ' + Title + ' into ' + TargetText(B) + '.');
  Start(Job);
end;

procedure TPcwMainForm.UpdateClick(Sender: TObject);
var
  Row: TJSONObject;
  Job: TPcwJob;
begin
  Row := OutdatedRow(SelectedRow);
  if (Row = nil) or Busy then Exit;
  Job := NewJob(jkUpdate);
  Job.Entry := Row.Get('site', '') + '|' + Row.Get('key', '');
  Job.Title := Row.Get('name', '');
  AddLog('Update ' + Row.Get('name', '') + '.');
  Start(Job);
end;

procedure TPcwMainForm.UpdateAllClick(Sender: TObject);
begin
  if Busy then Exit;
  AddLog('Update every package that has a newer release.');
  Start(NewJob(jkUpdate));
end;

procedure TPcwMainForm.RemoveClick(Sender: TObject);
var
  Row: TJSONObject;
  B: TBuild;
begin
  Row := SelectedRow;
  B := SelectedBuild;
  if (Row = nil) or (B = nil) or Busy then Exit;
  FRemoveAsk.Entry := Row.Get('site', '') + '|' + Row.Get('key', '');
  FRemoveAsk.Title := Row.Get('entry', '');
  Ask('Remove ' + FRemoveAsk.Title + ' from ' + TargetText(B) + '?', mtConfirmation, [mrYes, 'Remove', mrCancel, 'Cancel'], 'remove');
end;

procedure TPcwMainForm.RunRemove(const Entry, Title: string);
var
  Job: TPcwJob;
begin
  if (SelectedBuild = nil) or Busy then Exit;
  Job := NewJob(jkRemove);
  Job.Entry := Entry;
  Job.Title := Title;
  AddLog('Remove ' + Title + ' from ' + TargetText(SelectedBuild) + '.');
  Start(Job);
end;

procedure TPcwMainForm.ReportClick(Sender: TObject);
begin
  if Busy then Exit;
  AddLog('Send build reports.');
  Start(NewJob(jkReport));
end;

end.
