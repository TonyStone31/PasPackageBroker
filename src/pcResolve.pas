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

  // How one requirement of a package is met for an installation.
  TRequirementState = (rsPresent, rsCatalog, rsMissing, rsAmbiguous);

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
{ The one package that meets a requirement when several entries carry
  it, or nil when none does.  The order: an entry of Site before other
  sites and a reviewed entry before one that is not; never one whose
  build reports fail with Build while another works; then the entry that
  is named for the package; then the one with the most stars; then one
  that works with Build before an untested one; then ratings, interest
  and installs.  Overrides
  holds lines "package=key" that settle it.  Others is how many more
  entries carry it, Reason says what decided. }
function ChooseProvider(Catalog: TCatalog; const Name, Minimum, Site: string; Build: TBuild; const Widgetset: string; Overrides: TStrings;
  out Others: integer; out Reason: string): TCatalogPackage;
{ Of several entries that answer to the name Wanted, the one meant when
  the choice is clear: it is reviewed and the others are not, or it is
  ahead by not failing here, by being named for Wanted, or by working
  with Build, or it has at least five times the stars of the next one.
  nil when it is not clear.  Reason says what decided. }
function ChooseNamesake(Candidates: TFPList; const Wanted: string; Build: TBuild; const Widgetset: string; out Reason: string): TCatalogEntry;
{ "1 other project carries a copy", "3 other projects carry a copy". }
function OthersText(Others: integer): string;
{ What to fetch and link for Wanted, in dependency order.  Only names one
  package of the entry; without it every package is tried and those whose
  needs cannot be met are left out and named in Skipped.  CompilerOnly:
  no Lazarus, so only what comes with the compiler counts as present.
  Names, when given, limits the packages tried to those it lists.  A
  requirement that several entries carry is settled by ChooseProvider
  for Build, and each such choice is added to Choices as an object with
  package, name, key, site, others and reason. }
function Resolve(Catalog: TCatalog; Wanted: TCatalogEntry; Known: TObjectList; const Only: string = ''; Skipped: TStrings = nil;
  CompilerOnly: boolean = False; Names: TStrings = nil; Build: TBuild = nil; const Widgetset: string = ''; Overrides: TStrings = nil; Choices: TJSONArray = nil): TInstallPlan;

implementation

uses pcCommon, pcReport;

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

function OthersText(Others: integer): string;
begin
  if Others = 1 then Result := '1 other project carries a copy'
  else
    Result := IntToStr(Others) + ' other projects carry a copy';
end;

function ChooseProvider(Catalog: TCatalog; const Name, Minimum, Site: string; Build: TBuild; const Widgetset: string; Overrides: TStrings;
  out Others: integer; out Reason: string): TCatalogPackage;
type
  TRank = record
    P: TCatalogPackage;
    // Smaller is better in every field.
    Place, Fails, Named, Tested: integer;
    Liked: array[0..3] of int64;
  end;
var
  List: TFPList;
  Ranks: array of TRank;
  I, J, Best, Second: integer;
  E: TCatalogEntry;
  Key: string;
  AnyWorks: boolean;
  State: TTestedState;

  function Better(const A, B: TRank; out Why: string): boolean;
  var
    K: integer;
  begin
    Why := '';
    if A.Place <> B.Place then
    begin
      if A.Place < B.Place then
        if A.Place = 0 then Why := 'it is a reviewed entry of the same site'
        else if (A.Place = 1) and (B.Place > 1) then Why := 'it is an entry of the same site'
        else
          Why := 'it is a reviewed entry';
      Exit(A.Place < B.Place);
    end;
    if A.Fails <> B.Fails then
    begin
      Why := 'it does not fail with this installation';
      Exit(A.Fails < B.Fails);
    end;
    if A.Named <> B.Named then
    begin
      Why := 'the project is named for the package';
      Exit(A.Named < B.Named);
    end;
    // then the copy most people use: big programs that carry a copy
    // are kept behind by the name above
    if A.Liked[3] <> B.Liked[3] then
    begin
      Why := 'it has the most stars';
      Exit(A.Liked[3] > B.Liked[3]);
    end;
    if A.Tested <> B.Tested then
    begin
      Why := 'it works with this installation';
      Exit(A.Tested < B.Tested);
    end;
    for K := 0 to 3 do
      if A.Liked[K] <> B.Liked[K] then
      begin
        Why := 'it is the most used';
        Exit(A.Liked[K] > B.Liked[K]);
      end;
    // Nothing tells them apart: the key decides, so the choice is the same every time.
    Why := 'nothing else tells the copies apart';
    Result := A.P.Entry.Identity < B.P.Entry.Identity;
  end;

