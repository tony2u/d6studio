{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdLineValues;

{ D6 Studio - the expressions whose values the code editor shows at the ends of the lines while the program is
  stopped: on each line of a range the variables, parameters, fields and properties it names, and the chains of
  members, elements and dereferences read from them - List.Count, Rec.X, A[I], P^.Next. Not a routine (a chain ends
  before a method, a call's name is none), not a type, a constant, an enumeration's value or a unit: what code
  insight resolves a name to decides. Whether a value can be read without running code of the program is the
  debugger's to say. }

{$Q-,R-,B-,H+}

interface

uses
  SysUtils, Classes, Types, SdPasLex, SdCodeInsight;

const
  MaxLineValueNames = 6;          // the expressions of one line, at most

type
  { the expressions of a range, in the text's order: Exprs[K] on line Lines[K] (0-based), each once on its line }
  TLineValueNames = record
    Lines: TIntegerDynArray;
    Exprs: TStringDynArray;
    Count: Integer;
  end;

{ the expressions of A .. B (offsets, B excluded) of FileName's text Source }
procedure FindLineValueNames(CI: TCodeInsight; const FileName, Source: string; A, B: Integer;
  var Names: TLineValueNames);

implementation

const
  { what a chain may start with, and what its members may be: names whose value lies in memory; a member code
    insight does not know is left to the debugger }
  ValueKinds = [ckVar, ckLocalVar, ckParam, ckField, ckProperty];
  MemberKinds = ValueKinds + [ckUnknown];

type
  { a chain of tokens First .. Last; Segs: the tokens of its names, the first one First }
  TChain = record
    First, Last: Integer;
    Segs: array of Integer;
  end;

{ the tokens I0 .. I1 are an index read without calls: names, numbers, strings, dots, commas, + - * }
function SimpleIndex(RT: TRawToks; I0, I1: Integer): Boolean;
var
  I: Integer;
begin
  Result := I0 <= I1;
  for I := I0 to I1 do
    if not (RT.T[I].Kind in [tkIdent, tkNumber, tkString]) and not RT.IsSy(I, syDot) and
      not RT.IsSy(I, syComma) and not RT.IsSy(I, syPlus) and not RT.IsSy(I, syMinus) and
      not RT.IsSy(I, syStar) then
    begin
      Result := False;
      Exit;
    end;
end;

{ the chain that begins with the name at token K: its members, elements and dereferences; a call's name (a name
  before '(') is not part of it }
function ChainAt(RT: TRawToks; K: Integer; var C: TChain): Boolean;
var
  J, N, Close: Integer;
begin
  C.First := K;
  J := K;
  SetLength(C.Segs, 1);
  C.Segs[0] := K;
  while True do
  begin
    N := J + 1;
    if RT.IsSy(N, syDot) and RT.IsIdent(N + 1) then
    begin
      J := N + 1;
      SetLength(C.Segs, Length(C.Segs) + 1);
      C.Segs[High(C.Segs)] := J;
    end
    else if RT.IsSy(N, syCaret) then
      J := N
    else if RT.IsSy(N, syLBracket) then
    begin
      Close := RT.MatchClose(N);
      if (Close < 0) or not SimpleIndex(RT, N + 1, Close - 1) then Break;
      J := Close;
    end
    else
      Break;
  end;
  C.Last := J;
  { a call: the chain ends before its name }
  if RT.IsSy(J + 1, syLParen) then
  begin
    if Length(C.Segs) < 2 then
    begin
      Result := False;
      Exit;
    end;
    C.Last := C.Segs[High(C.Segs)] - 2;
    SetLength(C.Segs, Length(C.Segs) - 1);
  end;
  Result := True;
end;

function ChainText(RT: TRawToks; I0, I1: Integer): string;
var
  I: Integer;
begin
  Result := '';
  for I := I0 to I1 do Result := Result + RT.Txt(I);
end;

procedure FindLineValueNames(CI: TCodeInsight; const FileName, Source: string; A, B: Integer;
  var Names: TLineValueNames);
var
  RT: TRawToks;
  Chains: array of TChain;
  Ends, Order: array of Integer;
  Kinds, SegKinds: array of TCIKind;
  K, N, I, J, S, E, Line, LineFirst, Last, V, W: Integer;
  T: string;

  function Seen(const T: string): Boolean;
  var
    J: Integer;
  begin
    Result := False;
    for J := Names.Count - 1 downto LineFirst do
      if SameText(Names.Exprs[J], T) then
      begin
        Result := True;
        Exit;
      end;
  end;

  procedure Add(Line: Integer; const T: string);
  begin
    if Names.Count = Length(Names.Lines) then
    begin
      SetLength(Names.Lines, Names.Count * 2 + 16);
      SetLength(Names.Exprs, Length(Names.Lines));
    end;
    Names.Lines[Names.Count] := Line;
    Names.Exprs[Names.Count] := T;
    Inc(Names.Count);
  end;

begin
  Names.Count := 0;
  if (CI = nil) or (A >= B) then Exit;
  RT := TRawToks.Create(Source, False);
  try
    { the chains: a name that is no member of one before it }
    N := 0;
    K := RT.FirstAt(A);
    while (K < RT.N) and (RT.T[K].Kind <> tkEOF) and (RT.T[K].Start < B) do
    begin
      if RT.IsIdent(K) and not RT.IsSy(K - 1, syDot) then
      begin
        if N = Length(Chains) then SetLength(Chains, N * 2 + 16);
        if ChainAt(RT, K, Chains[N]) then Inc(N);
      end;
      Inc(K);
    end;
    if N = 0 then Exit;
    { the kinds of their names, in one pass of code insight over them in the text's order (a name inside a chain's
      brackets ends before the chain's next member) }
    I := 0;
    for K := 0 to N - 1 do Inc(I, Length(Chains[K].Segs));
    SetLength(Order, I);
    SetLength(Ends, I);
    SetLength(Kinds, I);
    SetLength(SegKinds, I);
    I := 0;
    for K := 0 to N - 1 do
      for S := 0 to High(Chains[K].Segs) do
      begin
        V := RT.T[Chains[K].Segs[S]].Start + RT.T[Chains[K].Segs[S]].Len;
        J := I;
        while (J > 0) and (Ends[J - 1] > V) do
        begin
          Ends[J] := Ends[J - 1];
          Order[J] := Order[J - 1];
          Dec(J);
        end;
        Ends[J] := V;
        Order[J] := I;
        Inc(I);
      end;
    if not CI.NameKinds(FileName, Source, Ends, Kinds) then Exit;
    for W := 0 to High(Order) do SegKinds[Order[W]] := Kinds[W];
    { each chain up to its first member that is no value; once a line }
    I := 0;
    Line := -1;
    LineFirst := 0;
    for K := 0 to N - 1 do
    begin
      E := I;
      Inc(I, Length(Chains[K].Segs));
      if not (SegKinds[E] in ValueKinds) then Continue;
      Last := Chains[K].Last;
      for S := 1 to High(Chains[K].Segs) do
        if not (SegKinds[E + S] in MemberKinds) then
        begin
          Last := Chains[K].Segs[S] - 2;
          Break;
        end;
      { Self alone says nothing }
      if (Last = Chains[K].First) and RT.IsId(Chains[K].First, 'Self') then Continue;
      if RT.T[Chains[K].First].Line - 1 <> Line then
      begin
        Line := RT.T[Chains[K].First].Line - 1;
        LineFirst := Names.Count;
      end;
      if Names.Count - LineFirst >= MaxLineValueNames then Continue;
      T := ChainText(RT, Chains[K].First, Last);
      if not Seen(T) then Add(Line, T);
    end;
  finally
    RT.Free;
  end;
end;

end.