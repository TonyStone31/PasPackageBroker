{ PasPackageBroker
  Copyright (C) 2026 Tony Stone
  SPDX-License-Identifier: 0BSD (the text is in the file LICENSE) }

unit pcwWorker;

{$mode objfpc}{$H+}

{ The one thread that runs engine calls for the window.  Each job gets an
  engine of its own, so no engine object is shared with the main thread. }

interface

uses
  Classes, SysUtils, Contnrs, SyncObjs, fpjson, pcCommon, pcIndex, pcBuilds, pcReport, pcEngine, pcPortfolio, pcCare;

type
  TPcwJobKind = (jkRescan, jkAddBuild, jkAddIni, jkState, jkRefresh, jkInstall, jkUpdate, jkRemove, jkReport, jkReadme, jkPictures, jkPlan, jkVersions, jkInstallRelease,
    jkHold, jkRollback, jkWhich, jkPortfolioAdd, jkPortfolioCheck, jkPortfolioInstall, jkPortfolioSave, jkClean, jkDoctor, jkInstallFrom, jkCount, jkSendLog);

  TPcwJob = class
  public
    Kind: TPcwJobKind;
    // A catalog entry as site|key ('' for every outdated one), a build's name and folders.
    Entry, Name, Directory, Config: string;
    // For the window's own messages: what the step is about and where it goes.
    Title, Target: string;
    // A README is asked for by the entry's site, key and number.
    Site, Key: string;
    ID: int64;
    // Addresses of pictures to fetch: https ones, and those of Site when it is a private test address.
    Addresses: TStringList;
    Options: TInstallOptions;
    // The user picked this installation: its programs may be asked for their versions.
    Ask: boolean;
    // The selected installation, owned.  A compiler has no Directory.
    Build: TBuild;
    // Filled in by the worker.  The main thread may take the lists.
    Error: string;
    // Set when the error came from an antivirus that blocked or removed files.
    Antivirus: TAntivirusHit;
    // The HTTP status of a failed answer of a site, 0 for none.
    Status: integer;
    Declined: boolean;
    // An install left nothing to link: every package stayed as it was.
    NothingDone: boolean;
    // What was declined: 'commands', 'sources', 'packages', or 'provider'
    // when a required package needs the user's choice of project.
    DeclinedWhat: string;
    // That choice: package, entry and candidates, as the engine asked.  Owned.
    Question: TJSONObject;
    Notes: TStringList;
    // The text a job made: a portfolio.
    Text: string;
    Builds, Known: TObjectList;
    Installed, Outdated: TJSONArray;
    Unsent: integer;
    // Reports a send left unsent.
    Left: integer;
    // What an install would do, from the engine's dry run.  Owned.
    Plan: TJSONObject;
    // A release by tag or commit, a unit name, a project file, a source outside a catalog.
    Ref: string;
    // Hold or release, a dry run of clean.
    Flag: boolean;
    // The answer of a job that asks for data: versions, units, a check, clean, doctor.  Owned.
    Data: TJSONData;
    // What is installed that its site withdrew or no longer offers.  Owned.
    Audit: TJSONArray;
    Markdown, Address: string;
    // One stream per fetched picture, named by its address.  Owned.
    Pictures: TStringList;
    // Steps that only read: the window stays free for other work.
    function Light: boolean;
    constructor Create(AKind: TPcwJobKind);
    destructor Destroy; override;
  end;

  TPcwJobEvent = procedure(Job: TPcwJob) of object;

  TPcwWorker = class(TThread)
  private
    FLock: TCriticalSection;
    FJobs: TObjectList;
    FLines: TStringList;
    FWake: PRTLEvent;
    FCurrent: TPcwJob;
    FCommands: TJSONArray;
    FAllowed, FAskSources: boolean;
    FItem: TJSONObject;
    FNames: TStrings;
    FReadmes: TReadmes;
    procedure ReadReadme(Job: TPcwJob; Fetcher: TFetcher);
    procedure ReadPictures(Job: TPcwJob; Fetcher: TFetcher);
    procedure Log(Kind: TLogKind; const S: string);
    procedure Flush;
    procedure Deliver;
    procedure AskMain;
    procedure AskReplace;
    function ConfirmReplace(Item: TJSONObject): boolean;
    function Confirm(Commands: TJSONArray): boolean;
    function ConfirmSources(Items: TJSONArray): boolean;
    function ChoosePackages(Names: TStrings): boolean;
    function ChooseProvider(Item: TJSONObject; out Identity: string): boolean;
    procedure AskNames;
    function Take: TPcwJob;
    procedure Run(Job: TPcwJob);
  protected
    procedure Execute; override;
  public
    // All three are called on the main thread.
    OnLog: TLogKindEvent;
    OnDone: TPcwJobEvent;
    OnConfirmCommands: TConfirmCommands;
    OnConfirmSources: TConfirmSources;
    OnConfirmReplace: TConfirmReplace;
    OnChoosePackages: TChoosePackages;
    constructor Create;
    destructor Destroy; override;
    procedure Add(Job: TPcwJob);
    procedure Stop;
  end;