begin
  Result := nil;
  Others := 0;
  Reason := '';
  List := TFPList.Create;
  try
    Catalog.FindProviders(Name, Minimum, List);
    if List.Count = 0 then Exit;
    // What the user settled comes before any ranking.
    if Overrides <> nil then
      for I := 0 to Overrides.Count - 1 do
        if SameText(Overrides.Names[I], Name) then
        begin
          Key := Overrides.ValueFromIndex[I];
          for J := 0 to List.Count - 1 do
            if (TCatalogPackage(List[J]).Entry.Key = Key) or (TCatalogPackage(List[J]).Entry.Identity = Key) then
            begin
              Others := List.Count - 1;
              Reason := 'you named it';
              Exit(TCatalogPackage(List[J]));
            end;
          raise EPkgError.Create('No entry with the key ' + Key + ' carries ' + Name + ' at ' + Minimum + ' or newer.');
        end;
    Others := List.Count - 1;
    if List.Count = 1 then Exit(TCatalogPackage(List[0]));
    SetLength(Ranks, List.Count);
    AnyWorks := False;
    for I := 0 to List.Count - 1 do
    begin
      Ranks[I].P := TCatalogPackage(List[I]);
      E := Ranks[I].P.Entry;
      // The wanted entry's own site first, as before, and reviewed before not.
      if (Site <> '') and (E.Site = Site) and E.Offered then Ranks[I].Place := 0
      else if (Site <> '') and (E.Site = Site) then Ranks[I].Place := 1
      else if E.Offered then Ranks[I].Place := 2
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
    Best := 0;
    for I := 1 to High(Ranks) do if Better(Ranks[I], Ranks[Best], Key) then Best := I;
    // What decided is what set the winner apart from the next best.
    Second := -1;
    for I := 0 to High(Ranks) do
      if (I <> Best) and ((Second < 0) or Better(Ranks[I], Ranks[Second], Key)) then Second := I;
    Better(Ranks[Best], Ranks[Second], Reason);
    Result := Ranks[Best].P;
  finally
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
    0: Reason := 'it is reviewed and the others are not';
    1: Reason := 'the others fail with this installation';
    2: Reason := 'the project is named for it';
    3: Reason := 'it works with this installation';
    else
      // Liked alone decides only by a wide margin of stars.
      if (Ranks[Best].E.Stars > 0) and (Ranks[Best].E.Stars >= 5 * Ranks[Second].E.Stars) then Reason := 'it has the most stars by far'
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

function Resolve(Catalog: TCatalog; Wanted: TCatalogEntry; Known: TObjectList; const Only: string = ''; Skipped: TStrings = nil;
  CompilerOnly: boolean = False; Names: TStrings = nil; Build: TBuild = nil; const Widgetset: string = ''; Overrides: TStrings = nil; Choices: TJSONArray = nil): TInstallPlan;
var
  Visiting, Done: TFPList;
  Selected: TStringList;
  I, Found: integer;
  First: string;
  Plan: TInstallPlan;

  procedure Visit(P: TCatalogPackage);
  var
    R: TRequirement;
    Dep: TCatalogPackage;
    J, Others: integer;
    SelectedPackage: TCatalogPackage;
    Why: string;
    Noted: boolean;
  begin
    if Visiting.IndexOf(P) >= 0 then raise EPkgError.Create('Dependency cycle at ' + P.Name);
    if Done.IndexOf(P) >= 0 then Exit;
    J := Selected.IndexOf(LowerCase(P.Name));
    if J >= 0 then
    begin
      SelectedPackage := TCatalogPackage(Selected.Objects[J]);
      if SelectedPackage <> P then raise EPkgError.Create('Conflicting providers for ' + P.Name);
    end
    else
      Selected.AddObject(LowerCase(P.Name), P);
    Visiting.Add(P);
    for R in P.Requires do
    begin
      if Present(Known, R.Name, R.Minimum, CompilerOnly) then Continue;
      // A package of the wanted entry itself comes first: the entry may be an older release than the catalog's.
      Dep := nil;
      for J := 0 to Wanted.Packages.Count - 1 do
        if SameText(TCatalogPackage(Wanted.Packages[J]).Name, R.Name) and (CompareVersions(TCatalogPackage(Wanted.Packages[J]).Version, R.Minimum) >= 0) then
          Dep := TCatalogPackage(Wanted.Packages[J]);
      if Dep = nil then
      begin
        Dep := ChooseProvider(Catalog, R.Name, R.Minimum, Wanted.Site, Build, Widgetset, Overrides, Others, Why);
        // A choice among several is written down once, for the plan and the log.
        if (Dep <> nil) and (Others > 0) and (Choices <> nil) then
        begin
          Noted := False;
          for J := 0 to Choices.Count - 1 do if SameText(Choices.Objects[J].Get('package', ''), R.Name) then Noted := True;
          if not Noted then
            Choices.Add(TJSONObject.Create(['package', R.Name, 'name', Dep.Entry.Name, 'key', Dep.Entry.Key, 'site', Dep.Entry.Site, 'others', Others, 'reason', Why]));
        end;
      end;
      if Dep = nil then raise EPkgError.Create('Missing dependency: ' + R.Name + ' (minimum ' + R.Minimum + ')');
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
  if Wanted.Packages.Count = 0 then raise EPkgError.Create('Entry has no installable packages: ' + Wanted.Name);
  Result := TInstallPlan.Create;
  Plan := Result;
  Visiting := TFPList.Create;
  Done := TFPList.Create;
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
        else if Names <> nil then raise EPkgError.Create('The release of ' + Wanted.Name + ' holds none of the packages in use: ' + Names.CommaText)
        else
          raise EPkgError.Create('Package not found: ' + Only);
    except
      Result.Free;
      raise;
    end;
  finally
    Visiting.Free;
    Done.Free;
    Selected.Free;
  end;
end;

end.
