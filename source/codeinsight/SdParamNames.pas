{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdParamNames;

{ D6 Studio - the names of the parameters that a call's arguments are given: "Index:" and "Count:" shown before the
  1 and the 5 of Copy(S, 1, 5). An argument that says the name already gets none: Count, Self.FCount or ACount for
  the parameter Count. A call's routine is the one parameter insight finds; of overloads the one the number of
  arguments fits - none when several fit and give the arguments other names. }

{$Q-,R-,B-,H+}

interface

uses
  SysUtils, Classes, Types, SdPasLex, SdCodeInsight;

type
  { the hints of a range of a text: before Positions[K] (an argument's first character) Names[K] ('Count:') }
  TParamNameHints = record
    Positions: TIntegerDynArray;
    Names: TStringDynArray;
    Count: Integer;
  end;

{ the hints in A .. B (offsets, B excluded) of FileName's text Source - of the calls there and of those begun a little
  before it whose arguments go on into it; Toks - the text's tokens without comments, when the caller has them (a
  snapshot's; nil: they are made) }
procedure FindParamNames(CI: TCodeInsight; const FileName, Source: string; A, B: Integer; var Hints: TParamNameHints;
  Toks: TRawToks = nil);

implementation

const
  CallReach = 4096;     // how far before a range a call whose arguments reach into it may begin

{ Name in capitals without Delphi's prefix of a parameter (AOwner) or a field (FCount): an A or F before a capital }
function Bare(const Name: string): string;
begin
  Result := UpperCase(Name);
  if (Length(Name) > 1) and (Name[1] in ['A', 'F']) and (Name[2] in ['A'..'Z']) then Delete(Result, 1, 1);
end;

{ the argument of tokens K0 .. K1 (included) says the parameter's name already: a name or a member's chain
  (Self.FCount) whose last name is Name, or is Name but for Delphi's prefix A or F }
function SaysName(RT: TRawToks; K0, K1: Integer; const Name: string): Boolean;
var
  K: Integer;
begin
  Result := False;
  for K := K0 to K1 do
    if not RT.IsIdent(K) and not RT.IsSy(K, syDot) then Exit;
  Result := RT.IsIdent(K1) and (Bare(RT.Txt(K1)) = Bare(Name));
end;
{ Count parameters that Params describes take N arguments: all of them, or the first N with the others defaulted }
function TakesArgs(const H: TCIParamHint; N: Integer): Boolean;
begin
  Result := (Length(H.Names) = N) or (Length(H.Names) > N) and (Pos('=', H.Params[N]) > 0);
end;

procedure FindParamNames(CI: TCodeInsight; const FileName, Source: string; A, B: Integer; var Hints: TParamNameHints;
  Toks: TRawToks = nil);
var
  RT: TRawToks;
  K, Close, J, Depth, N, I, H, Fit, Active: Integer;
  Starts, Ends: array of Integer;
  InRange: array of Boolean;
  Any, Agree: Boolean;
  Sigs: TCIParamHintArray;

  procedure Add(Pos: Integer; const Name: string);
  begin
    if Hints.Count = Length(Hints.Positions) then
    begin
      SetLength(Hints.Positions, Hints.Count * 2 + 16);
      SetLength(Hints.Names, Length(Hints.Positions));
    end;
    Hints.Positions[Hints.Count] := Pos;
    Hints.Names[Hints.Count] := Name + ':';
    Inc(Hints.Count);
  end;

begin
  Hints.Count := 0;
  if Toks <> nil then RT := Toks else RT := TRawToks.Create(Source, False);
  try
    K := RT.FirstAt(A - CallReach);
    if K < 1 then K := 1;
    while (K < RT.N) and (RT.T[K].Start < B) do
    begin
      if not RT.IsSy(K, syLParen) or not RT.IsIdent(K - 1) then
      begin
        Inc(K);
        Continue;
      end;
      Close := RT.MatchClose(K);
      if (Close < 0) or (Close = K + 1) then
      begin
        Inc(K);
        Continue;
      end;
      { the arguments: their tokens between the commas outside brackets }
      N := 0;
      SetLength(Ends, 0);
      Depth := 0;
      J := K + 1;
      SetLength(Starts, 1);
      Starts[0] := J;
      while J < Close do
      begin
        if RT.IsSy(J, syLParen) or RT.IsSy(J, syLBracket) then Inc(Depth)
        else if RT.IsSy(J, syRParen) or RT.IsSy(J, syRBracket) then Dec(Depth)
        else if (Depth = 0) and RT.IsSy(J, syComma) then
        begin
          SetLength(Ends, N + 1);
          Ends[N] := J - 1;
          Inc(N);
          SetLength(Starts, N + 1);
          Starts[N] := J + 1;
        end;
        Inc(J);
      end;
      SetLength(Ends, N + 1);
      Ends[N] := Close - 1;
      Inc(N);
      SetLength(InRange, N);
      Any := False;
      for I := 0 to N - 1 do
      begin
        InRange[I] := (RT.T[Starts[I]].Start >= A) and (RT.T[Starts[I]].Start < B);
        if InRange[I] then Any := True;
      end;
      { the routine's parameters: the signatures that take as many arguments, agreeing on the arguments' names }
      if Any and CI.GetParamHints(FileName, Source, RT.T[K].Start + 1, Sigs, Active) then
      begin
        Fit := -1;
        Agree := True;
        for H := 0 to High(Sigs) do
          if TakesArgs(Sigs[H], N) then
          begin
            if Fit < 0 then Fit := H
            else
              for I := 0 to N - 1 do
                if InRange[I] and not SameText(Sigs[H].Names[I], Sigs[Fit].Names[I]) then Agree := False;
          end;
        if (Fit >= 0) and Agree then
          for I := 0 to N - 1 do
            if InRange[I] and (Sigs[Fit].Names[I] <> '') and not SaysName(RT, Starts[I], Ends[I], Sigs[Fit].Names[I]) then
              Add(RT.T[Starts[I]].Start, Sigs[Fit].Names[I]);
      end;
      Inc(K);
    end;
  finally
    if Toks = nil then RT.Free;
  end;
end;

end.