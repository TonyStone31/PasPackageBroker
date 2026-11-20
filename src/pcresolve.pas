{ PasPackageBroker
  Copyright (C) 2026 Tony Stone
  SPDX-License-Identifier: 0BSD (the text is in the file LICENSE) }

unit pcResolve;
{$mode objfpc}{$H+}
interface

uses Classes, SysUtils, Contnrs, fpjson, pcIndex, pcBuilds;

type
  TInstallPlan = class
  public
    Packages, Entries: TFPList;
    constructor Create;
    destructor Destroy; override;
  end;

  { Whether a site names a home for a package name: none (an index that
    names no homes), the home entry carries the package at the version
    needed, the home is not in the index (or has no release that new), the
    site decided the name has no home, or the site names homes and has not
    decided about this name yet. }
  THomeState = (hsNone, hsFound, hsMissing, hsNoHome, hsUndecided);

  // How one requirement of a package is met for an installation.
  TRequirementState = (rsPresent, rsCatalog, rsMissing, rsAmbiguous);

  { What settled a provider choice: the user named it or chose it before,
    the site names it the home, the home is not in the index, the name has
    no home, its home is not decided yet, or the ranking. }
  TDecidedBy = (dbNone, dbNamed, dbSaved, dbHome, dbHomeMissing, dbNoHome, dbUndecided, dbRanking);

{ Whether the installation already has Name at Minimum or newer. }
function Present(Known: TObjectList; const Name, Minimum: string; CompilerOnly: boolean): boolean;
{ Where a requirement would come from: the installation, the catalog,
  nowhere, or more than one catalog entry. }
function RequirementState(Catalog: TCatalog; Known: TObjectList; const Requirement: TRequirement; CompilerOnly: boolean = False; const Site: string = ''): TRequirementState;
{ The words of a package or project name that say what it is: lower
  case, without laz, lazarus, pkg, package and dsgn at either end and
  without anything that is not a letter or digit.  laz_synapse and
  SynapsePkg both give synapse. }
function CoreName(const Name: string): string;
{ The home a site names for Name, Site's first.  HomeKey and HomeSite
  name it; Home is its package when the catalog has it at Minimum or newer.
  Without a home, HomeSite is the site that decided there is none, or that
  has not decided yet. }
function HomeState(Catalog: TCatalog; const Name, Minimum, Site: string; out HomeKey, HomeSite: string; out Home: TCatalogPackage): THomeState;
{ The one package that meets a requirement when several entries carry
  it, or nil when none does.  When a site names a home for the package,
  only the home is taken; when the home is not in the index, every copy
  is a candidate but the user has to choose.  A reviewed entry is taken whenever one
  carries it.  The order: a reviewed entry of Site, a reviewed entry of
  another site, an entry of Site, any other; never one whose build
  reports fail with Build while another works; then the entry that is
  named for the package; then the one with the most stars; then one that
  works with Build before an untested one; then ratings, interest and
  installs.  Applications are candidates only when nothing else carries
  it.  Overrides holds lines "package=key" that settle it, and
  refuses a key that does not carry it; Saved holds the same kind of
  lines, choices kept from before, and one that no longer fits is passed
  over.  Others is how many more entries carry it, Reason says what
  decided.  Ranked, when given, gets every entry that carries it, the
  chosen one first, in that order. }
function ChooseProvider(Catalog: TCatalog; const Name, Minimum, Site: string; Build: TBuild; const Widgetset: string; Overrides: TStrings;
  out Others: integer; out Reason: string; Saved: TStrings = nil; Ranked: TFPList = nil): TCatalogPackage; overload;
{ The same, and Decided says what settled it, for code that acts on that. }
function ChooseProvider(Catalog: TCatalog; const Name, Minimum, Site: string; Build: TBuild; const Widgetset: string; Overrides: TStrings;
  out Others: integer; out Reason: string; out Decided: TDecidedBy; Saved: TStrings = nil; Ranked: TFPList = nil): TCatalogPackage; overload;
{ How well an entry is named for a package: 3 the same name, 2 the same
  once the common words are gone, 1 one holds the other, 0 neither. }