function CopyBuild(B: TBuild): TBuild;

implementation

function CopyBuild(B: TBuild): TBuild;
begin
  if B = nil then Exit(nil);
  Result := TBuild.Create;
  Result.ID := B.ID;
  Result.Name := B.Name;
  Result.Directory := B.Directory;
  Result.Config := B.Config;
  Result.Lazbuild := B.Lazbuild;
  Result.Version := B.Version;
  Result.Compiler := B.Compiler;
  Result.CompilerVersion := B.CompilerVersion;
  Result.Source := B.Source;
  Result.CompilerCPU := B.CompilerCPU;
  Result.CompilerOS := B.CompilerOS;
  Result.CompilerConfig := B.CompilerConfig;
  Result.Asked := B.Asked;
end;

constructor TPcwJob.Create(AKind: TPcwJobKind);
begin
  inherited Create;
  Kind := AKind;
  Notes := TStringList.Create;
  Addresses := TStringList.Create;
  Pictures := TStringList.Create;
  Pictures.OwnsObjects := True;
end;

destructor TPcwJob.Destroy;
begin
  Build.Free;
  Plan.Free;
  Question.Free;
  Data.Free;
  Audit.Free;
  Addresses.Free;
  Pictures.Free;
  Notes.Free;
  Builds.Free;
  Known.Free;
  Installed.Free;
  Outdated.Free;
  inherited Destroy;
end;

function TPcwJob.Light: boolean;
begin
  Result := Kind in [jkState, jkReadme, jkPictures, jkPlan, jkVersions, jkWhich, jkCount];
end;

constructor TPcwWorker.Create;
begin
  FLock := TCriticalSection.Create;
  FJobs := TObjectList.Create(False);
  FLines := TStringList.Create;
  FReadmes := TReadmes.Create;
  FWake := RTLEventCreate;
  inherited Create(False);
end;

destructor TPcwWorker.Destroy;
var
  I: integer;
begin
  inherited Destroy;
  for I := 0 to FJobs.Count - 1 do FJobs[I].Free;
  FJobs.Free;
  FReadmes.Free;
  FLines.Free;
  FLock.Free;
  RTLEventDestroy(FWake);
end;

procedure TPcwWorker.Add(Job: TPcwJob);
begin
  FLock.Acquire;
  try
    FJobs.Add(Job);
  finally
    FLock.Release;
  end;
  RTLEventSetEvent(FWake);
end;

procedure TPcwWorker.Stop;
begin
  Terminate;
  RTLEventSetEvent(FWake);
  WaitFor;
end;

