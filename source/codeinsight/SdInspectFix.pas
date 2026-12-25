{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                }
{                                                          }
{**********************************************************}

unit SdInspectFix;

{ D6 Studio - the quick fixes of many findings of a file at once (Project | Inspect Project). Each finding's fix is the
  code editor's (SdQuickFix), planned alone. The fixes go into the text in passes:
  - a pass takes the fixes whose changes do not touch one another - a fix goes in whole or waits for the next pass -,
    one removed declaration at most (two of one var section, each planned with the other there, would leave its var
    behind), and no fix that replaces code with another finding in it while others can go first;
  - its text is checked: one with errors is made again with half of the fixes, a fix that alone gives an error is left
    out;
  - the places of the findings that wait move with the changes, and they are looked for again at those places. }

{$Q-,R-,B-,H+}

interface

uses
  SysUtils, Classes, SdCodeInsight, SdProjectInspect;

type
  TFindingFixer = class
  private
    FCI: TCodeInsight;
    FBefore: TCIGetSourceEvent;
    FFileName, FText: string;
    FItems: TList;                 // the findings not fixed yet (TFixItem)
    FFixed: Integer;
    FNotes: TStringList;
    function GetCI(const FileName: string; var Source: string): Boolean;
    function GetRef(const FileName: string; out Source: string): Boolean;
    function Pass(Limit: Integer; Swallow: Boolean): Integer;
    procedure Drop(Index: Integer; const Reason: string);
    procedure SetText(const S: string);
    function Locate(Rules: TInspectRules; First: Boolean): Boolean;
  public
    { CI: the run's code insight; it reads the file's text from the fixer while it works }
    constructor Create(CI: TCodeInsight);
    destructor Destroy; override;
    { the quick fixes of Findings (TFinding, all of the file FileName, found in its text Source with Rules): the text
      with them. A finding that could not be fixed is a line of Notes }
    function Fix(const FileName, Source: string; Findings: TList; Rules: TInspectRules): string;
    property Fixed: Integer read FFixed;           // how many findings' fixes went into the texts
    property Notes: TStringList read FNotes;
  end;

