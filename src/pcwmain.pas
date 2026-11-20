{ PasPackageBroker
  Copyright (C) 2026 Tony Stone
  SPDX-License-Identifier: 0BSD (the text is in the file LICENSE) }

unit pcwMain;

{$mode objfpc}{$H+}

{ The main window: a package explorer.  It keeps a catalog copy of its own
  for the list and hands every engine call that can take time to the
  worker thread. }

interface

uses
  Classes, SysUtils, Contnrs, Forms, Controls, Graphics, StdCtrls, ExtCtrls, ComCtrls, Dialogs, Menus, Buttons, Grids,
  IniPropStorage, LCLType, fpjson, InfoBar, Toast, InkPage, InkMemo, pcCommon, pcIndex, pcBuilds, pcResolve, pcReport, pcEngine,
  pcwWorker, pcwBuilds;

type
  // A README as the site sent it.
  TPcwReadme = class
  public
    Markdown, Address: string;
  end;

  // A question the notice bar is asking.
  { A question about a step and what the step needs when it is answered:
    the installation it was asked for among them, so a later change of
    installation cannot redirect it. }
  TPcwAsk = record
    Entry, Title: string;
    Compile: boolean;
    // Owned copy of the installation, and its words.
    Build: TBuild;
    Target: string;
    // A step to start again once a project is chosen for a requirement.
    Kind: TPcwJobKind;
    Ref: string;
    Options: TInstallOptions;
    Question: TJSONObject;
    // Where a provider answer is kept, as ProviderKey names it.
    Installation: string;
  end;

  TPcwMainForm = class(TForm)
    AboutLink: TLabel;
    AboutTab, CatalogTab, InstalledTab, ReadmeTab, TestedTab: TTabSheet;
    AddSiteButton, AnotherSiteButton, ShowAllButton, CompileButton, IDEButton, InstalledTarget, PageButton, PrimaryButton, RateButton,
    RefreshButton, RemoveButton, ReportButton, SitesButton, TargetButton, UpdateAllButton, UpdateButton: TButton;
    Badge, BusyImage, DetailEmptyImage, EmptyImage, InstalledImage: TImage;
    BodyPanel, BottomPanel, ContentPanel, DetailEmpty, DetailEmptyBox, DetailHeader, DetailPanel, EmptyBox, EmptyPanel, FilterPanel,
    HeaderPanel, InstalledButtons, InstalledEmpty, InstalledEmptyBox, InstalledHost, InstalledTop, ListFooter, ListPanel, NoticePanel, ProgressPanel, ReadmeTop: TPanel;
    NoticeSpace: TBevel;
    CatalogList, InstalledList: TListBox;
    CatalogSplitter, LogSplitter: TSplitter;
    CountLabel, DetailEmptyLabel, DetailTitle, EmptyLabel, InstalledEmptyLabel, InstalledLabel, IntroLabel, ListEmptyLabel, OutdatedLabel,
    ReadmeNote, ReadmeSource, SecondLabel, SummaryLabel, TestedEmpty, TestedLegend, TestedNote, TitleLabel, VersionLabel: TLabel;
    DetailBox: TScrollBox;
    DetailPage: TPanel;
    DetailPages, Pages: TPageControl;
    DetailPaint: TPaintBox;
    Geometry: TIniPropStorage;
    IniDialog, PortfolioOpen: TOpenDialog;
    Log: TInkMemo;
    NoticeBar: TInfoBar;
    NoticeToast: TToast;
    AppsCheck, PicturesCheck, UnitsCheck, UnreviewedCheck: TCheckBox;
    Progress: TProgressBar;
    ReadmePage: TInkPage;
    SearchEdit: TEdit;
    DetailTimer, NoticeTimer, SearchTimer: TTimer;
    CategoryCombo, SortCombo, TestedCombo: TComboBox;
    TargetMenu: TPopupMenu;
    PortfolioSave: TSaveDialog;
    AddPortfolioButton, AskButton, CleanButton, HoldButton, InstallPortfolioButton, RollbackButton, SavePortfolioButton, VersionsButton: TButton;
    ListEmptyImage, OfferImage, PortfolioImage, TestedEmptyImage: TImage;
    PortfolioPanel: TPanel;
    PortfolioNote: TLabel;
    // A question about a button's action stands under that button's row.
    DetailAsk, InstalledAsk: TPanel;
    DetailAskSpace, InstalledAskSpace: TBevel;
    DetailBar, InstalledBar: TInfoBar;
    ActionNote: TLabel;
    LogSide: TPanel;
    SendLogButton: TButton;
    TestedGrid: TStringGrid;
    TestedHelp, UnreviewedHelp: TButton;
    procedure SendLogClick(Sender: TObject);
    procedure FormCreate(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: boolean);
    procedure FormKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
    procedure NoticeAnswer(Sender: TObject; const Key: string; Answer: TModalResult);
    procedure ContentResize(Sender: TObject);
    procedure SitesClick(Sender: TObject);
    procedure AddDefaultSiteClick(Sender: TObject);
    procedure RefreshClick(Sender: TObject);
    procedure SearchChange(Sender: TObject);
    procedure SearchTimerTimer(Sender: TObject);
    procedure FilterChange(Sender: TObject);
    procedure CategoryChange(Sender: TObject);
    procedure UnreviewedChange(Sender: TObject);
    procedure DetailPaintMouseMove(Sender: TObject; Shift: TShiftState; X, Y: integer);
    procedure DetailPaintMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: integer);
    procedure HelpClick(Sender: TObject);
    procedure AboutClick(Sender: TObject);
    procedure CatalogListDrawItem(Control: TWinControl; Index: integer; ARect: TRect; State: TOwnerDrawState);
    procedure CatalogListSelect(Sender: TObject; User: boolean);
    procedure CatalogListMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: integer);
    procedure CatalogListDblClick(Sender: TObject);
    procedure ShowAllClick(Sender: TObject);
    procedure CatalogListKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
    procedure DetailResize(Sender: TObject);
    procedure DetailPagesChange(Sender: TObject);
    procedure DetailPaintPaint(Sender: TObject);
    procedure DetailTimerTimer(Sender: TObject);
    procedure NoticeTimerTimer(Sender: TObject);
    procedure SearchKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
    procedure DetailBoxResize(Sender: TObject);
    procedure PageLinkClick(Sender: TObject);
    procedure PrimaryClick(Sender: TObject);
    procedure TargetClick(Sender: TObject);
    procedure InstallClick(Sender: TObject);
    procedure PicturesChange(Sender: TObject);
    procedure ReadmeLink(Sender: TObject; const Link: TInkLinkInfo; var Handled: boolean);
    procedure ReadmeResource(Sender: TObject; const URL: string; Destination: TStream; var Handled: boolean);
    procedure TestedPrepare(Sender: TObject; aCol, aRow: integer; aState: TGridDrawState);
    procedure InstalledListDrawItem(Control: TWinControl; Index: integer; ARect: TRect; State: TOwnerDrawState);
    procedure InstalledListSelect(Sender: TObject; User: boolean);
    procedure InstalledListKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
    procedure HoldClick(Sender: TObject);
    procedure RollbackClick(Sender: TObject);
    procedure CleanClick(Sender: TObject);
    procedure AddPortfolioClick(Sender: TObject);
    procedure InstallPortfolioClick(Sender: TObject);
    procedure SavePortfolioClick(Sender: TObject);
    procedure VersionsClick(Sender: TObject);
    procedure UnitsChange(Sender: TObject);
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
    // What an install of the selected entry would do, as the engine plans it, and for which entry and installation.
    FPlan: TJSONObject;
    FPlanFor, FAboutFor: string;
    // Where the two link buttons go on the About page.
    FLinkRow: integer;
    FLinksBelow, FWheelKept, FDetailWheelKept, FIncludeTold: boolean;
    FMatches: array of boolean;
    FPending, FUnsent, FSiteCount, FToldUpdates: integer;
    FWantedBuild: string;
    // Set when the user picks an installation from the menu.
    FAskChosen: boolean;
    FClosing, FUpdating, FHasBusyPicture, FMoving, FLogQueued, FFilterChosen, FPicturesQueued, FNoticeQueued: boolean;
    // The height the strips of the two button-row questions take.
    FAskHeight, FInstalledAskHeight: integer;
    // PPB_TIMING in the environment writes how long the list work takes to the log.
    FTiming: boolean;
    FDrawCount: integer;
    FDrawFirst, FDrawLast: QWord;
    FManage: TPcwBuildsForm;
    // What is installed that its site withdrew or no longer offers, and what was said about it.
    FAudit: TJSONArray;
    FAuditEntry, FToldAudit: string;
    // The unit search: the entries that hold the unit, as identity=unit names, for which text, and the text asked for.
    FUnitHits: TStringList;
    FUnitsFor, FUnitsAsked: string;
    // The install the count question is about.
    FCountEntry, FGoneKeys: string;
    // A portfolio file to compare once the installation just chosen was read.
    FPortfolioNext: string;
    // The picture of the installed state, drawn on the About page.
    FInstalledPicture: TPortableNetworkGraphic;
    // What the busy picture shows now: the name of its resource.
    FBusyShown: string;
    FCountAsked: boolean;
    FVersionsRow: integer;
    FInstallAsk, FRemoveAsk, FProviderAsk: TPcwAsk;
    // The projects chosen for requirements in the selected installation, package=identity.
    FSavedProviders: TStringList;
    FIDEFirst: boolean;
    // The bar whose first answer is to get the keys once it shows.
    FFocusWanted: TInfoBar;
    // The log as plain text, a line each, for sending, and as the memo's lines, to fill it again after a cut.
    FLogPlain, FLogHTML: TStringList;
    // What a failure offer of the log names: the site and the note.
    FFailSite, FFailNote: string;
    // The bar a failure is shown in: under the buttons that started the step.
    FFailBar: TInfoBar;
    FReadmes, FReadmeAsked, FPictures, FPicturesWanted: TStringList;
    // The category the list is narrowed to ('' for all), and the names behind the items of its box.
    FCategory: string;
    FCategoryItems: TStringList;
    // Entries whose name another entry has too, as identity=owner: their rows name the owner.
    FSharedNames: TStringList;
    // The entries left out that the log named last.
    FSkippedTold: string;
    // The category links on the About page and where they are drawn.
    FCategoryLinks: array of string;
    FCategoryRects: array of TRect;
    // The link that opens the list of program files on the About page, and whether it is open.
    FProgramsRect: TRect;
    // "Ask again" after a requirement the user chose a project for, and the package of each.
    FForgetRects: array of TRect;
    FForgetNames: array of string;
    FProgramsOpen: boolean;
    procedure FillCategories(Counts: TStringList);
    function AnySiteWantsAll(out Known: boolean): boolean;
    function CategoryAt(X, Y: integer): string;
    function ForgetAt(X, Y: integer): string;
    function Busy: boolean;
    function SelectedBuild: TBuild;
    function SelectedRow: TJSONObject;
    function OutdatedRow(Row: TJSONObject): TJSONObject;
    function TargetText(B: TBuild): string;
    function NewJob(Kind: TPcwJobKind): TPcwJob;
    function NewJobFor(Kind: TPcwJobKind; const Asked: TPcwAsk): TPcwJob;
    procedure Capture(var Asked: TPcwAsk; B: TBuild);
    procedure DropQuestions(const Why: string);
    procedure AskProvider(Job: TPcwJob);
    function ProviderLine(O: TJSONObject): string;
    procedure Start(Job: TPcwJob);
    procedure JobDone(Job: TPcwJob);
    function ConfirmCommands(Commands: TJSONArray): boolean;
    function ConfirmSources(Items: TJSONArray): boolean;
    function ConfirmReplace(Item: TJSONObject): boolean;
    procedure AddLog(const S: string);
    procedure AddLogAs(Kind: TLogKind; const S: string);
    procedure SendLog(const Site, Note: string);
    procedure OfferLog(Job: TPcwJob);
    function BarFor(const Key: string): TInfoBar;
    function SideBar(Kind: TPcwJobKind): TInfoBar;
    procedure HideNotice(const Key: string);
    function Waiting(Bar: TInfoBar): boolean;
    procedure FocusAnswer(Data: PtrInt);
    function StripsHeight(Panel: TPanel): integer;
    function HasDesign(E: TCatalogEntry): boolean;
    function InIDE(const Package: string): boolean;
    procedure LogToEnd(Data: PtrInt);
    procedure Ask(const Message: string; Kind: TMsgDlgType; const Buttons: array of const; const Key: string);
    procedure Tell(const Message: string; Kind: TMsgDlgType; const Key: string);
    procedure NoticeChanged(Data: PtrInt);
    procedure QueueNoticeChanged;
    procedure SitesLater(Data: PtrInt);
    procedure ReportError(const Message: string; Bar: TInfoBar = nil);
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
    function DrawAbout(C: TCanvas; W: integer; Draw: boolean): integer;
    procedure LayoutAbout;
    function PlaceLinks(W, Row: integer; Place: boolean): integer;
    function PlanKey: string;
    function PictureAllowed(const URL: string): boolean;
    function TextHeightOf(FontHeight: integer; Style: TFontStyles): integer;
    function RowHeight: integer;
    procedure StartInstall(Compile, IDE, Confirm: boolean);
    procedure RowPill(C: TCanvas; var X: integer; Y, H, Right: integer; const Words: string; Base: TColor; Selected: boolean);
    function InstalledRowOf(E: TCatalogEntry): TJSONObject;
    procedure ShowAudit;
    procedure LogSkipped;
    {$IFDEF LCLCocoa}
    procedure MakeApplicationMenu;
  {$ENDIF}
    procedure CleanFound(Data: TJSONObject);
    function AskPortfolioFile(Save: boolean; const Title: string; out Filename: string): boolean;
    procedure CheckPortfolio(const Filename: string);
    procedure PortfolioChecked(Job: TPcwJob);
    procedure PortfolioRead(Job: TPcwJob);
    procedure DoctorFound(Rows: TJSONArray);
    procedure VersionsFound(Job: TPcwJob);
    procedure FromClick(Sender: TObject);
    function ChoosePackages(Names: TStrings): boolean;
    procedure AskUnits;
    procedure RunInstall(const Entry, Title: string; Compile, IDE: boolean; const Asked: TPcwAsk);
    procedure RunRemove(const Entry, Title: string; const Asked: TPcwAsk);
  end;

var
  PcwMainForm: TPcwMainForm;

implementation

uses
  {$IFDEF LCLGTK3}LazGObject2, LazGLib2, LazGdk3, LazGtk3, gtk3widgets,{$ENDIF} LCLIntf, Clipbrd, Math, StrUtils, jsonparser, pcPortfolio, pcwSites, pcwAddBuild, pcwReport, pcwFrom, pcwLook, pcwPortfolio, pcwAbout, pcwSendLog,
  InterfaceBase, LCLPlatformDef, LazUTF8;

  {$R *.lfm}

const
  CheckMark = '✓';
  FetchMark = '↓';
  WarnMark = '⚠';
  CrossMark = '✗';
  Star = '★';
  Arrow = '▾';
  Dot = ' · ';
  FilterWorks = 0;
  FilterAll = 1;
  FilterUntested = 2;
  FilterFails = 3;
  // The most lines the log keeps.  A rebuild of the IDE gives a few thousand.
  LogLimit = 20000;
  // "Works with yours" is the first view once this many entries qualify.
  EnoughReports = 10;
  // The answer of the first project button in the question about a requirement; the next ones follow.
  ProviderAnswer = 100;
  // How many projects that question offers as buttons.
  ProviderButtons = 4;

{ Where the engine keeps the provider choices of an installation of the
  window: the compiler alone has no Lazarus folder. }
function ChoicesKey(B: TBuild): string;
begin
  if (B = nil) or (B.Directory = '') then Result := ProviderKey(nil)
  else
    Result := ProviderKey(B);
end;

{ A color between A and B: 0 gives A, 1 gives B. }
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

{ How many setups the latest release was reported to build on, and on
  how many it only failed: a setup with a build counts as built. }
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
    if O.Get('built', 0) > 0 then Inc(Built)
    else if O.Get('failed', 0) > 0 then Inc(Failed);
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
  if E.Installs > 0 then Result := Result + Dot + Plural(E.Installs, 'install', 'installs') + ' in the last 30 days';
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

{ The first line of a message.  When that line only announces what follows
  ("lazbuild failed with exit code 8:"), the next line that says something is added. }
{ What Lazarus still holds after a remove, and the steps in Lazarus that
  let it go.  Notes has one "package=ide" or "package=link" each. }
function RetainedText(Notes: TStrings; const Target: string): string;
var
  I: integer;
  IDE, Links: string;
begin
  IDE := '';
  Links := '';
  for I := 0 to Notes.Count - 1 do
  begin
    if Notes.ValueFromIndex[I] = 'ide' then
    begin
      if IDE <> '' then IDE := IDE + ', ';
      IDE := IDE + Notes.Names[I];
    end;
    if Links <> '' then Links := Links + ', ';
    Links := Links + Notes.Names[I];
  end;
  if IDE <> '' then Result := IDE + ' is in the IDE of ' + Target + ', so its files stay. In that Lazarus: 1. Package, ' +
      'Install/Uninstall Packages... 2. Select ' + IDE + ' in the list "Install" and press "Uninstall selection". 3. Press "Rebuild IDE" ' +
      '("Save and rebuild IDE" in older versions). 4. Package, Package Links..., tick ' + Links + ', press "Delete selected". 5. Press "Remove again" here.'
  else
    Result := Target + ' still links ' + Links + ', so its files stay. In that Lazarus: Package, Package Links..., tick ' + Links +
      ', press "Delete selected". Then press "Remove again" here.';
end;

{ How many lines Text takes when wrapped at spaces into Width. }
function WrappedLines(C: TCanvas; const Text: string; Width: integer): integer;
var
  Words: TStringArray;
  Line, word: string;
begin
  Result := 1;
  Line := '';
  Words := Text.Split([' ']);
  for word in Words do
    if (Line <> '') and (C.TextWidth(Line + ' ' + word) > Width) then
    begin
      Inc(Result);
      Line := word;
    end
    else if Line = '' then Line := word
    else
      Line := Line + ' ' + word;
end;

function FirstLine(const S: string): string;
var
  Lines: TStringList;
  I: integer;
begin
  Result := '';
  Lines := TStringList.Create;
  try
    Lines.Text := S;
    for I := 0 to Lines.Count - 1 do
    begin
      if Trim(Lines[I]) = '' then Continue;
      if Result = '' then Result := Trim(Lines[I])
      else
      begin
        if Result[Length(Result)] = ':' then Result := Result + ' ' + Trim(Lines[I]);
        Break;
      end;
      if Result[Length(Result)] <> ':' then Break;
    end;
  finally
    Lines.Free;
  end;
  if Length(Result) > 300 then Result := Copy(Result, 1, 297) + '...';
end;

{$IFDEF LCLGTK3}
function StopWheel(Widget: PGtkWidget; Event: PGdkEventScroll; Data: gpointer): gboolean; cdecl;
begin
  Result := True;
end;

{$ENDIF}

{ The GTK3 tab control switches to the next tab on any wheel turn that
  nothing inside it used, for example at the end of a list.  This stops
  the turn at the tab control instead. }
procedure KeepTabOnWheel(Tabs: TWinControl);
begin
  {$IFDEF LCLGTK3}
  g_signal_connect_data(TGtk3Widget(Tabs.Handle).GetContainerWidget, 'scroll-event', TGCallback(@StopWheel), nil, nil, G_CONNECT_DEFAULT);
  {$ENDIF}
end;

{ The owner in a key such as "github.com/owner/project", else the key. }
function OwnerOf(const Key: string): string;
var
  Parts: TStringArray;
begin
  Parts := Key.Split(['/']);
  if Length(Parts) >= 3 then Result := Parts[1]
  else
    Result := Key;
end;

{ "example.org" from "https://example.org". }
function SiteHost(const Site: string): string;
begin
  Result := Site;
  if Pos('://', Result) > 0 then Delete(Result, 1, Pos('://', Result) + 2);
end;

function SizeText(Bytes: int64): string;
begin
  if Bytes >= 1024 * 1024 then Result := FormatFloat('0.0', Bytes / (1024 * 1024)) + ' MB'
  else if Bytes >= 1024 then Result := IntToStr((Bytes + 512) div 1024) + ' KB'
  else
    Result := IntToStr(Bytes) + ' bytes';
end;

{ A README names some pictures and links from the root of the site that
  serves it ("/catalog-images/x.png").  Those are given the site's address,
  so they are not looked for on the code host the README came from. }
function SiteRooted(const Markdown, Site: string): string;
var
  Marker: string;
  P: integer;
begin
  Result := Markdown;
  for Marker in ['](/', 'src="/', 'href="/'] do
  begin
    P := Pos(Marker, Result);
    while P > 0 do
    begin
      // "//host/..." is another host, not a path of this site
      if Copy(Result, P + Length(Marker), 1) <> '/' then
      begin
        Insert(Site, Result, P + Length(Marker) - 1);
        Inc(P, Length(Site));
      end;
      P := PosEx(Marker, Result, P + Length(Marker));
    end;
  end;
end;

procedure TPcwMainForm.FormCreate(Sender: TObject);
var
  Known: boolean;
  Stream: TResourceStream;
  Picture: TPortableNetworkGraphic;
  Body: string;
  Created: QWord;