function TPcwWorker.Take: TPcwJob;
begin
  Result := nil;
  FLock.Acquire;
  try
    if FJobs.Count > 0 then
    begin
      Result := TPcwJob(FJobs[0]);
      FJobs.Delete(0);
    end;
  finally
    FLock.Release;
  end;
end;

{ Lines are collected here and shown by the main thread in one go.  The
  kind of each line is stored in its object slot. }
procedure TPcwWorker.Log(Kind: TLogKind; const S: string);
begin
  FLock.Acquire;
  try
    FLines.AddObject(S, TObject(PtrInt(Ord(Kind))));
  finally
    FLock.Release;
  end;
  Queue(@Flush);
end;

procedure TPcwWorker.Flush;
var
  Lines: TStringList;
  I: integer;
begin
  Lines := TStringList.Create;
  try
    FLock.Acquire;
    try
      Lines.Assign(FLines);
      FLines.Clear;
    finally
      FLock.Release;
    end;
    if Assigned(OnLog) then
      for I := 0 to Lines.Count - 1 do OnLog(TLogKind(PtrInt(Lines.Objects[I])), Lines[I]);
  finally
    Lines.Free;
  end;
end;

procedure TPcwWorker.Deliver;
begin
  Flush;
  if Assigned(OnDone) then OnDone(FCurrent);
end;

procedure TPcwWorker.AskMain;
begin
  Flush;
  if FAskSources then FAllowed := Assigned(OnConfirmSources) and OnConfirmSources(FCommands)
  else
    FAllowed := Assigned(OnConfirmCommands) and OnConfirmCommands(FCommands);
end;

function TPcwWorker.Confirm(Commands: TJSONArray): boolean;
begin
  FCommands := Commands;
  FAskSources := False;
  Synchronize(@AskMain);
  Result := FAllowed;
  if not Result then
  begin
    FCurrent.Declined := True;
    FCurrent.DeclinedWhat := 'commands';
  end;
end;

function TPcwWorker.ConfirmSources(Items: TJSONArray): boolean;
begin
  FCommands := Items;
  FAskSources := True;
  Synchronize(@AskMain);
  Result := FAllowed;
  if not Result then
  begin
    FCurrent.Declined := True;
    FCurrent.DeclinedWhat := 'sources';
  end;
end;

procedure TPcwWorker.AskReplace;
begin
  Flush;
  FAllowed := Assigned(OnConfirmReplace) and OnConfirmReplace(FItem);
end;

{ The installation links this package from a folder of the user's own:
  the main thread asks whether the catalog's copy may take its place.  A
  no is not a failure: that package stays as it is. }
function TPcwWorker.ConfirmReplace(Item: TJSONObject): boolean;
begin
  FItem := Item;
  Synchronize(@AskReplace);
  Result := FAllowed;
end;

procedure TPcwWorker.AskNames;
begin
  Flush;
  FAllowed := Assigned(OnChoosePackages) and OnChoosePackages(FNames);
end;

{ A source from outside a catalog holds several package files: the main thread asks which. }
function TPcwWorker.ChoosePackages(Names: TStrings): boolean;
begin
  FNames := Names;
  Synchronize(@AskNames);
  Result := FAllowed;
  if not Result then
  begin
    FCurrent.Declined := True;
    FCurrent.DeclinedWhat := 'packages';
  end;
end;

{ Only projects the site has not reviewed carry a required package: the
  job stops here, before anything is fetched, and the window asks in the
  row of buttons which project to take.  The answer is kept for the
  installation and the job is started again. }
function TPcwWorker.ChooseProvider(Item: TJSONObject; out Identity: string): boolean;
begin
  Identity := '';
  FreeAndNil(FCurrent.Question);
  FCurrent.Question := TJSONObject(Item.Clone);
  FCurrent.Declined := True;
  FCurrent.DeclinedWhat := 'provider';
  Result := False;
end;

const
  PictureLimit = 8 * 1024 * 1024;

procedure TPcwWorker.ReadReadme(Job: TPcwJob; Fetcher: TFetcher);
var
  E: TCatalogEntry;
  R: TReadme;
