{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

program d6build;

{ D6 Studio's command-line build: Delphi 6 projects and project groups built as D6 Studio builds them, their DUnit
  tests run, the results for a build server (SdCiBuild). It links D6 Studio's resources: the version, the manifest
  (UTF-8 as the program's code page, as D6 Studio's), the units a compile links into a program. }

{$APPTYPE CONSOLE}

uses
  SdCiBuild in 'd6build\SdCiBuild.pas',
  SdCiTests in 'd6build\SdCiTests.pas',
  SdCiReport in 'd6build\SdCiReport.pas';

{$R D6Studio.res}
{$R D6StudioRes.res}

begin
  ExitCode := RunCommandLine;
end.