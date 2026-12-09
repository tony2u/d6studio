{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit AiRegex;

{ Regular expressions for search_code: does a line hold a match of the pattern. The pattern is
  parsed into a tree and compiled into the instructions of a Thompson automaton, which a Pike
  machine runs over the line - every thread in step, so the time is the line's length times the
  program's, never exponential, and nothing recurses with the text.
  The syntax: literal characters; . (any character); [abc], [a-z], [^...] with \d \w \s and their
  negations inside; \d \D \w \W \s \S \b \B; \t \n \r \f \v \xHH; \ before any other
  punctuation for the character itself; ^ and $ (the line's start and end); ( ), (?: ); |; the
  quantifiers * + ? and the bounds n, n, and n,m in braces, each optionally followed by ? (lazy:
  the same for a match test). The text is bytes: UTF-8 characters beyond ASCII are their bytes, which \w counts as
  word characters, so that \b keeps such words whole. }

interface

{$I ..\kit\KitCompiler.inc}

uses
  SysUtils;

type
  EAiRegexError = class(Exception);

  TAiCharSet = set of Char;

  TAiRegex = class
  private
    FOps: array of Integer;        // the instructions' kinds
    FArgs: array of Integer;       // their argument: a set's index, a jump's target
    FArgs2: array of Integer;      // a split's second target
    FCount: Integer;
    FSets: array of TAiCharSet;
    FSetCount: Integer;
    function Emit(Op, Arg, Arg2: Integer): Integer;
    function AddSet(const S: TAiCharSet): Integer;
    procedure Compile(const Pattern: string; IgnoreCase: Boolean);
  public
    { raises EAiRegexError, its message naming what is wrong and where }
    constructor Create(const Pattern: string; IgnoreCase: Boolean);
    { the text holds a match }
    function Matches(const S: string): Boolean; overload;
    { Len bytes from P (one line: ^ and $ are its ends) hold a match }
    function Matches(P: PChar; Len: Integer): Boolean; overload;
  end;

implementation

const
  opSet = 0;          // a character of FSets[Arg]
  opSplit = 1;        // go on at Arg and at Arg2
  opJmp = 2;          // go on at Arg
  opBol = 3;          // the line's start
  opEol = 4;          // the line's end
  opWordB = 5;        // a word's edge
  opNotWordB = 6;     // not a word's edge
  opMatch = 7;

  MaxProgram = 50000; // instructions: a pattern that expands past this is refused
  MaxRepeat = 1000;   // the largest bound of {n,m}
  MaxNesting = 200;   // the deepest groups and repetitions of repetitions (the parser recurses)

  WordChars: TAiCharSet = ['A'..'Z', 'a'..'z', '0'..'9', '_', #128..#255];
  DigitChars: TAiCharSet = ['0'..'9'];
  SpaceChars: TAiCharSet = [' ', #9, #10, #11, #12, #13];

type
  TIntArray = array of Integer;

  TNodeKind = (nkSet, nkBol, nkEol, nkWordB, nkNotWordB, nkConcat, nkAlt, nkRepeat, nkEmpty);

  TNode = class
  public
    Kind: TNodeKind;
    SetIndex: Integer;
    Items: array of TNode;          // nkConcat, nkAlt: the parts; nkRepeat: the one repeated
    Count: Integer;
    Min, Max: Integer;              // nkRepeat; Max -1: no bound
    constructor Create(AKind: TNodeKind);
    destructor Destroy; override;
    procedure Add(N: TNode);
  end;

  TParser = class
  private
    FRe: TAiRegex;
    FText: string;
    FPos: Integer;
    FIgnoreCase: Boolean;
    FDepth: Integer;
    procedure Error(const Msg: string);
    function Peek: Char;
    function AtEnd: Boolean;
    function Fold(const S: TAiCharSet): TAiCharSet;
    function SetNode(const S: TAiCharSet): TNode;
    function ParseAlt: TNode;
    function ParseConcat: TNode;
    function ParseRepeat: TNode;
    function ParseAtom: TNode;
    function ParseClass: TNode;
    function ParseEscape(InClass: Boolean; out S: TAiCharSet): Boolean;
    function ParseBound(out Min, Max: Integer): Boolean;
  public
    constructor Create(ARe: TAiRegex; const AText: string; AIgnoreCase: Boolean);
    function Parse: TNode;
  end;

{ ---------------------------------------------------------------- TNode }

constructor TNode.Create(AKind: TNodeKind);
begin
  inherited Create;
  Kind := AKind;
  Max := -1;
end;

destructor TNode.Destroy;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do Items[I].Free;
  inherited;
end;

procedure TNode.Add(N: TNode);
begin
  if Count = Length(Items) then SetLength(Items, Count * 2 + 2);
  Items[Count] := N;
  Inc(Count);
end;

{ ---------------------------------------------------------------- TParser }

constructor TParser.Create(ARe: TAiRegex; const AText: string; AIgnoreCase: Boolean);
begin
  inherited Create;
  FRe := ARe;
  FText := AText;
  FPos := 1;
  FIgnoreCase := AIgnoreCase;
end;

procedure TParser.Error(const Msg: string);
begin
  raise EAiRegexError.CreateFmt('The regular expression is not valid at character %d: %s', [FPos, Msg]);
end;

function TParser.AtEnd: Boolean;
begin
  Result := FPos > Length(FText);
end;

function TParser.Peek: Char;
begin
  if AtEnd then Result := #0 else Result := FText[FPos];
end;

{ the set with the other case of its ASCII letters, when the case is ignored }
function TParser.Fold(const S: TAiCharSet): TAiCharSet;
var
  C: Char;
begin
  Result := S;
  if not FIgnoreCase then Exit;
  for C := 'A' to 'Z' do
    if (C in S) or (Chr(Ord(C) + 32) in S) then Result := Result + [C, Chr(Ord(C) + 32)];
end;

function TParser.SetNode(const S: TAiCharSet): TNode;
begin
  Result := TNode.Create(nkSet);
  Result.SetIndex := FRe.AddSet(S);
end;

function TParser.Parse: TNode;
begin
  Result := ParseAlt;
  if not AtEnd then
  begin
    Result.Free;
    Error('")" without "(".');
  end;
end;

function TParser.ParseAlt: TNode;
var
  N: TNode;
begin
  N := ParseConcat;
  if Peek <> '|' then
  begin
    Result := N;
    Exit;
  end;
  Result := TNode.Create(nkAlt);
  Result.Add(N);
  try
    while Peek = '|' do
    begin
      Inc(FPos);
      Result.Add(ParseConcat);
    end;
  except
    Result.Free;
    raise;
  end;
end;

function TParser.ParseConcat: TNode;
begin
  Result := TNode.Create(nkConcat);
  try
    while not AtEnd and (Peek <> '|') and (Peek <> ')') do Result.Add(ParseRepeat);
  except
    Result.Free;
    raise;
  end;
  if Result.Count = 0 then Result.Kind := nkEmpty;
end;

{ a bound at FPos - n, n, or n,m in braces -; False (FPos kept) when the brace does not begin one: it is
  a character }
function TParser.ParseBound(out Min, Max: Integer): Boolean;
var
  P: Integer;

  function Number(out N: Integer): Boolean;
  var
    S: Integer;
  begin
    S := P;
    N := 0;
    while (P <= Length(FText)) and (FText[P] in ['0'..'9']) do
    begin
      if N <= MaxRepeat then N := N * 10 + Ord(FText[P]) - Ord('0');
      Inc(P);
    end;
    Result := P > S;
  end;

begin
  Result := False;
  P := FPos + 1;
  if not Number(Min) then Exit;
  if (P <= Length(FText)) and (FText[P] = '}') then Max := Min
  else if (P <= Length(FText)) and (FText[P] = ',') then
  begin
    Inc(P);
    if not Number(Max) then Max := -1;
    if (P > Length(FText)) or (FText[P] <> '}') then Exit;
  end
  else
    Exit;
  FPos := P + 1;
  if (Min > MaxRepeat) or (Max > MaxRepeat) then Error(Format('a repetition beyond %d.', [MaxRepeat]));
  if (Max >= 0) and (Max < Min) then Error('{n,m} with m less than n.');
  Result := True;
end;

function TParser.ParseRepeat: TNode;
var
  N: TNode;
  Min, Max: Integer;
  Q: Char;
  Wraps: Integer;
begin
  Result := ParseAtom;
  Wraps := 0;
  repeat
    Q := Peek;
    case Q of
      '*': begin Min := 0; Max := -1; Inc(FPos); end;
      '+': begin Min := 1; Max := -1; Inc(FPos); end;
      '?': begin Min := 0; Max := 1; Inc(FPos); end;
      '{':
        try
          if not ParseBound(Min, Max) then Exit;
        except
          Result.Free;
          raise;
        end;
    else
      Exit;
    end;
    if Result.Kind in [nkBol, nkEol, nkWordB, nkNotWordB, nkEmpty] then
    begin
      Result.Free;
      Error('nothing to repeat before "' + Q + '".');
    end;
    Inc(Wraps);
    if FDepth + Wraps > MaxNesting then
    begin
      Result.Free;
      Error('repetitions nested too deeply.');
    end;
    { the lazy form matches the same lines }
    if Peek = '?' then Inc(FPos);
    N := TNode.Create(nkRepeat);
    N.Add(Result);
    N.Min := Min;
    N.Max := Max;
    Result := N;
  until False;
end;

function TParser.ParseAtom: TNode;
var
  C: Char;
  S: TAiCharSet;
begin
  Result := nil;
  C := Peek;
  case C of
    '(':
      begin
        Inc(FPos);
        if Copy(FText, FPos, 2) = '?:' then Inc(FPos, 2)
        else if Peek = '?' then Error('only (?: ) groups are supported.');
        Inc(FDepth);
        if FDepth > MaxNesting then Error('groups nested too deeply.');
        Result := ParseAlt;
        if Peek <> ')' then
        begin
          Result.Free;
          Error('"(" without ")".');
        end;
        Dec(FDepth);
        Inc(FPos);
      end;
    '[': Result := ParseClass;
    '.':
      begin
        Inc(FPos);
        Result := SetNode([#0..#255] - [#10, #13]);
      end;
    '^':
      begin
        Inc(FPos);
        Result := TNode.Create(nkBol);
      end;
    '$':
      begin
        Inc(FPos);
        Result := TNode.Create(nkEol);
      end;
    '\':
      begin
        if Copy(FText, FPos, 2) = '\b' then
        begin
          Inc(FPos, 2);
          Result := TNode.Create(nkWordB);
        end
        else if Copy(FText, FPos, 2) = '\B' then
        begin
          Inc(FPos, 2);
          Result := TNode.Create(nkNotWordB);
        end
        else
        begin
          ParseEscape(False, S);
          Result := SetNode(Fold(S));
        end;
      end;
    '*', '+', '?': Error('nothing to repeat before "' + C + '".');
  else
    Inc(FPos);
    Result := SetNode(Fold([C]));
  end;
end;

{ an escape at FPos (its backslash) as a set of characters; True when it is a class (\d \w \s ...) }
function TParser.ParseEscape(InClass: Boolean; out S: TAiCharSet): Boolean;
var
  C: Char;
  H: string;
  V: Integer;
begin
  Result := False;
  Inc(FPos);
  if AtEnd then Error('"\" at the end.');
  C := FText[FPos];
  Inc(FPos);
  case C of
    'd': begin S := DigitChars; Result := True; end;
    'D': begin S := [#0..#255] - DigitChars; Result := True; end;
    'w': begin S := WordChars; Result := True; end;
    'W': begin S := [#0..#255] - WordChars; Result := True; end;
    's': begin S := SpaceChars; Result := True; end;
    'S': begin S := [#0..#255] - SpaceChars; Result := True; end;
    't': S := [#9];
    'n': S := [#10];
    'r': S := [#13];
    'f': S := [#12];
    'v': S := [#11];
    'x':
      begin
        H := Copy(FText, FPos, 2);
        if (Length(H) < 2) or not (H[1] in ['0'..'9', 'A'..'F', 'a'..'f']) or
          not (H[2] in ['0'..'9', 'A'..'F', 'a'..'f']) then Error('\x needs two hexadecimal digits.');
        V := StrToInt('$' + H);
        Inc(FPos, 2);
        S := [Chr(V)];
      end;
  else
    if C in ['A'..'Z', 'a'..'z', '0'..'9'] then
    begin
      Dec(FPos);
      Error('the escape \' + C + ' is not supported.');
    end;
    S := [C];
  end;
end;

{ the first character of a set (#0 for an empty one) }
function FirstChar(const S: TAiCharSet): Char;
var
  C: Char;
begin
  for C := #0 to #255 do
    if C in S then
    begin
      Result := C;
      Exit;
    end;
  Result := #0;
end;

function TParser.ParseClass: TNode;
var
  S, E: TAiCharSet;
  Negate, First, IsClass: Boolean;
  Lo, Hi: Char;
begin
  Inc(FPos);
  Negate := Peek = '^';
  if Negate then Inc(FPos);
  { Delphi 6 sees no assignment on every path (W1036); RAD Studio sees it is never read so (H2077) }
  {$IFNDEF UNICODE}
  Lo := #0;
  {$ENDIF}
  S := [];
  First := True;
  repeat
    if AtEnd then Error('"[" without "]".');
    if (Peek = ']') and not First then Break;
    First := False;
    if Peek = '\' then
    begin
      IsClass := ParseEscape(True, E);
      if IsClass then
      begin
        S := S + E;
        Continue;
      end;
      Lo := FirstChar(E);
    end
    else
    begin
      Lo := FText[FPos];
      Inc(FPos);
    end;
    { a range: a-b, not a- before the end }
    if (Peek = '-') and (FPos < Length(FText)) and (FText[FPos + 1] <> ']') then
    begin
      Inc(FPos);
      if Peek = '\' then
      begin
        if ParseEscape(True, E) then Error('a class cannot end a range.');
        Hi := FirstChar(E);
      end
      else
      begin
        Hi := FText[FPos];
        Inc(FPos);
      end;
      if Hi < Lo then Error('a range whose end is before its start.');
      S := S + [Lo..Hi];
    end
    else
      S := S + [Lo];
  until False;
  Inc(FPos);
  S := Fold(S);
  if Negate then S := [#0..#255] - S - [#10, #13];
  Result := SetNode(S);
end;

{ ---------------------------------------------------------------- TAiRegex }

constructor TAiRegex.Create(const Pattern: string; IgnoreCase: Boolean);
begin
  inherited Create;
  Compile(Pattern, IgnoreCase);
end;

function TAiRegex.AddSet(const S: TAiCharSet): Integer;
begin
  if FSetCount = Length(FSets) then SetLength(FSets, FSetCount * 2 + 8);
  FSets[FSetCount] := S;
  Result := FSetCount;
  Inc(FSetCount);
end;

function TAiRegex.Emit(Op, Arg, Arg2: Integer): Integer;
begin
  if FCount >= MaxProgram then
    raise EAiRegexError.Create('The regular expression is too large: its repetitions expand too far.');
  if FCount = Length(FOps) then
  begin
    SetLength(FOps, FCount * 2 + 16);
    SetLength(FArgs, FCount * 2 + 16);
    SetLength(FArgs2, FCount * 2 + 16);
  end;
  FOps[FCount] := Op;
  FArgs[FCount] := Arg;
  FArgs2[FCount] := Arg2;
  Result := FCount;
  Inc(FCount);
end;

procedure TAiRegex.Compile(const Pattern: string; IgnoreCase: Boolean);
var
  P: TParser;
  Root: TNode;

  procedure Gen(N: TNode);
  var
    I, L, J: Integer;
    Ends: array of Integer;
  begin
    case N.Kind of
      nkSet: Emit(opSet, N.SetIndex, 0);
      nkBol: Emit(opBol, 0, 0);
      nkEol: Emit(opEol, 0, 0);
      nkWordB: Emit(opWordB, 0, 0);
      nkNotWordB: Emit(opNotWordB, 0, 0);
      nkEmpty: ;
      nkConcat:
        for I := 0 to N.Count - 1 do Gen(N.Items[I]);
      nkAlt:
        begin
          { split a, next; a; jmp end; next: split b, next2 ... the last alone }
          SetLength(Ends, N.Count);
          for I := 0 to N.Count - 1 do
          begin
            if I < N.Count - 1 then
            begin
              L := Emit(opSplit, FCount + 1, 0);
              Gen(N.Items[I]);
              Ends[I] := Emit(opJmp, 0, 0);
              FArgs2[L] := FCount;
            end
            else
            begin
              Gen(N.Items[I]);
              Ends[I] := -1;
            end;
          end;
          for I := 0 to N.Count - 2 do FArgs[Ends[I]] := FCount;
        end;
      nkRepeat:
        begin
          for I := 1 to N.Min do Gen(N.Items[0]);
          if N.Max < 0 then
          begin
            { L: split body, end; body; jmp L }
            L := Emit(opSplit, FCount + 1, 0);
            Gen(N.Items[0]);
            Emit(opJmp, L, 0);
            FArgs2[L] := FCount;
          end
          else if N.Max > N.Min then
          begin
            { each optional copy may end the repetition: its split's second target is the end }
            SetLength(Ends, N.Max - N.Min);
            for I := 0 to N.Max - N.Min - 1 do
            begin
              Ends[I] := Emit(opSplit, FCount + 1, 0);
              Gen(N.Items[0]);
            end;
            for J := 0 to High(Ends) do FArgs2[Ends[J]] := FCount;
          end;
        end;
    end;
  end;

begin
  P := TParser.Create(Self, Pattern, IgnoreCase);
  try
    Root := P.Parse;
  finally
    P.Free;
  end;
  try
    Gen(Root);
    Emit(opMatch, 0, 0);
  finally
    Root.Free;
  end;
end;

function TAiRegex.Matches(const S: string): Boolean;
begin
  Result := Matches(PChar(S), Length(S));
end;

function TAiRegex.Matches(P: PChar; Len: Integer): Boolean;
var
  Cur, Next, Stack, Swap: TIntArray;
  CurCount, NextCount, Top, Pos, I, PC: Integer;
  Mark: TIntArray;            // the step at which an instruction was last put on a list
  Step: Integer;
  C: Char;

  function IsWord(At: Integer): Boolean;
  begin
    Result := (At >= 0) and (At < Len) and (P[At] in WordChars);
  end;

  { PC and what it leads to without a character, at Pos, onto the list of the step (the sets only) }
  procedure AddThread(var List: TIntArray; var Count: Integer; Start: Integer);
  var
    X: Integer;
    W: Boolean;
  begin
    Top := 0;
    Stack[Top] := Start;
    Inc(Top);
    while Top > 0 do
    begin
      Dec(Top);
      X := Stack[Top];
      if Mark[X] = Step then Continue;
      Mark[X] := Step;
      case FOps[X] of
        opJmp:
          begin
            Stack[Top] := FArgs[X];
            Inc(Top);
          end;
        opSplit:
          begin
            { the second pushed first: the first is followed first }
            Stack[Top] := FArgs2[X];
            Inc(Top);
            Stack[Top] := FArgs[X];
            Inc(Top);
          end;
        opBol:
          if Pos = 0 then
          begin
            Stack[Top] := X + 1;
            Inc(Top);
          end;
        opEol:
          if Pos = Len then
          begin
            Stack[Top] := X + 1;
            Inc(Top);
          end;
        opWordB, opNotWordB:
          begin
            W := IsWord(Pos - 1) <> IsWord(Pos);
            if W = (FOps[X] = opWordB) then
            begin
              Stack[Top] := X + 1;
              Inc(Top);
            end;
          end;
      else
        { opSet and opMatch wait on the list }
        List[Count] := X;
        Inc(Count);
      end;
    end;
  end;

begin
  Result := False;
  Swap := nil;
  SetLength(Cur, FCount);
  SetLength(Next, FCount);
  { each instruction is pushed at most once per step, and a split pushes two }
  SetLength(Stack, 2 * FCount + 2);
  SetLength(Mark, FCount);
  for I := 0 to FCount - 1 do Mark[I] := -1;
  CurCount := 0;
  Step := 0;
  Pos := 0;
  AddThread(Cur, CurCount, 0);
  repeat
    for I := 0 to CurCount - 1 do
      if FOps[Cur[I]] = opMatch then
      begin
        Result := True;
        Exit;
      end;
    if Pos >= Len then Exit;
    C := P[Pos];
    Inc(Step);
    Inc(Pos);
    NextCount := 0;
    for I := 0 to CurCount - 1 do
    begin
      PC := Cur[I];
      if (FOps[PC] = opSet) and (C in FSets[FArgs[PC]]) then AddThread(Next, NextCount, PC + 1);
    end;
    { a match may start at every position: a new thread from the start }
    AddThread(Next, NextCount, 0);
    Swap := Cur;
    Cur := Next;
    Next := Swap;
    CurCount := NextCount;
  until False;
end;

end.
