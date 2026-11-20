{ PasPackageBroker
  Copyright (C) 2026 Tony Stone
  SPDX-License-Identifier: 0BSD (the text is in the file LICENSE) }

unit pcCare;
{$mode objfpc}{$H+}

{ Looking after the program's own folders: clean removes what nothing
  needs any more, doctor says what is in order and what is not. }

interface

uses Classes, SysUtils, Contnrs, fpjson, pcCommon, pcIndex, pcBuilds, pcEngine;

const
  // An index older than this many days gets a warning from doctor.
  IndexOldDays = 30;

{ Removes release folders that no build uses and no rollback needs,
  leftovers of interrupted work, stale locks, cached indexes of sites
  that are gone and kept answers of programs that are gone.  AllVersions
  also removes the releases kept for a rollback.  A dry run removes
  nothing.  The answer has items (kind, path, bytes) and bytes. }
function Clean(Engine: TBroker; DryRun, AllVersions: boolean): TJSONObject;
{ One object per thing looked at: area, subject, state (ok, warning,
  problem), text and advice. }
function Doctor(Engine: TBroker): TJSONArray;
{ A size for people: bytes, KB, MB or GB. }
function SizeText(Bytes: int64): string;

implementation

uses DateUtils, StrUtils, pcReport, pcStrings, jsonparser {$ifdef unix}, BaseUnix{$endif};

function SizeText(Bytes: int64): string;
begin
  if Bytes < 1024 then Result := Format(rsSizeBytes, [Bytes])
  else if Bytes < 1024 * 1024 then Result := Format(rsSizeKB, [FormatFloat('0.0', Bytes / 1024)])
  else if Bytes < int64(1024) * 1024 * 1024 then Result := Format(rsSizeMB, [FormatFloat('0.0', Bytes / (1024 * 1024))])
  else
    Result := Format(rsSizeGB, [FormatFloat('0.00', Bytes / (int64(1024) * 1024 * 1024))]);
end;

function FileBytes(const Filename: string): int64;
var
  Rec: TSearchRec;
begin
  Result := 0;
  if FindFirst(Filename, faAnyFile, Rec) = 0 then
  begin
    Result := Rec.Size;
    FindClose(Rec);
  end;
end;

{ Seconds since a file or folder was changed, or -1 when it is not there. }
function AgeSeconds(const Path: string): int64;
var
  Rec: TSearchRec;
begin
  Result := -1;
  if FindFirst(ExcludeTrailingPathDelimiter(Path), faAnyFile, Rec) = 0 then
  begin
    Result := SecondsBetween(Now, Rec.TimeStamp);
    FindClose(Rec);
  end;
end;

function Clean(Engine: TBroker; DryRun, AllVersions: boolean): TJSONObject;
var
  Items: TJSONArray;
  Total: int64;
  Builds: TObjectList;
  Sites, Wanted: TStringList;
  Names, Versions, Rec: TSearchRec;
  Base, Folder, S: string;
  D: TJSONData;
  O: TJSONObject;
  Owner: int64;
  N, Before: integer;
  Unused: boolean;

// Kind is the item's code, Line the log line for it (path, size).
  procedure Drop(const Kind, Line, Path: string; IsFolder: boolean);
  var
    Bytes: int64;
  begin
    if IsFolder then Bytes := FolderSize(Path)
    else
      Bytes := FileBytes(Path);
    Items.Add(TJSONObject.Create(['kind', Kind, 'path', Path, 'bytes', Bytes]));
    Inc(Total, Bytes);
    Engine.Log(Format(Line, [Path, SizeText(Bytes)]));
    if DryRun then Exit;
    if IsFolder then DeleteTree(Path)
    else
      DeleteFile(Path);
  end;

  // Files a write left behind when the program was stopped in the middle.
  procedure Leftovers(const Dir: string);
  var
    R: TSearchRec;
  begin
    if FindFirst(Dir + PathDelim + '.write-*.tmp', faAnyFile, R) <> 0 then Exit;
    try
      repeat
        if (R.Attr and faDirectory = 0) and (SecondsBetween(Now, R.TimeStamp) > 60) then Drop('leftover file', rsRemoveLeftoverFile, Dir + PathDelim + R.Name, False);
      until FindNext(R) <> 0;
    finally
      FindClose(R);
    end;
  end;

