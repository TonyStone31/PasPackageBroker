unit pcResolve;
{$mode objfpc}{$H+}
interface

uses Classes, SysUtils, Contnrs, pcIndex, pcBuilds;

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
{ What to fetch and link for Wanted, in dependency order.  Only names one
  package of the entry; without it every package is tried and those whose
  needs cannot be met are left out and named in Skipped.  CompilerOnly:
  no Lazarus, so only what comes with the compiler counts as present.
  Names, when given, limits the packages tried to those it lists.  A
  dependency is looked for in the wanted entry's own site first. }
function Resolve(Catalog: TCatalog; Wanted: TCatalogEntry; Known: TObjectList; const Only: string = ''; Skipped: TStrings = nil;
  CompilerOnly: boolean = False; Names: TStrings = nil): TInstallPlan;

implementation

uses pcCommon;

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
begin
  if Present(Known, Requirement.Name, Requirement.Minimum, CompilerOnly) then Exit(rsPresent);
  try
    if Catalog.FindPackage(Requirement.Name, Requirement.Minimum, Site) <> nil then Result := rsCatalog
    else
      Result := rsMissing;
  except
    on EPkgError do Result := rsAmbiguous;
  end;
end;

function Resolve(Catalog: TCatalog; Wanted: TCatalogEntry; Known: TObjectList; const Only: string = ''; Skipped: TStrings = nil;
  CompilerOnly: boolean = False; Names: TStrings = nil): TInstallPlan;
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
    J: integer;
    SelectedPackage: TCatalogPackage;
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
      if Dep = nil then Dep := Catalog.FindPackage(R.Name, R.Minimum, Wanted.Site);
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
    WasDone, WasSelected, WasPackages, WasEntries: integer;
  begin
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