begin
  E := TCatalogEntry.Create;
  try
    E.Site := Job.Site;
    E.Key := Job.Key;
    E.ID := Job.ID;
    R := FReadmes.Get(E, Fetcher);
    Job.Markdown := R.Markdown;
    Job.Address := R.URL;
  finally
    E.Free;
  end;
end;

{ A picture that cannot be read is left out.  The page shows its text. }
procedure TPcwWorker.ReadPictures(Job: TPcwJob; Fetcher: TFetcher);
var
  S, ETag: string;
  Data: TMemoryStream;
begin
  for S in Job.Addresses do
  begin
    if Terminated then Exit;
    // https, or the entry's own site when that is a private test address
    if (LowerCase(Copy(S, 1, 8)) <> 'https://') and not ((Job.Site <> '') and SiteIsPrivate(Job.Site) and (Copy(S, 1, Length(Job.Site) + 1) = Job.Site + '/')) then
      Continue;
    Data := TMemoryStream.Create;
    try
      if Fetcher.Fetch(S, '', Data, PictureLimit, ETag) = 200 then
      begin
        Job.Pictures.AddObject(S, Data);
        Data := nil;
      end;
    except
      on Exception do ;
    end;
    Data.Free;
  end;
end;

procedure TPcwWorker.Run(Job: TPcwJob);
var
  Fetcher: THTTPFetcher;
  Engine: TBroker;
  Target: TBuild;
  Left: integer;