begin
  Items := TJSONArray.Create;
  Result := TJSONObject.Create(['items', Items, 'dry_run', DryRun]);
  Total := 0;
  try
    // A package lock whose program is gone.  One that is alive stops the clean below.
    if DirectoryExists(Engine.LockFolder) then
    begin
      Owner := LockOwner(Engine.LockFolder);
      if (Owner > 0) and not ProcessAlive(Owner) then
      begin
        Items.Add(TJSONObject.Create(['kind', 'stale lock', 'path', Engine.LockFolder, 'bytes', 0]));
        Engine.Log(Format(rsRemoveStaleLockOfGone, [Engine.LockFolder, Owner]));
        if not DryRun then DropLock(Engine.LockFolder);
      end
      else if DryRun then
        if Owner > 0 then Engine.Log(Format(rsPackageLockHeldBy, [Owner, Engine.LockFolder]))
        else
          Engine.Log(Format(rsPackageLockHeld, [Engine.LockFolder]));
    end;
    if DirectoryExists(StateLockFolder) and (AgeSeconds(StateLockFolder) > 60) then
    begin
      Items.Add(TJSONObject.Create(['kind', 'stale lock', 'path', StateLockFolder, 'bytes', 0]));
      Engine.Log(Format(rsRemoveStaleLock, [StateLockFolder]));
      if not DryRun then RemoveDir(StateLockFolder);
    end;
    Builds := nil;
    Engine.BeginMutation(DryRun);
    try
      Builds := Engine.KnownBuildsWithManifests;
      if FindFirst(Engine.Store.Root + PathDelim + '*', faAnyFile, Names) = 0 then
      try
        repeat
          if (Names.Name = '.') or (Names.Name = '..') or (Names.Attr and faDirectory = 0) or (Names.Name[1] = '.') then Continue;
          Base := Engine.Store.Root + PathDelim + Names.Name;
          if FindFirst(Base + PathDelim + '*', faAnyFile, Versions) = 0 then
          try
            repeat
              if (Versions.Name = '.') or (Versions.Name = '..') then Continue;
              Folder := Base + PathDelim + Versions.Name;
              if Versions.Attr and faDirectory = 0 then
              begin
                // A download that was never finished.
                if Copy(Versions.Name, 1, 10) = '.download-' then Drop('leftover download', rsRemoveLeftoverDownload, Folder, False);
                Continue;
              end;
              if Versions.Name[1] = '.' then
              begin
                Drop('leftover staging folder', rsRemoveLeftoverStaging, Folder, True);
                Continue;
              end;
              if not FileExists(Folder + PathDelim + ManifestName) then Continue;
              D := ReadJSON(Folder + PathDelim + ManifestName);
            try
              O := TJSONObject(D);
              Unused := O.Arrays['users'].Count = 0;
              N := 0;
              if O.Find('previous') <> nil then N := O.Arrays['previous'].Count;
              // A held entry keeps what it has, also when nothing uses it now.
              if Unused and Engine.IsHeld(O.Get('site', ''), O.Get('key', '')) then Continue;
              if Unused and (N > 0) and not AllVersions then Continue;
            finally
              D.Free;
            end;
              if not Unused then Continue;
              if Engine.Store.IsReferenced(Folder, Builds) then
              begin
                Engine.Log(Format(rsKeepLinkedRelease, [Folder]));
                Continue;
              end;
              if N > 0 then Drop('release kept for a rollback', rsRemoveRollbackRelease, Folder, True)
              else
                Drop('unused release', rsRemoveUnusedRelease, Folder, True);
            until FindNext(Versions) <> 0;
          finally
            FindClose(Versions);
          end;
          // An entry folder with no release left goes too.  RemoveDir leaves one that still holds something.
          if not DryRun then RemoveDir(Base);
        until FindNext(Names) <> 0;
      finally
        FindClose(Names);
      end;
      Leftovers(Engine.Store.Root);
    finally
      Builds.Free;
      Engine.EndMutation(DryRun);
    end;
    Leftovers(ConfigRoot);
    Leftovers(CacheRoot);
    Leftovers(ExtractFileDir(ResultsFile));
    // Cached indexes of sites that are no longer in the list.
    Sites := LoadSites;
    Wanted := TStringList.Create;
    try
      for S in Sites do Wanted.Add(ExtractFileName(CacheFile(S)));
      if FindFirst(CacheRoot + PathDelim + '*.json', faAnyFile, Rec) = 0 then
      try
        repeat
          // An index is kept under the 64 digits of its site's hash.
          if (Rec.Attr and faDirectory = 0) and (Length(Rec.Name) = 69) and (Wanted.IndexOf(Rec.Name) < 0) then
            Drop('cached index of a site that is gone', rsRemoveCachedIndex, CacheRoot + PathDelim + Rec.Name, False);
        until FindNext(Rec) <> 0;
      finally
        FindClose(Rec);
      end;
    finally
      Wanted.Free;
      Sites.Free;
    end;
    Before := PruneAnswers(DryRun);
    if Before > 0 then
    begin
      Items.Add(TJSONObject.Create(['kind', 'kept answers of programs that are gone', 'path', CacheRoot + PathDelim + 'answers.json', 'bytes', 0, 'count', Before]));
      Engine.Log(Format(rsRemoveKeptAnswers, [Before]));
    end;
    Result.Add('bytes', Total);
    if Items.Count = 0 then Engine.Log(rsNothingToRemove)
    else if DryRun then Engine.Log(Format(rsWouldFree, [SizeText(Total)]))
    else
      Engine.Log(Format(rsFreed, [SizeText(Total)]));
  except
    Result.Free;
    raise;
  end;
