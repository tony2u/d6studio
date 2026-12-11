{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdOtaStudio;

{ D6 Studio's services for its own experts beside the Open Tools API (IKitStudioServices and IKitStudioCompletion,
  declared in the experts' kit, KitStudio.inc): BorlandIDEServices answers them through TSdOtaStudio, a service of its
  aggregate (SdOtaServices). Code insight's declaration and places of a name, Error Insight's errors,
  warnings and hints of a file's text, a rename planned and shown in the Refactorings view, a run of the
  Test Explorer's tests, an expert's inline completion (the code editor's ghost text). A place is given as a
  line and the name on it; the texts are the editor's (an open file's unsaved changes included), converted
  from and into the experts' IDE strings. Main thread only. }

interface

uses
  Classes, SdEditorPage;

{$I ..\experts\kit\KitStudio.inc}

type
  TSdOtaStudio = class(TAggregatedObject, IKitStudioServices, IKitStudioCompletion)
  public
    function FindDeclaration(const FileName: string; Line: Integer; const Name: string; Occurrence: Integer;
      out Location, Text, Problem: string): Boolean;
    function FindReferences(const FileName: string; Line: Integer; const Name: string; Occurrence: Integer;
      Places: TStrings; out Symbol, Problem: string): Boolean;
    function Diagnostics(const FileName: string; Problems: TStrings; out Problem: string): Boolean;
    function ProposeRename(const FileName: string; Line: Integer; const Name: string; Occurrence: Integer;
      const NewName: string; out Summary, Problem: string): Boolean;
    function StartTests(const ProjectFile, Test: string; out Problem: string): Boolean;
    function TestsDone: Boolean;
    procedure TestResults(Results: TStrings; out Summary: string);
    procedure SetCompletionProvider(const Provider: IKitCompletionProvider);
    procedure ShowCompletion(Request: Integer; const Text: string; Final: Boolean);
    function ShownCompletion: string;
  end;

{ inline completion: an expert's provider is set; a request for Page's caret, Before and After the code around it,
  Context what else the IDE knows of it and Avoid the suggestions already shown there (nil: none), as the editor
  holds them - its id, answered through Page.ShowInlineCompletion (0: none asked) -; Page's request not wanted any
  more }
function OtaCompletionOn: Boolean;
function OtaAskCompletion(Page: TEditorPage; const Before, After, Context: string; Avoid: TStrings): Integer;
procedure OtaCancelCompletion(Page: TEditorPage);

implementation

uses
  SysUtils, SdFileNames, SdOtaCore, SdCodeInsight, SdUnused, SdInspect, SdEditorOptions, SdDelphiDir, SdRefactor,
  SdProject;

var
  Provider: IKitCompletionProvider;
  AskPage: TEditorPage;       // the page whose request is wanted (nil: none)
  AskId: Integer;             // ... that request
  LastId: Integer;

function OtaCompletionOn: Boolean;
begin
  Result := Provider <> nil;
end;

procedure OtaCancelCompletion(Page: TEditorPage);
var
  Id: Integer;
begin
  if (AskPage = nil) or ((Page <> nil) and (Page <> AskPage)) then Exit;
  Id := AskId;
  AskPage := nil;
  AskId := 0;
  if Provider <> nil then
  try
    Provider.CompletionCancelled(Id);
  except
    OtaCaught('IKitCompletionProvider.CompletionCancelled', False);
  end;
end;

function OtaAskCompletion(Page: TEditorPage; const Before, After, Context: string; Avoid: TStrings): Integer;
var
  Shown: TStringList;
  I: Integer;
begin
  Result := 0;
  OtaCancelCompletion(nil);
  if (Provider = nil) or (Page = nil) then Exit;
  Inc(LastId);
  AskPage := Page;
  AskId := LastId;
  Shown := nil;
  try
    try
      if Avoid <> nil then
      begin
        Shown := TStringList.Create;
        for I := 0 to Avoid.Count - 1 do Shown.Add(OtaFromEditor(Page, Avoid[I]));
      end;
      Provider.CompletionRequested(Page.FileName, OtaFromEditor(Page, Before), OtaFromEditor(Page, After),
        OtaFromEditor(Page, Context), Shown, AskId);
      Result := AskId;
    except
      AskPage := nil;
      AskId := 0;
      OtaCaught('IKitCompletionProvider.CompletionRequested', False);
    end;
  finally
    Shown.Free;
  end;
end;

procedure TSdOtaStudio.SetCompletionProvider(const Provider: IKitCompletionProvider);
begin
  OtaCancelCompletion(nil);
  SdOtaStudio.Provider := Provider;
end;

function TSdOtaStudio.ShownCompletion: string;
var
  Page: TEditorPage;
begin
  Result := '';
  Page := OtaHost.ActivePage;
  if Page <> nil then Result := OtaFromEditor(Page, Page.ShownSuggestion);
end;

procedure TSdOtaStudio.ShowCompletion(Request: Integer; const Text: string; Final: Boolean);
var
  Page: TEditorPage;
begin
  if (AskPage = nil) or (Request <> AskId) then Exit;
  Page := AskPage;
  if Final then
  begin
    AskPage := nil;
    AskId := 0;
  end;
  Page.ShowInlineCompletion(Request, OtaToEditor(Page, Text), Final);
end;

{ a file's text as code insight reads it (the editor's), and the open page of the file (nil: none) }
function SourceAndPage(const FileName: string; out Page: TEditorPage): string;
begin
  Page := OtaHost.FindPage(FileName);
  Result := OtaHost.SourceOf(FileName);
end;

{ editor text of a file as an IDE string: of its page's encoding, or of the file's when it is not open }
function FromEditorOf(const FileName, S: string): string;
begin
  Result := OtaHost.StudioFromEditor(FileName, S);
end;

{ False with Problem when there is no file FileName, open or on the disk }
function FileThere(const FileName: string; out Problem: string): Boolean;
begin
  Result := FileExistsU(FileName) or (OtaHost.FindPage(FileName) <> nil);
  if Result then Problem := '' else Problem := 'There is no file ' + FileName + '.';
end;

function IsNameChar(C: Char): Boolean;
begin
  Result := C in ['A'..'Z', 'a'..'z', '0'..'9', '_', #$80..#$FF];
end;

{ the offset (0-based) after the Occurrence-th whole-word Name (any case) on line Line of Source - where code
  insight takes the name, as at a caret after it; -1 when the line has none. A qualified name (Form1.Button1)
  stands for its last part }
function NameEnd(const Source: string; Line: Integer; Name: string; Occurrence: Integer): Integer;
var
  P, LineEnd, N, K, L: Integer;
begin
  Result := -1;
  K := LastDelimiter('.', Name);
  if K > 0 then Name := Copy(Name, K + 1, MaxInt);
  L := Length(Name);
  if (L = 0) or (Line < 1) then Exit;
  if Occurrence < 1 then Occurrence := 1;
  P := 1;
  N := 1;
  while (N < Line) and (P <= Length(Source)) do
  begin
    if Source[P] = #10 then Inc(N);
    Inc(P);
  end;
  if N < Line then Exit;
  LineEnd := P;
  while (LineEnd <= Length(Source)) and not (Source[LineEnd] in [#13, #10]) do Inc(LineEnd);
  N := 0;
  while P + L <= LineEnd do
  begin
    if SameText(Copy(Source, P, L), Name) and ((P = 1) or not IsNameChar(Source[P - 1])) and
      ((P + L > Length(Source)) or not IsNameChar(Source[P + L])) then
    begin
      Inc(N);
      if N = Occurrence then
      begin
        Result := P - 1 + L;
        Exit;
      end;
    end;
    Inc(P);
  end;
end;

{ the place's offset in FileName's text; False with Problem }
function PlaceOf(const FileName: string; Line: Integer; const Name: string; Occurrence: Integer;
  out Source: string; out Pos: Integer; out Problem: string): Boolean;
var
  Page: TEditorPage;
begin
  Pos := -1;
  Source := '';
  if FileThere(FileName, Problem) then
  begin
    Source := SourceAndPage(FileName, Page);
    Pos := NameEnd(Source, Line, OtaToEditor(Page, Name), Occurrence);
    if Pos < 0 then Problem := Format('Line %d of %s has no name %s.', [Line, ExtractFileName(FileName), Name]);
  end;
  Result := Problem = '';
end;

function TSdOtaStudio.FindDeclaration(const FileName: string; Line: Integer; const Name: string;
  Occurrence: Integer; out Location, Text, Problem: string): Boolean;
var
  Source, F: string;
  Pos: Integer;
  Item: TCIItem;
begin
  Result := False;
  Location := '';
  Text := '';
  if not PlaceOf(FileName, Line, Name, Occurrence, Source, Pos, Problem) then Exit;
  if not IDE.CodeInsight.FindDeclaration(FileName, Source, Pos, Item) or (Item.Line <= 0) then
  begin
    Problem := 'Code insight finds no declaration of ' + Name + ' there (one of the compiler''s own, or one it ' +
      'cannot read).';
    Exit;
  end;
  F := Item.FileName;
  if F = '' then F := FileName;
  Location := F + #9 + IntToStr(Item.Line) + #9 + IntToStr(Item.Col);
  Text := FromEditorOf(F, Item.Decl);
  Result := True;
end;

function TSdOtaStudio.FindReferences(const FileName: string; Line: Integer; const Name: string;
  Occurrence: Integer; Places: TStrings; out Symbol, Problem: string): Boolean;
var
  Source: string;
  Pos, I: Integer;
  Files: TStringList;
  L: TList;
  Info: TCISymbolInfo;
  P: TCIPlace;
  Mark: string;
begin
  Result := False;
  Symbol := '';
  Places.Clear;
  if not PlaceOf(FileName, Line, Name, Occurrence, Source, Pos, Problem) then Exit;
  Files := TStringList.Create;
  L := TList.Create;
  try
    OtaHost.StudioFiles(Files);
    if not IDE.CodeInsight.SymbolPlaces(FileName, Source, Pos, Files, Info, L) then
    begin
      Problem := 'Code insight knows no name ' + Name + ' there.';
      Exit;
    end;
    Symbol := SymbolTitle(Info);
    if Info.FileName <> '' then Symbol := Symbol + Format(', declared in %s, line %d', [Info.FileName, Info.Line]);
    for I := 0 to L.Count - 1 do
    begin
      P := TCIPlace(L[I]);
      if P.Decl then Mark := 'D' else Mark := 'R';
      Places.Add(P.FileName + #9 + IntToStr(P.Line) + #9 + IntToStr(P.Col) + #9 + Mark + #9 +
        Trim(FromEditorOf(P.FileName, P.LineText)));
    end;
    Result := True;
  finally
    FreeObjects(L);
    L.Free;
    Files.Free;
  end;
end;

function TSdOtaStudio.Diagnostics(const FileName: string; Problems: TStrings; out Problem: string): Boolean;
var
  Source: string;
  Errors: TCIErrors;
  Count, I: Integer;
  U: TUnusedResult;
  W: TInspectResult;

  procedure Add(const Kind: string; const E: TCIError);
  begin
    Problems.Add(Kind + #9 + IntToStr(E.Line) + #9 + IntToStr(E.Col) + #9 + FromEditorOf(FileName, E.Msg));
  end;

begin
  Result := False;
  Problems.Clear;
  { the files the editor checks: units, programs and packages - an include file is no whole text }
  if not SameText(ExtractFileExt(FileName), '.pas') and not IsProjectFile(FileName) then
  begin
    Problem := FileName + ' is no unit, program or package: Error Insight checks those.';
    Exit;
  end;
  if not FileThere(FileName, Problem) then Exit;
  Source := OtaHost.SourceOf(FileName);
  if not IDE.CodeInsight.Diagnose(FileName, Source, Errors, Count) then
  begin
    Problem := 'Error Insight could not read ' + FileName + '.';
    Exit;
  end;
  for I := 0 to Count - 1 do Add('error', Errors[I]);
  { warnings and hints as the editor shows them: of a text without errors, those Editor Options turn on }
  if (Count = 0) and EditorOptions.Inspections then
  begin
    W := Inspect(IDE.CodeInsight, FileName, Source, InspectionsFromText(EditorOptions.InspectionsOff));
    try
      if W <> nil then
        for I := 0 to W.Count - 1 do Add('warning', W.Warnings[I]);
    finally
      W.Free;
    end;
  end;
  if (Count = 0) and EditorOptions.FadeUnused then
  begin
    U := FindUnused(IDE.CodeInsight, FileName, Source, nil, DelphiRoot);
    try
      if U <> nil then
        for I := 0 to U.Count - 1 do Add('hint', U.Hints[I]);
    finally
      U.Free;
    end;
  end;
  Result := True;
end;

function TSdOtaStudio.ProposeRename(const FileName: string; Line: Integer; const Name: string;
  Occurrence: Integer; const NewName: string; out Summary, Problem: string): Boolean;
var
  Source: string;
  Pos: Integer;
begin
  Result := False;
  Summary := '';
  if not PlaceOf(FileName, Line, Name, Occurrence, Source, Pos, Problem) then Exit;
  Result := OtaHost.StudioProposeRename(FileName, Source, Pos, Trim(NewName), Summary, Problem);
end;

function TSdOtaStudio.StartTests(const ProjectFile, Test: string; out Problem: string): Boolean;
begin
  Result := OtaHost.StudioStartTests(ProjectFile, Test, Problem);
end;

function TSdOtaStudio.TestsDone: Boolean;
begin
  Result := OtaHost.StudioTestsDone;
end;

procedure TSdOtaStudio.TestResults(Results: TStrings; out Summary: string);
begin
  OtaHost.StudioTestResults(Results, Summary);
end;

end.
