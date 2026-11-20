{ PasPackageBroker
  Copyright (C) 2026 Tony Stone
  SPDX-License-Identifier: 0BSD (the text is in the file LICENSE) }

unit pcPortfolio;
{$mode objfpc}{$H+}

{ The portfolio file: a list of exact releases you hold, so another
  computer can install the same ones.  Saving everything a build has
  writes the same format. }

interface

uses Classes, SysUtils, Contnrs, fpjson, pcCommon, pcIndex, pcBuilds, pcEngine, pcReport;

const
  PortfolioFileName = StateName + '.json';
  PortfolioFormat = 1;

{ Writes an empty portfolio file.  Raises when one is there already. }
procedure PortfolioInit(const Filename: string);
{ The releases a portfolio file names, each a TCatalogEntry with the
  packages wanted.  The list owns them. }
function ReadPortfolio(const Filename: string): TObjectList;
{ The text of a portfolio file for these entries. }
function PortfolioText(Entries: TFPList): string;
{ Records an entry in the file: its latest release, or the one Ref names.
  Package limits it to one package of the entry.  What it requires from
  the catalog is recorded before it.  An entry already in the file is
  replaced. }
procedure PortfolioAdd(Engine: TBroker; const Filename, Name, Ref, Package: string);
{ Installs exactly what the file names.  The index is not needed. }
procedure PortfolioInstall(Engine: TBroker; const Filename: string; Build: TBuild; const Options: TInstallOptions);
{ Compares the file with what a build, or compiler-only use, has: one
  object per release with name, site, key, tag, commit, state (ok,
  missing, different, withdrawn) and text.  A portfolio belongs to no
  installation, so each row also says how the release stands with this
  one by the build reports in the index: tested (works, fails, untested),
  built and failed (the counts), and tested_text in words.  The index
  holds reports for an entry's newest release only.  For another release
  tested is untested, and newest says what the newest one does (works,
  fails or '').  Widgetset '' takes the build's own. }
function PortfolioCheck(Engine: TBroker; const Filename: string; Build: TBuild; const Widgetset: string = ''): TJSONArray;
{ One line over the rows of PortfolioCheck: "7 packages: 5 work with
  Lazarus 4.0 (FPC 3.2.2), 1 not tested, 1 fails." }
function PortfolioSummary(Rows: TJSONArray; const Target: string): string;
{ A build in a few words: "Lazarus 4.0 (FPC 3.2.2)", "FPC 3.2.2", or its
  name.  nil is the compiler alone. }
function TargetName(Build: TBuild): string;
{ Everything a build, or compiler-only use, has from catalogs, as the
  text of a portfolio file.  Left names what could not be written. }
function PortfolioOfBuild(Engine: TBroker; Build: TBuild; Left: TStrings): string;

implementation

uses jsonparser, pcResolve, pcStrings;

function EntryRecord(E: TCatalogEntry): TJSONObject;
var
  Packages: TJSONArray;
  I: integer;
  P: TCatalogPackage;
begin
  Packages := TJSONArray.Create;
  for I := 0 to E.Packages.Count - 1 do
  begin
    P := TCatalogPackage(E.Packages[I]);
    Packages.Add(TJSONObject.Create(['name', P.Name, 'file', P.Filename, 'path', P.Path, 'version', P.Version, 'kind', P.Kind]));
  end;
  Result := TJSONObject.Create(['name', E.Name, 'site', E.Site, 'key', E.Key, 'id', E.ID, 'offered', E.Offered, 'tag', E.Tag, 'commit',
    E.Commit, 'released', E.Released, 'zip', E.ZipURL, 'size', E.Size, 'sha256', E.SHA256, 'packages', Packages]);
end;

function PortfolioText(Entries: TFPList): string;
var
  Root: TJSONObject;
  List: TJSONArray;
  I: integer;
begin
  List := TJSONArray.Create;
  Root := TJSONObject.Create(['format', PortfolioFormat, 'packages', List]);
  try
    for I := 0 to Entries.Count - 1 do List.Add(EntryRecord(TCatalogEntry(Entries[I])));
    Result := Root.FormatJSON + LineEnding;
  finally
    Root.Free;
  end;
end;

procedure PortfolioInit(const Filename: string);
var
  None: TFPList;
begin
  if FileExists(Filename) then raise EPkgError.CreateFmt(rsPortfolioExists, [Filename]);
  None := TFPList.Create;
  try
    WriteText(Filename, PortfolioText(None));
  finally
    None.Free;
  end;
end;

function ReadPortfolio(const Filename: string): TObjectList;
var
  Data: TJSONData;
  List: TJSONArray;
  O: TJSONObject;
  E: TCatalogEntry;
  I: integer;
  C: char;

// Message takes the file name and the package's number.
  procedure Need(Good: boolean; const Message: string);
  begin
    if not Good then raise EPkgError.CreateFmt(Message, [Filename, I + 1]);
  end;

  function Hex(const S: string; Least, Most: integer): boolean;
  begin
    Result := (Length(S) >= Least) and (Length(S) <= Most);
    for C in S do if not (C in ['0'..'9', 'a'..'f', 'A'..'F']) then Result := False;
  end;

begin
  if not FileExists(Filename) then raise EPkgError.CreateFmt(rsNoPortfolioFile, [Filename, CommandName + ' portfolio init']);
  try
    Data := ReadJSON(Filename);
  except
    on X: Exception do raise EPkgError.CreateFmt(rsPortfolioNotJSON, [Filename]);
  end;
  Result := TObjectList.Create(True);
  try
    try
      if not (Data is TJSONObject) then raise EPkgError.CreateFmt(rsPortfolioNotObject, [Filename]);
      if TJSONObject(Data).Get('format', 0) > PortfolioFormat then
        raise EPkgError.CreateFmt(rsPortfolioNewerFormat, [ProductName]);
      if TJSONObject(Data).Get('format', 0) <> PortfolioFormat then raise EPkgError.CreateFmt(rsPortfolioFormatMustBe, [PortfolioFormat]);
      List := TJSONObject(Data).Get('packages', TJSONArray(nil));
      if List = nil then raise EPkgError.Create(rsPortfolioNoPackagesArray);
      for I := 0 to List.Count - 1 do
      begin
        Need(List[I] is TJSONObject, rsPortfolioPackageNotObject);
        O := TJSONObject(List[I]);
        E := TCatalogEntry.Create;
        Result.Add(E);
        // Everything in the file is checked as text from a stranger would be.
        E.Site := NormalizeSite(O.Get('site', ''));
        E.Key := O.Get('key', '');
        E.Name := O.Get('name', '');
        E.Title := E.Name;
        E.ID := O.Get('id', int64(0));
        E.Offered := O.Get('offered', True);
        E.Tag := O.Get('tag', '');
        E.Commit := LowerCase(O.Get('commit', ''));
        E.Released := Printable(O.Get('released', ''));
        E.ZipURL := O.Get('zip', '');
        E.Size := O.Get('size', int64(0));
        E.SHA256 := LowerCase(O.Get('sha256', ''));
        Need((E.Key <> '') and (E.Name <> ''), rsPortfolioPackageNeedsKey);
        Need(not (HasControls(E.Key) or HasControls(E.Name) or HasControls(E.Tag) or HasControls(E.ZipURL)), rsPortfolioPackageControl);
        Need(Hex(E.Commit, 12, 64), rsPortfolioPackageCommit);
        Need(Hex(E.SHA256, 64, 64), rsPortfolioPackageSHA);
        Need(E.Size > 0, rsPortfolioPackageSize);
        Need((LowerCase(Copy(E.ZipURL, 1, 8)) = 'https://') or (LowerCase(Copy(E.ZipURL, 1, 7)) = 'http://'), rsPortfolioPackageZip);
        E.Folder := FolderName(E.Name, E.ID);
        Need(O.Get('packages', TJSONArray(nil)) <> nil, rsPortfolioPackageNoPackages);
        ReadPackages(E, O.Arrays['packages']);
        Need(E.Packages.Count > 0, rsPortfolioPackageNoPackages);
      end;
    except
      Result.Free;
      raise;
    end;
  finally
    Data.Free;
  end;
end;

{ A copy of an entry with only the packages named. }
function CopyEntry(E: TCatalogEntry; Names: TStrings): TCatalogEntry;
var
  I: integer;
  P, Q: TCatalogPackage;
begin
  Result := TCatalogEntry.Create;
  Result.Site := E.Site;
  Result.Key := E.Key;
  Result.Name := E.Name;
  Result.Folder := E.Folder;
  Result.ID := E.ID;
  Result.Offered := E.Offered;
  Result.Kind := E.Kind;
  Result.Tag := E.Tag;
  Result.Commit := E.Commit;
  Result.Released := E.Released;
  Result.ZipURL := E.ZipURL;
  Result.Size := E.Size;
  Result.SHA256 := E.SHA256;
  for I := 0 to E.Packages.Count - 1 do
  begin
    P := TCatalogPackage(E.Packages[I]);
    if (Names <> nil) and (Names.IndexOf(LowerCase(P.Name)) < 0) then Continue;
    Q := TCatalogPackage.Create;
    Result.Packages.Add(Q);
    Q.Entry := Result;
    Q.Name := P.Name;
    Q.Filename := P.Filename;
    Q.Path := P.Path;
    Q.Version := P.Version;
    Q.Kind := P.Kind;
  end;
end;

procedure PortfolioAdd(Engine: TBroker; const Filename, Name, Ref, Package: string);
var
  Existing, Added: TObjectList;
  All: TFPList;
  Wanted, Release, E: TCatalogEntry;
  Order, Seen: TFPList;
  Names: TStringList;
  I, J: integer;
  P: TCatalogPackage;
  Found: boolean;
  Note, Since: string;

  { P after everything it requires that a catalog offers.  What no catalog
    offers is taken to come with the installation. }
  procedure Need(P: TCatalogPackage);
  var
    R: TRequirement;
    Dep: TCatalogPackage;
    K, Others: integer;
    Why: string;
    Decided: TDecidedBy;
  begin
    if Seen.IndexOf(P) >= 0 then Exit;
    Seen.Add(P);
    for R in P.Requires do
    begin
      Dep := nil;
      for K := 0 to P.Entry.Packages.Count - 1 do
        if SameText(TCatalogPackage(P.Entry.Packages[K]).Name, R.Name) and (CompareVersions(TCatalogPackage(P.Entry.Packages[K]).Version, R.Minimum) >= 0) then
          Dep := TCatalogPackage(P.Entry.Packages[K]);
      if Dep = nil then
      begin
        Dep := ChooseProvider(Engine.Catalog, R.Name, R.Minimum, P.Entry.Site, nil, '', nil, Others, Why, Decided);
        // A copy nobody reviewed is recorded as ranked; installing the portfolio asks before it is fetched.
        if (Dep <> nil) and (Decided in [dbHomeMissing, dbNoHome, dbUndecided]) then
          Engine.LogAs(lkWarning, Format(rsRecordedWithoutHome, [R.Name, Dep.Entry.Name, Dep.Entry.Key, Why]))
        else if (Dep <> nil) and Dep.Entry.IsApplication then
          Engine.LogAs(lkWarning, Format(rsRecordedApplication, [R.Name, Dep.Entry.Name, Dep.Entry.Key]))
        else if (Dep <> nil) and not Dep.Entry.Offered then
          Engine.LogAs(lkWarning, Format(rsRecordedUnreviewed, [R.Name, Dep.Entry.Name, Dep.Entry.Key]))
        else if (Dep <> nil) and (Others = 1) then
          Engine.Log(Format(rsRecordedFromOneOther, [R.Name, Dep.Entry.Name, Dep.Entry.Key]))
        else if (Dep <> nil) and (Others > 1) then
          Engine.Log(Format(rsRecordedFromOthers, [R.Name, Dep.Entry.Name, Dep.Entry.Key, Others]));
      end;
      if Dep <> nil then Need(Dep);
    end;
    Order.Add(P);
  end;

begin
  Existing := ReadPortfolio(Filename);
  Added := TObjectList.Create(True);
  All := TFPList.Create;
  Order := TFPList.Create;
  Seen := TFPList.Create;
  Names := TStringList.Create;
  Release := nil;
  try
    Wanted := Engine.Catalog.FindEntry(Name);
    if Ref <> '' then
    begin
      Release := Engine.FindRelease(Wanted, Ref);
      Wanted := Release;
    end;
    if Engine.Catalog.IsWithdrawn(Wanted.Site, Wanted.Key, Wanted.Commit, Note, Since) then
      raise EPkgError.CreateFmt(rsWithdrawnNotRecorded, [Wanted.Tag, Wanted.Name, WithStop(Note)]);
    if Wanted.Packages.Count = 0 then raise EPkgError.CreateFmt(rsNoInstallablePackages, [Wanted.Name]);
    Found := False;
    for I := 0 to Wanted.Packages.Count - 1 do
      if (Package = '') or SameText(TCatalogPackage(Wanted.Packages[I]).Name, Package) then
      begin
        Need(TCatalogPackage(Wanted.Packages[I]));
        Found := True;
      end;
    if not Found then raise EPkgError.CreateFmt(rsPackageNotFound, [Package]);
    // One record per entry, in the order the packages have to be linked.
    for I := 0 to Order.Count - 1 do
    begin
      E := TCatalogPackage(Order[I]).Entry;
      Found := False;
      for J := 0 to Added.Count - 1 do
        if TCatalogEntry(Added[J]).Identity = E.Identity then Found := True;
      if Found then Continue;
      Names.Clear;
      for J := 0 to Order.Count - 1 do
      begin
        P := TCatalogPackage(Order[J]);
        if P.Entry = E then Names.Add(LowerCase(P.Name));
      end;
      Added.Add(CopyEntry(E, Names));
      if not E.Offered then Engine.Log(Format(rsNoteNotReviewed, [E.Name]));
    end;
    // What was in the file stays, except an entry that is recorded again.
    for I := 0 to Existing.Count - 1 do
    begin
      Found := False;
      for J := 0 to Added.Count - 1 do
        if TCatalogEntry(Added[J]).Identity = TCatalogEntry(Existing[I]).Identity then Found := True;
      if not Found then All.Add(Existing[I]);
    end;
    for I := 0 to Added.Count - 1 do
    begin
      All.Add(Added[I]);
      E := TCatalogEntry(Added[I]);
      Engine.Log(Format(rsRecordedIn, [E.Name, E.Tag, Copy(E.Commit, 1, 12), Filename]));
    end;
    WriteText(Filename, PortfolioText(All));
  finally
    Release.Free;
    Names.Free;
    Seen.Free;
    Order.Free;
    All.Free;
    Added.Free;
    Existing.Free;
  end;
end;

procedure PortfolioInstall(Engine: TBroker; const Filename: string; Build: TBuild; const Options: TInstallOptions);
var
  Entries: TObjectList;
  List: TFPList;
  I: integer;
begin
  Entries := ReadPortfolio(Filename);
  List := TFPList.Create;
  try
    if Entries.Count = 0 then
    begin
      Engine.Log(Format(rsPortfolioNamesNoPackage, [Filename]));
      Exit;
    end;
    for I := 0 to Entries.Count - 1 do List.Add(Entries[I]);
    Engine.InstallExact(List, Build, Options);
  finally
    List.Free;
    Entries.Free;
  end;
end;

function TargetName(Build: TBuild): string;
begin
  if Build = nil then Exit(rsYourCompiler);
  if Build.Directory = '' then
  begin
    if Build.CompilerVersion <> '' then Result := 'FPC ' + Build.CompilerVersion
    else
      Result := Build.Name;
  end
  else if Build.Version = '' then Result := Build.Name
  else
  begin
    Result := 'Lazarus ' + Build.Version;
    if Build.CompilerVersion <> '' then Result := Result + ' (FPC ' + Build.CompilerVersion + ')';
  end;
end;

function PortfolioSummary(Rows: TJSONArray; const Target: string): string;
var
  I, Works, Fails, Untested: integer;
  Words: string;
begin
  Works := 0;
  Fails := 0;
  Untested := 0;
  for I := 0 to Rows.Count - 1 do
  begin
    Words := Rows.Objects[I].Get('tested', '');
    if Words = 'works' then Inc(Works)
    else if Words = 'fails' then Inc(Fails)
    else
      Inc(Untested);
  end;
  if Rows.Count = 0 then Exit(rsNoPackages);
  // The first part names the installation, whichever part that is.
  Words := '';
  if Works = 1 then Words := Format(rsSummaryOneWorksWith, [Target])
  else if Works > 1 then Words := Format(rsSummaryWorkWith, [Works, Target]);
  if Untested > 0 then
  begin
    if Words = '' then Words := Format(rsSummaryNotTestedWith, [Untested, Target])
    else
      Words := Format(rsSummaryListItem, [Words, Format(rsSummaryNotTested, [Untested])]);
  end;
  if Fails = 1 then
  begin
    if Words = '' then Words := Format(rsSummaryOneFailsWith, [Target])
    else
      Words := Format(rsSummaryListItem, [Words, rsSummaryOneFails]);
  end
  else if Fails > 1 then
  begin
    if Words = '' then Words := Format(rsSummaryFailWith, [Fails, Target])
    else
      Words := Format(rsSummaryListItem, [Words, Format(rsSummaryFail, [Fails])]);
  end;
  if Rows.Count = 1 then Result := Format(rsSummaryOnePackage, [Words])
  else
    Result := Format(rsSummaryPackages, [Rows.Count, Words]);
end;

function PortfolioCheck(Engine: TBroker; const Filename: string; Build: TBuild; const Widgetset: string): TJSONArray;
var
  Listed: TCatalogEntry;
  Info: TTestedInfo;
  Tested, Newest, TestedText, Ours: string;

  Entries: TObjectList;
  Rows: TJSONArray;
  I, J, K: integer;
  E: TCatalogEntry;
  Row: TJSONObject;
  State, Text, Note, Since, Missing: string;
  Same, Other, Linked: boolean;
begin
  Entries := ReadPortfolio(Filename);
  Rows := Engine.Managed(Build);
  Ours := Widgetset;
  if (Ours = '') and (Build <> nil) and (Build.Directory <> '') then Ours := Build.DefaultWidgetset;
  Result := TJSONArray.Create;
  try
    try
      for I := 0 to Entries.Count - 1 do
      begin
        E := TCatalogEntry(Entries[I]);
        Same := False;
        Other := False;
        Text := '';
        Missing := '';
        for J := 0 to Rows.Count - 1 do
        begin
          Row := Rows.Objects[J];
          if (Row.Get('site', '') <> E.Site) or (Row.Get('key', '') <> E.Key) then Continue;
          if Row.Get('commit', '') = E.Commit then Same := True
          else
          begin
            Other := True;
            Text := Format(rsInstalledIs, [Row.Get('tag', ''), Copy(Row.Get('commit', ''), 1, 12)]);
          end;
        end;
        // Every package the file names has to be in use, not only the release.
        if Same then
          for K := 0 to E.Packages.Count - 1 do
          begin
            Linked := False;
            for J := 0 to Rows.Count - 1 do
              if (Rows.Objects[J].Get('site', '') = E.Site) and (Rows.Objects[J].Get('key', '') = E.Key) and (Rows.Objects[J].Get('commit', '') = E.Commit) and
                SameText(Rows.Objects[J].Get('name', ''), TCatalogPackage(E.Packages[K]).Name) then Linked := True;
            if not Linked then Missing := Trim(Missing + ' ' + TCatalogPackage(E.Packages[K]).Name);
          end;
        if Engine.Catalog.IsWithdrawn(E.Site, E.Key, E.Commit, Note, Since) then
        begin
          State := 'withdrawn';
          if Note = '' then Note := rsNoReasonGiven;
          Text := Format(rsWithdrawnBySite, [Note]);
        end
        else if Same and (Missing = '') then State := 'ok'
        else if Same then
        begin
          State := 'missing';
          Text := Format(rsNotLinked, [Missing]);
        end
        else if Other then State := 'different'
        else
        begin
          State := 'missing';
          Text := rsNotInstalled;
        end;
        // How the release stands with this installation, by the reports in the index.
        Tested := 'untested';
        Newest := '';
        TestedText := rsNotTestedWithYours;
        Info.Built := 0;
        Info.Failed := 0;
        Listed := nil;
        for K := 0 to Engine.Catalog.Entries.Count - 1 do
          if (TCatalogEntry(Engine.Catalog.Entries[K]).Site = E.Site) and (TCatalogEntry(Engine.Catalog.Entries[K]).Key = E.Key) then
            Listed := TCatalogEntry(Engine.Catalog.Entries[K]);
        if (Listed <> nil) and (Build <> nil) then
        begin
          Info := TestedWith(Listed, Build, Ours);
          if SameText(Listed.Commit, E.Commit) then
          begin
            if Info.State = tsWorks then
            begin
              Tested := 'works';
              TestedText := rsWorksWithYours;
            end
            else if Info.State = tsFails then
            begin
              Tested := 'fails';
              TestedText := rsFailsWithYours;
            end;
          end
          else
          begin
            // The reports are about the newest release, not this one.
            if Info.State = tsWorks then
            begin
              Newest := 'works';
              TestedText := rsNewestWorksWithYours;
            end
            else if Info.State = tsFails then
            begin
              Newest := 'fails';
              TestedText := rsNewestFailsWithYours;
            end;
            Info.Built := 0;
            Info.Failed := 0;
          end;
        end;
        Result.Add(TJSONObject.Create(['name', E.Name, 'site', E.Site, 'key', E.Key, 'tag', E.Tag, 'commit', E.Commit, 'state', State,
          'text', Text, 'tested', Tested, 'newest', Newest, 'tested_text', TestedText, 'built', Info.Built, 'failed', Info.Failed]));
      end;
    except
      Result.Free;
      raise;
    end;
  finally
    Rows.Free;
    Entries.Free;
  end;
end;

function PortfolioOfBuild(Engine: TBroker; Build: TBuild; Left: TStrings): string;
var
  Rows, Packages: TJSONArray;
  Entries: TObjectList;
  List: TFPList;
  I, J: integer;
  Row, O, L, PO: TJSONObject;
  D: TJSONData;
  E: TCatalogEntry;
  P: TCatalogPackage;
  Found: boolean;
  Filename: string;
begin
  Rows := Engine.Managed(Build);
  Entries := TObjectList.Create(True);
  List := TFPList.Create;
  try
    for I := 0 to Rows.Count - 1 do
    begin
      Row := Rows.Objects[I];
      if Row.Get('unlisted', False) then
      begin
        if (Left <> nil) and (Left.IndexOf(Row.Get('entry', '')) < 0) then Left.Add(Row.Get('entry', ''));
        Continue;
      end;
      E := nil;
      for J := 0 to Entries.Count - 1 do
        if (TCatalogEntry(Entries[J]).Site = Row.Get('site', '')) and (TCatalogEntry(Entries[J]).Key = Row.Get('key', '')) and
          (TCatalogEntry(Entries[J]).Commit = Row.Get('commit', '')) then E := TCatalogEntry(Entries[J]);
      D := ReadJSON(Row.Get('manifest', ''));
      try
        O := TJSONObject(D);
        L := O.Objects['latest'];
        if E = nil then
        begin
          E := TCatalogEntry.Create;
          Entries.Add(E);
          E.Site := O.Get('site', '');
          E.Key := O.Get('key', '');
          E.Name := O.Get('name', '');
          E.ID := O.Get('id', int64(0));
          E.Offered := O.Get('offered', True);
          E.Tag := O.Get('tag', '');
          E.Commit := O.Get('commit', '');
          E.SHA256 := O.Get('sha256', '');
          E.Released := L.Get('released', '');
          E.ZipURL := L.Get('zip', '');
          E.Size := L.Get('size', int64(0));
        end;
        // The package's file and folder come from the release's own record.
        Packages := L.Arrays['packages'];
        Found := False;
        for J := 0 to Packages.Count - 1 do
        begin
          PO := Packages.Objects[J];
          if not SameText(PO.Get('name', ''), Row.Get('name', '')) then Continue;
          P := TCatalogPackage.Create;
          E.Packages.Add(P);
          P.Entry := E;
          P.Name := PO.Get('name', '');
          P.Filename := PO.Get('file', '');
          P.Path := PO.Get('path', '');
          P.Version := PO.Get('version', '');
          P.Kind := PO.Get('kind', 2);
          Found := True;
        end;
        if not Found then
        begin
          // A use recorded under another name: the file it names is kept.
          Filename := O.Get('name', '');
          if Left <> nil then Left.Add(Format(rsPackageOfEntry, [Row.Get('name', ''), Filename]));
        end;
      finally
        D.Free;
      end;
    end;
    for I := 0 to Entries.Count - 1 do
      if TCatalogEntry(Entries[I]).Packages.Count > 0 then List.Add(Entries[I]);
    Result := PortfolioText(List);
  finally
    List.Free;
    Entries.Free;
    Rows.Free;
  end;
end;

end.