begin
  Created := GetTickCount64;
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
  FShown := TFPList.Create;
  FLogPlain := TStringList.Create;
  FLogHTML := TStringList.Create;
  FBuilds := TObjectList.Create(True);
  FCurrent := -1;
  FToldUpdates := -1;
  FUnitHits := TStringList.Create;
  FCategoryItems := TStringList.Create;
  FSharedNames := TStringList.Create;
  FReadmes := TStringList.Create;
  FReadmes.OwnsObjects := True;
  FReadmeAsked := TStringList.Create;
  FPictures := TStringList.Create;
  FPictures.OwnsObjects := True;
  FPicturesWanted := TStringList.Create;
  ForceDirectories(ConfigRoot);
  Geometry.IniFileName := ConfigRoot + PathDelim + 'window.ini';
  FWantedBuild := Geometry.ReadString('Installation', '');
  // The window's size is kept in design units, so it comes back the same
  // on a screen with another density.  The form is not scaled yet here.
  if StrToIntDef(Geometry.ReadString('Width96', ''), 0) > 0 then
  begin
    Position := poDesigned;
    SetBounds(StrToIntDef(Geometry.ReadString('Left', ''), Left), StrToIntDef(Geometry.ReadString('Top', ''), Top),
      Max(StrToIntDef(Geometry.ReadString('Width96', ''), Width), Constraints.MinWidth), Max(StrToIntDef(Geometry.ReadString('Height96', ''), Height), Constraints.MinHeight));
  end;
  FUpdating := True;
  try
    // One choice: what the sites send is what the list shows.
    UnreviewedCheck.Checked := AnySiteWantsAll(Known);
    if not Known then UnreviewedCheck.Checked := ListUnreviewedByDefault;
    Body := Geometry.ReadString('Tested', '');
    FFilterChosen := Body <> '';
    TestedCombo.ItemIndex := EnsureRange(StrToIntDef(Body, FilterAll), 0, TestedCombo.Items.Count - 1);
    // An earlier version kept the site's own name of the category.
    FCategory := CategoryTitle(Geometry.ReadString('Category', ''));
    SortCombo.ItemIndex := EnsureRange(StrToIntDef(Geometry.ReadString('Sort', '0'), 0), 0, SortCombo.Items.Count - 1);
    AppsCheck.Checked := Geometry.ReadString('Applications', '') = '1';
    ListPanel.Width := EnsureRange(Scale96ToFont(StrToIntDef(Geometry.ReadString('ListWidth', ''), 370)), Scale96ToFont(260), Scale96ToFont(700));
  finally
    FUpdating := False;
  end;
  Pages.ActivePage := CatalogTab;
  DetailPages.ActivePage := AboutTab;
  FTiming := GetEnvironmentVariable('PPB_TIMING') <> '';
  FWorker := TPcwWorker.Create;
  FWorker.OnLog := @AddLogAs;
  FWorker.OnDone := @JobDone;
  FWorker.OnConfirmCommands := @ConfirmCommands;
  FWorker.OnConfirmSources := @ConfirmSources;
  FWorker.OnConfirmReplace := @ConfirmReplace;
  FWorker.OnChoosePackages := @ChoosePackages;
  {$IFDEF LCLCocoa}
  MakeApplicationMenu;
  {$ENDIF}
  LoadCatalog;
  ShowInstalled;
  BuildMenu;
  AddLog('Looking for Lazarus builds and compilers.');
  Start(NewJob(jkRescan));
  // A site whose catalog was never read, or whose copy is gone, is read now.
  if (FSiteCount > 0) and (FCatalog.Entries.Count = 0) then
  begin
    AddLogAs(lkStep, 'Read the catalog.');
    Start(NewJob(jkRefresh));
  end;
  if FTiming then AddLog('Timing: window ready ' + IntToStr(GetTickCount64 - Created) + ' ms after it was created');
end;

