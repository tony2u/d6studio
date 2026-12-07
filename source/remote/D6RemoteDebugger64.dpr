{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

program D6RemoteDebugger64;

{ D6 Studio Remote Debugger for 64-bit programs: the agent of D6RemoteDebugger.dpr built by RAD Studio's dcc64
  (the project's Target platform is Win64), through which D6 Studio - a 32-bit program, which Windows does not let
  debug a 64-bit one - debugs a Win64 program on this machine or another. The same sources: the units of either
  compiler. Command line as D6RemoteDebugger.exe's. }

uses
  ModernMan,
  Forms,
  SdDiag in '..\runtime\SdDiag.pas',
  SdSysInfo in '..\ide\SdSysInfo.pas',
  SdHash in '..\codeinsight\SdHash.pas',
  SdDbgTarget in '..\debugger\SdDbgTarget.pas',
  SdRdProto in '..\debugger\SdRdProto.pas',
  SdSampleLoop in '..\debugger\SdSampleLoop.pas',
  SdRdSampler in '..\debugger\SdRdSampler.pas',
  SdRdAgent in '..\debugger\SdRdAgent.pas',
  SdRdConfig in 'SdRdConfig.pas',
  SdRdMainForm in 'SdRdMainForm.pas' {RemoteDebuggerForm};

{$R D6RemoteDebuggerRes.res}

begin
  Application.Initialize;
  Application.Title := 'D6 Studio Remote Debugger (64-bit)';
  Application.CreateForm(TRemoteDebuggerForm, RemoteDebuggerForm);
  Application.Run;
end.