end;

function Doctor(Engine: TBroker): TJSONArray;
var
  Rows: TJSONArray;
  Sites: TStringList;
  Builds: TObjectList;
  Items: TJSONArray;
  S, Text, ETag, Old, Note: string;
  I, Status, Days: integer;
  B: TBuild;
  Body: TStringStream;
  D: TJSONData;
  Owner, Age: int64;

  procedure Add(const Area, Subject, State, Words, Advice: string);
  begin
    Rows.Add(TJSONObject.Create(['area', Area, 'subject', Subject, 'state', State, 'text', Words, 'advice', Advice]));
  end;

  function CanWrite(const Dir: string): boolean;
  var
    F: THandleStream;
    Name: string;
  begin
    Result := False;
    try
      F := NewPrivateFile(Dir, '.write-', False, Name);
      FileClose(F.Handle);
      F.Free;
      DeleteFile(Name);
      Result := True;
    except
      on Exception do Result := False;
    end;
  end;

  procedure StateFolder(const What, Dir: string);
  {$ifdef unix}
  var
    Info: Stat;
  {$endif}
  begin
    if not DirectoryExists(Dir) then Add('folders', What, 'ok', Format(rsFolderNotMadeYet, [Dir]), '')
    else if not CanWrite(Dir) then Add('folders', What, 'problem', Format(rsFolderNotWritable, [Dir]), rsGiveWriteAccessFolder)
    {$ifdef unix}
    else if (fpStat(Dir, Info) = 0) and (Info.st_mode and &002 <> 0) then
      Add('folders', What, 'warning', Format(rsFolderWritableByAll, [Dir]), Format(rsRunCommand, ['chmod o-w "' + Dir + '"']))
    {$endif}
    else
      Add('folders', What, 'ok', Format(rsFolderWritable, [Dir]), '');
  end;

