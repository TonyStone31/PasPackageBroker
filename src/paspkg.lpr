program paspkg;
{$mode objfpc}{$H+}
uses
  {$ifdef unix}cthreads,{$endif} Classes,
  SysUtils,
  Contnrs,
  fpjson,
  pcCommon,
  pcIndex,
  pcBuilds,
  pcReport,
  pcEngine;

type
  TCommandLine = class
  private
    Args: TStringList;
    Engine: TCompanion;
    Fetcher: THTTPFetcher;
    Build: TBuild;
    JSONOutput, FPCOnly, Yes, AllEntries, SendReport, Tested: boolean;
    Wanted: TTestedState;
    BuildName, LazarusDir, ConfigDir, PackagesRoot, GivenName, FpcupdeluxeFile: string;
    Options: TInstallOptions;
    procedure Parse;
    procedure PrintHelp;
    procedure PrintJSON(Data: TJSONData);
    procedure ChooseBuild;
    procedure ConfirmIDE;
    function ConfirmCommands(Commands: TJSONArray): boolean;
    function ConfirmSources(Items: TJSONArray): boolean;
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
    WriteLn(ProductName);
    WriteLn('Usage: ', CommandName, ' <command> [options]');
    WriteLn('  site add <url> [--all] | site list | site remove <url>');
    WriteLn('  site token <url> <token>   (a token of - is read from standard input)');
    WriteLn('  refresh | search <words> | show <name>');
    WriteLn('  search [<words>] --works | --untested | --fails [--build <name> | --fpc]');
    WriteLn('  builds | builds add --lazarus <dir> [--config <dir>] [--name <text>]');
    WriteLn('  builds add --fpcupdeluxe <ini file> [--name <text>]');
    WriteLn('  builds remove <name>');
    WriteLn('  list [--build <name> | --fpc]');
    WriteLn('  install <name> [--build <name> | --fpc] [--compile] [--install-ide]');
    WriteLn('          [--allow-commands] [--allow-unreviewed] [--widgetset <name>] [--report]');
    WriteLn('  outdated | update [<name>] | remove <name> [--build <name> | --fpc]');
    WriteLn('  report');
    WriteLn('Options: --lazarus <dir> --config <dir> --packages-root <dir>');
    WriteLn('         --json (reading commands and install --dry-run), --dry-run, --yes, --help');
    WriteLn('An ambiguous package can be named as site|key. Quote the value in a shell.');
  end;

  procedure TCommandLine.Parse;
  var
    I, P: integer;
    Token, Key, Value, Command: string;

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
      else if Token = '--dry-run' then Options.DryRun := True
      else if Token = '--compile' then Options.Compile := True
      else if Token = '--install-ide' then Options.InstallIDE := True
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
    if not ((Command = 'site') or (Command = 'refresh') or (Command = 'search') or (Command = 'show') or (Command = 'builds') or
      (Command = 'list') or (Command = 'install') or (Command = 'outdated') or (Command = 'update') or (Command = 'remove') or (Command = 'report')) then
      raise EUsage.Create('Unknown command: ' + Command);
    if FPCOnly and ((BuildName <> '') or (LazarusDir <> '') or (ConfigDir <> '')) then
      raise EUsage.Create('--fpc cannot be combined with Lazarus build options');
    if (BuildName <> '') and (LazarusDir <> '') then raise EUsage.Create('Use --build or --lazarus');
    if (ConfigDir <> '') and (LazarusDir = '') then raise EUsage.Create('--config requires --lazarus');
    if (Options.Compile or Options.InstallIDE) and not ((Command = 'install') or (Command = 'update')) then
      raise EUsage.Create('--compile and --install-ide apply to install and update');
    if (Options.AllowCommands or Options.AllowUnreviewed or SendReport or (Options.Widgetset <> '')) and not ((Command = 'install') or (Command = 'update')) then
      raise EUsage.Create('--allow-commands, --allow-unreviewed, --widgetset and --report apply to install and update');
    if Tested and (Command <> 'search') then raise EUsage.Create('--works, --untested and --fails apply to search');
    if AllEntries and not ((Command = 'site') and (Args.Count > 1) and (Args[1] = 'add')) then raise EUsage.Create('--all applies to site add');
    if ((GivenName <> '') or (FpcupdeluxeFile <> '')) and not ((Command = 'builds') and (Args.Count > 1) and (Args[1] = 'add')) then
      raise EUsage.Create('--name and --fpcupdeluxe apply to builds add');
    if (FpcupdeluxeFile <> '') and (LazarusDir <> '') then raise EUsage.Create('Use --lazarus or --fpcupdeluxe');
    if JSONOutput and not ((Command = 'search') or (Command = 'show') or ((Command = 'builds') and (Args.Count = 1)) or (Command = 'list') or
      (Command = 'outdated') or ((Command = 'install') and Options.DryRun) or ((Command = 'site') and (Args.Count > 1) and (Args[1] = 'list'))) then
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

  { After a compile or IDE install: send its results or say how to. }
  procedure TCommandLine.AfterRun;
  begin
    if Engine.NewResults = 0 then Exit;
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
    S, Token: string;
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
        else if Args[1] = 'add' then AddSite(S, AllEntries)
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
    WriteLn('Release: ', Printable(E.Tag), ' ', Printable(E.Commit));
    WriteLn('License: ', Printable(E.License));
    for I := 0 to E.Packages.Count - 1 do
    begin
      P := TCatalogPackage(E.Packages[I]);
      WriteLn('  ', Printable(P.Name), ' ', Printable(P.Version), '  ', KindName(P.Kind), '  ', Printable(P.Path), '/', Printable(P.Filename));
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
    Widgetset: string;
  begin
    Args := TStringList.Create;
    try
      Parse;
      Fetcher := THTTPFetcher.Create;
      Engine := TCompanion.Create(PackagesRoot, Fetcher);
      Engine.OnLog := @Log;
      Engine.OnConfirmCommands := @ConfirmCommands;
      Engine.OnConfirmSources := @ConfirmSources;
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
            WriteLn;
          end;
        finally
          Data.Free;
        end;
      end
      else
      begin
        Engine.LoadCatalog;
        if Command = 'search' then
        begin
          // With a tested filter the words may be left out.
          if Tested then Count(1, MaxInt)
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
            if Loose then WriteLn(StdErr, 'Some entries have no report for exactly these versions. Reports with the same major and minor versions were used for them.');
          finally
            Data.Free;
            List.Free;
          end;
        end
        else if Command = 'show' then
        begin
          Count(2, 2);
          E := Engine.Catalog.FindEntry(Args[1]);
          if JSONOutput then PrintJSON(E.ToJSON)
          else
            ShowEntry(E);
        end
        else if Command = 'install' then
        begin
          Count(2, 2);
          E := Engine.Catalog.FindEntry(Args[1]);
          // A package's own name asks for that package, not all its entry holds.
          if not SameText(Args[1], E.Name) and (Args[1] <> E.Key) and (Args[1] <> E.Identity) then Options.Package := Args[1];
          ChooseBuild;
          if JSONOutput then PrintJSON(Engine.InstallPlan(E, Build, Options))
          else
          begin
            ConfirmIDE;
            try
              Engine.Install(E, Build, Options);
            finally
              AfterRun;
            end;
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
                WriteLn(Printable(Get('name', '')), '  ', Printable(Get('installed_tag', '')), ' -> ', Printable(Get('latest_tag', '')),
                  '  [', Printable(Get('site', '')), '|', Printable(Get('key', '')), ']');
          finally
            Data.Free;
          end;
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
        end
        else if Command = 'remove' then
        begin
          Count(2, 2);
          if not FPCOnly then ChooseBuild;
          Engine.Remove(Args[1], Build, FPCOnly, Options.DryRun);
        end
        else
          raise EUsage.Create('Unknown command: ' + Command);
      end;
    finally
      Build.Free;
      Engine.Free;
      Fetcher.Free;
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
