{**********************************************************}
{                                                          }
{     D7 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit SdDocComment;

{ D7 Studio - a declaration's documentation: the comment that describes it, as the code tips show it.
  - /// lines right above it: an XML doc comment - <summary>, <param name="...">, <returns>, <remarks>
    (other tags give their text; <see cref="X"/> gives X); without tags, its text;
  - else the comment right above it: // lines, or a block in braces or (* *) that begins its line - at most
    one empty line between (Delphi's own units leave one); a compiler directive is none, and lines only of * - = _ ~ # (a box) go;
  - and a comment after it on its own line (Count: Integer;  // the rows shown).
  The text keeps the comment's lines, a line longer than DocWrap wrapped at its blanks, at most
  MaxDocLines lines (the last then ends with "..."). }

interface

uses
  SdCompat,
  Classes;

type
  TDocComment = record
    Text: string;       // the description: the comment's text, or the XML's summary, remarks and returns
    Params: string;     // the XML's parameters, a line each: "Name=text"
  end;

const
  MaxDocLines = 12;
  DocWrap = 90;

{ the documentation of the declaration on Line (1-based) of Source }
function DeclarationComment(const Source: string; Line: Integer): TDocComment;
{ the XML's text of parameter ParamName ('': none) }
function DocParamText(const Doc: TDocComment; const ParamName: string): string;
{ the documentation as lines (CR LF): the text, then each parameter as "Name: text", at most MaxDocLines }
function DocCommentText(const Doc: TDocComment): string;
{ the documentation is empty }
function DocEmpty(const Doc: TDocComment): Boolean;
{ no documentation }
function NoDocComment: TDocComment;

implementation

uses
  SysUtils, StrUtils, SdPasLex;

const
  BoxChars = ['*', '-', '=', '_', '~', '#', '+', '/', '\', '|'];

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

{ the text of comment lines: each trimmed, a leading '*' column gone, boxes gone, no empty lines at the
  start and the end }
function CleanLines(L: TStringList): string;
var
  I: Integer;
  S: string;
begin
  for I := L.Count - 1 downto 0 do
  begin
    S := Trim(L[I]);
    if (S <> '') and (S[1] = '*') and (Copy(S, 1, 2) <> '*)') then S := TrimLeft(Copy(S, 2, MaxInt));
    if IsBoxLine(S) then L.Delete(I) else L[I] := S;
  end;
  while (L.Count > 0) and (L[0] = '') do L.Delete(0);
  while (L.Count > 0) and (L[L.Count - 1] = '') do L.Delete(L.Count - 1);
  Result := '';
  for I := 0 to L.Count - 1 do
  begin
    if I > 0 then Result := Result + #13#10;
    Result := Result + L[I];
  end;
end;

{ ------------------------------------------------------------------ XML }

{ the text of an XML fragment: <see cref="X"/> as X, <para> as a line break, every other tag gone,
  the entities of < > & " ' read }
function XmlText(const S: string): string;
var
  I, J: Integer;
  Tag, Cref: string;
begin
  Result := '';
  I := 1;
  while I <= Length(S) do
    if S[I] = '<' then
    begin
      J := PosEx('>', S, I);
      if J = 0 then J := Length(S);
      Tag := Copy(S, I + 1, J - I - 1);
      if AnsiStartsText('see ', Tag) or AnsiStartsText('seealso ', Tag) then
      begin
        Cref := Copy(Tag, Pos('"', Tag) + 1, MaxInt);
        Cref := Copy(Cref, 1, Pos('"', Cref) - 1);
        Result := Result + Cref;
      end
      else if AnsiStartsText('para', Tag) or AnsiStartsText('br', Tag) then
        Result := Result + #10;
      I := J + 1;
    end
    else
    begin
      Result := Result + S[I];
      Inc(I);
    end;
  Result := StringReplace(Result, '&lt;', '<', [rfReplaceAll]);
  Result := StringReplace(Result, '&gt;', '>', [rfReplaceAll]);
  Result := StringReplace(Result, '&quot;', '"', [rfReplaceAll]);
  Result := StringReplace(Result, '&apos;', '''', [rfReplaceAll]);
  Result := StringReplace(Result, '&amp;', '&', [rfReplaceAll]);
end;

{ the text of the element Tag of S from Start on (its start tag may carry attributes); False: none.
  Attr: the value of its name="..." }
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
  Text := Trim(XmlText(Copy(S, B + 1, E - B - 1)));
  Start := PosEx('>', S, E);
  if Start = 0 then Start := Length(S) else Inc(Start);
  Result := True;
end;

{ the lines of a text joined: each trimmed, blank lines kept as one }
function JoinLines(const S: string): string;
var
  L: TStringList;
begin
  L := TStringList.Create;
  try
    L.Text := S;
    Result := CleanLines(L);
  finally
    L.Free;
  end;
end;

procedure ReadXml(const Xml: string; var Doc: TDocComment);
var
  P: Integer;
  Attr, T: string;
  Params: TStringList;

  procedure AddText(const S: string);
  begin
    if S = '' then Exit;
    if Doc.Text <> '' then Doc.Text := Doc.Text + #13#10;
    Doc.Text := Doc.Text + JoinLines(S);
  end;

begin
  if Pos('<', Xml) = 0 then
  begin
    AddText(Xml);
    Exit;
  end;
  P := 1;
  if XmlElement(Xml, 'summary', P, Attr, T) then AddText(T);
  P := 1;
  if XmlElement(Xml, 'remarks', P, Attr, T) then AddText(T);
  P := 1;
  if XmlElement(Xml, 'returns', P, Attr, T) and (T <> '') then AddText('Returns: ' + T);
  Params := TStringList.Create;
  try
    P := 1;
    while XmlElement(Xml, 'param', P, Attr, T) do
      if Attr <> '' then Params.Add(Attr + '=' + StringReplace(JoinLines(T), #13#10, ' ', [rfReplaceAll]));
    Doc.Params := Params.Text;
  finally
    Params.Free;
  end;
  { only tags it does not know: their text }
  if (Doc.Text = '') and (Doc.Params = '') then AddText(XmlText(Xml));
end;

{ ------------------------------------------------------------------ the comments }

{ the comment right above the line that begins at LS: its lines' text (XML: Xml True, the /// text) }
function CommentAbove(const S: string; LS: Integer; out Xml: Boolean): string;
var
  L: TStringList;
  P, Q: Integer;
  T, Open, Close: string;
begin
  Result := '';
  Xml := False;
  L := TStringList.Create;
  try
    if LS <= 0 then Exit;
    P := PrevLineStart(S, LS);
    T := Trim(LineAt(S, P));
    { one empty line between, as Delphi's own units have it }
    if (T = '') and (P > 0) then
    begin
      P := PrevLineStart(S, P);
      T := Trim(LineAt(S, P));
    end;
    if Copy(T, 1, 3) = '///' then
    begin
      { /// lines: the XML }
      Xml := True;
      while True do
      begin
        L.Insert(0, Copy(T, 4, MaxInt));
        if P = 0 then Break;
        Q := PrevLineStart(S, P);
        T := Trim(LineAt(S, Q));
        if Copy(T, 1, 3) <> '///' then Break;
        P := Q;
      end;
      Result := L.Text;
      Exit;
    end;
    if Copy(T, 1, 2) = '//' then
    begin
      while True do
      begin
        L.Insert(0, Copy(T, 3, MaxInt));
        if P = 0 then Break;
        Q := PrevLineStart(S, P);
        T := Trim(LineAt(S, Q));
        if (Copy(T, 1, 2) <> '//') or (Copy(T, 1, 3) = '///') then Break;
        P := Q;
      end;
      Result := CleanLines(L);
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
      L.Insert(0, T);
      if Copy(T, 1, Length(Open)) = Open then Break;
      if (P = 0) or (L.Count > 200) then Exit;
      P := PrevLineStart(S, P);
      T := Trim(LineAt(S, P));
      { another block's end before this one's start: no block of this declaration }
      if Pos(Close, T) > 0 then Exit;
    end;
    if Copy(L[0], 1, 2) = '{$' then Exit;          // a compiler directive
    { the markers off the first and the last line }
    L[0] := Copy(L[0], Length(Open) + 1, MaxInt);
    T := L[L.Count - 1];
    L[L.Count - 1] := Copy(T, 1, Length(T) - Length(Close));
    Result := CleanLines(L);
  finally
    L.Free;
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

{ the text's lines, each longer than DocWrap wrapped at its blanks, at most MaxDocLines }
function Fit(const S: string): string;
var
  L, Out: TStringList;
  I, B: Integer;
  T: string;
begin
  L := TStringList.Create;
  Out := TStringList.Create;
  try
    L.Text := S;
    for I := 0 to L.Count - 1 do
    begin
      T := L[I];
      while Length(T) > DocWrap do
      begin
        B := DocWrap;
        while (B > 1) and (T[B] <> ' ') do Dec(B);
        if B <= 1 then B := DocWrap;
        Out.Add(TrimRight(Copy(T, 1, B)));
        T := TrimLeft(Copy(T, B + 1, MaxInt));
      end;
      Out.Add(T);
    end;
    if Out.Count > MaxDocLines then
    begin
      while Out.Count > MaxDocLines do Out.Delete(Out.Count - 1);
      Out[MaxDocLines - 1] := Out[MaxDocLines - 1] + ' ...';
    end;
    Result := '';
    for I := 0 to Out.Count - 1 do
    begin
      if I > 0 then Result := Result + #13#10;
      Result := Result + Out[I];
    end;
  finally
    Out.Free;
    L.Free;
  end;
end;

function DeclarationComment(const Source: string; Line: Integer): TDocComment;
var
  LS: Integer;
  Above, After: string;
  Xml: Boolean;
begin
  Result := NoDocComment;
  LS := LineOffset(Source, Line);
  if LS < 0 then Exit;
  Above := CommentAbove(Source, LS, Xml);
  if Xml then ReadXml(Above, Result) else Result.Text := Above;
  After := CommentAfter(Source, LS);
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
  Result := Fit(Result);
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
