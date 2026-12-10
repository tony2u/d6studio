{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit AiProcess;

{ Console programs run by the AI harness (dcc32 of compile_project), their output captured -
  ..\kit\KitProcess.inc, shared with the other experts. }

interface

uses
  Windows, SysUtils, Classes;

{$DEFINE KIT_INTERFACE}
{$I ..\kit\KitProcess.inc}
{$UNDEF KIT_INTERFACE}

{ RunProcessEx with CommandLine and Dir as IDE strings, stdout and stderr into Output }
function RunConsole(const CommandLine, Dir: string; out Output: string; TimeoutMs: Cardinal;
  Cancelled: TKitCancelQuery; out Ended: TKitRunEnd): Integer;

implementation

uses
  Registry, AiText;

{$I ..\kit\KitProcess.inc}

function RunConsole(const CommandLine, Dir: string; out Output: string; TimeoutMs: Cardinal;
  Cancelled: TKitCancelQuery; out Ended: TKitRunEnd): Integer;
var
  Errors: string;
begin
  Result := RunProcessEx(CodePageToWide(CommandLine, CP_ACP), CodePageToWide(Dir, CP_ACP), nil, True,
    Output, Errors, TimeoutMs, Cancelled, Ended);
end;

end.
