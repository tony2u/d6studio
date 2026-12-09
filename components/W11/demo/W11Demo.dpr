{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

program W11Demo;

{ The gallery of the Windows 11 components (the folder above). build.ps1 builds
  it; in the IDE, add .. to the project's search path (not needed where
  D6 Studio's Setup installed the demo: the units are on the library path). Start
  reading in W11DemoMain.pas.

  ModernManUtf8, first in the uses clause, links the manifest that gives the
  program Common Controls 6, per-monitor DPI awareness and UTF-8 as its code
  page. }

uses
  ModernManUtf8,
  Forms,
  W11DemoMain in 'W11DemoMain.pas' {W11DemoForm};

begin
  { the main form's taskbar button: the modernized VCL's variable, RAD Studio's Application property (Win64) }
{$IFDEF UNICODE}
  Application.MainFormOnTaskbar := True;
{$ELSE}
  MainFormOnTaskbar := True;
{$ENDIF}
  Application.Initialize;
  Application.Title := 'Windows 11 Components';
  Application.CreateForm(TW11DemoForm, W11DemoForm);
  Application.Run;
end.