{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit SdHash;

{ D6 Studio - strings as numbers: a string's hash (TextHash) and a table that gives equal strings equal
  numbers, in the order they first came (TInterner). The comparison of texts numbers its lines and words
  with it, the history names a file's folder by the hash of its name, the units' graph tells a changed
  text by it, the profiler numbers its routines, places, stacks and addresses.

  Also the sort of a table by its own order and exchange (QuickSort), which every sort of the debugger and the
  code insight goes through, and numbers and texts as the fields of a CSV file (DotNumber, CsvField: the
  metrics' and the Diagnostic Tools' exports): they depend on none of D6 Studio's units either. }

interface

type
  { the order of the items I and J of a table (< 0, 0, > 0) and their exchange: QuickSort }
  TSortCompare = function(I, J: Integer): Integer of object;
  TSortSwap = procedure(I, J: Integer) of object;

  TInterner = class
  private
    FKeys: array of string;
    FCount: Integer;
    FTable: array of Integer;     // a slot holds a key's number + 1; 0 an empty slot
    FMask: Integer;
    procedure Grow;
  public
    constructor Create(Capacity: Integer);
    { S's number: the one it got before, else the next one (Count before the call) }
    function Id(const S: string): Integer;
    { S's number, -1 when it has none }
    function Find(const S: string): Integer;
    property Count: Integer read FCount;
  end;

{ a string as a number (FNV-1a) }
function TextHash(const S: string): Cardinal;

{ Sorts the items L..R of a table: Compare tells the order of two, Swap exchanges them (a quicksort:
  items that compare equal keep no particular order). }
procedure QuickSort(L, R: Integer; Compare: TSortCompare; Swap: TSortSwap);

{ a number with a dot for its decimals, whatever the locale }
function DotNumber(V: Double; Decimals: Integer): string;
{ S as a field of a CSV line: in quotes, its quotes doubled, when it holds a comma, a quote or a line break }
function CsvField(const S: string): string;

implementation

uses
  SysUtils;

function DotNumber(V: Double; Decimals: Integer): string;
var
  I: Integer;
begin
  Result := FloatToStrF(V, ffFixed, 15, Decimals);
  for I := 1 to Length(Result) do
    if (Result[I] = ',') or (Result[I] = DecimalSeparator) then Result[I] := '.';
end;

function CsvField(const S: string): string;
begin
  if (Pos(',', S) > 0) or (Pos('"', S) > 0) or (Pos(#13, S) > 0) or (Pos(#10, S) > 0) then
    Result := '"' + StringReplace(S, '"', '""', [rfReplaceAll]) + '"'
  else
    Result := S;
end;

{ The pivot is an item (P), followed as the exchanges move it: the comparisons and exchanges are
  those of a quicksort that keeps the pivot's value. }
procedure QuickSort(L, R: Integer; Compare: TSortCompare; Swap: TSortSwap);
var
  I, J, P: Integer;
begin
  if L >= R then Exit;
  repeat
    I := L;
    J := R;
    P := (L + R) shr 1;
    repeat
      while Compare(I, P) < 0 do Inc(I);
      while Compare(J, P) > 0 do Dec(J);
      if I <= J then
      begin
        if I <> J then
        begin
          Swap(I, J);
          if P = I then P := J else if P = J then P := I;
        end;
        Inc(I);
        Dec(J);
      end;
    until I > J;
    if L < J then QuickSort(L, J, Compare, Swap);
    L := I;
  until I >= R;
end;

function TextHash(const S: string): Cardinal;
var
  I: Integer;
begin
  Result := 2166136261;
  for I := 1 to Length(S) do
    Result := (Result xor Ord(S[I])) * 16777619;
end;

constructor TInterner.Create(Capacity: Integer);
var
  Size: Integer;
begin
  inherited Create;
  Size := 64;
  while Size < Capacity * 2 do Size := Size * 2;
  SetLength(FTable, Size);
  FMask := Size - 1;
  SetLength(FKeys, Capacity + 16);
end;

procedure TInterner.Grow;
var
  I, Slot: Integer;
begin
  SetLength(FTable, 0);
  SetLength(FTable, (FMask + 1) * 2);
  FMask := (FMask + 1) * 2 - 1;
  for I := 0 to FCount - 1 do
  begin
    Slot := Integer(TextHash(FKeys[I]) and Cardinal(FMask));
    while FTable[Slot] <> 0 do Slot := (Slot + 1) and FMask;
    FTable[Slot] := I + 1;
  end;
end;

function TInterner.Find(const S: string): Integer;
var
  Slot: Integer;
begin
  Slot := Integer(TextHash(S) and Cardinal(FMask));
  while FTable[Slot] <> 0 do
  begin
    if FKeys[FTable[Slot] - 1] = S then
    begin
      Result := FTable[Slot] - 1;
      Exit;
    end;
    Slot := (Slot + 1) and FMask;
  end;
  Result := -1;
end;

function TInterner.Id(const S: string): Integer;
var
  Slot: Integer;
begin
  Slot := Integer(TextHash(S) and Cardinal(FMask));
  while FTable[Slot] <> 0 do
  begin
    if FKeys[FTable[Slot] - 1] = S then
    begin
      Result := FTable[Slot] - 1;
      Exit;
    end;
    Slot := (Slot + 1) and FMask;
  end;
  if FCount = Length(FKeys) then SetLength(FKeys, FCount * 2 + 16);
  FKeys[FCount] := S;
  FTable[Slot] := FCount + 1;
  Result := FCount;
  Inc(FCount);
  if FCount * 2 > FMask then Grow;
end;

end.
