{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdDocComment;

{ D6 Studio - a declaration's documentation: the comment that describes it, as the code tips show it.
  - /// lines right above it: an XML doc comment - <summary>, <param name="...">, <returns>, <remarks>
    (other tags give their text; <see cref="X"/> gives X); without tags, its text;
  - else the comment right above it: // lines, or a block in braces or (* *) that begins its line - at most
    one empty line between (Delphi's own units leave one); a compiler directive is none, and lines only of * - = _ ~ # (a box) go;
  - and a comment after it on its own line (Count: Integer;  // the rows shown).
  The documentation is the comment's structure, not its lines - as Markdown and the XML documentation read
  a comment: a line break inside a paragraph is where its author's margin was, so a paragraph's lines are
  joined; an empty line parts two paragraphs; a list item begins a line, and the lines under its text go
  on with it; a line indented deeper than the text - a table, a sketch, code - stays as it is. The tips
  wrap the text at their own width (SdHints). }

interface

uses
  SdCompat,
  Classes;

type
  TDocComment = record
    Text: string;       // the description as blocks (DocCommentText): the comment's, or the XML's summary, remarks and returns
    Params: string;     // the XML's parameters, a line each: "Name=text"
  end;

  { a block of the documentation: the gap between two paragraphs, a paragraph or a list item, a
    preformatted line }
  TDocBlockKind = (dbGap, dbText, dbPre);

const
  MaxDocLines = 12;     // the lines a tip shows of a documentation as it lays it out; the last then ends with "..."
  DocPreMark = #9;      // begins a block that is a preformatted line

{ the documentation of the declaration on Line (1-based) of Source }
function DeclarationComment(const Source: string; Line: Integer): TDocComment;
{ the XML's text of parameter ParamName ('': none) }
function DocParamText(const Doc: TDocComment; const ParamName: string): string;
{ the documentation as blocks, a line (CR LF) each - the text, then each parameter as "Name: text":
  - '': the gap between two paragraphs;
  - a paragraph - its source lines joined, each run of blanks one blank -: two blanks for each list it
    lies in, then its text; a list item the same, with its marker ('-', '*', '+', '1.', '1)') and a blank
    before its text;
  - DocPreMark, then a preformatted line as the source has it, with as many blanks before it as it lies
    deeper than the comment's text.
  ReadDocBlock reads such a line. }
function DocCommentText(const Doc: TDocComment): string;
{ a block of DocCommentText: its kind, the lists it lies in (Level), a list item's marker ('' none) and its
  text }
procedure ReadDocBlock(const Line: string; out Kind: TDocBlockKind; out Level: Integer; out Marker, Text: string);
{ the documentation is empty }
function DocEmpty(const Doc: TDocComment): Boolean;
{ no documentation }
function NoDocComment: TDocComment;

implementation

uses
  SysUtils, StrUtils, SdPasLex;

const
  BoxChars = ['*', '-', '=', '_', '~', '#', '+', '/', '\', '|'];
  DecorationChars = ['-', '=', '*', '#', '~', '+', '>', '/'];
  TabSize = 8;

type
  { a line of a comment: its text without the comment's marks, trimmed ('' an empty line), and the
    column its text begins at in the source (0-based, tabs expanded) }
  TCommentLine = record
    Col: Integer;
    Text: string;
  end;
  TCommentLines = array of TCommentLine;

  { what CommentBlocks is putting together: nothing, a paragraph, a list item }
  TOpenBlock = (obNone, obPara, obItem);

{ the offset (0-based) of Line's start; -1: no such line }
function LineOffset(const S: string; Line: Integer): Integer;
var
  I, N: Integer;
begin
  Result := -1;
  if Line < 1 then Exit;
  N := 1;
  I := 1;
  while (N < Line) and (I <= Length(S)) do
  begin
    if S[I] = #10 then Inc(N);
    Inc(I);
  end;
  if N = Line then Result := I - 1;
end;

{ the text of the line that begins at LS, without its line break }
function LineAt(const S: string; LS: Integer): string;
begin
  Result := Copy(S, LS + 1, LineEndOf(S, LS) - LS);
end;

{ a line only of box characters (or blanks) }
function IsBoxLine(const L: string): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 1 to Length(L) do
    if L[I] <> ' ' then
      if L[I] in BoxChars then Result := True
      else
      begin
        Result := False;
        Exit;
      end;
end;

{ S with its tabs as blanks up to the next multiple of TabSize }
function ExpandTabs(const S: string): string;
var
  I: Integer;
begin
  if Pos(#9, S) = 0 then
  begin
    Result := S;
    Exit;
  end;
  Result := '';
  for I := 1 to Length(S) do
    if S[I] = #9 then
      Result := Result + StringOfChar(' ', TabSize - Length(Result) mod TabSize)
    else
      Result := Result + S[I];
end;

{ S with each run of blanks one blank }
function OneBlank(const S: string): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Length(S) do
    if (S[I] <> ' ') or (I = 1) or (S[I - 1] <> ' ') then Result := Result + S[I];
end;

{ a list item's marker at the start of S - '-', '*' or '+', or a number of up to three digits with '.' or
  ')' - followed by a blank and text; '' none }
function ListMarker(const S: string): string;
var
  I: Integer;
begin
  Result := '';
  if (Length(S) >= 3) and (S[1] in ['-', '*', '+']) and (S[2] = ' ') then
    Result := S[1]
  else
  begin
    I := 1;
    while (I <= Length(S)) and (I <= 3) and (S[I] in ['0'..'9']) do Inc(I);
    if (I > 1) and (I + 1 < Length(S)) and (S[I] in ['.', ')']) and (S[I + 1] = ' ') then
      Result := Copy(S, 1, I);
  end;
end;

{ the column the text goes on at after a run of decoration that S - beginning at column Col - begins
  with (--- , ==, >>: two characters at least, then a blank); -1: none }
function DecorationHang(Col: Integer; const S: string): Integer;
var
  I: Integer;
begin
  Result := -1;
  I := 1;
  while (I <= Length(S)) and (S[I] in DecorationChars) do Inc(I);
  if (I < 3) or (I > Length(S)) or (S[I] <> ' ') then Exit;
  while (I <= Length(S)) and (S[I] = ' ') do Inc(I);
  if I <= Length(S) then Result := Col + I - 1;
end;

{ a line of the comment at the end of Lines: S's text from its character From (1-based) on, and the
  column it begins at }
procedure AddCommentLine(var Lines: TCommentLines; const S: string; From: Integer);
var
  N: Integer;
begin
  while (From <= Length(S)) and (S[From] = ' ') do Inc(From);
  N := Length(Lines);
  SetLength(Lines, N + 1);
  Lines[N].Col := From - 1;
  Lines[N].Text := TrimRight(Copy(S, From, MaxInt));
end;

{ Lines tidied: a star column gone - a comment whose first line holds no text and whose every line with
  text begins with '*' (Javadoc's " * "), the star and the blanks after it -, a line only of box
  characters an empty line, and no empty lines at the start and the end }
procedure TidyLines(var Lines: TCommentLines);
var
  I, K, First, Last: Integer;
  Star: Boolean;
  Kept: TCommentLines;
begin
  Star := (Length(Lines) > 1) and (Lines[0].Text = '');
  for I := 1 to High(Lines) do
    if (Lines[I].Text <> '') and (Lines[I].Text[1] <> '*') then Star := False;
  for I := 0 to High(Lines) do
  begin
    if Star and (Lines[I].Text <> '') then
    begin
      K := 2;
      while (K <= Length(Lines[I].Text)) and (Lines[I].Text[K] = ' ') do Inc(K);
      Inc(Lines[I].Col, K - 1);
      Lines[I].Text := Copy(Lines[I].Text, K, MaxInt);
    end;
    if IsBoxLine(Lines[I].Text) then Lines[I].Text := '';
  end;
  First := 0;
  while (First <= High(Lines)) and (Lines[First].Text = '') do Inc(First);
  Last := High(Lines);
  while (Last >= First) and (Lines[Last].Text = '') do Dec(Last);
  SetLength(Kept, Last - First + 1);
  for I := First to Last do Kept[I - First] := Lines[I];
  Lines := Kept;
end;

{ the blocks (DocCommentText's lines) of a comment's lines, as TidyLines left them:
  - a line goes on with the paragraph above it unless it lies deeper, with a list item's when it begins
    under the item's text (a column either way) - a line that begins with a dash or a number there is a
    part of the sentence, not an item; one under the text after a paragraph's leading decoration (--- )
    goes on with it too;
  - a list item: a line that begins with a marker after an empty or a preformatted line, after a line that
    ends with : ; or ., deeper than the text above it, or under an open item's marker (the next item);
  - a line at least two columns deeper than the text it lies in - the comment's, an item's - is
    preformatted;
  - a line left of an item's text ends that list }
function CommentBlocks(const Lines: TCommentLines): string;
var
  Out: TStringList;
  ItemMark, ItemText: array of Integer;   // the open list items' marker and text columns, the outermost first
  Open: TOpenBlock;
  Level, TextCol, HangCol, Base, Ctx, PrevCol, I, C, K: Integer;
  Marker, Text, T, M, PrevText: string;
  PrevBlank, PrevPre, IsItem, Goes: Boolean;

  procedure Flush;
  begin
    case Open of
      obPara: Out.Add(StringOfChar(' ', 2 * Level) + Text);
      obItem: Out.Add(StringOfChar(' ', 2 * Level) + Marker + ' ' + Text);
    end;
    Open := obNone;
  end;

  { the open items a line at column C does not lie in end: it begins left of their text }
  procedure LeaveItems(C: Integer);
  begin
    while (Length(ItemText) > 0) and (C < ItemText[High(ItemText)] - 1) do
    begin
      SetLength(ItemText, Length(ItemText) - 1);
      SetLength(ItemMark, Length(ItemMark) - 1);
    end;
  end;

  { column C is an open item's marker column: a marker there begins the next item of its list }
  function UnderMarker(C: Integer): Boolean;
  var
    J: Integer;
  begin
    Result := False;
    for J := 0 to High(ItemMark) do
      if ItemMark[J] = C then Result := True;
  end;

begin
  Result := '';
  if Length(Lines) = 0 then Exit;
  Out := TStringList.Create;
  try
    Base := Lines[0].Col;
    Open := obNone;
    Level := 0;
    TextCol := Base;
    HangCol := -1;
    ItemMark := nil;
    ItemText := nil;
    PrevBlank := True;
    PrevPre := False;
    PrevText := '';
    PrevCol := Base;
    for I := 0 to High(Lines) do
    begin
      C := Lines[I].Col;
      T := Lines[I].Text;
      if T = '' then
      begin
        Flush;
        if (Out.Count > 0) and (Out[Out.Count - 1] <> '') then Out.Add('');
        PrevBlank := True;
        PrevPre := False;
        Continue;
      end;
      M := ListMarker(T);
      IsItem := (M <> '') and (PrevBlank or PrevPre or (PrevText[Length(PrevText)] in [':', ';', '.']) or
        (C >= PrevCol + 2) or UnderMarker(C));
      if IsItem then
      begin
        Flush;
        LeaveItems(C);
        K := Length(M) + 1;
        while (K <= Length(T)) and (T[K] = ' ') do Inc(K);
        Level := Length(ItemText);
        SetLength(ItemMark, Level + 1);
        SetLength(ItemText, Level + 1);
        ItemMark[Level] := C;
        ItemText[Level] := C + K - 1;
        Open := obItem;
        Marker := M;
        Text := OneBlank(Copy(T, K, MaxInt));
        TextCol := C + K - 1;
        HangCol := -1;
        PrevCol := TextCol;
      end
      else
      begin
        { the line goes on with the paragraph or the item above it }
        Goes := False;
        if (Open <> obNone) and not PrevBlank then
          if Open = obItem then
            Goes := Abs(C - TextCol) <= 1
          else
          begin
            Goes := C <= TextCol + 1;
            if Goes and (Level > 0) then Goes := C >= ItemText[Level - 1] - 1;
            if (HangCol >= 0) and (Abs(C - HangCol) <= 1) then Goes := True;
          end;
        if Goes then
        begin
          Text := Text + ' ' + OneBlank(T);
          PrevCol := C;
        end
        else
        begin
          Flush;
          LeaveItems(C);
          if Length(ItemText) > 0 then Ctx := ItemText[High(ItemText)] else Ctx := Base;
          if C >= Ctx + 2 then
          begin
            { deeper than the text it lies in: as it is }
            Out.Add(DocPreMark + StringOfChar(' ', C - Base) + T);
            PrevBlank := False;
            PrevPre := True;
            PrevText := T;
            PrevCol := C;
            Continue;
          end;
          Open := obPara;
          Level := Length(ItemText);
          Text := OneBlank(T);
          TextCol := C;
          HangCol := DecorationHang(C, T);
          PrevCol := C;
        end;
      end;
      PrevBlank := False;
      PrevPre := False;
      PrevText := T;
    end;
    Flush;
    while (Out.Count > 0) and (Out[Out.Count - 1] = '') do Out.Delete(Out.Count - 1);
    for I := 0 to Out.Count - 1 do
    begin
      if I > 0 then Result := Result + #13#10;
      Result := Result + Out[I];
    end;
  finally
    Out.Free;
  end;
end;

{ ------------------------------------------------------------------ XML }

{ the entities of < > " ' & read }
function XmlEntities(const S: string): string;
begin
  Result := StringReplace(S, '&lt;', '<', [rfReplaceAll]);
  Result := StringReplace(Result, '&gt;', '>', [rfReplaceAll]);
  Result := StringReplace(Result, '&quot;', '"', [rfReplaceAll]);
  Result := StringReplace(Result, '&apos;', '''', [rfReplaceAll]);
  Result := StringReplace(Result, '&amp;', '&', [rfReplaceAll]);
end;

{ the value of the attribute Name="..." in a tag's text ('' none) }
function TagAttr(const Tag, Name: string): string;
var
  P: Integer;
begin
  Result := '';
  P := Pos(LowerCase(Name) + '="', LowerCase(Tag));
  if P = 0 then Exit;
  Result := Copy(Tag, P + Length(Name) + 2, MaxInt);
  Result := Copy(Result, 1, Pos('"', Result) - 1);
end;

{ the blocks (DocCommentText's lines) of an XML fragment: its text with each run of white space one
  blank - its line breaks are where the author's margin was -, <para> a paragraph between empty lines,
  <br/> a line break, <code> preformatted lines, a <list>'s <item> a list item ('-', or '1.' ... when the
  list's type is "number"; a <term> and " - " before its <description>); <see cref="X"/>, <seealso
  cref="X"/>, <paramref name="X"/> and <typeparamref name="X"/> as X, every other tag gone }
function XmlBlocks(const S: string): string;
var
  Out, Code: TStringList;
  I, J, E, K, N, Indent: Integer;
  Tag, Name, Para, Marker, Low: string;
  Numbered: Boolean;

  procedure FlushPara;
  begin
    Para := Trim(XmlEntities(Para));
    if Para <> '' then
      if Marker <> '' then Out.Add(Marker + ' ' + Para) else Out.Add(Para);
    Para := '';
    Marker := '';
  end;

  procedure Gap;
  begin
    FlushPara;
    if (Out.Count > 0) and (Out[Out.Count - 1] <> '') then Out.Add('');
  end;

begin
  Result := '';
  Low := LowerCase(S);
  Out := TStringList.Create;
  try
    Para := '';
    Marker := '';
    Numbered := False;
    N := 0;
    I := 1;
    while I <= Length(S) do
      if S[I] = '<' then
      begin
        J := PosEx('>', S, I);
        if J = 0 then J := Length(S);
        Tag := Copy(S, I + 1, J - I - 1);
        { the tag's name, '/name' of an end tag }
        Name := LowerCase(Trim(Tag));
        if (Length(Name) > 1) and (Name[Length(Name)] = '/') then Name := TrimRight(Copy(Name, 1, Length(Name) - 1));
        K := 1;
        while (K <= Length(Name)) and not (Name[K] in [' ', #9, #10, #13]) do Inc(K);
        Name := Copy(Name, 1, K - 1);
        I := J + 1;
        if (Name = 'para') or (Name = '/para') then
          Gap
        else if Name = 'br' then
          FlushPara
        else if Name = 'code' then
        begin
          { its lines as they are, the indentation they share gone }
          FlushPara;
          E := PosEx('</code', Low, I);
          if E = 0 then E := Length(S) + 1;
          Code := TStringList.Create;
          try
            Code.Text := XmlEntities(Copy(S, I, E - I));
            while (Code.Count > 0) and (Trim(Code[0]) = '') do Code.Delete(0);
            while (Code.Count > 0) and (Trim(Code[Code.Count - 1]) = '') do Code.Delete(Code.Count - 1);
            Indent := MaxInt;
            for K := 0 to Code.Count - 1 do
            begin
              Code[K] := ExpandTabs(Code[K]);
              if (Trim(Code[K]) <> '') and (Length(Code[K]) - Length(TrimLeft(Code[K])) < Indent) then
                Indent := Length(Code[K]) - Length(TrimLeft(Code[K]));
            end;
            for K := 0 to Code.Count - 1 do
              Out.Add(DocPreMark + TrimRight(Copy(Code[K], Indent + 1, MaxInt)));
          finally
            Code.Free;
          end;
          J := PosEx('>', S, E);
          if J = 0 then I := Length(S) + 1 else I := J + 1;
        end
        else if Name = 'list' then
        begin
          FlushPara;
          Numbered := SameText(TagAttr(Tag, 'type'), 'number');
          N := 0;
        end
        else if (Name = '/list') or (Name = '/item') then
          FlushPara
        else if Name = 'item' then
        begin
          FlushPara;
          Inc(N);
          if Numbered then Marker := IntToStr(N) + '.' else Marker := '-';
        end
        else if Name = '/term' then
          Para := Para + ' - '
        else if (Name = 'see') or (Name = 'seealso') then
          Para := Para + TagAttr(Tag, 'cref')
        else if (Name = 'paramref') or (Name = 'typeparamref') then
          Para := Para + TagAttr(Tag, 'name');
      end
      else
      begin
        if S[I] in [' ', #9, #10, #13] then
        begin
          if (Para <> '') and (Para[Length(Para)] <> ' ') then Para := Para + ' ';
        end
        else
          Para := Para + S[I];
        Inc(I);
      end;
    FlushPara;
    while (Out.Count > 0) and (Out[Out.Count - 1] = '') do Out.Delete(Out.Count - 1);
    for I := 0 to Out.Count - 1 do
    begin
      if I > 0 then Result := Result + #13#10;
      Result := Result + Out[I];
    end;
  finally
    Out.Free;
  end;
end;

{ blocks as one line: their texts joined by blanks }
function OneLine(const S: string): string;
var
  L: TStringList;
  I: Integer;
  T: string;
begin
  Result := '';
  L := TStringList.Create;
  try
    L.Text := S;
    for I := 0 to L.Count - 1 do
    begin
      T := Trim(L[I]);
      if T <> '' then
        if Result = '' then Result := T else Result := Result + ' ' + T;
    end;
  finally
    L.Free;
  end;
end;

{ the element Tag of S from Start on (its start tag may carry attributes), its content as it is; False:
  none. Attr: the value of its name="..." }
function XmlElement(const S, Tag: string; var Start: Integer; out Attr, Text: string): Boolean;
var
  A, B, E: Integer;
  Head: string;
begin
  Result := False;
  { the tag itself, not one whose name begins with it (<param>, not <paramref>) }
  A := PosEx('<' + Tag, LowerCase(S), Start);
  while (A > 0) and not ((A + Length(Tag) + 1 <= Length(S)) and (S[A + Length(Tag) + 1] in [' ', '>', '/', #9, #13, #10])) do
    A := PosEx('<' + Tag, LowerCase(S), A + 1);
  if A = 0 then Exit;
  B := PosEx('>', S, A);
  if B = 0 then Exit;
  Head := Copy(S, A, B - A + 1);
  Attr := '';
  if Pos('name="', LowerCase(Head)) > 0 then
  begin
    Attr := Copy(Head, Pos('name="', LowerCase(Head)) + 6, MaxInt);
    Attr := Copy(Attr, 1, Pos('"', Attr) - 1);
  end;
  if Copy(Head, Length(Head) - 1, 1) = '/' then
  begin
    Text := '';
    Start := B + 1;
    Result := True;
    Exit;
  end;
  E := PosEx('</' + Tag, LowerCase(S), B);
  if E = 0 then E := Length(S) + 1;
  Text := Copy(S, B + 1, E - B - 1);
  Start := PosEx('>', S, E);
  if Start = 0 then Start := Length(S) else Inc(Start);
  Result := True;
end;

{ an XML doc comment's documentation: its summary, remarks and "Returns: " result, its parameters; a
  text without tags as a comment's lines (Lines) }
procedure ReadXml(const Xml: string; const Lines: TCommentLines; var Doc: TDocComment);
var
  P: Integer;
  Attr, T: string;
  Params: TStringList;

  procedure AddText(const S: string);
  begin
    if S = '' then Exit;
    if Doc.Text <> '' then Doc.Text := Doc.Text + #13#10;
    Doc.Text := Doc.Text + S;
  end;

begin
  if Pos('<', Xml) = 0 then
  begin
    AddText(CommentBlocks(Lines));
    Exit;
  end;
  P := 1;
  if XmlElement(Xml, 'summary', P, Attr, T) then AddText(XmlBlocks(T));
  P := 1;
  if XmlElement(Xml, 'remarks', P, Attr, T) then AddText(XmlBlocks(T));
  P := 1;
  if XmlElement(Xml, 'returns', P, Attr, T) then
  begin
    T := XmlBlocks(T);
    if T <> '' then AddText('Returns: ' + T);
  end;
  Params := TStringList.Create;
  try
    P := 1;
    while XmlElement(Xml, 'param', P, Attr, T) do
      if Attr <> '' then Params.Add(Attr + '=' + OneLine(XmlBlocks(T)));
    Doc.Params := Params.Text;
  finally
    Params.Free;
  end;
  { only tags it does not know: their text }
  if (Doc.Text = '') and (Doc.Params = '') then AddText(XmlBlocks(Xml));
end;

{ ------------------------------------------------------------------ the comments }

{ the comment right above the line that begins at LS, a line each ('' none); /// lines: Xml True, their
  text after the /// }
function CommentAbove(const S: string; LS: Integer; out Xml: Boolean): TCommentLines;
var
  Raw: TStringList;
  P, Q, I, K: Integer;
  T, Open, Close: string;
begin
  Result := nil;
  Xml := False;
  if LS <= 0 then Exit;
  Raw := TStringList.Create;
  try
    P := PrevLineStart(S, LS);
    T := Trim(LineAt(S, P));
    { one empty line between, as Delphi's own units have it }
    if (T = '') and (P > 0) then
    begin
      P := PrevLineStart(S, P);
      T := Trim(LineAt(S, P));
    end;
    if Copy(T, 1, 2) = '//' then
    begin
      { // lines, or /// lines (the XML), up to the first line that is not one of them }
      Xml := Copy(T, 1, 3) = '///';
      while True do
      begin
        Raw.Insert(0, ExpandTabs(LineAt(S, P)));
        if P = 0 then Break;
        Q := PrevLineStart(S, P);
        T := Trim(LineAt(S, Q));
        if (Copy(T, 1, 2) <> '//') or ((Copy(T, 1, 3) = '///') <> Xml) then Break;
        P := Q;
      end;
      for I := 0 to Raw.Count - 1 do
      begin
        K := Pos('//', Raw[I]) + 2;
        if Xml then Inc(K);
        AddCommentLine(Result, Raw[I], K);
      end;
      Exit;
    end;
    { a block ending on the line above: up to the line it begins on, which it must begin }
    if AnsiEndsStr('}', T) then
    begin
      Close := '}';
      Open := '{';
    end
    else if AnsiEndsStr('*)', T) then
    begin
      Close := '*)';
      Open := '(*';
    end
    else
      Exit;
    while True do
    begin
      { a block that begins after code on its line is that code's comment, not this declaration's }
      if Pos(Open, T) > 1 then Exit;
      Raw.Insert(0, ExpandTabs(LineAt(S, P)));
      if Copy(T, 1, Length(Open)) = Open then Break;
      if (P = 0) or (Raw.Count > 200) then Exit;
      P := PrevLineStart(S, P);
      T := Trim(LineAt(S, P));
      { another block's end before this one's start: no block of this declaration }
      if Pos(Close, T) > 0 then Exit;
    end;
    if Copy(TrimLeft(Raw[0]), 1, 2) = '{$' then Exit;          // a compiler directive
    { the markers off the last and the first line }
    T := TrimRight(Raw[Raw.Count - 1]);
    Raw[Raw.Count - 1] := Copy(T, 1, Length(T) - Length(Close));
    for I := 0 to Raw.Count - 1 do
      if I = 0 then AddCommentLine(Result, Raw[0], Pos(Open, Raw[0]) + Length(Open))
      else AddCommentLine(Result, Raw[I], 1);
  finally
    Raw.Free;
  end;
end;

{ the comments after the code on the line that begins at LS }
function CommentAfter(const S: string; LS: Integer): string;
var
  RT: TRawToks;
  T, C: string;
  I: Integer;
  Code: Boolean;
begin
  Result := '';
  T := LineAt(S, LS);
  RT := TRawToks.Create(T, True);
  try
    Code := False;
    for I := 0 to RT.N - 1 do
      if RT.T[I].Kind <> tkComment then
        Code := True
      else if Code then
      begin
        C := RT.Txt(I);
        if Copy(C, 1, 2) = '{$' then Continue;
        if Copy(C, 1, 2) = '//' then C := Copy(C, 3, MaxInt)
        else if Copy(C, 1, 1) = '{' then C := Copy(C, 2, Length(C) - 2)
        else if Copy(C, 1, 2) = '(*' then C := Copy(C, 3, Length(C) - 4);
        C := Trim(C);
        if (C <> '') and not IsBoxLine(C) then
        begin
          if Result <> '' then Result := Result + ' ';
          Result := Result + C;
        end;
      end;
  finally
    RT.Free;
  end;
end;

function DeclarationComment(const Source: string; Line: Integer): TDocComment;
var
  LS, I, MinCol: Integer;
  Lines: TCommentLines;
  Xml: Boolean;
  X, After: string;
begin
  Result := NoDocComment;
  LS := LineOffset(Source, Line);
  if LS < 0 then Exit;
  Lines := CommentAbove(Source, LS, Xml);
  TidyLines(Lines);
  if Xml then
  begin
    { the XML's text: a line each, the indentation beyond the least kept for its <code> }
    MinCol := MaxInt;
    for I := 0 to High(Lines) do
      if (Lines[I].Text <> '') and (Lines[I].Col < MinCol) then MinCol := Lines[I].Col;
    X := '';
    for I := 0 to High(Lines) do
      if Lines[I].Text = '' then X := X + #10
      else X := X + StringOfChar(' ', Lines[I].Col - MinCol) + Lines[I].Text + #10;
    ReadXml(X, Lines, Result);
  end
  else
    Result.Text := CommentBlocks(Lines);
  After := OneBlank(CommentAfter(Source, LS));
  if After <> '' then
    if Result.Text = '' then Result.Text := After
    else Result.Text := Result.Text + #13#10 + After;
end;

function DocParamText(const Doc: TDocComment; const ParamName: string): string;
var
  L: TStringList;
begin
  L := TStringList.Create;
  try
    L.Text := Doc.Params;
    Result := L.Values[ParamName];
  finally
    L.Free;
  end;
end;

function DocCommentText(const Doc: TDocComment): string;
var
  L: TStringList;
  I: Integer;
begin
  Result := Doc.Text;
  L := TStringList.Create;
  try
    L.Text := Doc.Params;
    for I := 0 to L.Count - 1 do
    begin
      if Result <> '' then Result := Result + #13#10;
      Result := Result + L.Names[I] + ': ' + ValueFromIndex(L, I);
    end;
  finally
    L.Free;
  end;
end;

procedure ReadDocBlock(const Line: string; out Kind: TDocBlockKind; out Level: Integer; out Marker, Text: string);
var
  I: Integer;
begin
  Level := 0;
  Marker := '';
  Text := '';
  if Line = '' then
  begin
    Kind := dbGap;
    Exit;
  end;
  if Line[1] = DocPreMark then
  begin
    Kind := dbPre;
    Text := Copy(Line, 2, MaxInt);
    Exit;
  end;
  Kind := dbText;
  I := 1;
  while (I <= Length(Line)) and (Line[I] = ' ') do Inc(I);
  Level := (I - 1) div 2;
  Text := Copy(Line, I, MaxInt);
  Marker := ListMarker(Text);
  if Marker <> '' then Text := TrimLeft(Copy(Text, Length(Marker) + 1, MaxInt));
end;

function NoDocComment: TDocComment;
begin
  Result.Text := '';
  Result.Params := '';
end;

function DocEmpty(const Doc: TDocComment): Boolean;
begin
  Result := (Trim(Doc.Text) = '') and (Trim(Doc.Params) = '');
end;

end.