{ What depends on the screen's density is set here, after the form was scaled. }
procedure TPcwMainForm.FormShow(Sender: TObject);
begin
  // The pictures.  Each has a larger file for dense screens, and the form
  // is scaled by now.  images/README.md says which picture is where.
  if LoadPicture(Badge, 'PCWHEADER') then
  begin
    // The broker at the desk is wider than tall.  The name and the two
    // lines beside it start after it.
    Badge.Width := MulDiv(Badge.Height, Badge.Picture.Width, Max(1, Badge.Picture.Height));
    TitleLabel.Left := Badge.Left + Badge.Width + Scale96ToFont(16);
    IntroLabel.Left := TitleLabel.Left;
    SecondLabel.Left := TitleLabel.Left;
  end;
  AboutLink.Font.Color := LinkColor;
  LoadPicture(OfferImage, 'PCWOFFER');
  LoadPicture(EmptyImage, 'PCWEMPTY');
  LoadPicture(ListEmptyImage, 'PCWEMPTY');
  LoadPicture(DetailEmptyImage, 'PCWOFFER');
  LoadPicture(TestedEmptyImage, 'PCWCOURIEREMPTY');
  LoadPicture(InstalledImage, 'PCWCOURIER');
  LoadPicture(PortfolioImage, 'PCWOFFER');
  FreeAndNil(FInstalledPicture);
  FInstalledPicture := PictureOf(Self, 'PCWINSTALLED');
  FBusyShown := '';
  CatalogList.ItemHeight := RowHeight;
  InstalledList.ItemHeight := RowHeight;
  MakeFullyVisible;
  // The README control sets its text size when it is made, and scaling the
  // form on a dense Windows screen then enlarges it a second time.
  ReadmePage.Font.Size := 11;
  {$IFDEF WINDOWS}
  // Windows scrolls a scroll box by its Increment three times per wheel
  // notch: one line of the About page each, as in other programs.
  DetailBox.VertScrollBar.Increment := TextHeightOf(0, []) + Scale96ToFont(7);
  {$ENDIF}
  // The log reads as a terminal does: a font of fixed width.
  {$IFDEF WINDOWS}
  Log.Font.Name := 'Consolas';
  {$ELSE}
  {$IFDEF DARWIN}
  Log.Font.Name := 'Menlo';
  {$ELSE}
  Log.Font.Name := 'Monospace';
  {$ENDIF}
  {$ENDIF}
  Log.Font.Size := 10;
  if not FWheelKept then
  begin
    FWheelKept := True;
    KeepTabOnWheel(Pages);
  end;
  LayoutDetail;
  // The keys go to the first step, or to the search box once there is a list.
  if AddSiteButton.Visible and EmptyPanel.Visible then ActiveControl := AddSiteButton
  else if BodyPanel.Visible then ActiveControl := SearchEdit;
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
  FInstalledPicture.Free;
  FShown.Free;
  FLogPlain.Free;
  FLogHTML.Free;
  FCatalog.Free;
  FBuilds.Free;
  FKnown.Free;
  FInstalled.Free;
  FOutdated.Free;
  FPlan.Free;
  FAudit.Free;
  FUnitHits.Free;
  FCategoryItems.Free;
  FSharedNames.Free;
  FReadmes.Free;
  FReadmeAsked.Free;
  FPictures.Free;
  FPicturesWanted.Free;
  FSavedProviders.Free;
  FInstallAsk.Build.Free;
  FRemoveAsk.Build.Free;
  FProviderAsk.Build.Free;
  FProviderAsk.Question.Free;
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
    if FFilterChosen then Geometry.WriteString('Tested', IntToStr(TestedCombo.ItemIndex));
    Geometry.WriteString('Sort', IntToStr(SortCombo.ItemIndex));
    Geometry.WriteString('Applications', IntToStr(Ord(AppsCheck.Checked)));
    Geometry.WriteString('Category', FCategory);
    if WindowState = wsNormal then
    begin
      Geometry.WriteString('Left', IntToStr(Left));
      Geometry.WriteString('Top', IntToStr(Top));
      Geometry.WriteString('Width96', IntToStr(MulDiv(Width, 96, PixelsPerInch)));
      Geometry.WriteString('Height96', IntToStr(MulDiv(Height, 96, PixelsPerInch)));
    end;
    Geometry.WriteString('ListWidth', IntToStr(MulDiv(ListPanel.Width, 96, Font.PixelsPerInch)));
  except
    on E: Exception do AddLogAs(lkError, 'Error: ' + E.Message);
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
  end
  else if (Key = VK_F1) and (Shift = []) then
  begin
    Key := 0;
    AboutClick(nil);
  end;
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
  else if B.Version = '' then Result := B.Name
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

procedure TPcwMainForm.AddLog(const S: string);
begin
  AddLogAs(lkInfo, S);
end;

{ The last Count lines of List, in one go. }
procedure KeepLast(List: TStringList; Count: integer);
var
  Kept: TStringList;
  I: integer;
begin
  if List.Count <= Count then Exit;
  Kept := TStringList.Create;
  try
    Kept.Capacity := Count;
    for I := List.Count - Count to List.Count - 1 do Kept.Add(List[I]);
    List.Assign(Kept);
  finally
    Kept.Free;
  end;
end;

{ Each line of S as a line of the log, in the color of its kind.  Lines
  that come together are laid out once, when the window is next idle. }
procedure TPcwMainForm.AddLogAs(Kind: TLogKind; const S: string);
var
  Lines: TStringList;
  Line, Html: string;
begin
  {$IFDEF UNIX}
  // Timing lines also go to standard error, where a script can read them.
  if FTiming and (Copy(S, 1, 7) = 'Timing:') then WriteLn(StdErr, S);
  {$ENDIF}
  if not FLogQueued then
  begin
    FLogQueued := True;
    Log.BeginUpdate;
    Application.QueueAsyncCall(@LogToEnd, 0);
  end;
  Lines := TStringList.Create;
  try
    // Control characters are shown as codes, as on the command line.
    SplitLines(Printable(S, True), Lines);
    for Line in Lines do
    begin
      Html := LogLineHTML(Kind, Line);
      Log.Append(Html);
      FLogHTML.Add(Html);
    end;
    FLogPlain.AddStrings(Lines);
  finally
    Lines.Free;
  end;
  // A long log keeps its newest half.  The memo takes a line out of its
  // top in time that grows with its length, so it is filled again at once
  // (2,000 lines one by one took 2.3 s, 18,000 put back 0.5 s).
  if Log.Count > LogLimit then
  begin
    KeepLast(FLogHTML, LogLimit div 2);
    KeepLast(FLogPlain, LogLimit div 2);
    Log.Clear;
    for Line in FLogHTML do Log.Append(Line);
  end;
end;

{ The lines added since the last call are laid out, and the newest stays
  in view when the end was in view. }
procedure TPcwMainForm.LogToEnd(Data: PtrInt);
begin
  if not FLogQueued then Exit;
  FLogQueued := False;
  Log.EndUpdate;
end;

{ A notice across the top of the content with buttons to answer it. }
procedure TPcwMainForm.Ask(const Message: string; Kind: TMsgDlgType; const Buttons: array of const; const Key: string);
var
  Bar: TInfoBar;
begin
  HideNotice(Key);
  Bar := BarFor(Key);
  Bar.ShowQuestion(Message, Kind, Buttons, Key);
  QueueNoticeChanged;
  if Bar <> NoticeBar then
  begin
    // Said in the log as well, and the first answer takes the keys.
    if Kind <> mtError then AddLogAs(lkWarning, Message + ' (asked in place of the buttons)');
    FFocusWanted := Bar;
    Application.QueueAsyncCall(@FocusAnswer, PtrInt(Bar));
  end;
end;

procedure TPcwMainForm.Tell(const Message: string; Kind: TMsgDlgType; const Key: string);
begin
  HideNotice(Key);
  BarFor(Key).Show(Message, Kind, [], Key);
  QueueNoticeChanged;
end;

{ A question about a button's step is shown in place of that button's row.
  A notice tied to no button is shown in the bar at the top. }
function TPcwMainForm.BarFor(const Key: string): TInfoBar;
begin
  if (Key = 'install') or (Key = 'count') or (Key = 'include') then Result := DetailBar
  else if (Key = 'remove') or (Key = 'rollback') or (Key = 'retained') then Result := InstalledBar
  else if Key = 'provider' then Result := SideBar(FProviderAsk.Kind)
  else if (Key = 'failed') and (FFailBar <> nil) then Result := FFailBar
  else
    Result := NoticeBar;
end;

{ The bar under the buttons that start a job of this kind. }
function TPcwMainForm.SideBar(Kind: TPcwJobKind): TInfoBar;
begin
  case Kind of
    jkInstall, jkInstallRelease, jkInstallFrom, jkPortfolioAdd: Result := DetailBar;
    jkUpdate, jkRemove, jkRollback, jkHold, jkClean, jkReport, jkPortfolioSave, jkPortfolioCheck, jkPortfolioInstall: Result := InstalledBar;
    else
      Result := NoticeBar;
  end;
end;

procedure TPcwMainForm.HideNotice(const Key: string);
begin
  if NoticeBar.Has(Key) then NoticeBar.Hide(Key);
  if DetailBar.Has(Key) then DetailBar.Hide(Key);
  if InstalledBar.Has(Key) then InstalledBar.Hide(Key);
end;

{ Whether the bar holds a question that the buttons above it wait for. }
function TPcwMainForm.Waiting(Bar: TInfoBar): boolean;
begin
  if Bar = DetailBar then Result := Bar.Has('install') or Bar.Has('provider')
  else
    Result := Bar.Has('remove') or Bar.Has('rollback') or Bar.Has('provider');
end;

{ The first answer of the newest question in the bar gets the keys. }
procedure TPcwMainForm.FocusAnswer(Data: PtrInt);
var
  Bar: TInfoBar;
  Host: TWinControl;
  I, J: integer;
  Strip: TWinControl;
begin
  Bar := TInfoBar(Data);
  // The panel may be shown only later, when the strip has its height: then it is tried again.
  if (Bar = nil) or (Bar <> FFocusWanted) or (Bar.Control = nil) or (Bar.Control.Parent = nil) then Exit;
  Host := Bar.Control.Parent;
  for I := Host.ControlCount - 1 downto 0 do
    if (Host.Controls[I].ClassName = 'TInfoBarStrip') and Host.Controls[I].Visible then
    begin
      Strip := TWinControl(Host.Controls[I]);
      for J := 0 to Strip.ControlCount - 1 do
        if (Strip.Controls[J] is TButton) and TButton(Strip.Controls[J]).CanFocus then
        begin
          TButton(Strip.Controls[J]).SetFocus;
          FFocusWanted := nil;
          Exit;
        end;
    end;
end;

{ The height the strips in a panel take, with a small gap under them. }
function TPcwMainForm.StripsHeight(Panel: TPanel): integer;
var
  I: integer;
begin
  Result := 0;
  for I := 0 to Panel.ControlCount - 1 do
    if Panel.Controls[I].Visible and (Panel.Controls[I].ClassName = 'TInfoBarStrip') then Inc(Result, Panel.Controls[I].Height);
  if Result > 0 then Inc(Result, Scale96ToFont(4));
end;

procedure TPcwMainForm.QueueNoticeChanged;
begin
  if FNoticeQueued then Exit;
  FNoticeQueued := True;
  Application.QueueAsyncCall(@NoticeChanged, 0);
end;

{ The strips of the notice bar come and go a moment after they are asked
  for or answered, so their height is also looked at on a timer. }
procedure TPcwMainForm.NoticeTimerTimer(Sender: TObject);
begin
  // With timing on: how many list rows were drawn in the last burst, and how long it took.
  if FTiming and (FDrawCount > 0) and (GetTickCount64 - FDrawLast > 400) then
  begin
    AddLog('Timing: ' + IntToStr(FDrawCount) + ' rows drawn within ' + IntToStr(FDrawLast - FDrawFirst) + ' ms');
    FDrawCount := 0;
  end;
  NoticeChanged(0);
end;

{ The notices are placed in NoticePanel, over NoticeSpace: the panel is
  given their height, so they push the content down and cover nothing. }
procedure TPcwMainForm.NoticeChanged(Data: PtrInt);
var
  I, Total: integer;
  C: TControl;
begin
  FNoticeQueued := False;
  Total := 0;
  if NoticeBar.Count > 0 then
    for I := 0 to NoticePanel.ControlCount - 1 do
    begin
      C := NoticePanel.Controls[I];
      if C.Visible and (C.ClassName = 'TInfoBarStrip') then Inc(Total, C.Height);
    end;
  if Total > 0 then Inc(Total, Scale96ToFont(8));
  // never more than the notices can need
  Total := Min(Total, ContentPanel.ClientHeight div 2);
  // Without a notice the panel is hidden, not given no height: a panel
  // of no height still takes a pixel on GTK3 and the tabs below lose
  // their place when it grows again.
  if Total = 0 then NoticePanel.Visible := False
  else
  begin
    if NoticePanel.Height <> Total then NoticePanel.Height := Total;
    NoticePanel.Visible := True;
  end;
  // A question about a row of buttons stands in that row's place.
  Total := 0;
  if DetailBar.Count > 0 then Total := StripsHeight(DetailAsk);
  if (Total <> FAskHeight) or ((Total > 0) <> DetailAsk.Visible) then
  begin
    FAskHeight := Total;
    DetailAsk.Visible := Total > 0;
    UpdateControls;
    LayoutDetail;
    if Total > 0 then Application.QueueAsyncCall(@FocusAnswer, PtrInt(DetailBar));
  end;
  Total := 0;
  if InstalledBar.Count > 0 then Total := StripsHeight(InstalledAsk);
  if (Total <> FInstalledAskHeight) or ((Total > 0) <> InstalledAsk.Visible) then
  begin
    FInstalledAskHeight := Total;
    InstalledAsk.Visible := Total > 0;
    I := Scale96ToFont(52);
    if Total > 0 then
    begin
      I := Max(I, Total + Scale96ToFont(12));
      InstalledAsk.SetBounds(Scale96ToFont(12), Scale96ToFont(6), InstalledButtons.ClientWidth - Scale96ToFont(24), I - Scale96ToFont(12));
      InstalledAsk.BringToFront;
    end;
    InstalledButtons.Height := I;
    UpdateControls;
    if Total > 0 then Application.QueueAsyncCall(@FocusAnswer, PtrInt(InstalledBar));
  end;
end;

procedure TPcwMainForm.ContentResize(Sender: TObject);
begin
  QueueNoticeChanged;
end;

procedure TPcwMainForm.NoticeAnswer(Sender: TObject; const Key: string; Answer: TModalResult);
var
  I: integer;
  Job: TPcwJob;
  O: TJSONObject;
begin
  if Key = 'gone' then
  try
    Geometry.WriteString('ToldGone', FGoneKeys);
  except
    on E: Exception do AddLogAs(lkError, 'Error: ' + E.Message);
  end;
  QueueNoticeChanged;
  // The sites dialog is opened after this returns, so the notice can go first.
  if ((Key = 'nosite') or (Key = 'reports')) and (Answer = mrYes) then Application.QueueAsyncCall(@SitesLater, 0)
  else if (Key = 'updates') and (Answer = mrYes) then UpdateAllClick(nil)
  else if ((Key = 'withdrawn') or (Key = 'gone')) and (Answer = mrYes) then
  begin
    // Show: the Installed tab, with the first package the notice is about.
    Pages.ActivePage := InstalledTab;
    if FInstalled <> nil then
      for I := 0 to FInstalled.Count - 1 do
        if ((Key = 'withdrawn') and FInstalled.Objects[I].Get('withdrawn', False)) or ((Key = 'gone') and FInstalled.Objects[I].Get('removed', False)) then
        begin
          InstalledList.ItemIndex := I;
          Break;
        end;
    UpdateControls;
  end
  else if (Key = 'withdrawn') and (Answer = mrNo) and not Busy and (FAuditEntry <> '') then
  begin
    Job := NewJob(jkUpdate);
    Job.Entry := FAuditEntry;
    AddLogAs(lkStep, 'Update the withdrawn package to the release its site offers now.');
    Start(Job);
  end
  else if (Key = 'rollback') and (Answer = mrYes) and not Busy then
  begin
    Job := NewJobFor(jkRollback, FRemoveAsk);
    Job.Entry := FRemoveAsk.Entry;
    Job.Title := FRemoveAsk.Title;
    AddLogAs(lkStep, 'Roll ' + Job.Title + ' back in ' + Job.Target + '.');
    Start(Job);
  end
  else if Key = 'count' then
  try
    if Answer = mrYes then
    begin
      SetCountMode('on');
      Job := NewJob(jkCount);
      Job.Entry := FCountEntry;
      Start(Job);
      NoticeToast.Show('Installs are counted from now on. Change it under Sites.');
    end
    else if Answer = mrNo then SetCountMode('off');
  except
    on E: Exception do AddLogAs(lkError, 'Error: ' + E.Message);
  end
  else if (Key = 'include') and (Answer = mrYes) then
  begin
    Clipboard.AsText := '#INCLUDE ' + DataRoot + PathDelim + 'fpc-units.cfg';
    NoticeToast.Show('The line is on the clipboard.');
  end
  else if (Key = 'failed') and (Answer = mrOk) then SendLog(FFailSite, FFailNote)
  else if (Key = 'failed') and (Answer = mrIgnore) then
  try
    SetOfferSendLog(False);
    NoticeToast.Show('The log is no longer offered after a failure. Turn it on again under Sites.');
  except
    on E: Exception do AddLogAs(lkError, 'Error: ' + E.Message);
  end
  else if ((Key = 'failed') and (Answer = mrYes)) or ((Key = 'reports') and (Answer = mrNo)) then
  begin
    Log.SetFocus;
    Log.ScrollTo(MaxInt);
  end
  else if (Key = 'install') and (Answer = mrYes) then RunInstall(FInstallAsk.Entry, FInstallAsk.Title, FInstallAsk.Compile, False, FInstallAsk)
  else if (Key = 'remove') and (Answer = mrYes) then RunRemove(FRemoveAsk.Entry, FRemoveAsk.Title, FRemoveAsk)
  else if (Key = 'retained') and (Answer = mrRetry) then RunRemove(FRemoveAsk.Entry, FRemoveAsk.Title, FRemoveAsk)
  else if (Key = 'provider') and (FProviderAsk.Question <> nil) then
  begin
    if (Answer >= ProviderAnswer) and (Answer - ProviderAnswer < FProviderAsk.Question.Arrays['candidates'].Count) and not Busy then
    try
      O := FProviderAsk.Question.Arrays['candidates'].Objects[Answer - ProviderAnswer];
      // Kept for the installation the question came from: an update asks for each in turn.
      SaveProviderFor(FProviderAsk.Installation, FProviderAsk.Question.Get('package', ''), O.Get('identity', ''));
      AddLogAs(lkStep, 'Take ' + FProviderAsk.Question.Get('package', '') + ' from ' + Printable(O.Get('name', '')) + ' (' +
        Printable(O.Get('key', '')) + ') in ' + FProviderAsk.Target + ', from now on.');
      if (SelectedBuild <> nil) and (ChoicesKey(SelectedBuild) = FProviderAsk.Installation) and (FSavedProviders <> nil) then
        FSavedProviders.Values[FProviderAsk.Question.Get('package', '')] := O.Get('identity', '');
      Job := NewJobFor(FProviderAsk.Kind, FProviderAsk);
      Job.Entry := FProviderAsk.Entry;
      Job.Title := FProviderAsk.Title;
      Job.Ref := FProviderAsk.Ref;
      Job.Options := FProviderAsk.Options;
      Start(Job);
    except
      on E: Exception do AddLogAs(lkError, 'Error: ' + E.Message);
    end
    else
      AddLogAs(lkWarning, 'Canceled: no project was chosen for ' + FProviderAsk.Question.Get('package', '') + '. Nothing was fetched or linked.');
  end
  else if Key = 'closing' then
  begin
    FClosing := False;
    UpdateControls;
  end;
end;

{ A failed step is said where its button was, with the offer to send the
  log to the site the package came from.  Nothing is sent without the
  dialog that shows the text. }
procedure TPcwMainForm.OfferLog(Job: TPcwJob);
var
  What, Tagged: string;
  Sites: TStringList;
  E: TCatalogEntry;
  I: integer;
begin
  AddLogAs(lkError, 'Error: ' + Job.Error);
  case Job.Kind of
    jkInstall:
      if Job.Options.InstallIDE then What := 'install of ' + Job.Title + ' into the IDE of ' + Job.Target
      else if Job.Options.Compile then What := 'install and compile of ' + Job.Title + ' in ' + Job.Target
      else
        What := 'install of ' + Job.Title + ' into ' + Job.Target;
    jkUpdate: What := 'update in ' + Job.Target;
    jkRemove: What := 'removal of ' + Job.Title + ' from ' + Job.Target;
    jkRollback: What := 'rollback of ' + Job.Title + ' in ' + Job.Target;
    jkPortfolioInstall: What := 'install of what ' + Job.Title + ' lists into ' + Job.Target;
    else
      What := 'install of ' + Job.Title + ' into ' + Job.Target;
  end;
  // The site the package came from, else the first one.
  FFailSite := '';
  if Pos('|', Job.Entry) > 0 then FFailSite := Copy(Job.Entry, 1, Pos('|', Job.Entry) - 1);
  if (FFailSite = '') or (FFailSite = UnlistedSite) then
  begin
    Sites := LoadSites;
    try
      if Sites.Count > 0 then FFailSite := Sites[0];
    finally
      Sites.Free;
    end;
  end;
  Tagged := '';
  for I := 0 to FCatalog.Entries.Count - 1 do
  begin
    E := TCatalogEntry(FCatalog.Entries[I]);
    if E.Identity <> Job.Entry then Continue;
    if E.Tag <> '' then Tagged := ' ' + E.Tag
    else
      Tagged := ' ' + Copy(E.Commit, 1, 12);
    Break;
  end;
  // Files an antivirus took away: the site may want to hide the project.
  if Pos('it may carry malware', Job.Error) > 0 then FFailNote := 'Antivirus removed files from ' + Job.Title + Tagged
  else if Pos('An antivirus may have removed', Job.Error) > 0 then FFailNote := 'Files of ' + Job.Title + Tagged + ' were gone after unpacking'
  else
    FFailNote := What + Tagged + ' failed: ' + FirstLine(Job.Error);
  FFailNote[1] := UpCase(FFailNote[1]);
  FFailBar := SideBar(Job.Kind);
  Ask('The ' + What + ' failed: ' + WithStop(FirstLine(Job.Error)) + ' Send the log to ' + SiteHost(FFailSite) + ' so it can be looked at?', mtError,
    [mrOk, 'Send log...', mrYes, 'Show log', mrNo, 'Not now', mrIgnore, 'Don''t ask again'], 'failed');
end;

{ One project that carries a required package, as the question and the
  About page name it. }
function TPcwMainForm.ProviderLine(O: TJSONObject): string;
begin
  Result := Printable(O.Get('name', '')) + ' (' + Printable(O.Get('key', '')) + '), ' + Plural(O.Get('stars', int64(0)), 'star', 'stars');
  if O.Get('tested', '') = 'works' then Result := Result + ', builds with this installation'
  else if O.Get('tested', '') = 'fails' then Result := Result + ', fails with this installation'
  else
    Result := Result + ', not tested with it';
  if O.Get('named', False) then Result := Result + ', named for the package'
  else
    Result := Result + ', carries a copy';
  if O.Get('application', False) then Result := Result + ', an application';
  if O.Get('programs', int64(0)) > 0 then Result := Result + ', contains ' + ProgramCount(O.Get('programs', int64(0)));
end;

{ Only projects the site has not reviewed carry a package the step needs:
  the user picks one in the row of buttons the step came from.  The
  ranking's pick is first and has the keys.  The answer is kept for the
  installation, and the step starts again. }
procedure TPcwMainForm.AskProvider(Job: TPcwJob);
var
  Candidates: TJSONArray;
  I, Shown: integer;
  Words: string;
  Captions: array of string;
  Buttons: array of TVarRec;
begin
  FProviderAsk.Kind := Job.Kind;
  FProviderAsk.Entry := Job.Entry;
  FProviderAsk.Title := Job.Title;
  FProviderAsk.Ref := Job.Ref;
  FProviderAsk.Options := Job.Options;
  FreeAndNil(FProviderAsk.Build);
  FProviderAsk.Build := CopyBuild(Job.Build);
  FProviderAsk.Target := Job.Target;
  FreeAndNil(FProviderAsk.Question);
  FProviderAsk.Question := TJSONObject(Job.Question.Clone);
  // The installation the engine was working on, which in an update need not be the job's.
  FProviderAsk.Installation := FProviderAsk.Question.Get('installation', ChoicesKey(Job.Build));
  for I := 0 to FBuilds.Count - 1 do
    if ChoicesKey(TBuild(FBuilds[I])) = FProviderAsk.Installation then FProviderAsk.Target := TargetText(TBuild(FBuilds[I]));
  Candidates := FProviderAsk.Question.Arrays['candidates'];
  Shown := Min(Candidates.Count, ProviderButtons);
  if FProviderAsk.Question.Get('application', False) then
    Words := 'Only applications carry ' + Printable(FProviderAsk.Question.Get('package', '')) + ', which ' + Printable(FProviderAsk.Question.Get('entry', '')) +
      ' needs. Their package files are mostly copies of other projects''.'
  else
    Words := 'Only projects the site has not reviewed carry ' + Printable(FProviderAsk.Question.Get('package', '')) + ', which ' +
      Printable(FProviderAsk.Question.Get('entry', '')) + ' needs.';
  Words := Words + ' Which one should ' + FProviderAsk.Target + ' take it from? ' + 'The choice is kept for that installation.';
  for I := 0 to Shown - 1 do Words := Words + LineEnding + IntToStr(I + 1) + '. ' + ProviderLine(Candidates.Objects[I]);
  if Candidates.Count > Shown then Words := Words + LineEnding + Plural(Candidates.Count - Shown, 'more project carries', 'more projects carry') + ' it, listed in the log.';
  // The whole list goes to the log when the question cannot hold it.
  if Candidates.Count > Shown then
    for I := 0 to Candidates.Count - 1 do AddLogAs(lkInfo, '  ' + IntToStr(I + 1) + '. ' + ProviderLine(Candidates.Objects[I]));
  SetLength(Captions, Shown + 1);
  SetLength(Buttons, 2 * (Shown + 1));
  for I := 0 to Shown - 1 do
  begin
    Captions[I] := 'Take ' + IntToStr(I + 1) + ': ' + Printable(Candidates.Objects[I].Get('name', ''));
    if UTF8Length(Captions[I]) > 40 then Captions[I] := UTF8Copy(Captions[I], 1, 39) + '…';
    Buttons[2 * I].VType := vtInteger;
    Buttons[2 * I].VInteger := ProviderAnswer + I;
    Buttons[2 * I + 1].VType := vtAnsiString;
    Buttons[2 * I + 1].VAnsiString := Pointer(Captions[I]);
  end;
  Captions[Shown] := 'Cancel';
  Buttons[2 * Shown].VType := vtInteger;
  Buttons[2 * Shown].VInteger := mrCancel;
  Buttons[2 * Shown + 1].VType := vtAnsiString;
  Buttons[2 * Shown + 1].VAnsiString := Pointer(Captions[Shown]);
  Ask(Words, mtWarning, Buttons, 'provider');
end;

{ The Send log dialog for the button by the log. }
procedure TPcwMainForm.SendLogClick(Sender: TObject);
var
  Site: string;
begin
  Site := '';
  if FSelected <> nil then Site := FSelected.Site;
  SendLog(Site, '');
end;

{ Shows what would be sent and sends it on the worker when the user says so. }
procedure TPcwMainForm.SendLog(const Site, Note: string);
var
  Sites: TStringList;
  Chosen, Words, Body, System: string;
  Job: TPcwJob;
begin
  if Busy then Exit;
  Sites := LoadSites;
  try
    if Sites.Count = 0 then
    begin
      Tell('Add a catalog site first: the log is sent to one.', mtInformation, 'help');
      Exit;
    end;
    Chosen := Site;
    Words := Note;
    // Made before the dialog, which shows it as it goes.
    System := {$I %FPCTARGETOS%} + ' ' + {$I %FPCTARGETCPU%} + ', ' + LCLPlatformDisplayNames[WidgetSet.LCLPlatform];
    if SelectedBuild <> nil then System := System + ', ' + TargetText(SelectedBuild);
    System := CleanForSending(System);
    if not AskSendLog(Self, Sites, Chosen, Words, System, FLogPlain.Text, Body) then Exit;
  finally
    Sites.Free;
  end;
  Job := NewJob(jkSendLog);
  Job.Ref := Chosen;
  Job.Name := System;
  Job.Title := Words;
  Job.Text := Body;
  AddLogAs(lkStep, 'Send the log to ' + Chosen + '.');
  Start(Job);
end;

procedure TPcwMainForm.SitesLater(Data: PtrInt);
begin
  SitesClick(nil);
end;

procedure TPcwMainForm.ReportError(const Message: string; Bar: TInfoBar);
begin
  AddLogAs(lkError, 'Error: ' + Message);
  FFailBar := Bar;
  Ask(FirstLine(Message), mtError, [mrYes, 'Show log'], 'failed');
end;

function TPcwMainForm.NewJob(Kind: TPcwJobKind): TPcwJob;
begin
  Result := TPcwJob.Create(Kind);
  Result.Options := Default(TInstallOptions);
  if not (Kind in [jkRescan, jkReadme, jkPictures]) then Result.Build := CopyBuild(SelectedBuild);
  Result.Target := TargetText(SelectedBuild);
end;

{ A job for the installation a question was asked for, whichever is selected now. }
function TPcwMainForm.NewJobFor(Kind: TPcwJobKind; const Asked: TPcwAsk): TPcwJob;
begin
  Result := TPcwJob.Create(Kind);
  Result.Options := Default(TInstallOptions);
  Result.Build := CopyBuild(Asked.Build);
  Result.Target := Asked.Target;
end;

procedure TPcwMainForm.Capture(var Asked: TPcwAsk; B: TBuild);
begin
  FreeAndNil(Asked.Build);
  Asked.Build := CopyBuild(B);
  Asked.Target := TargetText(B);
end;

{ A question still waiting is about a state that has changed: it goes,
  and the log says so.  Answering it later would act on the wrong thing. }
procedure TPcwMainForm.DropQuestions(const Why: string);
var
  Key: string;
  Dropped: boolean;
begin
  Dropped := False;
  for Key in ['install', 'remove', 'rollback', 'retained', 'provider'] do
    if NoticeBar.Has(Key) or DetailBar.Has(Key) or InstalledBar.Has(Key) then
    begin
      HideNotice(Key);
      Dropped := True;
    end;
  if not Dropped then Exit;
  AddLogAs(lkWarning, 'The question that was waiting was withdrawn: ' + Why + '. Press the button again to ask it anew.');
  QueueNoticeChanged;
end;

procedure TPcwMainForm.Start(Job: TPcwJob);
begin
  if not Job.Light then
  begin
    DropQuestions('another step started');
    if Job.Kind in [jkInstall, jkUpdate, jkInstallRelease, jkRollback, jkInstallFrom, jkPortfolioInstall] then FMoving := True;
    Inc(FPending);
    HideNotice('failed');
    HideNotice('reports');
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
  Words: string;
begin
  if not Job.Light then Dec(FPending);
  if Job.Kind = jkReadme then
  begin
    N := FReadmeAsked.IndexOf(Job.Entry);
    if N >= 0 then FReadmeAsked.Delete(N);
    // The site answers 404 for an entry it has no README of.
    if Pos('HTTP 404', Job.Error) > 0 then
    begin
      Job.Error := '';
      Job.Markdown := '';
      Job.Address := '';
    end;
    if Job.Error = '' then
    begin
      R := TPcwReadme.Create;
      R.Markdown := Job.Markdown;
      R.Address := Job.Address;
      FReadmes.AddObject(Job.Entry, R);
    end
    else
      AddLogAs(lkError, 'Error: ' + Job.Error);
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
  if Job.Kind = jkPlan then
  begin
    // A plan that cannot be made (a missing requirement) is not an error here: the page says so itself.
    if (Job.Error = '') and (Job.Target = PlanKey) and (FPlanFor <> PlanKey) then
    begin
      FreeAndNil(FPlan);
      FPlan := Job.Plan;
      Job.Plan := nil;
      FPlanFor := PlanKey;
      LayoutAbout;
      DetailPaint.Invalidate;
    end;
    Exit;
  end;
  if Job.Kind = jkVersions then
  begin
    VersionsButton.Enabled := True;
    if Job.Error <> '' then ReportError(Job.Error)
    else
      VersionsFound(Job);
    Exit;
  end;
  if Job.Kind = jkWhich then
  begin
    if Job.Ref = FUnitsAsked then FUnitsAsked := '';
    FUnitHits.Clear;
    FUnitsFor := Job.Ref;
    if Job.Error <> '' then AddLogAs(lkError, 'Error: ' + Job.Error)
    else
      for I := 0 to Job.Data.Count - 1 do
      begin
        // One line per entry: its identity and the units found in it.
        Words := TJSONObject(Job.Data.Items[I]).Get('site', '') + '|' + TJSONObject(Job.Data.Items[I]).Objects['entry'].Get('key', '');
        N := FUnitHits.IndexOfName(Words);
        if N < 0 then FUnitHits.Add(Words + '=' + TJSONObject(Job.Data.Items[I]).Get('unit', ''))
        else if Pos(TJSONObject(Job.Data.Items[I]).Get('unit', ''), FUnitHits.ValueFromIndex[N]) = 0 then
          FUnitHits[N] := FUnitHits[N] + ', ' + TJSONObject(Job.Data.Items[I]).Get('unit', '');
      end;
    if UnitsCheck.Checked then ApplyFilter;
    Exit;
  end;
  if Job.Kind = jkCount then Exit;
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
  // What an install would do may have changed: the archive is unpacked now, or gone.
  if Job.Kind in [jkInstall, jkUpdate, jkRemove, jkRefresh, jkInstallRelease, jkRollback, jkInstallFrom, jkPortfolioInstall, jkClean] then FPlanFor := '';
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
      if Job.Audit <> nil then
      begin
        FAudit.Free;
        FAudit := Job.Audit;
        Job.Audit := nil;
      end;
    end;
  end;
  ShowInstalled;
  ShowDetail;
  CatalogList.Invalidate;
  UpdateControls;
  if Job.Error <> '' then
  begin
    if Job.Declined and (Job.DeclinedWhat = 'provider') and (Job.Question <> nil) then AskProvider(Job)
    else if Job.Declined and (Job.DeclinedWhat = 'packages') then AddLogAs(lkWarning, 'Canceled: no package file was chosen. Nothing was linked.')
    else if Job.Declined and (Job.DeclinedWhat = 'sources') then AddLogAs(lkWarning, 'Canceled: the entries listed were not allowed. Nothing was fetched.')
    else if Job.Declined then AddLogAs(lkWarning, 'Canceled: the build commands were not allowed. Nothing was linked or compiled.')
    else if (Job.Kind in [jkInstall, jkUpdate, jkRemove, jkInstallRelease, jkRollback, jkInstallFrom, jkPortfolioInstall]) and OfferSendLog then
      OfferLog(Job)
    else
      ReportError(Job.Error, SideBar(Job.Kind));
  end
  else
    case Job.Kind of
      jkRefresh:
      begin
        // Entries the engine could not use, by reason, then the count of the rest.
        LogSkipped;
        AddLogAs(lkSuccess, 'The catalog lists ' + Plural(FCatalog.Installable, 'package', 'packages') + '.');
        if FCatalog.Skipped.Count = 0 then NoticeToast.Show('The catalog lists ' + Plural(FCatalog.Installable, 'package', 'packages') + '.')
        else
          NoticeToast.Show('The catalog lists ' + Plural(FCatalog.Installable, 'package', 'packages') + '. ' + IntToStr(FCatalog.Skipped.Count) + ' left out, see the log.');
      end;
      jkInstall:
      begin
        AddLogAs(lkSuccess, 'Done.');
        if Job.NothingDone then NoticeToast.Show('Nothing was installed: ' + Job.Target + ' keeps what it has.')
        else if (Job.Build <> nil) and (Job.Build.Directory = '') then
        begin
          NoticeToast.Show(Job.Title + ' added to the compiler paths of ' + Job.Target);
          // The compiler reads the paths once this line is in its fpc.cfg.
          if not FIncludeTold then
          begin
            FIncludeTold := True;
            Ask('Your compiler reads these paths once its fpc.cfg has this line: #INCLUDE ' + DataRoot + PathDelim + 'fpc-units.cfg',
              mtInformation, [mrYes, 'Copy the line'], 'include');
          end;
        end
        else if Job.Options.InstallIDE then NoticeToast.Show(Job.Title + ' installed into the IDE of ' + Job.Target)
        else if Job.Options.Compile then NoticeToast.Show(Job.Title + ' installed into ' + Job.Target + ' and compiled')
        else
          NoticeToast.Show(Job.Title + ' installed into ' + Job.Target);
      end;
      jkUpdate:
      begin
        AddLogAs(lkSuccess, 'Done.');
        NoticeToast.Show('Newer releases installed.');
      end;
      jkRemove:
        if Job.Notes.Count = 0 then
        begin
          AddLogAs(lkSuccess, 'Done.');
          NoticeToast.Show(Job.Title + ' removed from ' + Job.Target);
        end
        else
          AddLogAs(lkWarning, 'Lazarus still holds ' + Job.Notes.Names[0] + ': its files stay.');
      jkReport:
        if Job.Left = 0 then
        begin
          AddLogAs(lkSuccess, 'Done.');
          NoticeToast.Show('Build reports sent.');
        end
        else
        begin
          AddLogAs(lkWarning, Plural(Job.Left, 'report was', 'reports were') + ' not sent and kept for later.');
          Ask(Plural(Job.Left, 'report was', 'reports were') + ' not sent and kept for later. Sending needs your API token for the site, set under Sites.',
            mtWarning, [mrYes, 'Sites...', mrNo, 'Show log'], 'reports');
        end;
      jkAddBuild, jkAddIni: if SelectedBuild <> nil then NoticeToast.Show('Added ' + SelectedBuild.Name + '.');
      jkInstallRelease:
      begin
        AddLogAs(lkSuccess, 'Done.');
        NoticeToast.Show(Job.Title + ' installed into ' + Job.Target);
      end;
      jkInstallFrom:
      begin
        AddLogAs(lkSuccess, 'Done.');
        NoticeToast.Show(Job.Title + ' installed into ' + Job.Target + '. It is marked unlisted.');
      end;
      jkHold:
        if Job.Flag then NoticeToast.Show(Job.Title + ' is held. Update all skips it.')
        else
          NoticeToast.Show(Job.Title + ' is no longer held.');
      jkRollback:
      begin
        AddLogAs(lkSuccess, 'Done.');
        NoticeToast.Show(Job.Title + ' rolled back in ' + Job.Target);
      end;
      jkPortfolioAdd: NoticeToast.Show(Job.Title + ' added to ' + ExtractFileName(Job.Ref));
      jkPortfolioCheck: PortfolioChecked(Job);
      jkPortfolioInstall:
      begin
        AddLogAs(lkSuccess, 'Done.');
        NoticeToast.Show('What ' + Job.Title + ' lists is installed in ' + Job.Target);
      end;
      jkPortfolioSave: PortfolioRead(Job);
      jkClean:
        if Job.Flag then CleanFound(TJSONObject(Job.Data))
        else
        begin
          AddLogAs(lkSuccess, 'Done.');
          NoticeToast.Show('Cleaned up: ' + SizeText(TJSONObject(Job.Data).Get('bytes', int64(0))) + ' freed');
        end;
      jkDoctor: DoctorFound(TJSONArray(Job.Data));
      jkSendLog:
      begin
        AddLogAs(lkSuccess, 'The site saved the log.');
        NoticeToast.Show('Log sent, thank you.');
      end;
      else
        ;
    end;
  // The first install from a catalog asks once whether installs may be counted.
  if (Job.Error = '') and not Job.NothingDone and (Job.Kind in [jkInstall, jkInstallRelease]) and not FCountAsked and (CountMode = 'ask') then
  begin
    FCountAsked := True;
    FCountEntry := Job.Entry;
    Ask('Count this install for the package''s popularity? Nothing about you is sent or kept.', mtConfirmation, [mrYes, 'Yes, count installs', mrNo, 'No'], 'count');
  end;
  ShowAudit;
  // Lazarus still links the package: its lazbuild cannot take a link away.
  if (Job.Kind = jkRemove) and (Job.Notes.Count > 0) then
  begin
    FRemoveAsk.Entry := Job.Entry;
    FRemoveAsk.Title := Job.Title;
    FreeAndNil(FRemoveAsk.Build);
    FRemoveAsk.Build := CopyBuild(Job.Build);
    FRemoveAsk.Target := Job.Target;
    Ask(RetainedText(Job.Notes, Job.Target), mtWarning, [mrRetry, 'Remove again', mrCancel, 'Close'], 'retained');
  end;
  // Newer releases are announced once per count.
  if (FOutdated <> nil) and (FOutdated.Count <> FToldUpdates) and not Busy then
  begin
    FToldUpdates := FOutdated.Count;
    NoticeBar.Hide('updates');
    if FOutdated.Count > 0 then Ask(Plural(FOutdated.Count, 'package', 'packages') + ' can be updated.', mtInformation, [mrYes, 'Update all'], 'updates');
    QueueNoticeChanged;
  end;
  // An installation chosen in the portfolio dialog was read: now the portfolio is compared with it.
  if (Job.Kind = jkState) and (FPortfolioNext <> '') then
  begin
    Words := FPortfolioNext;
    FPortfolioNext := '';
    if (Job.Error = '') and not Busy and not FClosing then CheckPortfolio(Words);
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
  Result := QuestionDlg('Run what the package files name?', Body, mtWarning, [mrYes, 'Run them and compile', mrCancel, 'Cancel', 'IsDefault'], 0) = mrYes;
end;

{ Called by the worker, on the main thread, for a package that the
  installation already links from a folder that is not the program's own.
  Keeping it is the default. }
function TPcwMainForm.ConfirmReplace(Item: TJSONObject): boolean;
var
  Body: string;
begin
  Body := TargetText(SelectedBuild) + ' already links ' + Printable(Item.Get('package', '')) + ' ' + Printable(Item.Get('version', '')) +
    ' from a folder of your own:' + LineEnding + '    ' + Printable(Item.Get('path', '')) + LineEnding + LineEnding + 'Link the catalog''s ' +
    Printable(Item.Get('package', '')) + ' ' + Printable(Item.Get('new_version', '')) + ' (from ' + Printable(Item.Get('entry', '')) +
    ') instead?' + LineEnding + LineEnding + '"Keep mine" leaves your link as it is, and the rest of this install uses your copy.';
  Result := QuestionDlg('Replace a package of your own?', Body, mtConfirmation, [mrYes, 'Use the catalog''s copy', mrCancel, 'Keep mine', 'IsDefault'], 0) = mrYes;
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
    Body := Body + LineEnding + Printable(O.Get('name', '')) + ': ' + O.Get('reason', '') + LineEnding + '    ' + Printable(O.Get('key', '')) +
      ' on ' + Printable(SiteHost(O.Get('site', ''))) + LineEnding;
  end;
  Body := Body + LineEnding + 'Fetch them only if you trust where they come from.';
  Result := QuestionDlg('Also fetch these?', Body, mtWarning, [mrYes, 'Fetch and install', mrCancel, 'Cancel', 'IsDefault'], 0) = mrYes;
end;

{ Reads the cached index of every site into the window's own catalog. }
procedure TPcwMainForm.LoadCatalog;
var
  Sites, Names: TStringList;
  I: integer;
  S: string;
  Started: QWord;
begin
  FSelected := nil;
  FShown.Clear;
  CatalogList.Items.Clear;
  FreeAndNil(FCatalog);
  FCatalog := TCatalog.Create;
  FCatalog.Applications := AppsCheck.Checked;
  Started := GetTickCount64;
  Sites := LoadSites;
  try
    FSiteCount := Sites.Count;
    for S in Sites do
    try
      FCatalog.LoadCache(S);
    except
      on E: Exception do AddLogAs(lkError, 'Error: ' + S + ': ' + E.Message);
    end;
  finally
    Sites.Free;
  end;
  FSharedNames.Clear;
  Names := TStringList.Create;
  try
    // Each entry under its name, letter case aside: names with two or more entries are shared.
    for I := 0 to FCatalog.Entries.Count - 1 do Names.AddObject(LowerCase(TCatalogEntry(FCatalog.Entries[I]).Name), TObject(FCatalog.Entries[I]));
    Names.Sort;
    for I := 0 to Names.Count - 1 do
      if ((I > 0) and (Names[I - 1] = Names[I])) or ((I < Names.Count - 1) and (Names[I + 1] = Names[I])) then
        FSharedNames.Values[TCatalogEntry(Names.Objects[I]).Identity] := OwnerOf(TCatalogEntry(Names.Objects[I]).Key);
    // Two owners of one name on two hosts: the host is named too.
    for I := 0 to Names.Count - 1 do
      if (I > 0) and (Names[I - 1] = Names[I]) and (OwnerOf(TCatalogEntry(Names.Objects[I - 1]).Key) = OwnerOf(TCatalogEntry(Names.Objects[I]).Key)) then
      begin
        FSharedNames.Values[TCatalogEntry(Names.Objects[I - 1]).Identity] := TCatalogEntry(Names.Objects[I - 1]).Key;
        FSharedNames.Values[TCatalogEntry(Names.Objects[I]).Identity] := TCatalogEntry(Names.Objects[I]).Key;
      end;
  finally
    Names.Free;
  end;
  if FTiming then AddLog('Timing: catalog of ' + IntToStr(FCatalog.Entries.Count) + ' entries read in ' + IntToStr(GetTickCount64 - Started) + ' ms');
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
  Started, Chosen: QWord;
  WasHidden: boolean;
  Counts: TStringList;
  Category: string;

{ Applications only with "Show applications". }
  function Listed(E: TCatalogEntry): boolean;
  begin
    Result := AppsCheck.Checked or not E.IsApplication;
  end;

  function OfferedCount: integer;
  var
    J: integer;
  begin
    Result := 0;
    for J := 0 to FCatalog.Entries.Count - 1 do
      if TCatalogEntry(FCatalog.Entries[J]).Offered and Listed(TCatalogEntry(FCatalog.Entries[J])) then Inc(Result);
  end;

begin
  Started := GetTickCount64;
  FCatalog.Applications := AppsCheck.Checked;
  WasHidden := not BodyPanel.Visible;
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
        if (E.Offered or UnreviewedCheck.Checked) and Listed(E) and (TestedWith(E, B, FWidgetset).State = tsWorks) then Inc(Works);
      end;
      if Works >= EnoughReports then TestedCombo.ItemIndex := FilterWorks
      else
        TestedCombo.ItemIndex := FilterAll;
    end;
    FShown.Clear;
    if UnitsCheck.Checked and (Trim(SearchEdit.Text) <> '') then
    begin
      // The entries the sites named for this unit.  Asked for when not known yet.
      Found := TFPList.Create;
      if FUnitsFor = Trim(SearchEdit.Text) then
        for I := 0 to FCatalog.Entries.Count - 1 do
          if FUnitHits.IndexOfName(TCatalogEntry(FCatalog.Entries[I]).Identity) >= 0 then Found.Add(FCatalog.Entries[I]);
    end
    else
      Found := FCatalog.Search(SearchEdit.Text);
    // How many of what the other choices leave each category has.
    Counts := TStringList.Create;
    Counts.Sorted := True;
    Counts.CaseSensitive := False;
    try
      for I := 0 to Found.Count - 1 do
      begin
        E := TCatalogEntry(Found[I]);
        // A project with no package file is no package, also when a unit search names it.
        if E.Packages.Count = 0 then Continue;
        if not (E.Offered or UnreviewedCheck.Checked) or not Listed(E) then Continue;
        if TestedCombo.ItemIndex <> FilterAll then
        begin
          State := TestedWith(E, B, FWidgetset).State;
          if (TestedCombo.ItemIndex = FilterWorks) and (State <> tsWorks) then Continue;
          if (TestedCombo.ItemIndex = FilterUntested) and (State <> tsUntested) then Continue;
          if (TestedCombo.ItemIndex = FilterFails) and (State <> tsFails) then Continue;
        end;
        for Category in E.CategoryNames do
        begin
          N := Counts.IndexOf(Category);
          if N < 0 then N := Counts.AddObject(Category, nil);
          Counts.Objects[N] := TObject(PtrInt(Counts.Objects[N]) + 1);
        end;
        if (FCategory <> '') and not E.InCategory(FCategory) then Continue;
        FShown.Add(E);
      end;
      FillCategories(Counts);
    finally
      Found.Free;
      Counts.Free;
    end;
    case SortCombo.ItemIndex of
      1: FShown.Sort(@ByRating);
      2: FShown.Sort(@ByStars);
      3: FShown.Sort(@ByRelease);
      else
        FShown.Sort(@ByName);
    end;
    Chosen := GetTickCount64;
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
  // Without a site there is nothing to search or sort yet.
  FilterPanel.Visible := FSiteCount > 0;
  BodyPanel.Visible := FCatalog.Entries.Count > 0;
  // The first step: the known site as the main button, any other beside it.
  AddSiteButton.Visible := FSiteCount = 0;
  AnotherSiteButton.Visible := FSiteCount = 0;
  AddSiteButton.Default := AddSiteButton.Visible and EmptyPanel.Visible;
  AddSiteButton.Caption := 'Add the ' + SiteHost(DefaultSite) + ' catalog';
  // The broker offers a first step.  With a site and nothing read, the shelf is empty.
  OfferImage.Visible := FSiteCount = 0;
  EmptyImage.Visible := FSiteCount > 0;
  // Only reviewed packages asked for, and the site has reviewed none yet.
  ShowAllButton.Visible := (FSiteCount > 0) and not UnreviewedCheck.Checked;
  ShowAllButton.Default := ShowAllButton.Visible and EmptyPanel.Visible;
  if FSiteCount = 0 then EmptyLabel.Caption := 'Add a catalog site to see the packages it lists.'
  else if not UnreviewedCheck.Checked then
    EmptyLabel.Caption := 'The site has not reviewed any package yet.'
  else
    EmptyLabel.Caption := 'The catalog has not been read yet. Refresh reads it again.';
  ListEmptyLabel.Visible := FShown.Count = 0;
  ListEmptyImage.Visible := FShown.Count = 0;
  // One picture at a time: with an empty list the other side stays blank.
  DetailEmptyBox.Visible := FShown.Count > 0;
  CatalogList.Visible := FShown.Count > 0;
  if UnitsCheck.Checked and (Trim(SearchEdit.Text) <> '') and (FUnitsFor <> Trim(SearchEdit.Text)) then
  begin
    ListEmptyLabel.Caption := 'Asking the sites which packages have this unit.';
    AskUnits;
  end
  else if UnitsCheck.Checked and (Trim(SearchEdit.Text) <> '') then ListEmptyLabel.Caption :=
      'No listed package has a unit of that name. Unit names are matched as the site knows them.'
  else if not UnreviewedCheck.Checked and (OfferedCount = 0) then
    ListEmptyLabel.Caption := 'This site has not reviewed any package yet, so the list is empty. ' +
      'Check "Show packages not reviewed yet" below to list every package it has read and tested.'
  else if FCategory <> '' then ListEmptyLabel.Caption := 'No package of the category ' + FCategory + ' is left by the choices above. Choose "All categories" to see the others.'
  else if (Trim(SearchEdit.Text) <> '') and (TestedCombo.ItemIndex <> FilterAll) then
    ListEmptyLabel.Caption := 'No package in this view matches the search. Choose "All" above to search every package.'
  else if Trim(SearchEdit.Text) <> '' then ListEmptyLabel.Caption := 'No package matches the search.'
  else if TestedCombo.ItemIndex <> FilterAll then ListEmptyLabel.Caption := 'No package in this view. Choose "All" above.'
  else
    ListEmptyLabel.Caption := 'Every package here is waiting for review. Check the box below to list them.';
  N := 0;
  for I := 0 to FCatalog.Entries.Count - 1 do
    if (TCatalogEntry(FCatalog.Entries[I]).Offered or UnreviewedCheck.Checked) and (TCatalogEntry(FCatalog.Entries[I]).Packages.Count > 0) and
      Listed(TCatalogEntry(FCatalog.Entries[I])) then Inc(N);
  if FShown.Count = N then CountLabel.Caption := Plural(N, 'package', 'packages')
  else
    CountLabel.Caption := IntToStr(FShown.Count) + ' of ' + IntToStr(N);
  ShowDetail;
  // GTK3 shows every child of a panel that is shown, and a hidden tab
  // control is not kept out of that.  It is hidden once more.
  if WasHidden and BodyPanel.Visible and not DetailPages.Visible then
  begin
    DetailPages.Visible := True;
    DetailPages.Visible := False;
  end;
  // The first-run buttons are gone: the search box takes the keys.
  if WasHidden and BodyPanel.Visible and Showing and ((ActiveControl = nil) or (ActiveControl = AddSiteButton) or (ActiveControl = AnotherSiteButton) or
    (ActiveControl = Pages))
  then SearchEdit.SetFocus;
  UpdateControls;
  if FTiming then
    AddLog('Timing: ' + IntToStr(FShown.Count) + ' of ' + IntToStr(FCatalog.Entries.Count) + ' entries chosen in ' + IntToStr(Chosen - Started) +
      ' ms, list shown in ' + IntToStr(GetTickCount64 - Chosen) + ' ms');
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
  Add('-', nil);
  Add('Install from a file, folder or address...', @FromClick);
end;

{ The chosen installation changed: what it holds is read again. }
procedure TPcwMainForm.BuildChosen;
var
  B: TBuild;
  Job: TPcwJob;
begin
  B := SelectedBuild;
  DropQuestions('another installation was chosen');
  FWidgetset := '';
  if (B <> nil) and (B.Directory <> '') then FWidgetset := B.DefaultWidgetset;
  FreeAndNil(FSavedProviders);
  try
    // A compiler alone is the engine's use without a build.
    if (B <> nil) and (B.Directory = '') then FSavedProviders := SavedProviders(nil)
    else
      FSavedProviders := SavedProviders(B);
  except
    on E: Exception do AddLogAs(lkError, 'Error: ' + E.Message);
  end;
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
      on E: Exception do AddLogAs(lkError, 'Error: ' + E.Message);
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
  AddLogAs(lkStep, 'Looking for Lazarus builds and compilers.');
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
  AddLogAs(lkStep, 'Add the build in ' + Directory + '.');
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
  AddLogAs(lkStep, 'Add the build that ' + IniDialog.FileName + ' names.');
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
var
  CheckSetup, Known: boolean;
begin
  if Busy then Exit;
  if not EditSites(Self, CheckSetup) then
  begin
    if CheckSetup then
    begin
      AddLogAs(lkStep, 'Check the setup.');
      Start(NewJob(jkDoctor));
    end;
    Exit;
  end;
  FUpdating := True;
  try
    UnreviewedCheck.Checked := AnySiteWantsAll(Known) or (not Known and ListUnreviewedByDefault);
  finally
    FUpdating := False;
  end;
  LoadCatalog;
  if FSiteCount > 0 then RefreshClick(nil);
end;

{ True when a site sends the packages it has not reviewed.  Known is
  False when there is no site to ask. }
function TPcwMainForm.AnySiteWantsAll(out Known: boolean): boolean;
var
  Sites: TStringList;
  S: string;
begin
  Result := False;
  Sites := LoadSites;
  try
    Known := Sites.Count > 0;
    for S in Sites do
      if SiteWantsAll(S) then Result := True;
  finally
    Sites.Free;
  end;
end;

{ The list's box and the sites' box are one choice: the sites are told,
  and read again when that changes what they send. }
procedure TPcwMainForm.UnreviewedChange(Sender: TObject);
var
  Sites: TStringList;
  S: string;
  Altered: boolean;
begin
  if FUpdating then Exit;
  Altered := False;
  Sites := LoadSites;
  try
    try
      LockState;
      try
        for S in Sites do
          if SiteWantsAll(S) <> UnreviewedCheck.Checked then
          begin
            SetSiteWantsAll(S, UnreviewedCheck.Checked);
            Altered := True;
          end;
      finally
        UnlockState;
      end;
    except
      on E: Exception do AddLogAs(lkError, 'Error: ' + E.Message);
    end;
  finally
    Sites.Free;
  end;
  ApplyFilter;
  if Altered and not Busy then RefreshClick(nil);
end;

{ The way back when only reviewed packages were asked for and there are none:
  the same as checking "Show packages not reviewed yet" under the list. }
procedure TPcwMainForm.ShowAllClick(Sender: TObject);
begin
  UnreviewedCheck.Checked := True;
end;

{ The first step on a new computer: the catalog site this program knows. }
procedure TPcwMainForm.AddDefaultSiteClick(Sender: TObject);
begin
  if FSiteCount > 0 then Exit;
  try
    AddSite(DefaultSite, ListUnreviewedByDefault);
  except
    on E: Exception do
    begin
      ReportError(E.Message);
      Exit;
    end;
  end;
  AddLog('Added the catalog site ' + DefaultSite + '.');
  LoadCatalog;
  // Read it after the step that runs now, if one does.
  AddLogAs(lkStep, 'Read the catalog.');
  Start(NewJob(jkRefresh));
end;

procedure TPcwMainForm.RefreshClick(Sender: TObject);
begin
  if Busy then Exit;
  if FSiteCount = 0 then
  begin
    SitesClick(nil);
    Exit;
  end;
  AddLogAs(lkStep, 'Read the catalog.');
  Start(NewJob(jkRefresh));
end;

procedure TPcwMainForm.SearchChange(Sender: TObject);
begin
  SearchTimer.Enabled := False;
  SearchTimer.Enabled := True;
end;

procedure TPcwMainForm.SearchKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
begin
  if (Key = VK_ESCAPE) and (SearchEdit.Text <> '') then
  begin
    Key := 0;
    SearchEdit.Clear;
  end
  else if (Key = VK_DOWN) and CatalogList.Visible then
  begin
    // Down leaves the box for the list.
    Key := 0;
    CatalogList.SetFocus;
    if (CatalogList.ItemIndex < 0) and (CatalogList.Count > 0) then
    begin
      CatalogList.ItemIndex := 0;
      CatalogListSelect(CatalogList, True);
    end;
  end;
end;

procedure TPcwMainForm.SearchTimerTimer(Sender: TObject);
begin
  SearchTimer.Enabled := False;
  ApplyFilter;
end;

{ The category box: "All categories", then each category with its count,
  by name, "Other" last.  The chosen one stays even when none is left. }
procedure TPcwMainForm.FillCategories(Counts: TStringList);
var
  Names: TStringList;
  I, Other: integer;
begin
  Names := TStringList.Create;
  try
    Names.Sorted := True;
    Names.CaseSensitive := False;
    Names.Duplicates := dupIgnore;
    for I := 0 to Counts.Count - 1 do Names.Add(Counts[I]);
    if FCategory <> '' then Names.Add(FCategory);
    Names.Sorted := False;
    Other := Names.IndexOf('Other');
    if Other >= 0 then Names.Move(Other, Names.Count - 1);
    CategoryCombo.Items.BeginUpdate;
    try
      CategoryCombo.Items.Clear;
      FCategoryItems.Clear;
      CategoryCombo.Items.Add('All categories');
      FCategoryItems.Add('');
      CategoryCombo.ItemIndex := 0;
      for I := 0 to Names.Count - 1 do
      begin
        Other := Counts.IndexOf(Names[I]);
        if Other >= 0 then Other := PtrInt(Counts.Objects[Other])
        else
          Other := 0;
        CategoryCombo.Items.Add(Names[I] + ' (' + IntToStr(Other) + ')');
        FCategoryItems.Add(Names[I]);
        if SameText(Names[I], FCategory) then CategoryCombo.ItemIndex := I + 1;
      end;
    finally
      CategoryCombo.Items.EndUpdate;
    end;
  finally
    Names.Free;
  end;
end;

procedure TPcwMainForm.CategoryChange(Sender: TObject);
begin
  if FUpdating or (CategoryCombo.ItemIndex < 0) or (CategoryCombo.ItemIndex >= FCategoryItems.Count) then Exit;
  FCategory := FCategoryItems[CategoryCombo.ItemIndex];
  ApplyFilter;
end;

function TPcwMainForm.CategoryAt(X, Y: integer): string;
var
  I: integer;
begin
  Result := '';
  for I := 0 to High(FCategoryRects) do
    if PtInRect(FCategoryRects[I], Point(X, Y)) then Exit(FCategoryLinks[I]);
end;

{ The package whose kept choice the "Ask again" at X, Y takes back, or ''. }
function TPcwMainForm.ForgetAt(X, Y: integer): string;
var
  I: integer;
begin
  Result := '';
  for I := 0 to High(FForgetRects) do
    if PtInRect(FForgetRects[I], Point(X, Y)) then Exit(FForgetNames[I]);
end;

procedure TPcwMainForm.DetailPaintMouseMove(Sender: TObject; Shift: TShiftState; X, Y: integer);
begin
  if (CategoryAt(X, Y) <> '') or PtInRect(FProgramsRect, Point(X, Y)) or (ForgetAt(X, Y) <> '') then DetailPaint.Cursor := crHandPoint
  else
    DetailPaint.Cursor := crDefault;
end;

{ A category on the About page narrows the list to it.  The link after
  the program files opens or closes their list. }
procedure TPcwMainForm.DetailPaintMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: integer);
var
  Category: string;
begin
  Category := ForgetAt(X, Y);
  if (Button = mbLeft) and (Category <> '') then
  begin
    try
      SaveProviderFor(ChoicesKey(SelectedBuild), Category, '');
      if FSavedProviders <> nil then FSavedProviders.Values[Category] := '';
      AddLogAs(lkStep, 'The project chosen for ' + Category + ' in ' + TargetText(SelectedBuild) + ' is forgotten. The next install asks again.');
    except
      on E: Exception do AddLogAs(lkError, 'Error: ' + E.Message);
    end;
    LayoutAbout;
    DetailPaint.Invalidate;
    Exit;
  end;
  if (Button = mbLeft) and PtInRect(FProgramsRect, Point(X, Y)) then
  begin
    FProgramsOpen := not FProgramsOpen;
    LayoutAbout;
    DetailPaint.Invalidate;
    Exit;
  end;
  Category := CategoryAt(X, Y);
  if (Button <> mbLeft) or (Category = '') then Exit;
  FCategory := Category;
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

{$IFDEF LCLCocoa}
{ macOS: the application menu.  A first menu item captioned with the
  Apple logo (U+F8FF) is the one the LCL makes the application menu, and
  it adds Hide and Quit (Cmd+Q) to it.  No menu bar is shown elsewhere. }
procedure TPcwMainForm.MakeApplicationMenu;
var
  Bar: TMainMenu;
  Apple, Item: TMenuItem;
begin
  Bar := TMainMenu.Create(Self);
  Apple := TMenuItem.Create(Self);
  Apple.Caption := #$EF#$A3#$BF;
  Bar.Items.Add(Apple);
  Item := TMenuItem.Create(Self);
  Item.Caption := 'About ' + ProductName;
  Item.OnClick := @AboutClick;
  Apple.Add(Item);
  Menu := Bar;
end;

{$ENDIF}

procedure TPcwMainForm.AboutClick(Sender: TObject);
begin
  ShowAbout(Self, VersionLabel.Caption);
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
  Pad, X, Y, Right, W, H, Built, Failed, Tail: integer;
  Words, Wide: string;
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
  if FTiming then
  begin
    if FDrawCount = 0 then FDrawFirst := GetTickCount64;
    Inc(FDrawCount);
    FDrawLast := GetTickCount64;
  end;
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
  // The rating at the right of the first line, or the stars on the code
  // host while the list is sorted by them.
  Words := '';
  if (SortCombo.ItemIndex = 2) and (E.Stars > 0) then Words := Plural(E.Stars, 'star', 'stars')
  else if E.Rating <> '' then Words := Star + ' ' + E.Rating;
  if Words <> '' then
  begin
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
  // Two entries of one name: the row says whose it is, from its key.
  if FSharedNames.IndexOfName(E.Identity) >= 0 then
  begin
    if Words <> '' then Words := Words + Dot;
    Words := Words + 'by ' + FSharedNames.Values[E.Identity];
  end;
  // With several sites the row says which one the entry is from.
  if FSiteCount > 1 then
  begin
    if Words <> '' then Words := Words + Dot;
    Words := Words + SiteHost(E.Site);
  end;
  if Words <> '' then C.TextOut(X + W, Y, Fit(C, Words, Right - X - W));
  Inc(Y, H + Scale96ToFont(2));
  Right := ARect.Right - Pad;
  // Found by a unit: the row names it instead of the summary.
  if UnitsCheck.Checked and (FUnitHits.IndexOfName(E.Identity) >= 0) then C.TextOut(X, Y, Fit(C, 'has unit ' + FUnitHits.Values[E.Identity], Right - X))
  else
    C.TextOut(X, Y, Fit(C, E.Summary, Right - X));
  Inc(Y, C.TextHeight('Ag') + Scale96ToFont(7));
  C.Font.Height := -Scale96ToFont(11);
  H := C.TextHeight('Ag') + Scale96ToFont(4);
  // The badges about the package itself keep their room at the end: the
  // others get what is left, the build counts in short forms when needed.
  Wide := 'contains programs';
  Tail := 0;
  if not E.Offered then Inc(Tail, C.TextWidth('not reviewed') + Scale96ToFont(22));
  if E.Programs > 0 then
  begin
    if X + Tail + C.TextWidth(Wide) + Scale96ToFont(22) > Right + Scale96ToFont(6) then Wide := 'programs';
    Inc(Tail, C.TextWidth(Wide) + Scale96ToFont(22));
  end;
  Dec(Right, Tail);
  // Withdrawn comes first: the latest release, or the one that is installed.
  if FCatalog.IsWithdrawn(E.Site, E.Key, E.Commit, Words, Words) or ((InstalledRowOf(E) <> nil) and InstalledRowOf(E).Get('withdrawn', False)) then
    Pill('withdrawn', RedBase);
  if SelectedBuild <> nil then
  begin
    Info := TestedWith(E, SelectedBuild, FWidgetset);
    case Info.State of
      tsWorks: Pill('works with yours', GreenBase);
      tsFails: Pill('fails with yours', RedBase);
      else
        Pill('not tested with yours', GrayBase);
    end;
  end;
  CountSetups(E, Built, Failed);
  Words := '';
  if Built > 0 then Words := 'builds on ' + Plural(Built, 'setup', 'setups');
  W := 0;
  if Built > 0 then Inc(W, C.TextWidth(Words) + Scale96ToFont(22));
  if Failed > 0 then Inc(W, C.TextWidth('fails on ' + IntToStr(Failed)) + Scale96ToFont(22));
  if X + W > Right + Scale96ToFont(6) then Words := 'builds on ' + IntToStr(Built);
  if Built > 0 then Pill(Words, GreenBase);
  if Failed > 0 then Pill('fails on ' + IntToStr(Failed), RedBase);
  Inc(Right, Tail);
  if not E.Offered then Pill('not reviewed', GrayBase);
  if E.Programs > 0 then Pill(Wide, GrayBase);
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
  HideNotice('install');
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

{ Which plan the About page may show: the selected entry for the chosen installation. }
function TPcwMainForm.PlanKey: string;
begin
  Result := '';
  if (FSelected = nil) or (SelectedBuild = nil) then Exit;
  Result := FSelected.Identity + '|' + SelectedBuild.Identity;
end;

procedure TPcwMainForm.ShowDetail;
var
  E: TCatalogEntry;
begin
  E := FSelected;
  DetailEmpty.Visible := E = nil;
  DetailHeader.Visible := E <> nil;
  DetailPages.Visible := E <> nil;
  // Once shown: GTK3 complains when a hidden tab control is given a size.
  if (E <> nil) and not FDetailWheelKept then
  begin
    FDetailWheelKept := True;
    KeepTabOnWheel(DetailPages);
  end;
  DetailTimer.Enabled := False;
  if E = nil then
  begin
    LayoutDetail;
    Exit;
  end;
  if E.Title <> '' then DetailTitle.Caption := WithoutAddresses(E.Title)
  else
    DetailTitle.Caption := E.Name;
  SummaryLabel.Caption := WithoutAddresses(E.Summary);
  PageButton.Visible := (E.Page <> '') or (E.URL <> '');
  RateButton.Visible := E.Page <> '';
  AskButton.Visible := not E.Offered and (E.Page <> '');
  VersionsButton.Visible := E.ID > 0;
  LayoutDetail;
  if E.Identity <> FAboutFor then
  begin
    FAboutFor := E.Identity;
    FProgramsOpen := False;
    DetailBox.VertScrollBar.Position := 0;
  end;
  LayoutAbout;
  DetailPaint.Invalidate;
  ShowTested;
  // The README and the install plan are asked for once the selection rests.
  DetailTimer.Enabled := True;
end;

procedure TPcwMainForm.DetailTimerTimer(Sender: TObject);
var
  Job: TPcwJob;
begin
  DetailTimer.Enabled := False;
  if FSelected = nil then Exit;
  ShowReadme;
  if (PlanKey = '') or (PlanKey = FPlanFor) then Exit;
  Job := NewJob(jkPlan);
  Job.Entry := FSelected.Identity;
  // Says which entry and installation the plan is for when it comes back.
  Job.Target := PlanKey;
  Start(Job);
end;

{ The About page: the state for the chosen installation, the facts of the
  release, and one card per package file.  With Draw off it only measures.
  Returns the height the page needs at width W. }
function TPcwMainForm.DrawAbout(C: TCanvas; W: integer; Draw: boolean): integer;
var
  E: TCatalogEntry;
  B: TBuild;
  Info: TTestedInfo;
  M, Y, LH, X, I, J, ValueX, Pad, CardTop, CardBottom, Gap, ButtonsWide: integer;
  Fore, Muted, Edge: TColor;
  Words, Yours: string;
  P: TCatalogPackage;
  Planned, CompilerOnly: boolean;
  Items: TJSONArray;
  O: TJSONObject;
  Category, Link, Path: string;
  Tall: integer;
  Scan: TArchiveScan;
  Shade: TColor;

  procedure Put(AX, AY: integer; const Body: string; Color: TColor; Bold: boolean = False);
  begin
    if Bold then C.Font.Style := [fsBold]
    else
      C.Font.Style := [];
    if not Draw then Exit;
    C.Font.Color := Color;
    C.TextOut(AX, AY, Body);
  end;

  function Wide(const Body: string; Bold: boolean = False): integer;
  begin
    if Bold then C.Font.Style := [fsBold]
    else
      C.Font.Style := [];
    Result := C.TextWidth(Body);
  end;

  { Body wrapped at spaces into Room pixels, Limit lines at most.  Returns the height used. }
  function Wrapped(AX, AY, Room, Limit: integer; const Body: string; Color: TColor): integer;
  var
    Rest: string;
    K, Last, Lines, Tight: integer;
  begin
    // Lines of one text stand closer than the lines of two facts.
    Tight := C.TextHeight('Ag') + Scale96ToFont(3);
    Result := 0;
    Rest := Trim(Body);
    Lines := 0;
    C.Font.Style := [];
    while Rest <> '' do
    begin
      Inc(Lines);
      if (Lines >= Limit) or (C.TextWidth(Rest) <= Room) then
      begin
        Put(AX, AY + Result, Fit(C, Rest, Room), Color);
        Inc(Result, LH);
        Break;
      end;
      Last := 0;
      for K := 1 to Length(Rest) do
        if Rest[K] = ' ' then
          if C.TextWidth(Copy(Rest, 1, K - 1)) <= Room then Last := K
          else
            Break;
      // one word wider than the room is cut
      if Last = 0 then
      begin
        Last := Pos(' ', Rest);
        if Last = 0 then Last := Length(Rest);
        Put(AX, AY + Result, Fit(C, Copy(Rest, 1, Last), Room), Color);
      end
      else
        Put(AX, AY + Result, Copy(Rest, 1, Last - 1), Color);
      Inc(Result, Tight);
      Delete(Rest, 1, Last);
      Rest := TrimLeft(Rest);
    end;
  end;

  { A small rounded badge.  Returns its width. }
  function Pill(AX, AY: integer; const Body: string; Base: TColor): integer;
  var
    Tall: integer;
  begin
    C.Font.Style := [];
    C.Font.Height := -Scale96ToFont(11);
    Tall := C.TextHeight('Ag') + Scale96ToFont(4);
    Result := C.TextWidth(Body) + Scale96ToFont(16);
    if Draw then
    begin
      C.Brush.Style := bsSolid;
      C.Brush.Color := Mix(clWindow, Base, 0.16);
      C.Pen.Color := C.Brush.Color;
      C.RoundRect(AX, AY + (LH - Tall) div 2 - Scale96ToFont(3), AX + Result, AY + (LH - Tall) div 2 - Scale96ToFont(3) + Tall, Tall, Tall);
      C.Brush.Style := bsClear;
      C.Font.Color := Mix(clWindowText, Base, 0.7);
      C.TextOut(AX + Scale96ToFont(8), AY + (LH - Tall) div 2 - Scale96ToFont(3) + (Tall - C.TextHeight(Body)) div 2, Body);
    end;
    C.Font.Height := Font.Height;
  end;

  procedure Fact(const Title, Body: string);
  begin
    if Body = '' then Exit;
    Put(M, Y, Title, Muted);
    Inc(Y, Wrapped(ValueX, Y, W - M - ValueX, 2, Body, Fore));
  end;

  { A mark and a line of a card.  A note too long for the rest of the
    line goes under it, wrapped.  Returns the height used. }
  function Marked(AX, AY: integer; const Mark: string; Color: TColor; const Body, Note: string): integer;
  var
    Room: integer;
  begin
    Result := LH;
    Put(AX, AY, Mark, Color);
    Put(AX + Scale96ToFont(22), AY, Body, Fore);
    if Note = '' then Exit;
    Room := W - M - Pad - (AX + Scale96ToFont(34) + Wide(Body));
    if Wide(Note) <= Room then Put(AX + Scale96ToFont(34) + Wide(Body), AY, Note, Muted)
    else
      Inc(Result, Wrapped(AX + Scale96ToFont(22), AY + LH, W - M - Pad - AX - Scale96ToFont(22), 2, Note, Muted));
  end;

  { One package file.  Returns where its card ends. }
  function Card(ATop: integer): integer;
  var
    R: TRequirement;
    Needs, Note, Kind, Why: string;
    Dep: TCatalogPackage;
    Theirs: TKnownPackage;
    K, Right, Others: integer;
    Asked: boolean;
  begin
    Result := ATop + Pad;
    X := M + Pad;
    Right := W - M - Pad;
    Put(X, Result, Fit(C, P.Name, Right - X), Fore, True);
    K := X + Wide(P.Name, True) + Scale96ToFont(10);
    Kind := KindName(P.Kind);
    if K + Wide(P.Version) + Scale96ToFont(16) + Wide(Kind) <= Right then
    begin
      Put(K, Result, P.Version, Muted);
      Put(Right - Wide(Kind), Result, Kind, Muted);
      Inc(Result, LH);
    end
    else
    begin
      Inc(Result, LH);
      Put(X, Result, Fit(C, P.Version + Dot + Kind, Right - X), Muted);
      Inc(Result, LH);
    end;
    Note := WithoutAddresses(P.Author);
    if Note <> '' then Inc(Result, Wrapped(X, Result, Right - X, 1, 'By ' + Note, Muted));
    Note := WithoutAddresses(P.Description);
    if Note <> '' then Inc(Result, Wrapped(X, Result, Right - X, 3, Note, Fore));
    // A copy of a package another project is the home of.
    if P.Home = phCopy then
      if P.HomeKey <> '' then
        Inc(Result, Wrapped(X, Result, Right - X, 2, 'A copy. The site names ' + P.HomeKey +
          ' the home of this package: other packages that need it get it from there.', Muted))
      else
        Inc(Result, Wrapped(X, Result, Right - X, 2, 'A copy of a package another project is the home of.', Muted));
    Inc(Result, Scale96ToFont(4));
    if Length(P.Requires) = 0 then
    begin
      Put(X, Result, 'Requires nothing else.', Muted);
      Inc(Result, LH);
    end
    else
    begin
      Put(X, Result, 'Requires', Muted);
      Inc(Result, LH);
    end;
    for R in P.Requires do
    begin
      Needs := R.Name;
      if R.Minimum <> '' then Needs := Needs + ' ' + R.Minimum + ' or newer';
      if FKnown = nil then Inc(Result, Marked(X, Result, '·', Muted, Needs, ''))
      else
        case RequirementState(FCatalog, FKnown, R, CompilerOnly, E.Site) of
          rsPresent:
          begin
            // One the user linked from a folder of their own is used as it is.
            Note := 'in ' + TargetText(B);
            for K := 0 to FKnown.Count - 1 do
            begin
              Theirs := TKnownPackage(FKnown[K]);
              if SameText(Theirs.Name, R.Name) and Theirs.Linked and not Theirs.Shipped and not Theirs.Managed then
                Note := Note + ', from your own folder ' + ExtractFileDir(Theirs.Filename);
            end;
            Inc(Result, Marked(X, Result, CheckMark, Mix(clWindowText, GreenBase, 0.75), Needs, Note));
          end;
          rsCatalog:
          begin
            Note := 'will be fetched from the catalog';
            // A package of this project comes with it.  Of the projects
            // that carry a copy, the one an install would take is named.
            Dep := nil;
            for K := 0 to E.Packages.Count - 1 do
              if SameText(TCatalogPackage(E.Packages[K]).Name, R.Name) then Note := 'comes with this project';
            if Note <> 'comes with this project' then Dep := ChooseProvider(FCatalog, R.Name, R.Minimum, E.Site, B, FWidgetset, nil, Others, Why, FSavedProviders);
            if Dep <> nil then
            begin
              Note := 'will be fetched with ' + Dep.Entry.Name;
              if Others > 0 then Note := Note + ' (' + OthersText(Others) + ')';
              if Why = 'you chose it before' then Note := Note + ', as you chose'
              else if Why = 'the site names it the package''s home' then Note := Note + ', its home'
              else if Pos('the index here does not have it', Why) > 0 then Note := Note + ', a copy: its home is not in the index, so an install asks which project to take'
              else if Dep.Entry.IsApplication then Note := Note + ', an application: an install asks which project to take'
              else if not Dep.Entry.Offered then Note := Note + ', not reviewed yet: an install asks which project to take';
              if Dep.Entry.Site <> E.Site then Note := Note + ', from another site';
            end;
            Inc(Result, Marked(X, Result, FetchMark, Mix(clWindowText, clHighlight, 0.75), Needs, Note));
            // A choice kept from before can be taken back: the next install asks again.
            if (Dep <> nil) and (Why = 'you chose it before') then
            begin
              Put(X + Scale96ToFont(22), Result, 'Ask again', LinkColor);
              SetLength(FForgetRects, Length(FForgetRects) + 1);
              FForgetRects[High(FForgetRects)] := Rect(X + Scale96ToFont(22), Result, X + Scale96ToFont(22) + Wide('Ask again'), Result + LH - Scale96ToFont(4));
              SetLength(FForgetNames, Length(FForgetNames) + 1);
              FForgetNames[High(FForgetNames)] := R.Name;
              Inc(Result, LH);
            end;
          end;
          else
            Inc(Result, Marked(X, Result, CrossMark, Mix(clWindowText, RedBase, 0.75), Needs, 'missing: not in the catalog'));
        end;
    end;
    // What the package file itself asks for, once its archive is unpacked.
    if Planned and (Items <> nil) then
    begin
      Asked := False;
      Note := '';
      for K := 0 to Items.Count - 1 do
      begin
        O := Items.Objects[K];
        if not SameText(O.Get('package', ''), P.Name) then Continue;
        if O.Get('consent', False) then
        begin
          // The first of them brings the line that says what they are.
          if not Asked then
          begin
            Inc(Result, Scale96ToFont(4));
            Put(X, Result, WarnMark, Mix(clWindowText, AmberBase, 0.8));
            Inc(Result, Wrapped(X + Scale96ToFont(22), Result, Right - X - Scale96ToFont(22), 2,
              'Its package file names what runs at compile time. You are shown it again and asked first.', Fore));
          end;
          Asked := True;
          Inc(Result, Wrapped(X + Scale96ToFont(22), Result, Right - X - Scale96ToFont(22), 2, O.Get('what', '') + ': ' + Printable(O.Get('text', '')), Muted));
        end
        else
        begin
          if Note <> '' then Note := Note + ' ';
          Note := Note + Printable(O.Get('text', ''));
        end;
      end;
      if not Asked and (Note <> '') then Inc(Result, Scale96ToFont(4));
      if Note <> '' then
      begin
        Put(X, Result, WarnMark, Muted);
        Inc(Result, Wrapped(X + Scale96ToFont(22), Result, Right - X - Scale96ToFont(22), 2, 'Its package file sets compiler options of its own: ' + Note, Muted));
      end;
    end;
    Inc(Result, Pad - Scale96ToFont(4));
  end;

begin
  Result := 0;
  E := FSelected;
  B := SelectedBuild;
  FCategoryLinks := nil;
  FCategoryRects := nil;
  FProgramsRect := Rect(0, 0, 0, 0);
  FForgetRects := nil;
  FForgetNames := nil;
  if E = nil then Exit;
  C.Font.Assign(Font);
  C.Brush.Style := bsClear;
  Fore := clWindowText;
  Muted := Mix(clWindowText, clBtnFace, 0.45);
  Edge := Mix(clBtnFace, clWindowText, 0.18);
  M := Scale96ToFont(12);
  Pad := Scale96ToFont(12);
  Gap := Scale96ToFont(10);
  LH := C.TextHeight('Ag') + Scale96ToFont(7);
  Y := Scale96ToFont(14);
  CompilerOnly := (B <> nil) and (B.Directory = '');
  Planned := (FPlan <> nil) and (FPlanFor = PlanKey) and (PlanKey <> '');
  Items := nil;
  if Planned and FPlan.Get('build_commands_checked', False) then Items := FPlan.Get('build_commands', TJSONArray(nil));
  // The state for the chosen installation, in plain words.
  if B = nil then
  begin
    X := M + Pill(M, Y, 'no installation chosen', GrayBase) + Gap;
    Inc(Y, Wrapped(X, Y, W - M - X, 2, 'Choose where to install to see whether it builds with yours.', Fore));
  end
  else
  begin
    if CompilerOnly and (B.CompilerVersion <> '') then Yours := 'your FPC ' + B.CompilerVersion
    else if CompilerOnly then Yours := 'your compiler'
    else if B.Version = '' then Yours := 'your ' + B.Name
    else if B.CompilerVersion = '' then Yours := 'your Lazarus ' + B.Version
    else
      Yours := 'your Lazarus ' + B.Version + ' and FPC ' + B.CompilerVersion;
    Info := TestedWith(E, B, FWidgetset);
    case Info.State of
      tsWorks:
      begin
        X := M + Pill(M, Y, 'works with yours', GreenBase) + Gap;
        Words := 'Builds with ' + Yours + Dot + Plural(Info.Built, 'report', 'reports');
        if Info.Failed > 0 then Words := Words + Dot + IntToStr(Info.Failed) + ' failed';
        if Info.Loose then Words := Words + Dot + 'counted by major.minor';
      end;
      tsFails:
      begin
        X := M + Pill(M, Y, 'fails with yours', RedBase) + Gap;
        Words := 'Fails with ' + Yours + ': see Tested with';
      end;
      else
      begin
        X := M + Pill(M, Y, 'not tested with yours', GrayBase) + Gap;
        Words := 'Not tested with ' + Yours + ' yet';
      end;
    end;
    Inc(Y, Wrapped(X, Y, W - M - X, 2, Words, Fore));
  end;
  if E.IsApplication then
  begin
    X := M + Pill(M, Y, 'application', GrayBase) + Gap;
    Inc(Y, Wrapped(X, Y, W - M - X, 2, 'The site counts this project as an application. Its package files are mostly copies of other projects''.', Fore));
  end;
  if not E.Offered then
  begin
    X := M + Pill(M, Y, 'not reviewed', GrayBase) + Gap;
    Words := 'The site lists this package and has not looked at it yet.';
    if E.Requests > 0 then Words := Words + ' ' + Plural(E.Requests, 'member asked', 'members asked') + ' for this to be offered.';
    Inc(Y, Wrapped(X, Y, W - M - X, 2, Words, Fore));
  end;
  // What virus scanners said of the archive, and the programs it holds.
  if E.ZipURL <> '' then
  begin
    Shade := Muted;
    for Scan in E.Scans do
      if Scan.Outcome = 'found' then Shade := Mix(clWindowText, RedBase, 0.75);
    Inc(Y, Wrapped(M, Y, W - 2 * M, 2, E.ScanText, Shade));
  end;
  Words := E.ProgramsText;
  if (Words <> '') and E.ProgramsAllNamed then Inc(Y, Wrapped(M, Y, W - 2 * M, 2, Words, Muted))
  else if Words <> '' then
  begin
    // The whole list opens under the line.
    if FProgramsOpen then Link := 'Hide the list'
    else
      Link := 'Show the list';
    if Wide(Words) + Gap + Wide(Link) <= W - 2 * M then
    begin
      Put(M, Y, Words, Muted);
      X := M + Wide(Words) + Gap;
    end
    else
    begin
      Inc(Y, Wrapped(M, Y, W - 2 * M, 2, Words, Muted));
      X := M;
    end;
    Put(X, Y, Link, LinkColor);
    FProgramsRect := Rect(X, Y, X + Wide(Link), Y + LH - Scale96ToFont(4));
    Inc(Y, LH);
    if FProgramsOpen then
    begin
      for Path in E.ProgramFiles do
      begin
        Put(M + Scale96ToFont(16), Y, Fit(C, Path, W - 2 * M - Scale96ToFont(16)), Muted);
        Inc(Y, C.TextHeight('Ag') + Scale96ToFont(3));
      end;
      if E.Programs > Length(E.ProgramFiles) then
      begin
        Put(M + Scale96ToFont(16), Y, Fit(C, 'and ' + IntToStr(E.Programs - Length(E.ProgramFiles)) + ' more the site does not name',
          W - 2 * M - Scale96ToFont(16)), Muted);
        Inc(Y, C.TextHeight('Ag') + Scale96ToFont(3));
      end;
      Inc(Y, Scale96ToFont(6));
    end;
  end;
  // Mirrors and forks share names: a small line says there are others.
  J := 0;
  if FSharedNames.IndexOfName(E.Identity) >= 0 then
    for I := 0 to FCatalog.Entries.Count - 1 do
      if (TCatalogEntry(FCatalog.Entries[I]) <> E) and SameText(TCatalogEntry(FCatalog.Entries[I]).Name, E.Name) then Inc(J);
  if J > 0 then
  begin
    C.Font.Height := -Scale96ToFont(11);
    if J = 1 then Words := '1 other project has the same name.'
    else
      Words := IntToStr(J) + ' other projects have the same name.';
    if Draw then
    begin
      C.Font.Color := Muted;
      C.TextOut(M, Y, Words);
    end;
    Inc(Y, C.TextHeight('Ag') + Scale96ToFont(6));
    C.Font.Height := Font.Height;
  end;
  // A release the site took back, in the site's own words.
  if FCatalog.IsWithdrawn(E.Site, E.Key, E.Commit, Words, Yours) then
  begin
    X := M + Pill(M, Y, 'withdrawn', RedBase) + Gap;
    if Words <> '' then Words := 'The site withdrew this release: ' + Words
    else
      Words := 'The site withdrew this release. It cannot be installed.';
    Inc(Y, Wrapped(X, Y, W - M - X, 3, Words, Fore));
  end
  else if (InstalledRowOf(E) <> nil) and InstalledRowOf(E).Get('withdrawn', False) then
  begin
    X := M + Pill(M, Y, 'withdrawn', RedBase) + Gap;
    Words := 'The release you have installed was withdrawn by the site';
    if InstalledRowOf(E).Get('withdrawn_note', '') <> '' then Words := Words + ': ' + InstalledRowOf(E).Get('withdrawn_note', '')
    else
      Words := Words + '.';
    Inc(Y, Wrapped(X, Y, W - M - X, 3, Words, Fore));
  end;
  if (FInstalled <> nil) and (B <> nil) then
    for I := 0 to FInstalled.Count - 1 do
      if (FInstalled.Objects[I].Get('site', '') = E.Site) and (FInstalled.Objects[I].Get('key', '') = E.Key) then
      begin
        if FInstalled.Objects[I].Get('commit', '') = E.Commit then Words := 'this release'
        else
          Words := 'an earlier release, commit ' + Copy(FInstalled.Objects[I].Get('commit', ''), 1, 12);
        if FInstalledPicture <> nil then
        begin
          // A card with the picture of the installed state, and the words beside it.
          J := Scale96ToFont(64);
          CardBottom := J + 2 * Scale96ToFont(8);
          Inc(Y, Scale96ToFont(4));
          X := M + Scale96ToFont(12);
          if Draw then
          begin
            C.Brush.Style := bsSolid;
            C.Brush.Color := Mix(clWindow, GreenBase, 0.08);
            C.Pen.Color := Mix(clWindow, GreenBase, 0.35);
            C.RoundRect(M, Y, W - M, Y + CardBottom, Scale96ToFont(10), Scale96ToFont(10));
            C.StretchDraw(Rect(X, Y + Scale96ToFont(8), X + MulDiv(J, FInstalledPicture.Width, Max(1, FInstalledPicture.Height)), Y + Scale96ToFont(8) + J), FInstalledPicture);
            C.Brush.Style := bsClear;
          end;
          Inc(X, MulDiv(J, FInstalledPicture.Width, Max(1, FInstalledPicture.Height)) + Scale96ToFont(14));
          Put(X, Y + CardBottom div 2 - LH + Scale96ToFont(2), Fit(C, 'Installed in ' + TargetText(B), W - M - X - Scale96ToFont(8)), Fore, True);
          Words[1] := UpCase(Words[1]);
          Put(X, Y + CardBottom div 2 + Scale96ToFont(2), Fit(C, Words, W - M - X - Scale96ToFont(8)), Muted);
          Inc(Y, CardBottom + Scale96ToFont(8));
        end
        else
        begin
          X := M + Pill(M, Y, 'installed', GreenBase) + Gap;
          Inc(Y, Wrapped(X, Y, W - M - X, 2, 'Installed in ' + TargetText(B) + Dot + Words, Fore));
        end;
        Break;
      end;
  // A dependency that is asked about before anything is fetched.
  if Planned and (FPlan.Get('needs_confirmation', TJSONArray(nil)) <> nil) then
    for I := 0 to FPlan.Arrays['needs_confirmation'].Count - 1 do
    begin
      O := FPlan.Arrays['needs_confirmation'].Objects[I];
      if not O.Get('dependency', False) then Continue;
      Put(M, Y, WarnMark, Mix(clWindowText, AmberBase, 0.8));
      Inc(Y, Wrapped(M + Scale96ToFont(22), Y, W - 2 * M - Scale96ToFont(22), 2, 'Installing also fetches ' + Printable(O.Get('name', '')) +
        ', which is ' + O.Get('reason', '') + '. You are asked first.', Fore));
    end;
  // A package this installation already links from a folder of the user's own.
  if Planned and (FPlan.Get('replaces_link', TJSONArray(nil)) <> nil) then
    for I := 0 to FPlan.Arrays['replaces_link'].Count - 1 do
    begin
      O := FPlan.Arrays['replaces_link'].Objects[I];
      Put(M, Y, WarnMark, Mix(clWindowText, AmberBase, 0.8));
      Inc(Y, Wrapped(M + Scale96ToFont(22), Y, W - 2 * M - Scale96ToFont(22), 3, TargetText(B) + ' already links ' + Printable(O.Get('package', '')) +
        ' ' + Printable(O.Get('version', '')) + ' from a folder of your own: ' + Printable(O.Get('path', '')) +
        '. An install asks first whether the catalog''s copy takes its place.', Fore));
    end;
  // Where each required package from the catalog comes from, and whether that project is reviewed.
  if Planned and (FPlan.Get('provider_choices', TJSONArray(nil)) <> nil) then
    for I := 0 to FPlan.Arrays['provider_choices'].Count - 1 do
    begin
      O := FPlan.Arrays['provider_choices'].Objects[I];
      if O.Get('ask', False) then
      begin
        // Only copies the site has not looked at carry it: the install asks which.
        Put(M, Y, WarnMark, Mix(clWindowText, AmberBase, 0.8));
        Words := Printable(O.Get('package', '')) + ' is carried only by projects the site has not reviewed (' + IntToStr(O.Get('others', 0) + 1) +
          '). An install asks which one to take, with ' + Printable(O.Get('name', '')) + ' first, and keeps the answer for ' + TargetText(B) + '.';
        Inc(Y, Wrapped(M + Scale96ToFont(22), Y, W - 2 * M - Scale96ToFont(22), 3, Words, Fore));
        Continue;
      end;
      Put(M, Y, FetchMark, Mix(clWindowText, clHighlight, 0.75));
      Words := Printable(O.Get('package', '')) + ' comes from ' + Printable(O.Get('name', ''));
      if O.Get('reviewed', False) then Words := Words + ', reviewed'
      else
        Words := Words + ', not reviewed yet';
      if O.Get('how', '') = 'saved' then Words := Words + ', as you chose before.'
      else if O.Get('how', '') = 'you' then Words := Words + ', as you named it.'
      else if O.Get('others', 0) > 0 then Words := Words + ', because ' + O.Get('reason', '') + '.'
      else
        Words := Words + '.';
      if O.Get('others', 0) > 0 then Words := Words + ' ' + OthersText(O.Get('others', 0)) + '.';
      Inc(Y, Wrapped(M + Scale96ToFont(22), Y, W - 2 * M - Scale96ToFont(22), 2, Words, Fore));
    end;
  Inc(Y, Scale96ToFont(6));
  if Draw then
  begin
    C.Pen.Color := Edge;
    C.Line(M, Y, W - M, Y);
  end;
  Inc(Y, Scale96ToFont(10));
  // The facts of the release.
  ValueX := M + Max(Max(Wide('Download'), Wide('Release')), Wide('Categories')) + Scale96ToFont(18);
  Words := E.Tag;
  if Words = '' then Words := 'no tag';
  if E.Released <> '' then Words := Words + Dot + Copy(E.Released, 1, 10);
  if E.Commit <> '' then Words := Words + Dot + 'commit ' + Copy(E.Commit, 1, 12);
  FVersionsRow := Y;
  if VersionsButton.Visible then
  begin
    // The link to the other releases stands at the right of this line.
    Put(M, Y, 'Release', Muted);
    Inc(Y, Max(Wrapped(ValueX, Y, W - M - ValueX - VersionsButton.Width - Scale96ToFont(10), 2, Words, Fore), VersionsButton.Height - Scale96ToFont(2)));
  end
  else
    Fact('Release', Words);
  if E.ZipURL <> '' then Fact('Download', SizeText(E.Size) + Dot + 'checksum verified on download');
  Fact('License', WithoutAddresses(E.License));
  // The categories as links: a click narrows the list to one.
  if Length(E.CategoryNames) > 0 then
  begin
    if Length(E.CategoryNames) = 1 then Put(M, Y, 'Category', Muted)
    else
      Put(M, Y, 'Categories', Muted);
    X := ValueX;
    for Category in E.CategoryNames do
    begin
      C.Font.Height := -Scale96ToFont(11);
      Tall := C.TextWidth(Category) + Scale96ToFont(16);
      C.Font.Height := Font.Height;
      if (X > ValueX) and (X + Tall > W - M) then
      begin
        X := ValueX;
        Inc(Y, LH);
      end;
      Pill(X, Y, Category, clHighlight);
      SetLength(FCategoryLinks, Length(FCategoryLinks) + 1);
      FCategoryLinks[High(FCategoryLinks)] := Category;
      SetLength(FCategoryRects, Length(FCategoryRects) + 1);
      FCategoryRects[High(FCategoryRects)] := Rect(X, Y - Scale96ToFont(3), X + Tall, Y + LH - Scale96ToFont(3));
      Inc(X, Tall + Scale96ToFont(6));
    end;
    Inc(Y, LH);
  end;
  if FSiteCount > 1 then Fact('Site', SiteHost(E.Site));
  // The rating with the two links at its right, or under it when the page is narrow.
  FLinkRow := Y;
  ButtonsWide := 0;
  if PageButton.Visible then Inc(ButtonsWide, PageButton.Width + Scale96ToFont(8));
  if RateButton.Visible then Inc(ButtonsWide, RateButton.Width + Scale96ToFont(8));
  if AskButton.Visible then Inc(ButtonsWide, AskButton.Width + Scale96ToFont(8));
  Inc(ButtonsWide, AddPortfolioButton.Width + Scale96ToFont(8));
  Words := RatingText(E);
  FLinksBelow := (ButtonsWide > 0) and (ValueX + Wide(Words) + Scale96ToFont(12) + ButtonsWide > W - M);
  Put(M, Y + (PageButton.Height - LH) div 2 + Scale96ToFont(3), 'Rating', Muted);
  if FLinksBelow then
  begin
    Inc(Y, Wrapped(ValueX, Y + (PageButton.Height - LH) div 2 + Scale96ToFont(3), W - M - ValueX, 2, Words, Fore));
    Inc(Y, Scale96ToFont(6));
    FLinkRow := Y;
  end
  else
    Put(ValueX, Y + (PageButton.Height - LH) div 2 + Scale96ToFont(3), Words, Fore);
  // Under the rating the buttons take as many rows as the width asks for.
  if FLinksBelow then Inc(Y, PlaceLinks(W, 0, False) * (PageButton.Height + Scale96ToFont(8)) - Scale96ToFont(8))
  else if ButtonsWide > 0 then Inc(Y, PageButton.Height)
  else
    Inc(Y, LH);
  Inc(Y, Scale96ToFont(14));
  // One card per package file.
  if E.Packages.Count = 0 then
  begin
    Put(M, Y, 'Packages', Fore, True);
    Inc(Y, LH);
    Put(M, Y, 'This entry has no package file to install.', Muted);
    Inc(Y, LH);
  end
  else
  begin
    if E.Packages.Count = 1 then Put(M, Y, 'Package', Fore, True)
    else
      Put(M, Y, IntToStr(E.Packages.Count) + ' packages', Fore, True);
    Inc(Y, LH + Scale96ToFont(2));
  end;
  for J := 0 to E.Packages.Count - 1 do
  begin
    P := TCatalogPackage(E.Packages[J]);
    CardTop := Y;
    if Draw then
    begin
      // measured first, so the card can be drawn under its text
      Draw := False;
      CardBottom := Card(CardTop);
      Draw := True;
      C.Brush.Style := bsSolid;
      C.Brush.Color := clWindow;
      C.Pen.Color := Edge;
      C.RoundRect(M, CardTop, W - M, CardBottom, Scale96ToFont(10), Scale96ToFont(10));
      C.Brush.Style := bsClear;
    end;
    Y := Card(CardTop) + Scale96ToFont(10);
  end;
  if Planned and (E.Packages.Count > 0) and not FPlan.Get('build_commands_checked', False) and (B <> nil) and (B.Directory <> '') then
    Inc(Y, Wrapped(M, Y, W - 2 * M, 2, 'Package files are read for build commands after the download, before anything is compiled.', Muted));
  Result := Y + Scale96ToFont(6);
end;

{ Gives the page its size and puts the link buttons on the rating row.
  The page is one control in the scroll box and the buttons are its
  children, so they are placed on the page whatever the scroll position
  and widgetset. }
procedure TPcwMainForm.LayoutAbout;
var
  Bitmap: TBitmap;
  W, H, Keep: integer;
  Past: boolean;
begin
  if FSelected = nil then Exit;
  W := Max(DetailBox.ClientWidth, Scale96ToFont(260));
  Bitmap := TBitmap.Create;
  try
    H := DrawAbout(Bitmap.Canvas, W, False);
  finally
    Bitmap.Free;
  end;
  // Only the size: the scroll box keeps the page where it scrolled it.
  // When the position would be past the new end, GTK3 kept the scroll bar
  // and the view apart (the page drawn at the top, or lower with a band
  // above it).  The page is resized at the top then, and scrolled back.
  Keep := DetailBox.VertScrollBar.Position;
  Past := (Keep > 0) and (Keep > H - DetailBox.ClientHeight);
  if Past then DetailBox.VertScrollBar.Position := 0;
  DetailPage.SetBounds(DetailPage.Left, DetailPage.Top, W, H);
  if Past then DetailBox.VertScrollBar.Position := Max(0, H - DetailBox.ClientHeight);
  VersionsButton.SetBounds(W - Scale96ToFont(12) - VersionsButton.Width, FVersionsRow - Scale96ToFont(4), VersionsButton.Width, VersionsButton.Height);
  PlaceLinks(W, FLinkRow, True);
end;

{ The link buttons from Row on: at the right of the rating line, or under
  it from the left in as many rows as the width needs.  Returns the rows. }
function TPcwMainForm.PlaceLinks(W, Row: integer; Place: boolean): integer;
var
  Links: array[0..3] of TButton;
  Button: TButton;
  X, Y, I, Gap: integer;
begin
  Links[0] := AddPortfolioButton;
  Links[1] := AskButton;
  Links[2] := RateButton;
  Links[3] := PageButton;
  Gap := Scale96ToFont(8);
  Result := 1;
  Y := Row;
  if FLinksBelow then
  begin
    X := Scale96ToFont(12);
    for Button in Links do
      if Button.Visible then
      begin
        if (X > Scale96ToFont(12)) and (X + Button.Width > W - Scale96ToFont(12)) then
        begin
          X := Scale96ToFont(12);
          Inc(Y, Button.Height + Gap);
          Inc(Result);
        end;
        if Place then Button.SetBounds(X, Y, Button.Width, Button.Height);
        Inc(X, Button.Width + Gap);
      end;
  end
  else
  begin
    X := W - Scale96ToFont(12);
    for I := High(Links) downto 0 do
      if Links[I].Visible then
      begin
        Dec(X, Links[I].Width);
        if Place then Links[I].SetBounds(X, Y, Links[I].Width, Links[I].Height);
        Dec(X, Gap);
      end;
  end;
end;

procedure TPcwMainForm.DetailBoxResize(Sender: TObject);
begin
  LayoutAbout;
end;

procedure TPcwMainForm.DetailPaintPaint(Sender: TObject);
begin
  DrawAbout(DetailPaint.Canvas, DetailPaint.Width, True);
end;

{ Whether the chosen installation has the package in its IDE's list. }
function TPcwMainForm.InIDE(const Package: string): boolean;
var
  I: integer;
begin
  Result := False;
  if (FKnown = nil) or (Package = '') then Exit;
  for I := 0 to FKnown.Count - 1 do
    if TKnownPackage(FKnown[I]).Installed and SameText(TKnownPackage(FKnown[I]).Name, Package) then Exit(True);
end;

{ Whether a package of the entry has parts for the form designer. }
function TPcwMainForm.HasDesign(E: TCatalogEntry): boolean;
var
  I: integer;
begin
  Result := False;
  if E <> nil then
    for I := 0 to E.Packages.Count - 1 do
      if TCatalogPackage(E.Packages[I]).Kind in [0, 1] then Exit(True);
end;

{ Places the title, the summary, the buttons and the line under them.  The
  buttons take a second row when the panel is too narrow for one.  For a
  package with parts for the form designer the IDE install comes first.
  A question about the buttons stands in their place until answered. }
procedure TPcwMainForm.LayoutDetail;
var
  W, X, Y, H, Gap, Line, RowTop, Tall, Group: integer;
  Bitmap: TBitmap;
  IDEFirst: boolean;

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

  function Wide(Button: TButton): integer;
  begin
    if fsBold in Button.Font.Style then Bitmap.Canvas.Font.Style := [fsBold]
    else
      Bitmap.Canvas.Font.Style := [];
    Result := Bitmap.Canvas.TextWidth(StringReplace(Button.Caption, '&', '', [])) + Scale96ToFont(36);
  end;

begin
  if not DetailHeader.Visible then Exit;
  W := DetailHeader.ClientWidth;
  Gap := Scale96ToFont(8);
  H := Scale96ToFont(34);
  Line := TextHeightOf(0, []);
  IDEFirst := IDEButton.Visible and (fsBold in IDEButton.Font.Style);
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
    RowTop := Y;
    if IDEFirst then Place(IDEButton, Wide(IDEButton), False);
    // The install button and its arrow are one unit: they go to the next row together.
    Group := Min(Wide(PrimaryButton) + Scale96ToFont(4), W - Scale96ToFont(34));
    if PrimaryButton.Visible and (X > 0) and (X + Group + Scale96ToFont(1) + Scale96ToFont(32) > W) then
    begin
      X := 0;
      Inc(Y, H + Scale96ToFont(8));
    end;
    Place(PrimaryButton, Group, True);
    Inc(X, Scale96ToFont(1));
    Place(TargetButton, Scale96ToFont(32), False);
    Place(CompileButton, Wide(CompileButton), False);
    if not IDEFirst then Place(IDEButton, Wide(IDEButton), False);
  finally
    Bitmap.Free;
  end;
  Inc(Y, H);
  // A question or a failure stands where the buttons are, at least one row
  // tall and as tall as its text needs.  The buttons wait under it.
  if DetailAsk.Visible then
  begin
    Tall := Max(FAskHeight, H);
    IDEButton.SetBounds(0, RowTop, IDEButton.Width, H);
    PrimaryButton.SetBounds(0, RowTop, PrimaryButton.Width, H);
    TargetButton.SetBounds(0, RowTop, TargetButton.Width, H);
    CompileButton.SetBounds(0, RowTop, CompileButton.Width, H);
    DetailAsk.SetBounds(0, RowTop, W, Tall);
    DetailAsk.BringToFront;
    Y := RowTop + Tall;
  end;
  if ActionNote.Caption <> '' then
  begin
    Bitmap := TBitmap.Create;
    try
      Bitmap.Canvas.Font.Assign(ActionNote.Font);
      Line := WrappedLines(Bitmap.Canvas, ActionNote.Caption, W);
    finally
      Bitmap.Free;
    end;
    ActionNote.SetBounds(0, Y + Scale96ToFont(8), W, Line * (TextHeightOf(0, []) + Scale96ToFont(2)) + Scale96ToFont(4));
    ActionNote.Visible := True;
    Y := ActionNote.Top + ActionNote.Height;
  end
  else
    ActionNote.Visible := False;
  DetailHeader.Height := Y + Scale96ToFont(12);
end;

procedure TPcwMainForm.DetailResize(Sender: TObject);
begin
  LayoutDetail;
end;

procedure TPcwMainForm.DetailPagesChange(Sender: TObject);
begin
  ShowReadme;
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
    TestedEmptyImage.Visible := True;
    // The line about the rows stands over rows only.
    TestedNote.Visible := False;
    TestedLegend.Caption := '';
    Exit;
  end;
  TestedNote.Visible := True;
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
  TestedEmptyImage.Visible := False;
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
  Words: string;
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
  // The file's name stands here, its whole address in the hint.
  Words := R.Address;
  if Pos('?', Words) > 0 then Words := Copy(Words, 1, Pos('?', Words) - 1);
  while (Words <> '') and (Words[Length(Words)] = '/') do Delete(Words, Length(Words), 1);
  Words := Copy(Words, LastDelimiter('/', Words) + 1, MaxInt);
  if Words <> '' then ReadmeSource.Caption := 'The site''s copy of ' + Words + ' from the project''s repository'
  else
    ReadmeSource.Caption := 'The site''s copy of the project''s README';
  ReadmeSource.Hint := 'Where the site read this README: ' + R.Address;
  ReadmePage.LoadMarkdown(SiteRooted(R.Markdown, E.Site), R.Address);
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
  if not OpenURL(Link.URL) then AddLogAs(lkWarning, 'Could not open a browser. The link is ' + Link.URL);
end;

{ A picture is fetched over https, or from the entry's own catalog site
  when that site is a test address on this computer or a private network. }
function TPcwMainForm.PictureAllowed(const URL: string): boolean;
begin
  Result := LowerCase(Copy(URL, 1, 8)) = 'https://';
  if not Result and (FSelected <> nil) and SiteIsPrivate(FSelected.Site) then Result := Copy(URL, 1, Length(FSelected.Site) + 1) = FSelected.Site + '/';
end;

{ The page asks here for each picture.  Pictures are fetched only with
  "Show pictures" checked.  Without one the page shows its text. }
procedure TPcwMainForm.ReadmeResource(Sender: TObject; const URL: string; Destination: TStream; var Handled: boolean);
var
  N: integer;
  Data: TStream;
begin
  if not PictureAllowed(URL) then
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
  if FSelected <> nil then Job.Site := FSelected.Site;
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
  if not OpenURL(Address) then AddLogAs(lkWarning, 'Could not open a browser. The page is at ' + Address);
end;

{ One small rounded badge in a list row.  X moves past it.  A badge that
  does not fit before Right is left out. }
procedure TPcwMainForm.RowPill(C: TCanvas; var X: integer; Y, H, Right: integer; const Words: string; Base: TColor; Selected: boolean);
var
  W: integer;
begin
  W := C.TextWidth(Words) + Scale96ToFont(16);
  if X + W > Right then Exit;
  if Selected then
  begin
    C.Brush.Color := Mix(clHighlight, clHighlightText, 0.2);
    C.Font.Color := clHighlightText;
  end
  else
  begin
    C.Brush.Color := Mix(clWindow, Base, 0.16);
    C.Font.Color := Mix(clWindowText, Base, 0.7);
  end;
  C.Pen.Color := C.Brush.Color;
  C.Brush.Style := bsSolid;
  C.RoundRect(Rect(X, Y, X + W, Y + H), H, H);
  C.Brush.Style := bsClear;
  C.TextOut(X + Scale96ToFont(8), Y + (H - C.TextHeight(Words)) div 2, Words);
  Inc(X, W + Scale96ToFont(6));
end;

{ The installed row of an entry, or nil. }
function TPcwMainForm.InstalledRowOf(E: TCatalogEntry): TJSONObject;
var
  I: integer;
begin
  Result := nil;
  if (FInstalled = nil) or (E = nil) then Exit;
  for I := 0 to FInstalled.Count - 1 do
    if (FInstalled.Objects[I].Get('site', '') = E.Site) and (FInstalled.Objects[I].Get('key', '') = E.Key) then Exit(FInstalled.Objects[I]);
end;

procedure TPcwMainForm.ShowInstalled;
var
  I, Chosen: integer;
  Row, Newer: TJSONObject;
  Keep, Body, Line: string;
  B: TBuild;
begin
  B := SelectedBuild;
  Chosen := -1;
  Keep := '';
  if (InstalledList.ItemIndex >= 0) and (InstalledList.ItemIndex < InstalledList.Count) then Keep := InstalledList.Items[InstalledList.ItemIndex];
  Body := '';
  InstalledList.Items.BeginUpdate;
  try
    InstalledList.Items.Clear;
    if FInstalled <> nil then
      for I := 0 to FInstalled.Count - 1 do
      begin
        Row := FInstalled.Objects[I];
        InstalledList.Items.Add(Row.Get('name', ''));
        if Row.Get('name', '') = Keep then Chosen := I;
        Newer := OutdatedRow(Row);
        if Newer = nil then Continue;
        if (Newer.Get('installed_tag', '') <> '') and (Newer.Get('latest_tag', '') <> '') then
          Line := Newer.Get('name', '') + ': ' + Newer.Get('installed_tag', '') + ' is installed, ' + Newer.Get('latest_tag', '') + ' is available.'
        else
          Line := Newer.Get('name', '') + ': a newer release is available.';
        if Newer.Get('held', False) then Line := Line + ' It is held, so Update all skips it.';
        if Pos(Line, Body) = 0 then
        begin
          if Body <> '' then Body := Body + LineEnding;
          Body := Body + Line;
        end;
      end;
  finally
    InstalledList.Items.EndUpdate;
  end;
  if Chosen >= 0 then InstalledList.ItemIndex := Chosen;
  OutdatedLabel.Caption := Body;
  // It stands above the buttons, not between them and the portfolio line.
  if Body <> '' then OutdatedLabel.Top := InstalledButtons.Top - OutdatedLabel.Height - 1;
  OutdatedLabel.Visible := Body <> '';
  InstalledEmpty.Visible := InstalledList.Count = 0;
  InstalledList.Visible := InstalledList.Count > 0;
  if B = nil then InstalledEmptyLabel.Caption := 'Choose an installation above to see what is installed there.'
  else if FInstalled = nil then InstalledEmptyLabel.Caption := 'Reading what is installed in ' + TargetText(B) + '.'
  else
    InstalledEmptyLabel.Caption := 'Nothing installed from here in ' + TargetText(B) + ' yet. Pick a package on the Catalog tab, or install from a portfolio below.';
  if (FInstalled = nil) or (FInstalled.Count = 0) then InstalledTab.Caption := 'Installed'
  else
    InstalledTab.Caption := 'Installed (' + IntToStr(FInstalled.Count) + ')';
  InstalledList.Invalidate;
end;

{ An installed package: name, version and commit, where its files are, and its badges. }
procedure TPcwMainForm.InstalledListDrawItem(Control: TWinControl; Index: integer; ARect: TRect; State: TOwnerDrawState);
var
  Row, Newer: TJSONObject;
  C: TCanvas;
  Selected: boolean;
  Fore, Muted: TColor;
  Pad, X, Y, Right, W, H: integer;
  Words: string;
begin
  if (FInstalled = nil) or (Index < 0) or (Index >= FInstalled.Count) then Exit;
  Row := FInstalled.Objects[Index];
  C := InstalledList.Canvas;
  Selected := odSelected in State;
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
  // The commit at the right of the first line.
  C.Font.Color := Muted;
  Words := Copy(Row.Get('commit', ''), 1, 12);
  if Row.Get('tag', '') <> '' then Words := Row.Get('tag', '') + Dot + Words;
  W := C.TextWidth(Words);
  C.TextOut(Right - W, Y, Words);
  Dec(Right, W + Scale96ToFont(12));
  C.Font.Style := [fsBold];
  C.Font.Color := Fore;
  Words := Fit(C, Row.Get('name', ''), Right - X);
  C.TextOut(X, Y, Words);
  W := C.TextWidth(Words) + Scale96ToFont(8);
  H := C.TextHeight('Ag');
  C.Font.Style := [];
  C.Font.Color := Muted;
  if Row.Get('version', '') <> '' then C.TextOut(X + W, Y, Fit(C, Row.Get('version', ''), Right - X - W));
  Inc(Y, H + Scale96ToFont(2));
  Right := ARect.Right - Pad;
  C.TextOut(X, Y, Fit(C, Row.Get('folder', ''), Right - X));
  Inc(Y, C.TextHeight('Ag') + Scale96ToFont(7));
  C.Font.Height := -Scale96ToFont(11);
  H := C.TextHeight('Ag') + Scale96ToFont(4);
  if Row.Get('withdrawn', False) then RowPill(C, X, Y, H, Right, 'withdrawn', RedBase, Selected);
  if Row.Get('removed', False) then RowPill(C, X, Y, H, Right, 'no longer on the site', RedBase, Selected);
  if Row.Get('held', False) then RowPill(C, X, Y, H, Right, 'held', AmberBase, Selected);
  // Remove waits until it is taken out of the IDE in Lazarus.
  if InIDE(Row.Get('name', '')) then RowPill(C, X, Y, H, Right, 'in the IDE', clHighlight, Selected);
  if Row.Get('unlisted', False) then RowPill(C, X, Y, H, Right, 'unlisted', GrayBase, Selected);
  Newer := OutdatedRow(Row);
  if Newer <> nil then
    if Newer.Get('latest_tag', '') <> '' then RowPill(C, X, Y, H, Right, Newer.Get('latest_tag', '') + ' available', GreenBase, Selected)
    else
      RowPill(C, X, Y, H, Right, 'newer release available', GreenBase, Selected);
  if Row.Get('rollback_tag', '') <> '' then RowPill(C, X, Y, H, Right, 'can roll back to ' + Row.Get('rollback_tag', ''), GrayBase, Selected);
  C.Brush.Style := bsSolid;
end;

procedure TPcwMainForm.InstalledListSelect(Sender: TObject; User: boolean);
begin
  // A question about the row that was selected goes with it.
  HideNotice('remove');
  HideNotice('rollback');
  HideNotice('retained');
  QueueNoticeChanged;
  UpdateControls;
end;

{ Delete on an installed package asks to remove it. }
procedure TPcwMainForm.InstalledListKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
begin
  if (Key = VK_DELETE) and (Shift = []) and RemoveButton.Enabled then
  begin
    Key := 0;
    RemoveClick(nil);
  end;
end;

{ What the site withdrew or no longer offers among the installed packages,
  said once for each change of the list. }
{ One line for each reason an entry was left out, with the first names. }
procedure TPcwMainForm.LogSkipped;
const
  Named = 12;
var
  Reasons: TStringList;
  Names: TStringList;
  I, N: integer;
  Line, Entry, Why: string;
begin
  if FCatalog.Skipped.Count = 0 then Exit;
  // The names once; a later refresh with the same list says only how many.
  if FCatalog.Skipped.Text = FSkippedTold then
  begin
    AddLog('Left out ' + Plural(FCatalog.Skipped.Count, 'entry', 'entries') + ' that cannot be installed from here, as before.');
    Exit;
  end;
  FSkippedTold := FCatalog.Skipped.Text;
  AddLog('Left out ' + Plural(FCatalog.Skipped.Count, 'entry', 'entries') + ' that cannot be installed from here:');
  Reasons := TStringList.Create;
  Reasons.OwnsObjects := True;
  try
    for I := 0 to FCatalog.Skipped.Count - 1 do
    begin
      Line := Copy(FCatalog.Skipped[I], Pos(#9, FCatalog.Skipped[I]) + 1, MaxInt);
      N := Pos(': ', Line);
      Entry := Copy(Line, 1, N - 1);
      Why := Copy(Line, N + 2, MaxInt);
      N := Reasons.IndexOf(Why);
      if N < 0 then N := Reasons.AddObject(Why, TStringList.Create);
      TStringList(Reasons.Objects[N]).Add(Entry);
    end;
    for I := 0 to Reasons.Count - 1 do
    begin
      Names := TStringList(Reasons.Objects[I]);
      Line := '';
      for N := 0 to Min(Names.Count, Named) - 1 do
      begin
        if Line <> '' then Line := Line + ', ';
        Line := Line + Names[N];
      end;
      if Names.Count > Named then Line := Line + ' and ' + IntToStr(Names.Count - Named) + ' more';
      AddLog('  ' + Reasons[I] + ' (' + IntToStr(Names.Count) + '): ' + Line + '.');
    end;
  finally
    Reasons.Free;
  end;
end;

procedure TPcwMainForm.ShowAudit;
var
  I, Withdrawn, Gone: integer;
  O: TJSONObject;
  Names, GoneNames, GoneKeys, Note, Signature: string;
  CanUpdate: boolean;
begin
  if FAudit = nil then Exit;
  Withdrawn := 0;
  Gone := 0;
  Names := '';
  GoneNames := '';
  GoneKeys := '';
  Note := '';
  Signature := '';
  CanUpdate := False;
  FAuditEntry := '';
  for I := 0 to FAudit.Count - 1 do
  begin
    O := FAudit.Objects[I];
    Signature := Signature + O.Get('kind', '') + O.Get('key', '') + O.Get('commit', '') + ';';
    if O.Get('kind', '') = 'withdrawn' then
    begin
      Inc(Withdrawn);
      if Names <> '' then Names := Names + ', ';
      Names := Names + O.Get('name', '');
      if Note = '' then Note := O.Get('note', '');
      if FAuditEntry = '' then FAuditEntry := O.Get('site', '') + '|' + O.Get('key', '');
    end
    else
    begin
      Inc(Gone);
      if GoneNames <> '' then GoneNames := GoneNames + ', ';
      GoneNames := GoneNames + O.Get('name', '');
      GoneKeys := GoneKeys + O.Get('key', '') + ';';
    end;
  end;
  if Signature = FToldAudit then Exit;
  FToldAudit := Signature;
  NoticeBar.Hide('withdrawn');
  NoticeBar.Hide('gone');
  // "Update" is offered when the catalog has a standing release to move to.
  if FOutdated <> nil then
    for I := 0 to FOutdated.Count - 1 do
      if FOutdated.Objects[I].Get('installed_withdrawn', False) and not FOutdated.Objects[I].Get('held', False) then CanUpdate := True;
  if Withdrawn > 0 then
  begin
    if (Note <> '') and (Note[Length(Note)] <> '.') then Note := Note + '.';
    Names := Plural(Withdrawn, 'installed package was', 'installed packages were') + ' withdrawn by the site: ' + Names + '. ' + Note;
    if CanUpdate then Ask(Trim(Names), mtWarning, [mrYes, 'Show', mrNo, 'Update'], 'withdrawn')
    else
      Ask(Trim(Names), mtWarning, [mrYes, 'Show'], 'withdrawn');
  end;
  // A withdrawn release is told at every start.  That a package left its
  // site is told until the notice was answered or closed once.
  FGoneKeys := GoneKeys;
  if (Gone > 0) and (GoneKeys <> Geometry.ReadString('ToldGone', '')) then
    Ask(Plural(Gone, 'installed package is', 'installed packages are') + ' no longer offered by the site: ' + GoneNames + '. What you have keeps working.',
      mtInformation, [mrYes, 'Show'], 'gone');
  QueueNoticeChanged;
end;

procedure TPcwMainForm.HoldClick(Sender: TObject);
var
  Row: TJSONObject;
  Job: TPcwJob;
begin
  Row := SelectedRow;
  if (Row = nil) or Busy then Exit;
  Job := NewJob(jkHold);
  Job.Entry := Row.Get('site', '') + '|' + Row.Get('key', '');
  Job.Title := Row.Get('entry', '');
  Job.Flag := not Row.Get('held', False);
  Start(Job);
end;

procedure TPcwMainForm.RollbackClick(Sender: TObject);
var
  Row: TJSONObject;
begin
  Row := SelectedRow;
  if (Row = nil) or (SelectedBuild = nil) or Busy or (Row.Get('rollback_tag', '') = '') then Exit;
  FRemoveAsk.Entry := Row.Get('site', '') + '|' + Row.Get('key', '');
  FRemoveAsk.Title := Row.Get('entry', '');
  Capture(FRemoveAsk, SelectedBuild);
  Ask('Roll ' + FRemoveAsk.Title + ' back to ' + Row.Get('rollback_tag', '') + ' in ' + TargetText(SelectedBuild) + '?', mtConfirmation,
    [mrYes, 'Roll back', mrCancel, 'Cancel'], 'rollback');
end;

procedure TPcwMainForm.CleanClick(Sender: TObject);
var
  Job: TPcwJob;
begin
  if Busy then Exit;
  Job := NewJob(jkClean);
  Job.Flag := True;
  AddLogAs(lkStep, 'Look for what a clean up would remove.');
  Start(Job);
end;

{ The answer of a dry run of clean: shown, and removed when the user says so. }
procedure TPcwMainForm.CleanFound(Data: TJSONObject);
var
  Lines: TStringList;
  Items: TJSONArray;
  I, Chosen: integer;
  Job: TPcwJob;
begin
  Items := Data.Get('items', TJSONArray(nil));
  if (Items = nil) or (Items.Count = 0) then
  begin
    NoticeToast.Show('Nothing to clean up.');
    Exit;
  end;
  Lines := TStringList.Create;
  try
    for I := 0 to Items.Count - 1 do
      Lines.Add(Items.Objects[I].Get('kind', '') + #9 + SizeText(Items.Objects[I].Get('bytes', int64(0))) + #9 + Items.Objects[I].Get('path', ''));
    if not ShowReport(Self, 'Clean up', 'Nothing uses these any more. Releases kept for a rollback and anything a Lazarus build still links to are not in the list.',
      ['What', 'Size', 'Where'], Lines, 'Removing them frees ' + SizeText(Data.Get('bytes', int64(0))) + '.', 'Remove', False, Chosen) then Exit;
  finally
    Lines.Free;
  end;
  Job := NewJob(jkClean);
  Job.Flag := False;
  AddLogAs(lkStep, 'Clean up.');
  Start(Job);
end;

{ The file dialogs for a portfolio start at the file used last. }
function TPcwMainForm.AskPortfolioFile(Save: boolean; const Title: string; out Filename: string): boolean;
var
  Last: string;
begin
  Last := Geometry.ReadString('PortfolioFile', '');
  if Save then
  begin
    PortfolioSave.Title := Title;
    if Last <> '' then
    begin
      PortfolioSave.InitialDir := ExtractFileDir(Last);
      PortfolioSave.FileName := ExtractFileName(Last);
    end
    else
    begin
      // The first time: the home folder, not the folder the program was started from.
      PortfolioSave.InitialDir := GetUserDir;
      PortfolioSave.FileName := PortfolioFileName;
    end;
    Result := PortfolioSave.Execute;
    Filename := PortfolioSave.FileName;
  end
  else
  begin
    PortfolioOpen.Title := Title;
    if Last <> '' then
    begin
      PortfolioOpen.InitialDir := ExtractFileDir(Last);
      PortfolioOpen.FileName := ExtractFileName(Last);
    end
    else
      PortfolioOpen.InitialDir := GetUserDir;
    Result := PortfolioOpen.Execute;
    Filename := PortfolioOpen.FileName;
  end;
  if Result then
  try
    Geometry.WriteString('PortfolioFile', Filename);
  except
    on E: Exception do AddLogAs(lkError, 'Error: ' + E.Message);
  end;
end;

{ The selected package, with its exact version, goes into a portfolio file. }
procedure TPcwMainForm.AddPortfolioClick(Sender: TObject);
var
  Job: TPcwJob;
  Filename: string;
begin
  if Busy or (FSelected = nil) then Exit;
  if not AskPortfolioFile(True, 'Add ' + FSelected.Name + ' to this portfolio file', Filename) then Exit;
  Job := NewJob(jkPortfolioAdd);
  Job.Entry := FSelected.Identity;
  Job.Title := FSelected.Name;
  Job.Ref := Filename;
  AddLogAs(lkStep, 'Add ' + FSelected.Name + ' to the portfolio ' + ExtractFileName(Filename) + '.');
  Start(Job);
end;

{ Reads what the chosen installation holds.  PortfolioRead shows it before a file is written. }
procedure TPcwMainForm.SavePortfolioClick(Sender: TObject);
begin
  if Busy or (SelectedBuild = nil) then Exit;
  AddLogAs(lkStep, 'Read what is installed in ' + TargetText(SelectedBuild) + ', for a portfolio.');
  Start(NewJob(jkPortfolioSave));
end;

procedure TPcwMainForm.PortfolioRead(Job: TPcwJob);
var
  Rows: TJSONArray;
  Data: TJSONData;
  List: TJSONArray;
  I: integer;
  Note, Filename: string;
begin
  Rows := TJSONArray.Create;
  Data := nil;
  try
    try
      Data := GetJSON(Job.Text);
      List := TJSONObject(Data).Arrays['packages'];
      for I := 0 to List.Count - 1 do
        Rows.Add(TJSONObject.Create(['name', List.Objects[I].Get('name', ''), 'tag', List.Objects[I].Get('tag', ''), 'commit', List.Objects[I].Get('commit', '')]));
    except
      on E: Exception do
      begin
        ReportError('The portfolio could not be read back: ' + E.Message);
        Exit;
      end;
    end;
    for I := 0 to Job.Notes.Count - 1 do Rows.Add(TJSONObject.Create(['name', Job.Notes[I], 'tag', '', 'commit', '', 'left', True]));
    Note := '';
    if Job.Notes.Count > 0 then
      Note := 'A package from a file, folder or address has no catalog that could hand out the same version again, so a portfolio cannot list it.';
    if not ShowPortfolioSave(Self, Job.Target, Note, Rows) then Exit;
    if not AskPortfolioFile(True, 'Save the portfolio of ' + Job.Target, Filename) then Exit;
    try
      WriteText(Filename, Job.Text);
      AddLogAs(lkSuccess, 'Portfolio of ' + Job.Target + ' written to ' + Filename);
      NoticeToast.Show('Portfolio saved to ' + ExtractFileName(Filename));
    except
      on E: Exception do ReportError(E.Message);
    end;
  finally
    Data.Free;
    Rows.Free;
  end;
end;

{ A portfolio file is chosen and compared with the chosen installation.  PortfolioChecked shows the result. }
procedure TPcwMainForm.InstallPortfolioClick(Sender: TObject);
var
  Filename: string;
begin
  if Busy then Exit;
  if SelectedBuild = nil then
  begin
    Tell('Choose a Lazarus build or compiler first. A portfolio is installed into one of them.', mtInformation, 'help');
    Exit;
  end;
  if not AskPortfolioFile(False, 'Choose the portfolio file to install from', Filename) then Exit;
  CheckPortfolio(Filename);
end;

procedure TPcwMainForm.CheckPortfolio(const Filename: string);
var
  Job: TPcwJob;
begin
  Job := NewJob(jkPortfolioCheck);
  Job.Ref := Filename;
  AddLogAs(lkStep, 'See how ' + ExtractFileName(Filename) + ' stands with ' + TargetText(SelectedBuild) + '.');
  Start(Job);
end;

{ How the portfolio stands with the installation, before anything is
  fetched.  The installation can be changed in the dialog: it then comes
  back for the other one. }
procedure TPcwMainForm.PortfolioChecked(Job: TPcwJob);
var
  Rows: TJSONArray;
  Targets: TStringList;
  I, Fetch, Withdrawn, Chosen: integer;
  Words, Note: string;
  Follow: TPcwJob;
  Answer: TModalResult;
begin
  Rows := TJSONArray(Job.Data);
  Fetch := 0;
  Withdrawn := 0;
  for I := 0 to Rows.Count - 1 do
  begin
    Words := Rows.Objects[I].Get('state', '');
    if Words = 'withdrawn' then Inc(Withdrawn)
    else if Words <> 'ok' then Inc(Fetch);
  end;
  if Withdrawn > 0 then
    // One withdrawn release stops the whole install, so it is not offered.
    Note := Plural(Withdrawn, 'version in the file was', 'versions in the file were') +
      ' withdrawn by the site. Nothing is installed while the file names a withdrawn version: put another version of that package in the file first.'
  else if Fetch = 0 then Note := 'Everything the portfolio lists is installed there already.'
  else
    Note := Plural(Fetch, 'package', 'packages') +
      ' will be installed, with the same questions as any install. "Not tested" means nobody has reported a build with these versions yet.';
  Targets := TStringList.Create;
  try
    for I := 0 to FBuilds.Count - 1 do
      if TBuild(FBuilds[I]).Directory = '' then Targets.Add(TargetText(TBuild(FBuilds[I])) + ', compiler only')
      else
        Targets.Add(TargetText(TBuild(FBuilds[I])));
    Answer := ShowPortfolioPlan(Self, Job.Ref, Job.Target, PortfolioSummary(Rows, Job.Target), Note, Rows, (Withdrawn = 0) and (Fetch > 0), Targets, FCurrent, Chosen);
  finally
    Targets.Free;
  end;
  if Busy then Exit;
  if (Answer = mrRetry) and (Chosen >= 0) and (Chosen < FBuilds.Count) and (Chosen <> FCurrent) then
  begin
    // The other installation is read first.  The check follows when that is done.
    FPortfolioNext := Job.Ref;
    FCurrent := Chosen;
    FAskChosen := True;
    BuildChosen;
    Exit;
  end;
  if Answer <> mrOk then Exit;
  Follow := NewJob(jkPortfolioInstall);
  Follow.Ref := Job.Ref;
  Follow.Title := ExtractFileName(Job.Ref);
  AddLogAs(lkStep, 'Install what ' + Follow.Title + ' lists into ' + Follow.Target + '.');
  Start(Follow);
end;

{ The setup check's findings, with a mark for each. }
procedure TPcwMainForm.DoctorFound(Rows: TJSONArray);
var
  Lines: TStringList;
  I, Chosen, Problems: integer;
  O: TJSONObject;
  Mark, Note: string;
begin
  Problems := 0;
  Lines := TStringList.Create;
  try
    for I := 0 to Rows.Count - 1 do
    begin
      O := Rows.Objects[I];
      if O.Get('state', '') = 'ok' then Mark := CheckMark + ' ok'
      else if O.Get('state', '') = 'warning' then
      begin
        Mark := WarnMark + ' warning';
        Inc(Problems);
      end
      else
      begin
        Mark := CrossMark + ' problem';
        Inc(Problems);
      end;
      Note := Printable(O.Get('text', ''));
      if O.Get('advice', '') <> '' then Note := Note + ' ' + Printable(O.Get('advice', ''));
      Lines.Add(Mark + #9 + O.Get('area', '') + #9 + Printable(O.Get('subject', '')) + #9 + Note);
    end;
    if Problems = 0 then Note := 'Everything looked at is in order.'
    else
      Note := Plural(Problems, 'line needs', 'lines need') + ' a look.';
    // The courier with a thumb up when all is well, with the wrench when something needs a look.
    if Problems = 0 then Mark := 'PCWCOURIERINSTALLED'
    else
      Mark := 'PCWCOURIERBUILDING';
    ShowReport(Self, 'Check setup', 'What this program found when it looked at its own folders, its catalog sites and your Lazarus and FPC installations.',
      ['State', 'Area', 'What', 'Finding'], Lines, Note, '', False, Chosen, nil, Mark);
  finally
    Lines.Free;
  end;
end;

procedure TPcwMainForm.VersionsClick(Sender: TObject);
var
  Job: TPcwJob;
begin
  if FSelected = nil then Exit;
  Job := NewJob(jkVersions);
  Job.Entry := FSelected.Identity;
  Job.Title := FSelected.Name;
  VersionsButton.Enabled := False;
  Start(Job);
end;

{ The releases the site knows.  Choosing one installs it like any install. }
procedure TPcwMainForm.VersionsFound(Job: TPcwJob);
var
  Lines: TStringList;
  Rows: TJSONArray;
  I, Chosen: integer;
  O: TJSONObject;
  Words, Named: string;
  Follow: TPcwJob;
begin
  Rows := TJSONArray(Job.Data);
  Lines := TStringList.Create;
  try
    for I := 0 to Rows.Count - 1 do
    begin
      O := Rows.Objects[I];
      if O.Get('withdrawn', False) then
      begin
        Words := 'withdrawn';
        if O.Get('withdrawn_note', '') <> '' then Words := Words + ': ' + Printable(O.Get('withdrawn_note', ''));
      end
      else if O.Get('installable', False) then Words := 'installable'
      else
        Words := 'not installable: the site has no archive for it';
      if O.Get('latest', False) then Words := Words + Dot + 'the latest';
      if O.Get('installed', False) then Words := Words + Dot + 'on your disk';
      Named := O.Get('tag', '');
      if Named = '' then Named := 'no tag';
      Lines.Add(Printable(Named) + #9 + Copy(O.Get('released', ''), 1, 10) + #9 + Copy(O.Get('commit', ''), 1, 12) + #9 + Words);
    end;
    Words := 'It is installed into ' + Job.Target + ' with the same questions as any install.';
    if (SelectedBuild = nil) or Busy then Named := ''
    else
      Named := 'Install this release';
    if not ShowReport(Self, 'Versions of ' + Job.Title, 'The releases of ' + Job.Title + ' its site knows, newest first.',
      ['Tag', 'Date', 'Commit', 'State'], Lines, Words, Named, True, Chosen) then Exit;
  finally
    Lines.Free;
  end;
  if (Chosen < 0) or (Chosen >= Rows.Count) or Busy or (SelectedBuild = nil) then Exit;
  Follow := NewJob(jkInstallRelease);
  Follow.Entry := Job.Entry;
  Follow.Title := Job.Title;
  Follow.Ref := Rows.Objects[Chosen].Get('commit', '');
  Named := Rows.Objects[Chosen].Get('tag', '');
  if Named = '' then Named := Copy(Follow.Ref, 1, 12);
  Follow.Title := Job.Title + ' ' + Named;
  AddLogAs(lkStep, 'Install ' + Follow.Title + ' into ' + Follow.Target + '.');
  Start(Follow);
end;

procedure TPcwMainForm.FromClick(Sender: TObject);
var
  Job: TPcwJob;
  Source: string;
begin
  if Busy then Exit;
  if SelectedBuild = nil then
  begin
    Tell('Choose where to install first.', mtInformation, 'help');
    Exit;
  end;
  if not AskSource(Self, TargetText(SelectedBuild), Source) then Exit;
  Job := NewJob(jkInstallFrom);
  Job.Ref := Source;
  Job.Title := ExtractFileName(ExcludeTrailingPathDelimiter(Source));
  // The dialog said that no catalog has checked it.
  Job.Options.AllowUnlisted := True;
  AddLogAs(lkStep, 'Install from ' + Source + ' into ' + TargetText(SelectedBuild) + '. No catalog has checked it.');
  Start(Job);
end;

{ Called by the worker, on the main thread, when a source from outside a
  catalog holds several package files. }
function TPcwMainForm.ChoosePackages(Names: TStrings): boolean;
var
  Chosen: integer;
  Wanted: TStringList;
begin
  Wanted := TStringList.Create;
  try
    Result := ShowReport(Self, 'Package files found', 'This source holds several package files. Tick the ones to install.', ['Package file'],
      Names, 'No catalog has checked them.', 'Install these', False, Chosen, Wanted) and (Wanted.Count > 0);
    if Result then Names.Assign(Wanted);
  finally
    Wanted.Free;
  end;
end;

{ The units toggle: the sites are asked which packages hold a unit of that name. }
procedure TPcwMainForm.AskUnits;
var
  Job: TPcwJob;
  Words: string;
begin
  Words := Trim(SearchEdit.Text);
  if (Words = '') or (Words = FUnitsFor) or (Words = FUnitsAsked) then Exit;
  FUnitsAsked := Words;
  Job := NewJob(jkWhich);
  Job.Ref := Words;
  Start(Job);
end;

procedure TPcwMainForm.UnitsChange(Sender: TObject);
begin
  if UnitsCheck.Checked then SearchEdit.TextHint := 'A unit name, such as BGRABitmap'
  else
    SearchEdit.TextHint := 'Search packages';
  if not FUpdating then ApplyFilter;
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
  // While a question stands in place of the buttons, they wait for it.
  CanInstall := Idle and (B <> nil) and (E <> nil) and (E.Packages.Count > 0) and not DetailAsk.Visible;
  Design := HasDesign(E);
  SitesButton.Enabled := Idle;
  // The first step works while the computer is still looked through.
  AddSiteButton.Enabled := True;
  AnotherSiteButton.Enabled := Idle;
  RefreshButton.Enabled := Idle;
  if B = nil then Words := 'Choose where to install...'
  else if Lazarus then Words := 'Install into ' + TargetText(B)
  else
    Words := 'Add to compiler paths of ' + TargetText(B);
  if PrimaryButton.Caption <> Words then
  begin
    PrimaryButton.Caption := Words;
    if B = nil then PrimaryButton.Hint := 'Choose the Lazarus build or compiler that packages install into.'
    else if Lazarus then PrimaryButton.Hint :=
        'Install: download the package and tell this Lazarus where it is, with its own lazbuild. Nothing is compiled yet. Lazarus compiles it when one of your projects uses it.' +
        LineEnding + BuildHint(B)
    else
      PrimaryButton.Hint := 'Download the package and write its unit paths to this program''s own fpc-units.cfg. Your fpc.cfg is not changed.' + LineEnding + BuildHint(B);
    CompileButton.Visible := (B = nil) or Lazarus;
    IDEButton.Visible := (B = nil) or Lazarus;
    LayoutDetail;
  end;
  // The button a package needs most is the bold one, and the line under
  // the buttons says why.
  if Lazarus and (E <> nil) and Design then
  begin
    Words := E.Name + ' has parts for the form designer: "Install into the IDE..." puts them on the component palette and rebuilds the IDE. ' +
      'The other two buttons only let your projects use its units.';
    IDEButton.Font.Style := [fsBold];
    PrimaryButton.Font.Style := [];
  end
  else
  begin
    if Lazarus and (E <> nil) and (E.Packages.Count > 0) then
      Words := E.Name + ' has nothing for the form designer. "' + PrimaryButton.Caption + '" is all it needs: your projects can use its units then.'
    else
      Words := '';
    IDEButton.Font.Style := [];
    PrimaryButton.Font.Style := [fsBold];
  end;
  if (Words <> ActionNote.Caption) or ((fsBold in IDEButton.Font.Style) <> FIDEFirst) then
  begin
    ActionNote.Caption := Words;
    FIDEFirst := fsBold in IDEButton.Font.Style;
    LayoutDetail;
  end;
  PrimaryButton.Default := not FIDEFirst;
  IDEButton.Default := FIDEFirst;
  PrimaryButton.Enabled := Idle and ((B = nil) or CanInstall);
  TargetButton.Enabled := Idle and not DetailAsk.Visible;
  CompileButton.Enabled := CanInstall and Lazarus;
  IDEButton.Enabled := CanInstall and Lazarus and Design;
  CompileButton.Hint := 'Install and compile: the same as Install, then this Lazarus compiles the package now, to show whether it builds ' +
    'with yours. Pick it to check a package before you use it. The result is kept as a build report you can send.';
  if (E <> nil) and Lazarus and not Design then IDEButton.Hint :=
      'This package has nothing for the form designer, so there is nothing to put into the IDE. "Install" is all it needs.'
  else
    IDEButton.Hint := 'Install into the IDE: for packages with components for the form designer. Adds them to this Lazarus and ' +
      'rebuilds its IDE, which takes minutes, so they show on the component palette. You are asked first.';
  // The heading names the installation the tab shows.  The button beside it switches.
  if B = nil then
  begin
    InstalledLabel.Caption := 'Installed packages';
    Words := 'Choose an installation...';
    InstalledTarget.Width := Scale96ToFont(210);
  end
  else
  begin
    InstalledLabel.Caption := 'Installed in ' + TargetText(B);
    Words := 'Change  ' + Arrow;
    InstalledTarget.Width := Scale96ToFont(110);
  end;
  InstalledTarget.Caption := Words;
  if B <> nil then InstalledTarget.Hint := 'Each Lazarus and each FPC on this computer keeps its own packages. This switches to another one.' + LineEnding + BuildHint(B)
  else
    InstalledTarget.Hint := 'Choose the Lazarus build or compiler whose packages to show.';
  InstalledTarget.Enabled := Idle;
  // A question stands in place of the Installed tab's buttons until answered.
  if InstalledAsk.Visible then Idle := False;
  UpdateButton.Enabled := Idle and (OutdatedRow(SelectedRow) <> nil);
  UpdateAllButton.Enabled := Idle and (FOutdated <> nil) and (FOutdated.Count > 0);
  RemoveButton.Enabled := Idle and (SelectedRow <> nil);
  HoldButton.Enabled := Idle and (SelectedRow <> nil) and not SelectedRow.Get('unlisted', False);
  if (SelectedRow <> nil) and SelectedRow.Get('held', False) then HoldButton.Caption := 'Release hold'
  else
    HoldButton.Caption := 'Hold';
  RollbackButton.Enabled := Idle and (SelectedRow <> nil) and (SelectedRow.Get('rollback_tag', '') <> '');
  if RollbackButton.Enabled then RollbackButton.Hint := 'Link ' + SelectedRow.Get('rollback_tag', '') + ' again, the release an update replaced.'
  else
    RollbackButton.Hint := 'Link the release an update replaced again. Enabled when that release is still on disk.';
  CleanButton.Enabled := Idle;
  SavePortfolioButton.Enabled := Idle and (SelectedBuild <> nil);
  InstallPortfolioButton.Enabled := Idle and (SelectedBuild <> nil);
  AddPortfolioButton.Enabled := Idle;
  ReportButton.Enabled := Idle and (FUnsent > 0);
  if FUnsent > 0 then ReportButton.Caption := 'Send build reports (' + IntToStr(FUnsent) + ')'
  else
    ReportButton.Caption := 'Send build reports';
  Progress.Visible := Busy;
  if Busy then Progress.Style := pbstMarquee
  else
    Progress.Style := pbstNormal;
  // While something is installed the broker is on the move.  Other work shows him on the phone.
  if Busy then
  begin
    if FMoving then Words := 'PCWMOVE'
    else
      Words := 'PCWBUILDING';
    if Words <> FBusyShown then
    begin
      FBusyShown := Words;
      FHasBusyPicture := LoadPicture(BusyImage, Words);
    end;
  end
  else
    FMoving := False;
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

{ " It contains 7 program files." for a question, '' without any. }
function ContainsText(E: TCatalogEntry): string;
begin
  Result := '';
  if E.Programs > 0 then Result := ' It contains ' + ProgramCount(E.Programs) + '.';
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
    if not E.Offered then Body := Body + 'The site has not reviewed ' + E.Name + ' yet.' + ContainsText(E) + LineEnding + LineEnding;
    Body := Body + 'Lazarus folder: ' + B.Directory + LineEnding + 'Config folder: ' + B.Config + LineEnding + LineEnding +
      'The rebuild can take several minutes. Close that IDE first.';
    if QuestionDlg('Rebuild the Lazarus IDE?', Body, mtWarning, [mrYes, 'Rebuild the IDE', mrCancel, 'Cancel', 'IsDefault'], 0) <> mrYes then Exit;
    Capture(FInstallAsk, B);
    RunInstall(E.Identity, E.Name, False, True, FInstallAsk);
    Exit;
  end;
  Capture(FInstallAsk, B);
  if Confirm or not E.Offered then
  begin
    FInstallAsk.Entry := E.Identity;
    FInstallAsk.Title := E.Name;
    FInstallAsk.Compile := Compile;
    if not E.Offered then Ask('The site has not reviewed ' + E.Name + ' yet.' + ContainsText(E) + ' Install it into ' + TargetText(B) + ' anyway?', mtWarning,
        [mrYes, 'Install', mrCancel, 'Cancel'], 'install')
    else
      Ask('Install ' + E.Name + ' into ' + TargetText(B) + '?', mtConfirmation, [mrYes, 'Install', mrCancel, 'Cancel'], 'install');
    Exit;
  end;
  RunInstall(E.Identity, E.Name, Compile, False, FInstallAsk);
end;

procedure TPcwMainForm.RunInstall(const Entry, Title: string; Compile, IDE: boolean; const Asked: TPcwAsk);
var
  B: TBuild;
  Job: TPcwJob;
begin
  B := Asked.Build;
  if (B = nil) or Busy then Exit;
  Job := NewJobFor(jkInstall, Asked);
  Job.Entry := Entry;
  Job.Title := Title;
  Job.Options.Compile := Compile;
  Job.Options.InstallIDE := IDE;
  // An entry the site has not reviewed was asked about before this point.
  Job.Options.WantedAsked := True;
  if B.Directory = '' then AddLogAs(lkStep, 'Add ' + Title + ' to the compiler paths of ' + TargetText(B) + '.')
  else if IDE then AddLogAs(lkStep, 'Install ' + Title + ' into the IDE of ' + TargetText(B) + '.')
  else if Compile then AddLogAs(lkStep, 'Install and compile ' + Title + ' in ' + TargetText(B) + '.')
  else
    AddLogAs(lkStep, 'Install ' + Title + ' into ' + TargetText(B) + '.');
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
  AddLogAs(lkStep, 'Update ' + Row.Get('name', '') + '.');
  Start(Job);
end;

procedure TPcwMainForm.UpdateAllClick(Sender: TObject);
begin
  if Busy then Exit;
  AddLogAs(lkStep, 'Update every package that has a newer release.');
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
  Capture(FRemoveAsk, B);
  Ask('Remove ' + FRemoveAsk.Title + ' from ' + TargetText(B) + '?', mtConfirmation, [mrYes, 'Remove', mrCancel, 'Cancel'], 'remove');
end;

procedure TPcwMainForm.RunRemove(const Entry, Title: string; const Asked: TPcwAsk);
var
  Job: TPcwJob;
begin
  if (Asked.Build = nil) or Busy then Exit;
  Job := NewJobFor(jkRemove, Asked);
  Job.Entry := Entry;
  Job.Title := Title;
  AddLogAs(lkStep, 'Remove ' + Title + ' from ' + Asked.Target + '.');
  Start(Job);
end;

procedure TPcwMainForm.ReportClick(Sender: TObject);
begin
  if Busy then Exit;
  AddLogAs(lkStep, 'Send build reports.');
  Start(NewJob(jkReport));
end;

end.
