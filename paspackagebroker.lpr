{ PasPackageBroker
  Copyright (C) 2026 Tony Stone
  SPDX-License-Identifier: 0BSD (the text is in the file LICENSE) }

program paspackagebroker;

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}
  cthreads,
  {$ENDIF}
  Interfaces,
  Forms,
  LCLTranslator,
  pcCommon,
  pcwWorker,
  pcwSites,
  pcwBuilds,
  pcwAddBuild,
  pcwMain;

  // The pictures and the version.  build-window.sh lists them in
  // paspackagebroker.rc and compiles that into paspackagebroker.res, which is kept in the
  // repository so that a compiler without a resource compiler can link it.
  {$R paspackagebroker.res}

begin
  // A translation: languages/paspackagebroker.<language>.po beside the program.
  SetDefaultLang('', 'languages', 'paspackagebroker');
  RequireDerivedFormResource := True;
  Application.Scaled := True;
  Application.Title := ProductName;
  Application.Initialize;
  Application.CreateForm(TPcwMainForm, PcwMainForm);
  Application.Run;
end.
