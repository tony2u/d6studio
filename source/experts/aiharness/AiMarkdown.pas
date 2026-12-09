{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit AiMarkdown;

{ The Markdown of a model's answer as runs of styled text, while it streams in: fenced code
  blocks (``` lines, not shown), headings (# to ###### and a space: the marks not shown), list
  items "- " / "* " (a bullet), **bold** and `inline code`; a table's rows (lines that begin with '|') each whole, to
  OnTableRow, and its cells' text split out by TableCells. The text comes in pieces that may
  end anywhere - inside a mark, inside a fence line -, so a line's start is held back only as
  long as it may still be a fence, a heading or a list mark; the rest goes out at once. Text is
  UTF-16, line ends are #13 (as Rich Edit keeps them). No VCL: the harness's tests run it.
  Also the files a line of the transcript names, which the window makes links: NextTextPlace in the answer's
  text, LineStartPlace at the start of a tool's result line. }

interface

type
  TAiMdStyle = (msText, msBold, msCode, msBlock, msHeading);
  TWideCells = array of WideString;

  { a file named in a text and the place in it the text gives: its characters (Start 1-based, Len), the name as
    written, the line and column after it - Name(12), Name(12,5), Name:12, Name:12:5 - or 0 }
  TAiTextPlace = record
    Start, Len: Integer;
    Name: WideString;
    Line, Column: Integer;
  end;

{ The next file named in S from From on: a word of letters, digits and _ - . ~ $ \ / (a drive's colon before a
  backslash too) that ends in an extension of a source or text file (.pas, .dfm, .md ...; a full stop after it ends the
  sentence), not after a colon (a URL's) or from '//'. From is set after it; False when there is none }
function NextTextPlace(const S: WideString; var From: Integer; out Place: TAiTextPlace): Boolean;
{ a table row's cells (Row as OnTableRow gives it): split at its bars - not an escaped one, \| -, the outer bars
  dropped, each trimmed, \| a bar again. IsRule: the row under the header, of dashes and colons only }
procedure TableCells(const Row: WideString; out Cells: TWideCells; out IsRule: Boolean);
{ the place a tool's line of results begins with - Name(12): ..., Name(12,5) ... -: spaces before it, the name up to
  the parenthesis (spaces in it too, any extension, a colon only after a drive's letter), its line and column; False
  when the line does not begin with one }
function LineStartPlace(const S: WideString; out Place: TAiTextPlace): Boolean;

type
  TAiMdRunEvent = procedure(const Text: WideString; Style: TAiMdStyle) of object;
  { a fenced code block opens (Open; Info: what follows the fence, its language) or closes, between the runs }
  TAiMdFenceEvent = procedure(Open: Boolean; const Info: WideString) of object;
  { a table's row, the line as it is (trimmed), between the runs }
  TAiMdTableEvent = procedure(const Row: WideString) of object;

  TAiMarkdown = class
  private
    FOnRun: TAiMdRunEvent;
    FOnFence: TAiMdFenceEvent;
    FOnTableRow: TAiMdTableEvent;
    FInBlock: Boolean;       // inside a fenced code block
    FHolding: Boolean;       // the start of a line is held back
    FHold: WideString;
    FHeading: Boolean;       // the line is a heading
    FBold: Boolean;
    FInline: Boolean;
    FStar: Boolean;          // a '*' that may be the first of '**'
    FRun: WideString;        // text of FRunStyle not yet given out
    FRunStyle: TAiMdStyle;
    procedure Emit(const S: WideString; Style: TAiMdStyle);
    procedure FlushRun;
    function CurrentStyle: TAiMdStyle;
    procedure Put(C: WideChar);
    procedure Decide;
    procedure EndLine;
  public
    constructor Create;
    { the next piece of the text }
    procedure Add(const Text: WideString);
    { the text ended: what is held back goes out, the state starts over }
    procedure Finish;
    procedure Reset;
    property OnRun: TAiMdRunEvent read FOnRun write FOnRun;
    property OnFence: TAiMdFenceEvent read FOnFence write FOnFence;
    property OnTableRow: TAiMdTableEvent read FOnTableRow write FOnTableRow;
    property InBlock: Boolean read FInBlock;
  end;

implementation

const
  Fence = '```';
  Bullet = WideChar($2022);

function LeftTrimmed(const S: WideString): WideString;
var
  I: Integer;
begin
  I := 1;
  while (I <= Length(S)) and (S[I] = ' ') do Inc(I);
  Result := Copy(S, I, MaxInt);
end;

{ S without the spaces at its start and end }
function Trimmed(const S: WideString): WideString;
var
  N: Integer;
begin
  Result := LeftTrimmed(S);
  N := Length(Result);
  while (N > 0) and (Result[N] = ' ') do Dec(N);
  Result := Copy(Result, 1, N);
end;

{ S is the start of T }
function IsPrefix(const S, T: WideString): Boolean;
begin
  Result := (Length(S) <= Length(T)) and (Copy(T, 1, Length(S)) = S);
end;

constructor TAiMarkdown.Create;
begin
  inherited Create;
  Reset;
end;

procedure TAiMarkdown.Reset;
begin
  FInBlock := False;
  FHolding := True;
  FHold := '';
  FHeading := False;
  FBold := False;
  FInline := False;
  FStar := False;
  FRun := '';
end;

procedure TAiMarkdown.Emit(const S: WideString; Style: TAiMdStyle);
begin
  if S = '' then Exit;
  if (FRun <> '') and (Style <> FRunStyle) then FlushRun;
  FRunStyle := Style;
  FRun := FRun + S;
end;

procedure TAiMarkdown.FlushRun;
var
  S: WideString;
begin
  if FRun = '' then Exit;
  S := FRun;
  FRun := '';
  if Assigned(FOnRun) then FOnRun(S, FRunStyle);
end;

function TAiMarkdown.CurrentStyle: TAiMdStyle;
begin
  if FInBlock then Result := msBlock
  else if FInline then Result := msCode
  else if FHeading then Result := msHeading
  else if FBold then Result := msBold
  else Result := msText;
end;

{ one character of a line that is not held back }
procedure TAiMarkdown.Put(C: WideChar);
begin
  if FInBlock then
  begin
    Emit(C, msBlock);
    Exit;
  end;
  if FStar then
  begin
    FStar := False;
    if (C = '*') and not FInline then
    begin
      FBold := not FBold;
      Exit;
    end;
    Emit('*', CurrentStyle);
  end;
  if (C = '*') and not FInline then FStar := True
  else if C = '`' then FInline := not FInline
  else Emit(C, CurrentStyle);
end;

{ the held start of a line: still possibly a mark, or decided }
procedure TAiMarkdown.Decide;
var
  T, Rest: WideString;
  I, N: Integer;
begin
  T := LeftTrimmed(FHold);
  if T = '' then Exit;                                      // spaces only: wait
  if IsPrefix(T, Fence) or IsPrefix(Fence, T) then Exit;    // a fence line: up to its end
  if not FInBlock then
  begin
    if T[1] = '|' then Exit;                                // a table's row: up to its end
    if T[1] = '#' then
    begin
      N := 0;
      while (N < Length(T)) and (T[N + 1] = '#') do Inc(N);
      if N = Length(T) then Exit;                           // only '#' so far
      if (N <= 6) and (T[N + 1] = ' ') then
      begin
        FHolding := False;
        FHold := '';
        FHeading := True;
        Rest := LeftTrimmed(Copy(T, N + 2, MaxInt));
        for I := 1 to Length(Rest) do Put(Rest[I]);
        Exit;
      end;
    end
    else if (T[1] = '-') or (T[1] = '*') then
    begin
      if Length(T) = 1 then Exit;                           // '-' alone: a mark or not
      if T[2] = ' ' then
      begin
        FHolding := False;
        Emit(Copy(FHold, 1, Length(FHold) - Length(T)) + Bullet + ' ', msText);
        FHold := '';
        Rest := Copy(T, 3, MaxInt);
        for I := 1 to Length(Rest) do Put(Rest[I]);
        Exit;
      end;
    end;
  end;
  { plain text: what is held goes out as it is }
  FHolding := False;
  T := FHold;
  FHold := '';
  for I := 1 to Length(T) do Put(T[I]);
end;

procedure TAiMarkdown.EndLine;
var
  T: WideString;
  I: Integer;
begin
  if FHolding then
  begin
    T := LeftTrimmed(FHold);
    if not FInBlock and (T <> '') and (T[1] = '|') then
    begin
      { a table's row: given whole; no line break of its own }
      FlushRun;
      FHold := '';
      if Assigned(FOnTableRow) then FOnTableRow(Trimmed(T));
      Exit;
    end;
    if IsPrefix(Fence, T) then
    begin
      { a fence: the block opens or closes; the line itself is not shown }
      FlushRun;
      FInBlock := not FInBlock;
      FHold := '';
      if Assigned(FOnFence) then FOnFence(FInBlock, Trimmed(Copy(T, Length(Fence) + 1, MaxInt)));
      Exit;
    end;
    T := FHold;
    FHold := '';
    for I := 1 to Length(T) do Put(T[I]);
  end;
  if FStar then
  begin
    FStar := False;
    Emit('*', CurrentStyle);
  end;
  Emit(#13, CurrentStyle);
  FHeading := False;
  FInline := False;
  FBold := False;
  FHolding := True;
end;

procedure TAiMarkdown.Add(const Text: WideString);
var
  I: Integer;
  C: WideChar;
begin
  for I := 1 to Length(Text) do
  begin
    C := Text[I];
    if C = #10 then Continue;
    if C = #13 then EndLine
    else if FHolding then
    begin
      FHold := FHold + C;
      Decide;
    end
    else Put(C);
  end;
  FlushRun;
end;

procedure TAiMarkdown.Finish;
var
  T: WideString;
  I: Integer;
begin
  if FHolding and (FHold <> '') and not FInBlock and (LeftTrimmed(FHold) <> '') and (LeftTrimmed(FHold)[1] = '|') then
    EndLine;
  if FHolding and (FHold <> '') then
  begin
    T := FHold;
    FHold := '';
    if not IsPrefix(Fence, LeftTrimmed(T)) then
    begin
      FHolding := False;
      for I := 1 to Length(T) do Put(T[I]);
    end
    else if FInBlock then
    begin
      { a closing fence at the very end }
      FlushRun;
      FInBlock := False;
      if Assigned(FOnFence) then FOnFence(False, '');
    end;
  end;
  if FStar then Emit('*', CurrentStyle);
  FlushRun;
  Reset;
end;

procedure TableCells(const Row: WideString; out Cells: TWideCells; out IsRule: Boolean);
var
  S, Cell: WideString;
  I, K: Integer;
begin
  S := Trimmed(Row);
  if (S <> '') and (S[1] = '|') then Delete(S, 1, 1);
  if (Length(S) > 0) and (S[Length(S)] = '|') and ((Length(S) = 1) or (S[Length(S) - 1] <> '\')) then
    SetLength(S, Length(S) - 1);
  Cells := nil;
  Cell := '';
  I := 1;
  while I <= Length(S) + 1 do
  begin
    if (I > Length(S)) or (S[I] = '|') then
    begin
      SetLength(Cells, Length(Cells) + 1);
      Cells[High(Cells)] := Trimmed(Cell);
      Cell := '';
    end
    else if (S[I] = '\') and (I < Length(S)) and (S[I + 1] = '|') then
    begin
      Cell := Cell + '|';
      Inc(I);
    end
    else Cell := Cell + S[I];
    Inc(I);
  end;
  IsRule := Length(Cells) > 0;
  for I := 0 to High(Cells) do
  begin
    if Cells[I] = '' then IsRule := False;
    for K := 1 to Length(Cells[I]) do
      if not ((Cells[I][K] = '-') or (Cells[I][K] = ':')) then IsRule := False;
  end;
end;

{ ---------------------------------------------------------------- files named in a text }

const
  { the extensions a word of a text must end in to name a file (NextTextPlace): the sources and text files the IDE
    opens }
  PlaceExts: array[0..19] of string = ('pas', 'dpr', 'dpk', 'inc', 'dfm', 'xfm', 'dof', 'cfg', 'bpg', 'rc', 'dci',
    'txt', 'md', 'ini', 'xml', 'json', 'sql', 'csv', 'iss', 'ps1');

function IsAsciiLetter(C: WideChar): Boolean;
begin
  Result := ((C >= 'A') and (C <= 'Z')) or ((C >= 'a') and (C <= 'z'));
end;

function IsDigit(C: WideChar): Boolean;
begin
  Result := (C >= '0') and (C <= '9');
end;

{ a character of a path in a text: ASCII letters, digits and _ - . ~ $ \ /, and the letters beyond ASCII - not
  the general punctuation, arrows and symbols (U+2000 - U+2BFF: quotation marks, the transcript's marks) nor the CJK
  punctuation and the specials }
function IsPathChar(C: WideChar): Boolean;
begin
  case Ord(C) of
    Ord('A')..Ord('Z'), Ord('a')..Ord('z'), Ord('0')..Ord('9'), Ord('_'), Ord('-'), Ord('.'), Ord('~'), Ord('$'),
    Ord('\'), Ord('/'), $00C0..$1FFF, $2C00..$2FFF, $3040..$FFEF:
      Result := True;
  else
    Result := False;
  end;
end;

{ Name ends in an extension - after its last full stop, past its last \ or / -, with a name before it: one of
  PlaceExts (any case), or with AnyExt any of 1 to 8 letters and digits beginning with a letter }
function HasPlaceExt(const Name: WideString; AnyExt: Boolean): Boolean;
var
  I, Dot: Integer;
  Ext: string;
begin
  Result := False;
  Dot := 0;
  for I := Length(Name) downto 1 do
    if Name[I] = '.' then
    begin
      Dot := I;
      Break;
    end
    else if (Name[I] = '\') or (Name[I] = '/') then Break;
  if (Dot <= 1) or (Name[Dot - 1] = '\') or (Name[Dot - 1] = '/') or (Name[Dot - 1] = '.') then Exit;
  if (Length(Name) = Dot) or (Length(Name) - Dot > 8) or not IsAsciiLetter(Name[Dot + 1]) then Exit;
  Ext := '';
  for I := Dot + 1 to Length(Name) do
  begin
    if IsDigit(Name[I]) then Ext := Ext + Char(Name[I])
    else if IsAsciiLetter(Name[I]) then Ext := Ext + Char(Ord(Name[I]) or $20)
    else Exit;
  end;
  if AnyExt then
  begin
    Result := True;
    Exit;
  end;
  for I := Low(PlaceExts) to High(PlaceExts) do
    if Ext = PlaceExts[I] then
    begin
      Result := True;
      Exit;
    end;
end;

{ the digits from S[I] on as a number (at most 9 of them); I set after them; False when there is none }
function ReadNumber(const S: WideString; var I: Integer; out N: Integer): Boolean;
var
  Count: Integer;
begin
  N := 0;
  Count := 0;
  while (I <= Length(S)) and IsDigit(S[I]) and (Count < 9) do
  begin
    N := N * 10 + Ord(S[I]) - Ord('0');
    Inc(I);
    Inc(Count);
  end;
  Result := Count > 0;
end;

{ the line and column after a name, from S[I] on: (12), (12,5), (12, 5), :12, :12:5; I set after them. False, Line
  and Column 0, when there are none or the line is 0 }
function ParseLineCol(const S: WideString; var I: Integer; out Line, Column: Integer): Boolean;
var
  J: Integer;
  Sep, Close: WideChar;
begin
  Result := False;
  Line := 0;
  Column := 0;
  if I > Length(S) then Exit;
  if S[I] = '(' then
  begin
    Sep := ',';
    Close := ')';
  end
  else if S[I] = ':' then
  begin
    Sep := ':';
    Close := #0;
  end
  else Exit;
  J := I + 1;
  if not ReadNumber(S, J, Line) or (Line = 0) then
  begin
    Line := 0;
    Exit;
  end;
  if (J <= Length(S)) and (S[J] = Sep) then
  begin
    Inc(J);
    if Close <> #0 then
      while (J <= Length(S)) and (S[J] = ' ') do Inc(J);
    if not ReadNumber(S, J, Column) then
    begin
      Column := 0;
      { ':12:' ends at the number before it; '(12,' is no place }
      if Close = #0 then Dec(J)
      else
      begin
        Line := 0;
        Exit;
      end;
    end;
  end;
  if Close <> #0 then
  begin
    if (J > Length(S)) or (S[J] <> Close) then
    begin
      Line := 0;
      Column := 0;
      Exit;
    end;
    Inc(J);
  end;
  I := J;
  Result := True;
end;

function NextTextPlace(const S: WideString; var From: Integer; out Place: TAiTextPlace): Boolean;
var
  I, J, E, K, L: Integer;
  Name: WideString;
begin
  Result := False;
  L := Length(S);
  I := From;
  if I < 1 then I := 1;
  while I <= L do
  begin
    { a word begins here: a path's character after none }
    if not IsPathChar(S[I]) or ((I > 1) and IsPathChar(S[I - 1])) then
    begin
      Inc(I);
      Continue;
    end;
    J := I;
    if IsAsciiLetter(S[I]) and (I + 2 <= L) and (S[I + 1] = ':') and ((S[I + 2] = '\') or (S[I + 2] = '/')) then
      J := I + 3;
    while (J <= L) and IsPathChar(S[J]) do Inc(J);
    { a URL's path (after its scheme's colon), a network path }
    if ((I > 1) and (S[I - 1] = ':')) or ((J - I >= 2) and ((S[I] = '/') or (S[I] = '\')) and (S[I + 1] = S[I])) then
    begin
      I := J;
      Continue;
    end;
    { full stops after it end the sentence }
    E := J;
    while (E > I) and (S[E - 1] = '.') do Dec(E);
    Name := Copy(S, I, E - I);
    if HasPlaceExt(Name, False) then
    begin
      K := E;
      if not ParseLineCol(S, K, Place.Line, Place.Column) then K := E;
      Place.Start := I;
      Place.Len := K - I;
      Place.Name := Name;
      From := K;
      Result := True;
      Exit;
    end;
    I := J;
  end;
  From := L + 1;
end;

function LineStartPlace(const S: WideString; out Place: TAiTextPlace): Boolean;
var
  I, P, K: Integer;
  Name: WideString;
begin
  Result := False;
  I := 1;
  while (I <= Length(S)) and ((S[I] = ' ') or (S[I] = #9)) do Inc(I);
  P := I;
  while (P <= Length(S)) and (S[P] <> '(') and (S[P] <> #13) and (S[P] <> #10) do Inc(P);
  if (P > Length(S)) or (S[P] <> '(') or (P = I) or (S[P - 1] = ' ') then Exit;
  Name := Copy(S, I, P - I);
  { a colon only as a drive's }
  for K := 1 to Length(Name) do
    if (Name[K] = ':') and not ((K = 2) and IsAsciiLetter(Name[1]) and (Length(Name) > 2) and
      ((Name[3] = '\') or (Name[3] = '/'))) then Exit;
  if not HasPlaceExt(Name, True) then Exit;
  K := P;
  if not ParseLineCol(S, K, Place.Line, Place.Column) then Exit;
  Place.Start := I;
  Place.Len := K - I;
  Place.Name := Name;
  Result := True;
end;

end.
