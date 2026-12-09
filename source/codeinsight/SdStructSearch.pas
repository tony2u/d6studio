{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdStructSearch;

{ D6 Studio - Search | Structural Search and Structural Replace: code found by its structure, not its text. A pattern
  is Pascal with placeholders - $Name$ (an expression), $Name:ident$ (one name), $Name:expr$, $Name:stmt$ (one
  statement), $Name:stmts$ (statements, none too) - matched token by token: spacing, line breaks, comments and the
  case of names do not matter; a placeholder named twice stands for the same code both times. A replacement is text
  with the same placeholders, which take the code each matched. Saved patterns are a library (SdNamedLib) in the
  settings and .d6patterns files; those marked Inspect are code inspections too (SdInspect: InspectPatterns), their
  replacement the quick fix. Needs nothing of the IDE. }

interface

uses
  SysUtils, Classes, IniFiles, SdPasLex, SdNamedLib;

const
  StructSection = 'Structural Patterns';   // the section of D6Studio.ini and of a pattern file
  StructFileExt = '.d6patterns';
  StructFileFilter = 'D6 Studio patterns (*.d6patterns)|*.d6patterns|Any file (*.*)|*.*';

type
  TPlaceKind = (pkExpr, pkIdent, pkStmt, pkStmts);

  { a match: its place in the text (0-based) and its first line, and the code each placeholder took }
  TStructMatch = class
  public
    Start, Len, Line: Integer;
    Names, Texts: TStringList;       // a placeholder's name and the code it took, at the same index
    constructor Create;
    destructor Destroy; override;
    function TextOf(const Name: string): string;
  end;

  TPatternItem = record
    Place: Integer;                  // a placeholder's index; -1: a token to match
    Kind: TTokenKind;
    Text: string;                    // a name's or keyword's in upper case
  end;

  TStructMatcher = class
  private
    FItems: array of TPatternItem;
    FNames: TStringList;             // the placeholders: names, Objects - their TPlaceKind
    FError: string;
    { the text's code tokens (comments left out) while a text is searched }
    FRT: TRawToks;
    FTok: array of Integer;          // the code tokens' indices in FRT
    FN: Integer;
    FBindA, FBindB: array of Integer;   // a placeholder's tokens A .. B - 1 (FTok's indices); A -1: not bound
    function Tk(I: Integer): PToken;
    function SameTok(const P: TPatternItem; I: Integer): Boolean;
    function SameSpan(A1, B1, A2: Integer): Boolean;
    function Match(PI, TI: Integer): Integer;
    function MatchPlace(PI, TI: Integer): Integer;
    function EndsHere(Kind: TPlaceKind; K: Integer): Boolean;
    function SpanText(A, B: Integer): string;
  public
    constructor Create(const Pattern: string);
    destructor Destroy; override;
    { the matches of a text's tokens RT (comments in it are skipped) into Matches (TStructMatch, the caller frees them),
      in the text's order, none inside another }
    procedure FindIn(RT: TRawToks; Matches: TList); overload;
    procedure FindIn(const Source: string; Matches: TList); overload;
    { the match that begins at the token at offset Ofs of RT's text; nil: none }
    function MatchAt(RT: TRawToks; Ofs: Integer): TStructMatch;
    property Error: string read FError;          // '' when the pattern compiled
    property Names: TStringList read FNames;
  end;

  TStructPattern = class(TNamedItem)
  public
    Pattern, Replace, Message: string;
    Inspect: Boolean;                // a code inspection too
    function WarningText: string;    // Error Insight's message of its warning
    procedure Assign(Source: TStructPattern);
    function SameAs(Other: TStructPattern): Boolean;
  end;

  TStructLibrary = class(TNamedLibrary)
  private
    function GetPattern(Index: Integer): TStructPattern;
  protected
    function NewItem: TNamedItem; override;
    function ReadItem(Ini: TCustomIniFile; const Section: string; N: Integer; Item: TNamedItem): Boolean; override;
    procedure WriteItem(Ini: TCustomIniFile; const Section: string; N: Integer; Item: TNamedItem); override;
  public
    constructor Create;
    { a copy of the library's patterns }
    procedure Assign(Source: TStructLibrary);
    { the same patterns, in the same order }
    function SameAs(Other: TStructLibrary): Boolean;
    { the ready-made patterns, those whose name is there already left out }
    procedure AddStarters;
    { the pattern a warning's message names; nil: none }
    function PatternOfWarning(const Msg: string): TStructPattern;
    function InspectCount: Integer;
    property Patterns[Index: Integer]: TStructPattern read GetPattern; default;
  end;

{ the replacement Template with each placeholder's code of M; Source the text M was found in - a template of
  several lines takes the line breaks of Source and the indentation of the match's line }
function StructReplaceText(const Template: string; M: TStructMatch; const Source: string): string;
{ the placeholders Template names that Pattern does not have ('' none) }
function StructMissingNames(const Template: string; M: TStructMatcher): string;

var
  { the user's patterns: those marked Inspect are code inspections (the IDE sets it; nil none) - InspectStamp grows at
    each change, so that what was inspected before is inspected again }
  InspectPatterns: TStructLibrary;
  InspectStamp: Integer;

implementation

const
  PlaceTag = '__sdplace';            // a placeholder's stand-in name while the pattern is lexed: __sdplaceN
  KindNames: array[TPlaceKind] of string = ('expr', 'ident', 'stmt', 'stmts');
  MaxSpan = 4000;                    // the most tokens a placeholder takes

{ ---------------------------------------------------------------------------- }
{ placeholders in a text }

type
  { what Scan found at a $ }
  TPlaceRef = record
    Name: string;
    Kind: TPlaceKind;
    KindGiven: Boolean;
    BadKind: Boolean;                // $Name:kind$ of a kind that is none of the four
    Len: Integer;                    // the placeholder's characters, the $ ... $
  end;

{ the placeholder at S[P] ($Name$ or $Name:kind$); False: none ($$ or a $ of a number), or one of a kind that is none
  of the four (BadKind) }
function PlaceAt(const S: string; P: Integer; out R: TPlaceRef): Boolean;
var
  Q, K: Integer;
  W: string;
  PK: TPlaceKind;
begin
  Result := False;
  R.Name := '';
  R.Kind := pkExpr;
  R.KindGiven := False;
  R.BadKind := False;
  R.Len := 0;
  Q := P + 1;
  if (Q > Length(S)) or not (S[Q] in ['A'..'Z', 'a'..'z', '_']) then Exit;
  while (Q <= Length(S)) and (S[Q] in ['A'..'Z', 'a'..'z', '0'..'9', '_']) do Inc(Q);
  R.Name := Copy(S, P + 1, Q - P - 1);
  if (Q <= Length(S)) and (S[Q] = ':') then
  begin
    K := Q + 1;
    while (K <= Length(S)) and (S[K] in ['A'..'Z', 'a'..'z']) do Inc(K);
    if (K > Length(S)) or (S[K] <> '$') then Exit;     // a hex number before a colon (case $FF:)
    W := LowerCase(Copy(S, Q + 1, K - Q - 1));
    R.KindGiven := True;
    R.BadKind := True;
    for PK := Low(TPlaceKind) to High(TPlaceKind) do
      if KindNames[PK] = W then
      begin
        R.Kind := PK;
        R.BadKind := False;
      end;
    Q := K;
  end;
  if (Q > Length(S)) or (S[Q] <> '$') then Exit;
  R.Len := Q - P + 1;
  Result := not R.BadKind;
end;

{ the part of a pattern or template at S[P], P after it: a placeholder (True, R), or text (False, Ch - $$ gives a $;
  a $ of no placeholder, such as a number's, itself, R.BadKind telling when it was one of a wrong kind) }
function TemplatePart(const S: string; var P: Integer; out R: TPlaceRef; out Ch: string): Boolean;
begin
  Result := False;
  R.BadKind := False;
  if (S[P] = '$') and (P < Length(S)) and (S[P + 1] = '$') then
  begin
    Ch := '$';
    Inc(P, 2);
    Exit;
  end;
  if (S[P] = '$') and PlaceAt(S, P, R) then
  begin
    Ch := '';
    Inc(P, R.Len);
    Result := True;
    Exit;
  end;
  Ch := S[P];
  Inc(P);
end;

{ ---------------------------------------------------------------------------- }
{ TStructMatch }

constructor TStructMatch.Create;
begin
  inherited Create;
  Names := TStringList.Create;
  Texts := TStringList.Create;
end;

destructor TStructMatch.Destroy;
begin
  Names.Free;
  Texts.Free;
  inherited Destroy;
end;

function TStructMatch.TextOf(const Name: string): string;
var
  I: Integer;
begin
  I := Names.IndexOf(Name);
  if I >= 0 then Result := Texts[I] else Result := '';
end;

{ ---------------------------------------------------------------------------- }
{ TStructMatcher }

constructor TStructMatcher.Create(const Pattern: string);
var
  S, Sub, Ch: string;
  P, I, K: Integer;
  R: TPlaceRef;
  RT: TRawToks;
begin
  inherited Create;
  FNames := TStringList.Create;
  { the placeholders replaced by names the lexer takes as identifiers }
  S := '';
  P := 1;
  while P <= Length(Pattern) do
  begin
    if TemplatePart(Pattern, P, R, Ch) then
    begin
        K := FNames.IndexOf(R.Name);
        if K < 0 then K := FNames.AddObject(R.Name, TObject(Ord(R.Kind)))
        else if R.KindGiven and (TPlaceKind(FNames.Objects[K]) <> R.Kind) then
        begin
          if TPlaceKind(FNames.Objects[K]) = pkExpr then FNames.Objects[K] := TObject(Ord(R.Kind))
          else
          begin
            FError := Format('$%s$ is given two kinds.', [R.Name]);
            Exit;
          end;
        end;
        S := S + ' ' + PlaceTag + IntToStr(K) + ' ';
    end
    else if R.BadKind then
    begin
      FError := Format('$%s$: a placeholder''s kind is expr, ident, stmt or stmts.', [R.Name]);
      Exit;
    end
    else
      S := S + Ch;
  end;
  RT := TRawToks.Create(S, False);
  try
    for I := 0 to RT.N - 1 do
    begin
      if RT.T[I].Kind = tkEOF then Break;
      SetLength(FItems, Length(FItems) + 1);
      with FItems[High(FItems)] do
      begin
        Place := -1;
        Kind := RT.T[I].Kind;
        Text := RT.Txt(I);
        if (Kind = tkIdent) and (Copy(Text, 1, Length(PlaceTag)) = PlaceTag) then
        begin
          Sub := Copy(Text, Length(PlaceTag) + 1, MaxInt);
          Place := StrToIntDef(Sub, -1);
        end
        else if Kind in [tkIdent, tkKeyword, tkNumber] then
          Text := UpperCase(Text);
      end;
    end;
  finally
    RT.Free;
  end;
  if Length(FItems) = 0 then FError := 'The pattern has no code.';
end;

destructor TStructMatcher.Destroy;
begin
  FNames.Free;
  inherited Destroy;
end;

function TStructMatcher.Tk(I: Integer): PToken;
begin
  Result := @FRT.T[FTok[I]];
end;

{ the code of the text's tokens A .. B - 1 as written }
function TStructMatcher.SpanText(A, B: Integer): string;
var
  S, E: Integer;
begin
  if B <= A then
  begin
    Result := '';
    Exit;
  end;
  S := Tk(A).Start;
  E := Tk(B - 1).Start + Tk(B - 1).Len;
  Result := Copy(FRT.Src, S + 1, E - S);
end;

function TStructMatcher.SameTok(const P: TPatternItem; I: Integer): Boolean;
var
  T: PToken;
  S: string;
begin
  Result := False;
  if I >= FN then Exit;
  T := Tk(I);
  if T.Kind <> P.Kind then Exit;
  SetString(S, T.Ptr, T.Len);
  if P.Kind in [tkIdent, tkKeyword, tkNumber] then Result := UpperCase(S) = P.Text
  else Result := S = P.Text;
end;

{ the text's tokens A1 .. B1 - 1 and those from A2 on are the same code }
function TStructMatcher.SameSpan(A1, B1, A2: Integer): Boolean;
var
  I: Integer;
  P: TPatternItem;
  S: string;
begin
  Result := False;
  if A2 + (B1 - A1) > FN then Exit;
  for I := 0 to B1 - A1 - 1 do
  begin
    P.Kind := Tk(A1 + I).Kind;
    SetString(S, Tk(A1 + I).Ptr, Tk(A1 + I).Len);
    if P.Kind in [tkIdent, tkKeyword, tkNumber] then P.Text := UpperCase(S) else P.Text := S;
    if not SameTok(P, A2 + I) then Exit;
  end;
  Result := True;
end;

{ a placeholder of Kind can end before token K: the code there cannot go on as an expression, a statement }
function TStructMatcher.EndsHere(Kind: TPlaceKind; K: Integer): Boolean;
var
  T: PToken;
begin
  Result := K >= FN;
  if Result then Exit;
  T := Tk(K);
  case Kind of
    pkExpr:
      Result := ((T.Kind = tkSymbol) and (T.Symbol in [sySemicolon, syRParen, syRBracket, syComma, syAssign, syColon,
        syDotDot])) or ((T.Kind = tkKeyword) and (T.Keyword in [kwThen, kwDo, kwOf, kwTo, kwDownto, kwElse, kwEnd,
        kwUntil, kwExcept, kwFinally]));
    pkStmt, pkStmts:
      Result := ((T.Kind = tkSymbol) and (T.Symbol = sySemicolon)) or
        ((T.Kind = tkKeyword) and (T.Keyword in [kwEnd, kwElse, kwUntil, kwExcept, kwFinally]));
  else
    Result := True;
  end;
end;

{ placeholder PI at token TI, then the rest of the pattern: the end of the match (FTok's index); -1 none. The shortest
  code first that keeps its brackets and blocks whole and then lets the rest match }
function TStructMatcher.MatchPlace(PI, TI: Integer): Integer;
var
  Ph, K, Parens, Blocks, Repeats, Ifs: Integer;
  Kind: TPlaceKind;
  T: PToken;
  Last: Boolean;

  function TryEnd(E: Integer): Integer;
  begin
    Result := -1;
    if Last and not EndsHere(Kind, E) then Exit;
    FBindA[Ph] := TI;
    FBindB[Ph] := E;
    Result := Match(PI + 1, E);
    if Result < 0 then FBindA[Ph] := -1;
  end;

begin
  Result := -1;
  Ph := FItems[PI].Place;
  Kind := TPlaceKind(FNames.Objects[Ph]);
  Last := PI = High(FItems);
  { named before: the same code again }
  if FBindA[Ph] >= 0 then
  begin
    if SameSpan(FBindA[Ph], FBindB[Ph], TI) then Result := Match(PI + 1, TI + FBindB[Ph] - FBindA[Ph]);
    Exit;
  end;
  if Kind = pkIdent then
  begin
    if (TI < FN) and (Tk(TI).Kind = tkIdent) then Result := TryEnd(TI + 1);
    Exit;
  end;
  if Kind = pkStmts then
  begin
    Result := TryEnd(TI);                            // no statement at all
    if Result >= 0 then Exit;
  end;
  Parens := 0;
  Blocks := 0;
  Repeats := 0;
  Ifs := 0;
  K := TI;
  while (K < FN) and (K - TI < MaxSpan) do
  begin
    T := Tk(K);
    { what ends the placeholder's code where no bracket or block is open }
    if (Parens = 0) and (Blocks = 0) and (Repeats = 0) then
    begin
      if T.Kind = tkSymbol then
        case T.Symbol of
          syRParen, syRBracket: Break;
          sySemicolon: if Kind <> pkStmts then Break;
          syComma, syAssign, syColon: if Kind = pkExpr then Break;
        end
      else if T.Kind = tkKeyword then
        case T.Keyword of
          kwEnd, kwUntil, kwExcept, kwFinally: Break;
          kwElse:
            if (Kind = pkExpr) or (Ifs = 0) then Break
            else Dec(Ifs);
          kwThen, kwDo, kwOf, kwTo, kwDownto, kwBegin, kwRepeat, kwIf, kwWhile, kwFor, kwCase, kwTry, kwWith,
          kwRaise, kwGoto, kwAsm:
            if Kind = pkExpr then Break
            else if T.Keyword = kwIf then Inc(Ifs);
        end;
    end;
    { brackets and blocks }
    if T.Kind = tkSymbol then
      case T.Symbol of
        syLParen, syLBracket: Inc(Parens);
        syRParen, syRBracket:
          begin
            Dec(Parens);
            if Parens < 0 then Break;
          end;
      end
    else if T.Kind = tkKeyword then
      case T.Keyword of
        kwBegin, kwTry, kwCase, kwAsm, kwRecord: Inc(Blocks);
        kwEnd:
          begin
            Dec(Blocks);
            if Blocks < 0 then Break;
          end;
        kwRepeat: Inc(Repeats);
        kwUntil:
          begin
            Dec(Repeats);
            if Repeats < 0 then Break;
          end;
      end;
    Inc(K);
    if (Parens = 0) and (Blocks = 0) and (Repeats = 0) then
    begin
      Result := TryEnd(K);
      if Result >= 0 then Exit;
    end;
  end;
end;

{ the pattern from item PI at the text's token TI: the end of the match (FTok's index); -1 none }
function TStructMatcher.Match(PI, TI: Integer): Integer;
begin
  while PI <= High(FItems) do
  begin
    if FItems[PI].Place >= 0 then
    begin
      Result := MatchPlace(PI, TI);
      Exit;
    end;
    if not SameTok(FItems[PI], TI) then
    begin
      Result := -1;
      Exit;
    end;
    Inc(PI);
    Inc(TI);
  end;
  Result := TI;
end;

procedure TStructMatcher.FindIn(RT: TRawToks; Matches: TList);
var
  I, K, E: Integer;
  M: TStructMatch;
begin
  if FError <> '' then Exit;
  FRT := RT;
  SetLength(FTok, RT.N);
  FN := 0;
  for I := 0 to RT.N - 1 do
    if not (RT.T[I].Kind in [tkComment, tkEOF]) and (RT.T[I].Len > 0) then
    begin
      FTok[FN] := I;
      Inc(FN);
    end;
  SetLength(FBindA, FNames.Count);
  SetLength(FBindB, FNames.Count);
  I := 0;
  while I < FN do
  begin
    for K := 0 to FNames.Count - 1 do FBindA[K] := -1;
    E := Match(0, I);
    if E > I then
    begin
      M := TStructMatch.Create;
      M.Start := Tk(I).Start;
      M.Len := Tk(E - 1).Start + Tk(E - 1).Len - M.Start;
      M.Line := Tk(I).Line;
      for K := 0 to FNames.Count - 1 do
      begin
        M.Names.Add(FNames[K]);
        if FBindA[K] >= 0 then M.Texts.Add(SpanText(FBindA[K], FBindB[K])) else M.Texts.Add('');
      end;
      Matches.Add(M);
      I := E;
    end
    else
      Inc(I);
  end;
  FRT := nil;
end;

procedure TStructMatcher.FindIn(const Source: string; Matches: TList);
var
  RT: TRawToks;
begin
  RT := TRawToks.Create(Source, False);
  try
    FindIn(RT, Matches);
  finally
    RT.Free;
  end;
end;

function TStructMatcher.MatchAt(RT: TRawToks; Ofs: Integer): TStructMatch;
var
  L: TList;
  I: Integer;
begin
  Result := nil;
  L := TList.Create;
  try
    FindIn(RT, L);
    for I := 0 to L.Count - 1 do
      if (Result = nil) and (TStructMatch(L[I]).Start = Ofs) then Result := TStructMatch(L[I])
      else TObject(L[I]).Free;
  finally
    L.Free;
  end;
end;

{ ---------------------------------------------------------------------------- }
{ replacements }

function StructReplaceText(const Template: string; M: TStructMatch; const Source: string): string;
var
  P, LS: Integer;
  R: TPlaceRef;
  EOL, Indent, Ch: string;
begin
  Result := '';
  P := 1;
  while P <= Length(Template) do
    if TemplatePart(Template, P, R, Ch) then Result := Result + M.TextOf(R.Name)
    else Result := Result + Ch;
  { several lines: the text's line breaks, the lines after the first at the match's indentation }
  if (Pos(#10, Result) > 0) or (Pos(#13, Result) > 0) then
  begin
    EOL := DetectEOL(Source);
    LS := LineStartOf(Source, M.Start);
    Indent := IndentAt(Source, LS);
    Result := StringReplace(StringReplace(StringReplace(Result, #13#10, #10, [rfReplaceAll]), #13, #10,
      [rfReplaceAll]), #10, EOL + Indent, [rfReplaceAll]);
  end;
end;

function StructMissingNames(const Template: string; M: TStructMatcher): string;
var
  P: Integer;
  R: TPlaceRef;
  Ch: string;
begin
  Result := '';
  P := 1;
  while P <= Length(Template) do
    if TemplatePart(Template, P, R, Ch) and (M.Names.IndexOf(R.Name) < 0) and
      (Pos('$' + R.Name + '$', Result) = 0) then
    begin
      if Result <> '' then Result := Result + ', ';
      Result := Result + '$' + R.Name + '$';
    end;
end;

{ ---------------------------------------------------------------------------- }
{ the library }

function TStructPattern.WarningText: string;
begin
  if Message <> '' then Result := Message else Result := 'Code that matches the pattern';
  Result := Result + ' [' + Name + ']';
end;

constructor TStructLibrary.Create;
begin
  inherited Create(StructSection, 'Pattern ');
end;

function TStructLibrary.GetPattern(Index: Integer): TStructPattern;
begin
  Result := TStructPattern(Items[Index]);
end;

function TStructLibrary.NewItem: TNamedItem;
begin
  Result := TStructPattern.Create;
end;

function TStructLibrary.ReadItem(Ini: TCustomIniFile; const Section: string; N: Integer; Item: TNamedItem): Boolean;
var
  P: TStructPattern;
begin
  P := TStructPattern(Item);
  P.Pattern := LinesOfIni(Ini.ReadString(Section, 'Pattern' + IntToStr(N), ''));
  P.Replace := LinesOfIni(Ini.ReadString(Section, 'Replace' + IntToStr(N), ''));
  P.Message := Ini.ReadString(Section, 'Message' + IntToStr(N), '');
  P.Inspect := Ini.ReadBool(Section, 'Inspect' + IntToStr(N), False);
  Result := Trim(P.Pattern) <> '';
end;

procedure TStructLibrary.WriteItem(Ini: TCustomIniFile; const Section: string; N: Integer; Item: TNamedItem);
var
  P: TStructPattern;
begin
  P := TStructPattern(Item);
  Ini.WriteString(Section, 'Pattern' + IntToStr(N), IniLines(P.Pattern));
  Ini.WriteString(Section, 'Replace' + IntToStr(N), IniLines(P.Replace));
  Ini.WriteString(Section, 'Message' + IntToStr(N), P.Message);
  Ini.WriteBool(Section, 'Inspect' + IntToStr(N), P.Inspect);
end;

procedure TStructPattern.Assign(Source: TStructPattern);
begin
  Name := Source.Name;
  Pattern := Source.Pattern;
  Replace := Source.Replace;
  Message := Source.Message;
  Inspect := Source.Inspect;
end;

function TStructPattern.SameAs(Other: TStructPattern): Boolean;
begin
  Result := (Name = Other.Name) and (Pattern = Other.Pattern) and (Replace = Other.Replace) and
    (Message = Other.Message) and (Inspect = Other.Inspect);
end;

procedure TStructLibrary.Assign(Source: TStructLibrary);
var
  I: Integer;
  P: TStructPattern;
begin
  Clear;
  for I := 0 to Source.Count - 1 do
  begin
    P := TStructPattern.Create;
    P.Assign(Source[I]);
    List.Add(P);
  end;
end;

function TStructLibrary.SameAs(Other: TStructLibrary): Boolean;
var
  I: Integer;
begin
  Result := Count = Other.Count;
  for I := 0 to Count - 1 do
    if Result then Result := Patterns[I].SameAs(Other[I]);
end;

procedure TStructLibrary.AddStarters;

  procedure Add(const Name, Pattern, Replace, Message: string);
  var
    P: TStructPattern;
  begin
    if IndexOfName(Name) >= 0 then Exit;
    P := TStructPattern.Create;
    P.Name := Name;
    P.Pattern := Pattern;
    P.Replace := Replace;
    P.Message := Message;
    Insert(P, Count);
  end;

begin
  Add('Free and nil', '$X$.Free;'#13#10'$X$ := nil;', 'FreeAndNil($X$);',
    'Free and nil: FreeAndNil does both');
  Add('Assigned before Free', 'if Assigned($X$) then $X$.Free;', '$X$.Free;',
    'Free does nothing to nil: no need to ask Assigned first');
  Add('nil before Free', 'if $X$ <> nil then $X$.Free;', '$X$.Free;',
    'Free does nothing to nil: no need to compare with nil first');
  Add('Boolean by if', 'if $C$ then $X$ := True else $X$ := False;', '$X$ := $C$;',
    'A Boolean set by if: assign the condition');
end;

function TStructLibrary.PatternOfWarning(const Msg: string): TStructPattern;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
  begin
    Result := Patterns[I];
    if Result.Inspect and (Result.WarningText = Msg) then Exit;
  end;
  Result := nil;
end;

function TStructLibrary.InspectCount: Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to Count - 1 do
    if Patterns[I].Inspect then Inc(Result);
end;

end.
