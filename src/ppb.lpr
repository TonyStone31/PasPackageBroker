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
  pcCare,
  pcStrings,
  gettext;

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
    // --allow-unsigned: the site is used without a signing key.
    AllowUnsigned: boolean;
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
    WriteLn(Format(rsHelpUsage, [CommandName]));
    WriteLn(Format(rsHelpCommands, [PortfolioFileName]));
    WriteLn(rsHelpOptions);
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
        if I > ParamCount then raise EUsage.CreateFmt(rsMissingValue, [Key]);
        Result := ParamStr(I);
      end;
      if Result = '' then raise EUsage.CreateFmt(rsEmptyValue, [Key]);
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
        if Tested then raise EUsage.Create(rsUseOneTestedFilter);
        Tested := True;
        if Token = '--works' then Wanted := tsWorks
        else if Token = '--fails' then Wanted := tsFails
        else
          Wanted := tsUntested;
      end
      else if Token = '--report' then SendReport := True
      else if Token = '--allow-commands' then Options.AllowCommands := True
      else if Token = '--allow-unreviewed' then Options.AllowUnreviewed := True
      else if Token = '--allow-unsigned' then AllowUnsigned := True
      else if Token = '--allow-expired' then Options.AllowExpired := True
      else if Token = '--replace-links' then Options.ReplaceLinks := True
      else if Key = '--provider' then
      begin
        Token := TakeValue;
        if (Pos('=', Token) < 2) or (Pos('=', Token) = Length(Token)) then raise EUsage.Create(rsProviderTakes);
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
      else if (Length(Token) > 1) and (Token[1] = '-') then raise EUsage.CreateFmt(rsUnknownOption, [Token])
      else
        Args.Add(Token);
      Inc(I);
    end;
    // No command, or "help", shows what there is.
    if (Args.Count = 0) or (Args[0] = 'help') then
    begin
      if Args.Count > 0 then
      begin
        PrintHelp;
        Halt(0);
      end;
      WriteLn(StdErr, rsCommandRequired);
      // The message stays ahead of the help when both go to one file.
      Flush(StdErr);
      PrintHelp;
      Halt(2);
    end;
    Command := Args[0];
    if Pos(' ' + Command + ' ', ' site refresh search show builds list install outdated update remove report audit versions hold unhold rollback ' +
      'portfolio which clean doctor config providers ') = 0 then raise EUsage.CreateFmt(rsUnknownCommand, [Command]);
    // What a command does to a build: install, update and an install from a portfolio.
    Installs := (Command = 'install') or (Command = 'update') or ((Command = 'portfolio') and (Args.Count > 1) and (Args[1] = 'install'));
    if FPCOnly and ((BuildName <> '') or (LazarusDir <> '') or (ConfigDir <> '')) then
      raise EUsage.Create(rsFpcNotWithBuild);
    if (BuildName <> '') and (LazarusDir <> '') then raise EUsage.Create(rsUseBuildOrLazarus);
    if (ConfigDir <> '') and (LazarusDir = '') then raise EUsage.Create(rsConfigNeedsLazarus);
    if (Options.Compile or Options.InstallIDE) and not Installs then
      raise EUsage.Create(rsCompileApplies);
    if (Options.ReplaceLinks or (Options.Providers <> '')) and not Installs then
      raise EUsage.Create(rsReplaceLinksApplies);
    if (Options.AllowCommands or Options.AllowUnreviewed or SendReport or (Options.Widgetset <> '')) and not Installs then
      raise EUsage.Create(rsAllowCommandsApplies);
    if Options.AllowWithdrawn and not ((Command = 'portfolio') and (Args.Count > 1) and (Args[1] = 'install')) then
      raise EUsage.Create(rsAllowWithdrawnApplies);
    if ((FromSource <> '') or Options.AllowUnlisted or (PackageNames.Count > 0)) and (Command <> 'install') then
      raise EUsage.Create(rsFromApplies);
    if ((PackageNames.Count > 0) or Options.AllowUnlisted) and (FromSource = '') then raise EUsage.Create(rsPackageNeedsFrom);
    if AllVersions and (Command <> 'clean') then raise EUsage.Create(rsAllVersionsApplies);
    if (PortfolioFile <> '') and (Command <> 'portfolio') then raise EUsage.Create(rsFileApplies);
    if Tested and (Command <> 'search') then raise EUsage.Create(rsTestedFilterApplies);
    if (Category <> '') and (Command <> 'search') then raise EUsage.Create(rsCategoryApplies);
    if ((Kind <> '') or AllKinds) and (Command <> 'search') then raise EUsage.Create(rsKindApplies);
    if (Kind <> '') and AllKinds then raise EUsage.Create(rsUseKindOrAllKinds);
    if (Kind <> '') and (Pos(' ' + Kind + ' ', ' package library application other unknown ') = 0) then
      raise EUsage.Create(rsKindTakes);
    if AllEntries and not ((Command = 'site') and (Args.Count > 1) and (Args[1] = 'add')) then raise EUsage.Create(rsAllApplies);
    if (GivenKey <> '') and not ((Command = 'site') and (Args.Count > 1) and (Args[1] = 'add')) then raise EUsage.Create(rsKeyApplies);
    if AllowUnsigned and not ((Command = 'site') and (Args.Count > 1) and (Args[1] = 'add')) then raise EUsage.Create(rsAllowUnsignedApplies);
    if Options.AllowExpired and not (Installs or ((Command = 'site') and (Args.Count > 1) and (Args[1] = 'add'))) then
      raise EUsage.Create(rsAllowExpiredApplies);
    if (GivenKey <> '') and not IsSiteKey(GivenKey) then raise EUsage.Create(rsKeyTakes);
    if (GivenName <> '') and not (((Command = 'builds') and (Args.Count > 1) and (Args[1] = 'add')) or ((Command = 'install') and (FromSource <> ''))) then
      raise EUsage.Create(rsNameApplies);
    if (FpcupdeluxeFile <> '') and not ((Command = 'builds') and (Args.Count > 1) and (Args[1] = 'add')) then
      raise EUsage.Create(rsFpcupdeluxeApplies);
    if (FpcupdeluxeFile <> '') and (LazarusDir <> '') then raise EUsage.Create(rsUseLazarusOrFpcupdeluxe);
    if JSONOutput and not ((Command = 'search') or (Command = 'show') or ((Command = 'builds') and (Args.Count = 1)) or (Command = 'list') or
      (Command = 'outdated') or ((Command = 'install') and Options.DryRun and (FromSource = '')) or ((Command = 'site') and (Args.Count > 1) and (Args[1] = 'list')) or
      (Command = 'audit') or (Command = 'versions') or (Command = 'which') or (Command = 'doctor') or (Command = 'clean') or (Command = 'config') or
      ((Command = 'providers') and (Args.Count = 1)) or ((Command = 'portfolio') and (Args.Count > 1) and (Args[1] = 'check'))) then
      raise EUsage.Create(rsJSONApplies);
  end;

  procedure TCommandLine.Count(Minimum, Maximum: integer);
  begin
    if (Args.Count < Minimum) or (Args.Count > Maximum) then raise EUsage.Create(rsWrongArgumentCount);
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
      if N <> 1 then raise EUsage.Create(rsChooseOneBuild);
      if Candidate.Directory = '' then
      begin
        FPCOnly := True;
        Exit;
      end;
      Build := TBuild(Builds.Extract(Candidate));
      // A build nobody named: say which one it is before anything in it runs.
      if BuildName = '' then
        WriteLn(StdErr, Format(rsUsingBuild, [Printable(Build.Name), Printable(Build.Directory), Printable(Build.Source)]));
    finally
      Builds.Free;
    end;
  end;

  procedure TCommandLine.ConfirmIDE;
  var
    Answer: string;
  begin
    if not Options.InstallIDE or Options.DryRun or Yes then Exit;
    Write(rsAskRebuildIDE);
    ReadLn(Answer);
    if not SameText(Trim(Answer), 'y') and not SameText(Trim(Answer), 'yes') then raise EPkgError.Create(rsIDERebuildCanceled);
  end;

  { The engine has printed the commands.  --yes does not answer this. }
  function TCommandLine.ConfirmCommands(Commands: TJSONArray): boolean;
  var
    Answer: string;
    I, N: integer;
  begin
    N := 0;
    for I := 0 to Commands.Count - 1 do if Commands.Objects[I].Get('consent', False) then Inc(N);
    if N = 1 then Write(rsAskOneBuildCommand)
    else
      Write(Format(rsAskBuildCommands, [N]));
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
    if Items.Count = 1 then Write(rsAskOneSource)
    else
      Write(Format(rsAskSources, [Items.Count]));
    Answer := '';
    if not EOF(Input) then ReadLn(Answer);
    WriteLn;
    Result := SameText(Trim(Answer), 'y') or SameText(Trim(Answer), 'yes');
  end;

  { The engine has named the package, its version and where it is linked from.  --yes does not answer this. }
  function TCommandLine.ConfirmReplace(Item: TJSONObject): boolean;
  begin
    Write(Format(rsAskReplace, [Printable(Item.Get('package', ''))]));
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
          Line := CommandName + ' show ' + Name;
          if A.Candidates.Count = 2 then WriteLn(StdErr, Format(rsTakingOneOther, [Printable(Taken.Name), Printable(Taken.Key), Reason, Line]))
          else
            WriteLn(StdErr, Format(rsTakingOthers, [Printable(Taken.Name), Printable(Taken.Key), Reason, A.Candidates.Count - 1, Line]));
          Exit(Taken);
        end;
        if Taken <> nil then A.Candidates.Move(A.Candidates.IndexOf(Taken), 0);
        Text := Format(rsEntriesAnswerTo, [A.Candidates.Count, Name]);
        for I := 0 to A.Candidates.Count - 1 do
        begin
          if I = 20 then
          begin
            Text := Text + LineEnding + '  ' + Format(rsAndMoreCount, [A.Candidates.Count - 20]);
            Break;
          end;
          E := TCatalogEntry(A.Candidates[I]);
          Line := '  ' + E.Key + '  ' + E.Name + '  ' + Format(rsCandidateStars, [E.Stars]);
          if E.Offered then Line := Line + '  ' + rsCandidateReviewed
          else
            Line := Line + '  ' + rsCandidateNotReviewed;
          if Build <> nil then
            case TestedWith(E, Build, Widgetset).State of
              tsWorks: Line := Line + '  ' + Format(rsCandidateWorksWith, [Build.Name]);
              tsFails: Line := Line + '  ' + Format(rsCandidateFailsWith, [Build.Name]);
              else
                Line := Line + '  ' + Format(rsCandidateNotTestedWith, [Build.Name]);
            end;
          Text := Text + LineEnding + Line + '  [' + E.Site + ']';
        end;
        if Taken <> nil then Text := Text + LineEnding + Format(rsInstallTakesFirst, [Name, Reason]);
        Text := Text + LineEnding + Format(rsNameByKey, [CommandName + ' ' + Args[0] + ' ' + TCatalogEntry(A.Candidates[0]).Key]);
        for I := 1 to A.Candidates.Count - 1 do
          if TCatalogEntry(A.Candidates[I]).Key = TCatalogEntry(A.Candidates[0]).Key then
            Text := Text + LineEnding + Format(rsSameKeyTwoSites, [TCatalogEntry(A.Candidates[0]).Identity]);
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
    Write(rsAskUnlisted);
    Result := Answered;
  end;

  function TCommandLine.ChoosePackages(Names: TStrings): boolean;
  var
    I, N: integer;
    Answer, Part: string;
    Chosen: TStringList;
  begin
    for I := 0 to Names.Count - 1 do WriteLn('  ', I + 1, '  ', Printable(Names[I]));
    Write(rsAskWhichPackages);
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
    Write(rsAskCount);
    Result := Answered;
    if Result then WriteLn(Format(rsCountedNow, [CommandName + ' config count-installs off']))
    else
      WriteLn(Format(rsNotCounted, [CommandName + ' config count-installs on']));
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
        if Ref = '' then raise EUsage.Create(rsNameRefAfterAt);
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
      if Args[1] <> 'save' then raise EUsage.Create(rsFileDashApplies);
    end
    else
      Filename := ExpandFileName(Filename);
    if Args[1] = 'init' then
    begin
      Count(2, 2);
      if Options.DryRun then WriteLn(Format(rsDryWrite, [Printable(Filename)]))
      else
      begin
        PortfolioInit(Filename);
        WriteLn(Format(rsWrotePortfolio, [Printable(Filename), CommandName + ' portfolio add <name>']));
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
      if Options.DryRun then WriteLn(Format(rsDryRecord, [Printable(E.Name), Printable(Filename)]))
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
        if Bad = 0 then WriteLn(Format(rsInStep, [Printable(Filename)]))
        else
          WriteLn(Format(rsNotInStep, [Bad, Rows.Count, CommandName + ' portfolio install']));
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
        else if Options.DryRun then WriteLn(Format(rsDryWrite, [Printable(Filename)]))
        else
        begin
          WriteText(Filename, Text);
          WriteLn(Format(rsWrotePortfolioSave, [Printable(Filename), CommandName + ' portfolio install']));
        end;
        for I := 0 to Left.Count - 1 do WriteLn(StdErr, Format(rsLeftOutOfPortfolio, [Printable(Left[I])]));
      finally
        Left.Free;
      end;
    end
    else
      raise EUsage.Create(rsUnknownPortfolioCommand);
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
        if Rows.Count = 0 then WriteLn(rsAuditClean);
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
            if not Get('installable', False) then Text := Text + '  ' + rsVersionNotInstallable
            else
              Text := Text + '  ' + rsVersionInstallable;
            if Get('latest', False) then Text := Text + '  ' + rsVersionLatest;
            if Get('installed', False) then Text := Text + '  ' + rsVersionOnDisk;
            if Get('withdrawn', False) then Text := Text + '  ' + Format(rsVersionWithdrawn, [Get('withdrawn_note', '')]);
            WriteLn(Printable(Get('tag', '')), '  ', Printable(Copy(Get('released', ''), 1, 10)), '  ', Copy(Get('commit', ''), 1, 12), Printable(Text));
          end;
        if Rows.Count = 0 then WriteLn(Format(rsNoRelease, [Printable(E.Name)]))
        else
          WriteLn(Format(rsInstallOneWith, [CommandName + ' install ' + Printable(E.Name)]));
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
            if Objects['entry'].Get('offered', True) then Text := rsUnitInPackage
            else
              Text := rsUnitInPackageUnreviewed;
            WriteLn(Format(Text, [Printable(Get('unit', '')), Printable(Get('package', '')), Printable(Objects['entry'].Get('name', ''))]), '  [',
              Printable(Get('site', '')), '|', Printable(Objects['entry'].Get('key', '')), ']');
          end;
        if Rows.Count = 0 then WriteLn(Format(rsNoUnitNamed, [Printable(Args[1])]));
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
        if Bad = 0 then WriteLn(rsNoProblem)
        else if Bad = 1 then WriteLn(rsOneProblem)
        else
          WriteLn(Format(rsProblems, [Bad]));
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
        if Args[1] <> 'count-installs' then raise EUsage.CreateFmt(rsSettingIs, ['count-installs']);
        if Args.Count = 3 then
        begin
          if Options.DryRun then WriteLn(Format(rsDrySaveSetting, ['count-installs ' + Printable(Args[2]), SettingsFile]))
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
      if (Args.Count > 1) and (Args[1] <> 'forget') then raise EUsage.Create(rsUnknownProvidersCommand);
      if Args.Count = 2 then raise EUsage.CreateFmt(rsNameThePackage, ['providers forget <package>']);
      ChooseBuild;
      Left := SavedProviders(Build);
      try
        if Args.Count = 3 then
        begin
          if Left.IndexOfName(LowerCase(Args[2])) < 0 then
            WriteLn(Format(rsNoProjectChosenFor, [Printable(Args[2])]))
          else if Options.DryRun then WriteLn(Format(rsDryForgetProvider, [Printable(Args[2]), SettingsFile]))
          else
          begin
            SaveProvider(Build, Args[2], '');
            WriteLn(Format(rsForgotProvider, [Printable(Left.Values[LowerCase(Args[2])]), Printable(Args[2])]));
          end;
        end
        else if JSONOutput then
        begin
          Answer := TJSONObject.Create;
          for I := 0 to Left.Count - 1 do Answer.Add(Left.Names[I], Left.ValueFromIndex[I]);
          PrintJSON(Answer);
        end
        else if Left.Count = 0 then WriteLn(rsNoProviderSaved)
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
      WriteLn(Format(rsReportCanBeSent, [CommandName + ' report']));
      Exit;
    end;
    try
      Engine.Report(Engine.NewResults, False);
    except
      on E: Exception do WriteLn(Format(rsReportNotSent, [Printable(E.Message)]));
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
            if SiteWantsAll(S) then Write('  ', rsSiteAllEntries);
            if SiteToken(S) <> '' then Write('  ', rsSiteTokenStored);
            if SiteKey(S) <> '' then Write('  ', Format(rsSiteKey, [KeyFingerprint(SiteKey(S))]))
            else
              Write('  ', rsSiteNoKey);
            if SiteAllowsUnsigned(S) then Write('  ', rsSiteUnsignedAllowed);
            if SiteAllowsExpired(S) then Write('  ', rsSiteExpiredAllowed);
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
        if Token = '' then raise EUsage.Create(rsTokenEmpty);
        for C in Token do if Ord(C) <= 32 then raise EUsage.Create(rsTokenHasSpace);
        if not TokenAllowed(S) then raise EPkgError.CreateFmt(rsTokenHttpsOnly, [S]);
        if SiteWarning(S) <> '' then WriteLn(Printable(SiteWarning(S)));
        // The token itself is never printed.
        if Options.DryRun then WriteLn(Format(rsDrySaveToken, [Printable(S), SettingsFile]))
        else
        begin
          SetSiteToken(S, Token);
          WriteLn(Format(rsTokenStored, [Printable(S), SettingsFile]));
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
          raise EUsage.Create(rsUnknownSiteCommand);
        if (Args[1] = 'add') and (SiteWarning(S) <> '') then WriteLn(Printable(SiteWarning(S)));
        if Options.DryRun then WriteLn(Format(rsDrySaveSites, [Printable(Sites.CommaText)]))
        else if Args[1] = 'add' then
        begin
          // The key is kept now, and every index of the site is checked against it.
          if GivenKey <> '' then Token := CleanKey(GivenKey)
          else if SiteKey(S) <> '' then Token := ''
          else
          begin
            Token := FetchSiteKey(S, Fetcher, Problem);
            if (Token = '') and AllowUnsigned then WriteLn(Printable(Problem), ' ', rsUsedWithoutKey)
            else if Token = '' then WriteLn(Printable(Problem), ' ', rsKeyAskedAgain);
          end;
          AddSite(S, AllEntries, Token);
          // Given again with site add, as --all is: left out, they are off.
          SetSiteAllowsUnsigned(S, AllowUnsigned);
          SetSiteAllowsExpired(S, Options.AllowExpired);
          if SiteKey(S) <> '' then WriteLn(Format(rsSigningKeyOf, [Printable(S), KeyFingerprint(SiteKey(S))]));
          if Options.AllowExpired then WriteLn(rsSiteAllowsExpired);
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
          if Options.DryRun then WriteLn(Format(rsDrySaveIniBuild, [Printable(FpcupdeluxeFile), SettingsFile]))
          else
            WriteLn(Format(rsAddedBuild, [Printable(AddFromFpcupdeluxe(FpcupdeluxeFile, GivenName))]));
          Exit;
        end;
        if LazarusDir = '' then raise EUsage.Create(rsBuildsAddNeeds);
        if Options.DryRun then WriteLn(Format(rsDrySaveBuild, [Printable(LazarusDir), SettingsFile]))
        else
          AddBuildByHand(LazarusDir, ConfigDir, GivenName);
      end
      else if Args[1] = 'remove' then
      begin
        Count(3, 3);
        if Options.DryRun then WriteLn(Format(rsDryRemoveBuild, [Printable(Args[2]), SettingsFile]))
        else if not RemoveBuildByHand(Args[2]) then raise EPkgError.CreateFmt(rsNoBuildByHand, [Args[2]]);
      end
      else
        raise EUsage.Create(rsUnknownBuildsCommand);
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
          WriteLn('  ', Format(rsBuildConfig, [Printable(B.Config)]));
          WriteLn('  lazbuild: ', Printable(B.Lazbuild));
        end;
        Write('  ', Format(rsBuildCompiler, [Printable(B.Compiler)]), '  ', Printable(B.CompilerVersion));
        if B.CompilerCPU <> '' then Write('  ', Printable(B.CompilerCPU));
        if (B.CompilerCPU <> '') and (B.CompilerOS <> '') then Write('-', Printable(B.CompilerOS));
        WriteLn;
        if B.CompilerConfig <> '' then WriteLn('  fpc.cfg: ', Printable(B.CompilerConfig))
        else if B.Compiler <> '' then WriteLn('  fpc.cfg: ', rsNoneFound);
        WriteLn('  ', Format(rsBuildFound, [Printable(B.Source)]));
      end;
      if Lazarus = 0 then
        WriteLn(Format(rsNoBuildAddOne, [CommandName + ' builds add --lazarus <dir> [--config <dir>] [--name <text>]']));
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
    if E.IsApplication then WriteLn(rsShowKindApplication)
    else if E.Kind <> '' then WriteLn(Format(rsShowKind, [Printable(E.Kind)]));
    WriteLn(Format(rsShowRelease, [Printable(E.Tag), Printable(E.Commit)]));
    WriteLn(E.ScanText);
    if E.ProgramsText <> '' then
    begin
      WriteLn(E.ProgramsText);
      if not E.ProgramsAllNamed then
      begin
        for S in E.ProgramFiles do WriteLn('  ', S);
        if E.Programs > Length(E.ProgramFiles) then WriteLn('  ', Format(rsAndMoreCount, [E.Programs - Length(E.ProgramFiles)]));
      end;
    end;
    WriteLn(Format(rsShowLicense, [Printable(E.License)]));
    if E.Categories <> '' then WriteLn(Format(rsShowCategories, [Printable(string.Join(', ', E.CategoryNames))]));
    for I := 0 to E.Packages.Count - 1 do
    begin
      P := TCatalogPackage(E.Packages[I]);
      Write('  ', Printable(P.Name), ' ', Printable(P.Version), '  ', KindName(P.Kind), '  ', Printable(P.Path), '/', Printable(P.Filename));
      if P.Home = phCopy then
        if P.HomeKey <> '' then Write('  ', Format(rsShowCopyHome, [Printable(P.HomeKey)]))
        else
          Write('  ', rsShowCopy);
      WriteLn;
      for Requirement in P.Requires do WriteLn('    ', Format(rsShowRequires, [Printable(Requirement.Name), Printable(Requirement.Minimum)]));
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
        if UnsentResults = 0 then WriteLn(rsNoResultsWaiting)
        else
        begin
          I := Engine.Report(0, Options.DryRun);
          if (I = 1) and not Options.DryRun then raise EPkgError.Create(rsOneResultNotSent)
          else if (I > 1) and not Options.DryRun then raise EPkgError.CreateFmt(rsResultsNotSent, [I]);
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
            if ObjectData.Get('managed', False) then Write(' ', rsTagManaged);
            if ObjectData.Get('installed_ide', False) then Write(' ', rsTagIDE);
            if ObjectData.Get('unlisted', False) then Write(' ', rsTagUnlisted);
            if ObjectData.Get('held', False) then Write(' ', rsTagHeld);
            if ObjectData.Get('withdrawn', False) then Write(' ', rsTagWithdrawn);
            if ObjectData.Get('removed', False) then Write(' ', rsTagRemoved);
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
        if JSONOutput then raise EUsage.Create(rsJSONNotInstallFrom);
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
              WriteLn(StdErr, Format(rsNoCategory, [Printable(Category)]));
              if Length(Engine.Catalog.CategoryList) > 0 then
                WriteLn(StdErr, Format(rsItsCategories, [Printable(string.Join(', ', Engine.Catalog.CategoryList))]));
            end;
            if Loose then WriteLn(StdErr, rsLooseReports);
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
                if Get('held', False) then S := '  ' + rsOutdatedHeld;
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
          if (BuildName <> '') or (LazarusDir <> '') or FPCOnly then raise EUsage.Create(rsUpdateUsesRecorded);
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
        else if not MoreCommands(Command) then raise EUsage.CreateFmt(rsUnknownCommand, [Command]);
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
  // A translation of the messages: languages/ppb.<language>.mo beside the program, when there is one.
  TranslateResourceStrings(ExtractFilePath(ParamStr(0)) + 'languages' + PathDelim + CommandName + '.%s.mo');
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
