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
    // The caller already asked about the wanted entry itself.
    WantedAsked: boolean;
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

  TCompanion = class
  private
    FMutationDepth: integer;
    FPlan: TJSONObject;
    function PackageFile(P: TCatalogPackage): string;
    procedure Keep(P: TCatalogPackage; const Outcome, Output: string; Build: TBuild; const Options: TInstallOptions);
    procedure Step(Build: TBuild; P: TCatalogPackage; const Action, Filename, Good, Bad: string; const Options: TInstallOptions);
    function CollectCommands(Plan: TInstallPlan; Known: TObjectList; Strict: boolean; out Checked: boolean): TJSONArray;
    procedure ReviewCommands(Commands: TJSONArray; Checked: boolean; Build: TBuild; const Options: TInstallOptions);
    procedure ReviewSources(Plan: TInstallPlan; Wanted: TCatalogEntry; const Options: TInstallOptions);
    procedure BeginMutation(DryRun: boolean);
    procedure EndMutation(DryRun: boolean);
    procedure DoInstall(E: TCatalogEntry; Build: TBuild; const Options: TInstallOptions; Names: TStrings = nil);
    procedure DoUpdate(const Name: string; const Options: TInstallOptions);
    procedure DoRemove(const Name: string; Build: TBuild; FPCOnly, DryRun: boolean);
    procedure LazCommand(Build: TBuild; const Action, Filename: string; DryRun: boolean; const Widgetset: string);
    procedure RetireUse(const ManifestFile, UserID, PackageName: string; DryRun: boolean);
    function KnownBuildsWithManifests: TObjectList;
  public
    Catalog: TCatalog;
    Store: TPackageStore;
    Readmes: TReadmes;
    OnLog: TLogEvent;
    OnConfirmCommands: TConfirmCommands;
    OnConfirmSources: TConfirmSources;
    // Results kept by this object since it was created.
    NewResults: integer;
    constructor Create(const PackagesRoot: string; Fetcher: TFetcher);
    destructor Destroy; override;
    procedure Log(const S: string);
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

implementation

uses StrUtils, DateUtils, pcReport;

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

constructor TCompanion.Create(const PackagesRoot: string; Fetcher: TFetcher);
begin
  inherited Create;
  Catalog := TCatalog.Create;
  Store := TPackageStore.Create(PackagesRoot, Fetcher);
  Store.OnLog := @Log;
  Readmes := TReadmes.Create;
end;

destructor TCompanion.Destroy;
begin
  Readmes.Free;
  Store.Free;
  Catalog.Free;
  inherited Destroy;
end;

procedure TCompanion.Log(const S: string);
begin
  // Every line may hold text from a site, an archive or a program that ran.
  if Assigned(OnLog) then OnLog(Printable(S, True));
end;

function TCompanion.Readme(E: TCatalogEntry): TReadme;
begin
  Result := Readmes.Get(E, Store.Fetcher);
end;

procedure TCompanion.LoadCatalog;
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

procedure TCompanion.Refresh(DryRun: boolean);
var
  Sites: TStringList;
  S: string;
begin
  Sites := LoadSites;
  try
    if Sites.Count = 0 then raise EPkgError.Create('No sites configured. Use ' + CommandName + ' site add <url>.');
    for S in Sites do
    begin
      if SiteWantsAll(S) then Log('GET ' + S + '/catalog-index.json?scope=all with cached ETag')
      else
        Log('GET ' + S + '/catalog-index.json with cached ETag');
      if not DryRun then Catalog.Refresh(S, Store.Fetcher, SiteWantsAll(S));
    end;
  finally
    Sites.Free;
  end;
end;

procedure TCompanion.LazCommand(Build: TBuild; const Action, Filename: string; DryRun: boolean; const Widgetset: string);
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
    Log(CommandText(Build.Lazbuild, Args));
    if FPlan <> nil then
    begin
      Planned := TJSONArray.Create;
      Planned.Add(Build.Lazbuild);
      for S in Args do Planned.Add(S);
      FPlan.Arrays['commands'].Add(Planned);
    end;
    if not DryRun then
    begin
      Status := RunCommand(Build.Lazbuild, Args, Output);
      if Status <> 0 then
      begin
        Failure := ELazbuild.CreateFmt('lazbuild failed with exit code %d:%s%s', [Status, LineEnding, Output]);
        Failure.Output := Output;
        raise Failure;
      end;
    end;
  finally
    Args.Free;
  end;
