{ PasPackageBroker
  Copyright (C) 2026 Tony Stone
  SPDX-License-Identifier: 0BSD (the text is in the file LICENSE) }

unit pcEngine;
{$mode objfpc}{$H+}
interface

uses Classes, SysUtils, Contnrs, fpjson, pcCommon, pcIndex, pcBuilds, pcResolve, pcStore;

type
  TInstallOptions = record
    DryRun, Compile, InstallIDE: boolean;
    // One package of the entry, by name; '' for every package it holds.
    Package: string;
    // Lets lazbuild run the build commands a package file names.
    AllowCommands: boolean;
    // Widgetset passed to lazbuild; '' for the build's own default.
    Widgetset: string;
    // Lets entries in that the site has not reviewed or that another site provides.
    AllowUnreviewed: boolean;
    // Lets a release in that its site withdrew.  Only an install from a portfolio offers this.
    AllowWithdrawn: boolean;
    // Lets new installs come from an index past its expiry time.
    AllowExpired: boolean;
    // Lets a package in that comes from no catalog.
    AllowUnlisted: boolean;
    // The caller already asked about the wanted entry itself.
    WantedAsked: boolean;
    // Lets the catalog's copy take the place of a package the installation links from elsewhere.
    ReplaceLinks: boolean;
    // Which entry a required package is taken from when several carry it: one "package=key" per line.
    Providers: string;
  end;

  ELazbuild = class(EPkgError)
  public
    Output: string;
  end;

  { Asked before lazbuild may run what the package files name.  Each
    object of Commands has kind, package, file, what, text and consent. }
  TConfirmCommands = function(Commands: TJSONArray): boolean of object;
  { Asked before anything is fetched when a planned entry is not reviewed
    or comes from another site.  Each object has name, site, key, reason. }
  TConfirmSources = function(Items: TJSONArray): boolean of object;
  { Asked before a package from outside any catalog is fetched.  Source
    is the address, file or folder. }
  TConfirmUnlisted = function(const Source: string): boolean of object;
  { Asked when a source from outside a catalog holds several package
    files.  Names holds them all: the answer leaves the wanted ones. }
  TChoosePackages = function(Names: TStrings): boolean of object;
  { Asked for each package that the installation already links from a
    place that is not the packages folder.  Item has package, version
    and path of what is there, new_version, new_file and entry of the
    catalog's copy.  A no leaves that package as it is. }
  TConfirmReplace = function(Item: TJSONObject): boolean of object;
  { Asked once whether installs may be counted by the site. }
  TConfirmCount = function: boolean of object;
  { Asked when only projects the site has not reviewed carry a package
    that the install needs.  Item has package, entry (the wanted one) and
    candidates: name, key, site, identity, stars, tested, named and
    reviewed of each, the ranking's pick first.  True with Identity set
    to the one chosen; False stops the install before anything is fetched. }
  TChooseProvider = function(Item: TJSONObject; out Identity: string): boolean of object;

  TBroker = class
  private
    FMutationDepth: integer;
    FPlan: TJSONObject;
    // The releases that got a new use since the lock was taken: only those count as installs.
    FAdded: TStringList;
    // Entries the user chose to meet a requirement: not asked about again as sources.
    FChosen: TFPList;
    procedure SettleProviders(E: TCatalogEntry; Build: TBuild; const Options: TInstallOptions; Choices: TJSONArray; Saved: TStrings; out Again: boolean);
    function PackageFile(P: TCatalogPackage): string;
    procedure Keep(P: TCatalogPackage; const Outcome, Output: string; Build: TBuild; const Options: TInstallOptions);
    procedure Step(Build: TBuild; P: TCatalogPackage; const Action, Filename, Good, Bad: string; const Options: TInstallOptions);
    function CollectCommands(Plan: TInstallPlan; Known: TObjectList; Strict: boolean; out Checked: boolean): TJSONArray;
    procedure ReviewCommands(Commands: TJSONArray; Checked: boolean; Build: TBuild; const Options: TInstallOptions);
    procedure ReviewSources(Plan: TInstallPlan; Wanted: TCatalogEntry; const Options: TInstallOptions);
    procedure ReviewLinks(Plan: TInstallPlan; Build: TBuild; Known: TObjectList; const Options: TInstallOptions);
    procedure LogTheirs(Plan: TInstallPlan; Known: TObjectList);
    procedure SetAside(const ManifestFile, UserID, NewCommit: string; DryRun: boolean);
    procedure MarkPending(const ManifestFile, UserID, NewCommit: string; DryRun: boolean);
    procedure DropPending(const ManifestFile, UserID: string);
    function HoldsFile: string;
    function KnownFor(Build: TBuild; const Options: TInstallOptions): TObjectList;
    procedure DoInstall(E: TCatalogEntry; Build: TBuild; const Options: TInstallOptions; Names: TStrings = nil);
    procedure InstallPlanned(Plan: TInstallPlan; Build: TBuild; Known: TObjectList; const Options: TInstallOptions);
    procedure DoUpdate(const Name: string; const Options: TInstallOptions);
    procedure DoRemove(const Name: string; Build: TBuild; FPCOnly, DryRun: boolean);
    procedure RetireUse(const ManifestFile, UserID, PackageName: string; DryRun: boolean);
    procedure ToolLine(const S: string);
  public
    Catalog: TCatalog;
    Store: TPackageStore;
    Readmes: TReadmes;
    OnLog: TLogEvent;
    { With this set, each line goes here with its kind instead of to OnLog. }
    OnLogKind: TLogKindEvent;
    // On for the window: lazbuild's output goes to the log line by line as
    // it comes, and its failure message names only the error.
    PassOutput: boolean;
    { After a remove: the packages Lazarus still holds, one
      "package=ide" (in the IDE's install list) or "package=link" each. }
    Retained: TStringList;
    OnConfirmCommands: TConfirmCommands;
    OnConfirmSources: TConfirmSources;
    OnConfirmUnlisted: TConfirmUnlisted;
    OnConfirmReplace: TConfirmReplace;
    OnChoosePackages: TChoosePackages;
    OnConfirmCount: TConfirmCount;
    OnChooseProvider: TChooseProvider;
    // Results kept by this object since it was created.
    NewResults: integer;
    // Off for a program with a window of its own: messages leave out the
    // command line options and commands that would do the next step.
    Hints: boolean;
    // Set by an install whose plan was left with nothing to link.
    NothingDone: boolean;
    { Text when Hints is on, else ''. }
    function Hint(const Text: string): string; overload;
    { Text when Hints is on, else Instead: the window's words for it. }
    function Hint(const Text, Instead: string): string; overload;
    // The package lock.  Dry runs take none.
    procedure BeginMutation(DryRun: boolean);
    procedure EndMutation(DryRun: boolean);
    function LockFolder: string;
    // Every build found plus those the manifests name.
    function KnownBuildsWithManifests: TObjectList;
    { What is installed that its site has withdrawn or no longer offers:
      objects with kind (withdrawn, removed), name, site, key, tag, commit,
      note, when, folder, manifest and advice. }
    function Audit: TJSONArray;
    // Logs one warning line for each audit finding.
    procedure WarnAudit;
    { The releases of an entry from its site, newest first, each with
      installable, installed (on disk here) and latest. }
    function Versions(E: TCatalogEntry): TJSONArray;
    { The release of E that Ref names: a tag, or the start of a commit.
      The caller frees it. }
    function FindRelease(E: TCatalogEntry; const Ref: string): TCatalogEntry;
    procedure InstallRelease(E: TCatalogEntry; const Ref: string; Build: TBuild; const Options: TInstallOptions);
    function ReleasePlan(E: TCatalogEntry; const Ref: string; Build: TBuild; const Options: TInstallOptions): TJSONObject;
    { Installs exactly these entries, each a TCatalogEntry with the
      packages wanted, without the index and without looking for
      dependencies. }
    procedure InstallExact(Entries: TFPList; Build: TBuild; const Options: TInstallOptions);
    { Installs a package that is in no catalog from a zip address, a zip
      file or a folder.  Packages names the package files wanted, nil or
      empty to ask. }
    procedure InstallFrom(const Source, Name: string; Packages: TStrings; Build: TBuild; const Options: TInstallOptions);
    // Keeps update and outdated from moving an entry, or lets them again.
    procedure Hold(const Name: string; Held: boolean);
    function IsHeld(const Site, Key: string): boolean;
    function Holds: TJSONArray;
    { Links the release that an update replaced again, for one build or
      for compiler-only use.  The release it replaces is kept in turn. }
    procedure Rollback(const Name: string; Build: TBuild; FPCOnly, DryRun: boolean);
    { The packages that hold a unit, asked of every site: objects with
      unit, package, site and entry (id, key, name, offered). }
    function Which(const AUnit: string): TJSONArray;
    // Tells the site of an install when the user said yes to that.
    procedure CountIfAllowed(E: TCatalogEntry);
    { Runs the build's lazbuild with its folders, the action and the file,
      the build's compiler folder first on PATH.  Raises on a failure. }
    procedure LazCommand(Build: TBuild; const Action, Filename: string; DryRun: boolean; const Widgetset: string);
    constructor Create(const PackagesRoot: string; Fetcher: TFetcher);
    destructor Destroy; override;
    procedure Log(const S: string);
    procedure LogAs(Kind: TLogKind; const S: string);
    procedure LoadCatalog;
    // The entry's README from its site, asked for once and then remembered.
    function Readme(E: TCatalogEntry): TReadme;
    procedure Refresh(DryRun: boolean);
    procedure Install(E: TCatalogEntry; Build: TBuild; const Options: TInstallOptions);
    function InstallPlan(E: TCatalogEntry; Build: TBuild; const Options: TInstallOptions): TJSONObject;
    function Report(Newest: integer; DryRun: boolean): integer;
    function InstalledJSON(Build: TBuild): TJSONArray;
    // The packages recorded for Build, or for compiler-only use when nil.
    function Managed(Build: TBuild): TJSONArray;
    function Outdated: TJSONArray;
    procedure Update(const Name: string; const Options: TInstallOptions);
    procedure Remove(const Name: string; Build: TBuild; FPCOnly, DryRun: boolean);
  end;

{ Whether installs are counted: on, off or ask (not decided yet). }
function CountMode: string;
procedure SetCountMode(const Mode: string);
{ Whether the window offers to send the log after a step failed. }
function OfferSendLog: boolean;
procedure SetOfferSendLog(Offer: boolean);
{ The projects the user chose for required packages in an installation
  (nil for compiler-only use), as lines package=identity.  The caller
  frees the list. }
function SavedProviders(Build: TBuild): TStringList;
{ Keeps the user's choice of project for a required package in an
  installation, so it is not asked again.  An empty Identity forgets it. }
procedure SaveProvider(Build: TBuild; const Package, Identity: string);
{ The same for the installation that ProviderKey names. }
procedure SaveProviderFor(const Installation, Package, Identity: string);
{ The name the choices of an installation are kept under: its identity,
  or fpc for the compiler alone. }
function ProviderKey(Build: TBuild): string;

implementation

uses StrUtils, DateUtils, XMLRead, pcReport, pcStrings;

{ Why an entry needs the user's permission as a source, '' when it does not:
  it is not reviewed, comes from another site, or both, with its program files. }
function SourceReason(NotReviewed, OtherSite: boolean; Programs: int64): string;
begin
  Result := '';
  if NotReviewed and OtherSite then
    if Programs = 1 then Result := rsReasonNotReviewedOtherSiteOneProgram
    else if Programs > 1 then Result := Format(rsReasonNotReviewedOtherSitePrograms, [Programs])
    else
      Result := rsReasonNotReviewedOtherSite
  else if NotReviewed then
    if Programs = 1 then Result := rsReasonNotReviewedOneProgram
    else if Programs > 1 then Result := Format(rsReasonNotReviewedPrograms, [Programs])
    else
      Result := rsReasonNotReviewed
  else if OtherSite then
    if Programs = 1 then Result := rsReasonOtherSiteOneProgram
    else if Programs > 1 then Result := Format(rsReasonOtherSitePrograms, [Programs])
    else
      Result := rsReasonOtherSite;
end;

{ The log line that says where a requirement comes from. }
function RequirementFrom(const Package, Name, Key: string; Reviewed: boolean; Others: integer): string;
begin
  if Reviewed then
    if Others = 1 then Result := Format(rsRequirementFromReviewedOneOther, [Package, Name, Key])
    else if Others > 1 then Result := Format(rsRequirementFromReviewedOthers, [Package, Name, Key, Others])
    else
      Result := Format(rsRequirementFromReviewed, [Package, Name, Key])
  else if Others = 1 then Result := Format(rsRequirementFromUnreviewedOneOther, [Package, Name, Key])
  else if Others > 1 then Result := Format(rsRequirementFromUnreviewedOthers, [Package, Name, Key, Others])
  else
    Result := Format(rsRequirementFromUnreviewed, [Package, Name, Key]);
end;

function CountMode: string;
var
  Settings: TJSONObject;
begin
  Settings := LoadSettings;
  try
    Result := Settings.Get('count_installs', 'ask');
    if (Result <> 'on') and (Result <> 'off') then Result := 'ask';
  finally
    Settings.Free;
  end;
end;

procedure SetCountMode(const Mode: string);
var
  Settings: TJSONObject;
begin
  if (Mode <> 'on') and (Mode <> 'off') and (Mode <> 'ask') then raise EUsage.CreateFmt(rsCountInstallsValues, ['count-installs']);
  Settings := nil;
  LockState;
  try
    Settings := LoadSettings;
    if Settings.Find('count_installs') <> nil then Settings.Delete('count_installs');
    Settings.Add('count_installs', Mode);
    SaveSettings(Settings);
  finally
    Settings.Free;
    UnlockState;
  end;
end;

function OfferSendLog: boolean;
var
  Settings: TJSONObject;
begin
  Settings := LoadSettings;
  try
    Result := Settings.Get('offer_send_log', True);
  finally
    Settings.Free;
  end;
end;

procedure SetOfferSendLog(Offer: boolean);
var
  Settings: TJSONObject;
begin
  Settings := nil;
  LockState;
  try
    Settings := LoadSettings;
    if Settings.Find('offer_send_log') <> nil then Settings.Delete('offer_send_log');
    Settings.Add('offer_send_log', Offer);
    SaveSettings(Settings);
  finally
    Settings.Free;
    UnlockState;
  end;
end;

function ProviderKey(Build: TBuild): string;
begin
  if Build = nil then Result := 'fpc'
  else
    Result := Build.Identity;
end;

function SavedProviders(Build: TBuild): TStringList;
var
  Settings: TJSONObject;
  All, Mine: TJSONData;
  I: integer;
begin
  Result := TStringList.Create;
  Settings := LoadSettings;
  try
    All := Settings.Find('providers');
    if not (All is TJSONObject) then Exit;
    Mine := TJSONObject(All).Find(ProviderKey(Build));
    if Mine is TJSONObject then
      for I := 0 to Mine.Count - 1 do
        if Mine.Items[I].JSONType = jtString then Result.Add(TJSONObject(Mine).Names[I] + '=' + Mine.Items[I].AsString);
  finally
    Settings.Free;
  end;
end;

procedure SaveProvider(Build: TBuild; const Package, Identity: string);
begin
  SaveProviderFor(ProviderKey(Build), Package, Identity);
end;

procedure SaveProviderFor(const Installation, Package, Identity: string);
var
  Settings, All, Mine: TJSONObject;
begin
  Settings := nil;
  LockState;
  try
    Settings := LoadSettings;
    if not (Settings.Find('providers') is TJSONObject) then
    begin
      if Settings.Find('providers') <> nil then Settings.Delete('providers');
      Settings.Add('providers', TJSONObject.Create);
    end;
    All := Settings.Objects['providers'];
    if not (All.Find(Installation) is TJSONObject) then
    begin
      if All.Find(Installation) <> nil then All.Delete(Installation);
      All.Add(Installation, TJSONObject.Create);
    end;
    Mine := All.Objects[Installation];
    if Mine.Find(LowerCase(Package)) <> nil then Mine.Delete(LowerCase(Package));
    if Identity <> '' then Mine.Add(LowerCase(Package), Identity);
    SaveSettings(Settings);
  finally
    Settings.Free;
    UnlockState;
  end;
end;

function NewerEntry(E: TCatalogEntry; Manifest: TJSONObject): boolean;
var
  Previous: TJSONObject;
  Packages: TJSONArray;
  I, J: integer;
  OldDate, NewDate: TDateTime;
  P: TCatalogPackage;
begin
  Previous := Manifest.Objects['latest'];
  if TryISO8601ToDate(E.Released, NewDate, True) and TryISO8601ToDate(Previous.Get('released', ''), OldDate, True) then Exit(NewDate > OldDate);
  Packages := Previous.Arrays['packages'];
  for I := 0 to E.Packages.Count - 1 do
  begin
    P := TCatalogPackage(E.Packages[I]);
    for J := 0 to Packages.Count - 1 do
      if SameText(P.Name, Packages.Objects[J].Get('name', '')) and (CompareVersions(P.Version, Packages.Objects[J].Get('version', '')) > 0) then Exit(True);
  end;
  Result := (E.Released = '') and (Previous.Get('released', '') = '') and (E.Tag = '') and (Previous.Get('tag', '') = '');
end;

constructor TBroker.Create(const PackagesRoot: string; Fetcher: TFetcher);
begin
  inherited Create;
  Catalog := TCatalog.Create;
  Catalog.OnLogKind := @LogAs;
  Store := TPackageStore.Create(PackagesRoot, Fetcher);
  Store.OnLog := @Log;
  Store.OnLogKind := @LogAs;
  Readmes := TReadmes.Create;
  FAdded := TStringList.Create;
  FChosen := TFPList.Create;
  Retained := TStringList.Create;
  Hints := True;
end;

function TBroker.Hint(const Text: string): string;
begin
  if Hints then Result := Text
  else
    Result := '';
end;

function TBroker.Hint(const Text, Instead: string): string;
begin
  if Hints then Result := Text
  else
    Result := Instead;
end;

destructor TBroker.Destroy;
begin
  FAdded.Free;
  FChosen.Free;
  Retained.Free;
  Readmes.Free;
  Store.Free;
  Catalog.Free;
  inherited Destroy;
end;

procedure TBroker.Log(const S: string);
begin
  LogAs(lkInfo, S);
end;

procedure TBroker.LogAs(Kind: TLogKind; const S: string);
var
  Lines: TStringList;
  Line: string;
begin
  // Every line may hold text from a site, an archive or a program that ran.
  if Assigned(OnLogKind) then
  begin
    Lines := TStringList.Create;
    try
      SplitLines(Printable(S, True), Lines);
      for Line in Lines do OnLogKind(Kind, Line);
    finally
      Lines.Free;
    end;
  end
  else if Assigned(OnLog) then OnLog(Printable(S, True));
end;

procedure TBroker.ToolLine(const S: string);
begin
  LogAs(ToolLineKind(S), S);
end;

function TBroker.Readme(E: TCatalogEntry): TReadme;
begin
  Result := Readmes.Get(E, Store.Fetcher);
end;

procedure TBroker.LoadCatalog;
var
  Sites: TStringList;
  S: string;
begin
  Sites := LoadSites;
  try
    for S in Sites do Catalog.LoadCache(S);
  finally
    Sites.Free;
  end;
end;

procedure TBroker.Refresh(DryRun: boolean);
var
  Sites: TStringList;
  S, Address, Refused: string;
begin
  Refused := '';
  Sites := LoadSites;
  try
    if Sites.Count = 0 then raise EPkgError.CreateFmt(rsNoSitesConfigured, [CommandName + ' site add <url>']);
    for S in Sites do
    begin
      Address := S + '/catalog-index.json';
      if SiteWantsAll(S) then Address := Address + '?scope=all';
      // One request a site.  The saved copy's ETag, once that copy was checked, lets the site answer that nothing changed.
      if Catalog.SavedETag(S) <> '' then LogAs(lkCommand, Format(rsGetWithSavedETag, [Address]))
      else if FileExists(CacheFile(S)) then LogAs(lkCommand, Format(rsGetSavedNotChecked, [Address]))
      else
        LogAs(lkCommand, Format(rsGetNoSavedCopy, [Address]));
      // A site whose index is refused does not keep the others from being read.
      if not DryRun then
      try
        Catalog.Refresh(S, Store.Fetcher, SiteWantsAll(S));
      except
        on E: ESignature do Refused := Trim(Refused + LineEnding + E.Message);
      end;
    end;
    // What is installed is compared with what the sites pulled or no longer offer.
    if not DryRun then WarnAudit;
    if Refused <> '' then raise ESignature.Create(Refused);
  finally
    Sites.Free;
  end;
end;

{ The folder of the compiler a build uses, '' when it has none.  It is
  put first on PATH for the programs started for that build. }
function CompilerFolder(Build: TBuild): string;
begin
  Result := '';
  if (Build = nil) or (Build.Compiler = '') then Exit;
  Result := ExtractFileDir(Build.Compiler);
  if not DirectoryExists(Result) then Result := '';
end;

procedure TBroker.LazCommand(Build: TBuild; const Action, Filename: string; DryRun: boolean; const Widgetset: string);
var
  Args: TStringList;
  Output, S: string;
  Status: integer;
  Planned: TJSONArray;
  Failure: ELazbuild;
begin
  Args := TStringList.Create;
  try
    Args.Add('--lazarusdir=' + Build.Directory);
    Args.Add('--pcp=' + Build.Config);
    if Build.Compiler <> '' then Args.Add('--compiler=' + Build.Compiler);
    if Widgetset <> '' then Args.Add('--widgetset=' + Widgetset);
    if Action <> '' then Args.Add(Action);
    if Filename <> '' then Args.Add(Filename);
    LogAs(lkCommand, CommandText(Build.Lazbuild, Args));
    if FPlan <> nil then
    begin
      Planned := TJSONArray.Create;
      Planned.Add(Build.Lazbuild);
      for S in Args do Planned.Add(S);
      FPlan.Arrays['commands'].Add(Planned);
    end;
    if not DryRun then
    begin
      // lazbuild looks for fpc on PATH (fppkg does), and many installs have none there.
      if PassOutput then Status := RunCommand(Build.Lazbuild, Args, Output, '', 0, CompilerFolder(Build), @ToolLine)
      else
        Status := RunCommand(Build.Lazbuild, Args, Output, '', 0, CompilerFolder(Build));
      // A program that lazbuild started was blocked by an antivirus: said as such.
      if (Status <> 0) and AntivirusOutput(Output) then
        raise ELazbuild.CreateAntivirus(ahBlocked, Format(rsBlockedWhileLazbuild, [AntivirusName, ExtractFileName(Filename)]) + AntivirusMore);
      if Status <> 0 then
      begin
        // The log has the output already: the message names the error.
        if PassOutput then Failure := ELazbuild.CreateFmt(rsLazbuildFailedWith, [Status, ToolFailure(Output)])
        else
          Failure := ELazbuild.CreateFmt(rsLazbuildFailedOutput, [Status, LineEnding, Output]);
        Failure.Output := Output;
        raise Failure;
      end;
    end;
  finally
    Args.Free;
  end;
end;

function TBroker.LockFolder: string;
begin
  Result := Store.Root + PathDelim + '.' + StateName + '-lock';
end;

procedure TBroker.BeginMutation(DryRun: boolean);
var
  Owner: int64;
begin
  if DryRun then Exit;
  if FMutationDepth > 0 then
  begin
    Inc(FMutationDepth);
    Exit;
  end;
  CheckNoLinks(Store.Root);
  if not ForceDirectories(Store.Root) then raise EPkgError.Create(rsCannotCreatePackagesRoot);
  FAdded.Clear;
  if not MakeLock(LockFolder) then
  begin
    // The lock names the program that made it.  When that program is gone the lock is taken over.
    Owner := LockOwner(LockFolder);
    if (Owner > 0) and not ProcessAlive(Owner) then
    begin
      Log(Format(rsTookOverLock, [Owner]));
      DropLock(LockFolder);
      if MakeLock(LockFolder) then
      begin
        FMutationDepth := 1;
        Exit;
      end;
    end;
    if Owner > 0 then raise EPkgError.CreateFmt(rsLockExistsProcess, [LockFolder, Owner])
    else
      raise EPkgError.CreateFmt(rsLockExists, [LockFolder]);
  end;
  FMutationDepth := 1;
end;

procedure TBroker.EndMutation(DryRun: boolean);
begin
  if DryRun then Exit;
  Dec(FMutationDepth);
  if FMutationDepth > 0 then Exit;
  if not DropLock(LockFolder) then Log(Format(rsCouldNotRemoveLock, [LockFolder]));
end;

procedure TBroker.Install(E: TCatalogEntry; Build: TBuild; const Options: TInstallOptions);
begin
  BeginMutation(Options.DryRun);
  try
    DoInstall(E, Build, Options);
  finally
    EndMutation(Options.DryRun);
  end;
  if not Options.DryRun then CountIfAllowed(E);
end;

procedure TBroker.Update(const Name: string; const Options: TInstallOptions);
begin
  BeginMutation(Options.DryRun);
  try
    DoUpdate(Name, Options);
  finally
    EndMutation(Options.DryRun);
  end;
end;

procedure TBroker.Remove(const Name: string; Build: TBuild; FPCOnly, DryRun: boolean);
begin
  BeginMutation(DryRun);
  try
    DoRemove(Name, Build, FPCOnly, DryRun);
  finally
    EndMutation(DryRun);
  end;
end;

function TBroker.PackageFile(P: TCatalogPackage): string;
begin
  Result := IncludeTrailingPathDelimiter(Store.EntryFolder(P.Entry));
  if P.Path <> '' then Result := Result + NativePath(P.Path) + PathDelim;
  Result := Result + P.Filename;
end;

procedure TBroker.Keep(P: TCatalogPackage; const Outcome, Output: string; Build: TBuild; const Options: TInstallOptions);
begin
  if Options.DryRun then Exit;
  KeepResult(P.Entry, P.Name, Outcome, Output, Build, Options.Widgetset);
  Inc(NewResults);
end;

{ One lazbuild step whose outcome is kept for a later report. }
procedure TBroker.Step(Build: TBuild; P: TCatalogPackage; const Action, Filename, Good, Bad: string; const Options: TInstallOptions);
begin
  try
    LazCommand(Build, Action, Filename, Options.DryRun, Options.Widgetset);
  except
    on X: ELazbuild do
    begin
      Keep(P, Bad, X.Output, Build, Options);
      raise;
    end;
  end;
  if Good <> '' then Keep(P, Good, '', Build, Options);
end;

{ What the package files ask of a build: every package file in the
  unpacked folders of the plan, and the linked packages the planned ones
  require, which lazbuild compiles along with them.  Checked is False
  when a planned file is not on disk yet.  Strict refuses a file that
  moves tools or outputs out of its folder.  A planned package file, or
  one a planned one names as the file of a requirement, has to be
  readable.  Any other package file of the archive that cannot be read is
  skipped and said: lazbuild cannot load it either. }
function TBroker.CollectCommands(Plan: TInstallPlan; Known: TObjectList; Strict: boolean; out Checked: boolean): TJSONArray;
var
  Seen, Files, Found, Reached: TStringList;
  Complete: boolean;
  I: integer;
  Folder, S: string;

// The package files that requirements name, and the ones those name.
// Required: Owner is a package file that requires this one, else the package's name.
  procedure Reach(const Filename, Owner: string; Required: boolean);
  var
    More: TStringList;
    M: string;
  begin
    More := TStringList.Create;
    try
      try
        LPKDefaultFiles(Filename, More);
      except
        on X: EXMLReadError do
          if Required then raise EPkgError.CreateFmt(rsRequiredPackageFileUnreadable, [Owner, Filename, Printable(X.Message)])
          else
            raise EPkgError.CreateFmt(rsPackageFileUnreadable, [Owner, Filename, Printable(X.Message)]);
      end;
      for M in More do
        if FileExists(M) and (Reached.IndexOf(M) < 0) then
        begin
          Reached.Add(M);
          Reach(M, ExtractFileName(Filename), True);
        end;
    finally
      More.Free;
    end;
  end;

  procedure Visit(const Name, Filename, Inside: string);
  var
    Needs: TStringList;
    N, Next: string;
    J: integer;
    K: TKnownPackage;
  begin
    if Seen.IndexOf(LowerCase(Name)) >= 0 then Exit;
    Seen.Add(LowerCase(Name));
    if not FileExists(Filename) then
    begin
      Complete := False;
      Exit;
    end;
    Files.Add(Filename);
    Reach(Filename, Name, False);
    AddLPKReview(Filename, Name, Inside, Result);
    Needs := TStringList.Create;
    try
      LPKRequires(Filename, Needs);
      for N in Needs do
      begin
        Next := '';
        for J := 0 to Plan.Packages.Count - 1 do
          if SameText(TCatalogPackage(Plan.Packages[J]).Name, N) then Next := PackageFile(TCatalogPackage(Plan.Packages[J]));
        if Next <> '' then Continue;
        for J := 0 to Known.Count - 1 do
        begin
          K := TKnownPackage(Known[J]);
          if SameText(K.Name, N) and K.Linked and not K.Shipped then Next := K.Filename;
        end;
        // A package the user linked earlier is shown, never refused.
        if Next <> '' then Visit(N, Next, '');
      end;
    finally
      Needs.Free;
    end;
  end;

begin
  Result := TJSONArray.Create;
  Seen := TStringList.Create;
  Files := TStringList.Create;
  Found := TStringList.Create;
  Reached := TStringList.Create;
  Complete := True;
  try
    try
      for I := 0 to Plan.Packages.Count - 1 do
      begin
        Folder := '';
        if Strict then Folder := Store.EntryFolder(TCatalogPackage(Plan.Packages[I]).Entry);
        Visit(TCatalogPackage(Plan.Packages[I]).Name, PackageFile(TCatalogPackage(Plan.Packages[I])), Folder);
      end;
      // Lazarus can open any package file of the archive through a requirement.
      for I := 0 to Plan.Entries.Count - 1 do
      begin
        Folder := Store.EntryFolder(TCatalogEntry(Plan.Entries[I]));
        if not DirectoryExists(Folder) then Continue;
        Found.Clear;
        FindPackageFiles(Folder, Found);
        for S in Found do
          if Files.IndexOf(S) < 0 then
          begin
            Files.Add(S);
            try
              if Strict then AddLPKReview(S, LPKName(S), Folder, Result)
              else
                AddLPKReview(S, LPKName(S), '', Result);
            except
              on X: EXMLReadError do
              begin
                // A template or a broken file nothing planned leads to.
                if Reached.IndexOf(S) >= 0 then raise EPkgError.CreateFmt(rsPlannedRequirementUnreadable, [S, Printable(X.Message)]);
                Log(Format(rsSkippedUnreadablePackageFile, [StringReplace(Copy(S, Length(Folder) + 2, MaxInt), PathDelim, '/', [rfReplaceAll])]));
              end;
            end;
          end;
      end;
    except
      Result.Free;
      raise;
    end;
  finally
    Reached.Free;
    Found.Free;
    Files.Free;
    Seen.Free;
  end;
  Checked := Complete;
end;

{ Shows what the package files ask for and stops before lazbuild can run
  any of it unless it was allowed. }
procedure TBroker.ReviewCommands(Commands: TJSONArray; Checked: boolean; Build: TBuild; const Options: TInstallOptions);
var
  I, Needed: integer;
  O: TJSONObject;
begin
  if FPlan <> nil then
  begin
    FPlan.Add('build_commands', Commands.Clone);
    FPlan.Add('build_commands_checked', Checked);
  end;
  if not Checked then Log(rsBuildCommandsCheckedLater);
  Needed := 0;
  for I := 0 to Commands.Count - 1 do if Commands.Objects[I].Get('consent', False) then Inc(Needed);
  if Commands.Count = 0 then Exit;
  if Build = nil then
  begin
    if Needed = 1 then Log(rsOneBuildCommandCompilerOnly)
    else if Needed > 1 then Log(Format(rsBuildCommandsCompilerOnly, [Needed]));
    Exit;
  end;
  for I := 0 to Commands.Count - 1 do
  begin
    O := Commands.Objects[I];
    if (O.Get('kind', '') = 'command') and (O.Get('when', '') = 'after') then
      Log(Format(rsBuildCommandAfter, [O.Get('package', ''), O.Get('file', ''), O.Get('text', '')]))
    else if O.Get('kind', '') = 'command' then
      Log(Format(rsBuildCommandBefore, [O.Get('package', ''), O.Get('file', ''), O.Get('text', '')]))
    else if O.Get('kind', '') = 'compiler' then
      Log(Format(rsCompilerProgramNamed, [O.Get('package', ''), O.Get('file', ''), O.Get('text', '')]))
    else if O.Get('kind', '') = 'conditionals' then
      Log(Format(rsBuildMacros, [O.Get('package', ''), O.Get('file', ''), O.Get('text', '')]))
    else
      Log(Format(rsCompilerOptionsIn, [O.Get('package', ''), O.Get('file', ''), O.Get('text', '')]));
  end;
  if Needed = 0 then Exit;
  if not (Options.Compile or Options.InstallIDE) then
  begin
    Log(rsNothingCompiledNow);
    Exit;
  end;
  if Options.DryRun or Options.AllowCommands then Exit;
  if not Assigned(OnConfirmCommands) or not OnConfirmCommands(Commands) then
    raise EPkgError.CreateFmt(rsBuildCommandsNotAllowed, ['--allow-commands']);
end;

{ Names the planned entries the site has not reviewed and those from
  another site than the wanted entry, and stops before anything is
  fetched unless they were allowed. }
procedure TBroker.ReviewSources(Plan: TInstallPlan; Wanted: TCatalogEntry; const Options: TInstallOptions);
var
  Items: TJSONArray;
  I: integer;
  E: TCatalogEntry;
  Reason: string;
begin
  Items := TJSONArray.Create;
  try
    for I := 0 to Plan.Entries.Count - 1 do
    begin
      E := TCatalogEntry(Plan.Entries[I]);
      Reason := '';
      if E.Site = UnlistedSite then Continue;
      // The user chose this project for a requirement, by name or by an earlier answer.
      if (E <> Wanted) and (FChosen.IndexOf(E) >= 0) then Continue;
      Reason := SourceReason(not E.Offered, (Wanted <> nil) and (E.Site <> Wanted.Site), E.Programs);
      if Reason = '' then Continue;
      Items.Add(TJSONObject.Create(['name', E.Name, 'site', E.Site, 'key', E.Key, 'reason', Reason, 'dependency', E <> Wanted, 'asked',
        (E = Wanted) and Options.WantedAsked]));
      if E = Wanted then Log(Format(rsEntryIs, [E.Name, Reason, E.Identity]))
      else
        Log(Format(rsDependencyIs, [E.Name, Reason, E.Identity]));
    end;
    if FPlan <> nil then FPlan.Add('needs_confirmation', Items.Clone);
    // The caller may have asked about the wanted entry itself already.
    for I := Items.Count - 1 downto 0 do if Items.Objects[I].Get('asked', False) then Items.Delete(I);
    if (Items.Count = 0) or Options.DryRun or Options.AllowUnreviewed then Exit;
    if not Assigned(OnConfirmSources) or not OnConfirmSources(Items) then
      raise EPkgError.CreateFmt(rsSourcesNotAllowed, ['--allow-unreviewed']);
  finally
    Items.Free;
  end;
end;

{ The packages the target has, after the checks every install starts with. }
function TBroker.KnownFor(Build: TBuild; const Options: TInstallOptions): TObjectList;
var
  Compiler: TBuild;
begin
  if (Build = nil) and (Options.Compile or Options.InstallIDE) then raise EUsage.CreateFmt(rsCompileNeedsBuild, ['--compile', '--install-ide']);
  if (Build <> nil) and (Build.Directory = '') then raise EUsage.CreateFmt(rsChooseBuildOrFpc, ['--fpc']);
  // The build was chosen as the target: its own programs may be asked now.
  if (Build <> nil) and not Options.DryRun then AskBuild(Build);
  if Build <> nil then Result := Build.Inventory(Store.Root)
  else
  begin
    Compiler := CompilerBuild(ExeSearch('fpc' + ExeSuffix, GetEnvironmentVariable('PATH')));
    try
      Result := Compiler.Inventory(Store.Root);
    finally
      Compiler.Free;
    end;
  end;
end;

{ The requirements that only projects the site has not reviewed carry:
  taken as ranked when that is allowed, shown in a dry run, else asked
  about.  An answer is kept for the installation, and Again says the plan
  has to be made once more with it. }
procedure TBroker.SettleProviders(E: TCatalogEntry; Build: TBuild; const Options: TInstallOptions; Choices: TJSONArray; Saved: TStrings; out Again: boolean);
var
  I, J: integer;
  O, C, Item: TJSONObject;
  Candidates: TJSONArray;
  Package, List, Chosen, Words, Tested, Cause: string;
  Known: boolean;
begin
  Again := False;
  for I := 0 to Choices.Count - 1 do
  begin
    O := Choices.Objects[I];
    if not O.Get('ask', False) then Continue;
    Package := O.Get('package', '');
    Candidates := O.Arrays['candidates'];
    Cause := O.Get('question', 'unreviewed');
    // Those ranked before the pick whose own requirements cannot be met.
    if O.Find('unusable') is TJSONArray then
      for J := 0 to O.Arrays['unusable'].Count - 1 do
      begin
        C := O.Arrays['unusable'].Objects[J];
        Log(Format(rsRequirementNotOffered, [Package, C.Get('name', ''), C.Get('key', ''), C.Get('problem', '')]));
      end;
    // The permission covers projects not reviewed, nothing else: not an
    // application's copies, and not a copy taken in place of a home.
    if Options.AllowUnreviewed and (Cause = 'unreviewed') then
    begin
      LogAs(lkWarning, Format(rsRequirementTakingFirst, [Package, O.Get('name', ''), O.Get('key', ''), O.Get('reason', ''), Hint(' (--allow-unreviewed)')]));
      Continue;
    end;
    // The candidates, as the question and the refusal list them.
    List := '';
    for J := 0 to Candidates.Count - 1 do
    begin
      C := Candidates.Objects[J];
      Tested := C.Get('tested', 'untested');
      // One row of fields: each is a phrase of its own.
      if Tested = 'works' then Tested := rsFieldBuildsHere
      else if Tested = 'fails' then Tested := rsFieldFailsHere
      else if Build = nil then Tested := rsFieldNotTested
      else
        Tested := rsFieldNotTestedHere;
      Words := '  ' + C.Get('key', '') + '  ' + C.Get('name', '') + '  ' + Format(rsFieldStars, [C.Get('stars', int64(0))]) + '  ' + Tested + '  ';
      if C.Get('named', False) then Words := Words + rsFieldNamedForPackage
      else
        Words := Words + rsFieldCarriesCopy;
      if C.Get('application', False) then Words := Words + '  ' + rsFieldApplication;
      if C.Get('programs', int64(0)) = 1 then Words := Words + '  ' + rsFieldOneProgramFile
      else if C.Get('programs', int64(0)) > 1 then Words := Words + '  ' + Format(rsFieldProgramFiles, [C.Get('programs', int64(0))]);
      if J = 0 then Words := Words + '  ' + rsFieldFirstInOrder;
      List := List + LineEnding + Words;
    end;
    if Options.DryRun then
    begin
      if FPlan <> nil then FPlan.Arrays['provider_questions'].Add(O.Clone);
      if Cause = 'home_missing' then LogAs(lkWarning, Format(rsRequirementHomeMissingAsk, [Package, O.Get('home', ''), List]))
      else if Cause = 'no_home' then LogAs(lkWarning, Format(rsRequirementNoHomeAsk, [Package, List]))
      else if Cause = 'undecided' then LogAs(lkWarning, Format(rsRequirementUndecidedAsk, [Package, List]))
      else if Cause = 'application' then LogAs(lkWarning, Format(rsRequirementOnlyAppsAsk, [Package, List]))
      else
        LogAs(lkWarning, Format(rsRequirementOnlyUnreviewedAsk, [Package, List]));
      Continue;
    end;
    if not Assigned(OnChooseProvider) then
    begin
      if Cause <> 'unreviewed' then
      begin
        if Cause = 'home_missing' then Words := Format(rsHomeMissingNothingFetched, [O.Get('home', ''), Package, E.Name, List])
        else if Cause = 'no_home' then Words := Format(rsNoHomeNothingFetched, [Package, E.Name, List])
        else if Cause = 'undecided' then Words := Format(rsHomeUndecidedNothingFetched, [Package, E.Name, List])
        else
          Words := Format(rsOnlyAppsCarryNothingFetched, [Package, E.Name, List]);
        Tested := Format(rsNameOneProvider, ['--provider ' + Package + '=<key>', '--provider ' + Package + '=' + Candidates.Objects[0].Get('key', '')]);
      end
      else
      begin
        Words := Format(rsOnlyUnreviewedCarryNothingFetched, [Package, E.Name, List]);
        Tested := Format(rsNameOneProviderOrFirst, ['--provider ' + Package + '=<key>', '--provider ' + Package + '=' +
          Candidates.Objects[0].Get('key', ''), '--allow-unreviewed']);
      end;
      raise EPkgError.Create(Words + LineEnding + Hint(Tested, rsChooseOneOfThem));
    end;
    // The installation goes with the question: an update asks for each installation in turn.
    Item := TJSONObject.Create(['package', Package, 'entry', E.Name, 'entry_identity', E.Identity, 'installation', ProviderKey(Build),
      'application', O.Get('application', False), 'question', Cause, 'home', O.Get('home', ''), 'candidates', Candidates.Clone]);
    try
      if not OnChooseProvider(Item, Chosen) then
        raise EPkgError.CreateFmt(rsNoProjectChosen, [Package]);
    finally
      Item.Free;
    end;
    Known := False;
    for J := 0 to Candidates.Count - 1 do
      if (Candidates.Objects[J].Get('identity', '') = Chosen) or (Candidates.Objects[J].Get('key', '') = Chosen) then
      begin
        Chosen := Candidates.Objects[J].Get('identity', '');
        Known := True;
      end;
    if not Known then raise EPkgError.CreateFmt(rsNoListedProjectChosen, [Package]);
    SaveProvider(Build, Package, Chosen);
    Saved.Values[Package] := Chosen;
    Log(Format(rsRequirementYouChose, [Package, Chosen]));
    Again := True;
    Exit;
  end;
end;

procedure TBroker.DoInstall(E: TCatalogEntry; Build: TBuild; const Options: TInstallOptions; Names: TStrings);
var
  Known: TObjectList;
  Skipped, Overrides, Saved: TStringList;
  Choices: TJSONArray;
  Plan: TInstallPlan;
  I, J: integer;
  Widgetset, Words, Have, How: string;
  O: TJSONObject;
  Again: boolean;
begin
  Known := KnownFor(Build, Options);
  Plan := nil;
  FChosen.Clear;
  try
    Skipped := TStringList.Create;
    Overrides := TStringList.Create;
    Saved := SavedProviders(Build);
    Choices := TJSONArray.Create;
    try
      Overrides.Text := Options.Providers;
      Widgetset := Options.Widgetset;
      if (Widgetset = '') and (Build <> nil) then Widgetset := Build.DefaultWidgetset;
      // Made again after the user chose a project for a requirement: that one may need others.
      repeat
        FreeAndNil(Plan);
        Skipped.Clear;
        Choices.Clear;
        Plan := Resolve(Catalog, E, Known, Options.Package, Skipped, Build = nil, Names, Build, Widgetset, Overrides, Choices, Saved);
        SettleProviders(E, Build, Options, Choices, Saved, Again);
      until not Again;
      for I := 0 to Skipped.Count - 1 do Log(Format(rsLeftOut, [Skipped[I]]));
      // Where each requirement comes from, and whether that project is reviewed.
      Have := '';
      for I := 0 to Choices.Count - 1 do
      begin
        O := Choices.Objects[I];
        if O.Get('from', '') = 'installed' then
        begin
          if Have <> '' then Have := Have + ', ';
          Have := Have + O.Get('package', '');
          Continue;
        end;
        if O.Get('from', '') = 'project' then
        begin
          Log(Format(rsRequirementComesWith, [O.Get('package', ''), E.Name]));
          Continue;
        end;
        Words := RequirementFrom(O.Get('package', ''), O.Get('name', ''), O.Get('key', ''), O.Get('reviewed', False), O.Get('others', 0));
        How := O.Get('how', '');
        if How = 'you' then Words := Words + ' ' + rsYouNamedIt
        else if How = 'saved' then Words := Words + ' ' + rsYouChoseItBefore
        else
        begin
          Words := Words + ' ' + Format(rsChosenBecause, [O.Get('reason', '')]);
          if O.Get('others', 0) > 0 then Words := Words + Hint(' ' + Format(rsNameAnotherProvider, ['--provider ' + O.Get('package', '') + '=<key>']));
        end;
        // The rest of the log follows the choice: its entry is not asked about as a source.
        if (How = 'you') or (How = 'saved') or (O.Get('ask', False) and Options.DryRun) then
          for J := 0 to Plan.Entries.Count - 1 do
            if TCatalogEntry(Plan.Entries[J]).Identity = O.Get('identity', '') then FChosen.Add(Plan.Entries[J]);
        // A project named on the command line is kept for the installation, as an answer is, and replaces an earlier one.
        if (How = 'you') and not Options.DryRun then SaveProvider(Build, O.Get('package', ''), O.Get('identity', ''));
        if not O.Get('ask', False) then Log(Words);
        if FPlan <> nil then FPlan.Arrays['provider_choices'].Add(O.Clone);
      end;
      if Have <> '' then Log(Format(rsRequirementsPresent, [Have]));
      if FPlan <> nil then FPlan.Add('requirements', Choices.Clone);
      LogTheirs(Plan, Known);
    finally
      Choices.Free;
      Saved.Free;
      Overrides.Free;
      Skipped.Free;
    end;
    ReviewLinks(Plan, Build, Known, Options);
    ReviewSources(Plan, E, Options);
    InstallPlanned(Plan, Build, Known, Options);
  finally
    Plan.Free;
    Known.Free;
  end;
end;

{ Says which requirements of the plan the installation has from a folder
  of the user's own: those are used as they are, never fetched or changed. }
procedure TBroker.LogTheirs(Plan: TInstallPlan; Known: TObjectList);
var
  I, J: integer;
  R: TRequirement;
  K: TKnownPackage;
  Told: TStringList;
begin
  if Known = nil then Exit;
  Told := TStringList.Create;
  try
    for I := 0 to Plan.Packages.Count - 1 do
      for R in TCatalogPackage(Plan.Packages[I]).Requires do
      begin
        if Told.IndexOf(LowerCase(R.Name)) >= 0 then Continue;
        for J := 0 to Known.Count - 1 do
        begin
          K := TKnownPackage(Known[J]);
          if not SameText(K.Name, R.Name) or K.Shipped or not K.Linked or not FileExists(K.Filename) or PathInside(Store.Root, K.Filename) then Continue;
          Told.Add(LowerCase(R.Name));
          Log(Format(rsAlreadyInLazarus, [K.Name, K.Filename]));
          Break;
        end;
      end;
  finally
    Told.Free;
  end;
end;

{ Finds the planned packages that the installation already has from
  somewhere else.  One that ships with Lazarus is never replaced.  One
  the user linked from a folder of their own is replaced only with a
  yes: without it that package leaves the plan and stays as it is, and
  the rest of the plan goes ahead. }
procedure TBroker.ReviewLinks(Plan: TInstallPlan; Build: TBuild; Known: TObjectList; const Options: TInstallOptions);
var
  I, J: integer;
  P: TCatalogPackage;
  K, Theirs: TKnownPackage;
  Shipped, Leave, Used: boolean;
  Item: TJSONObject;
  Stay: TFPList;
begin
  if Build = nil then Exit;
  Stay := TFPList.Create;
  try
    for I := 0 to Plan.Packages.Count - 1 do
    begin
      P := TCatalogPackage(Plan.Packages[I]);
      Theirs := nil;
      Shipped := False;
      for J := 0 to Known.Count - 1 do
      begin
        K := TKnownPackage(Known[J]);
        if not SameText(K.Name, P.Name) or not FileExists(K.Filename) then Continue;
        if K.Shipped then Shipped := True
        // A link into the packages folder is one of ours: an update or a second install.
        else if K.Linked and not PathInside(Store.Root, K.Filename) then Theirs := K;
      end;
      Leave := False;
      if Shipped then
      begin
        Log(Format(rsShipsWithLazarus, [P.Name]));
        Leave := True;
      end
      else if Theirs <> nil then
      begin
        Item := TJSONObject.Create(['package', P.Name, 'version', Theirs.Version, 'path', Theirs.Filename, 'new_version', P.Version,
          'new_file', PackageFile(P), 'entry', P.Entry.Name]);
        try
          Log(Format(rsLazarusHasLink, [P.Name, Theirs.Version, Theirs.Filename]));
          if FPlan <> nil then FPlan.Arrays['replaces_link'].Add(Item.Clone);
          // A dry run shows what a yes would do.
          if not (Options.DryRun or Options.ReplaceLinks) then Leave := not (Assigned(OnConfirmReplace) and OnConfirmReplace(Item));
          if Leave then Log(Format(rsLeftLinked, [P.Name, Theirs.Filename]) + Hint(' ' + Format(rsReplaceLinksWould, ['--replace-links'])));
        finally
          Item.Free;
        end;
      end;
      if Leave then Stay.Add(P);
    end;
    for I := 0 to Stay.Count - 1 do Plan.Packages.Remove(Stay[I]);
    // An entry none of whose packages is linked now is not fetched.
    for I := Plan.Entries.Count - 1 downto 0 do
    begin
      Used := False;
      for J := 0 to Plan.Packages.Count - 1 do if TCatalogPackage(Plan.Packages[J]).Entry = TCatalogEntry(Plan.Entries[I]) then Used := True;
      if not Used then Plan.Entries.Delete(I);
    end;
  finally
    Stay.Free;
  end;
end;

{ Fetches, checks and links what a plan holds.  Every kind of install ends here. }
procedure TBroker.InstallPlanned(Plan: TInstallPlan; Build: TBuild; Known: TObjectList; const Options: TInstallOptions);
var
  Lines, Notes: TStringList;
  I: integer;
  Entry: TCatalogEntry;
  P: TCatalogPackage;
  Folder, Filename, Note, Since: string;
  Design: TFPList;
  Commands: TJSONArray;
  Checked: boolean;
begin
  // A release its site pulled is not installed.
  for I := 0 to Plan.Entries.Count - 1 do
  begin
    Entry := TCatalogEntry(Plan.Entries[I]);
    if Catalog.IsWithdrawn(Entry.Site, Entry.Key, Entry.Commit, Note, Since) then
    begin
      if Note = '' then Note := rsNoReasonGiven;
      if FPlan <> nil then
        FPlan.Arrays['withdrawn'].Add(TJSONObject.Create(['name', Entry.Name, 'site', Entry.Site, 'key', Entry.Key, 'tag', Entry.Tag,
          'commit', Entry.Commit, 'note', Note, 'when', Since]));
      if Options.AllowWithdrawn then LogAs(lkWarning, Format(rsWithdrawnInstalledAnyway, [Entry.Tag, Entry.Name, WithoutStop(Note)]))
      else if Options.DryRun then LogAs(lkWarning, Format(rsWithdrawnRefusedWhenRun, [Entry.Tag, Entry.Name, WithoutStop(Note)]))
      else
        raise EPkgError.Create(Format(rsWithdrawnNothingInstalled, [Entry.Tag, Entry.Name, WithStop(Note)]) +
          Hint(' ' + Format(rsRefreshOrSeeVersions, ['refresh', CommandName + ' versions ' + Entry.Name])));
    end;
  end;
  // Nothing new comes from an index past its time, unless that is allowed.
  for I := 0 to Plan.Entries.Count - 1 do
  begin
    Entry := TCatalogEntry(Plan.Entries[I]);
    if (Entry.Site = UnlistedSite) or not Catalog.IsStale(Entry.Site) then Continue;
    if FPlan <> nil then FPlan.Arrays['expired'].Add(TJSONObject.Create(['name', Entry.Name, 'site', Entry.Site, 'key', Entry.Key]));
    if Options.AllowExpired or SiteAllowsExpired(Entry.Site) then LogAs(lkWarning, Format(rsExpiredInstalledAnyway, [Entry.Name, Entry.Site]))
    else if Options.DryRun then LogAs(lkWarning, Format(rsExpiredRefusedWhenRun, [Entry.Name, Entry.Site]))
    else
      raise EPkgError.Create(Format(rsExpiredNothingInstalled, [Entry.Site, Entry.Name]) + Hint(' ' + Format(rsRefreshOrAllowExpired,
        [CommandName + ' refresh', '--allow-expired']), ' ' + rsExpiredRefreshOrAllow));
  end;
  if Plan.Packages.Count = 0 then
  begin
    Log(rsNothingToDo);
    NothingDone := True;
    Exit;
  end;
  Commands := nil;
  Design := TFPList.Create;
  try
    // The plan, one line for each release.  What happens after it is said in other words.
    for I := 0 to Plan.Entries.Count - 1 do
    begin
      Entry := TCatalogEntry(Plan.Entries[I]);
      Folder := Store.EntryFolder(Entry);
      if DirectoryExists(Folder) then Log(Format(rsUseUnpacked, [Trim(Entry.Name + ' ' + Entry.Tag), Folder]))
      else
        Log(Format(rsDownloadCheckUnpack, [Entry.ZipURL, Entry.Size, Entry.SHA256, Folder]));
      if not DirectoryExists(Folder) and (Entry.Upstream <> '') and (Entry.Upstream <> Entry.ZipURL) then
        Log('  ' + Format(rsWhenSiteCopyFails, [Entry.Upstream]));
      if FPlan <> nil then
        FPlan.Arrays['entries'].Add(TJSONObject.Create(['name', Entry.Name, 'site', Entry.Site, 'key', Entry.Key, 'commit', Entry.Commit,
          'zip', Entry.ZipURL, 'upstream', Entry.Upstream, 'size', Entry.Size, 'sha256', Entry.SHA256, 'folder', Folder, 'downloaded', DirectoryExists(Folder)]));
    end;
    if FPlan <> nil then
      for I := 0 to Plan.Packages.Count - 1 do
      begin
        P := TCatalogPackage(Plan.Packages[I]);
        FPlan.Arrays['packages'].Add(TJSONObject.Create(['name', P.Name, 'version', P.Version, 'kind', KindCode(P.Kind), 'file', PackageFile(P)]));
      end;
    // Fetch all archives before changing a build's links.  One from outside a catalog is unpacked already.
    if not Options.DryRun then
      for I := 0 to Plan.Entries.Count - 1 do
        if TCatalogEntry(Plan.Entries[I]).Site <> UnlistedSite then Store.FetchEntry(TCatalogEntry(Plan.Entries[I]));
    if not Options.DryRun then
    begin
      Lines := TStringList.Create;
      Notes := TStringList.Create;
      try
        for I := 0 to Plan.Packages.Count - 1 do
        begin
          P := TCatalogPackage(Plan.Packages[I]);
          Filename := PackageFile(P);
          CheckNoLinks(Filename);
          if not FileExists(Filename) then raise EPkgError.CreateFmt(rsPackageFileMissingFromArchive, [Filename]);
          if Build = nil then AddLPKPaths(Filename, Store.EntryFolder(P.Entry), Lines, Notes);
        end;
      finally
        Notes.Free;
        Lines.Free;
      end;
    end;
    // No lazbuild step runs before the build commands are shown and allowed.
    Commands := CollectCommands(Plan, Known, Build <> nil, Checked);
    ReviewCommands(Commands, Checked, Build, Options);
    for I := 0 to Plan.Packages.Count - 1 do
    begin
      P := TCatalogPackage(Plan.Packages[I]);
      Filename := PackageFile(P);
      if Build <> nil then
      begin
        // Record the target before an external command can create a link.
        if not Options.DryRun and Store.RecordUse(P.Entry, P, Build) then FAdded.Add(P.Entry.Identity + '|' + P.Entry.Commit);
        LazCommand(Build, '--add-package-link', Filename, Options.DryRun, '');
        if Options.Compile then Step(Build, P, '', Filename, 'built', 'failed', Options);
        if Options.InstallIDE and (P.Kind in [0, 1]) then
        begin
          Step(Build, P, '--add-package', Filename, '', 'install-failed', Options);
          Design.Add(P);
        end;
      end
      else if not Options.DryRun and Store.RecordUse(P.Entry, P, nil) then FAdded.Add(P.Entry.Identity + '|' + P.Entry.Commit);
    end;
    if Design.Count > 0 then
    begin
      try
        LazCommand(Build, '--build-ide=', '', Options.DryRun, Options.Widgetset);
      except
        on X: ELazbuild do
        begin
          for I := 0 to Design.Count - 1 do Keep(TCatalogPackage(Design[I]), 'install-failed', X.Output, Build, Options);
          raise;
        end;
      end;
      for I := 0 to Design.Count - 1 do Keep(TCatalogPackage(Design[I]), 'installed', '', Build, Options);
    end;
    if Build = nil then
    begin
      Log(Format(rsWriteCompilerConfig, [Store.Root + PathDelim + 'fpc-units.cfg']));
      if not Options.DryRun then Store.WriteCompilerConfig
      else
        Log('#INCLUDE ' + Store.Root + PathDelim + 'fpc-units.cfg');
    end;
  finally
    Design.Free;
    Commands.Free;
  end;
end;

{ What an install would do, as data: the entries to fetch, the packages,
  each lazbuild command and the build commands the package files name. }
function TBroker.InstallPlan(E: TCatalogEntry; Build: TBuild; const Options: TInstallOptions): TJSONObject;
var
  O: TInstallOptions;
  SavedLog: TLogEvent;
  SavedKind: TLogKindEvent;
begin
  O := Options;
  O.DryRun := True;
  SavedLog := OnLog;
  SavedKind := OnLogKind;
  OnLogKind := nil;
  OnLog := nil;
  FPlan := TJSONObject.Create(['entry', E.Identity, 'entries', TJSONArray.Create, 'packages', TJSONArray.Create, 'commands', TJSONArray.Create,
    'withdrawn', TJSONArray.Create, 'expired', TJSONArray.Create, 'replaces_link', TJSONArray.Create, 'provider_choices', TJSONArray.Create,
    'provider_questions', TJSONArray.Create]);
  try
    try
      if Build <> nil then FPlan.Add('build', Build.ID)
      else
        FPlan.Add('compiler_config', Store.Root + PathDelim + 'fpc-units.cfg');
      DoInstall(E, Build, O);
      Result := FPlan;
    except
      FPlan.Free;
      raise;
    end;
  finally
    FPlan := nil;
    OnLog := SavedLog;
    OnLogKind := SavedKind;
  end;
end;

function TBroker.Report(Newest: integer; DryRun: boolean): integer;
begin
  Result := SendResults(Store.Fetcher, Newest, DryRun, @Log);
end;

function TBroker.InstalledJSON(Build: TBuild): TJSONArray;
var
  Known: TObjectList;
  I, J: integer;
  Files: TStringList;
  S: string;
  D: TJSONData;
  O, U, Row: TJSONObject;
  Users: TJSONArray;
  Packages, Marks: TJSONArray;
begin
  Result := TJSONArray.Create;
  try
    if Build <> nil then
    begin
      Known := Build.Inventory(Store.Root);
      try
        for I := 0 to Known.Count - 1 do Result.Add(TKnownPackage(Known[I]).ToJSON);
      finally
        Known.Free;
      end;
    end
    else
    begin
      Files := Store.Manifests;
      try
        for S in Files do
        begin
          D := ReadJSON(S);
          try
            O := TJSONObject(D);
            Users := O.Arrays['users'];
            for I := 0 to Users.Count - 1 do
            begin
              U := Users.Objects[I];
              if U.Get('id', '') <> 'fpc' then Continue;
              Row := TJSONObject.Create(['name', U.Get('package', ''), 'file', ExtractFileDir(S) + PathDelim + NativePath(U.Get('file', '')),
                'site', O.Get('site', ''), 'key', O.Get('key', ''), 'tag', O.Get('tag', ''), 'commit', O.Get('commit', ''), 'managed', True, 'installed_ide', False]);
              Packages := O.Objects['latest'].Arrays['packages'];
              for J := 0 to Packages.Count - 1 do
                if SameText(Packages.Objects[J].Get('name', ''), U.Get('package', '')) then
                  Row.Add('version', Packages.Objects[J].Get('version', ''));
              Result.Add(Row);
            end;
          finally
            D.Free;
          end;
        end;
      finally
        Files.Free;
      end;
    end;
    // A managed package also says where it came from and whether it is held, withdrawn or removed.
    Marks := Managed(Build);
    try
      for I := 0 to Result.Count - 1 do
      begin
        Row := Result.Objects[I];
        if not Row.Get('managed', False) then Continue;
        for J := 0 to Marks.Count - 1 do
          if SamePath(Marks.Objects[J].Get('file', ''), Row.Get('file', '')) then
            for S in ['site', 'key', 'tag', 'commit', 'entry', 'unlisted', 'held', 'withdrawn', 'withdrawn_note', 'removed', 'rollback_tag'] do
              if (Row.Find(S) = nil) and (Marks.Objects[J].Find(S) <> nil) then Row.Add(S, Marks.Objects[J].Find(S).Clone);
      end;
    finally
      Marks.Free;
    end;
  except
    Result.Free;
    raise;
  end;
end;

function TBroker.Managed(Build: TBuild): TJSONArray;
var
  Files: TStringList;
  S, ID, Version, Filename, Note, Since: string;
  D: TJSONData;
  O, U, Row: TJSONObject;
  Users, Packages: TJSONArray;
  I, J: integer;
  Kept: TStringList;
begin
  if Build = nil then ID := 'fpc'
  else
    ID := Build.Identity;
  Result := TJSONArray.Create;
  Kept := TStringList.Create;
  Files := Store.Manifests;
  try
    try
      for S in Files do
      begin
        D := ReadJSON(S);
        try
          O := TJSONObject(D);
          Users := O.Arrays['users'];
          Packages := O.Objects['latest'].Arrays['packages'];
          for I := 0 to Users.Count - 1 do
          begin
            U := Users.Objects[I];
            if U.Get('id', '') <> ID then Continue;
            Version := '';
            for J := 0 to Packages.Count - 1 do
              if SameText(Packages.Objects[J].Get('name', ''), U.Get('package', '')) then Version := Packages.Objects[J].Get('version', '');
            // A package at the top of its archive is recorded as "/name.lpk".
            Filename := U.Get('file', '');
            while (Filename <> '') and (Filename[1] = '/') do Delete(Filename, 1, 1);
            Row := TJSONObject.Create(['name', U.Get('package', ''), 'version', Version, 'entry', O.Get('name', ''), 'site',
              O.Get('site', ''), 'key', O.Get('key', ''), 'tag', O.Get('tag', ''), 'commit', O.Get('commit', ''), 'folder', ExtractFileDir(S),
              'file', ExtractFileDir(S) + PathDelim + NativePath(Filename), 'manifest', S]);
            Result.Add(Row);
            // What the window and scripts need to mark a row.
            Row.Add('unlisted', O.Get('site', '') = UnlistedSite);
            Row.Add('held', IsHeld(O.Get('site', ''), O.Get('key', '')));
            Row.Add('withdrawn', Catalog.IsWithdrawn(O.Get('site', ''), O.Get('key', ''), O.Get('commit', ''), Note, Since));
            Row.Add('withdrawn_note', Note);
            Row.Add('removed', Catalog.IsRemoved(O.Get('site', ''), O.Get('key', '')));
          end;
          // A release an update replaced, kept for this build's rollback.
          if O.Find('previous') <> nil then
            for I := 0 to O.Arrays['previous'].Count - 1 do
              if O.Arrays['previous'].Objects[I].Get('id', '') = ID then
                Kept.Values[O.Get('site', '') + '|' + O.Get('key', '')] := O.Get('tag', '') + ' ' + Copy(O.Get('commit', ''), 1, 12);
        finally
          D.Free;
        end;
      end;
      for I := 0 to Result.Count - 1 do
      begin
        Row := Result.Objects[I];
        Row.Add('rollback_tag', Trim(Kept.Values[Row.Get('site', '') + '|' + Row.Get('key', '')]));
      end;
    except
      Result.Free;
      raise;
    end;
  finally
    Kept.Free;
    Files.Free;
  end;
end;

function TBroker.Outdated: TJSONArray;
var
  Files: TStringList;
  S: string;
  D: TJSONData;
  O: TJSONObject;
  E: TCatalogEntry;
  I: integer;
  Newer: boolean;
  Note, Since: string;
begin
  Result := TJSONArray.Create;
  Files := Store.Manifests;
  try
    try
      for S in Files do
      begin
        D := ReadJSON(S);
        try
          O := TJSONObject(D);
          if O.Arrays['users'].Count = 0 then Continue;
          for I := 0 to Catalog.Entries.Count - 1 do
          begin
            E := TCatalogEntry(Catalog.Entries[I]);
            if (E.Site <> O.Get('site', '')) or (E.Key <> O.Get('key', '')) or (E.Commit = O.Get('commit', '')) then Continue;
            Newer := NewerEntry(E, O);
            if Newer then Result.Add(TJSONObject.Create(['name', E.Name, 'site', E.Site, 'key', E.Key, 'installed_tag', O.Get('tag', ''),
                'latest_tag', E.Tag, 'manifest', S, 'held', IsHeld(E.Site, E.Key), 'installed_commit', O.Get('commit', ''), 'latest_commit',
                E.Commit, 'installed_withdrawn', Catalog.IsWithdrawn(E.Site, E.Key, O.Get('commit', ''), Note, Since), 'installed_withdrawn_note', Note]));
          end;
        finally
          D.Free;
        end;
      end;
    except
      Result.Free;
      raise;
    end;
  finally
    Files.Free;
  end;
end;

function TBroker.KnownBuildsWithManifests: TObjectList;
var
  Files: TStringList;
  S: string;
  D: TJSONData;
  O, U: TJSONObject;
  Users: TJSONArray;
  I, J: integer;
  Found: boolean;
  B: TBuild;
begin
  Result := DiscoverBuilds;
  Files := Store.Manifests;
  try
    try
      for S in Files do
      begin
        D := ReadJSON(S);
        try
          O := TJSONObject(D);
          Users := O.Arrays['users'];
          for I := 0 to Users.Count - 1 do
          begin
            U := Users.Objects[I];
            if U.Get('id', '') = 'fpc' then Continue;
            Found := False;
            for J := 0 to Result.Count - 1 do if TBuild(Result[J]).Identity = U.Get('id', '') then Found := True;
            if not Found then
            begin
              B := TBuild.Create;
              Result.Add(B);
              B.Directory := U.Get('directory', '');
              B.Config := U.Get('config', '');
            end;
          end;
        finally
          D.Free;
        end;
      end;
    except
      Result.Free;
      raise;
    end;
  finally
    Files.Free;
  end;
end;

procedure TBroker.RetireUse(const ManifestFile, UserID, PackageName: string; DryRun: boolean);
var
  D: TJSONData;
  O, U: TJSONObject;
  Users: TJSONArray;
  I: integer;
  Builds: TObjectList;
  Folder: string;
begin
  D := ReadJSON(ManifestFile);
  try
    O := TJSONObject(D);
    Users := O.Arrays['users'];
    for I := Users.Count - 1 downto 0 do
    begin
      U := Users.Objects[I];
      if (U.Get('id', '') = UserID) and ((PackageName = '') or SameText(U.Get('package', ''), PackageName)) then Users.Delete(I);
    end;
    Folder := ExtractFileDir(ManifestFile);
    if Users.Count = 0 then
    begin
      Builds := KnownBuildsWithManifests;
      try
        if Store.IsReferenced(Folder, Builds) then
        begin
          Log(Format(rsRetainFolder, [Folder]));
          Exit;
        end;
      finally
        Builds.Free;
      end;
      Log(Format(rsDeleteUnusedFolder, [Folder]));
      if not DryRun then
      begin
        DeleteTree(Folder);
        // The entry's own folder goes too once it holds no release.  RemoveDir leaves a folder that still has one.
        if not SamePath(ExtractFileDir(Folder), Store.Root) then RemoveDir(ExtractFileDir(Folder));
      end;
    end
    else
    begin
      Log(Format(rsSaveRemainingUsers, [ManifestFile]));
      if not DryRun then WriteJSON(ManifestFile, O);
    end;
  finally
    D.Free;
  end;
end;

procedure TBroker.DoRemove(const Name: string; Build: TBuild; FPCOnly, DryRun: boolean);
var
  Files: TStringList;
  S, ID: string;
  D: TJSONData;
  O, U: TJSONObject;
  Users: TJSONArray;
  I: integer;
  Match, Found, Linked, InIDE, Changed: boolean;
  Known: TObjectList;
  J: integer;
  Folder: string;
begin
  if Build <> nil then ID := Build.Identity
  else if FPCOnly then ID := 'fpc'
  else
    ID := '';
  Found := False;
  Retained.Clear;
  Files := Store.Manifests;
  try
    for S in Files do
    begin
      D := ReadJSON(S);
      try
        O := TJSONObject(D);
        Match := SameText(Name, O.Get('name', '')) or (Name = O.Get('key', '')) or (Name = O.Get('site', '') + '|' + O.Get('key', ''));
        Users := O.Arrays['users'];
        for I := 0 to Users.Count - 1 do if SameText(Name, Users.Objects[I].Get('package', '')) then Match := True;
        if not Match then Continue;
        // A release kept for a rollback goes with the entry: for this build, or for all when none is named.
        if O.Find('previous') <> nil then
        begin
          Changed := False;
          for I := O.Arrays['previous'].Count - 1 downto 0 do
            if (ID = '') or (O.Arrays['previous'].Objects[I].Get('id', '') = ID) then
            begin
              O.Arrays['previous'].Delete(I);
              Changed := True;
            end;
          if Changed then
          begin
            Found := True;
            if not DryRun then WriteJSON(S, O);
          end;
        end;
        if Users.Count = 0 then
        begin
          if (O.Find('previous') <> nil) and (O.Arrays['previous'].Count > 0) then Continue;
          Found := True;
          RetireUse(S, '', '', DryRun);
          Continue;
        end;
        for I := Users.Count - 1 downto 0 do
        begin
          U := Users.Objects[I];
          if (ID <> '') and (U.Get('id', '') <> ID) then Continue;
          Found := True;
          Linked := False;
          InIDE := False;
          Folder := ExtractFileDir(S);
          if U.Get('id', '') <> 'fpc' then
          begin
            with TBuild.Create do
            begin
              Directory := U.Get('directory', '');
              Config := U.Get('config', '');
              try
                Known := Inventory(Store.Root);
                try
                  for J := 0 to Known.Count - 1 do
                  begin
                    // This package's own link: another package of the release may still be linked while this one is not.
                    // Whether the files may go is decided apart, by every link into the folder (RetireUse).
                    if TKnownPackage(Known[J]).Linked and SameText(TKnownPackage(Known[J]).Name, U.Get('package', '')) and
                      PathInside(Folder, TKnownPackage(Known[J]).Filename) then Linked := True;
                    if TKnownPackage(Known[J]).Installed and SameText(TKnownPackage(Known[J]).Name, U.Get('package', '')) then InIDE := True;
                  end;
                finally
                  Known.Free;
                end;
              finally
                Free;
              end;
            end;
          end;
          if InIDE then
          begin
            Retained.Values[U.Get('package', '')] := 'ide';
            if Hints then LogAs(lkWarning, Format(rsKeptInIDERunRemove, [U.Get('package', ''), U.Get('package', ''), 'remove']))
            else
              LogAs(lkWarning, Format(rsKeptInIDEPressRemove, [U.Get('package', ''), U.Get('package', '')]));
            Continue;
          end;
          if Linked then
          begin
            Retained.Values[U.Get('package', '')] := 'link';
            if Hints then LogAs(lkWarning, Format(rsKeptLinkedRunRemove, [U.Get('package', ''), U.Get('package', ''), 'remove']))
            else
              LogAs(lkWarning, Format(rsKeptLinkedPressRemove, [U.Get('package', ''), U.Get('package', '')]));
            Continue;
          end;
          RetireUse(S, U.Get('id', ''), U.Get('package', ''), DryRun);
          if not FileExists(S) then Break;
        end;
      finally
        D.Free;
      end;
    end;
    if not Found then raise EPkgError.CreateFmt(rsNoMatchingInstallation, [Name]);
    Log(Format(rsRegenerateFromRemaining, [Store.Root + PathDelim + 'fpc-units.cfg']));
    if not DryRun then Store.WriteCompilerConfig;
  finally
    Files.Free;
  end;
end;

procedure TBroker.DoUpdate(const Name: string; const Options: TInstallOptions);
var
  Rows: TJSONArray;
  Row, O, U: TJSONObject;
  D: TJSONData;
  Users: TJSONArray;
  I, J: integer;
  E: TCatalogEntry;
  B: TBuild;
  S: string;
  Matched: boolean;
  UpdatedIDs, InUse: TStringList;
  K: integer;
begin
  Rows := Outdated;
  Matched := False;
  try
    for I := 0 to Rows.Count - 1 do
    begin
      Row := Rows.Objects[I];
      if (Name <> '') and not SameText(Name, Row.Get('name', '')) and (Name <> Row.Get('key', '')) and (Name <> Row.Get('site', '') + '|' + Row.Get('key', '')) then Continue;
      if Row.Get('held', False) then
      begin
        Log(Format(rsHeldStaysAt, [Row.Get('name', ''), Row.Get('installed_tag', '')]) + Hint(' ' + Format(rsReleaseItWith, [CommandName + ' unhold ' + Row.Get('name', '')])));
        Continue;
      end;
      Matched := True;
      E := Catalog.FindEntry(Row.Get('site', '') + '|' + Row.Get('key', ''));
      S := Row.Get('manifest', '');
      D := ReadJSON(S);
      try
        O := TJSONObject(D);
        Users := O.Arrays['users'];
        UpdatedIDs := TStringList.Create;
        try
          for J := 0 to Users.Count - 1 do
          begin
            U := Users.Objects[J];
            if UpdatedIDs.IndexOf(U.Get('id', '')) >= 0 then Continue;
            UpdatedIDs.Add(U.Get('id', ''));
            B := nil;
            if U.Get('id', '') <> 'fpc' then B := ManualBuild(U.Get('directory', ''), U.Get('config', ''));
            // Only the packages this build uses are linked again, not all the entry holds.
            InUse := TStringList.Create;
            try
              for K := 0 to Users.Count - 1 do
                if Users.Objects[K].Get('id', '') = U.Get('id', '') then InUse.Add(Users.Objects[K].Get('package', ''));
              // The way back is written down before anything changes, and stays when the update fails after a link.
              MarkPending(S, U.Get('id', ''), E.Commit, Options.DryRun);
              try
                DoInstall(E, B, Options, InUse);
              except
                if not Options.DryRun then
                  if Store.UsedBy(E, U.Get('id', '')) then SetAside(S, U.Get('id', ''), E.Commit, False)
                  else
                    DropPending(S, U.Get('id', ''));
                raise;
              end;
            finally
              InUse.Free;
              B.Free;
            end;
            // The replaced release stays on disk for a rollback until clean.
            SetAside(S, U.Get('id', ''), E.Commit, Options.DryRun);
          end;
        finally
          UpdatedIDs.Free;
        end;
      finally
        D.Free;
      end;
    end;
    if not Matched then Log(rsNoNewerReleases);
    if Matched then
    begin
      Log(Format(rsRegenerateAfterRetiring, [Store.Root + PathDelim + 'fpc-units.cfg']));
      if not Options.DryRun then Store.WriteCompilerConfig;
    end;
  finally
    Rows.Free;
  end;
end;

function TBroker.Audit: TJSONArray;
var
  Files: TStringList;
  S, Note, Since, Name: string;
  D: TJSONData;
  O: TJSONObject;
begin
  Result := TJSONArray.Create;
  Files := Store.Manifests;
  try
    try
      for S in Files do
      begin
        D := ReadJSON(S);
        try
          O := TJSONObject(D);
          // Only what a build or the compiler uses counts as installed.
          if (O.Arrays['users'].Count = 0) or (O.Get('site', '') = UnlistedSite) then Continue;
          Name := O.Get('name', '');
          if Catalog.IsWithdrawn(O.Get('site', ''), O.Get('key', ''), O.Get('commit', ''), Note, Since) then
            Result.Add(TJSONObject.Create(['kind', 'withdrawn', 'name', Name, 'site', O.Get('site', ''), 'key', O.Get('key', ''), 'tag',
              O.Get('tag', ''), 'commit', O.Get('commit', ''), 'note', Note, 'when', Since, 'folder', ExtractFileDir(S), 'manifest', S,
              'advice', Format(rsWithdrawnAdvice, [CommandName + ' update ' + Name, CommandName + ' versions ' + Name, CommandName + ' remove ' + Name])]));
          if Catalog.IsRemoved(O.Get('site', ''), O.Get('key', '')) then
            Result.Add(TJSONObject.Create(['kind', 'removed', 'name', Name, 'site', O.Get('site', ''), 'key', O.Get('key', ''), 'tag',
              O.Get('tag', ''), 'commit', O.Get('commit', ''), 'note', '', 'when', '', 'folder', ExtractFileDir(S), 'manifest', S, 'advice',
              Format(rsRemovedAdvice, [CommandName + ' remove ' + Name])]));
        finally
          D.Free;
        end;
      end;
    except
      Result.Free;
      raise;
    end;
  finally
    Files.Free;
  end;
end;

procedure TBroker.WarnAudit;
var
  Items: TJSONArray;
  I: integer;
  O: TJSONObject;
  Note: string;
begin
  Items := Audit;
  try
    for I := 0 to Items.Count - 1 do
    begin
      O := Items.Objects[I];
      if O.Get('kind', '') = 'withdrawn' then
      begin
        Note := O.Get('note', '');
        if Note = '' then Note := rsNoReasonGiven;
        LogAs(lkWarning, Format(rsWarningInstalledWithdrawn, [O.Get('name', ''), O.Get('tag', ''), WithStop(Note)]) + ' ' + O.Get('advice', ''));
      end
      else
        LogAs(lkWarning, Format(rsWarningInstalledNotOffered, [O.Get('name', '')]) + ' ' + O.Get('advice', ''));
    end;
  finally
    Items.Free;
  end;
end;

function TBroker.Versions(E: TCatalogEntry): TJSONArray;
var
  Answer: TJSONObject;
  List: TJSONArray;
  I: integer;
  Row: TJSONObject;
  Note, Since, Folder: string;
  X: TCatalogEntry;
begin
  Result := TJSONArray.Create;
  Answer := FetchReleases(E, Store.Fetcher);
  try
    try
      List := Answer.Arrays['releases'];
      for I := 0 to List.Count - 1 do
      begin
        Row := TJSONObject(List.Objects[I].Clone);
        Result.Add(Row);
        // The index can name a withdrawn release that the route does not mark.
        if Catalog.IsWithdrawn(E.Site, E.Key, Row.Get('commit', ''), Note, Since) and not Row.Get('withdrawn', False) then
        begin
          Row.Booleans['withdrawn'] := True;
          Row.Strings['withdrawn_note'] := Note;
        end;
        Row.Add('latest', Row.Get('commit', '') = LowerCase(E.Commit));
        Folder := '';
        if Length(Row.Get('commit', '')) >= 12 then
        begin
          X := TCatalogEntry.Create;
          try
            X.Name := E.Name;
            X.Folder := E.Folder;
            X.ID := E.ID;
            X.Commit := Row.Get('commit', '');
            Folder := Store.EntryFolder(X);
          finally
            X.Free;
          end;
        end;
        Row.Add('installed', (Folder <> '') and DirectoryExists(Folder));
        Row.Delete('packages');
      end;
    except
      Result.Free;
      raise;
    end;
  finally
    Answer.Free;
  end;
end;

function TBroker.FindRelease(E: TCatalogEntry; const Ref: string): TCatalogEntry;
var
  Answer: TJSONObject;
  List: TJSONArray;
  I, Found, Exact: integer;
  Row: TJSONObject;
  C: char;
  Hex: boolean;
begin
  if (Ref = '') or HasControls(Ref) then raise EUsage.Create(rsNameARelease);
  Hex := Length(Ref) >= 7;
  for C in Ref do if not (C in ['0'..'9', 'a'..'f', 'A'..'F']) then Hex := False;
  Answer := FetchReleases(E, Store.Fetcher);
  try
    List := Answer.Arrays['releases'];
    Found := -1;
    Exact := 0;
    // A tag comes first.  The start of a commit is tried when no tag fits.
    for I := 0 to List.Count - 1 do
      if List.Objects[I].Get('tag', '') = Ref then
      begin
        Found := I;
        Inc(Exact);
      end;
    if Exact = 0 then
      for I := 0 to List.Count - 1 do
        if Hex and (Pos(LowerCase(Ref), List.Objects[I].Get('commit', '')) = 1) then
        begin
          Found := I;
          Inc(Exact);
        end;
    if Exact = 0 then raise EPkgError.Create(Format(rsNoReleaseWithRef, [E.Name, Ref]) + Hint(' ' + Format(rsSeeCommand, [CommandName + ' versions ' + E.Name])));
    if Exact > 1 then raise EPkgError.CreateFmt(rsSeveralReleasesFit, [E.Name, Ref]);
    Row := List.Objects[Found];
    // A release the route marks as withdrawn is refused like one the index names.
    if Row.Get('withdrawn', False) then
      Catalog.Withdrawn.Add(TJSONObject.Create(['site', E.Site, 'key', E.Key, 'commit', Row.Get('commit', ''), 'tag', Row.Get('tag', ''),
        'note', Row.Get('withdrawn_note', ''), 'when', '']));
    Result := ReleaseEntry(E, Row);
    Result.Offered := Answer.Get('offered', E.Offered);
  finally
    Answer.Free;
  end;
end;

procedure TBroker.InstallRelease(E: TCatalogEntry; const Ref: string; Build: TBuild; const Options: TInstallOptions);
var
  X: TCatalogEntry;
begin
  X := FindRelease(E, Ref);
  try
    BeginMutation(Options.DryRun);
    try
      DoInstall(X, Build, Options);
    finally
      EndMutation(Options.DryRun);
    end;
    if not Options.DryRun then CountIfAllowed(X);
  finally
    X.Free;
  end;
end;

function TBroker.ReleasePlan(E: TCatalogEntry; const Ref: string; Build: TBuild; const Options: TInstallOptions): TJSONObject;
var
  X: TCatalogEntry;
begin
  X := FindRelease(E, Ref);
  try
    Result := InstallPlan(X, Build, Options);
  finally
    X.Free;
  end;
end;

procedure TBroker.InstallExact(Entries: TFPList; Build: TBuild; const Options: TInstallOptions);
var
  Known: TObjectList;
  Plan: TInstallPlan;
  I, J: integer;
  E, Current: TCatalogEntry;
begin
  BeginMutation(Options.DryRun);
  try
    Known := KnownFor(Build, Options);
    Plan := TInstallPlan.Create;
    try
      for I := 0 to Entries.Count - 1 do
      begin
        E := TCatalogEntry(Entries[I]);
        if E.Packages.Count = 0 then raise EPkgError.CreateFmt(rsNoPackageNamedFor, [E.Name]);
        // The file says what was reviewed when it was written; the catalog says what is reviewed now.
        Current := nil;
        for J := 0 to Catalog.Entries.Count - 1 do
          if TCatalogEntry(Catalog.Entries[J]).Identity = E.Identity then Current := TCatalogEntry(Catalog.Entries[J]);
        if E.Offered and ((Current = nil) or not Current.Offered) then
          Log(Format(rsNoteNoLongerReviewed, [E.Name, E.Identity]));
        E.Offered := (Current <> nil) and Current.Offered;
        Plan.Entries.Add(E);
        for J := 0 to E.Packages.Count - 1 do Plan.Packages.Add(E.Packages[J]);
      end;
      ReviewLinks(Plan, Build, Known, Options);
      ReviewSources(Plan, nil, Options);
      InstallPlanned(Plan, Build, Known, Options);
    finally
      Plan.Free;
      Known.Free;
    end;
  finally
    EndMutation(Options.DryRun);
  end;
  if not Options.DryRun then
    for I := 0 to Entries.Count - 1 do CountIfAllowed(TCatalogEntry(Entries[I]));
end;

procedure TBroker.InstallFrom(const Source, Name: string; Packages: TStrings; Build: TBuild; const Options: TInstallOptions);
var
  E: TCatalogEntry;
  Known: TObjectList;
  Plan: TInstallPlan;
  Chosen, Needs, Files: TStringList;
  I, J: integer;
  P: TCatalogPackage;
  S, All, ID: string;
  D: TJSONData;
  O: TJSONObject;
  Older: boolean;
begin
  Log(Format(rsNoCatalogChecked, [Source]));
  Log(rsNobodyReviewedIt);
  if Options.DryRun then
  begin
    Log(Format(rsFetchUnlistedPlan, [Store.Root]));
    Exit;
  end;
  if not Options.AllowUnlisted and (not Assigned(OnConfirmUnlisted) or not OnConfirmUnlisted(Source)) then
    raise EPkgError.CreateFmt(rsUnlistedNotAllowed, ['--allow-unlisted']);
  E := TCatalogEntry.Create;
  Chosen := TStringList.Create;
  Needs := TStringList.Create;
  Known := nil;
  Plan := nil;
  BeginMutation(False);
  try
    Known := KnownFor(Build, Options);
    Store.FetchUnlisted(Source, Name, E);
    if E.Packages.Count = 0 then raise EPkgError.Create(rsSourceHoldsNoPackage);
    All := '';
    for I := 0 to E.Packages.Count - 1 do
    begin
      if All <> '' then All := All + ', ';
      All := All + TCatalogPackage(E.Packages[I]).Name;
    end;
    if (Packages <> nil) and (Packages.Count > 0) then
    begin
      for S in Packages do
      begin
        J := -1;
        for I := 0 to E.Packages.Count - 1 do if SameText(TCatalogPackage(E.Packages[I]).Name, S) then J := I;
        if J < 0 then raise EPkgError.CreateFmt(rsSourceHoldsNoPackageNamed, [S, All]);
        Chosen.Add(TCatalogPackage(E.Packages[J]).Name);
      end;
    end
    else if E.Packages.Count = 1 then Chosen.Add(TCatalogPackage(E.Packages[0]).Name)
    else
    begin
      for I := 0 to E.Packages.Count - 1 do Chosen.Add(TCatalogPackage(E.Packages[I]).Name);
      if not Assigned(OnChoosePackages) or not OnChoosePackages(Chosen) or (Chosen.Count = 0) then
        raise EPkgError.CreateFmt(rsSourceHoldsSeveral, [All, '--package']);
    end;
    Plan := TInstallPlan.Create;
    Plan.Entries.Add(E);
    for I := 0 to E.Packages.Count - 1 do
    begin
      P := TCatalogPackage(E.Packages[I]);
      if Chosen.IndexOf(P.Name) < 0 then Continue;
      Plan.Packages.Add(P);
      // What it requires is not fetched: no catalog says where that comes from.
      Needs.Clear;
      LPKRequires(PackageFile(P), Needs);
      for S in Needs do
        if not Present(Known, S, '', Build = nil) then Log(Format(rsNoteRequiresMissing, [P.Name, S]));
    end;
    ReviewLinks(Plan, Build, Known, Options);
    InstallPlanned(Plan, Build, Known, Options);
    // The same source brought in before with other content: that release steps aside, as in an update.
    if Build = nil then ID := 'fpc'
    else
      ID := Build.Identity;
    Files := Store.Manifests;
    try
      for S in Files do
      begin
        D := ReadJSON(S);
        try
          O := TJSONObject(D);
          Older := (O.Get('site', '') = UnlistedSite) and (O.Get('key', '') = E.Key) and (O.Get('commit', '') <> E.Commit);
          if Older then
          begin
            Older := False;
            for I := 0 to O.Arrays['users'].Count - 1 do if O.Arrays['users'].Objects[I].Get('id', '') = ID then Older := True;
          end;
        finally
          D.Free;
        end;
        if Older then SetAside(S, ID, E.Commit, False);
      end;
    finally
      Files.Free;
    end;
    if Build = nil then Store.WriteCompilerConfig;
  finally
    EndMutation(False);
    Plan.Free;
    Known.Free;
    Needs.Free;
    Chosen.Free;
    E.Free;
  end;
end;

function TBroker.HoldsFile: string;
begin
  Result := Store.Root + PathDelim + 'holds.json';
end;

function TBroker.Holds: TJSONArray;
var
  D: TJSONData;
begin
  if not FileExists(HoldsFile) then Exit(TJSONArray.Create);
  D := ReadJSON(HoldsFile);
  if not (D is TJSONArray) then
  begin
    D.Free;
    raise EPkgError.CreateFmt(rsInvalidHoldsFile, [HoldsFile]);
  end;
  Result := TJSONArray(D);
end;

function TBroker.IsHeld(const Site, Key: string): boolean;
var
  List: TJSONArray;
  I: integer;
begin
  Result := False;
  List := Holds;
  try
    for I := 0 to List.Count - 1 do
      if (List[I] is TJSONObject) and (List.Objects[I].Get('site', '') = Site) and (List.Objects[I].Get('key', '') = Key) then Result := True;
  finally
    List.Free;
  end;
end;

procedure TBroker.Hold(const Name: string; Held: boolean);
var
  Files: TStringList;
  S, Site, Key, Shown: string;
  D: TJSONData;
  O: TJSONObject;
  List: TJSONArray;
  I: integer;
  Found: boolean;
begin
  Found := False;
  Site := '';
  Key := '';
  Files := Store.Manifests;
  try
    for S in Files do
    begin
      D := ReadJSON(S);
      try
        O := TJSONObject(D);
        if (O.Arrays['users'].Count > 0) and (SameText(Name, O.Get('name', '')) or (Name = O.Get('key', '')) or (Name = O.Get('site', '') + '|' + O.Get('key', ''))) then
        begin
          if Found and ((Site <> O.Get('site', '')) or (Key <> O.Get('key', ''))) then
            raise EPkgError.CreateFmt(rsSeveralInstalledNamed, [Name, 'site|key']);
          Found := True;
          Site := O.Get('site', '');
          Key := O.Get('key', '');
          Shown := O.Get('name', '');
        end;
      finally
        D.Free;
      end;
    end;
  finally
    Files.Free;
  end;
  if not Found then raise EPkgError.CreateFmt(rsNoMatchingInstallation, [Name]);
  LockState;
  try
    List := Holds;
    try
      for I := List.Count - 1 downto 0 do
        if (List[I] is TJSONObject) and (List.Objects[I].Get('site', '') = Site) and (List.Objects[I].Get('key', '') = Key) then List.Delete(I);
      if Held then List.Add(TJSONObject.Create(['site', Site, 'key', Key, 'name', Shown]));
      WriteJSON(HoldsFile, List);
    finally
      List.Free;
    end;
  finally
    UnlockState;
  end;
  if Held then Log(Format(rsIsHeld, [Shown, 'update', 'outdated']))
  else
    Log(Format(rsNoLongerHeld, [Shown]));
end;

{ Moves a build's use of a release aside when an update replaces it, so a
  rollback can find it.  One earlier release is kept per build: a use set
  aside before that is dropped. }
procedure TBroker.SetAside(const ManifestFile, UserID, NewCommit: string; DryRun: boolean);
var
  Files: TStringList;
  S: string;
  D, Other: TJSONData;
  O, U: TJSONObject;
  Users, Previous: TJSONArray;
  I: integer;
  Changed: boolean;
begin
  D := ReadJSON(ManifestFile);
  try
    O := TJSONObject(D);
    Users := O.Arrays['users'];
    if O.Find('previous') = nil then O.Add('previous', TJSONArray.Create);
    Previous := O.Arrays['previous'];
    for I := Previous.Count - 1 downto 0 do if Previous.Objects[I].Get('id', '') = UserID then Previous.Delete(I);
    for I := Users.Count - 1 downto 0 do
    begin
      U := Users.Objects[I];
      if U.Get('id', '') <> UserID then Continue;
      U := TJSONObject(Users.Extract(I));
      if U.Find('replaced_by') <> nil then U.Delete('replaced_by');
      U.Add('replaced_by', NewCommit);
      Previous.Add(U);
    end;
    Log(Format(rsKeepForRollback, [ExtractFileDir(ManifestFile)]));
    if DryRun then Exit;
    WriteJSON(ManifestFile, O);
    // An older release kept for this build's rollback is no longer needed for it.
    Files := Store.Manifests;
    try
      for S in Files do
      begin
        if SamePath(S, ManifestFile) then Continue;
        Other := ReadJSON(S);
        try
          if (TJSONObject(Other).Get('site', '') <> O.Get('site', '')) or (TJSONObject(Other).Get('key', '') <> O.Get('key', '')) or
            (TJSONObject(Other).Find('previous') = nil) then Continue;
          Previous := TJSONObject(Other).Arrays['previous'];
          Changed := False;
          for I := Previous.Count - 1 downto 0 do
            if Previous.Objects[I].Get('id', '') = UserID then
            begin
              Previous.Delete(I);
              Changed := True;
            end;
          if Changed then WriteJSON(S, Other);
        finally
          Other.Free;
        end;
      end;
    finally
      Files.Free;
    end;
  finally
    D.Free;
  end;
end;

{ Before an update: the uses of UserID are copied to the release's kept
  list, marked pending, while they stay in use.  A rollback finds them
  there even when the update stops halfway or the program is ended. }
procedure TBroker.MarkPending(const ManifestFile, UserID, NewCommit: string; DryRun: boolean);
var
  D: TJSONData;
  O, U: TJSONObject;
  Users, Previous: TJSONArray;
  I: integer;
begin
  if DryRun then Exit;
  D := ReadJSON(ManifestFile);
  try
    O := TJSONObject(D);
    Users := O.Arrays['users'];
    if O.Find('previous') = nil then O.Add('previous', TJSONArray.Create);
    Previous := O.Arrays['previous'];
    for I := Previous.Count - 1 downto 0 do if Previous.Objects[I].Get('id', '') = UserID then Previous.Delete(I);
    for I := 0 to Users.Count - 1 do
      if Users.Objects[I].Get('id', '') = UserID then
      begin
        U := TJSONObject(Users.Objects[I].Clone);
        if U.Find('replaced_by') <> nil then U.Delete('replaced_by');
        U.Add('replaced_by', NewCommit);
        U.Add('pending', True);
        Previous.Add(U);
      end;
    WriteJSON(ManifestFile, O);
  finally
    D.Free;
  end;
end;

{ An update that failed before anything was linked: the release stays in
  use as it was, and the pending way back goes. }
procedure TBroker.DropPending(const ManifestFile, UserID: string);
var
  D: TJSONData;
  O: TJSONObject;
  I: integer;
begin
  if not FileExists(ManifestFile) then Exit;
  D := ReadJSON(ManifestFile);
  try
    O := TJSONObject(D);
    if O.Find('previous') = nil then Exit;
    for I := O.Arrays['previous'].Count - 1 downto 0 do
      if (O.Arrays['previous'].Objects[I].Get('id', '') = UserID) and O.Arrays['previous'].Objects[I].Get('pending', False) then O.Arrays['previous'].Delete(I);
    WriteJSON(ManifestFile, O);
  finally
    D.Free;
  end;
end;

procedure TBroker.Rollback(const Name: string; Build: TBuild; FPCOnly, DryRun: boolean);

{ Commits match when one starts with the other. }
  function SameCommit(const A, B: string): boolean;
  begin
    Result := (A <> '') and (B <> '') and ((Pos(LowerCase(A), LowerCase(B)) = 1) or (Pos(LowerCase(B), LowerCase(A)) = 1));
  end;

var
  Files, InUse, Kept, Commits: TStringList;
  S, ID, OldFile, NowFile, OldCommit, Filename: string;
  D, Current: TJSONData;
  O, U: TJSONObject;
  Previous, Users: TJSONArray;
  I, J: integer;
  Have: boolean;
begin
  if Build <> nil then ID := Build.Identity
  else if FPCOnly then ID := 'fpc'
  else
    raise EUsage.CreateFmt(rsChooseBuildOrFpc, ['--fpc']);
  BeginMutation(DryRun);
  InUse := TStringList.Create;
  try
    OldFile := '';
    NowFile := '';
    Kept := TStringList.Create;
    Commits := TStringList.Create;
    Files := Store.Manifests;
    try
      for S in Files do
      begin
        D := ReadJSON(S);
        try
          O := TJSONObject(D);
          if not (SameText(Name, O.Get('name', '')) or (Name = O.Get('key', '')) or (Name = O.Get('site', '') + '|' + O.Get('key', ''))) then Continue;
          Commits.Values[S] := O.Get('commit', '');
          // Each kept release with the release that replaced it, and whether that update was still going on.
          if O.Find('previous') <> nil then
            for I := 0 to O.Arrays['previous'].Count - 1 do
              if O.Arrays['previous'].Objects[I].Get('id', '') = ID then
                Kept.Values[S] := BoolToStr(O.Arrays['previous'].Objects[I].Get('pending', False), 'pending', 'kept') + ' ' +
                  O.Arrays['previous'].Objects[I].Get('replaced_by', '');
          for I := 0 to O.Arrays['users'].Count - 1 do if (O.Arrays['users'].Objects[I].Get('id', '') = ID) and (InUse.IndexOf(S) < 0) then InUse.Add(S);
        finally
          D.Free;
        end;
      end;
      if Kept.Count = 0 then raise EPkgError.CreateFmt(rsNoEarlierReleaseKept, [Name]);
      // The release in use now is the one not being replaced: an update that
      // stopped halfway leaves the release it replaced in use as well.
      for S in InUse do if Kept.IndexOfName(S) < 0 then NowFile := S;
      // The way back is the release that the one in use replaced.
      if NowFile <> '' then
        for I := 0 to Kept.Count - 1 do
          if SameCommit(Copy(Kept.ValueFromIndex[I], Pos(' ', Kept.ValueFromIndex[I]) + 1, MaxInt), Commits.Values[NowFile]) then OldFile := Kept.Names[I];
      if OldFile = '' then
        for I := 0 to Kept.Count - 1 do if Copy(Kept.ValueFromIndex[I], 1, 8) = 'pending ' then OldFile := Kept.Names[I];
      if OldFile = '' then OldFile := Kept.Names[Kept.Count - 1];
      if NowFile = '' then
        for S in InUse do if not SamePath(S, OldFile) then NowFile := S;
    finally
      Files.Free;
      Commits.Free;
      Kept.Free;
    end;
    if (Build <> nil) and not DryRun then AskBuild(Build);
    D := ReadJSON(OldFile);
    try
      O := TJSONObject(D);
      OldCommit := O.Get('commit', '');
      Previous := O.Arrays['previous'];
      Users := O.Arrays['users'];
      Log(Format(rsRollBack, [O.Get('name', ''), O.Get('tag', ''), Copy(OldCommit, 1, 12), ExtractFileDir(OldFile)]));
      for I := Previous.Count - 1 downto 0 do
      begin
        U := Previous.Objects[I];
        if U.Get('id', '') <> ID then Continue;
        Filename := U.Get('file', '');
        while (Filename <> '') and (Filename[1] = '/') do Delete(Filename, 1, 1);
        Filename := ExtractFileDir(OldFile) + PathDelim + NativePath(Filename);
        if not FileExists(Filename) then raise EPkgError.CreateFmt(rsPackageFileMissingFromKept, [Filename]);
        // The use is recorded before lazbuild can make the link, as in an
        // install.  The kept entry stays until every link is made, so a
        // failed rollback can be tried again.
        Have := False;
        for J := 0 to Users.Count - 1 do
          if (Users.Objects[J].Get('id', '') = ID) and SameText(Users.Objects[J].Get('package', ''), U.Get('package', '')) then Have := True;
        if not Have then
        begin
          U := TJSONObject(U.Clone);
          if U.Find('replaced_by') <> nil then U.Delete('replaced_by');
          if U.Find('pending') <> nil then U.Delete('pending');
          Users.Add(U);
          if not DryRun then WriteJSON(OldFile, O);
        end;
        if Build <> nil then LazCommand(Build, '--add-package-link', Filename, DryRun, '');
      end;
      // Every link is made: the kept entries are in use again.
      for I := Previous.Count - 1 downto 0 do if Previous.Objects[I].Get('id', '') = ID then Previous.Delete(I);
      if not DryRun then WriteJSON(OldFile, O);
    finally
      D.Free;
    end;
    // The release that was in use is kept in turn, so rollback can be taken back.
    if (NowFile <> '') and not SamePath(NowFile, OldFile) then
    begin
      Current := ReadJSON(NowFile);
      try
        O := TJSONObject(Current);
        if O.Find('previous') = nil then O.Add('previous', TJSONArray.Create);
        for I := O.Arrays['previous'].Count - 1 downto 0 do if O.Arrays['previous'].Objects[I].Get('id', '') = ID then O.Arrays['previous'].Delete(I);
        Users := O.Arrays['users'];
        for I := Users.Count - 1 downto 0 do
          if Users.Objects[I].Get('id', '') = ID then
          begin
            U := TJSONObject(Users.Extract(I));
            if U.Find('replaced_by') <> nil then U.Delete('replaced_by');
            U.Add('replaced_by', OldCommit);
            O.Arrays['previous'].Add(U);
          end;
        if not DryRun then WriteJSON(NowFile, O);
      finally
        Current.Free;
      end;
    end;
    if Build = nil then
    begin
      Log(Format(rsRegenerate, [Store.Root + PathDelim + 'fpc-units.cfg']));
      if not DryRun then Store.WriteCompilerConfig;
    end
    else
      Log(rsLazarusKeepsNewerLink);
    if Hints then Log(Format(rsRunHoldToKeep, [CommandName + ' hold ' + Name, 'update']))
    else
      Log(rsHoldToKeepUpdateAll);
  finally
    InUse.Free;
    EndMutation(DryRun);
  end;
end;

function TBroker.Which(const AUnit: string): TJSONArray;
var
  Sites: TStringList;
  S: string;
  Rows: TJSONArray;
  I, Failed: integer;
  FirstSite, FirstError: string;
begin
  if (Trim(AUnit) = '') or HasControls(AUnit) then raise EUsage.Create(rsNameAUnit);
  Result := TJSONArray.Create;
  Sites := LoadSites;
  try
    try
      if Sites.Count = 0 then raise EPkgError.CreateFmt(rsNoSitesConfigured, [CommandName + ' site add <url>']);
      Failed := 0;
      FirstSite := '';
      FirstError := '';
      for S in Sites do
      try
        Rows := FetchUnits(S, Trim(AUnit), SiteWantsAll(S), Store.Fetcher);
        try
          for I := 0 to Rows.Count - 1 do Result.Add(Rows[I].Clone);
        finally
          Rows.Free;
        end;
      except
        on X: Exception do
        begin
          Inc(Failed);
          if FirstSite = '' then
          begin
            FirstSite := S;
            FirstError := X.Message;
          end;
          Log(Format(rsCouldNotAskSite, [S, X.Message]));
        end;
      end;
      if Failed = Sites.Count then raise EPkgError.CreateFmt(rsNoSiteCouldBeAsked, [FirstSite, FirstError]);
    except
      Result.Free;
      raise;
    end;
  finally
    Sites.Free;
  end;
end;

procedure TBroker.CountIfAllowed(E: TCatalogEntry);
var
  Mode: string;
  N: integer;
begin
  // Never for a package from outside a catalog, and never while only a plan is made.
  if (FPlan <> nil) or (E.Site = UnlistedSite) or (E.ID <= 0) then Exit;
  // A release that was in use here already is not a new install.
  N := FAdded.IndexOf(E.Identity + '|' + E.Commit);
  if N < 0 then Exit;
  FAdded.Delete(N);
  try
    Mode := CountMode;
    if Mode = 'off' then Exit;
    if Mode = 'ask' then
    begin
      // Nobody to ask: nothing is sent and the question stays open.
      if not Assigned(OnConfirmCount) then Exit;
      if OnConfirmCount() then SetCountMode('on')
      else
      begin
        SetCountMode('off');
        Exit;
      end;
    end;
    if CountInstall(E, Store.Fetcher) then Log(Format(rsCountedInstall, [E.Name, E.Site]))
    else
      Log(rsInstallNotCountedUnconfirmed);
  except
    // Counting never fails an install.
    on X: Exception do Log(Format(rsInstallNotCounted, [X.Message]));
  end;
end;

end.
