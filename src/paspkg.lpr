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
  pcEngine;

type
  TCommandLine = class
  private
    Args: TStringList;
    Engine: TCompanion;
    Fetcher: THTTPFetcher;
    Build: TBuild;
    JSONOutput, FPCOnly, Yes: boolean;
    BuildName, LazarusDir, ConfigDir, PackagesRoot: string;
    Options: TInstallOptions;
    procedure Parse;
    procedure PrintHelp;
    procedure PrintJSON(Data: TJSONData);
    procedure ChooseBuild;
    procedure ConfirmIDE;
    procedure Count(Minimum, Maximum: integer);
  public
    procedure Log(const S: string);
    procedure Execute;
  end;

  procedure TCommandLine.Log(const S: string);
  begin
    WriteLn(S);
  end;

  procedure TCommandLine.PrintHelp;
  begin
    WriteLn(ProductName);
    WriteLn('Usage: ', CommandName, ' <command> [options]');
    WriteLn('  site add <url> | site list | site remove <url>');
    WriteLn('  refresh | search <words> | show <name> | builds');
    WriteLn('  list [--build <name> | --fpc]');
    WriteLn('  install <name> [--build <name> | --fpc] [--compile] [--install-ide]');
    WriteLn('  outdated | update [<name>] | remove <name> [--build <name> | --fpc]');
    WriteLn('Options: --lazarus <dir> --config <dir> --packages-root <dir>');
    WriteLn('         --json (reading commands), --dry-run, --yes, --help');
    WriteLn('An ambiguous package can be named as site|key. Quote the value in a shell.');
  end;

  procedure TCommandLine.Parse;
  var
    I, P: integer;
    Token, Key, Value: string;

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
      if P > 0 then
      begin
        Key := Copy(Token, 1, P - 1);
        Value := Copy(Token, P + 1, MaxInt);
      end;
      if Key = '--build' then BuildName := TakeValue
      else if Key = '--lazarus' then LazarusDir := TakeValue
      else if Key = '--config' then ConfigDir := TakeValue
      else if Key = '--packages-root' then PackagesRoot := TakeValue
      else if Token = '--json' then JSONOutput := True
      else if Token = '--fpc' then FPCOnly := True
      else if Token = '--yes' then Yes := True
      else if Token = '--dry-run' then Options.DryRun := True
      else if Token = '--compile' then Options.Compile := True
      else if Token = '--install-ide' then Options.InstallIDE := True
      else if (Token = '--help') or (Token = '-h') then
      begin
        PrintHelp;
        Halt(0);
      end
      else if (Token <> '') and (Token[1] = '-') then raise EUsage.Create('Unknown option: ' + Token)
      else
        Args.Add(Token);
      Inc(I);
    end;
    if Args.Count = 0 then raise EUsage.Create('A command is required. Use --help.');
    if not ((Args[0] = 'site') or (Args[0] = 'refresh') or (Args[0] = 'search') or (Args[0] = 'show') or (Args[0] = 'builds') or
      (Args[0] = 'list') or (Args[0] = 'install') or (Args[0] = 'outdated') or (Args[0] = 'update') or (Args[0] = 'remove')) then
      raise EUsage.Create('Unknown command: ' + Args[0]);
    if FPCOnly and ((BuildName <> '') or (LazarusDir <> '') or (ConfigDir <> '')) then
      raise EUsage.Create('--fpc cannot be combined with Lazarus build options');
    if (BuildName <> '') and (LazarusDir <> '') then raise EUsage.Create('Use --build or --lazarus');
    if (ConfigDir <> '') and (LazarusDir = '') then raise EUsage.Create('--config requires --lazarus');
    if (Options.Compile or Options.InstallIDE) and not ((Args[0] = 'install') or (Args[0] = 'update')) then
      raise EUsage.Create('--compile and --install-ide apply to install and update');
    if JSONOutput and not ((Args[0] = 'search') or (Args[0] = 'show') or (Args[0] = 'builds') or (Args[0] = 'list') or (Args[0] = 'outdated') or
      ((Args[0] = 'site') and (Args.Count > 1) and (Args[1] = 'list'))) then
      raise EUsage.Create('--json applies to reading commands');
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

  procedure TCommandLine.Execute;
  var
    Command, S: string;
    Sites: TStringList;
    I, N: integer;
    List: TFPList;
    E: TCatalogEntry;
    P: TCatalogPackage;
    Requirement: TRequirement;
    Data: TJSONArray;
    ObjectData: TJSONObject;
    Builds: TObjectList;
  begin
    Args := TStringList.Create;
    try
      Parse;
      Fetcher := THTTPFetcher.Create;
      Engine := TCompanion.Create(PackagesRoot, Fetcher);
      Engine.OnLog := @Log;
      Command := Args[0];
      if Command = 'site' then
      begin
        Count(2, 3);
        Sites := LoadSites;
        try
          if Args[1] = 'list' then
          begin
            Count(2, 2);
            Data := TJSONArray.Create;
            for S in Sites do if JSONOutput then Data.Add(S)
              else
                WriteLn(S);
            if JSONOutput then PrintJSON(Data)
            else
              Data.Free;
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
            if Options.DryRun then WriteLn('Save site list: ', Sites.CommaText)
            else
              SaveSites(Sites);
          end;
        finally
          Sites.Free;
        end;
      end
      else if Command = 'refresh' then
      begin
        Count(1, 1);
        Engine.Refresh(Options.DryRun);
      end
      else if Command = 'builds' then
      begin
        Count(1, 1);
        Builds := DiscoverBuilds;
        Data := TJSONArray.Create;
        try
          for I := 0 to Builds.Count - 1 do
          begin
            ObjectData := TBuild(Builds[I]).ToJSON;
            if JSONOutput then Data.Add(ObjectData)
            else
            begin
              WriteLn(ObjectData.Get('id', ''), '  ', ObjectData.Get('name', ''));
              WriteLn('  Lazarus ', ObjectData.Get('version', ''), '  ', ObjectData.Get('directory', ''));
              WriteLn('  config: ', ObjectData.Get('config', ''));
              WriteLn('  lazbuild: ', ObjectData.Get('lazbuild', ''));
              WriteLn('  compiler: ', ObjectData.Get('compiler', ''), '  ', ObjectData.Get('compiler_version', ''));
              ObjectData.Free;
            end;
          end;
          if JSONOutput then
          begin
            PrintJSON(Data);
            Data := nil;
          end;
        finally
          Data.Free;
          Builds.Free;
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
            Write(ObjectData.Get('name', ''), ' ', ObjectData.Get('version', ''), '  ', ObjectData.Get('file', ''));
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
          Count(2, MaxInt);
          S := Args[1];
          for I := 2 to Args.Count - 1 do S := S + ' ' + Args[I];
          List := Engine.Catalog.Search(S);
          Data := TJSONArray.Create;
          try
            for I := 0 to List.Count - 1 do
            begin
              E := TCatalogEntry(List[I]);
              if JSONOutput then Data.Add(E.ToJSON)
              else
                WriteLn(E.Name, '  ', E.Tag, '  ', E.Summary, '  [', E.Identity, ']');
            end;
            if JSONOutput then
            begin
              PrintJSON(Data);
              Data := nil;
            end;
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
          begin
            WriteLn(E.Title, ' (', E.Name, ')');
            WriteLn(E.Summary);
            WriteLn(E.Identity);
            WriteLn(E.URL);
            WriteLn('Release: ', E.Tag, ' ', E.Commit);
            WriteLn('License: ', E.License);
            for I := 0 to E.Packages.Count - 1 do
            begin
              P := TCatalogPackage(E.Packages[I]);
              WriteLn('  ', P.Name, ' ', P.Version, ' kind=', P.Kind, '  ', P.Path, '/', P.Filename);
              for Requirement in P.Requires do WriteLn('    requires ', Requirement.Name, ' ', Requirement.Minimum);
            end;
          end;
        end
        else if Command = 'install' then
        begin
          Count(2, 2);
          E := Engine.Catalog.FindEntry(Args[1]);
          // A package's own name asks for that package, not all its entry holds.
          if not SameText(Args[1], E.Name) and (Args[1] <> E.Key) and (Args[1] <> E.Identity) then Options.Package := Args[1];
          ChooseBuild;
          ConfirmIDE;
          Engine.Install(E, Build, Options);
        end
        else if Command = 'outdated' then
        begin
          Count(1, 1);
          Data := Engine.Outdated;
          if JSONOutput then PrintJSON(Data)
          else
          try
            for I := 0 to Data.Count - 1 do with Data.Objects[I] do
                WriteLn(Get('name', ''), '  ', Get('installed_tag', ''), ' -> ', Get('latest_tag', ''), '  [', Get('site', ''), '|', Get('key', ''), ']');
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
          Engine.Update(S, Options);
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
        WriteLn(StdErr, E.Message);
        ExitCode := 2;
      end;
      on E: Exception do
      begin
        WriteLn(StdErr, E.Message);
        ExitCode := 1;
      end;
    end;
  finally
    CLI.Free;
  end;
end.