begin
  Rows := TJSONArray.Create;
  Result := Rows;
  try
    StateFolder('settings', ConfigRoot);
    StateFolder('packages', Engine.Store.Root);
    StateFolder('cache', CacheRoot);
    if FileExists(SettingsFile) then
    begin
      {$ifdef unix}
      if FileGetAttr(SettingsFile) = -1 then Add('folders', 'settings file', 'problem', Format(rsFileNotReadable, [SettingsFile]), '')
      else if not RestrictedToOwner(SettingsFile) then
        Add('folders', 'settings file', 'problem', Format(rsSettingsReadableByOthers, [SettingsFile]), Format(rsRunCommand, ['chmod 600 "' + SettingsFile + '"']))
      else
        Add('folders', 'settings file', 'ok', Format(rsSettingsReadableByYou, [SettingsFile]), '');
      {$else}
      Add('folders', 'settings file', 'ok', Format(rsSettingsAccessListYou, [SettingsFile]), '');
      {$endif}
    end;
    // Sites: the saved index, then one small request to see that the site answers.
    Sites := LoadSites;
    try
      if Sites.Count = 0 then Add('sites', 'none', 'warning', rsNoSiteConfigured, Format(rsAddSiteWith, [CommandName]));
      for S in Sites do
      begin
        if not SiteIsSecure(S) then Add('sites', S, 'warning', rsSiteNotHttps, rsUseForTestingOnly);
        // An index is used only with its site's key, unless the site is allowed without one.
        if SiteKey(S) = '' then
          if SiteAllowsUnsigned(S) then Add('sites', S, 'warning', rsSiteUsedWithoutKey, '')
          else
            Add('sites', S, 'warning', rsSiteHasNoKeyYet, Format(rsRunRefresh, [CommandName]));
        Old := '';
        Text := '';
        if not FileExists(CacheFile(S)) then Add('sites', S, 'warning', rsIndexNeverRead, Format(rsRunRefresh, [CommandName]))
        else
        begin
          Days := AgeSeconds(CacheFile(S)) div 86400;
          try
            D := ReadJSON(CacheFile(S));
            try
              if D is TJSONObject then Old := TJSONObject(D).Get('etag', '');
            finally
              D.Free;
            end;
          except
            on Exception do Old := '';
          end;
          if Days = 0 then Text := rsIndexFromToday
          else if Days = 1 then Text := rsIndexOneDayOld
          else
            Text := Format(rsIndexDaysOld, [Days]);
          if Days > IndexOldDays then Add('sites', S, 'warning', Text, Format(rsRunRefresh, [CommandName]))
          else
            Add('sites', S, 'ok', Text, '');
        end;
        Body := TStringStream.Create('');
        try
          try
            Text := S + '/catalog-index.json';
            if SiteWantsAll(S) then Text := Text + '?scope=all';
            Status := Engine.Store.Fetcher.Fetch(Text, Old, Body, IndexLimit, ETag);
            if Status = 304 then Add('sites', S, 'ok', IfThen(SiteIsSecure(S), rsSiteAnswersCertIndexCurrent, rsSiteAnswersIndexCurrent), '')
            else if Status <> 200 then Add('sites', S, 'problem', Format(rsSiteAnsweredHTTP, [Status]), Format(rsCheckAddressWith, [CommandName]))
            else
            begin
              D := nil;
              try
                D := GetJSON(Body.DataString);
              except
                on Exception do D := nil;
              end;
              try
                if not (D is TJSONObject) then Add('sites', S, 'problem', rsSiteSendsNoIndex, rsCheckAddress)
                else if TJSONObject(D).Get('format', 0) <> 1 then
                  Add('sites', S, 'problem', Format(rsSiteIndexFormat, [TJSONObject(D).Get('format', 0)]), Format(rsUpgradeProduct, [ProductName]))
                else
                  Add('sites', S, 'ok', IfThen(SiteIsSecure(S), rsSiteAnswersCertNewerIndex, rsSiteAnswersNewerIndex), Format(rsRunRefresh, [CommandName]));
              finally
                D.Free;
              end;
            end;
          except
            on X: Exception do
            begin
              Note := LowerCase(X.Message);
              if (Pos('ssl', Note) > 0) or (Pos('tls', Note) > 0) or (Pos('certificate', Note) > 0) or (Pos('handshake', Note) > 0) then
                Add('sites', S, 'problem', Format(rsSecureConnectionFailed, [X.Message]), rsCheckDateAndCertificates)
              else
                Add('sites', S, 'problem', Format(rsSiteUnreachable, [X.Message]), rsCheckNetworkAndAddress);
            end;
          end;
        finally
          Body.Free;
        end;
      end;
    finally
      Sites.Free;
    end;
    // Installations: nothing is run for this.
    Builds := DiscoverBuilds;
    try
      if Builds.Count = 0 then Add('installations', 'none', 'warning', rsNoBuildFound, Format(rsAddBuildWith, [CommandName]));
      for I := 0 to Builds.Count - 1 do
      begin
        B := TBuild(Builds[I]);
        if B.Directory = '' then
        begin
          if B.CompilerVersion = '' then Add('installations', B.Name, 'ok', Format(rsCompilerFoundVersionUnknown, [B.Source]), '')
          else
            Add('installations', B.Name, 'ok', Format(rsCompilerFound, [B.CompilerVersion, B.Source]), '');
          Continue;
        end;
        // Whole sentences, one after the other.
        Text := Format(rsLazarusInFound, [B.Directory, B.Source]) + ' ';
        if B.Version = '' then Text := Text + rsLazarusVersionUnknown + ' '
        else
          Text := Text + Format(rsLazarusVersion, [B.Version]) + ' ';
        if B.CompilerVersion = '' then Text := Text + rsCompilerVersionUnknown
        else
          Text := Text + Format(rsFPCVersion, [B.CompilerVersion]);
        if not FileExists(B.Lazbuild) then Add('installations', B.Name, 'problem', Text + ' ' + rsBuildHasNoLazbuild, rsBuildLinkNoLazbuild)
        else if not DirectoryExists(B.Config) then Add('installations', B.Name, 'warning', Text + ' ' + Format(rsConfigFolderNotThere, [B.Config]),
            rsStartLazarusOnce)
        else if not CanWrite(B.Config) then Add('installations', B.Name, 'problem', Text + ' ' + Format(rsConfigFolderNotWritable, [B.Config]),
            rsLinksKeptWriteAccess)
        else
          Add('installations', B.Name, 'ok', Text + ' ' + rsBuildReady, '');
      end;
    finally
      Builds.Free;
    end;
    // Locks.
    if DirectoryExists(Engine.LockFolder) then
    begin
      Owner := LockOwner(Engine.LockFolder);
      if (Owner > 0) and ProcessAlive(Owner) then Add('locks', 'package lock', 'warning', Format(rsProcessWorksOnPackages, [Owner]), rsWaitForIt)
      else if Owner > 0 then Add('locks', 'package lock', 'problem', Format(rsLockOfGoneProcess, [Owner]), Format(rsRunClean, [CommandName]))
      else
        Add('locks', 'package lock', 'problem', Format(rsLockWithoutOwner, [Engine.LockFolder]), Format(rsRemoveLockFolder, [CommandName]));
    end
    else
      Add('locks', 'package lock', 'ok', rsNoPackageLock, '');
    Age := AgeSeconds(StateLockFolder);
    if Age > 60 then Add('locks', 'settings lock', 'problem', Format(rsSettingsLockAge, [Age]), Format(rsRunClean, [CommandName]));
    // Reports and what the sites pulled.
    I := UnsentResults;
    if I > 0 then Add('reports', 'build reports', 'warning', IfThen(I = 1, rsOneResultUnsent, Format(rsResultsUnsent, [I])), Format(rsSendThemWith, [CommandName]))
    else
      Add('reports', 'build reports', 'ok', rsNoResultWaits, '');
    Items := Engine.Audit;
    try
      for I := 0 to Items.Count - 1 do
        if Items.Objects[I].Get('kind', '') = 'withdrawn' then
          Add('withdrawn', Items.Objects[I].Get('name', ''), 'problem', Format(rsInstalledReleaseWithdrawn, [Items.Objects[I].Get('tag', ''),
            WithStop(Items.Objects[I].Get('note', ''))]), Items.Objects[I].Get('advice', ''))
        else
          Add('withdrawn', Items.Objects[I].Get('name', ''), 'warning', rsInstalledNoLongerOffered, Items.Objects[I].Get('advice', ''));
      if Items.Count = 0 then Add('withdrawn', 'installed packages', 'ok', rsNothingWithdrawn, '');
    finally
      Items.Free;
    end;
  except
    Rows.Free;
    raise;
  end;
end;

end.