begin
  Target := Job.Build;
  if (Target <> nil) and (Target.Directory = '') then Target := nil;
  Fetcher := THTTPFetcher.Create;
  try
    if Job.Kind in [jkReadme, jkPictures] then
    begin
      try
        if Job.Kind = jkReadme then ReadReadme(Job, Fetcher)
        else
          ReadPictures(Job, Fetcher);
      except
        on E: Exception do
        begin
          Job.Error := E.Message;
          if E is EPkgError then Job.Status := EPkgError(E).Status;
        end;
      end;
      Exit;
    end;
    Engine := TBroker.Create(DataRoot, Fetcher);
    try
      Engine.OnLogKind := @Log;
      Engine.PassOutput := True;
      Engine.Hints := False;
      Engine.OnConfirmCommands := @Confirm;
      Engine.OnConfirmSources := @ConfirmSources;
      Engine.OnConfirmReplace := @ConfirmReplace;
      Engine.OnChoosePackages := @ChoosePackages;
      Engine.OnChooseProvider := @ChooseProvider;
      try
        case Job.Kind of
          jkAddBuild: AddBuildByHand(Job.Directory, Job.Config, Job.Name);
          jkAddIni: Job.Name := AddFromFpcupdeluxe(Job.Directory, '');
          jkRefresh: Engine.Refresh(False);
          jkInstall:
          begin
            Engine.LoadCatalog;
            Engine.Install(Engine.Catalog.FindEntry(Job.Entry), Target, Job.Options);
          end;
          jkUpdate:
          begin
            Engine.LoadCatalog;
            Engine.Update(Job.Entry, Job.Options);
          end;
          jkPlan:
          begin
            Engine.LoadCatalog;
            Job.Plan := Engine.InstallPlan(Engine.Catalog.FindEntry(Job.Entry), Target, Job.Options);
          end;
          jkVersions:
          begin
            Engine.LoadCatalog;
            Job.Data := Engine.Versions(Engine.Catalog.FindEntry(Job.Entry));
          end;
          jkInstallRelease:
          begin
            Engine.LoadCatalog;
            Engine.InstallRelease(Engine.Catalog.FindEntry(Job.Entry), Job.Ref, Target, Job.Options);
          end;
          jkHold:
          begin
            Engine.LoadCatalog;
            Engine.Hold(Job.Entry, Job.Flag);
          end;
          jkRollback:
          begin
            Engine.LoadCatalog;
            Engine.Rollback(Job.Entry, Target, Target = nil, False);
          end;
          jkWhich: Job.Data := Engine.Which(Job.Ref);
          jkPortfolioAdd:
          begin
            Engine.LoadCatalog;
            if not FileExists(Job.Ref) then PortfolioInit(Job.Ref);
            PortfolioAdd(Engine, Job.Ref, Job.Entry, '', '');
          end;
          jkPortfolioCheck:
          begin
            Engine.LoadCatalog;
            Job.Data := PortfolioCheck(Engine, Job.Ref, Target);
          end;
          jkPortfolioInstall:
          begin
            Engine.LoadCatalog;
            PortfolioInstall(Engine, Job.Ref, Target, Job.Options);
          end;
          jkPortfolioSave:
          begin
            Engine.LoadCatalog;
            // Only read here.  The window shows it and writes the file when the user says so.
            Job.Text := PortfolioOfBuild(Engine, Target, Job.Notes);
          end;
          jkClean:
          begin
            Engine.LoadCatalog;
            Job.Data := Clean(Engine, Job.Flag, False);
          end;
          jkDoctor:
          begin
            Engine.LoadCatalog;
            Job.Data := Doctor(Engine);
          end;
          jkInstallFrom: Engine.InstallFrom(Job.Ref, '', nil, Target, Job.Options);
          jkCount:
          begin
            Engine.LoadCatalog;
            Engine.CountIfAllowed(Engine.Catalog.FindEntry(Job.Entry));
          end;
          jkRemove:
          begin
            try
              Engine.Remove(Job.Entry, Target, Target = nil, False);
            finally
              Job.Notes.Assign(Engine.Retained);
            end;
          end;
          jkReport:
          begin
            Left := Engine.Report(0, False);
            Job.Left := Left;
          end;
          // Ref is the site, Name the system, Title the note, Text the log.
          jkSendLog: Job.Error := SendLog(Fetcher, Job.Ref, Job.Name, Job.Title, Job.Text);
          else
            ;
        end;
      except
        on E: Exception do
        begin
          Job.Error := E.Message;
          if E is EPkgError then Job.Antivirus := EPkgError(E).Antivirus;
        end;
      end;
      Job.NothingDone := Engine.NothingDone;
    finally
      Engine.Free;
    end;
    // What the window shows afterwards is read with a fresh engine, also
    // after a failure.
    Engine := TBroker.Create(DataRoot, Fetcher);
    try
      try
        if Job.Kind in [jkRescan, jkAddBuild, jkAddIni] then Job.Builds := DiscoverBuilds;
        if (Job.Build <> nil) and not (Job.Kind in [jkPlan, jkVersions, jkWhich, jkCount, jkDoctor, jkSendLog, jkPortfolioCheck, jkPortfolioSave]) then
        begin
          if Job.Ask then AskBuild(Job.Build);
          Job.Known := Job.Build.Inventory(Engine.Store.Root);
          // The catalog first: the rows are marked from its withdrawn and removed lists.
          Engine.LoadCatalog;
          Job.Installed := Engine.Managed(Target);
          Job.Outdated := Engine.Outdated;
          Job.Audit := Engine.Audit;
        end;
        Job.Unsent := UnsentResults;
      except
        on E: Exception do if Job.Error = '' then Job.Error := E.Message;
      end;
    finally
      Engine.Free;
    end;
  finally
    Fetcher.Free;
  end;
end;

procedure TPcwWorker.Execute;
var
  Job: TPcwJob;
begin
  while not Terminated do
  begin
    RTLEventWaitFor(FWake);
    while not Terminated do
    begin
      Job := Take;
      if Job = nil then Break;
      FCurrent := Job;
      try
        Run(Job);
        Synchronize(@Deliver);
      finally
        FCurrent := nil;
        Job.Free;
      end;
    end;
  end;
end;

end.
