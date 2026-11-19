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

  // The pictures and the version, listed by build-window.sh.
  {$R companion.rc}

begin
  RequireDerivedFormResource := True;
  Application.Scaled := True;
  Application.Title := ProductName;
  Application.Initialize;
  Application.CreateForm(TPcwMainForm, PcwMainForm);
  Application.Run;
end.