end;

procedure TCompanion.BeginMutation(DryRun: boolean);
var
  LockDir: string;
begin
  if DryRun then Exit;
  if FMutationDepth > 0 then
  begin
    Inc(FMutationDepth);
    Exit;
  end;
  CheckNoLinks(Store.Root);
  if not ForceDirectories(Store.Root) then raise EPkgError.Create('Cannot create packages root');
  LockDir := Store.Root + PathDelim + '.' + StateName + '-lock';
  if not CreateDir(LockDir) then raise EPkgError.Create('Package operation lock exists: ' + LockDir + '. Remove it only after the other operation has stopped.');
  FMutationDepth := 1;
end;

procedure TCompanion.EndMutation(DryRun: boolean);
var
  LockDir: string;
begin
  if DryRun then Exit;
  Dec(FMutationDepth);
  if FMutationDepth > 0 then Exit;
  LockDir := Store.Root + PathDelim + '.' + StateName + '-lock';
  if not RemoveDir(LockDir) then Log('Could not remove operation lock: ' + LockDir);
end;

procedure TCompanion.Install(E: TCatalogEntry; Build: TBuild; const Options: TInstallOptions);
begin
  BeginMutation(Options.DryRun);
  try
    DoInstall(E, Build, Options);
  finally
    EndMutation(Options.DryRun);
  end;
end;

procedure TCompanion.Update(const Name: string; const Options: TInstallOptions);
begin
  BeginMutation(Options.DryRun);
  try
    DoUpdate(Name, Options);
  finally
    EndMutation(Options.DryRun);
  end;
end;

procedure TCompanion.Remove(const Name: string; Build: TBuild; FPCOnly, DryRun: boolean);
begin
  BeginMutation(DryRun);
  try
    DoRemove(Name, Build, FPCOnly, DryRun);
  finally
    EndMutation(DryRun);
  end;
end;

function TCompanion.PackageFile(P: TCatalogPackage): string;
begin
  Result := IncludeTrailingPathDelimiter(Store.EntryFolder(P.Entry));
  if P.Path <> '' then Result := Result + NativePath(P.Path) + PathDelim;
  Result := Result + P.Filename;
end;

procedure TCompanion.Keep(P: TCatalogPackage; const Outcome, Output: string; Build: TBuild; const Options: TInstallOptions);
begin
  if Options.DryRun then Exit;
  KeepResult(P.Entry, P.Name, Outcome, Output, Build, Options.Widgetset);
  Inc(NewResults);
end;

{ One lazbuild step whose outcome is kept for a later report. }
procedure TCompanion.Step(Build: TBuild; P: TCatalogPackage; const Action, Filename, Good, Bad: string; const Options: TInstallOptions);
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
  moves tools or outputs out of its folder. }
function TCompanion.CollectCommands(Plan: TInstallPlan; Known: TObjectList; Strict: boolean; out Checked: boolean): TJSONArray;
var
  Seen, Files, Found: TStringList;
  Complete: boolean;
  I: integer;
  Folder, S: string;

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
            if Strict then AddLPKReview(S, LPKName(S), Folder, Result)
            else
              AddLPKReview(S, LPKName(S), '', Result);
          end;
      end;
    except
      Result.Free;
      raise;
    end;
  finally
    Found.Free;
    Files.Free;
    Seen.Free;
  end;
  Checked := Complete;
end;

{ Shows what the package files ask for and stops before lazbuild can run
  any of it unless it was allowed. }
procedure TCompanion.ReviewCommands(Commands: TJSONArray; Checked: boolean; Build: TBuild; const Options: TInstallOptions);
var
  I, Needed: integer;
  O: TJSONObject;