function NamedFor(E: TCatalogEntry; const PackageName: string): integer;
{ Of several entries that answer to the name Wanted, the one meant when
  the choice is clear: it is reviewed and the others are not, or it is
  ahead by not failing here, by being named for Wanted, or by working
  with Build, or it has at least five times the stars of the next one.
  nil when it is not clear.  Reason says what decided. }
function ChooseNamesake(Candidates: TFPList; const Wanted: string; Build: TBuild; const Widgetset: string; out Reason: string): TCatalogEntry;
{ What to fetch and link for Wanted, in dependency order.  Only names one
  package of the entry; without it every package is tried and those whose
  needs cannot be met are left out and named in Skipped.  CompilerOnly:
  no Lazarus, so only what comes with the compiler counts as present.
  Names, when given, limits the packages tried to those it lists.  A
  requirement that several entries carry is settled by ChooseProvider
  for Build.  Every requirement is added once to Choices, as an object
  with package and from: installed (the installation has it), project
  (the wanted entry carries it) or catalog.  One from the catalog also
  has name, key, site, identity, reviewed, others, reason and how (you,
  saved, ranking), application, and ask when the user has to choose:
  question then says why (home_missing, no_home, undecided, application
  or unreviewed), candidates lists those whose own requirements can be
  met, the ranking's pick first, and unusable the others with their problem. }
function Resolve(Catalog: TCatalog; Wanted: TCatalogEntry; Known: TObjectList; const Only: string = ''; Skipped: TStrings = nil;
  CompilerOnly: boolean = False; Names: TStrings = nil; Build: TBuild = nil; const Widgetset: string = ''; Overrides: TStrings = nil;
  Choices: TJSONArray = nil; Saved: TStrings = nil): TInstallPlan;
{ The candidates of a requirement as the plan lists them: name, key, site,
  identity, stars, tested (works, fails, untested with Build), named
  (named for the package) and reviewed. }
function CandidatesJSON(List: TFPList; const PackageName: string; Build: TBuild; const Widgetset: string): TJSONArray;

implementation

uses pcCommon, pcReport, pcStrings;

function CoreName(const Name: string): string;
var
  C: char;
  Part: string;
  Changed: boolean;
begin
  Result := '';
  for C in LowerCase(Name) do if C in ['a'..'z', '0'..'9'] then Result := Result + C;
  repeat
    Changed := False;
    for Part in ['lazarus', 'laz', 'package', 'pkg', 'dsgn'] do
    begin
      // Never down to nothing: a package called laz keeps its name.
      if (Length(Result) > Length(Part)) and (Copy(Result, 1, Length(Part)) = Part) then
      begin
        Delete(Result, 1, Length(Part));
        Changed := True;
      end;
      if (Length(Result) > Length(Part)) and (Copy(Result, Length(Result) - Length(Part) + 1, Length(Part)) = Part) then
      begin
        SetLength(Result, Length(Result) - Length(Part));
        Changed := True;
      end;
    end;
  until not Changed;
end;

{ How well an entry is named for a package: 3 the same name, 2 the same
  once the common words are gone, 1 one holds the other, 0 neither. }
function NamedFor(E: TCatalogEntry; const PackageName: string): integer;
var
  Last, Core, Mine: string;
begin
  Last := E.Key;
  while Pos('/', Last) > 0 do Delete(Last, 1, Pos('/', Last));
  if SameText(E.Name, PackageName) or SameText(Last, PackageName) then Exit(3);
  Core := CoreName(PackageName);
  Result := 0;
  for Mine in [CoreName(E.Name), CoreName(Last)] do
    if Mine = Core then Result := 2
    else if (Result < 1) and (Length(Mine) >= 3) and (Length(Core) >= 3) and ((Pos(Mine, Core) > 0) or (Pos(Core, Mine) > 0)) then Result := 1;
end;

function HomeState(Catalog: TCatalog; const Name, Minimum, Site: string; out HomeKey, HomeSite: string; out Home: TCatalogPackage): THomeState;
var
  I, J: integer;
  E: TCatalogEntry;
  P: TCatalogPackage;
begin
  Home := nil;
  HomeKey := Catalog.HomeOf(Name, Site, HomeSite);
  if HomeKey = '' then
  begin
    HomeSite := Catalog.NoHomeAt(Name, Site);
    if HomeSite <> '' then Exit(hsNoHome);
    HomeSite := Catalog.UndecidedAt(Name, Site);
    if HomeSite <> '' then Exit(hsUndecided);
    Exit(hsNone);
  end;
  Result := hsMissing;
  for I := 0 to Catalog.Entries.Count - 1 do
  begin
    E := TCatalogEntry(Catalog.Entries[I]);
    if (E.Site <> HomeSite) or (E.Key <> HomeKey) then Continue;
    for J := 0 to E.Packages.Count - 1 do
    begin
      P := TCatalogPackage(E.Packages[J]);
      if SameText(P.Name, Name) and (CompareVersions(P.Version, Minimum) >= 0) then
      begin
        Home := P;
        Exit(hsFound);
      end;
    end;
  end;
end;

function ChooseProvider(Catalog: TCatalog; const Name, Minimum, Site: string; Build: TBuild; const Widgetset: string; Overrides: TStrings;
  out Others: integer; out Reason: string; Saved: TStrings; Ranked: TFPList): TCatalogPackage;
var
  Decided: TDecidedBy;
begin
  Result := ChooseProvider(Catalog, Name, Minimum, Site, Build, Widgetset, Overrides, Others, Reason, Decided, Saved, Ranked);
end;

function ChooseProvider(Catalog: TCatalog; const Name, Minimum, Site: string; Build: TBuild; const Widgetset: string; Overrides: TStrings;
  out Others: integer; out Reason: string; out Decided: TDecidedBy; Saved: TStrings; Ranked: TFPList): TCatalogPackage;
type
  TRank = record
    P: TCatalogPackage;
    // Smaller is better in every field.
    Place, Fails, Named, Tested: integer;
    Liked: array[0..3] of int64;
  end;
var
  List, Full: TFPList;
  Ranks: array of TRank;
  Swap: TRank;
  I, J: integer;
  E: TCatalogEntry;
  Key: string;
  AnyWorks: boolean;
  State: TTestedState;
  Homed: THomeState;
  HomeKey, HomeSite: string;
  Home: TCatalogPackage;

  function Better(const A, B: TRank; out Why: string): boolean;
  var
    K: integer;
  begin
    Why := '';
    if A.Place <> B.Place then
    begin
      if A.Place < B.Place then
        if A.Place = 0 then Why := rsWhyReviewedSameSite
        else if A.Place = 1 then Why := rsWhyReviewed
        else
          Why := rsWhySameSite;
      Exit(A.Place < B.Place);
    end;
    if A.Fails <> B.Fails then
    begin
      Why := rsWhyDoesNotFail;
      Exit(A.Fails < B.Fails);
    end;
    if A.Named <> B.Named then
    begin
      Why := rsWhyNamedForPackage;
      Exit(A.Named < B.Named);
    end;
    // then the copy most people use: big programs that carry a copy
    // are kept behind by the name above
    if A.Liked[3] <> B.Liked[3] then
    begin
      Why := rsWhyMostStars;
      Exit(A.Liked[3] > B.Liked[3]);
    end;
    if A.Tested <> B.Tested then
    begin
      Why := rsWhyWorksHere;
      Exit(A.Tested < B.Tested);
    end;
    // the stars, Liked[3], were compared above
    for K := 0 to 2 do
      if A.Liked[K] <> B.Liked[K] then
      begin
        Why := rsWhyMostUsed;
        Exit(A.Liked[K] > B.Liked[K]);
      end;
    // Nothing tells them apart: the key decides, so the choice is the same every time.
    Why := rsWhyNothingElse;
    Result := A.P.Entry.Identity < B.P.Entry.Identity;
  end;

  { The user's choice for Name in Lines, or nil when none fits. }
  function Chosen(Lines: TStrings; Strict: boolean): TCatalogPackage;
  var
    K, M: integer;
  begin
    Result := nil;
    if Lines = nil then Exit;
    for K := 0 to Lines.Count - 1 do
      if SameText(Lines.Names[K], Name) then
      begin
        Key := Lines.ValueFromIndex[K];
        for M := 0 to Full.Count - 1 do
          if (TCatalogPackage(Full[M]).Entry.Key = Key) or (TCatalogPackage(Full[M]).Entry.Identity = Key) then Exit(TCatalogPackage(Full[M]));
        if Strict then raise EPkgError.CreateFmt(rsNoEntryWithKeyCarries, [Key, Name, Minimum]);
      end;
  end;

begin
  Result := nil;
  Others := 0;
  Reason := '';
  Decided := dbNone;
  List := TFPList.Create;
  Full := TFPList.Create;
  try
    Catalog.FindProviders(Name, Minimum, List);
    if List.Count = 0 then Exit;
    // The user may name any of them, applications too.
    Full.Assign(List);
    // An application's package files are mostly copies: one is a
    // candidate only when no other kind of project carries the package.
    for I := List.Count - 1 downto 0 do
      if TCatalogPackage(List[I]).Entry.IsApplication and (List.Count > 1) then
        for J := 0 to List.Count - 1 do
          if not TCatalogPackage(List[J]).Entry.IsApplication then
          begin
            List.Delete(I);
            Break;
          end;
    // The site names the project the package belongs to: only it is taken.
    Homed := HomeState(Catalog, Name, Minimum, Site, HomeKey, HomeSite, Home);
    if Homed = hsFound then
    begin
      List.Clear;
      List.Add(Home);
    end;
    Others := List.Count - 1;
    if Homed = hsFound then Others := Full.Count - 1;
    SetLength(Ranks, List.Count);
    AnyWorks := False;
    for I := 0 to List.Count - 1 do
    begin
      Ranks[I].P := TCatalogPackage(List[I]);
      E := Ranks[I].P.Entry;
      // Reviewed before not, and within each the wanted entry's own site first.
      if (Site <> '') and (E.Site = Site) and E.Offered then Ranks[I].Place := 0
      else if E.Offered then Ranks[I].Place := 1
      else if (Site <> '') and (E.Site = Site) then Ranks[I].Place := 2
      else
        Ranks[I].Place := 3;
      Ranks[I].Named := 3 - NamedFor(E, Name);
      State := tsUntested;
      if Build <> nil then State := TestedWith(E, Build, Widgetset).State;
      case State of
        tsWorks: Ranks[I].Tested := 0;
        tsFails: Ranks[I].Tested := 2;
        else
          Ranks[I].Tested := 1;
      end;
      if State = tsWorks then AnyWorks := True;
      Ranks[I].Liked[0] := E.Ratings;
      Ranks[I].Liked[1] := E.Interest;
      Ranks[I].Liked[2] := E.Installs;
      Ranks[I].Liked[3] := E.Stars;
    end;
    // One that fails here is never taken while another works.
    for I := 0 to High(Ranks) do
      if AnyWorks and (Ranks[I].Tested = 2) then Ranks[I].Fails := 1
      else
        Ranks[I].Fails := 0;
    // In order, best first.  The lists are short.
    for I := 0 to High(Ranks) - 1 do
      for J := I + 1 to High(Ranks) do
        if Better(Ranks[J], Ranks[I], Key) then
        begin
          Swap := Ranks[I];
          Ranks[I] := Ranks[J];
          Ranks[J] := Swap;
        end;
    if Ranked <> nil then
    begin
      Ranked.Clear;
      for I := 0 to High(Ranks) do Ranked.Add(Ranks[I].P);
    end;
    // What the user settled comes before any ranking.
    Result := Chosen(Overrides, True);
    if Result <> nil then
    begin
      Reason := rsWhyYouNamedIt;
      Decided := dbNamed;
    end
    else
    begin
      Result := Chosen(Saved, False);
      if Result <> nil then
      begin
        Reason := rsWhyYouChoseIt;
        Decided := dbSaved;
      end;
    end;
    if Result <> nil then
    begin
      if Ranked <> nil then
      begin
        Ranked.Remove(Result);
        Ranked.Insert(0, Result);
      end;
      Exit;
    end;
    Result := Ranks[0].P;
    Decided := dbRanking;
    if Homed = hsFound then Decided := dbHome
    else if Homed = hsMissing then Decided := dbHomeMissing
    else if Homed = hsNoHome then Decided := dbNoHome
    else if Homed = hsUndecided then Decided := dbUndecided;
    // What decided is what set the winner apart from the next best.
    if Homed = hsFound then Reason := rsWhySiteHome
    else if Homed = hsMissing then Reason := Format(rsWhyHomeMissing, [HomeKey])
    else if Homed = hsNoHome then Reason := rsWhyNoHome
    else if Homed = hsUndecided then Reason := rsWhyHomeUndecided
    else if Length(Ranks) > 1 then Better(Ranks[0], Ranks[1], Reason)
    else
      Reason := rsWhyNoOtherProject;
  finally
    Full.Free;
    List.Free;
  end;
end;

function ChooseNamesake(Candidates: TFPList; const Wanted: string; Build: TBuild; const Widgetset: string; out Reason: string): TCatalogEntry;
type
  TRank = record
    E: TCatalogEntry;
    // Smaller is better in the first four.
    Place, Fails, Named, Tested: integer;
    Liked: array[0..3] of int64;
  end;
var
  Ranks: array of TRank;
  I, Best, Second, Step: integer;
  AnyWorks: boolean;
  State: TTestedState;

{ Which step told A and B apart: 0 review, 1 failing, 2 name, 3 tested, 4 liked, 5 none. }
  function Compare(const A, B: TRank; out Ahead: boolean): integer;
  var
    K: integer;
  begin
    Ahead := A.E.Identity < B.E.Identity;
    if A.Place <> B.Place then
    begin
      Ahead := A.Place < B.Place;
      Exit(0);
    end;
    if A.Fails <> B.Fails then
    begin
      Ahead := A.Fails < B.Fails;
      Exit(1);
    end;
    if A.Named <> B.Named then
    begin
      Ahead := A.Named < B.Named;
      Exit(2);
    end;
    if A.Tested <> B.Tested then
    begin
      Ahead := A.Tested < B.Tested;
      Exit(3);
    end;
    for K := 0 to 3 do
      if A.Liked[K] <> B.Liked[K] then
      begin
        Ahead := A.Liked[K] > B.Liked[K];
        Exit(4);
      end;
    Result := 5;
  end;

  function Better(const A, B: TRank): boolean;
  begin
    Compare(A, B, Result);
  end;

begin
  Result := nil;
  Reason := '';
  if (Candidates = nil) or (Candidates.Count < 2) then Exit;
  SetLength(Ranks, Candidates.Count);
  AnyWorks := False;
  for I := 0 to Candidates.Count - 1 do
  begin
    Ranks[I].E := TCatalogEntry(Candidates[I]);
    if Ranks[I].E.Offered then Ranks[I].Place := 0
    else
      Ranks[I].Place := 1;
    Ranks[I].Named := 3 - NamedFor(Ranks[I].E, Wanted);
    State := tsUntested;
    if Build <> nil then State := TestedWith(Ranks[I].E, Build, Widgetset).State;
    case State of
      tsWorks: Ranks[I].Tested := 0;
      tsFails: Ranks[I].Tested := 2;
      else
        Ranks[I].Tested := 1;
    end;
    if State = tsWorks then AnyWorks := True;
    Ranks[I].Liked[0] := Ranks[I].E.Ratings;
    Ranks[I].Liked[1] := Ranks[I].E.Interest;
    Ranks[I].Liked[2] := Ranks[I].E.Installs;
    Ranks[I].Liked[3] := Ranks[I].E.Stars;
  end;
  for I := 0 to High(Ranks) do
    if AnyWorks and (Ranks[I].Tested = 2) then Ranks[I].Fails := 1
    else
      Ranks[I].Fails := 0;
  Best := 0;
  for I := 1 to High(Ranks) do if Better(Ranks[I], Ranks[Best]) then Best := I;
  Second := -1;
  for I := 0 to High(Ranks) do
    if (I <> Best) and ((Second < 0) or Better(Ranks[I], Ranks[Second])) then Second := I;
  Step := Compare(Ranks[Best], Ranks[Second], AnyWorks);
  case Step of
    0: Reason := rsWhyOnlyReviewed;
    1: Reason := rsWhyOthersFail;
    2: Reason := rsWhyNamedForIt;
    3: Reason := rsWhyWorksHere;
    else
      // Liked alone decides only by a wide margin of stars.
      if (Ranks[Best].E.Stars > 0) and (Ranks[Best].E.Stars >= 5 * Ranks[Second].E.Stars) then Reason := rsWhyMostStarsByFar
      else
        Exit;
  end;
  Result := Ranks[Best].E;
end;

constructor TInstallPlan.Create;
begin
  inherited Create;
  Packages := TFPList.Create;
  Entries := TFPList.Create;
end;

destructor TInstallPlan.Destroy;
begin
  Packages.Free;
  Entries.Free;
  inherited Destroy;
end;

function Present(Known: TObjectList; const Name, Minimum: string; CompilerOnly: boolean): boolean;
var
  J: integer;
  K: TKnownPackage;
begin
  // the compiler's own libraries need no package
  if CompilerOnly and (SameText(Name, 'FCL') or SameText(Name, 'RTL')) then Exit(True);
  for J := 0 to Known.Count - 1 do
  begin
    K := TKnownPackage(Known[J]);
    if SameText(K.Name, Name) and ((K.Shipped or K.Linked) and FileExists(K.Filename)) and (CompareVersions(K.Version, Minimum) >= 0) then Exit(True);
  end;
  Result := False;
end;

function RequirementState(Catalog: TCatalog; Known: TObjectList; const Requirement: TRequirement; CompilerOnly: boolean = False; const Site: string = ''): TRequirementState;
var
  Others: integer;
  Why: string;
begin
  if Present(Known, Requirement.Name, Requirement.Minimum, CompilerOnly) then Exit(rsPresent);
  // Several entries that carry it are no obstacle: one of them is chosen at install.
  if ChooseProvider(Catalog, Requirement.Name, Requirement.Minimum, Site, nil, '', nil, Others, Why) <> nil then Result := rsCatalog
  else
    Result := rsMissing;
end;

function CandidatesJSON(List: TFPList; const PackageName: string; Build: TBuild; const Widgetset: string): TJSONArray;
var
  I: integer;
  E: TCatalogEntry;
  Tested: string;
begin
  Result := TJSONArray.Create;
  for I := 0 to List.Count - 1 do
  begin
    E := TCatalogPackage(List[I]).Entry;
    Tested := 'untested';
    if Build <> nil then
      case TestedWith(E, Build, Widgetset).State of
        tsWorks: Tested := 'works';
        tsFails: Tested := 'fails';
        else
          ;
      end;
    Result.Add(TJSONObject.Create(['name', E.Name, 'key', E.Key, 'site', E.Site, 'identity', E.Identity, 'stars', E.Stars, 'tested', Tested,
      'named', NamedFor(E, PackageName) >= 2, 'reviewed', E.Offered, 'application', E.IsApplication, 'programs', E.Programs, 'copy',
      TCatalogPackage(List[I]).Home = phCopy]));
  end;
end;

function Resolve(Catalog: TCatalog; Wanted: TCatalogEntry; Known: TObjectList; const Only: string = ''; Skipped: TStrings = nil;
  CompilerOnly: boolean = False; Names: TStrings = nil; Build: TBuild = nil; const Widgetset: string = ''; Overrides: TStrings = nil;
  Choices: TJSONArray = nil; Saved: TStrings = nil): TInstallPlan;
var
  Visiting, Done, Ranked: TFPList;
  Selected: TStringList;
  I, Found: integer;
  First: string;
  Plan: TInstallPlan;

{ Where a requirement comes from, written down once for the plan and the log. }
  function Note(const PackageName, From: string): TJSONObject;
  var
    K: integer;
  begin
    Result := nil;
    if Choices = nil then Exit;
    for K := 0 to Choices.Count - 1 do if SameText(Choices.Objects[K].Get('package', ''), PackageName) then Exit;
    Result := TJSONObject.Create(['package', PackageName, 'from', From]);
    Choices.Add(Result);
  end;

  procedure Visit(P: TCatalogPackage); forward;

  { Whether everything C requires can be met.  Nothing it adds is kept. }
  function Usable(C: TCatalogPackage; out Problem: string): boolean;
  var
    WasVisiting, WasDone, WasSelected, WasPackages, WasEntries, WasChoices: integer;
  begin
    WasChoices := 0;
    if Choices <> nil then WasChoices := Choices.Count;
    WasVisiting := Visiting.Count;
    WasDone := Done.Count;
    WasSelected := Selected.Count;
    WasPackages := Plan.Packages.Count;
    WasEntries := Plan.Entries.Count;
    Problem := '';
    try
      Visit(C);
    except
      on X: EPkgError do Problem := X.Message;
    end;
    Result := Problem = '';
    Visiting.Count := WasVisiting;
    Done.Count := WasDone;
    while Selected.Count > WasSelected do Selected.Delete(Selected.Count - 1);
    Plan.Packages.Count := WasPackages;
    Plan.Entries.Count := WasEntries;
    if Choices <> nil then
      while Choices.Count > WasChoices do Choices.Delete(Choices.Count - 1);
  end;

  procedure Visit(P: TCatalogPackage);
  var
    R: TRequirement;
    Dep, C: TCatalogPackage;
    J, K, Others: integer;
    SelectedPackage: TCatalogPackage;
    Why, How, Problem, First, HomeKey, HomeSite, Cause: string;
    Decided: TDecidedBy;
    Homed: THomeState;
    Home: TCatalogPackage;
    O: TJSONObject;
    Candidates: TFPList;
    Unusable: TJSONArray;
  begin
    if Visiting.IndexOf(P) >= 0 then raise EPkgError.CreateFmt(rsDependencyCycle, [P.Name]);
    if Done.IndexOf(P) >= 0 then Exit;
    J := Selected.IndexOf(LowerCase(P.Name));
    if J >= 0 then
    begin
      SelectedPackage := TCatalogPackage(Selected.Objects[J]);
      if SelectedPackage <> P then raise EPkgError.CreateFmt(rsConflictingProviders, [P.Name]);
    end
    else
      Selected.AddObject(LowerCase(P.Name), P);
    Visiting.Add(P);
    for R in P.Requires do
    begin
      if Present(Known, R.Name, R.Minimum, CompilerOnly) then
      begin
        Note(R.Name, 'installed');
        Continue;
      end;
      // A package of the wanted entry itself comes first: the entry may be an older release than the catalog's.
      Dep := nil;
      for J := 0 to Wanted.Packages.Count - 1 do
        if SameText(TCatalogPackage(Wanted.Packages[J]).Name, R.Name) and (CompareVersions(TCatalogPackage(Wanted.Packages[J]).Version, R.Minimum) >= 0) then
          Dep := TCatalogPackage(Wanted.Packages[J]);
      // A requirement met once already is met the same way again.
      J := Selected.IndexOf(LowerCase(R.Name));
      if (Dep = nil) and (J >= 0) and (CompareVersions(TCatalogPackage(Selected.Objects[J]).Version, R.Minimum) >= 0) then
        Dep := TCatalogPackage(Selected.Objects[J])
      else if Dep <> nil then Note(R.Name, 'project')
      else
      begin
        Dep := ChooseProvider(Catalog, R.Name, R.Minimum, Wanted.Site, Build, Widgetset, Overrides, Others, Why, Decided, Saved, Ranked);
        if Dep <> nil then
        begin
          if Decided = dbNamed then How := 'you'
          else if Decided = dbSaved then How := 'saved'
          else
            How := 'ranking';
          Candidates := nil;
          Unusable := nil;
          { The user picks one of those whose own requirements can be met
            when the home the site names is not here, the site decided the
            name has no home or has not decided yet, or only applications
            or copies the site has not looked at carry it.  Cause says which. }
          Homed := HomeState(Catalog, R.Name, R.Minimum, Wanted.Site, HomeKey, HomeSite, Home);
          Cause := '';
          if How = 'ranking' then
            if Homed = hsMissing then Cause := 'home_missing'
            else if Homed = hsNoHome then Cause := 'no_home'
            else if Homed = hsUndecided then Cause := 'undecided'
            else if Dep.Entry.IsApplication then Cause := 'application'
            else if not Dep.Entry.Offered then Cause := 'unreviewed';
          if Cause <> '' then
          begin
            Candidates := TFPList.Create;
            Unusable := TJSONArray.Create;
            // Ranked is filled again by the requirements below.
            Candidates.Assign(Ranked);
            First := '';
            for K := Candidates.Count - 1 downto 0 do
            begin
              C := TCatalogPackage(Candidates[K]);
              if Usable(C, Problem) then Continue;
              Unusable.Insert(0, TJSONObject.Create(['name', C.Entry.Name, 'key', C.Entry.Key, 'identity', C.Entry.Identity, 'problem', Problem]));
              First := Problem;
              Candidates.Delete(K);
            end;
            if Candidates.Count = 0 then
            begin
              Candidates.Free;
              Unusable.Free;
              raise EPkgError.Create(First);
            end;
            if TCatalogPackage(Candidates[0]) <> Dep then Why := rsWhyFirstUsable;
            Dep := TCatalogPackage(Candidates[0]);
          end;
          O := Note(R.Name, 'catalog');
          if O <> nil then
          begin
            O.Add('name', Dep.Entry.Name);
            O.Add('key', Dep.Entry.Key);
            O.Add('site', Dep.Entry.Site);
            O.Add('identity', Dep.Entry.Identity);
            O.Add('reviewed', Dep.Entry.Offered);
            O.Add('application', Dep.Entry.IsApplication);
            O.Add('others', Others);
            O.Add('reason', Why);
            O.Add('how', How);
            O.Add('ask', Candidates <> nil);
            if Candidates <> nil then O.Add('question', Cause);
            // The home the site names, and whether the pick is a copy of it.
            if Homed in [hsFound, hsMissing] then
            begin
              O.Add('home', HomeKey);
              O.Add('home_site', HomeSite);
              O.Add('copy', (Dep.Entry.Key <> HomeKey) or (Dep.Entry.Site <> HomeSite));
            end;
            if Candidates <> nil then
            begin
              O.Add('candidates', CandidatesJSON(Candidates, R.Name, Build, Widgetset));
              O.Add('unusable', Unusable);
              Unusable := nil;
            end;
          end;
          Candidates.Free;
          Unusable.Free;
        end;
      end;
      if Dep = nil then raise EPkgError.CreateFmt(rsMissingDependency, [R.Name, R.Minimum]);
      Visit(Dep);
    end;
    Visiting.Remove(P);
    Done.Add(P);
    Result.Packages.Add(P);
    if Result.Entries.IndexOf(P.Entry) < 0 then Result.Entries.Add(P.Entry);
  end;

  { One package of several: what it added is taken back when it cannot be met. }
  function TryVisit(P: TCatalogPackage): boolean;
  var
    WasDone, WasSelected, WasPackages, WasEntries, WasChoices: integer;
  begin
    WasChoices := 0;
    if Choices <> nil then WasChoices := Choices.Count;
    WasDone := Done.Count;
    WasSelected := Selected.Count;
    WasPackages := Plan.Packages.Count;
    WasEntries := Plan.Entries.Count;
    try
      Visit(P);
      Result := True;
    except
      on E: EPkgError do
      begin
        TryVisit := False;
        Visiting.Clear;
        Done.Count := WasDone;
        while Selected.Count > WasSelected do Selected.Delete(Selected.Count - 1);
        Plan.Packages.Count := WasPackages;
        Plan.Entries.Count := WasEntries;
        if Choices <> nil then
          while Choices.Count > WasChoices do Choices.Delete(Choices.Count - 1);
        if First = '' then First := E.Message;
        if Skipped <> nil then Skipped.Add(P.Name + ': ' + E.Message);
      end;
    end;
  end;

begin
  if Wanted.Packages.Count = 0 then raise EPkgError.CreateFmt(rsNoInstallablePackages, [Wanted.Name]);
  Result := TInstallPlan.Create;
  Plan := Result;
  Visiting := TFPList.Create;
  Done := TFPList.Create;
  Ranked := TFPList.Create;
  Selected := TStringList.Create;
  try
    try
      Found := 0;
      First := '';
      for I := 0 to Wanted.Packages.Count - 1 do
        if Only <> '' then
        begin
          if SameText(TCatalogPackage(Wanted.Packages[I]).Name, Only) then
          begin
            Visit(TCatalogPackage(Wanted.Packages[I]));
            Inc(Found);
          end;
        end
        else if (Names <> nil) and (Names.IndexOf(TCatalogPackage(Wanted.Packages[I]).Name) < 0) then Continue
        else if TryVisit(TCatalogPackage(Wanted.Packages[I])) then Inc(Found);
      if Found = 0 then
        if First <> '' then raise EPkgError.Create(First)
        else if Names <> nil then raise EPkgError.CreateFmt(rsReleaseHoldsNoneInUse, [Wanted.Name, Names.CommaText])
        else
          raise EPkgError.CreateFmt(rsPackageNotFound, [Only]);
    except
      Result.Free;
      raise;
    end;
  finally
    Visiting.Free;
    Done.Free;
    Ranked.Free;
    Selected.Free;
  end;
end;

end.
