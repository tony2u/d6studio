{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

program D6RemoteDebugger;

{ D6 Studio Remote Debugger: the agent D6 Studio debugs a program on this machine through, from
  another one. It runs where no Delphi 6 is, Windows XP included: no run-time packages.
  Command line: -Minimized (in the notification area), -Hidden (no window, no icon: scripts and
  tests), -Address <IPv4>, -Port <n>, -NoFind (no answer to D6 Studio's Find: the agent an IDE starts for
  itself). }

uses
  ModernMan,
  Forms,
  SdDiag in '..\runtime\SdDiag.pas',
  SdSysInfo in '..\ide\SdSysInfo.pas',
  SdHash in '..\codeinsight\SdHash.pas',
  SdEncoding in '..\editor\SdEncoding.pas',
  SdFileNames in '..\ide\SdFileNames.pas',
  SdDbgTarget in '..\debugger\SdDbgTarget.pas',
  SdRdProto in '..\debugger\SdRdProto.pas',
  SdRdAgent in '..\debugger\SdRdAgent.pas',
  SdRdConfig in 'SdRdConfig.pas',
  SdRdMainForm in 'SdRdMainForm.pas' {RemoteDebuggerForm};

{$R D6RemoteDebuggerRes.res}

begin
  Application.Initialize;
  Application.Title := 'D6 Studio Remote Debugger';
  Application.CreateForm(TRemoteDebuggerForm, RemoteDebuggerForm);
  Application.Run;
end.