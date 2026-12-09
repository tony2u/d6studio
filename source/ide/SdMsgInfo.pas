{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdMsgInfo;

{ D6 Studio - Additional Message Info (View | Additional Message Info): Delphi 6's
  Message Hints. Every compiler message is matched against the patterns of msginfo70.ini (Delphi's
  Bin\msginfo70.ini; D6 Studio's own copy in its settings folder once the user edits it): a
  section per kind - Hint, Warning, Error, Fatal Error -, a line per pattern,
  <pattern>=<explanation>. The view lists each message that has an explanation with it; an
  explanation that is a URL is blue and a double click opens it.

  The patterns are Delphi's simple regular expressions: "." any character, "*" the one before any
  number of times, "\" the next one as it is, "$" at the end the end of the message; anything
  else stands for itself. A pattern matches anywhere in the message, letter case aside. A pattern is
  tried only on a message that holds the longest run of letters the pattern needs (RequiredText), and
  a message's explanation is found once (a compile repeats its messages). The view is filled when it
  is seen: a compile while it is hidden keeps its messages until it shows (Shown). }

interface

uses
  Windows, SysUtils, Classes, Graphics, Controls, StdCtrls, SdProject, SdHash;

type
  TMsgHints = class
  private
    FSections: TStringList;          // section name -> its patterns and explanations (Objects)
    FLoaded: string;                 // the file and its date when it was read
    FFound: TTextMap;                // kind and message (without its place) -> the pattern's index + 1, nil none
  public
    constructor Create;
    destructor Destroy; override;
    { reads the file when it is another or has changed since (the user edits it) }
    procedure Load;
    function Explain(Kind: TMsgKind; const Text: string): string;    // '' none
  end;

  { the view: a message and its explanation, two lines each - the rows of a list of the main form's
    .dfm (MsgHintsList), which this draws and whose double click opens a link: it sets their events
    (the handlers are no form's) }
  TSdMessageHints = class
  private
    FList: TListBox;
    FHints: TMsgHints;
    FPending: TStringList;           // the last compile's messages (their kinds the objects) ...
    FStale: Boolean;                 // ... not listed yet: the view was hidden
    procedure DrawHint(Control: TWinControl; Index: Integer; Rect: TRect; State: TOwnerDrawState);
    procedure HintDblClick(Sender: TObject);
    procedure Fill;
  public
    constructor Create(AList: TListBox);
    destructor Destroy; override;
    { the messages of a compile (TCompilerMessage; nil: none): the ones with an explanation are
      listed - now while the view shows, else when it is shown }
    procedure ShowMessages(List: TList);
    { the view has become visible: the messages of the last compile listed if they are not }
    procedure Shown;
    function SelectedText: string;   // message and explanation of the chosen row
    function AllText: string;
    procedure FontChanged;
    property List: TListBox read FList;
  end;

{ the file the explanations come from: D6 Studio's copy, else Delphi's }
function MsgInfoFile: string;
{ D6 Studio's copy of the file (made from Delphi's when there is none), for editing }
function EditableMsgInfoFile: string;
function PatternMatches(const Pattern, Text: string): Boolean;
{ the longest run of characters every text Pattern matches holds, in capitals ('' none): a text without
  it is no match }
function RequiredText(const Pattern: string): string;

implementation

uses
  SdSettings, SdDelphiDir, SdUI, SdEncoding, SdEditorPage;

type
  { a section of the file: its patterns and their explanations, in the file's order, and the text
    each pattern needs (RequiredText) }
  TMsgSection = class
  public
    Patterns, Texts, Needs: TStringList;
    constructor Create;
    destructor Destroy; override;
  end;

constructor TMsgSection.Create;
begin
  inherited Create;
  Patterns := TStringList.Create;
  Texts := TStringList.Create;
  Needs := TStringList.Create;
end;

destructor TMsgSection.Destroy;
begin
  Needs.Free;
  Texts.Free;
  Patterns.Free;
  inherited Destroy;
end;

function OwnFile: string;
begin
  { a name of its own - in Delphi's Bin, msginfo70.ini is Delphi's }
  Result := SettingsDir + 'D6Studio.msginfo.ini';
end;

function MsgInfoFile: string;
begin
  Result := OwnFile;
  if not FileExists(Result) then Result := DelphiBin + 'msginfo70.ini';
end;

function EditableMsgInfoFile: string;
begin
  Result := OwnFile;
  if not FileExists(Result) and FileExists(DelphiBin + 'msginfo70.ini') then
  begin
    ForceDirectories(ExtractFilePath(Result));
    CopyFile(PChar(DelphiBin + 'msginfo70.ini'), PChar(Result), True);
  end;
end;

function MatchAt(const Pat: string; PI: Integer; const S: string; SI: Integer): Boolean;
var
  C: Char;
  Lit: Boolean;
  Next: Integer;

  function Fits(K: Integer): Boolean;
  begin
    Result := (K <= Length(S)) and (((C = '.') and not Lit) or (UpCase(S[K]) = UpCase(C)));
  end;

begin
  if PI > Length(Pat) then
  begin
    Result := True;
    Exit;
  end;
  Lit := (Pat[PI] = '\') and (PI < Length(Pat));
  if Lit then
  begin
    C := Pat[PI + 1];
    Next := PI + 2;
  end
  else
  begin
    C := Pat[PI];
    Next := PI + 1;
  end;
  if (Next <= Length(Pat)) and (Pat[Next] = '*') then
  begin
    { the atom any number of times: as few as will do }
    Inc(Next);
    Result := True;
    if MatchAt(Pat, Next, S, SI) then Exit;
    while Fits(SI) do
    begin
      Inc(SI);
      if MatchAt(Pat, Next, S, SI) then Exit;
    end;
    Result := False;
    Exit;
  end;
  if (C = '$') and not Lit and (Next > Length(Pat)) then
  begin
    Result := SI > Length(S);
    Exit;
  end;
  Result := Fits(SI) and MatchAt(Pat, Next, S, SI + 1);
end;

function PatternMatches(const Pattern, Text: string): Boolean;
var
  I: Integer;
begin
  Result := True;
  for I := 1 to Length(Text) + 1 do
    if MatchAt(Pattern, 1, Text, I) then Exit;
  Result := False;
end;

{ the atoms of the pattern as MatchAt reads them: a run of atoms that each must match one character,
  each a character of its own (not "." nor the end's "$"), lies in the text as it is; an atom with "*"
  after it may be missing and ends a run }
function RequiredText(const Pattern: string): string;
var
  I, Next: Integer;
  C: Char;
  Lit: Boolean;
  Run: string;

  procedure EndRun;
  begin
    if Length(Run) > Length(Result) then Result := Run;
    Run := '';
  end;

begin
  Result := '';
  Run := '';
  I := 1;
  while I <= Length(Pattern) do
  begin
    Lit := (Pattern[I] = '\') and (I < Length(Pattern));
    if Lit then
    begin
      C := Pattern[I + 1];
      Next := I + 2;
    end
    else
    begin
      C := Pattern[I];
      Next := I + 1;
    end;
    if (Next <= Length(Pattern)) and (Pattern[Next] = '*') then
    begin
      EndRun;
      Inc(Next);
    end
    else if not Lit and ((C = '.') or ((C = '$') and (Next > Length(Pattern)))) then EndRun
    else Run := Run + UpCase(C);
    I := Next;
  end;
  EndRun;
end;

{ ---------------------------------------------------------------- TMsgHints }

constructor TMsgHints.Create;
begin
  inherited Create;
  FSections := TStringList.Create;
  FFound := TTextMap.Create(1024);
end;

destructor TMsgHints.Destroy;
var
  I: Integer;
begin
  for I := 0 to FSections.Count - 1 do FSections.Objects[I].Free;
  FSections.Free;
  FFound.Free;
  inherited Destroy;
end;

procedure TMsgHints.Load;
var
  L: TStringList;
  Cur: TMsgSection;
  I, P: Integer;
  F, S: string;
begin
  F := MsgInfoFile;
  S := F + '|' + IntToStr(FileAge(F));
  if S = FLoaded then Exit;
  FLoaded := S;
  for I := 0 to FSections.Count - 1 do FSections.Objects[I].Free;
  FSections.Clear;
  FFound.Clear;
  if not FileExists(F) then Exit;
  L := TStringList.Create;
  try
    { read as the editor reads it - D6 Studio's copy is edited there and keeps the encoding it
      has (the system code page, UTF-8 with or without its mark) - into the IDE's text, the
      messages' }
    L.Text := ReadSourceFileAs(F, IdeEncoding);
    Cur := nil;
    for I := 0 to L.Count - 1 do
    begin
      S := Trim(L[I]);
      if (S = '') or (S[1] = ';') then Continue;
      if S[1] = '[' then
      begin
        Cur := TMsgSection.Create;
        FSections.AddObject(Copy(S, 2, Length(S) - 2), Cur);
        Continue;
      end;
      { the pattern ends at the first '=' (the explanation may have its own): split here once, not
        for every message }
      P := Pos('=', S);
      if (Cur <> nil) and (P > 1) then
      begin
        Cur.Patterns.Add(Copy(S, 1, P - 1));
        Cur.Texts.Add(Copy(S, P + 1, MaxInt));
        Cur.Needs.Add(RequiredText(Copy(S, 1, P - 1)));
      end;
    end;
  finally
    L.Free;
  end;
end;

function TMsgHints.Explain(Kind: TMsgKind; const Text: string): string;
const
  Names: array[TMsgKind] of string = ('', 'Hint', 'Warning', 'Error', 'Fatal Error');
var
  I, K, P: Integer;
  Sec: TMsgSection;
  M, U, Key: string;
  Found: TObject;
begin
  Result := '';
  { the message without its "[Error] Unit1.pas(30): " }
  M := Text;
  P := Pos('): ', M);
  if P > 0 then M := Copy(M, P + 3, MaxInt)
  else if Pos('] ', M) > 0 then M := Copy(M, Pos('] ', M) + 2, MaxInt);
  I := FSections.IndexOf(Names[Kind]);
  if I < 0 then Exit;
  Sec := TMsgSection(FSections.Objects[I]);
  { the patterns match letter case aside, as the map finds its keys }
  Key := Names[Kind] + #1 + M;
  if FFound.Find(Key, Found) then
  begin
    if Found <> nil then Result := Sec.Texts[Integer(Found) - 1];
    Exit;
  end;
  U := UpperCase(M);
  Found := nil;
  for K := 0 to Sec.Patterns.Count - 1 do
    if ((Sec.Needs[K] = '') or (Pos(Sec.Needs[K], U) > 0)) and PatternMatches(Sec.Patterns[K], M) then
    begin
      Result := Sec.Texts[K];
      Found := TObject(K + 1);
      Break;
    end;
  FFound.Add(Key, Found);
end;

{ ---------------------------------------------------------------- TSdMessageHints }

constructor TSdMessageHints.Create(AList: TListBox);
begin
  inherited Create;
  FList := AList;
  FHints := TMsgHints.Create;
  FPending := TStringList.Create;
  FList.DoubleBuffered := True;
  FList.OnDrawItem := DrawHint;
  FList.OnDblClick := HintDblClick;
end;

destructor TSdMessageHints.Destroy;
var
  I: Integer;
begin
  { the list is the main form's: it is still there when the form frees this (and keeps no rows) }
  for I := 0 to FList.Items.Count - 1 do FList.Items.Objects[I].Free;
  FList.Items.Clear;
  FHints.Free;
  FPending.Free;
  inherited Destroy;
end;

procedure TSdMessageHints.FontChanged;
begin
  FList.ItemHeight := 2 * UIFontHeight(FList.Font) + 6;
end;

type
  THintRow = class
  public
    Msg, Hint: string;
  end;

procedure TSdMessageHints.ShowMessages(List: TList);
var
  I: Integer;
  M: TCompilerMessage;
begin
  FPending.Clear;
  if List <> nil then
    for I := 0 to List.Count - 1 do
    begin
      M := TCompilerMessage(List[I]);
      if M.Kind <> mkInfo then FPending.AddObject(M.Text, TObject(Ord(M.Kind)));
    end;
  FStale := True;
  if (List = nil) or FList.Showing then Fill;
end;

procedure TSdMessageHints.Shown;
begin
  if FStale then Fill;
end;

procedure TSdMessageHints.Fill;
var
  I: Integer;
  R: THintRow;
  H: string;
begin
  FStale := False;
  if FPending.Count > 0 then FHints.Load;
  FList.Items.BeginUpdate;
  try
    for I := 0 to FList.Items.Count - 1 do FList.Items.Objects[I].Free;
    FList.Items.Clear;
    for I := 0 to FPending.Count - 1 do
    begin
      H := FHints.Explain(TMsgKind(Integer(FPending.Objects[I])), FPending[I]);
      if H = '' then Continue;
      R := THintRow.Create;
      R.Msg := FPending[I];
      R.Hint := H;
      FList.Items.AddObject(FPending[I], R);
    end;
  finally
    FList.Items.EndUpdate;
  end;
end;

procedure TSdMessageHints.DrawHint(Control: TWinControl; Index: Integer; Rect: TRect; State: TOwnerDrawState);
var
  R: THintRow;
  H: Integer;
  T: TRect;
  Back, Fore: TColor;
begin
  R := THintRow(FList.Items.Objects[Index]);
  { the colours of every list's rows }
  UIListRowColors(FList, odSelected in State, Back, Fore);
  FList.Canvas.Brush.Color := Back;
  FList.Canvas.Font.Color := Fore;
  FList.Canvas.FillRect(Rect);
  if R = nil then Exit;
  H := (Rect.Bottom - Rect.Top - 6) div 2;
  FList.Canvas.Brush.Style := bsClear;
  FList.Canvas.Font.Style := [fsBold];
  T := Classes.Rect(Rect.Left + 4, Rect.Top + 2, Rect.Right - 4, Rect.Top + 2 + H);
  DrawText(FList.Canvas.Handle, PChar(R.Msg), Length(R.Msg), T, DT_SINGLELINE or DT_END_ELLIPSIS or DT_NOPREFIX);
  UIListRowWidth(FList, T.Left + FList.Canvas.TextWidth(R.Msg) + 2);
  FList.Canvas.Font.Style := [];
  if UIIsUrl(R.Hint) and not (odSelected in State) then
  begin
    FList.Canvas.Font.Color := clBlue;
    FList.Canvas.Font.Style := [fsUnderline];
  end;
  T := Classes.Rect(Rect.Left + 16, Rect.Top + 3 + H, Rect.Right - 4, Rect.Bottom - 2);
  DrawText(FList.Canvas.Handle, PChar(R.Hint), Length(R.Hint), T, DT_SINGLELINE or DT_END_ELLIPSIS or DT_NOPREFIX);
  UIListRowWidth(FList, T.Left + FList.Canvas.TextWidth(R.Hint) + 2);
  FList.Canvas.Brush.Style := bsSolid;
end;

procedure TSdMessageHints.HintDblClick(Sender: TObject);
var
  R: THintRow;
begin
  if FList.ItemIndex < 0 then Exit;
  R := THintRow(FList.Items.Objects[FList.ItemIndex]);
  if R <> nil then UIOpenUrl(R.Hint);
end;

function TSdMessageHints.SelectedText: string;
var
  R: THintRow;
begin
  Result := '';
  if FList.ItemIndex < 0 then Exit;
  R := THintRow(FList.Items.Objects[FList.ItemIndex]);
  if R <> nil then Result := R.Msg + #13#10 + R.Hint;
end;

function TSdMessageHints.AllText: string;
var
  I: Integer;
  R: THintRow;
begin
  Result := '';
  for I := 0 to FList.Items.Count - 1 do
  begin
    R := THintRow(FList.Items.Objects[I]);
    if R <> nil then Result := Result + R.Msg + #13#10 + R.Hint + #13#10;
  end;
end;

end.