begin
  if FPlan <> nil then
  begin
    FPlan.Add('build_commands', Commands.Clone);
    FPlan.Add('build_commands_checked', Checked);
  end;
  if not Checked then Log('Build commands inside package files are checked after the download.');
  Needed := 0;
  for I := 0 to Commands.Count - 1 do if Commands.Objects[I].Get('consent', False) then Inc(Needed);
  if Commands.Count = 0 then Exit;
  if Build = nil then
  begin
    if Needed > 0 then Log('The package files name ' + IntToStr(Needed) + ' build command(s). A compiler-only install never runs them.');
    Exit;
  end;
  for I := 0 to Commands.Count - 1 do
  begin
    O := Commands.Objects[I];
    if O.Get('kind', '') = 'command' then
      Log('Build command in ' + O.Get('package', '') + ', run ' + O.Get('when', '') + ' compiling (' + O.Get('file', '') + '): ' + O.Get('text', ''))
    else if O.Get('kind', '') = 'compiler' then
      Log('Compiler program named by ' + O.Get('package', '') + ', run in place of the compiler (' + O.Get('file', '') + '): ' + O.Get('text', ''))
    else if O.Get('kind', '') = 'conditionals' then
      Log('Build macros in ' + O.Get('package', '') + ', which can add compiler options (' + O.Get('file', '') + '): ' + O.Get('text', ''))
    else
      Log('Compiler options in ' + O.Get('package', '') + ' (' + O.Get('file', '') + '): ' + O.Get('text', ''));
  end;
  if Needed = 0 then Exit;
  if not (Options.Compile or Options.InstallIDE) then
  begin
    Log('Nothing is compiled now. Lazarus runs these commands when it compiles the package.');
    Exit;
  end;
  if Options.DryRun or Options.AllowCommands then Exit;
  if not Assigned(OnConfirmCommands) or not OnConfirmCommands(Commands) then
    raise EPkgError.Create('The build commands were not allowed, so nothing was linked or compiled. Allow them with --allow-commands.');
end;

{ Names the planned entries the site has not reviewed and those from
  another site than the wanted entry, and stops before anything is
  fetched unless they were allowed. }
procedure TCompanion.ReviewSources(Plan: TInstallPlan; Wanted: TCatalogEntry; const Options: TInstallOptions);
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
      if not E.Offered then Reason := 'not reviewed by its site';
      if E.Site <> Wanted.Site then
      begin
        if Reason <> '' then Reason := Reason + ', ';
        Reason := Reason + 'from another site';
      end;
      if Reason = '' then Continue;
      Items.Add(TJSONObject.Create(['name', E.Name, 'site', E.Site, 'key', E.Key, 'reason', Reason, 'dependency', E <> Wanted, 'asked',
        (E = Wanted) and Options.WantedAsked]));
      if E = Wanted then Log(E.Name + ' is ' + Reason + ' [' + E.Identity + ']')
      else
        Log('The dependency ' + E.Name + ' is ' + Reason + ' [' + E.Identity + ']');
    end;
    if FPlan <> nil then FPlan.Add('needs_confirmation', Items.Clone);
    // The caller may have asked about the wanted entry itself already.
    for I := Items.Count - 1 downto 0 do if Items.Objects[I].Get('asked', False) then Items.Delete(I);
    if (Items.Count = 0) or Options.DryRun or Options.AllowUnreviewed then Exit;
    if not Assigned(OnConfirmSources) or not OnConfirmSources(Items) then
      raise EPkgError.Create('Entries that are not reviewed or come from another site were not allowed, so nothing was fetched. ' + 'Allow them with --allow-unreviewed.');
  finally
    Items.Free;
  end;
end;

procedure TCompanion.DoInstall(E: TCatalogEntry; Build: TBuild; const Options: TInstallOptions; Names: TStrings);
var
  Known: TObjectList;
  Lines, Notes, Skipped: TStringList;
  Plan: TInstallPlan;
  I: integer;
  Entry: TCatalogEntry;
  P: TCatalogPackage;
  Compiler: TBuild;
  Folder, Filename: string;
  Design: TFPList;
  Commands: TJSONArray;
  Checked: boolean;
