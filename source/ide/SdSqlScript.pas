{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdSqlScript;

{ D6 Studio - the SQL of a .sql page, as the Data Explorer runs it: the statements of a script, the one at the caret,
  what a statement does - give rows, or change data or structure. A statement ends at its terminator (';'), at an
  empty line, or at a line that holds GO alone (Microsoft's batch separator); strings ('...', "...", [...]) and
  comments (-- to the line's end, /* ... */) are read whole, so a ';' or an empty line inside them ends nothing.
  InterBase's SET TERM <t> sets another terminator (the statement is no statement for the server), and while it is
  not ';' an empty line ends nothing: a procedure's body holds both. A statement's text is what lies between its
  first and its last character that is neither blank nor in a comment around it. Positions are 0-based offsets into
  the text, as the editor counts them. Depends on nothing of the IDE. }

interface

uses
  SysUtils, Classes;

type
  TSqlStatement = record
    Start, Stop: Integer;            // its text: [Start, Stop)
    Line: Integer;                   // the line of Start, 0-based
    Text: string;
  end;
  TSqlStatements = array of TSqlStatement;

{ the statements of Text, in their order; nothing but blanks and comments is no statement }
procedure SplitSql(const Text: string; var List: TSqlStatements);
{ the statement Pos lies in, or the last one that ends before it on its line or before (-1: none) }
function StatementAt(const List: TSqlStatements; Pos: Integer): Integer;
{ the first word of a statement in capitals, its leading comments skipped }
function SqlFirstWord(const SQL: string): string;
{ it gives rows: SELECT without INTO, WITH whose statement is a SELECT, SHOW, DESCRIBE, DESC, EXPLAIN, VALUES,
  PRAGMA, TABLE }
function SqlReturnsRows(const SQL: string): Boolean;
{ it may change data or structure - whatever gives no rows (a procedure, a transaction's end, a SET may change
  them too): asked about before it runs }
function SqlChangesData(const SQL: string): Boolean;

implementation

function IsBlank(C: Char): Boolean;
begin
  Result := C in [' ', #9, #10, #13, #0];
end;

{ the line from P (1-based, a line's first character) holds only blanks, or GO alone; Next: the next line's start }
function LineEndsStatement(const Text: string; P: Integer; out Next: Integer): Boolean;
var
  Len, E: Integer;
  S: string;
begin
  Len := Length(Text);
  E := P;
  while (E <= Len) and (Text[E] <> #10) do Inc(E);
  S := Trim(Copy(Text, P, E - P));
  Result := (S = '') or SameText(S, 'GO');
  Next := E + 1;
end;

{ S is InterBase's SET TERM <t>: True with the new terminator }
function SetTerm(const S: string; out Term: string): Boolean;
var
  T: string;
begin
  T := Trim(S);
  Result := SameText(Copy(T, 1, 3), 'SET') and (Length(T) > 3) and (T[4] in [' ', #9, #10, #13]);
  if not Result then Exit;
  T := TrimLeft(Copy(T, 5, MaxInt));
  Result := SameText(Copy(T, 1, 4), 'TERM') and (Length(T) > 4) and (T[5] in [' ', #9, #10, #13]);
  if not Result then Exit;
  Term := Trim(Copy(T, 6, MaxInt));
  Result := (Term <> '') and (Pos(' ', Term) = 0);
end;

procedure SplitSql(const Text: string; var List: TSqlStatements);
var
  Len, I, N, First, Last, Line, FirstLine, Next: Integer;
  C: Char;
  Term, NewTerm: string;

  { the statement from First to Last (1-based, inclusive) ends; SET TERM is kept as the terminator, not as a
    statement }
  procedure Close;
  begin
    if First > 0 then
      if SetTerm(Copy(Text, First, Last - First + 1), NewTerm) then Term := NewTerm
      else
      begin
        SetLength(List, N + 1);
        List[N].Start := First - 1;
        List[N].Stop := Last;
        List[N].Line := FirstLine;
        List[N].Text := Copy(Text, First, Last - First + 1);
        Inc(N);
      end;
    First := 0;
    Last := 0;
  end;

  { at a line's start (I): the empty lines and GO lines that end the statement, skipped (an empty line not while
    another terminator is set) }
  procedure EndingLines;
  begin
    while (I <= Len) and LineEndsStatement(Text, I, Next) and ((Term = ';') or (Trim(Copy(Text, I, Next - I)) <> '')) do
    begin
      Close;
      if Next - 1 <= Len then Inc(Line);          // the line had its line break (not the text's end)
      I := Next;
    end;
  end;

  { a character of the statement at I }
  procedure Take(Upto: Integer);
  begin
    if First = 0 then
    begin
      First := I;
      FirstLine := Line;
    end;
    Last := Upto;
  end;

begin
  SetLength(List, 0);
  N := 0;
  Len := Length(Text);
  First := 0;
  Last := 0;
  Line := 0;
  FirstLine := 0;
  Term := ';';
  I := 1;
  EndingLines;
  while I <= Len do
  begin
    C := Text[I];
    if C = #10 then
    begin
      Inc(Line);
      Inc(I);
      { an empty line or GO ends the statement; GO's line is no statement's }
      EndingLines;
      Continue;
    end;
    if IsBlank(C) then
    begin
      Inc(I);
      Continue;
    end;
    if (C = '-') and (I < Len) and (Text[I + 1] = '-') then
    begin
      while (I <= Len) and (Text[I] <> #10) do Inc(I);
      Continue;
    end;
    if (C = '/') and (I < Len) and (Text[I + 1] = '*') then
    begin
      Inc(I, 2);
      while (I <= Len) and not ((Text[I] = '*') and (I < Len) and (Text[I + 1] = '/')) do
      begin
        if Text[I] = #10 then Inc(Line);
        Inc(I);
      end;
      Inc(I, 2);
      Continue;
    end;
    if (C = Term[1]) and (Copy(Text, I, Length(Term)) = Term) then
    begin
      Close;
      Inc(I, Length(Term));
      Continue;
    end;
    if C in ['''', '"', '['] then
    begin
      { a string or quoted name, '' or "" inside it its own quote; the statement begins where it begins }
      Take(I);
      if C = '[' then C := ']';
      Next := I + 1;
      while Next <= Len do
      begin
        if Text[Next] = #10 then Inc(Line);
        if Text[Next] = C then
        begin
          if (C <> ']') and (Next < Len) and (Text[Next + 1] = C) then Inc(Next)
          else Break;
        end;
        Inc(Next);
      end;
      if Next > Len then Next := Len;
      Last := Next;
      I := Next + 1;
      Continue;
    end;
    Take(I);
    Inc(I);
  end;
  Close;
end;

function StatementAt(const List: TSqlStatements; Pos: Integer): Integer;
var
  I: Integer;
begin
  Result := -1;
  for I := 0 to High(List) do
  begin
    if List[I].Start > Pos then Exit;
    Result := I;
    if Pos <= List[I].Stop then Exit;
  end;
end;

function SqlFirstWord(const SQL: string): string;
var
  I, Len, S: Integer;
begin
  Result := '';
  Len := Length(SQL);
  I := 1;
  while I <= Len do
  begin
    if IsBlank(SQL[I]) or (SQL[I] = '(') then Inc(I)
    else if (SQL[I] = '-') and (I < Len) and (SQL[I + 1] = '-') then
      while (I <= Len) and (SQL[I] <> #10) do Inc(I)
    else if (SQL[I] = '/') and (I < Len) and (SQL[I + 1] = '*') then
    begin
      Inc(I, 2);
      while (I < Len) and not ((SQL[I] = '*') and (SQL[I + 1] = '/')) do Inc(I);
      Inc(I, 2);
    end
    else
      Break;
  end;
  S := I;
  while (I <= Len) and (SQL[I] in ['A'..'Z', 'a'..'z', '_']) do Inc(I);
  Result := UpperCase(Copy(SQL, S, I - S));
end;

function WordIn(const W, Words: string): Boolean;
begin
  Result := (W <> '') and (Pos(' ' + W + ' ', ' ' + Words + ' ') > 0);
end;

{ one of Words (in capitals, ' ' between them) is a word of SQL outside its strings, quoted names and comments }
function HasWord(const SQL, Words: string): Boolean;
var
  I, Len, S: Integer;
  Q: Char;
begin
  Result := False;
  Len := Length(SQL);
  I := 1;
  while I <= Len do
    if (SQL[I] = '-') and (I < Len) and (SQL[I + 1] = '-') then
      while (I <= Len) and (SQL[I] <> #10) do Inc(I)
    else if (SQL[I] = '/') and (I < Len) and (SQL[I + 1] = '*') then
    begin
      Inc(I, 2);
      while (I < Len) and not ((SQL[I] = '*') and (SQL[I + 1] = '/')) do Inc(I);
      Inc(I, 2);
    end
    else if SQL[I] in ['''', '"', '['] then
    begin
      if SQL[I] = '[' then Q := ']' else Q := SQL[I];
      Inc(I);
      while (I <= Len) and (SQL[I] <> Q) do Inc(I);
      Inc(I);
    end
    else if SQL[I] in ['A'..'Z', 'a'..'z', '_'] then
    begin
      S := I;
      while (I <= Len) and (SQL[I] in ['A'..'Z', 'a'..'z', '_', '0'..'9', '$']) do Inc(I);
      if WordIn(UpperCase(Copy(SQL, S, I - S)), Words) then
      begin
        Result := True;
        Exit;
      end;
    end
    else
      Inc(I);
end;

function SqlReturnsRows(const SQL: string): Boolean;
var
  W: string;
begin
  W := SqlFirstWord(SQL);
  if W = 'SELECT' then Result := not HasWord(SQL, 'INTO')
  else if W = 'WITH' then Result := not HasWord(SQL, 'INSERT UPDATE DELETE MERGE INTO')
  else Result := WordIn(W, 'SHOW DESCRIBE DESC EXPLAIN VALUES PRAGMA TABLE');
end;

function SqlChangesData(const SQL: string): Boolean;
begin
  Result := not SqlReturnsRows(SQL);
end;

end.
