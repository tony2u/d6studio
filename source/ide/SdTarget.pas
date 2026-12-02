{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit SdTarget;

{ D6 Studio - the Delphi this build is for: Delphi 6 (Update 2).

  The IDE was D6 Studio's and knew Delphi 7's names, which are spread over a
  dozen units: the registry key, the folder, the suffix of the packages, the
  names of the design packages. They are here once, so that the next Delphi
  port starts with this unit. }

interface

const
  { the installation's registry key, under HKEY_CURRENT_USER (the user's) and
    HKEY_LOCAL_MACHINE (the machine's; a 32-bit program reads the WOW6432Node
    copy of it, where Delphi 6's installer writes on 64-bit Windows) }
  DelphiKeyPath = 'Software\Borland\Delphi\6.0';

  { where Delphi 6 is installed when its key has no RootDir }
  DefaultDelphiRoot = 'C:\Program Files (x86)\Borland\Delphi6';

  { the suffix Delphi 6 appends to its packages: rtl60.bpl, vcl60.bpl, ... }
  DelphiLibSuffix = '60';

  { the compiler, and the same program with a manifest that makes UTF-8 the
    code page it compiles for (dcc32u8.exe, which the patch's setup puts
    beside dcc32.exe) }
  CompilerName = 'dcc32.exe';
  Utf8CompilerName = 'dcc32u8.exe';

  { the run-time packages a program of the IDE's kind links with }
  RuntimePackages: array[0..4] of string = ('rtl60.bpl', 'vcl60.bpl',
    'dbrtl60.bpl', 'vcldb60.bpl', 'vclx60.bpl');

  { the design packages }
  DesignIdePackage = 'designide60.bpl';
  CoreIdePackage = 'coreide60.bpl';

  { the [FileVersion] of the .dof the IDE writes for a new project (Delphi 6's
    Projects write 6.0) }
  ProjectFileVersion = '6.0';

  { whether the compiler takes a switch for each warning (-W+IDENT): Delphi 7's dcc32 does,
    Delphi 6's does not - it has -W for its warnings in general, and refuses the others with
    "Invalid compiler directive" }
  CompilerHasWarningSwitches = False;

  { the repository (GitHub's "owner/name") this IDE's own updates come from: empty
    when the build has no feed of its own, and then nothing is checked at start-up
    and Help | Check for Updates says that there is nothing to check }
  UpdateChannel = '';

implementation

end.