{ the finding's inspection has a quick fix }
function FindingHasFix(F: TFinding; Rules: TInspectRules): Boolean;

implementation

uses
  SdRefactor, SdQuickFix, SdInspect, SdStructSearch, SdPasLex;

type
  TFixItem = class
  public
    Error: TCIError;             // its place and message in the text as it is now
    Key, Routine, Name, Code: string;
    Line: Integer;               // its line in the text before the fixes, for the notes
    Lost: Boolean;               // its place was inside a change
  end;

  { a change of a pass, with the item it is of }
  TPassEdit = class
  public
    Start, Len: Integer;
    Text: string;
    Item: TFixItem;
  end;

function FindingHasFix(F: TFinding; Rules: TInspectRules): Boolean;
var
  Before: TStructLibrary;
begin
  Result := False;
  if F.State = fsFixed then Exit;
  Before := InspectPatterns;
  InspectPatterns := Rules.Patterns;
  try
    Result := HasQuickFixes(F.Error);
  finally
    InspectPatterns := Before;
  end;
end;

constructor TFindingFixer.Create(CI: TCodeInsight);
begin
  inherited Create;
  FCI := CI;
  FItems := TList.Create;
  FNotes := TStringList.Create;
end;

destructor TFindingFixer.Destroy;
begin
  FreeObjects(FItems);
  FItems.Free;
  FNotes.Free;
  inherited Destroy;
end;

function TFindingFixer.GetCI(const FileName: string; var Source: string): Boolean;
begin
  Result := SameText(FileName, FFileName);
  if Result then Source := FText
  else Result := Assigned(FBefore) and FBefore(FileName, Source);
end;

{ a fix changes its own file alone }
function TFindingFixer.GetRef(const FileName: string; out Source: string): Boolean;
begin
  Source := '';
  Result := SameText(FileName, FFileName);
  if Result then Source := FText;
end;

procedure TFindingFixer.SetText(const S: string);
begin
  FText := S;
  FCI.InvalidateFile(FFileName);
end;

procedure TFindingFixer.Drop(Index: Integer; const Reason: string);
var
  It: TFixItem;
begin
  It := TFixItem(FItems[Index]);
  FNotes.Add(Format('%s(%d): %s', [ExtractFileName(FFileName), It.Line, Reason]));
  It.Free;
  FItems.Delete(Index);
end;

function CompareStarts(Item1, Item2: Pointer): Integer;
begin
  Result := TPassEdit(Item1).Start - TPassEdit(Item2).Start;
  if Result = 0 then Result := TPassEdit(Item1).Len - TPassEdit(Item2).Len;
end;

{ a pass over the items: at most Limit fixes into the text, their number; 0: none could go, -1: the text would have
  errors (nothing changed). Swallow: also a fix that replaces code with another item in it }
function TFindingFixer.Pass(Limit: Integer; Swallow: Boolean): Integer;
var
  Edits, Own, Fixes: TList;
  Q: TRefactoring;
  I, K, J, P, N: Integer;
  It, Other: TFixItem;
  E: TPassEdit;
  R: TRefEdit;
  Error, NewText: string;
  Deleted, Fits: Boolean;
  Errs: TCIErrors;
begin
  Result := 0;
  Edits := TList.Create;
  Own := TList.Create;
  Fixes := TList.Create;
  Deleted := False;
  try
    I := 0;
    while (I < FItems.Count) and (Result < Limit) do
    begin
      It := TFixItem(FItems[I]);
      FreeObjects(Fixes);
      QuickFixes(FCI, FFileName, FText, It.Error, Fixes);
      if Fixes.Count = 0 then
      begin
        Drop(I, 'no quick fix for the code as it is');
        Continue;
      end;
      if (TQuickFix(Fixes[0]).Kind = qfSafeDelete) and Deleted then
      begin
        Inc(I);
        Continue;
      end;
      Q := TRefactoring.Create(GetRef);
      try
        if not PlanQuickFix(Q, FCI, FFileName, FText, TQuickFix(Fixes[0]), False, Error) or (Q.EditCount = 0) then
        begin
          if Error = '' then Error := 'the fix changes nothing';
          Drop(I, Error);
          Continue;
        end;
        Fits := True;
        for K := 0 to Q.Edits.Count - 1 do
        begin
          R := TRefEdit(Q.Edits[K]);
          if not SameText(R.FileName, FFileName) then Fits := False;
          { a change that touches one of another fix waits }
          for J := 0 to Edits.Count - 1 do
            with TPassEdit(Edits[J]) do
              if (R.Start <= Start + Len) and (Start <= R.Start + R.Len) then Fits := False;
          if not Swallow and Fits then
            for J := 0 to FItems.Count - 1 do
            begin
              Other := TFixItem(FItems[J]);
              if (Other <> It) and (Other.Error.Start >= R.Start) and (Other.Error.Start < R.Start + R.Len) then
                Fits := False;
            end;
          if not Fits then Break;
        end;
        if Fits then
        begin
          for K := 0 to Q.Edits.Count - 1 do
          begin
            E := TPassEdit.Create;
            E.Start := TRefEdit(Q.Edits[K]).Start;
            E.Len := TRefEdit(Q.Edits[K]).Len;
            E.Text := TRefEdit(Q.Edits[K]).Text;
            E.Item := It;
            Edits.Add(E);
          end;
          Own.Add(It);
          Inc(Result);
          if TQuickFix(Fixes[0]).Kind = qfSafeDelete then Deleted := True;
        end;
      finally
        Q.Free;
      end;
      Inc(I);
    end;
    if Result = 0 then Exit;
    { the new text: insertions of one fix at one place stay in their order }
    for I := 1 to Edits.Count - 1 do
    begin
      J := I;
      while (J > 0) and (CompareStarts(Edits[J - 1], Edits[J]) > 0) do
      begin
        Edits.Exchange(J - 1, J);
        Dec(J);
      end;
    end;
    NewText := '';
    P := 0;
    for I := 0 to Edits.Count - 1 do
    begin
      E := TPassEdit(Edits[I]);
      NewText := NewText + Copy(FText, P + 1, E.Start - P) + E.Text;
      P := E.Start + E.Len;
    end;
    NewText := NewText + Copy(FText, P + 1, MaxInt);
    Error := FText;
    SetText(NewText);
    if not FCI.Diagnose(FFileName, FText, Errs, N) or (N > 0) then
    begin
      SetText(Error);
      Result := -1;
      Exit;
    end;
    { the items fixed go, the places of the others move }
    for I := 0 to Own.Count - 1 do
    begin
      FItems.Remove(Own[I]);
      TObject(Own[I]).Free;
    end;
    Inc(FFixed, Result);
    for I := 0 to FItems.Count - 1 do
    begin
      It := TFixItem(FItems[I]);
      N := 0;
      for J := 0 to Edits.Count - 1 do
      begin
        E := TPassEdit(Edits[J]);
        if E.Start > It.Error.Start then Break;
        if E.Start + E.Len <= It.Error.Start then Inc(N, Length(E.Text) - E.Len) else It.Lost := True;
      end;
      Inc(It.Error.Start, N);
    end;
  finally
    FreeObjects(Fixes);
    Fixes.Free;
    FreeObjects(Edits);
    Edits.Free;
    Own.Free;
  end;
end;

{ the items found again in the text as it is now: at their places, those whose place was in a change by what they are.
  One not found any more is fixed already - before the first pass (First) the text is not the one inspected. False: the
  text cannot be read }
function TFindingFixer.Locate(Rules: TInspectRules; First: Boolean): Boolean;
var
  L: TList;
  I, K, Line: Integer;
  Reason: string;
  It: TFixItem;
  F: TFinding;
  Hit: Integer;
begin
  L := TList.Create;
  try
    Result := InspectText(FCI, FFileName, FText, Rules, L, Reason, Line);
    if not Result then Exit;
    for I := FItems.Count - 1 downto 0 do
    begin
      It := TFixItem(FItems[I]);
      Hit := -1;
      for K := 0 to L.Count - 1 do
      begin
        F := TFinding(L[K]);
        if (F = nil) or (F.Key <> It.Key) then Continue;
        if not It.Lost and (F.Error.Start = It.Error.Start) or
          It.Lost and (F.Routine = It.Routine) and (F.Name = It.Name) and (F.Code = It.Code) then
        begin
          Hit := K;
          Break;
        end;
      end;
      if Hit < 0 then
      begin
        if First then
        begin
          Drop(I, 'the code has changed since it was inspected');
          Continue;
        end;
        { another fix took it away }
        Inc(FFixed);
        It.Free;
        FItems.Delete(I);
        Continue;
      end;
      F := TFinding(L[Hit]);
      It.Error := F.Error;
      It.Routine := F.Routine;
      It.Name := F.Name;
      It.Code := F.Code;
      It.Lost := False;
      TObject(L[Hit]).Free;
      L[Hit] := nil;
    end;
  finally
    FreeObjects(L);
    L.Free;
  end;
end;

function TFindingFixer.Fix(const FileName, Source: string; Findings: TList; Rules: TInspectRules): string;
var
  I, N, Limit: Integer;
  Swallow: Boolean;
  It: TFixItem;
  F: TFinding;
  Before: TStructLibrary;
begin
  FFileName := FileName;
  FreeObjects(FItems);
  for I := 0 to Findings.Count - 1 do
  begin
    F := TFinding(Findings[I]);
    if F.State = fsFixed then Continue;
    It := TFixItem.Create;
    It.Error := F.Error;
    It.Key := F.Key;
    It.Line := F.Error.Line;
    FItems.Add(It);
  end;
  FBefore := FCI.OnGetSource;
  FCI.OnGetSource := GetCI;
  Before := InspectPatterns;
  InspectPatterns := Rules.Patterns;
  try
    SetText(Source);
    Limit := MaxInt;
    Swallow := False;
    if not Locate(Rules, True) then
      while FItems.Count > 0 do Drop(0, 'the text has errors or could not be read');
    while FItems.Count > 0 do
    begin
      N := Pass(Limit, Swallow);
      if N > 0 then
      begin
        Limit := MaxInt;
        Swallow := False;
        if FItems.Count = 0 then Break;
        if not Locate(Rules, False) then
        begin
          while FItems.Count > 0 do Drop(0, 'the text could not be read again');
          Break;
        end;
      end
      else if N < 0 then
      begin
        { a text with errors: fewer at once, at last each alone }
        if Limit > FItems.Count then Limit := FItems.Count;
        if Limit = 1 then
        begin
          Drop(0, 'the fix would give code that does not compile');
          Limit := MaxInt;
        end
        else Limit := Limit div 2;
      end
      else if FItems.Count > 0 then
      begin
        if Swallow then
        begin
          while FItems.Count > 0 do Drop(0, 'the fix could not be made');
          Break;
        end;
        Swallow := True;
      end;
    end;
    Result := FText;
  finally
    InspectPatterns := Before;
    FCI.OnGetSource := FBefore;
    FCI.InvalidateFile(FFileName);
    FreeObjects(FItems);
  end;
end;

end.
