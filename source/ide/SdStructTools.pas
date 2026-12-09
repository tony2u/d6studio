{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdStructTools;

{ D6 Studio - Search | Structural Search and Structural Replace for the main window: the library of saved patterns
  (SdStructSearch) kept in the settings - the ready-made ones the first time -, which Error Insight's inspections read
  (InspectPatterns); a search's units (TSdRefactorTools.PlaceFiles), the matches in Search Results, a replacement as a
  refactoring's changes in the Refactorings view, a change each. The main form (SdMain's TAppBuilder) owns one
  TSdStructTools; Search | Structural Search and Structural Replace call it. }

interface

uses
  Classes, Forms, IniFiles, SdDialogs, SdStructSearch;

type
  TSdStructTools = class
  private
    FMain: TForm;                    // the main form (TAppBuilder: this unit's interface cannot name it)
    FPatterns: TStructLibrary;
    FOpts: TStructSearchRec;
    procedure GetUnits(Files: TStrings);
    procedure RunFind(Matcher: TStructMatcher);
    procedure RunReplace(Matcher: TStructMatcher);
  public
    constructor Create(Main: TForm);
    destructor Destroy; override;
    { the saved patterns of the settings ([Structural Patterns]); a first start: the ready-made ones }
    procedure Load(Ini: TCustomIniFile);
    { ... into the settings, and Error Insight's inspections asked to look again }
    procedure Changed;
    { Search | Structural Search (Replace False) and Search | Structural Replace }
    procedure Search(Replace: Boolean);
    property Patterns: TStructLibrary read FPatterns;
  end;


implementation

uses
  Windows, SysUtils, Controls, SdMain, SdFileNames, SdEncoding, SdPasLex, SdEditorOptions, SdRefactor, SdRefactorTools,
  SdSearchResults;

function M(F: TForm): TAppBuilder;
begin
  Result := TAppBuilder(F);
end;

constructor TSdStructTools.Create(Main: TForm);
begin
  inherited Create;
  FMain := Main;
  FPatterns := TStructLibrary.Create;
  FOpts.Recurse := True;
  InspectPatterns := FPatterns;
end;

destructor TSdStructTools.Destroy;
begin
  if InspectPatterns = FPatterns then InspectPatterns := nil;
  FPatterns.Free;
  inherited Destroy;
end;

procedure TSdStructTools.Load(Ini: TCustomIniFile);
begin
  if Ini.SectionExists(StructSection) then FPatterns.Load(Ini)
  else
  begin
    FPatterns.Clear;
    FPatterns.AddStarters;
  end;
  Inc(InspectStamp);
end;

procedure TSdStructTools.Changed;
begin
  PatternsChanged;
end;

{ the Pascal files of the place chosen }
procedure TSdStructTools.GetUnits(Files: TStrings);
var
  I: Integer;
  X: string;
begin
  M(FMain).Refactorings.PlaceFiles(FOpts.Where, FOpts.Directory, '*.pas;*.dpr;*.dpk', FOpts.Recurse, Files);
  for I := Files.Count - 1 downto 0 do
  begin
    X := LowerCase(ExtractFileExt(Files[I]));
    if not ((X = '.pas') or (X = '.dpr') or (X = '.dpk')) then Files.Delete(I);
  end;
end;

procedure TSdStructTools.Search(Replace: Boolean);
var
  Mt: TStructMatcher;
  OK: Boolean;
begin
  FOpts.Replace := Replace;
  if (FOpts.Directory = '') and (M(FMain).CurrentProject <> nil) then
    FOpts.Directory := ExcludeTrailingPathDelimiter(M(FMain).CurrentProject.Dir);
  OK := StructSearchDialog(FMain, FOpts, FPatterns);
  if FOpts.LibChanged then Changed;  // patterns saved, deleted or imported, also when it was cancelled
  if not OK then Exit;
  Mt := TStructMatcher.Create(FOpts.Pattern);
  try
    if Replace then RunReplace(Mt) else RunFind(Mt);
  finally
    Mt.Free;
  end;
end;

procedure TSdStructTools.RunFind(Matcher: TStructMatcher);
var
  Files: TStringList;
  Found: TList;
  I, K, Count, Hit, Unread, LS, LE: Integer;
  Src, Line, Text: string;
  View: TSearchResultsView;
begin
  Files := TStringList.Create;
  Found := TList.Create;
  View := M(FMain).SearchResults;
  Screen.Cursor := crHourGlass;
  try
    GetUnits(Files);
    Count := 0;
    Hit := 0;
    Unread := 0;
    View.BeginResults;
    try
      for I := 0 to Files.Count - 1 do
      begin
        if not M(FMain).Refactorings.RefGetSource(Files[I], Src) then
        begin
          Inc(Unread);
          View.AddResult(Files[I] + ': could not be read', DisplayPath(Files[I]) + ': could not be read');
          Continue;
        end;
        Matcher.FindIn(Src, Found);
        if Found.Count > 0 then Inc(Hit);
        for K := 0 to Found.Count - 1 do
        begin
          LS := LineStartOf(Src, TStructMatch(Found[K]).Start);
          LE := LineEndOf(Src, LS);
          Text := Trim(Copy(Src, LS + 1, LE - LS));
          Line := IntToStr(TStructMatch(Found[K]).Line);
          View.AddResult(Files[I] + '(' + Line + '): ' + Text,
            DisplayPath(Files[I]) + WideString('(' + Line + '): ') + IdeTextToWide(Text));
          TObject(Found[K]).Free;
          Inc(Count);
        end;
        Found.Clear;
      end;
    finally
      View.EndResults;
    end;
    M(FMain).MainServices.ShowStatus(SearchSummary(Count, Hit, Files.Count, Unread, 'file'));
  finally
    Screen.Cursor := crDefault;
    for I := 0 to Found.Count - 1 do TObject(Found[I]).Free;
    Found.Free;
    Files.Free;
  end;
  M(FMain).ShowBottom(BT_SEARCH);
end;

{ every match a change of a refactoring, shown in the Refactorings view - each with its box, nothing changed before
  Apply }
procedure TSdStructTools.RunReplace(Matcher: TStructMatcher);
var
  Files: TStringList;
  Found: TList;
  I, K, Count: Integer;
  Src, Error, Title: string;
  R: TRefactoring;
  Refs: TSdRefactorTools;
begin
  Refs := M(FMain).Refactorings;
  Files := TStringList.Create;
  Found := TList.Create;
  R := nil;
  Screen.Cursor := crHourGlass;
  Refs.RefBegin;
  try
    R := TRefactoring.Create(Refs.RefGetSource);
    GetUnits(Files);
    Count := 0;
    for I := 0 to Files.Count - 1 do
    begin
      if not Refs.RefGetSource(Files[I], Src) then
      begin
        R.Notes.Add(DisplayPath(Files[I]) + ': could not be read');
        Continue;
      end;
      Matcher.FindIn(Src, Found);
      if Found.Count > 0 then R.SetSource(Files[I], Src);
      for K := 0 to Found.Count - 1 do
      begin
        with TStructMatch(Found[K]) do
          R.AddEdit(Files[I], Start, Len, StructReplaceText(FOpts.ReplaceText, TStructMatch(Found[K]), Src));
        TObject(Found[K]).Free;
        Inc(Count);
      end;
      Found.Clear;
    end;
    Title := Trim(StringReplace(StringReplace(FOpts.Pattern, #13, ' ', [rfReplaceAll]), #10, '', [rfReplaceAll]));
    if Length(Title) > 60 then Title := Copy(Title, 1, 57) + '...';
    if Count = 1 then R.Title := Format('Replace ''%s'' (1 match)', [Title])
    else R.Title := Format('Replace ''%s'' (%d matches)', [Title, Count]);
    Screen.Cursor := crDefault;
    if not Refs.RefFinishAndShow(R, Error) then
      MessageBox(FMain.Handle, 'No code matches the pattern.', 'Structural Replace', MB_OK or MB_ICONINFORMATION);
  finally
    Screen.Cursor := crDefault;
    R.Free;
    Refs.RefEnd;
    for I := 0 to Found.Count - 1 do TObject(Found[I]).Free;
    Found.Free;
    Files.Free;
  end;
end;

end.