begin
  if (Build = nil) and (Options.Compile or Options.InstallIDE) then raise EUsage.Create('--compile and --install-ide require a Lazarus build');
  if (Build <> nil) and (Build.Directory = '') then raise EUsage.Create('Choose a Lazarus build or use --fpc');
  // The build was chosen as the target: its own programs may be asked now.
  if (Build <> nil) and not Options.DryRun then AskBuild(Build);
  if Build <> nil then Known := Build.Inventory(Store.Root)
  else
  begin
    Compiler := CompilerBuild(ExeSearch('fpc' + ExeSuffix, GetEnvironmentVariable('PATH')));
    try
      Known := Compiler.Inventory(Store.Root);
    finally
      Compiler.Free;
    end;
  end;
  Plan := nil;
  Commands := nil;
  Design := TFPList.Create;
  try
    Skipped := TStringList.Create;
    try
      Plan := Resolve(Catalog, E, Known, Options.Package, Skipped, Build = nil, Names);
      for I := 0 to Skipped.Count - 1 do Log('Left out: ' + Skipped[I]);
    finally
      Skipped.Free;
    end;
    ReviewSources(Plan, E, Options);
    for I := 0 to Plan.Entries.Count - 1 do
    begin
      Entry := TCatalogEntry(Plan.Entries[I]);
      Folder := Store.EntryFolder(Entry);
      Log('Download ' + Entry.ZipURL + ' (' + IntToStr(Entry.Size) + ' bytes)');
      Log('Verify SHA-256 ' + Entry.SHA256);
      Log('Unpack single top folder into ' + Folder);
      Log('Write manifest ' + Folder + PathDelim + ManifestName);
      if FPlan <> nil then
        FPlan.Arrays['entries'].Add(TJSONObject.Create(['name', Entry.Name, 'site', Entry.Site, 'key', Entry.Key, 'commit', Entry.Commit,
          'zip', Entry.ZipURL, 'size', Entry.Size, 'sha256', Entry.SHA256, 'folder', Folder, 'downloaded', DirectoryExists(Folder)]));
    end;
    if FPlan <> nil then
      for I := 0 to Plan.Packages.Count - 1 do
      begin
        P := TCatalogPackage(Plan.Packages[I]);
        FPlan.Arrays['packages'].Add(TJSONObject.Create(['name', P.Name, 'version', P.Version, 'kind', KindName(P.Kind), 'file', PackageFile(P)]));
      end;
    // Fetch all archives before changing a build's links.
    if not Options.DryRun then
      for I := 0 to Plan.Entries.Count - 1 do Store.FetchEntry(TCatalogEntry(Plan.Entries[I]));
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
          if not FileExists(Filename) then raise EPkgError.Create('Package file missing from archive: ' + Filename);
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
        if not Options.DryRun then Store.RecordUse(P.Entry, P, Build);
        LazCommand(Build, '--add-package-link', Filename, Options.DryRun, '');
        if Options.Compile then Step(Build, P, '', Filename, 'built', 'failed', Options);
        if Options.InstallIDE and (P.Kind in [0, 1]) then
        begin
          Step(Build, P, '--add-package', Filename, '', 'install-failed', Options);
          Design.Add(P);
        end;
      end
      else if not Options.DryRun then Store.RecordUse(P.Entry, P, nil);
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
      Log('Write ' + Store.Root + PathDelim + 'fpc-units.cfg from selected package search paths');
      if not Options.DryRun then Store.WriteCompilerConfig
      else
        Log('#INCLUDE ' + Store.Root + PathDelim + 'fpc-units.cfg');
    end;
  finally
    Design.Free;
    Commands.Free;
    Plan.Free;
    Known.Free;
  end;
end;

{ What an install would do, as data: the entries to fetch, the packages,
  each lazbuild command and the build commands the package files name. }
function TCompanion.InstallPlan(E: TCatalogEntry; Build: TBuild; const Options: TInstallOptions): TJSONObject;
var
  O: TInstallOptions;
  SavedLog: TLogEvent;
begin
  O := Options;
  O.DryRun := True;
  SavedLog := OnLog;
  OnLog := nil;
  FPlan := TJSONObject.Create(['entry', E.Identity, 'entries', TJSONArray.Create, 'packages', TJSONArray.Create, 'commands', TJSONArray.Create]);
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
  end;
end;

function TCompanion.Report(Newest: integer; DryRun: boolean): integer;
begin
  Result := SendResults(Store.Fetcher, Newest, DryRun, @Log);
end;

function TCompanion.InstalledJSON(Build: TBuild): TJSONArray;
var
  Known: TObjectList;
  I, J: integer;
  Files: TStringList;
  S: string;
  D: TJSONData;
  O, U, Row: TJSONObject;
  Users: TJSONArray;
  Packages: TJSONArray;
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
  except
    Result.Free;
    raise;
  end;
end;

function TCompanion.Managed(Build: TBuild): TJSONArray;
var
  Files: TStringList;
  S, ID, Version, Filename: string;
  D: TJSONData;
  O, U: TJSONObject;
  Users, Packages: TJSONArray;
  I, J: integer;
