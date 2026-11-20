{ PasPackageBroker
  Copyright (C) 2026 Tony Stone
  SPDX-License-Identifier: 0BSD (the text is in the file LICENSE) }

program ppb;
{$mode objfpc}{$H+}
uses
  {$ifdef unix}cthreads,{$endif} Classes,
  SysUtils,
  Contnrs,
  StrUtils,
  fpjson,
  pcCommon,
  pcIndex,
  pcBuilds,
  pcReport,
  pcResolve,
  pcEngine,
  pcPortfolio,
  pcSign,
  pcCare;

type
  TCommandLine = class
  private
    Args: TStringList;
    Engine: TBroker;
    Fetcher: THTTPFetcher;
    Build: TBuild;
    JSONOutput, FPCOnly, Yes, AllEntries, SendReport, Tested: boolean;
    Wanted: TTestedState;
    BuildName, LazarusDir, ConfigDir, PackagesRoot, GivenName, FpcupdeluxeFile, Category: string;
    // --key: the site's signing key, given before it is added.
    GivenKey: string;
    // --kind, and --all-kinds: applications are left out of search otherwise.
    Kind: string;
    AllKinds: boolean;
    // --from, --file, each --package, --all-versions.
    FromSource, PortfolioFile: string;
    PackageNames: TStringList;
    AllVersions: boolean;
    // The line about sending a report was printed.
    Reported: boolean;
    Options: TInstallOptions;
    function ConfirmUnlisted(const Source: string): boolean;
    function ChoosePackages(Names: TStrings): boolean;
    function ConfirmCount: boolean;
    function Answered: boolean;
    function EntryAndRelease(const Text: string; out Ref: string): TCatalogEntry;
    procedure Warn;
    function MoreCommands(const Command: string): boolean;
    procedure PortfolioCommand;
    procedure Parse;
    procedure PrintHelp;
    procedure PrintJSON(Data: TJSONData);
    procedure ChooseBuild;
    procedure ConfirmIDE;
    function ConfirmCommands(Commands: TJSONArray): boolean;
    function ConfirmSources(Items: TJSONArray): boolean;
    function ConfirmReplace(Item: TJSONObject): boolean;
    function FindOne(const Name: string; Choose: boolean = True): TCatalogEntry;
    procedure Count(Minimum, Maximum: integer);
    procedure SiteCommand;
    procedure BuildsCommand;
    procedure ShowEntry(E: TCatalogEntry);
    procedure AfterRun;
  public
    procedure Log(const S: string);
    procedure Execute;
  end;

  procedure TCommandLine.Log(const S: string);
  begin
    WriteLn(Printable(S, True));
  end;

  procedure TCommandLine.PrintHelp;
  begin
    WriteLn(ProductName, ' ', ProductVersion);
    WriteLn('Usage: ', CommandName, ' <command> [options]');
    WriteLn('  site add <url> [--all] [--key <base64>] | site list | site remove <url>');
    WriteLn('  site token <url> <token>   (a token of - is read from standard input)');
    WriteLn('  refresh | search <words> | show <name>');
    WriteLn('  search [<words>] --works | --untested | --fails [--build <name> | --fpc]');
    WriteLn('  search [<words>] --category <name>');
    WriteLn('  search [<words>] --kind <package|library|application|other|unknown> | --all-kinds');
    WriteLn('  builds | builds add --lazarus <dir> [--config <dir>] [--name <text>]');
    WriteLn('  builds add --fpcupdeluxe <ini file> [--name <text>]');
    WriteLn('  builds remove <name>');
    WriteLn('  list [--build <name> | --fpc]');
    WriteLn('  install <name> [--build <name> | --fpc] [--compile] [--install-ide]');
    WriteLn('          [--allow-commands] [--allow-unreviewed] [--widgetset <name>] [--report]');
    WriteLn('          [--replace-links] [--provider <package>=<key>]...');
    WriteLn('  install <name>@<tag or start of commit> [the options of install]');
    WriteLn('  install --from <zip address | zip file | folder> [--name <text>] [--package <name>]...');
    WriteLn('          [--allow-unlisted] [--build <name> | --fpc] [--compile]');
    WriteLn('  versions <name> | which <unit> | audit');
    WriteLn('  outdated | update [<name>] | remove <name> [--build <name> | --fpc]');
    WriteLn('  hold <name> | unhold <name> | rollback <name> [--build <name> | --fpc]');
    WriteLn('  portfolio init | portfolio add <name>[@<tag or commit>] | portfolio check [--build <name> | --fpc]');
    WriteLn('  portfolio install [--build <name> | --fpc] [--compile] [--allow-withdrawn]');
    WriteLn('  portfolio save [--build <name> | --fpc]   (all: [--file <path>], ', PortfolioFileName, ' here when left out. save --file - prints it)');
    WriteLn('  clean [--all-versions] | doctor | config [count-installs on|off|ask]');
    WriteLn('  providers [--build <name> | --fpc] | providers forget <package> [--build <name> | --fpc]');
    WriteLn('  report');
    WriteLn('Options: --lazarus <dir> --config <dir> --packages-root <dir>');
    WriteLn('         --json (reading commands and install --dry-run), --dry-run, --yes, --help, --version');
    WriteLn('An ambiguous package can be named as site|key. Quote the value in a shell.');
  end;

  procedure TCommandLine.Parse;
  var
    I, P: integer;
    Token, Key, Value, Command: string;
    Installs: boolean;

    function TakeValue: string;
    begin
      if P > 0 then Result := Value
      else
      begin
        Inc(I);
        if I > ParamCount then raise EUsage.Create('Missing value for ' + Key);
        Result := ParamStr(I);
      end;
      if Result = '' then raise EUsage.Create('Empty value for ' + Key);
    end;

  begin
    PackagesRoot := DataRoot;
    I := 1;
    while I <= ParamCount do
    begin
      Token := ParamStr(I);
      P := Pos('=', Token);
      Key := Token;
      Value := '';
      if (P > 0) and (Copy(Token, 1, 2) = '--') then
      begin
        Key := Copy(Token, 1, P - 1);
        Value := Copy(Token, P + 1, MaxInt);
      end
      else
        P := 0;
      if Key = '--build' then BuildName := TakeValue
      else if Key = '--lazarus' then LazarusDir := TakeValue
      else if Key = '--config' then ConfigDir := TakeValue
      else if Key = '--packages-root' then PackagesRoot := TakeValue
      else if Key = '--name' then GivenName := TakeValue
      else if Key = '--fpcupdeluxe' then FpcupdeluxeFile := TakeValue
      else if Key = '--widgetset' then Options.Widgetset := TakeValue
      else if Key = '--from' then FromSource := TakeValue
      else if Key = '--file' then PortfolioFile := TakeValue
      else if Key = '--package' then PackageNames.Add(TakeValue)
      else if Key = '--category' then Category := TakeValue
      else if Key = '--key' then GivenKey := TakeValue
      else if Key = '--kind' then Kind := LowerCase(TakeValue)
      else if Token = '--all-kinds' then AllKinds := True
      else if Token = '--all-versions' then AllVersions := True
      else if Token = '--allow-withdrawn' then Options.AllowWithdrawn := True
      else if Token = '--allow-unlisted' then Options.AllowUnlisted := True
      else if Token = '--json' then JSONOutput := True
      else if Token = '--fpc' then FPCOnly := True
      else if Token = '--yes' then Yes := True
      else if Token = '--all' then AllEntries := True
      else if (Token = '--works') or (Token = '--untested') or (Token = '--fails') then
      begin
        if Tested then raise EUsage.Create('Use one of --works, --untested and --fails');
        Tested := True;
        if Token = '--works' then Wanted := tsWorks
        else if Token = '--fails' then Wanted := tsFails
        else
          Wanted := tsUntested;
      end
      else if Token = '--report' then SendReport := True
      else if Token = '--allow-commands' then Options.AllowCommands := True
      else if Token = '--allow-unreviewed' then Options.AllowUnreviewed := True
      else if Token = '--replace-links' then Options.ReplaceLinks := True
      else if Key = '--provider' then
      begin
        Token := TakeValue;
        if (Pos('=', Token) < 2) or (Pos('=', Token) = Length(Token)) then raise EUsage.Create('--provider takes <package>=<key>');
        Options.Providers := Options.Providers + Token + LineEnding;
      end
      else if Token = '--dry-run' then Options.DryRun := True
      else if Token = '--compile' then Options.Compile := True
      else if Token = '--install-ide' then Options.InstallIDE := True
      else if Token = '--version' then
      begin
        WriteLn(ProductName, ' ', ProductVersion);
        Halt(0);
      end
      else if (Token = '--help') or (Token = '-h') then
      begin
        PrintHelp;
        Halt(0);
      end
      else if (Length(Token) > 1) and (Token[1] = '-') then raise EUsage.Create('Unknown option: ' + Token)
      else
        Args.Add(Token);
      Inc(I);
    end;
    if Args.Count = 0 then raise EUsage.Create('A command is required. Use --help.');
    Command := Args[0];
    if Pos(' ' + Command + ' ', ' site refresh search show builds list install outdated update remove report audit versions hold unhold rollback ' +
      'portfolio which clean doctor config providers ') = 0 then raise EUsage.Create('Unknown command: ' + Command);
    // What a command does to a build: install, update and an install from a portfolio.
    Installs := (Command = 'install') or (Command = 'update') or ((Command = 'portfolio') and (Args.Count > 1) and (Args[1] = 'install'));
    if FPCOnly and ((BuildName <> '') or (LazarusDir <> '') or (ConfigDir <> '')) then
      raise EUsage.Create('--fpc cannot be combined with Lazarus build options');
    if (BuildName <> '') and (LazarusDir <> '') then raise EUsage.Create('Use --build or --lazarus');
    if (ConfigDir <> '') and (LazarusDir = '') then raise EUsage.Create('--config requires --lazarus');
    if (Options.Compile or Options.InstallIDE) and not Installs then
      raise EUsage.Create('--compile and --install-ide apply to install, update and portfolio install');
    if (Options.ReplaceLinks or (Options.Providers <> '')) and not Installs then
      raise EUsage.Create('--replace-links and --provider apply to install, update and portfolio install');
    if (Options.AllowCommands or Options.AllowUnreviewed or SendReport or (Options.Widgetset <> '')) and not Installs then
      raise EUsage.Create('--allow-commands, --allow-unreviewed, --widgetset and --report apply to install, update and portfolio install');
    if Options.AllowWithdrawn and not ((Command = 'portfolio') and (Args.Count > 1) and (Args[1] = 'install')) then
      raise EUsage.Create('--allow-withdrawn applies to portfolio install');
    if ((FromSource <> '') or Options.AllowUnlisted or (PackageNames.Count > 0)) and (Command <> 'install') then
      raise EUsage.Create('--from, --package and --allow-unlisted apply to install');
    if ((PackageNames.Count > 0) or Options.AllowUnlisted) and (FromSource = '') then raise EUsage.Create('--package and --allow-unlisted need --from');
    if AllVersions and (Command <> 'clean') then raise EUsage.Create('--all-versions applies to clean');
    if (PortfolioFile <> '') and (Command <> 'portfolio') then raise EUsage.Create('--file applies to portfolio');
    if Tested and (Command <> 'search') then raise EUsage.Create('--works, --untested and --fails apply to search');
    if (Category <> '') and (Command <> 'search') then raise EUsage.Create('--category applies to search');
    if ((Kind <> '') or AllKinds) and (Command <> 'search') then raise EUsage.Create('--kind and --all-kinds apply to search');
    if (Kind <> '') and AllKinds then raise EUsage.Create('Use --kind or --all-kinds');
    if (Kind <> '') and (Pos(' ' + Kind + ' ', ' package library application other unknown ') = 0) then
      raise EUsage.Create('--kind takes package, library, application, other or unknown');
    if AllEntries and not ((Command = 'site') and (Args.Count > 1) and (Args[1] = 'add')) then raise EUsage.Create('--all applies to site add');
    if (GivenKey <> '') and not ((Command = 'site') and (Args.Count > 1) and (Args[1] = 'add')) then raise EUsage.Create('--key applies to site add');
    if (GivenKey <> '') and not IsSiteKey(GivenKey) then raise EUsage.Create('--key takes the base64 text of the site''s 32-byte public key');
    if (GivenName <> '') and not (((Command = 'builds') and (Args.Count > 1) and (Args[1] = 'add')) or ((Command = 'install') and (FromSource <> ''))) then
      raise EUsage.Create('--name applies to builds add and to install --from');
    if (FpcupdeluxeFile <> '') and not ((Command = 'builds') and (Args.Count > 1) and (Args[1] = 'add')) then
      raise EUsage.Create('--fpcupdeluxe applies to builds add');
    if (FpcupdeluxeFile <> '') and (LazarusDir <> '') then raise EUsage.Create('Use --lazarus or --fpcupdeluxe');
    if JSONOutput and not ((Command = 'search') or (Command = 'show') or ((Command = 'builds') and (Args.Count = 1)) or (Command = 'list') or
      (Command = 'outdated') or ((Command = 'install') and Options.DryRun and (FromSource = '')) or ((Command = 'site') and (Args.Count > 1) and (Args[1] = 'list')) or
      (Command = 'audit') or (Command = 'versions') or (Command = 'which') or (Command = 'doctor') or (Command = 'clean') or (Command = 'config') or
      ((Command = 'providers') and (Args.Count = 1)) or ((Command = 'portfolio') and (Args.Count > 1) and (Args[1] = 'check'))) then
      raise EUsage.Create('--json applies to reading commands and to install with --dry-run');
  end;

  procedure TCommandLine.Count(Minimum, Maximum: integer);
  begin
    if (Args.Count < Minimum) or (Args.Count > Maximum) then raise EUsage.Create('Wrong number of arguments. Use --help.');
  end;

  procedure TCommandLine.PrintJSON(Data: TJSONData);
  begin
    try
      WriteLn(Data.FormatJSON);
    finally
      Data.Free;
    end;
  end;

  procedure TCommandLine.ChooseBuild;
  var
    Builds: TObjectList;
    I, N: integer;
    Candidate: TBuild;
  begin
    if FPCOnly then Exit;
    if LazarusDir <> '' then
    begin
      Build := ManualBuild(LazarusDir, ConfigDir);
      Exit;
    end;
    Builds := DiscoverBuilds;
    Candidate := nil;
    N := 0;
    try
      for I := 0 to Builds.Count - 1 do
      begin
        if (TBuild(Builds[I]).Directory = '') and (BuildName = '') then Continue;
        if (BuildName = '') or SameText(TBuild(Builds[I]).Name, BuildName) or (TBuild(Builds[I]).ID = BuildName) then
        begin
          Candidate := TBuild(Builds[I]);
          Inc(N);
        end;
      end;
      if (N = 0) and (BuildName = '') then
      begin
        FPCOnly := True;
        Exit;
      end;
      if N <> 1 then raise EUsage.Create('Choose one Lazarus build with --build or --lazarus, or use --fpc. Run builds to list choices.');
      if Candidate.Directory = '' then
      begin
        FPCOnly := True;
        Exit;
      end;
      Build := TBuild(Builds.Extract(Candidate));
      // A build nobody named: say which one it is before anything in it runs.
      if BuildName = '' then
        WriteLn(StdErr, 'Using ', Printable(Build.Name), ' in ', Printable(Build.Directory), ' (found: ', Printable(Build.Source),
          '). Name another with --build or --lazarus.');
    finally
      Builds.Free;
    end;
  end;

  procedure TCommandLine.ConfirmIDE;
  var
    Answer: string;
  begin
    if not Options.InstallIDE or Options.DryRun or Yes then Exit;
    Write('Rebuild the selected Lazarus IDE with design-time packages? [y/N] ');
    ReadLn(Answer);
    if not SameText(Trim(Answer), 'y') and not SameText(Trim(Answer), 'yes') then raise EPkgError.Create('IDE rebuild canceled.');
  end;

  { The engine has printed the commands.  --yes does not answer this. }
  function TCommandLine.ConfirmCommands(Commands: TJSONArray): boolean;
  var
    Answer: string;
    I, N: integer;
  begin
    N := 0;
    for I := 0 to Commands.Count - 1 do if Commands.Objects[I].Get('consent', False) then Inc(N);
    Write('Let lazbuild run the ', N, ' build command(s) listed above? [y/N] ');
    Answer := '';
    if not EOF(Input) then ReadLn(Answer);
    WriteLn;
    Result := SameText(Trim(Answer), 'y') or SameText(Trim(Answer), 'yes');
  end;

  { The engine has printed the entries.  --yes does not answer this. }
  function TCommandLine.ConfirmSources(Items: TJSONArray): boolean;
  var
    Answer: string;
  begin
    Write('Fetch the ', Items.Count, ' entries listed above that are not reviewed or come from another site? [y/N] ');
    Answer := '';
    if not EOF(Input) then ReadLn(Answer);
    WriteLn;
    Result := SameText(Trim(Answer), 'y') or SameText(Trim(Answer), 'yes');
  end;

  { The engine has named the package, its version and where it is linked from.  --yes does not answer this. }
  function TCommandLine.ConfirmReplace(Item: TJSONObject): boolean;
  begin
    Write('Use the catalog''s copy of ', Printable(Item.Get('package', '')), ' instead? [y/N] ');
    Result := Answered;
  end;

  { The entry a name stands for.  When several answer to it they are listed, each with what helps to choose. }
  { The entry a name stands for.  When several answer to it and one is
    clearly meant, Choose takes that one and says so; otherwise they are
    listed, the one an install would take first. }
  function TCommandLine.FindOne(const Name: string; Choose: boolean): TCatalogEntry;
  var
    Text, Line, Widgetset, Reason: string;
    I: integer;
    E, Taken: TCatalogEntry;
  begin
    Result := nil;
    try
      Result := Engine.Catalog.FindEntry(Name);
    except
      on A: EAmbiguous do
      begin
        // The installation, when one can be told, to say which candidates work with it.
        try
          if Build = nil then ChooseBuild;
        except
          on Exception do ;
        end;
        Widgetset := '';
        if (Build <> nil) and (Build.Directory <> '') then Widgetset := Build.DefaultWidgetset;
        // Mirrors and forks share names: the original is taken when that is clear.
        Taken := ChooseNamesake(A.Candidates, Name, Build, Widgetset, Reason);
        if Choose and (Taken <> nil) then
        begin
          if A.Candidates.Count = 2 then Line := '1 other project has that name'
          else
            Line := IntToStr(A.Candidates.Count - 1) + ' other projects have that name';
          WriteLn(StdErr, 'Taking ', Printable(Taken.Name), ' from ', Printable(Taken.Key), ' because ', Reason, '; ', Line, ': ',
            CommandName, ' show ', Name, ' lists them');
          Exit(Taken);
        end;
        if Taken <> nil then A.Candidates.Move(A.Candidates.IndexOf(Taken), 0);
        Text := IntToStr(A.Candidates.Count) + ' entries answer to ' + Name + ':';
        for I := 0 to A.Candidates.Count - 1 do
        begin
          if I = 20 then
          begin
            Text := Text + LineEnding + '  and ' + IntToStr(A.Candidates.Count - 20) + ' more';
            Break;
          end;
          E := TCatalogEntry(A.Candidates[I]);
          Line := '  ' + E.Key + '  ' + E.Name + '  ' + IntToStr(E.Stars) + ' stars';
          if E.Offered then Line := Line + '  reviewed'
          else
            Line := Line + '  not reviewed';
          if Build <> nil then
            case TestedWith(E, Build, Widgetset).State of
              tsWorks: Line := Line + '  works with ' + Build.Name;
              tsFails: Line := Line + '  fails with ' + Build.Name;
              else
                Line := Line + '  not tested with ' + Build.Name;
            end;
          Text := Text + LineEnding + Line + '  [' + E.Site + ']';
        end;
        if Taken <> nil then Text := Text + LineEnding + 'An install of ' + Name + ' takes the first, because ' + Reason + '.';
        Text := Text + LineEnding + 'Name the one you mean by its key: ' + CommandName + ' ' + Args[0] + ' ' + TCatalogEntry(A.Candidates[0]).Key;
        for I := 1 to A.Candidates.Count - 1 do
          if TCatalogEntry(A.Candidates[I]).Key = TCatalogEntry(A.Candidates[0]).Key then
            Text := Text + LineEnding + 'Two sites use the same key here: put the site in front, "' + TCatalogEntry(A.Candidates[0]).Identity + '".';
        raise EPkgError.Create(Text);
      end;
    end;
  end;

  { One line from standard input as a yes or a no.  No input is a no. }
  function TCommandLine.Answered: boolean;
  var
    Answer: string;
  begin
    Answer := '';
    if not EOF(Input) then ReadLn(Answer);
    WriteLn;
    Result := SameText(Trim(Answer), 'y') or SameText(Trim(Answer), 'yes');
  end;

  { The engine has said that no catalog checked it.  --yes does not answer this. }
  function TCommandLine.ConfirmUnlisted(const Source: string): boolean;
  begin
    Write('Fetch and install it anyway? [y/N] ');
    Result := Answered;
  end;

  function TCommandLine.ChoosePackages(Names: TStrings): boolean;
  var
    I, N: integer;
    Answer, Part: string;
    Chosen: TStringList;
  begin
    for I := 0 to Names.Count - 1 do WriteLn('  ', I + 1, '  ', Printable(Names[I]));
    Write('Install which package files? Numbers with spaces between them, or all: ');
    Answer := '';
    if not EOF(Input) then ReadLn(Answer);
    WriteLn;
    Answer := Trim(Answer);
    if Answer = '' then Exit(False);
    if SameText(Answer, 'all') then Exit(True);
    Chosen := TStringList.Create;
    try
      for Part in Answer.Split([' ', ',']) do
      begin
        if Part = '' then Continue;
        N := StrToIntDef(Part, 0);
        if (N < 1) or (N > Names.Count) then Exit(False);
        if Chosen.IndexOf(Names[N - 1]) < 0 then Chosen.Add(Names[N - 1]);
      end;
      Names.Assign(Chosen);
      Result := Names.Count > 0;
    finally
      Chosen.Free;
    end;
  end;

  { Asked once, and only of a person at a terminal. }
  function TCommandLine.ConfirmCount: boolean;
  begin
    Write('Count this install for the package''s popularity? Nothing about you is sent or kept. [y/N] ');
    Result := Answered;
    if Result then WriteLn('Installs are counted from now on. Change that with: ', CommandName, ' config count-installs off')
    else
      WriteLn('Installs are not counted. Change that with: ', CommandName, ' config count-installs on');
  end;

  { The entry a name stands for, and the release after an @ when one is given. }
  function TCommandLine.EntryAndRelease(const Text: string; out Ref: string): TCatalogEntry;
  var
    P: integer;
  begin
    Ref := '';
    P := RPos('@', Text);
    if P < 2 then Exit(FindOne(Text));
    try
      // A name may hold an @ of its own.
      Result := FindOne(Text);
    except
      on EPkgError do
      begin
        Result := FindOne(Copy(Text, 1, P - 1));
        Ref := Copy(Text, P + 1, MaxInt);
        if Ref = '' then raise EUsage.Create('Name a tag or the start of a commit after the @');
      end;
    end;
  end;

  { Says what is installed and withdrawn or removed.  Not in JSON output, where the rows say it. }
  procedure TCommandLine.Warn;
  begin
    if not JSONOutput then Engine.WarnAudit;
  end;

  procedure TCommandLine.PortfolioCommand;
  var
    Filename, Ref, Package, Text: string;
    E: TCatalogEntry;
    Rows: TJSONArray;
    Left: TStringList;
    I, Bad: integer;
  begin
    Count(2, 3);
    Filename := PortfolioFile;
    if Filename = '' then Filename := PortfolioFileName;
    // "-" stands for standard output, for save only.
    if Filename = '-' then
    begin
      if Args[1] <> 'save' then raise EUsage.Create('--file - applies to portfolio save');
    end
    else
      Filename := ExpandFileName(Filename);
    if Args[1] = 'init' then
    begin
      Count(2, 2);
      if Options.DryRun then WriteLn('Write ', Printable(Filename))
      else
      begin
        PortfolioInit(Filename);
        WriteLn('Wrote ', Printable(Filename), '. Record packages with: ', CommandName, ' portfolio add <name>');
      end;
    end
    else if Args[1] = 'add' then
    begin
      Count(3, 3);
      E := EntryAndRelease(Args[2], Ref);
      Package := '';
      if Ref <> '' then Package := Copy(Args[2], 1, RPos('@', Args[2]) - 1)
      else
        Package := Args[2];
      // A package's own name records that package, not all its entry holds.
      if SameText(Package, E.Name) or (Package = E.Key) or (Package = E.Identity) then Package := '';
      if Options.DryRun then WriteLn('Record ', Printable(E.Name), ' in ', Printable(Filename))
      else
        PortfolioAdd(Engine, Filename, E.Identity, Ref, Package);
    end
    else if Args[1] = 'install' then
    begin
      Count(2, 2);
      ChooseBuild;
      // How the portfolio stands with this installation, before anything is done.
      Rows := PortfolioCheck(Engine, Filename, Build, Options.Widgetset);
      try
        WriteLn(PortfolioSummary(Rows, TargetName(Build)));
        for I := 0 to Rows.Count - 1 do with Rows.Objects[I] do
            if Get('tested', '') <> 'works' then WriteLn('  ', Printable(Get('name', '')), ' ', Printable(IfThen(Get('tag', '') <> '',
                Get('tag', ''), Copy(Get('commit', ''), 1, 12))), ': ', Get('tested_text', ''));
      finally
        Rows.Free;
      end;
      ConfirmIDE;
      try
        PortfolioInstall(Engine, Filename, Build, Options);
      finally
        AfterRun;
      end;
      Warn;
    end
    else if Args[1] = 'check' then
    begin
      Count(2, 2);
      ChooseBuild;
      Rows := PortfolioCheck(Engine, Filename, Build, Options.Widgetset);
      Bad := 0;
      for I := 0 to Rows.Count - 1 do if Rows.Objects[I].Get('state', '') <> 'ok' then Inc(Bad);
      if JSONOutput then PrintJSON(Rows)
      else
      try
        for I := 0 to Rows.Count - 1 do with Rows.Objects[I] do
            WriteLn(Printable(Get('state', '')), '  ', Printable(Get('name', '')), ' ', Printable(Get('tag', '')), ' ', Copy(Get('commit', ''), 1, 12),
              '  ', Get('tested_text', ''), IfThen(Get('text', '') <> '', '  ' + Printable(Get('text', '')), ''));
        WriteLn(PortfolioSummary(Rows, TargetName(Build)));
        if Bad = 0 then WriteLn('In step with ', Printable(Filename), '.')
        else
          WriteLn(Bad, ' of ', Rows.Count, ' not in step. Run: ', CommandName, ' portfolio install');
      finally
        Rows.Free;
      end;
      if Bad > 0 then ExitCode := 1;
    end
    else if Args[1] = 'save' then
    begin
      // Everything the build has from catalogs, as a portfolio.  A file that is there is replaced.
      Count(2, 2);
      ChooseBuild;
      Left := TStringList.Create;
      try
        Text := PortfolioOfBuild(Engine, Build, Left);
        if Filename = '-' then Write(Text)
        else if Options.DryRun then WriteLn('Write ', Printable(Filename))
        else
        begin
          WriteText(Filename, Text);
          WriteLn('Wrote ', Printable(Filename), '. Install it elsewhere with: ', CommandName, ' portfolio install');
        end;
        for I := 0 to Left.Count - 1 do WriteLn(StdErr, 'Left out, it comes from no catalog or its package file is not recorded: ', Printable(Left[I]));
      finally
        Left.Free;
      end;
    end
    else
      raise EUsage.Create('Unknown portfolio command');
  end;

  { The commands that look after what is installed.  False when Command is none of them. }
  function TCommandLine.MoreCommands(const Command: string): boolean;
  var
    Rows: TJSONArray;
    Answer: TJSONObject;
    E: TCatalogEntry;
    I, Bad: integer;
    Left: TStringList;
    Text, State: string;
  begin
    Result := True;
    if Command = 'audit' then
    begin
      Count(1, 1);
      Rows := Engine.Audit;
      if Rows.Count > 0 then ExitCode := 1;
      if JSONOutput then PrintJSON(Rows)
      else
      try
        Engine.WarnAudit;
        if Rows.Count = 0 then WriteLn('Nothing installed is withdrawn or removed, by the saved indexes. Run refresh for the newest ones.');
      finally
        Rows.Free;
      end;
    end
    else if Command = 'versions' then
    begin
      Count(2, 2);
      E := FindOne(Args[1]);
      Rows := Engine.Versions(E);
      if JSONOutput then PrintJSON(Rows)
      else
      try
        for I := 0 to Rows.Count - 1 do with Rows.Objects[I] do
          begin
            Text := '';
            if not Get('installable', False) then Text := Text + '  not installable from the catalog'
            else
              Text := Text + '  installable';
            if Get('latest', False) then Text := Text + '  latest';
            if Get('installed', False) then Text := Text + '  on disk';
            if Get('withdrawn', False) then Text := Text + '  WITHDRAWN: ' + Get('withdrawn_note', '');
            WriteLn(Printable(Get('tag', '')), '  ', Printable(Copy(Get('released', ''), 1, 10)), '  ', Copy(Get('commit', ''), 1, 12), Printable(Text));
          end;
        if Rows.Count = 0 then WriteLn('The site lists no release of ', Printable(E.Name), '.')
        else
          WriteLn('Install one with: ', CommandName, ' install ', Printable(E.Name), '@<tag or start of commit>');
      finally
        Rows.Free;
      end;
    end
    else if (Command = 'hold') or (Command = 'unhold') then
    begin
      Count(2, 2);
      if Options.DryRun then WriteLn(Command, ' ', Printable(Args[1]))
      else
        Engine.Hold(Args[1], Command = 'hold');
    end
    else if Command = 'rollback' then
    begin
      Count(2, 2);
      ChooseBuild;
      Engine.Rollback(Args[1], Build, Build = nil, Options.DryRun);
    end
    else if Command = 'which' then
    begin
      Count(2, 2);
      Rows := Engine.Which(Args[1]);
      if JSONOutput then PrintJSON(Rows)
      else
      try
        for I := 0 to Rows.Count - 1 do with Rows.Objects[I] do
          begin
            Text := '';
            if not Objects['entry'].Get('offered', True) then Text := ' (not reviewed)';
            WriteLn(Printable(Get('unit', '')), '  in package ', Printable(Get('package', '')), ' of ', Printable(Objects['entry'].Get('name', '')), Text, '  [',
              Printable(Get('site', '')), '|', Printable(Objects['entry'].Get('key', '')), ']');
          end;
        if Rows.Count = 0 then WriteLn('No package of the configured sites has a unit named ', Printable(Args[1]), '.');
      finally
        Rows.Free;
      end;
    end
    else if Command = 'clean' then
    begin
      Count(1, 1);
      if JSONOutput then Engine.OnLog := nil;
      Answer := Clean(Engine, Options.DryRun, AllVersions);
      if JSONOutput then PrintJSON(Answer)
      else
        Answer.Free;
    end
    else if Command = 'doctor' then
    begin
      Count(1, 1);
      Rows := Doctor(Engine);
      Bad := 0;
      for I := 0 to Rows.Count - 1 do if Rows.Objects[I].Get('state', '') = 'problem' then Inc(Bad);
      if Bad > 0 then ExitCode := 1;
      if JSONOutput then PrintJSON(Rows)
      else
      try
        for I := 0 to Rows.Count - 1 do with Rows.Objects[I] do
          begin
            State := Get('state', '');
            Text := Get('text', '');
            if Get('advice', '') <> '' then Text := Text + ' ' + Get('advice', '');
            WriteLn(Printable(State), StringOfChar(' ', 9 - Length(State)), Printable(Get('area', '')), ': ', Printable(Get('subject', '')), ': ', Printable(Text));
          end;
        if Bad = 0 then WriteLn('No problem found.')
        else
          WriteLn(Bad, ' problem(s) found.');
      finally
        Rows.Free;
      end;
    end
    else if Command = 'config' then
    begin
      Count(1, 3);
      if Args.Count = 1 then
      begin
        if JSONOutput then PrintJSON(TJSONObject.Create(['count-installs', CountMode]))
        else
          WriteLn('count-installs ', CountMode);
      end
      else
      begin
        if Args[1] <> 'count-installs' then raise EUsage.Create('The setting is count-installs');
        if Args.Count = 3 then
        begin
          if Options.DryRun then WriteLn('Save count-installs ', Printable(Args[2]), ' in ', SettingsFile)
          else
            SetCountMode(Args[2]);
        end;
        if JSONOutput then PrintJSON(TJSONObject.Create(['count-installs', CountMode]))
        else
          WriteLn('count-installs ', CountMode);
      end;
    end
    else if Command = 'providers' then
    begin
      // The projects chosen for required packages, kept per installation.
      Count(1, 3);
      if (Args.Count > 1) and (Args[1] <> 'forget') then raise EUsage.Create('Unknown providers command');
      if Args.Count = 2 then raise EUsage.Create('Name the package: providers forget <package>');
      ChooseBuild;
      Left := SavedProviders(Build);
      try
        if Args.Count = 3 then
        begin
          if Left.IndexOfName(LowerCase(Args[2])) < 0 then
            WriteLn('No project was chosen for ', Printable(Args[2]), ' in this installation.')
          else if Options.DryRun then WriteLn('Forget the project chosen for ', Printable(Args[2]), ' in ', SettingsFile)
          else
          begin
            SaveProvider(Build, Args[2], '');
            WriteLn('Forgot ', Printable(Left.Values[LowerCase(Args[2])]), ' for ', Printable(Args[2]), '. The next install asks again.');
          end;
        end
        else if JSONOutput then
        begin
          Answer := TJSONObject.Create;
          for I := 0 to Left.Count - 1 do Answer.Add(Left.Names[I], Left.ValueFromIndex[I]);
          PrintJSON(Answer);
        end
        else if Left.Count = 0 then WriteLn('No project was chosen for a required package in this installation.')
        else
          for I := 0 to Left.Count - 1 do WriteLn(Printable(Left.Names[I]), '  ', Printable(Left.ValueFromIndex[I]));
      finally
        Left.Free;
      end;
    end
    else if Command = 'portfolio' then PortfolioCommand
    else
      Result := False;
  end;

  { After a compile or IDE install: send its results or say how to. }
  procedure TCommandLine.AfterRun;
  begin
    // Only when a compile or an IDE install left a result, and once in a run.
    if (Engine.NewResults = 0) or Reported then Exit;
    Reported := True;
    if not SendReport then
    begin
      WriteLn('A report of this result can be sent to the catalog site with: ', CommandName, ' report');
      Exit;
    end;
    try
      Engine.Report(Engine.NewResults, False);
    except
      on E: Exception do WriteLn('The report was not sent: ', Printable(E.Message));
    end;
  end;

  procedure TCommandLine.SiteCommand;
  var
    Sites: TStringList;
    S, Token, Problem: string;
    N: integer;
    Data: TJSONArray;
    C: char;
  begin
    Count(2, 4);
    Sites := LoadSites;
    try
      if Args[1] = 'list' then
      begin
        Count(2, 2);
        Data := TJSONArray.Create;
        for S in Sites do if JSONOutput then Data.Add(S)
          else
          begin
            Write(Printable(S));
            if SiteWantsAll(S) then Write('  (all entries)');
            if SiteToken(S) <> '' then Write('  (token stored)');
            if SiteKey(S) <> '' then Write('  key ', KeyFingerprint(SiteKey(S)))
            else
              Write('  (no signing key kept)');
            WriteLn;
          end;
        if JSONOutput then PrintJSON(Data)
        else
          Data.Free;
      end
      else if Args[1] = 'token' then
      begin
        Count(4, 4);
        S := NormalizeSite(Args[2]);
        Token := Args[3];
        if Token = '-' then ReadLn(Token);
        Token := Trim(Token);
        if Token = '' then raise EUsage.Create('The token is empty');
        for C in Token do if Ord(C) <= 32 then raise EUsage.Create('The token holds a space or control character');
        if not TokenAllowed(S) then raise EPkgError.Create('A token is stored only for an https site. ' + S + ' is not one.');
        if SiteWarning(S) <> '' then WriteLn(Printable(SiteWarning(S)));
        // The token itself is never printed.
        if Options.DryRun then WriteLn('Save the API token for ', Printable(S), ' in ', SettingsFile)
        else
        begin
          SetSiteToken(S, Token);
          WriteLn('The API token for ', Printable(S), ' is stored in ', SettingsFile);
        end;
      end
      else
      begin
        Count(3, 3);
        S := NormalizeSite(Args[2]);
        N := Sites.IndexOf(S);
        if Args[1] = 'add' then
        begin
          if N < 0 then Sites.Add(S);
        end
        else if Args[1] = 'remove' then
        begin
          if N >= 0 then Sites.Delete(N);
        end
        else
          raise EUsage.Create('Unknown site command');
        if (Args[1] = 'add') and (SiteWarning(S) <> '') then WriteLn(Printable(SiteWarning(S)));
        if Options.DryRun then WriteLn('Save site list: ', Printable(Sites.CommaText))
        else if Args[1] = 'add' then
        begin
          // The key is kept now, and every index of the site is checked against it.
          if GivenKey <> '' then Token := CleanKey(GivenKey)
          else if SiteKey(S) <> '' then Token := ''
          else
          begin
            Token := FetchSiteKey(S, Fetcher, Problem);
            if Token = '' then WriteLn(Printable(Problem), ' The key is asked for again at the next refresh.');
          end;
          AddSite(S, AllEntries, Token);
          if SiteKey(S) <> '' then WriteLn('Signing key of ', Printable(S), ': ', KeyFingerprint(SiteKey(S)));
        end
        else
          RemoveSite(S);
      end;
    finally
      Sites.Free;
    end;
  end;

  procedure TCommandLine.BuildsCommand;
  var
    Builds: TObjectList;
    Data: TJSONArray;
    B: TBuild;
    I, Lazarus: integer;
  begin
    Count(1, 3);
    if Args.Count > 1 then
    begin
      if Args[1] = 'add' then
      begin
        Count(2, 2);
        if FpcupdeluxeFile <> '' then
        begin
          if Options.DryRun then WriteLn('Save the build named by ', Printable(FpcupdeluxeFile), ' in ', SettingsFile)
          else
            WriteLn('Added ', Printable(AddFromFpcupdeluxe(FpcupdeluxeFile, GivenName)));
          Exit;
        end;
        if LazarusDir = '' then raise EUsage.Create('builds add needs --lazarus <dir> or --fpcupdeluxe <ini file>');
        if Options.DryRun then WriteLn('Save build ', Printable(LazarusDir), ' in ', SettingsFile)
        else
          AddBuildByHand(LazarusDir, ConfigDir, GivenName);
      end
      else if Args[1] = 'remove' then
      begin
        Count(3, 3);
        if Options.DryRun then WriteLn('Remove build ', Printable(Args[2]), ' from ', SettingsFile)
        else if not RemoveBuildByHand(Args[2]) then raise EPkgError.Create('No build added by hand has the name ' + Args[2]);
      end
      else
        raise EUsage.Create('Unknown builds command');
      Exit;
    end;
    Builds := DiscoverBuilds;
    try
      if JSONOutput then
      begin
        Data := TJSONArray.Create;
        for I := 0 to Builds.Count - 1 do Data.Add(TBuild(Builds[I]).ToJSON);
        PrintJSON(Data);
        Exit;
      end;
      Lazarus := 0;
      for I := 0 to Builds.Count - 1 do
      begin
        B := TBuild(Builds[I]);
        WriteLn(Printable(B.ID), '  ', Printable(B.Name));
        if B.Directory <> '' then
        begin
          Inc(Lazarus);
          WriteLn('  Lazarus ', Printable(B.Version), '  ', Printable(B.Directory));
          WriteLn('  config: ', Printable(B.Config));
          WriteLn('  lazbuild: ', Printable(B.Lazbuild));
        end;
        Write('  compiler: ', Printable(B.Compiler), '  ', Printable(B.CompilerVersion));
        if B.CompilerCPU <> '' then Write('  ', Printable(B.CompilerCPU));
        if (B.CompilerCPU <> '') and (B.CompilerOS <> '') then Write('-', Printable(B.CompilerOS));
        WriteLn;
        if B.CompilerConfig <> '' then WriteLn('  fpc.cfg: ', Printable(B.CompilerConfig))
        else if B.Compiler <> '' then WriteLn('  fpc.cfg: none found');
        WriteLn('  found: ', Printable(B.Source));
      end;
      if Lazarus = 0 then
        WriteLn('No Lazarus build was found. Add one with: ', CommandName, ' builds add --lazarus <dir> [--config <dir>] [--name <text>]');
    finally
      Builds.Free;
    end;
  end;

  procedure TCommandLine.ShowEntry(E: TCatalogEntry);
  var
    I: integer;
    P: TCatalogPackage;
    Requirement: TRequirement;
    Lines: TStringList;
    S: string;
  begin
    WriteLn(Printable(E.Title), ' (', Printable(E.Name), ')', E.Mark);
    WriteLn(Printable(E.Summary));
    WriteLn(Printable(E.Identity));
    WriteLn(Printable(E.URL));
    if E.IsApplication then WriteLn('Kind: application. Its package files are mostly copies of other projects''.')
    else if E.Kind <> '' then WriteLn('Kind: ', Printable(E.Kind));
    WriteLn('Release: ', Printable(E.Tag), ' ', Printable(E.Commit));
    WriteLn(E.ScanText);
    if E.ProgramsText <> '' then
    begin
      WriteLn(E.ProgramsText);
      if not E.ProgramsAllNamed then
      begin
        for S in E.ProgramFiles do WriteLn('  ', S);
        if E.Programs > Length(E.ProgramFiles) then WriteLn('  and ', E.Programs - Length(E.ProgramFiles), ' more');
      end;
    end;
    WriteLn('License: ', Printable(E.License));
    if E.Categories <> '' then WriteLn('Categories: ', Printable(string.Join(', ', E.CategoryNames)));
    for I := 0 to E.Packages.Count - 1 do
    begin
      P := TCatalogPackage(E.Packages[I]);
      Write('  ', Printable(P.Name), ' ', Printable(P.Version), '  ', KindName(P.Kind), '  ', Printable(P.Path), '/', Printable(P.Filename));
      if P.Home = phCopy then
        if P.HomeKey <> '' then Write('  (a copy: its home is ', Printable(P.HomeKey), ')')
        else
          Write('  (a copy)');
      WriteLn;
      for Requirement in P.Requires do WriteLn('    requires ', Printable(Requirement.Name), ' ', Printable(Requirement.Minimum));
    end;
    Lines := TStringList.Create;
    try
      E.ResultLines(Lines);
      for S in Lines do WriteLn(Printable(S));
    finally
      Lines.Free;
    end;
  end;

  procedure TCommandLine.Execute;
  var
    Command, S: string;
    I: integer;
    List: TFPList;
    E: TCatalogEntry;
    Data: TJSONArray;
    ObjectData: TJSONObject;
    Info: TTestedInfo;
    Loose: boolean;
    Widgetset, Ref: string;
  begin
    Args := TStringList.Create;
    PackageNames := TStringList.Create;
    try
      Parse;
      Fetcher := THTTPFetcher.Create;
      Engine := TBroker.Create(PackagesRoot, Fetcher);
      Engine.OnLog := @Log;
      Engine.OnConfirmCommands := @ConfirmCommands;
      Engine.OnConfirmSources := @ConfirmSources;
      Engine.OnConfirmReplace := @ConfirmReplace;
      Engine.OnConfirmUnlisted := @ConfirmUnlisted;
      Engine.OnChoosePackages := @ChoosePackages;
      // The question about counting installs is for a person, not for a script.
      if StdinIsTerminal and not JSONOutput then Engine.OnConfirmCount := @ConfirmCount;
      Command := Args[0];
      if Command = 'site' then SiteCommand
      else if Command = 'builds' then BuildsCommand
      else if Command = 'refresh' then
      begin
        Count(1, 1);
        Engine.Refresh(Options.DryRun);
      end
      else if Command = 'report' then
      begin
        Count(1, 1);
        if UnsentResults = 0 then WriteLn('No results are waiting to be sent.')
        else
        begin
          I := Engine.Report(0, Options.DryRun);
          if (I > 0) and not Options.DryRun then raise EPkgError.Create(IntToStr(I) + ' result(s) were not sent and are kept for later.');
        end;
      end
      else if Command = 'list' then
      begin
        Count(1, 1);
        ChooseBuild;
        Engine.LoadCatalog;
        Data := Engine.InstalledJSON(Build);
        if JSONOutput then PrintJSON(Data)
        else
        try
          for I := 0 to Data.Count - 1 do
          begin
            ObjectData := Data.Objects[I];
            Write(Printable(ObjectData.Get('name', '')), ' ', Printable(ObjectData.Get('version', '')), '  ', Printable(ObjectData.Get('file', '')));
            if ObjectData.Get('managed', False) then Write(' [managed]');
            if ObjectData.Get('installed_ide', False) then Write(' [IDE]');
            if ObjectData.Get('unlisted', False) then Write(' [from no catalog]');
            if ObjectData.Get('held', False) then Write(' [held]');
            if ObjectData.Get('withdrawn', False) then Write(' [WITHDRAWN]');
            if ObjectData.Get('removed', False) then Write(' [no longer offered]');
            WriteLn;
          end;
        finally
          Data.Free;
        end;
        Warn;
      end
      else if (Command = 'install') and (FromSource <> '') then
      begin
        Count(1, 1);
        if JSONOutput then raise EUsage.Create('--json does not apply to install --from');
        Engine.LoadCatalog;
        ChooseBuild;
        ConfirmIDE;
        try
          Engine.InstallFrom(FromSource, GivenName, PackageNames, Build, Options);
        finally
          AfterRun;
        end;
      end
      else
      begin
        Engine.LoadCatalog;
        if Command = 'search' then
        begin
          // An application's package files are mostly copies: listed when asked for.
          Engine.Catalog.Applications := AllKinds or (Kind = 'application');
          // With a tested filter, a category or a kind the words may be left out.
          if Tested or (Category <> '') or (Kind <> '') then Count(1, MaxInt)
          else
            Count(2, MaxInt);
          S := '';
          for I := 1 to Args.Count - 1 do S := S + ' ' + Args[I];
          Loose := False;
          Widgetset := '';
          if Tested then
          begin
            ChooseBuild;
            // A build the user named may be asked for its versions.
            if (Build <> nil) and (BuildName <> '') then AskBuild(Build);
            if Build = nil then Build := CompilerBuild(ExeSearch('fpc' + ExeSuffix, GetEnvironmentVariable('PATH')));
            if Build.Directory <> '' then Widgetset := Build.DefaultWidgetset;
          end;
          List := Engine.Catalog.Search(S);
          Data := TJSONArray.Create;
          try
            for I := 0 to List.Count - 1 do
            begin
              E := TCatalogEntry(List[I]);
              if (Category <> '') and not E.InCategory(Category) then Continue;
              // unknown stands for the entries whose site does not say as well.
              if (Kind <> '') and (E.Kind <> Kind) and not ((Kind = 'unknown') and (E.Kind = '')) then Continue;
              if Tested then
              begin
                Info := TestedWith(E, Build, Widgetset);
                if Info.State <> Wanted then Continue;
                if Info.Loose then Loose := True;
              end;
              if JSONOutput then Data.Add(E.ToJSON)
              else
                WriteLn(Printable(E.Name), E.Mark, '  ', Printable(E.Tag), '  ', Printable(E.Summary), '  [', Printable(E.Identity), ']');
            end;
            if JSONOutput then
            begin
              PrintJSON(Data);
              Data := nil;
            end;
            if (Category <> '') and not Engine.Catalog.HasCategory(Category) then
            begin
              WriteLn(StdErr, 'No entry of the catalog has the category "', Printable(Category), '".');
              if Length(Engine.Catalog.CategoryList) > 0 then
                WriteLn(StdErr, 'Its categories: ', Printable(string.Join(', ', Engine.Catalog.CategoryList)), '.');
            end;
            if Loose then WriteLn(StdErr, 'Some entries have no report for exactly these versions. Reports with the same major and minor versions were used for them.');
          finally
            Data.Free;
            List.Free;
          end;
        end
        else if Command = 'show' then
        begin
          Count(2, 2);
          E := FindOne(Args[1], False);
          if JSONOutput then PrintJSON(E.ToJSON)
          else
            ShowEntry(E);
        end
        else if Command = 'install' then
        begin
          Count(2, 2);
          E := EntryAndRelease(Args[1], Ref);
          S := Args[1];
          if Ref <> '' then S := Copy(S, 1, RPos('@', S) - 1);
          // A package's own name asks for that package, not all its entry holds.
          if not SameText(S, E.Name) and (S <> E.Key) and (S <> E.Identity) then Options.Package := S;
          ChooseBuild;
          if JSONOutput and (Ref <> '') then PrintJSON(Engine.ReleasePlan(E, Ref, Build, Options))
          else if JSONOutput then PrintJSON(Engine.InstallPlan(E, Build, Options))
          else
          begin
            ConfirmIDE;
            try
              if Ref <> '' then Engine.InstallRelease(E, Ref, Build, Options)
              else
                Engine.Install(E, Build, Options);
            finally
              AfterRun;
            end;
            Warn;
          end;
        end
        else if Command = 'outdated' then
        begin
          Count(1, 1);
          Data := Engine.Outdated;
          if JSONOutput then PrintJSON(Data)
          else
          try
            for I := 0 to Data.Count - 1 do with Data.Objects[I] do
              begin
                S := '';
                if Get('held', False) then S := '  (held)';
                WriteLn(Printable(Get('name', '')), '  ', Printable(Get('installed_tag', '')), ' -> ', Printable(Get('latest_tag', '')),
                  '  [', Printable(Get('site', '')), '|', Printable(Get('key', '')), ']', S);
              end;
          finally
            Data.Free;
          end;
          Warn;
        end
        else if Command = 'update' then
        begin
          Count(1, 2);
          if (BuildName <> '') or (LazarusDir <> '') or FPCOnly then raise EUsage.Create('update uses the recorded builds for each package');
          S := '';
          if Args.Count = 2 then S := Args[1];
          ConfirmIDE;
          try
            Engine.Update(S, Options);
          finally
            AfterRun;
          end;
          Warn;
        end
        else if Command = 'remove' then
        begin
          Count(2, 2);
          if not FPCOnly then ChooseBuild;
          Engine.Remove(Args[1], Build, FPCOnly, Options.DryRun);
        end
        else if not MoreCommands(Command) then raise EUsage.Create('Unknown command: ' + Command);
      end;
    finally
      Build.Free;
      Engine.Free;
      Fetcher.Free;
      PackageNames.Free;
      Args.Free;
    end;
  end;

var
  CLI: TCommandLine;
begin
  CLI := TCommandLine.Create;
  try
    try
      CLI.Execute;
    except
      on E: EUsage do
      begin
        WriteLn(StdErr, Printable(E.Message, True));
        ExitCode := 2;
      end;
      on E: Exception do
      begin
        WriteLn(StdErr, Printable(E.Message, True));
        ExitCode := 1;
      end;
    end;
  finally
    CLI.Free;
  end;
end.
