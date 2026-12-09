{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

{ D6 Studio's services for its own experts, beside the Open Tools API: code insight, Error Insight, the
  Rename refactoring and the Test Explorer. D6 Studio's BorlandIDEServices answers the interface
  (Supports(BorlandIDEServices, IKitStudioServices, S)); Delphi 6's IDE does not, so an expert that uses
  it leaves those features out there. Both sides include this file in a unit's interface (it needs
  Classes): D6 Studio's SdOtaStudio, the AI harness's AiStudioTools. Its GUID names the interface; the
  declaration may only grow at its end.
  Main thread only. Strings are IDE strings. A place is a file, a line (1-based) and the name on it - its
  Occurrence-th whole-word occurrence on the line (1: the first). A file that is open is read from its
  editor, unsaved changes included. }

type
  IKitStudioServices = interface
    ['{0307469A-C8BE-46C1-8178-48B6CD5653C7}']
    { the declaration of the name: Location 'file'#9'line'#9'column', Text the declaration as code insight
      shows it; False with Problem }
    function FindDeclaration(const FileName: string; Line: Integer; const Name: string; Occurrence: Integer;
      out Location, Text, Problem: string): Boolean;
    { every place of the name's symbol in the project group, the packages beside it and the open files, as
      lines 'file'#9'line'#9'column'#9'D' (its declaration) or 'R'#9'the line''s text'; Symbol what it is }
    function FindReferences(const FileName: string; Line: Integer; const Name: string; Occurrence: Integer;
      Places: TStrings; out Symbol, Problem: string): Boolean;
    { Error Insight's findings in the file's text now, without a compile: lines
      'error|warning|hint'#9'line'#9'column'#9'message' }
    function Diagnostics(const FileName: string; Problems: TStrings; out Problem: string): Boolean;
    { the name renamed to NewName, planned by D6 Studio's Rename and shown in its Refactorings view, where
      the user applies it or not; Summary what it changes }
    function ProposeRename(const FileName: string; Line: Integer; const Name: string; Occurrence: Integer;
      const NewName: string; out Summary, Problem: string): Boolean;
    { a run of the DUnit tests of the test project ProjectFile ('' the active project, else the group's
      first test project) started in the Test Explorer: all of them, or Test - a class (TTestX) or a test
      (TTestX.TestY), either after its unit's name (Unit.TTestX.TestY); False with Problem when it cannot start }
    function StartTests(const ProjectFile, Test: string; out Problem: string): Boolean;
    { the run StartTests started is over }
    function TestsDone: Boolean;
    { the results of that run, one line for each test it was started for: 'passed|failed|error|not run|missing'#9
      'Unit.TClass.Test'#9'ms'#9'file'#9'line'#9'message' (missing: the test host has no such test); Summary its counts,
      with the Test Explorer's own summary when not all ran }
    procedure TestResults(Results: TStrings; out Summary: string);
  end;
