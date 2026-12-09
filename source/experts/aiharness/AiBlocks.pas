{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit AiBlocks;

{ The AI harness's view of blocks of rich text - the chat's transcript: ..\kit\KitBlocks.inc, shared with the other
  experts. }

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, ExtCtrls, AiUI;

{$DEFINE KIT_INTERFACE}
{$I ..\kit\KitBlocks.inc}
{$UNDEF KIT_INTERFACE}

implementation

{$I ..\kit\KitBlocks.inc}

end.