begin
  if Build = nil then ID := 'fpc'
  else
    ID := Build.Identity;
  Result := TJSONArray.Create;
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
            Result.Add(TJSONObject.Create(['name', U.Get('package', ''), 'version', Version, 'entry', O.Get('name', ''), 'site',
              O.Get('site', ''), 'key', O.Get('key', ''), 'tag', O.Get('tag', ''), 'commit', O.Get('commit', ''), 'folder', ExtractFileDir(S),
              'file', ExtractFileDir(S) + PathDelim + NativePath(Filename), 'manifest', S]));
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

function TCompanion.Outdated: TJSONArray;
var
  Files: TStringList;
  S: string;
  D: TJSONData;
  O: TJSONObject;
  E: TCatalogEntry;
  I: integer;
  Newer: boolean;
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
            if Newer then Result.Add(TJSONObject.Create(['name', E.Name, 'site', E.Site, 'key', E.Key, 'installed_tag', O.Get('tag', ''), 'latest_tag', E.Tag, 'manifest', S]));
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

function TCompanion.KnownBuildsWithManifests: TObjectList;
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

procedure TCompanion.RetireUse(const ManifestFile, UserID, PackageName: string; DryRun: boolean);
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
          Log('Retain ' + Folder + ': a Lazarus build still links to these files.');
          Exit;
        end;
      finally
        Builds.Free;
      end;
      Log('Delete unused package folder ' + Folder);
      if not DryRun then
      begin
        DeleteTree(Folder);
        // The entry's own folder goes too once it holds no release.  RemoveDir leaves a folder that still has one.
        if not SamePath(ExtractFileDir(Folder), Store.Root) then RemoveDir(ExtractFileDir(Folder));
      end;
    end
    else
    begin
      Log('Save remaining package users in ' + ManifestFile);
      if not DryRun then WriteJSON(ManifestFile, O);
    end;
  finally
    D.Free;
  end;
end;

procedure TCompanion.DoRemove(const Name: string; Build: TBuild; FPCOnly, DryRun: boolean);
var
  Files: TStringList;
  S, ID: string;
  D: TJSONData;
  O, U: TJSONObject;
  Users: TJSONArray;
  I: integer;
  Match, Found, Linked: boolean;
  Known: TObjectList;
  J: integer;
  Folder: string;
begin
  if Build <> nil then ID := Build.Identity
  else if FPCOnly then ID := 'fpc'
  else
    ID := '';
  Found := False;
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
        if Users.Count = 0 then
        begin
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
                    if (TKnownPackage(Known[J]).Linked and PathInside(Folder, TKnownPackage(Known[J]).Filename)) or
                      (TKnownPackage(Known[J]).Installed and SameText(TKnownPackage(Known[J]).Name, U.Get('package', ''))) then Linked := True;
                finally
                  Known.Free;
                end;
              finally
                Free;
              end;
            end;
          end;
          if Linked then
          begin
            Log('Link retained for ' + U.Get('package', '') + '. Remove it in Lazarus Package Links, remove it from the IDE install list if needed, then run remove again.');
            Continue;
          end;
          RetireUse(S, U.Get('id', ''), U.Get('package', ''), DryRun);
          if not FileExists(S) then Break;
        end;
      finally
        D.Free;
      end;
    end;
    if not Found then raise EPkgError.Create('No matching managed installation: ' + Name);
    Log('Regenerate ' + Store.Root + PathDelim + 'fpc-units.cfg from remaining compiler selections');
    if not DryRun then Store.WriteCompilerConfig;
  finally
    Files.Free;
  end;
end;

procedure TCompanion.DoUpdate(const Name: string; const Options: TInstallOptions);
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
              DoInstall(E, B, Options, InUse);
            finally
              InUse.Free;
              B.Free;
            end;
            RetireUse(S, U.Get('id', ''), '', Options.DryRun);
          end;
        finally
          UpdatedIDs.Free;
        end;
      finally
        D.Free;
      end;
    end;
    if not Matched then Log('No newer releases found.');
    if Matched then
    begin
      Log('Regenerate ' + Store.Root + PathDelim + 'fpc-units.cfg after retiring old uses');
      if not Options.DryRun then Store.WriteCompilerConfig;
    end;
  finally
    Rows.Free;
  end;
end;

end.
