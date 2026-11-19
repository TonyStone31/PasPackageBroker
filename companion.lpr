program companion;

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}
  cthreads,
  {$ENDIF}
  Interfaces,
  Forms,
  pcCommon,
  pcwWorker,
  pcwSites,
  pcwBuilds,
  pcwAddBuild,
  pcwMain;

  // The pictures and the version.  build-window.sh lists them in
  // companion.rc and compiles that into companion.res, which is kept in the
  // repository so that a compiler without a resource compiler can link it.
  {$R companion.res}

begin
  RequireDerivedFormResource := True;
  Application.Scaled := True;
  Application.Title := ProductName;
  Application.Initialize;
  Application.CreateForm(TPcwMainForm, PcwMainForm);
  Application.Run;
end.
