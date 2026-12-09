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

implementation

uses
  Registry, AiText;

{$I ..\kit\KitProcess.inc}

end.