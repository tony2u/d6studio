{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdDbgPatch;

{$Q-,R-}   { addresses are added and subtracted modulo 2^32 }

{ Edit and Continue: the routines a shadow build changed, written into the program the debugger holds.

  The program was built with room for them - an empty executable section inside its image, PatchRoomName: Windows'
  exception dispatcher refuses handlers outside any image - and with its detailed map kept (MapSideFile). The shadow
  build is the project compiled again from its sources as they are now, with TD32 information and a detailed map.

  A routine of the shadow build whose code names other things than the program's code does has changed: each
  relocated address in it and each relative branch out of it is compared by what it names - a symbol by its name and
  occurrence (overloads share a name), an import by its DLL and name, a unit's segment -, the other bytes as they are.
  A changed routine's code is copied into the room with what lies around it (its literals, its nested routines),
  every address in it translated to the running program's, and its entry in the program's code becomes a JMP to the
  copy: every later call - direct, virtual, through a method pointer - takes the new code, a call that runs goes on in
  the old. Routines the program lacks come along with the code that calls them, imports it lacks get a slot and a
  stub in the room. What cannot be applied - a unit's global variables, the units, a class's layout or virtual
  methods, a routine's parameters, an initialization or finalization - is refused, and then nothing is written. }

interface

uses
  Windows, SysUtils, Classes, Contnrs, SdCompat, SdDbgTD32, SdDbgDisasm;

const
  { the room for Edit and Continue a program is built with (TSdProject.EncRoom): its section and size }
  PatchRoomName = '.d6enc';
  PatchRoomSize = 1024 * 1024;

type
  TPatchSym = record
    Name: string;
    Rva: Cardinal;
    Len: Cardinal;            // a unit's segment of the detailed map ('M=Unit C=CLASS'); 0: a symbol
    Occ: Integer;             // the symbols of its name before it
    Proc: Integer;            // its TD32 routine; -1: a symbol of the map
  end;

  { a program's file as the patcher reads it: sections, relocations, imports, the detailed map's segments and
    publics, the TD32 routines }
  TPatchImage = class
  private
    FNames: TStringList;      // name#1occurrence -> index of Syms, sorted
    procedure LoadMap(const Map: string);
    procedure IndexSyms;
    procedure QualifyProcs;
  public
    FileName, Bytes: string;
    Base: Cardinal;
    SecName: array of string;
    SecVA, SecVSize, SecRaw, SecRawSize: array of Cardinal;
    Syms: array of TPatchSym;
    Relocs: array of Cardinal;
    ImpSlot: array of Cardinal;    // the import address table's slots ...
    ImpKey: array of string;       // ... 'dll!name' of each (dll in lower case)
    TD: TTD32Info;
    RoomRva, RoomSize: Cardinal;   // the room for Edit and Continue (RoomSize 0: none)
    constructor Create;
    destructor Destroy; override;
    { Exe with its TD32 information (in the file or kept apart) and its detailed map Map; False: Error says why }
    function Load(const Exe, Map: string; out Error: string): Boolean;
    function SecOf(Rva: Cardinal): Integer;
    function RawOf(Rva: Cardinal): Integer;          // EPatchError when Rva has no bytes in the file
    function HasBytes(Rva, Size: Cardinal): Boolean;
    function Dword(Rva: Cardinal): Cardinal;
    function ByteAt(Rva: Cardinal): Byte;
    function IsReloc(Rva: Cardinal): Boolean;
    function IsCode(Rva: Cardinal): Boolean;
    function SymAt(Rva: Cardinal): Integer;          // the last symbol at or before Rva in its section, -1 none
    function NextSym(I: Integer): Integer;           // the first symbol after I's address
    function FindOcc(const Name: string; Occ: Integer): Integer;
    function SymKey(I: Integer): string;
    function ImportOfSlot(Rva: Cardinal): Integer;
    function SlotOfKey(const Key: string): Cardinal;
    function ThunkImport(Rva: Cardinal): Integer;   // a linker's stub "jmp [slot]" at Rva: its import, -1 none
    function FindThunk(Slot: Cardinal): Cardinal;   // the stub that jumps through Slot, 0 none
    function Describe(Rva: Cardinal): string;
    { the range copied for the routine of symbol I: from the end of the routine before it (its nested routines and
      literals) to the next symbol, Entry its entry }
    procedure ChunkOf(I: Integer; out Start, Entry, Stop: Cardinal);
    { what Rva names, for comparing two builds: an address of Lo..Hi by its offset there, an import, else the symbol at
      or before it and its offset (Before) and the symbol after it and its distance (After) }
    procedure NameOf(Rva, Lo, Hi: Cardinal; out Before, After: string);
    { a routine's parameters and result as TD32 gives them }
    function Signature(Proc: Integer): string;
  end;

  { a relative branch out of a routine's code: its 32-bit operand's RVA and its target's }
  TPatchBranch = record
    Operand, Target: Cardinal;
  end;
  TPatchBranches = array of TPatchBranch;

  { a routine copied into the room }
  TPatchCopy = record
    Name: string;
    Occ: Integer;
    Addr, Size: Cardinal;     // the copy in the program
    Entry: Cardinal;          // the routine's entry there
    OldEntry: Cardinal;       // the program's entry that jumps to it (0: brought along)
    NewStart: Cardinal;       // the copy's start in its shadow build
    Build: Integer;           // its shadow build: TPatchTable.Images[Build]
  end;

  { what a module of a session's program - the program, a package or DLL of its project group - has had applied: the
    debugger keeps it until the program ends }
  TPatchTable = class
  public
    ModuleBase: Cardinal;     // where the module is loaded
    Old: TPatchImage;         // the running build (nil until the first Apply)
    Images: TObjectList;      // the shadow builds applied, the last one the code the program has now
    Copies: array of TPatchCopy;
    Known: TStringList;       // in the room: name|occurrence=entry of a routine brought along, slot:key=, stub:key=
    Jumps: array of Cardinal; // the program's entries that jump to copies ...
    JumpCode: array of string; // ... the five bytes each had before
    Replaced: array of record // the code of the routines changed since: no call reaches it (a call that ran then goes on
      Lo, Hi: Cardinal;       // in it)
    end;
    RoomStart, RoomNext, RoomEnd: Cardinal;
    constructor Create;
    destructor Destroy; override;
    procedure Clear;
    { the build the program's code is now: the last shadow build applied, else the running one }
    function Ref: TPatchImage;
    { Addr is one of the five bytes of a JMP written over a routine's entry: no int 3 there }
    function InJump(Addr: Cardinal): Boolean;
    { Addr is a routine's entry with a JMP over it: a call goes on to the routine's newest code }
    function IsJump(Addr: Cardinal): Boolean;
    { Addr lies in the code of a routine changed since - its code in the running build or an earlier copy -, which no
      call reaches any more: a breakpoint goes to its newest code }
    function IsReplaced(Addr: Cardinal): Boolean;
    { the copy that holds Addr, -1 none }
    function CopyAt(Addr: Cardinal): Integer;
    { Size bytes of the program's code at Addr as its build made them: Code as the program has it now (the caller
      read it), the JMPs written over entries given their bytes back }
    procedure CodeAsBuilt(Addr: Cardinal; var Code: array of Byte);
    { where a call of the routine whose code begins at Entry goes now: its newest code (the jump over Entry leads there
      itself; an earlier copy's routine to its newest copy) }
    function NewestEntry(Entry: Cardinal): Cardinal;
  end;

  { the patch tables of a session's modules, the queries over all of them }
  TPatchTables = class
  private
    FList: TObjectList;
    function GetTable(Index: Integer): TPatchTable;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Clear;
    function Count: Integer;
    property Tables[Index: Integer]: TPatchTable read GetTable; default;
    { the table of the module loaded at Base (Make: a new one when it has none; nil otherwise) }
    function ForModule(Base: Cardinal; Make: Boolean): TPatchTable;
    { the module at Base unloaded: its table gone (loaded again, it is the file's code) }
    procedure DropModule(Base: Cardinal);
    { TPatchTable's, over every module }
    function InJump(Addr: Cardinal): Boolean;
    function IsJump(Addr: Cardinal): Boolean;
    function IsReplaced(Addr: Cardinal): Boolean;
    procedure CodeAsBuilt(Addr: Cardinal; var Code: array of Byte);
    function NewestEntry(Entry: Cardinal): Cardinal;
  end;
  { the beginning of a routine with a stack frame (push ebp; mov ebp, esp), as Delphi 6 writes it: where the registers
    it keeps and its register parameters lie, relative to EBP }
  TPatchPrologue = record
    Size: Integer;                // its bytes from the entry; 0: no stack frame
    Saved: array of record        // EBX, ESI, EDI pushed (Reg 3, 6, 7)
      Reg, Ofs: Integer;
    end;
    Params: array of record       // EAX, EDX, ECX stored into the frame (Reg 0, 2, 1)
      Reg, Ofs: Integer;
    end;
  end;

  TPatchThread = record
    Id, Eip, Esp: Cardinal;
  end;
  TPatchThreads = array of TPatchThread;

  { what the patcher asks of the debugger that holds the program, all its threads stopped }
  TPatchProcess = class
  public
    { where the program's image is loaded }
    function ImageBase: Cardinal; virtual; abstract;
    { the program's memory as it is, without the debugger's int 3s }
    function ReadMem(Addr: Cardinal; var Buf; Size: Integer): Boolean; virtual; abstract;
    { code written - the page made writable for it and put back - and the processor told }
    function WriteCode(Addr: Cardinal; const Buf; Size: Integer): Boolean; virtual; abstract;
    { the 5 bytes of a JMP written over a routine's entry: a breakpoint at the entry stays, one in the four bytes
      after it goes }
    function WriteJump(Addr: Cardinal; const Jmp; Size: Integer): Boolean; virtual; abstract;
    { the address of the export Name ('#n': an ordinal) of the module Dll the program has loaded; 0 none }
    function ExportAddr(const Dll, Name: string): Cardinal; virtual; abstract;
    function Threads: TPatchThreads; virtual; abstract;
  end;

  { what an Apply did: the changed routines applied, what came along, why nothing was written, the routines running
    on a thread's stack (that call goes on in the old code) }
  TPatchReport = class
  public
    Applied, Brought, Refused, Notes: TStringList;
    constructor Create;
    destructor Destroy; override;
    procedure Clear;
  end;

  EPatchError = class(Exception);

var
  { the detailed map kept for a program built with room for Edit and Continue ('' none): the IDE's DebugMapFile }
  MapSideFile: function(const ExeName: string): string = nil;

{ the code of the chunk Lo..Hi of Img whose routine begins at Entry, followed from its entry: the relative branches out of
  it (Out), what cannot be taken out of it (Problems) }
procedure FollowCode(Img: TPatchImage; Lo, Entry, Hi: Cardinal; var Out: TPatchBranches; Problems: TStrings);

{ the prologue of the code Code (from a routine's entry): False when it has no stack frame }
function ReadPrologue(const Code: array of Byte; out P: TPatchPrologue): Boolean;

{ the routines of the shadow build NewExe (its detailed map NewMap) that differ from the code the program has now,
  written into the program OldExe that Process holds, Table what it has had applied; Report what was applied, or why
  nothing was (False) }
function ApplyPatch(Table: TPatchTable; Process: TPatchProcess; const OldExe, NewExe, NewMap: string;
  Report: TPatchReport): Boolean;

implementation

const
  VmtSelfPtr = -76;           // Delphi 6's VMT: the offset of its pointer to itself ...
  VmtInstanceSize = -40;      // ... and of the instance size

function U32(const S: string; Ofs: Integer): Cardinal;
begin
  Move(S[Ofs + 1], Result, 4);
end;

function U16(const S: string; Ofs: Integer): Word;
begin
  Move(S[Ofs + 1], Result, 2);
end;

{ an address the table keeps as eight hexadecimal digits }
function HexAddr(const S: string): Cardinal;
begin
  Result := Cardinal(StrToInt64('$' + S));
end;

{ ---------------------------------------------------------------- TPatchImage }

constructor TPatchImage.Create;
begin
  inherited Create;
  FNames := TStringList.Create;
  FNames.CaseSensitive := True;
end;

destructor TPatchImage.Destroy;
begin
  FNames.Free;
  TD.Free;
  inherited Destroy;
end;

{ the symbols by address; at one address a segment before a symbol, then by name - the same order in two builds }
procedure SortSyms(var A: array of TPatchSym; L, R: Integer);

  function Less(const X, Y: TPatchSym): Boolean;
  begin
    if X.Rva <> Y.Rva then Result := X.Rva < Y.Rva
    else if (X.Len <> 0) <> (Y.Len <> 0) then Result := X.Len <> 0
    else Result := CompareStr(X.Name, Y.Name) < 0;
  end;

var
  I, J: Integer;
  P, T: TPatchSym;
begin
  repeat
    I := L; J := R; P := A[(L + R) shr 1];
    repeat
      while Less(A[I], P) do Inc(I);
      while Less(P, A[J]) do Dec(J);
      if I <= J then
      begin
        T := A[I]; A[I] := A[J]; A[J] := T;
        Inc(I); Dec(J);
      end;
    until I > J;
    if L < J then SortSyms(A, L, J);
    L := I;
  until I >= R;
end;

procedure SortCards(var A: array of Cardinal; L, R: Integer);
var
  I, J: Integer;
  P, T: Cardinal;
begin
  repeat
    I := L; J := R; P := A[(L + R) shr 1];
    repeat
      while A[I] < P do Inc(I);
      while A[J] > P do Dec(J);
      if I <= J then
      begin
        T := A[I]; A[I] := A[J]; A[J] := T;
        Inc(I); Dec(J);
      end;
    until I > J;
    if L < J then SortCards(A, L, J);
    L := I;
  until I >= R;
end;

type
  TMapSeg = record
    No: Integer;
    Start, Len: Cardinal;
    PeName: string;
  end;

procedure TPatchImage.LoadMap(const Map: string);
var
  L: TStringList;
  I, K, N, SegNo, Cnt: Integer;
  S, PeN: string;
  InPub: Boolean;
  Off: Cardinal;
  Segs: array of TMapSeg;

  function SegBase(No: Integer): Cardinal;
  var
    J, Q: Integer;
  begin
    Result := 0;
    for J := 0 to High(Segs) do
      if Segs[J].No = No then
      begin
        for Q := 0 to High(SecName) do
          if SecName[Q] = Segs[J].PeName then
          begin
            Result := SecVA[Q] - Segs[J].Start;
            Exit;
          end;
        Exit;
      end;
  end;

  procedure Add(const Name: string; Rva, Len: Cardinal);
  begin
    if Cnt >= Length(Syms) then SetLength(Syms, Cnt * 2 + 1024);
    Syms[Cnt].Name := Name;
    Syms[Cnt].Rva := Rva;
    Syms[Cnt].Len := Len;
    Syms[Cnt].Proc := -1;
    Inc(Cnt);
  end;

begin
  Cnt := Length(Syms);
  L := TStringList.Create;
  try
    L.LoadFromFile(Map);
    InPub := False;
    for I := 0 to L.Count - 1 do
    begin
      S := L[I];
      if Pos('Publics by Value', S) > 0 then
      begin
        InPub := True;
        Continue;
      end;
      if InPub and (Pos('Line numbers', S) > 0) then Break;
      if (Length(S) < 15) or (S[1] <> ' ') or (S[6] <> ':') then Continue;
      SegNo := StrToIntDef('$' + Copy(S, 2, 4), -1);
      Off := StrToIntDef('$' + Copy(S, 7, 8), 0);
      if not InPub and (Pos(' C=', S) > 0) and (Pos(' M=', S) > 0) then
      begin
        { " 0001:00008BF8 00000158 C=CODE     S=.text    G=(none)   M=SysInit  ACBP=A9" }
        PeN := Copy(S, Pos(' C=', S) + 3, MaxInt);
        PeN := Copy(PeN, 1, Pos(' ', PeN) - 1);
        S := Copy(S, Pos(' M=', S) + 3, MaxInt);
        Add('M=' + Trim(Copy(S, 1, Pos(' ACBP', S) - 1)) + ' C=' + PeN, SegBase(SegNo) + Off,
          StrToIntDef('$' + Copy(L[I], 16, 8), 0));
        Continue;
      end;
      if not InPub then
      begin
        { " 0001:00000000 000ED084H .text                   CODE" - the first table only }
        if (Length(S) > 25) and (S[24] = 'H') and (Length(Segs) < 16) and (Pos('C=', S) = 0) then
        begin
          PeN := Trim(Copy(S, 25, 24));
          if PeN = '.text' then PeN := 'CODE'
          else if PeN = '.data' then PeN := 'DATA'
          else if PeN = '.bss' then PeN := 'BSS';
          SetLength(Segs, Length(Segs) + 1);
          Segs[High(Segs)].No := SegNo;
          Segs[High(Segs)].Start := Off;
          Segs[High(Segs)].Len := StrToIntDef('$' + Copy(S, 16, 8), 0);
          Segs[High(Segs)].PeName := PeN;
        end;
        Continue;
      end;
      for K := 0 to High(Segs) do
        if (Segs[K].No = SegNo) and (Off >= Segs[K].Start) and (Off < Segs[K].Start + Segs[K].Len) then
          for N := 0 to High(SecName) do
            if SecName[N] = Segs[K].PeName then
              Add(Trim(Copy(S, 15, MaxInt)), SegBase(Segs[K].No) + Off, 0);
    end;
  finally
    L.Free;
  end;
  SetLength(Syms, Cnt);
end;

{ a routine TD32 names without its unit (its module unknown) gets the unit of the map's code segment that holds it }
procedure TPatchImage.QualifyProcs;
var
  I, S: Integer;
  M: Integer;
  U: string;
begin
  for I := 0 to High(Syms) do
  begin
    if Syms[I].Proc < 0 then Continue;
    M := TD.Procs[Syms[I].Proc].Module;
    if (M >= 0) and (M < TD.ModuleCount) and (TD.Modules[M].Name <> '') then Continue;
    for S := 0 to High(Syms) do
      if (Syms[S].Len <> 0) and (Pos(' C=CODE', Syms[S].Name) > 0) and (Syms[I].Rva >= Syms[S].Rva) and
         (Syms[I].Rva < Syms[S].Rva + Syms[S].Len) then
      begin
        U := Copy(Syms[S].Name, 3, Pos(' C=', Syms[S].Name) - 3);
        Syms[I].Name := U + '.' + Syms[I].Name;
        Break;
      end;
  end;
end;

procedure TPatchImage.IndexSyms;
var
  I, K: Integer;
  Counts: TStringList;
begin
  if Length(Syms) > 1 then SortSyms(Syms, 0, High(Syms));
  { a map's public at the address of a TD32 routine is that routine: its TD32 name alone (the unit's, the one the
    patcher names it by) }
  K := 0;
  for I := 0 to High(Syms) do
  begin
    if (Syms[I].Proc < 0) and (Syms[I].Len = 0) and
       (((I > 0) and (Syms[I - 1].Rva = Syms[I].Rva) and (Syms[I - 1].Proc >= 0)) or
        ((I < High(Syms)) and (Syms[I + 1].Rva = Syms[I].Rva) and (Syms[I + 1].Proc >= 0))) then
      Continue;
    Syms[K] := Syms[I];
    Inc(K);
  end;
  SetLength(Syms, K);
  FNames.Clear;
  Counts := TStringList.Create;
  try
    Counts.CaseSensitive := True;
    Counts.Sorted := True;
    for I := 0 to High(Syms) do
    begin
      if Counts.Find(Syms[I].Name, K) then
      begin
        Syms[I].Occ := Integer(Counts.Objects[K]);
        Counts.Objects[K] := TObject(Syms[I].Occ + 1);
      end
      else
      begin
        Syms[I].Occ := 0;
        Counts.AddObject(Syms[I].Name, TObject(1));
      end;
      FNames.AddObject(SymKey(I), TObject(I));
    end;
  finally
    Counts.Free;
  end;
  FNames.Sorted := True;
end;

function TPatchImage.Load(const Exe, Map: string; out Error: string): Boolean;
var
  F: TFileStream;
  Pe, Opt, N, I, Sec, K, Cnt: Integer;
  RelRva, RelSize, P, BlockVA, BlockSize, E, ImpRva, Ft, Th: Cardinal;
  Dll, Nm: string;
begin
  Result := False;
  FileName := Exe;
  try
    F := TFileStream.Create(Exe, fmOpenRead or fmShareDenyNone);
    try
      SetLength(Bytes, F.Size);
      if F.Size > 0 then F.ReadBuffer(Bytes[1], F.Size);
    finally
      F.Free;
    end;
    if (Length(Bytes) < $100) or (Copy(Bytes, U32(Bytes, $3C) + 1, 4) <> 'PE'#0#0) then
    begin
      Error := ExtractFileName(Exe) + ' is not a program';
      Exit;
    end;
    Pe := U32(Bytes, $3C);
    N := U16(Bytes, Pe + 6);
    Opt := Pe + 24;
    if U16(Bytes, Opt) <> $10B then
    begin
      Error := ExtractFileName(Exe) + ' is not a 32-bit program';
      Exit;
    end;
    Base := U32(Bytes, Opt + 28);
    SetLength(SecName, N); SetLength(SecVA, N); SetLength(SecVSize, N); SetLength(SecRaw, N);
    SetLength(SecRawSize, N);
    Sec := Opt + U16(Bytes, Pe + 20);
    RoomRva := 0;
    RoomSize := 0;
    for I := 0 to N - 1 do
    begin
      SecName[I] := PChar(Copy(Bytes, Sec + I * 40 + 1, 8));
      SecVSize[I] := U32(Bytes, Sec + I * 40 + 8);
      SecVA[I] := U32(Bytes, Sec + I * 40 + 12);
      SecRawSize[I] := U32(Bytes, Sec + I * 40 + 16);
      SecRaw[I] := U32(Bytes, Sec + I * 40 + 20);
      if SecName[I] = PatchRoomName then
      begin
        RoomRva := SecVA[I];
        RoomSize := SecVSize[I];
      end;
    end;
    { relocations: IMAGE_REL_BASED_HIGHLOW only }
    RelRva := U32(Bytes, Opt + 96 + 5 * 8);
    RelSize := U32(Bytes, Opt + 96 + 5 * 8 + 4);
    Cnt := 0;
    SetLength(Relocs, RelSize div 2);
    if RelRva <> 0 then
    begin
      P := RawOf(RelRva);
      while P + 8 <= Cardinal(RawOf(RelRva)) + RelSize do
      begin
        BlockVA := U32(Bytes, P);
        BlockSize := U32(Bytes, P + 4);
        if BlockSize < 8 then Break;
        for K := 0 to (BlockSize - 8) div 2 - 1 do
        begin
          E := U16(Bytes, P + 8 + Cardinal(K) * 2);
          if E shr 12 = 3 then
          begin
            Relocs[Cnt] := BlockVA + (E and $FFF);
            Inc(Cnt);
          end;
        end;
        Inc(P, BlockSize);
      end;
    end;
    SetLength(Relocs, Cnt);
    if Cnt > 1 then SortCards(Relocs, 0, Cnt - 1);
    { imports: each slot of the import address table with its DLL and name }
    ImpRva := U32(Bytes, Opt + 96 + 1 * 8);
    Cnt := 0;
    if ImpRva <> 0 then
    begin
      P := RawOf(ImpRva);
      while U32(Bytes, P + 12) <> 0 do
      begin
        Dll := LowerCase(PChar(@Bytes[RawOf(U32(Bytes, P + 12)) + 1]));
        Ft := U32(Bytes, P + 16);
        Th := U32(Bytes, P);
        if Th = 0 then Th := Ft;
        K := 0;
        while U32(Bytes, RawOf(Th) + K * 4) <> 0 do
        begin
          E := U32(Bytes, RawOf(Th) + K * 4);
          if E and $80000000 <> 0 then Nm := '#' + IntToStr(E and $FFFF)
          else Nm := PChar(@Bytes[RawOf(E + 2) + 1]);
          SetLength(ImpSlot, Cnt + 1);
          SetLength(ImpKey, Cnt + 1);
          ImpSlot[Cnt] := Ft + Cardinal(K) * 4;
          ImpKey[Cnt] := Dll + '!' + Nm;
          Inc(Cnt);
          Inc(K);
        end;
        Inc(P, 20);
      end;
    end;
    { the routines of the program's own units: TD32 alone has them (the map lists none) }
    TD := TTD32Info.Create;
    if not TD.LoadWithSide(Exe) or (TD.ProcCount = 0) then
    begin
      Error := ExtractFileName(Exe) + ' has no TD32 debug information';
      Exit;
    end;
    SetLength(Syms, TD.ProcCount);
    for K := 0 to TD.ProcCount - 1 do
    begin
      Syms[K].Name := TD.ProcName(K);
      Syms[K].Rva := TD.Procs[K].Start;
      Syms[K].Len := 0;
      Syms[K].Proc := K;
    end;
    if (Map = '') or not FileExists(Map) then
    begin
      Error := ExtractFileName(Exe) + ' has no detailed map';
      Exit;
    end;
    LoadMap(Map);
    QualifyProcs;
    IndexSyms;
    Result := True;
  except
    on E: Exception do Error := ExtractFileName(Exe) + ': ' + E.Message;
  end;
end;

function TPatchImage.SecOf(Rva: Cardinal): Integer;
begin
  for Result := 0 to High(SecVA) do
    if (Rva >= SecVA[Result]) and (Rva < SecVA[Result] + SecVSize[Result]) then Exit;
  Result := -1;
end;

function TPatchImage.RawOf(Rva: Cardinal): Integer;
var
  S: Integer;
begin
  S := SecOf(Rva);
  if (S < 0) or (Rva - SecVA[S] >= SecRawSize[S]) then
    raise EPatchError.CreateFmt('%s: RVA %.8x has no bytes in the file', [ExtractFileName(FileName), Rva]);
  Result := SecRaw[S] + Rva - SecVA[S];
end;

function TPatchImage.HasBytes(Rva, Size: Cardinal): Boolean;
var
  S: Integer;
begin
  S := SecOf(Rva);
  Result := (S >= 0) and (Rva - SecVA[S] + Size <= SecRawSize[S]) and
    (SecRaw[S] + Rva - SecVA[S] + Size <= Cardinal(Length(Bytes)));
end;

function TPatchImage.Dword(Rva: Cardinal): Cardinal;
begin
  Result := U32(Bytes, RawOf(Rva));
end;

function TPatchImage.ByteAt(Rva: Cardinal): Byte;
begin
  Result := Ord(Bytes[RawOf(Rva) + 1]);
end;

function TPatchImage.IsCode(Rva: Cardinal): Boolean;
var
  S: Integer;
begin
  S := SecOf(Rva);
  Result := (S >= 0) and (SecName[S] = 'CODE');
end;

function TPatchImage.SymAt(Rva: Cardinal): Integer;
var
  L, H, M: Integer;
begin
  Result := -1;
  L := 0;
  H := High(Syms);
  while L <= H do
  begin
    M := (L + H) shr 1;
    if Syms[M].Rva <= Rva then
    begin
      Result := M;
      L := M + 1;
    end
    else H := M - 1;
  end;
  if (Result >= 0) and (SecOf(Syms[Result].Rva) <> SecOf(Rva)) then Result := -1;
end;

function TPatchImage.NextSym(I: Integer): Integer;
begin
  Result := I + 1;
  while (Result <= High(Syms)) and (Syms[Result].Rva = Syms[I].Rva) do Inc(Result);
end;

function TPatchImage.SymKey(I: Integer): string;
begin
  Result := Syms[I].Name + #1 + IntToStr(Syms[I].Occ);
end;

function TPatchImage.FindOcc(const Name: string; Occ: Integer): Integer;
begin
  if FNames.Find(Name + #1 + IntToStr(Occ), Result) then Result := Integer(FNames.Objects[Result])
  else Result := -1;
end;

function TPatchImage.IsReloc(Rva: Cardinal): Boolean;
var
  L, H, M: Integer;
begin
  L := 0;
  H := High(Relocs);
  while L <= H do
  begin
    M := (L + H) shr 1;
    if Relocs[M] = Rva then
    begin
      Result := True;
      Exit;
    end;
    if Relocs[M] < Rva then L := M + 1 else H := M - 1;
  end;
  Result := False;
end;

function TPatchImage.ImportOfSlot(Rva: Cardinal): Integer;
begin
  for Result := 0 to High(ImpSlot) do
    if ImpSlot[Result] = Rva then Exit;
  Result := -1;
end;

function TPatchImage.SlotOfKey(const Key: string): Cardinal;
var
  I: Integer;
begin
  for I := 0 to High(ImpKey) do
    if SameText(ImpKey[I], Key) then
    begin
      Result := ImpSlot[I];
      Exit;
    end;
  Result := 0;
end;

function TPatchImage.ThunkImport(Rva: Cardinal): Integer;
begin
  Result := -1;
  if not IsCode(Rva) or not HasBytes(Rva, 6) then Exit;
  if (ByteAt(Rva) = $FF) and (ByteAt(Rva + 1) = $25) and IsReloc(Rva + 2) then
    Result := ImportOfSlot(Dword(Rva + 2) - Base);
end;

function TPatchImage.FindThunk(Slot: Cardinal): Cardinal;
var
  I: Integer;
begin
  for I := 0 to High(Relocs) do
    if (Relocs[I] >= 2) and IsCode(Relocs[I]) and HasBytes(Relocs[I] - 2, 6) and (ByteAt(Relocs[I] - 2) = $FF) and
       (ByteAt(Relocs[I] - 1) = $25) and (Dword(Relocs[I]) - Base = Slot) then
    begin
      Result := Relocs[I] - 2;
      Exit;
    end;
  Result := 0;
end;

function TPatchImage.Describe(Rva: Cardinal): string;
var
  S: Integer;
begin
  S := ImportOfSlot(Rva);
  if S >= 0 then
  begin
    Result := 'the import ' + ImpKey[S];
    Exit;
  end;
  S := ThunkImport(Rva);
  if S >= 0 then
  begin
    Result := 'the import ' + ImpKey[S];
    Exit;
  end;
  S := SymAt(Rva);
  if S < 0 then Result := Format('$%.8x', [Base + Rva])
  else if Syms[S].Rva = Rva then Result := Syms[S].Name
  else Result := Format('%s+%d', [Syms[S].Name, Rva - Syms[S].Rva]);
end;

procedure TPatchImage.ChunkOf(I: Integer; out Start, Entry, Stop: Cardinal);
var
  Pi, Pj, N, K: Integer;
begin
  Entry := Syms[I].Rva;
  { to the next symbol: TD32's size leaves out the stubs of the exception frames at a routine's end; the code is
    followed (FollowCode), so what lies between it and the next symbol is copied and left alone }
  N := NextSym(I);
  if N <= High(Syms) then Stop := Syms[N].Rva
  else Stop := SecVA[SecOf(Entry)] + SecVSize[SecOf(Entry)];
  { not past its unit's code (the last routine of the program is followed by the section's padding) }
  K := I;
  while (K >= 0) and not ((Syms[K].Len <> 0) and (Syms[K].Rva <= Entry) and (Entry < Syms[K].Rva + Syms[K].Len) and
    ((Pos(' C=CODE', Syms[K].Name) > 0) or (Pos(' C=ICODE', Syms[K].Name) > 0))) do
    Dec(K);
  if (K >= 0) and (Syms[K].Rva + Syms[K].Len < Stop) then Stop := Syms[K].Rva + Syms[K].Len;
  if Stop > SecVA[SecOf(Entry)] + SecVSize[SecOf(Entry)] then Stop := SecVA[SecOf(Entry)] + SecVSize[SecOf(Entry)];
  { from the end of the routine before it: its nested routines and literals lie there }
  Start := Entry;
  Pi := Syms[I].Proc;
  if Pi >= 0 then
  begin
    Pj := Pi - 1;
    while (Pj >= 0) and (TD.Procs[Pj].ParentOfs = TD.Procs[Pi].RecOfs) do Dec(Pj);
    if Pj >= 0 then Start := TD.Procs[Pj].Start + TD.Procs[Pj].Size;
    if (Start > Entry) or (Start < Entry - $10000) then Start := Entry;
    { nothing but nested routines between: a routine without TD32 information there has its own literals }
    K := I - 1;
    while (K >= 0) and (Syms[K].Rva >= Start) do
    begin
      if (Syms[K].Rva < Entry) and (Syms[K].Len = 0) and
         ((Syms[K].Proc < 0) or (TD.Procs[Syms[K].Proc].ParentOfs = 0)) then
      begin
        Start := Entry;
        Break;
      end;
      Dec(K);
    end;
  end;
end;

procedure TPatchImage.NameOf(Rva, Lo, Hi: Cardinal; out Before, After: string);
var
  S, N: Integer;
begin
  After := '';
  if (Rva >= Lo) and (Rva < Hi) then
  begin
    Before := 'self+' + IntToStr(Rva - Lo);
    Exit;
  end;
  S := ImportOfSlot(Rva);
  if S < 0 then S := ThunkImport(Rva);
  if S >= 0 then
  begin
    Before := 'import ' + ImpKey[S];
    Exit;
  end;
  S := SymAt(Rva);
  if S < 0 then
  begin
    Before := '?';
    Exit;
  end;
  Before := SymKey(S) + '+' + IntToStr(Rva - Syms[S].Rva);
  if Syms[S].Rva = Rva then Exit;
  N := NextSym(S);
  if (N <= High(Syms)) and (SecOf(Syms[N].Rva) = SecOf(Rva)) then
    After := SymKey(N) + '-' + IntToStr(Syms[N].Rva - Rva);
end;

function TPatchImage.Signature(Proc: Integer): string;
var
  TI: TTDTypeInfo;
  Args: TCardinalArray;
  I: Integer;
begin
  Result := '';
  if not TD.GetType(TD.Procs[Proc].TypeIdx, TI) then Exit;
  Result := TD.TypeName(TI.RetType) + '(';
  if TD.GetArgs(TI.ArgList, Args) then
    for I := 0 to High(Args) do Result := Result + TD.TypeName(Args[I]) + ';';
  Result := Result + ')';
end;

{ ---------------------------------------------------------------- following the code }

{ an AnsiString constant at Rva of Img: reference count -1, its length, its characters, a zero }
function IsLiteral(Img: TPatchImage; Rva, Lo, Hi: Cardinal): Boolean;
var
  N: Cardinal;
begin
  Result := False;
  if (Rva < Lo + 8) or not Img.HasBytes(Rva - 8, 8) then Exit;
  N := Img.Dword(Rva - 4);
  Result := (Img.Dword(Rva - 8) = $FFFFFFFF) and (N < $10000) and (Rva + N < Hi + 64) and Img.HasBytes(Rva + N, 1) and
    (Img.ByteAt(Rva + N) = 0);
end;

{ a zero-terminated string of text at Rva of Img (a PChar the code passes), ending before Hi + 64 }
function IsCString(Img: TPatchImage; Rva, Hi: Cardinal): Boolean;
var
  N: Cardinal;
  B: Byte;
begin
  Result := False;
  N := 0;
  while (Rva + N < Hi + 64) and Img.HasBytes(Rva + N, 1) do
  begin
    B := Img.ByteAt(Rva + N);
    if B = 0 then
    begin
      Result := N >= 3;
      Exit;
    end;
    if (B < 32) or (B > 126) then Exit;
    Inc(N);
  end;
end;

{ the code of the chunk Lo..Hi whose routine begins at Entry, followed from its entry, the jump tables' entries, the
  exception frames' handlers and what follows their jumps into the RTL: the relative branches out of it (Out), what
  cannot be taken out of it (Problems) }
procedure FollowCode(Img: TPatchImage; Lo, Entry, Hi: Cardinal; var Out: TPatchBranches; Problems: TStrings);
var
  I, J, K, N: Integer;
  R, T, CodeEnd, Pos0, P, Q: Cardinal;
  What: string;
  Done: array of Byte;
  Work: TList;
  Info: TInstrInfo;
  Buf: string;

  procedure AddWork(Rva: Cardinal);
  begin
    if (Rva >= Lo) and (Rva < Hi) and (Done[Rva - Lo] = 0) then Work.Add(Pointer(Rva));
  end;

begin
  SetLength(Out, 0);
  N := 0;
  { the routine's code ends with its last line; its literals follow (no lines: the whole chunk) }
  CodeEnd := Hi;
  K := Img.TD.ProcByAddr(Entry);
  if (K >= 0) and (Img.TD.Procs[K].Start = Entry) then
  begin
    CodeEnd := Entry;
    I := Img.TD.LineIndexByAddr(Entry);
    if I >= 0 then
      while (I < Img.TD.LineCount) and (Img.TD.Lines[I].Addr < Hi) do
      begin
        if (Img.TD.Lines[I].Addr >= Entry) and (Img.TD.Lines[I].EndAddr > CodeEnd) then
          CodeEnd := Img.TD.Lines[I].EndAddr;
        Inc(I);
      end;
    if CodeEnd = Entry then CodeEnd := Hi;
    if CodeEnd > Hi then CodeEnd := Hi;
  end;
  SetLength(Done, Hi - Lo);
  Buf := Copy(Img.Bytes, Img.RawOf(Lo) + 1, Hi - Lo) + StringOfChar(#0, 16);
  Work := TList.Create;
  try
    AddWork(Entry);
    repeat
      while Work.Count > 0 do
      begin
        R := Cardinal(Work[Work.Count - 1]);
        Work.Delete(Work.Count - 1);
        while (R < CodeEnd) and (Done[R - Lo] = 0) do
        begin
          if Img.IsReloc(R) then Break;     // data: a jump table or a handler table
          if not DecodeInstr(@Buf[R - Lo + 1], Hi - R, Img.Base + R, Info) or (Info.Len = 0) then
          begin
            Problems.Add(Format('%s: code that cannot be decoded at %s', [Img.Describe(Entry), Img.Describe(R)]));
            Break;
          end;
          for I := 0 to Info.Len - 1 do
            if R + Cardinal(I) < Hi then Done[R - Lo + Cardinal(I)] := 1;
          { push offset handler: code of the chunk - an exception frame's handler ("push dword ptr fs:[eax]" after
            it), or a finally's way out; not a string the code passes }
          if (Buf[R - Lo + 1] = #$68) and Img.IsReloc(R + 1) then
          begin
            T := Img.Dword(R + 1) - Img.Base;
            if (T < CodeEnd) and ((Copy(Buf, R - Lo + 6, 3) = #$64#$FF#$30) or
               not (IsLiteral(Img, T, Lo, Hi) or IsCString(Img, T, Hi))) then
              AddWork(T);
          end;
          if Info.HasTarget then
          begin
            T := Cardinal(Info.Target) - Img.Base;
            if (T >= Lo) and (T < Hi) then
            begin
              if Info.Kind in [ikJmp, ikJcc, ikCall] then AddWork(T);
            end
            else
            begin
              Pos0 := R + Cardinal(Info.Len) - 4;
              if Info.Len < 5 then
                Problems.Add(Format('%s: a short branch out of it to %s', [Img.Describe(Entry), Img.Describe(T)]))
              else if Pos0 + 4 + Img.Dword(Pos0) <> T then
                Problems.Add(Format('%s: a branch to %s that is not relative', [Img.Describe(Entry), Img.Describe(T)]))
              else
              begin
                if N >= Length(Out) then SetLength(Out, N * 2 + 16);
                Out[N].Operand := Pos0;
                Out[N].Target := T;
                Inc(N);
              end;
              { the program's main block ends with a call of @Halt0, which does not return: its literals follow }
              if Info.Kind = ikCall then
              begin
                What := Img.Describe(T);
                if (Pos('@Halt0', What) > 0) or (Pos('@@Halt0', What) > 0) then Break;
              end;
              { an exception handler's jump into the RTL: what follows it is the handler's - a table of the classes
                and their handlers after @HandleOnException, code after the others }
              if Info.Kind = ikJmp then
              begin
                What := Img.Describe(T);
                if Pos('HandleOnException', What) > 0 then
                begin
                  P := R + Cardinal(Info.Len);
                  if Img.HasBytes(P, 4) then
                  begin
                    K := Img.Dword(P);
                    for I := 0 to K - 1 do
                    begin
                      Q := P + 4 + Cardinal(I) * 8 + 4;
                      if (K > 64) or (Q + 4 > Hi) or not Img.IsReloc(Q) then Break;
                      for J := 0 to 7 do
                        if Q - 4 + Cardinal(J) - Lo < Cardinal(Length(Done)) then Done[Q - 4 + Cardinal(J) - Lo] := 1;
                      AddWork(Img.Dword(Q) - Img.Base);
                    end;
                    for J := 0 to 3 do
                      if P + Cardinal(J) - Lo < Cardinal(Length(Done)) then Done[P + Cardinal(J) - Lo] := 1;
                  end;
                end
                else if (Pos('HandleAnyException', What) > 0) or (Pos('HandleFinally', What) > 0) or
                  (Pos('HandleAutoException', What) > 0) then
                  AddWork(R + Cardinal(Info.Len));
              end;
            end;
          end;
          if Info.Kind = ikJmp then
          begin
            { jmp [table + reg*4]: each entry a relocation to code in the chunk }
            if Info.Indirect and (Info.DispSize = 4) then
            begin
              T := Cardinal(Info.Disp) - Img.Base;
              while (T >= Lo) and (T + 4 <= Hi) and Img.IsReloc(T) do
              begin
                AddWork(Img.Dword(T) - Img.Base);
                Inc(T, 4);
              end;
            end;
            Break;
          end;
          if Info.Kind in [ikRet, ikInvalid] then Break;
          Inc(R, Info.Len);
        end;
      end;
    until Work.Count = 0;  finally
    Work.Free;
  end;
  SetLength(Out, N);
end;

{ the routine of symbol Ns of New and of symbol Rs of Ref name the same things in the same code }
function SameRoutine(New: TPatchImage; Ns: Integer; Ref: TPatchImage; Rs: Integer): Boolean;
var
  NLo, NEntry, NHi, RLo, REntry, RHi, R, P, T1, T2: Cardinal;
  I, Nr, Rr: Integer;
  Mask: array of Boolean;
  Branches: TPatchBranches;
  Problems: TStringList;
  B1, A1, B2, A2: string;
begin
  Result := False;
  New.ChunkOf(Ns, NLo, NEntry, NHi);
  Ref.ChunkOf(Rs, RLo, REntry, RHi);
  if (NEntry - NLo <> REntry - RLo) or (NHi - NEntry <> RHi - REntry) or not New.HasBytes(NLo, NHi - NLo) or
     not Ref.HasBytes(RLo, RHi - RLo) then
    Exit;
  SetLength(Mask, NHi - NLo);
  { the relocated addresses: at the same places, naming the same things }
  Nr := 0;
  Rr := 0;
  for R := NLo to NHi - 1 do
  begin
    if Ref.IsReloc(RLo + R - NLo) then Inc(Rr);
    if not New.IsReloc(R) then Continue;
    Inc(Nr);
    if (R + 4 > NHi) or not Ref.IsReloc(RLo + R - NLo) then Exit;
    New.NameOf(New.Dword(R) - New.Base, NLo, NHi, B1, A1);
    Ref.NameOf(Ref.Dword(RLo + R - NLo) - Ref.Base, RLo, RHi, B2, A2);
    if (B1 <> B2) and ((A1 = '') or (A1 <> A2)) then Exit;
    for I := 0 to 3 do Mask[R - NLo + Cardinal(I)] := True;
  end;
  if Nr <> Rr then Exit;
  { the relative branches out of it; code that cannot be followed (assembler with data among it) is the same when its
    bytes are }
  Problems := TStringList.Create;
  try
    FollowCode(New, NLo, NEntry, NHi, Branches, Problems);
    if Problems.Count > 0 then SetLength(Branches, 0);
  finally
    Problems.Free;
  end;
  for I := 0 to High(Branches) do
  begin
    P := Branches[I].Operand - NLo;
    T1 := Branches[I].Target;
    T2 := RLo + P + 4 + Ref.Dword(RLo + P);
    New.NameOf(T1, NLo, NHi, B1, A1);
    Ref.NameOf(T2, RLo, RHi, B2, A2);
    if (B1 <> B2) and ((A1 = '') or (A1 <> A2)) then Exit;
    FillChar(Mask[P], 4, 1);
  end;
  { the rest as it is }
  for I := 0 to High(Mask) do
    if not Mask[I] and (New.Bytes[New.RawOf(NLo) + 1 + I] <> Ref.Bytes[Ref.RawOf(RLo) + 1 + I]) then Exit;
  Result := True;
end;

{ ---------------------------------------------------------------- TPatchTable }

constructor TPatchTable.Create;
begin
  inherited Create;
  Images := TObjectList.Create;
  Known := TStringList.Create;
end;

destructor TPatchTable.Destroy;
begin
  Clear;
  Images.Free;
  Known.Free;
  inherited Destroy;
end;

procedure TPatchTable.Clear;
begin
  FreeAndNil(Old);
  Images.Clear;
  SetLength(Copies, 0);
  SetLength(Jumps, 0);
  SetLength(JumpCode, 0);
  SetLength(Replaced, 0);
  Known.Clear;
  RoomStart := 0;
  RoomNext := 0;
  RoomEnd := 0;
end;

function TPatchTable.Ref: TPatchImage;
begin
  if Images.Count > 0 then Result := TPatchImage(Images[Images.Count - 1]) else Result := Old;
end;

function TPatchTable.InJump(Addr: Cardinal): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(Jumps) do
    if (Addr >= Jumps[I]) and (Addr < Jumps[I] + 5) then
    begin
      Result := True;
      Exit;
    end;
  Result := False;
end;

function TPatchTable.IsJump(Addr: Cardinal): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(Jumps) do
    if Addr = Jumps[I] then
    begin
      Result := True;
      Exit;
    end;
  Result := False;
end;

function TPatchTable.IsReplaced(Addr: Cardinal): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(Replaced) do
    if (Addr >= Replaced[I].Lo) and (Addr < Replaced[I].Hi) then
    begin
      Result := True;
      Exit;
    end;
  Result := False;
end;

function TPatchTable.CopyAt(Addr: Cardinal): Integer;
begin
  for Result := High(Copies) downto 0 do
    if (Addr >= Copies[Result].Addr) and (Addr < Copies[Result].Addr + Copies[Result].Size) then Exit;
  Result := -1;
end;

procedure TPatchTable.CodeAsBuilt(Addr: Cardinal; var Code: array of Byte);
var
  I, K: Integer;
begin
  for I := 0 to High(Jumps) do
    for K := 0 to 4 do
      if (Jumps[I] + Cardinal(K) >= Addr) and (Jumps[I] + Cardinal(K) < Addr + Cardinal(Length(Code))) and
         (K < Length(JumpCode[I])) then
        Code[Jumps[I] + Cardinal(K) - Addr] := Ord(JumpCode[I][K + 1]);
end;

function TPatchTable.NewestEntry(Entry: Cardinal): Cardinal;
var
  C, I: Integer;
begin
  Result := Entry;
  C := CopyAt(Entry);
  if (C < 0) or IsJump(Entry) then Exit;
  for I := High(Copies) downto C + 1 do
    if (Copies[I].Name = Copies[C].Name) and (Copies[I].Occ = Copies[C].Occ) then
    begin
      Result := Copies[I].Entry;
      Exit;
    end;
end;

function ReadPrologue(const Code: array of Byte; out P: TPatchPrologue): Boolean;
var
  I, N, Depth, Disp: Integer;
  Zeroed: array[0..7] of Boolean;   // the registers set to zero for the locals since

  function B(K: Integer): Integer;
  begin
    if K < Length(Code) then Result := Code[K] else Result := -1;
  end;

  function D32(K: Integer): Integer;
  begin
    Result := B(K) or (B(K + 1) shl 8) or (B(K + 2) shl 16) or (B(K + 3) shl 24);
  end;

  procedure AddParam(Reg, Ofs: Integer);
  begin
    N := Length(P.Params);
    SetLength(P.Params, N + 1);
    P.Params[N].Reg := Reg;
    P.Params[N].Ofs := Ofs;
  end;

  function RegOf(ModRM: Integer): Integer;
  begin
    Result := (ModRM shr 3) and 7;
  end;

begin
  P.Size := 0;
  SetLength(P.Saved, 0);
  SetLength(P.Params, 0);
  Result := (B(0) = $55) and (B(1) = $8B) and (B(2) = $EC);         // push ebp; mov ebp, esp
  if not Result then Exit;
  I := 3;
  Depth := 0;                                                         // the bytes below EBP so far
  FillChar(Zeroed, SizeOf(Zeroed), 0);
  repeat
    if (B(I) = $83) and (B(I + 1) = $C4) then                         // add esp, imm8
    begin
      Dec(Depth, ShortInt(B(I + 2)));
      Inc(I, 3);
    end
    else if (B(I) = $81) and (B(I + 1) = $C4) then                    // add esp, imm32
    begin
      Dec(Depth, D32(I + 2));
      Inc(I, 6);
    end
    else if (B(I) = $83) and (B(I + 1) = $EC) then                    // sub esp, imm8
    begin
      Inc(Depth, ShortInt(B(I + 2)));
      Inc(I, 3);
    end
    else if (B(I) = $81) and (B(I + 1) = $EC) then                    // sub esp, imm32
    begin
      Inc(Depth, D32(I + 2));
      Inc(I, 6);
    end
    else if (B(I) = $51) or (B(I) = $50) or (B(I) = $52) then          // push ecx / eax / edx: a local
    begin
      Inc(Depth, 4);
      Inc(I);
    end
    else if (B(I) = $6A) and (B(I + 1) = 0) then                      // push 0
    begin
      Inc(Depth, 4);
      Inc(I, 2);
    end
    else if (B(I) = $B9) and (B(I + 5) = $6A) and (B(I + 6) = 0) and (B(I + 7) = $6A) and (B(I + 8) = 0) and
      (B(I + 9) = $49) and (B(I + 10) = $75) then                     // mov ecx, n; @: push 0; push 0; dec ecx; jnz @
    begin
      Inc(Depth, 8 * D32(I + 1));
      Inc(I, 12);
    end
    else if (B(I) = $53) or (B(I) = $56) or (B(I) = $57) then           // push ebx / esi / edi
    begin
      Inc(Depth, 4);
      N := Length(P.Saved);
      SetLength(P.Saved, N + 1);
      P.Saved[N].Reg := B(I) - $50;
      P.Saved[N].Ofs := -Depth;
      Inc(I);
    end
    else if (B(I) = $33) and (B(I + 1) in [$C0, $C9, $D2, $DB, $F6, $FF]) then   // xor r, r: the locals' zero
    begin
      Zeroed[RegOf(B(I + 1))] := True;
      Inc(I, 2);
    end
    else if ((B(I) = $89) or (B(I) = $88)) and (B(I + 1) in [$45, $4D, $55, $5D, $75, $7D]) then  // mov [ebp + d8], r
    begin
      { a register parameter kept in the frame; a zeroed register's store is a local's zero }
      if not Zeroed[RegOf(B(I + 1))] and (RegOf(B(I + 1)) <= 2) then AddParam(RegOf(B(I + 1)), ShortInt(B(I + 2)))
      else if not Zeroed[RegOf(B(I + 1))] then Break;
      Inc(I, 3);
    end
    else if (B(I) = $66) and (B(I + 1) = $89) and (B(I + 2) in [$45, $55, $4D]) then   // mov [ebp + d8], ax / dx / cx
    begin
      AddParam(RegOf(B(I + 2)), ShortInt(B(I + 3)));
      Inc(I, 4);
    end
    else if ((B(I) = $89) or (B(I) = $88)) and (B(I + 1) in [$85, $95, $8D]) then   // mov [ebp + d32], ...
    begin
      Disp := D32(I + 2);
      AddParam(RegOf(B(I + 1)), Disp);
      Inc(I, 6);
    end
    else
      Break;
  until I >= Length(Code);
  P.Size := I;
end;

{ ---------------------------------------------------------------- TPatchTables }

constructor TPatchTables.Create;
begin
  inherited Create;
  FList := TObjectList.Create;
end;

destructor TPatchTables.Destroy;
begin
  FList.Free;
  inherited Destroy;
end;

procedure TPatchTables.Clear;
begin
  FList.Clear;
end;

function TPatchTables.Count: Integer;
begin
  Result := FList.Count;
end;

function TPatchTables.GetTable(Index: Integer): TPatchTable;
begin
  Result := TPatchTable(FList[Index]);
end;

function TPatchTables.ForModule(Base: Cardinal; Make: Boolean): TPatchTable;
var
  I: Integer;
begin
  for I := 0 to FList.Count - 1 do
  begin
    Result := TPatchTable(FList[I]);
    if Result.ModuleBase = Base then Exit;
  end;
  Result := nil;
  if not Make then Exit;
  Result := TPatchTable.Create;
  Result.ModuleBase := Base;
  FList.Add(Result);
end;

procedure TPatchTables.DropModule(Base: Cardinal);
var
  I: Integer;
begin
  for I := FList.Count - 1 downto 0 do
    if TPatchTable(FList[I]).ModuleBase = Base then FList.Delete(I);
end;

function TPatchTables.InJump(Addr: Cardinal): Boolean;
var
  I: Integer;
begin
  for I := 0 to FList.Count - 1 do
    if TPatchTable(FList[I]).InJump(Addr) then
    begin
      Result := True;
      Exit;
    end;
  Result := False;
end;

function TPatchTables.IsJump(Addr: Cardinal): Boolean;
var
  I: Integer;
begin
  for I := 0 to FList.Count - 1 do
    if TPatchTable(FList[I]).IsJump(Addr) then
    begin
      Result := True;
      Exit;
    end;
  Result := False;
end;

function TPatchTables.IsReplaced(Addr: Cardinal): Boolean;
var
  I: Integer;
begin
  for I := 0 to FList.Count - 1 do
    if TPatchTable(FList[I]).IsReplaced(Addr) then
    begin
      Result := True;
      Exit;
    end;
  Result := False;
end;

procedure TPatchTables.CodeAsBuilt(Addr: Cardinal; var Code: array of Byte);
var
  I: Integer;
begin
  for I := 0 to FList.Count - 1 do TPatchTable(FList[I]).CodeAsBuilt(Addr, Code);
end;

function TPatchTables.NewestEntry(Entry: Cardinal): Cardinal;
var
  I: Integer;
begin
  Result := Entry;
  for I := 0 to FList.Count - 1 do
  begin
    Result := TPatchTable(FList[I]).NewestEntry(Entry);
    if Result <> Entry then Exit;
  end;
end;

{ ---------------------------------------------------------------- TPatchReport }

constructor TPatchReport.Create;
begin
  inherited Create;
  Applied := TStringList.Create;
  Brought := TStringList.Create;
  Refused := TStringList.Create;
  Notes := TStringList.Create;
end;

destructor TPatchReport.Destroy;
begin
  Applied.Free;
  Brought.Free;
  Refused.Free;
  Notes.Free;
  inherited Destroy;
end;

procedure TPatchReport.Clear;
begin
  Applied.Clear;
  Brought.Clear;
  Refused.Clear;
  Notes.Clear;
end;

{ ---------------------------------------------------------------- the patcher }

type
  PChunk = ^TChunk;
  TChunk = record
    Sym: Integer;             // the routine's symbol in the shadow build
    Start, Stop, Entry: Cardinal;   // the shadow build's RVAs: the range copied, the routine's entry
    Code: string;
    Alloc: Cardinal;          // the copy's place in the program
    OldEntry: Cardinal;       // the entry in the program that jumps to it; 0: brought along
  end;

  PExtra = ^TExtra;
  TExtra = record
    Addr: Cardinal;
    Data: string;
  end;

  TPatcher = class
  private
    FTable: TPatchTable;
    FProcess: TPatchProcess;
    FOld, FNew: TPatchImage;
    FOldBase, FRoomNext: Cardinal;
    FChunks, FExtras: TList;
    FKnown: TStringList;      // FTable.Known with what this Apply adds
    FReport: TPatchReport;
    procedure Fail(const S: string);
    function RoomAlloc(Size: Integer): Cardinal;
    function SlotFor(const Key: string): Cardinal;
    function ThunkFor(const Key: string): Cardinal;
    function AddChunk(Si: Integer; OldEntry: Cardinal): PChunk;
    function OldAddr(Rva: Cardinal): Cardinal;
    procedure CheckContent(NewRva, OldRva: Cardinal; const What: string);
    procedure Prepare(C: PChunk);
    function OldRange(C: PChunk; out Lo, Hi: Cardinal): Boolean;
    function ThreadsAllow: Boolean;
    procedure CheckUnits(Units: TStrings);
  public
    constructor Create(Table: TPatchTable; Process: TPatchProcess; Report: TPatchReport);
    destructor Destroy; override;
    function Apply(const OldExe, NewExe, NewMap: string): Boolean;
  end;

constructor TPatcher.Create(Table: TPatchTable; Process: TPatchProcess; Report: TPatchReport);
begin
  inherited Create;
  FTable := Table;
  FProcess := Process;
  FReport := Report;
  FChunks := TList.Create;
  FExtras := TList.Create;
  FKnown := TStringList.Create;
  FKnown.Assign(Table.Known);
end;

destructor TPatcher.Destroy;
var
  I: Integer;
begin
  for I := 0 to FChunks.Count - 1 do Dispose(PChunk(FChunks[I]));
  for I := 0 to FExtras.Count - 1 do Dispose(PExtra(FExtras[I]));
  FChunks.Free;
  FExtras.Free;
  FKnown.Free;
  FNew.Free;
  inherited Destroy;
end;

procedure TPatcher.Fail(const S: string);
begin
  if FReport.Refused.IndexOf(S) < 0 then FReport.Refused.Add(S);
end;

function TPatcher.RoomAlloc(Size: Integer): Cardinal;
begin
  Result := FRoomNext;
  if FRoomNext + Cardinal(Size) > FTable.RoomEnd then
  begin
    Fail('the program''s room for code changes is full: Program Reset and Run build it again');
    Exit;
  end;
  Inc(FRoomNext, (Size + 15) and not 15);
end;

{ an export's address in the running program }
function ResolveExport(Process: TPatchProcess; const Key: string): Cardinal;
begin
  Result := Process.ExportAddr(Copy(Key, 1, Pos('!', Key) - 1), Copy(Key, Pos('!', Key) + 1, MaxInt));
end;

{ the running program's slot of an import: its own, one an earlier Apply made, else a new one }
function TPatcher.SlotFor(const Key: string): Cardinal;
var
  R, V: Cardinal;
  E: PExtra;
begin
  if FKnown.Values['slot:' + Key] <> '' then
  begin
    Result := HexAddr(FKnown.Values['slot:' + Key]);
    Exit;
  end;
  R := FOld.SlotOfKey(Key);
  if R <> 0 then
  begin
    Result := FOldBase + R;
    Exit;
  end;
  V := ResolveExport(FProcess, Key);
  if V = 0 then Fail(Format('%s is not in the modules the program has loaded', [Key]));
  Result := RoomAlloc(4);
  New(E);
  E.Addr := Result;
  SetLength(E.Data, 4);
  Move(V, E.Data[1], 4);
  FExtras.Add(E);
  FKnown.Values['slot:' + Key] := IntToHex(Result, 8);
end;

{ the running program's stub of an import: its own, one an earlier Apply made, else a new one }
function TPatcher.ThunkFor(const Key: string): Cardinal;
var
  S, T: Cardinal;
  E: PExtra;
begin
  if FKnown.Values['stub:' + Key] <> '' then
  begin
    Result := HexAddr(FKnown.Values['stub:' + Key]);
    Exit;
  end;
  S := FOld.SlotOfKey(Key);
  if S <> 0 then
  begin
    T := FOld.FindThunk(S);
    if T <> 0 then
    begin
      Result := FOldBase + T;
      Exit;
    end;
  end;
  S := SlotFor(Key);
  Result := RoomAlloc(6);
  New(E);
  E.Addr := Result;
  E.Data := #$FF#$25'....';
  Move(S, E.Data[3], 4);
  FExtras.Add(E);
  FKnown.Values['stub:' + Key] := IntToHex(Result, 8);
end;

function TPatcher.AddChunk(Si: Integer; OldEntry: Cardinal): PChunk;
var
  C: PChunk;
begin
  New(C);
  C.Sym := Si;
  C.OldEntry := OldEntry;
  FNew.ChunkOf(Si, C.Start, C.Entry, C.Stop);
  C.Code := Copy(FNew.Bytes, FNew.RawOf(C.Start) + 1, C.Stop - C.Start);
  C.Alloc := RoomAlloc(Length(C.Code));
  FChunks.Add(C);
  Result := C;
end;

{ the same bytes at the new place in the shadow build and at the old one in the running program's build, the
  relocated ones aside; a VMT whole, its header (the instance size) and its virtual methods }
procedure TPatcher.CheckContent(NewRva, OldRva: Cardinal; const What: string);
var
  I, Sn, So, K, Slots: Integer;
  L: Cardinal;
  InfoN, InfoO: TInstrInfo;
  Pn, Po: Cardinal;
  BufN, BufO, B1, A1, B2, A2: string;
  Img: TPatchImage;
  ImgRva: Cardinal;

  function RelocNear(Img: TPatchImage; Rva: Cardinal): Boolean;
  begin
    Result := Img.IsReloc(Rva) or Img.IsReloc(Rva - 1) or Img.IsReloc(Rva - 2) or Img.IsReloc(Rva - 3);
  end;

  procedure Other;
  begin
    Fail(Format('%s is not what the running program has: a type, a class or the code around it changed', [What]));
  end;

begin
  Sn := FNew.SecOf(NewRva);
  So := FOld.SecOf(OldRva);
  if (Sn < 0) or (So < 0) or (FNew.SecName[Sn] <> FOld.SecName[So]) then
  begin
    Other;
    Exit;
  end;
  if (FNew.SecName[Sn] = 'BSS') or (FNew.SecName[Sn] = '.tls') or not FNew.HasBytes(NewRva, 1) then Exit;
  K := FNew.SymAt(NewRva);
  if FNew.IsCode(NewRva) and (K >= 0) and (FNew.Syms[K].Rva = NewRva) and (FNew.Syms[K].Len = 0) then
  begin
    { a routine: instruction by instruction, the same length and bytes, a relative branch's operand aside (what it
      reaches may have moved); one an earlier Apply changed (a JMP at its entry) as the newest build has it }
    Img := FOld;
    ImgRva := OldRva;
    if FTable.IsJump(FOldBase + OldRva) then
    begin
      I := FTable.Ref.FindOcc(FNew.Syms[K].Name, FNew.Syms[K].Occ);
      if I >= 0 then
      begin
        Img := FTable.Ref;
        ImgRva := Img.Syms[I].Rva;
      end;
    end;
    if not FNew.HasBytes(NewRva, 32) or not Img.HasBytes(ImgRva, 32) then Exit;
    BufN := Copy(FNew.Bytes, FNew.RawOf(NewRva) + 1, 32);
    BufO := Copy(Img.Bytes, Img.RawOf(ImgRva) + 1, 32);
    Pn := 0;
    Po := 0;
    while Pn < 16 do
    begin
      if not DecodeInstr(@BufN[Pn + 1], 32 - Pn, FNew.Base + NewRva + Pn, InfoN) or
         not DecodeInstr(@BufO[Po + 1], 32 - Po, Img.Base + ImgRva + Po, InfoO) or (InfoN.Len <> InfoO.Len) then
      begin
        Other;
        Exit;
      end;
      L := InfoN.Len;
      if InfoN.HasTarget and (L >= 5) then Dec(L, 4);
      for I := 0 to L - 1 do
        if not RelocNear(FNew, NewRva + Pn + Cardinal(I)) and (BufN[Pn + Cardinal(I) + 1] <> BufO[Po + Cardinal(I) + 1]) then
        begin
          Other;
          Exit;
        end;
      if InfoN.Kind in [ikRet, ikJmp] then Break;
      Inc(Pn, InfoN.Len);
      Inc(Po, InfoO.Len);
    end;
    Exit;
  end;
  { a VMT: its pointer to itself at vmtSelfPtr; its virtual methods the relocated addresses of code after it }
  if FNew.IsCode(NewRva) and (NewRva >= Cardinal(-VmtSelfPtr)) and FNew.IsReloc(NewRva + Cardinal(VmtSelfPtr)) and
     (FNew.Dword(NewRva + Cardinal(VmtSelfPtr)) = FNew.Base + NewRva) then
  begin
    if not FOld.HasBytes(OldRva + Cardinal(VmtSelfPtr), -VmtSelfPtr) or
       (FOld.Dword(OldRva + Cardinal(VmtInstanceSize)) <> FNew.Dword(NewRva + Cardinal(VmtInstanceSize))) then
    begin
      Fail(Format('%s: the class''s fields changed', [What]));
      Exit;
    end;
    Slots := 0;
    while FNew.IsReloc(NewRva + Cardinal(Slots) * 4) and FNew.IsCode(FNew.Dword(NewRva + Cardinal(Slots) * 4) - FNew.Base) do
      Inc(Slots);
    for I := 0 to Slots - 1 do
    begin
      if not FOld.IsReloc(OldRva + Cardinal(I) * 4) then
      begin
        Fail(Format('%s: the class''s virtual methods changed', [What]));
        Exit;
      end;
      FNew.NameOf(FNew.Dword(NewRva + Cardinal(I) * 4) - FNew.Base, 0, 0, B1, A1);
      FOld.NameOf(FOld.Dword(OldRva + Cardinal(I) * 4) - FOld.Base, 0, 0, B2, A2);
      if B1 <> B2 then
      begin
        Fail(Format('%s: the class''s virtual methods changed', [What]));
        Exit;
      end;
    end;
    if FOld.IsReloc(OldRva + Cardinal(Slots) * 4) and FOld.IsCode(FOld.Dword(OldRva + Cardinal(Slots) * 4) - FOld.Base) then
      Fail(Format('%s: the class''s virtual methods changed', [What]));
    Exit;
  end;
  for I := 0 to 15 do
  begin
    Pn := NewRva + Cardinal(I);
    Po := OldRva + Cardinal(I);
    if (FNew.SecOf(Pn) <> Sn) or (FOld.SecOf(Po) <> So) or not FNew.HasBytes(Pn, 1) or not FOld.HasBytes(Po, 1) then
      Break;
    if RelocNear(FNew, Pn) or RelocNear(FOld, Po) then Continue;
    if FNew.ByteAt(Pn) <> FOld.ByteAt(Po) then
    begin
      Other;
      Exit;
    end;
  end;
end;

{ the running program's address of what lies at Rva in the shadow build: an import by its DLL and name, an address of
  a chunk in its copy, else the same symbol (by name and occurrence) at the same offset - anchored on the symbol
  after it when what lies between the symbol before and the next one changed its size -, its bytes checked; a routine
  the program lacks is brought along }
function TPatcher.OldAddr(Rva: Cardinal): Cardinal;
var
  S, N, O, Nx, I: Integer;
  C: PChunk;
  Anchor: Integer;
begin
  Result := 0;
  { imports: by their DLL and name, never by their place (the linker makes the slots and stubs a program uses) }
  I := FNew.ThunkImport(Rva);
  if I >= 0 then
  begin
    Result := ThunkFor(FNew.ImpKey[I]);
    Exit;
  end;
  I := FNew.ImportOfSlot(Rva);
  if I >= 0 then
  begin
    Result := SlotFor(FNew.ImpKey[I]);
    Exit;
  end;
  for I := 0 to FChunks.Count - 1 do
  begin
    C := FChunks[I];
    if (Rva >= C.Start) and (Rva < C.Stop) then
    begin
      Result := C.Alloc + Rva - C.Start;
      Exit;
    end;
  end;
  S := FNew.SymAt(Rva);
  if S < 0 then
  begin
    Fail(Format('%s: nothing of the program''s is there', [FNew.Describe(Rva)]));
    Exit;
  end;
  { a routine brought along by an earlier Apply }
  I := FKnown.IndexOfName(FNew.SymKey(S));
  if I >= 0 then
  begin
    Result := HexAddr(ValueFromIndex(FKnown, I)) + (Rva - FNew.Syms[S].Rva);
    Exit;
  end;
  O := FOld.FindOcc(FNew.Syms[S].Name, FNew.Syms[S].Occ);
  if O < 0 then
  begin
    if FNew.IsCode(Rva) and (FNew.Syms[S].Rva = Rva) and (FNew.Syms[S].Len = 0) then
    begin
      C := AddChunk(S, 0);
      FReport.Brought.Add(FNew.Syms[S].Name);
      Result := C.Alloc + Rva - C.Start;
    end
    else
      Fail(Format('%s is not in the running program', [FNew.Describe(Rva)]));
    Exit;
  end;
  if (FNew.Syms[S].Len <> 0) and (Pos(' C=CODE', FNew.Syms[S].Name) = 0) and (Pos(' C=ICODE', FNew.Syms[S].Name) = 0) and
     (FOld.Syms[O].Len <> FNew.Syms[S].Len) then
  begin
    Fail(Format('the global variables of %s changed', [Copy(FNew.Syms[S].Name, 3, Pos(' C=', FNew.Syms[S].Name) - 3)]));
    Exit;
  end;
  Anchor := S;
  if FNew.Syms[S].Rva <> Rva then
  begin
    { what lies between this symbol and the next has another size in the running build: the one after anchors it }
    N := FNew.NextSym(S);
    Nx := FOld.NextSym(O);
    if (N <= High(FNew.Syms)) and (Nx <= High(FOld.Syms)) and
       (FNew.Syms[N].Rva - FNew.Syms[S].Rva <> FOld.Syms[Nx].Rva - FOld.Syms[O].Rva) and
       (FNew.SecOf(FNew.Syms[N].Rva) = FNew.SecOf(Rva)) then
    begin
      I := FOld.FindOcc(FNew.Syms[N].Name, FNew.Syms[N].Occ);
      if I < 0 then
      begin
        Fail(Format('%s lies next to code that changed: it cannot be found in the running program',
          [FNew.Describe(Rva)]));
        Exit;
      end;
      Result := FOldBase + FOld.Syms[I].Rva - (FNew.Syms[N].Rva - Rva);
      Anchor := N;
    end;
  end;
  if Anchor = S then Result := FOldBase + FOld.Syms[O].Rva + (Rva - FNew.Syms[S].Rva);
  CheckContent(Rva, Result - FOldBase, FNew.Describe(Rva));
end;

procedure TPatcher.Prepare(C: PChunk);
var
  I: Integer;
  R, T, V, P: Cardinal;
  Branches: TPatchBranches;
  Problems: TStringList;

  procedure Put32(Rva, Value: Cardinal);
  begin
    Move(Value, C.Code[Rva - C.Start + 1], 4);
  end;

begin
  { absolute addresses: the relocations }
  if C.Stop >= C.Start + 4 then
    for R := C.Start to C.Stop - 4 do
      if FNew.IsReloc(R) then
      begin
        T := FNew.Dword(R) - FNew.Base;
        if (T >= C.Start) and (T < C.Stop) then V := C.Alloc + T - C.Start else V := OldAddr(T);
        Put32(R, V);
      end;
  { relative branches out of it }
  Problems := TStringList.Create;
  try
    FollowCode(FNew, C.Start, C.Entry, C.Stop, Branches, Problems);
    for I := 0 to Problems.Count - 1 do Fail(Problems[I]);
  finally
    Problems.Free;
  end;
  for I := 0 to High(Branches) do
  begin
    P := Branches[I].Operand;
    V := OldAddr(Branches[I].Target);
    Put32(P, V - (C.Alloc + (P - C.Start) + 4));
  end;
end;

{ the code a changed routine had in the program before this Apply: its copy of an earlier one, else its code in the
  running build }
function TPatcher.OldRange(C: PChunk; out Lo, Hi: Cardinal): Boolean;
var
  I, Pt: Integer;
begin
  Result := False;
  for I := High(FTable.Copies) downto 0 do
    if (FTable.Copies[I].OldEntry = C.OldEntry) or (FTable.Copies[I].Entry = C.OldEntry) then
    begin
      Lo := FTable.Copies[I].Addr;
      Hi := Lo + FTable.Copies[I].Size;
      Result := True;
      Exit;
    end;
  Pt := FOld.TD.ProcByAddr(C.OldEntry - FOldBase);
  if Pt < 0 then Exit;
  Lo := C.OldEntry;
  Hi := C.OldEntry + FOld.TD.Procs[Pt].Size;
  Result := True;
end;

{ False when a thread's next instruction is in the 5 bytes a JMP replaces; the changed routines that run on a thread
  (their calls go on in their old code) into the notes }
function TPatcher.ThreadsAllow: Boolean;
var
  I, J, K, Len: Integer;
  C: PChunk;
  Stack: array[0..2047] of Cardinal;
  Lo, Hi: Cardinal;
  Th: TPatchThreads;
  S: string;
begin
  Result := True;
  Th := FProcess.Threads;
  for I := 0 to High(Th) do
    for J := 0 to FChunks.Count - 1 do
    begin
      C := FChunks[J];
      if C.OldEntry = 0 then Continue;
      if (Th[I].Eip > C.OldEntry) and (Th[I].Eip < C.OldEntry + 5) then
      begin
        Fail(Format('thread %d stands inside the first instruction of %s: step on and apply again',
          [Th[I].Id, FNew.Syms[C.Sym].Name]));
        Result := False;
      end;
      if not OldRange(C, Lo, Hi) then Continue;
      S := '';
      if (Th[I].Eip > Lo) and (Th[I].Eip < Hi) then S := 'runs in'
      else
      begin
        { as much of the 8 KB above ESP as the stack has (its top may be nearer) }
        FillChar(Stack, SizeOf(Stack), 0);
        Len := SizeOf(Stack);
        while (Len >= 64) and not FProcess.ReadMem(Th[I].Esp, Stack, Len) do Len := Len div 2;
        for K := 0 to High(Stack) do
          if (Stack[K] > Lo + 4) and (Stack[K] < Hi) then
          begin
            S := 'has a call of';
            Break;
          end;
      end;
      if S <> '' then
        FReport.Notes.Add(Format('thread %d %s %s: that call goes on in the old code', [Th[I].Id, S,
          FNew.Syms[C.Sym].Name]));
    end;
end;

{ the variables of the unit UnitName of Img - a line each: its name, its unit segment's class and its offset there,
  its type -, comparable between two builds (a segment's size alone hides a variable moved inside its padding) }
procedure UnitVariables(Img: TPatchImage; const UnitName: string; List: TStrings);
var
  M, I, K: Integer;
  L: TStringList;
  S, Name: string;
  R: Cardinal;
begin
  List.Clear;
  M := Img.TD.FindModule(UnitName);
  if M < 0 then Exit;
  L := TStringList.Create;
  try
    Img.TD.ModuleVariables(M, L);
    for I := 0 to L.Count - 1 do
    begin
      S := L[I];
      Name := Copy(S, 1, Pos(#9, S) - 1);
      { a variable of the compiler's own: a name made anew by each build }
      if Copy(Name, 1, 1) = '$' then Name := '$';
      Delete(S, 1, Pos(#9, S));
      R := HexAddr(Copy(S, 1, 8));
      Delete(S, 1, 9);
      K := Img.SymAt(R);
      while (K >= 0) and not ((Img.Syms[K].Len <> 0) and (Img.Syms[K].Rva <= R) and
        (R < Img.Syms[K].Rva + Img.Syms[K].Len)) do
        Dec(K);
      if K >= 0 then List.Add(Name + #9 + Img.Syms[K].Name + '+' + IntToStr(R - Img.Syms[K].Rva) + #9 + S)
      else List.Add(Name + #9 + '?' + #9 + S);
    end;
  finally
    L.Free;
  end;
end;

{ what cannot change in a running program: its units, their global variables - of Units, the units compiled, each
  variable's place and type }
procedure TPatcher.CheckUnits(Units: TStrings);
var
  I, O: Integer;
  Name, U: string;
  A, B: TStringList;
begin
  A := TStringList.Create;
  B := TStringList.Create;
  try
    for I := 0 to High(FNew.Syms) do
      if (FNew.Syms[I].Len <> 0) and (Pos(' C=CODE', FNew.Syms[I].Name) > 0) then
      begin
        U := Copy(FNew.Syms[I].Name, 3, Pos(' C=', FNew.Syms[I].Name) - 3);
        if (Units.Count > 0) and (Units.IndexOf(UpperCase(U)) < 0) then Continue;
        UnitVariables(FNew, U, A);
        UnitVariables(FOld, U, B);
        if A.Text <> B.Text then Fail(Format('the global variables of %s changed', [U]));
      end;
  finally
    A.Free;
    B.Free;
  end;
  for I := 0 to High(FNew.Syms) do
    if FNew.Syms[I].Len <> 0 then
    begin
      Name := FNew.Syms[I].Name;
      O := FOld.FindOcc(Name, FNew.Syms[I].Occ);
      if O < 0 then
      begin
        if Pos(' C=CODE', Name) > 0 then
          Fail(Format('the unit %s was added', [Copy(Name, 3, Pos(' C=', Name) - 3)]))
        else
          Fail(Format('the global variables of %s changed', [Copy(Name, 3, Pos(' C=', Name) - 3)]));
      end
      else if (Pos(' C=CODE', Name) = 0) and (Pos(' C=ICODE', Name) = 0) and (FOld.Syms[O].Len <> FNew.Syms[I].Len) then
        Fail(Format('the global variables of %s changed', [Copy(Name, 3, Pos(' C=', Name) - 3)]));
    end;
  for I := 0 to High(FOld.Syms) do
    if (FOld.Syms[I].Len <> 0) and (FNew.FindOcc(FOld.Syms[I].Name, FOld.Syms[I].Occ) < 0) then
    begin
      Name := FOld.Syms[I].Name;
      if Pos(' C=CODE', Name) > 0 then
        Fail(Format('the unit %s was removed', [Copy(Name, 3, Pos(' C=', Name) - 3)]))
      else
        Fail(Format('the global variables of %s changed', [Copy(Name, 3, Pos(' C=', Name) - 3)]));
    end;
end;

{ the units a build compiled from their sources: the .dcu files in its folder (the shadow build's units go there),
  sorted, in upper case }
function CompiledUnits(const Exe: string): TStringList;
var
  SR: TSearchRec;
begin
  Result := TStringList.Create;
  if FindFirst(ExtractFilePath(Exe) + '*.dcu', faAnyFile, SR) = 0 then
  begin
    repeat
      Result.Add(UpperCase(ChangeFileExt(SR.Name, '')));
    until FindNext(SR) <> 0;
    FindClose(SR);
  end;
  Result.Sorted := True;
end;

{ the unit of a routine of Img, in upper case: its TD32 module's name, else what its name begins with }
function UnitOfSym(Img: TPatchImage; S: Integer): string;
var
  M: Integer;
begin
  Result := '';
  if Img.Syms[S].Proc >= 0 then
  begin
    M := Img.TD.Procs[Img.Syms[S].Proc].Module;
    if (M >= 0) and (M < Img.TD.ModuleCount) then Result := Img.TD.Modules[M].Name;
  end;
  if Result = '' then Result := Copy(Img.Syms[S].Name, 1, Pos('.', Img.Syms[S].Name) - 1);
  Result := UpperCase(Result);
end;

type
  TUnitSection = (usNone, usUnit, usMain);

{ a unit's initialization or finalization section (TD32 names them Unit.initialization, Unit.finalization), or the
  program's main block (the initialization of the module whose source is the .dpr) }
function UnitSection(Img: TPatchImage; Proc: Integer): TUnitSection;
var
  S: string;
  M, I: Integer;
begin
  Result := usNone;
  S := LowerCase(Img.TD.ProcName(Proc));
  if (Copy(S, Length(S) - 14, 15) <> '.initialization') and (Copy(S, Length(S) - 12, 13) <> '.finalization') then
    Exit;
  Result := usUnit;
  M := Img.TD.Procs[Proc].Module;
  for I := 0 to Img.TD.SrcCount - 1 do
    if (Img.TD.SrcModule[I] = M) and SameText(ExtractFileExt(Img.TD.SrcName[I]), '.dpr') then
      Result := usMain;
end;

function TPatcher.Apply(const OldExe, NewExe, NewMap: string): Boolean;
var
  Ref: TPatchImage;
  Err, OldMap, Name: string;
  I, S, R, O, Changed: Integer;
  Wanted: TList;
  C: PChunk;
  Jmp: packed record
    Op: Byte;
    Rel: Cardinal;
  end;
  Check: array[0..4] of Byte;
  Img: TPatchImage;
  Units: TStringList;
  Ranges: array of record
    Lo, Hi: Cardinal;
  end;
  Entries: array of string;

  function OldEntryOf(Si: Integer): Cardinal;
  var
    K: Integer;
  begin
    Result := 0;
    K := FOld.FindOcc(FNew.Syms[Si].Name, FNew.Syms[Si].Occ);
    if K >= 0 then Result := FOldBase + FOld.Syms[K].Rva
    else
    begin
      K := FKnown.IndexOfName(FNew.SymKey(Si));
      if K >= 0 then Result := HexAddr(ValueFromIndex(FKnown, K));
    end;
  end;

  { the 5 bytes at Rva of the running build's file as the program has them, a relocated address's bytes aside }
  function SameEntry(Rva: Cardinal; const Code: array of Byte): Boolean;
  var
    K, J: Integer;
  begin
    Result := False;
    for K := 0 to 4 do
    begin
      J := 0;
      while (J < 4) and not FOld.IsReloc(Rva + Cardinal(K) - Cardinal(J)) do Inc(J);
      if (J = 4) and (Code[K] <> FOld.ByteAt(Rva + Cardinal(K))) then Exit;
    end;
    Result := True;
  end;

begin
  Result := False;
  FOldBase := FProcess.ImageBase;
  { the running build, once a session }
  if FTable.Old = nil then
  begin
    FTable.Old := TPatchImage.Create;
    if Assigned(MapSideFile) then OldMap := MapSideFile(OldExe) else OldMap := '';
    if OldMap = '' then OldMap := ChangeFileExt(OldExe, '.map');
    if not FTable.Old.Load(OldExe, OldMap, Err) then
    begin
      FreeAndNil(FTable.Old);
      Fail(Err);
      Exit;
    end;
    if FTable.Old.RoomSize = 0 then
    begin
      FreeAndNil(FTable.Old);
      Fail('the program was built without room for code changes (Project | Options | Linker | Reserve room for ' +
        'Edit and Continue)');
      Exit;
    end;
    FTable.RoomStart := FOldBase + FTable.Old.RoomRva;
    FTable.RoomNext := FTable.RoomStart;
    FTable.RoomEnd := FTable.RoomStart + FTable.Old.RoomSize;
  end;
  FOld := FTable.Old;
  FRoomNext := FTable.RoomNext;
  FNew := TPatchImage.Create;
  if not FNew.Load(NewExe, NewMap, Err) then
  begin
    Fail(Err);
    Exit;
  end;
  Units := CompiledUnits(NewExe);
  CheckUnits(Units);
  if FReport.Refused.Count > 0 then
  begin
    Units.Free;
    Exit;
  end;
  { the changed routines: those of the shadow build whose code differs from the code the program has now - of the
    units it compiled from their sources (their .dcu beside it; the others' code is the same, only its place may have
    changed) }
  Ref := FTable.Ref;
  Wanted := TList.Create;
  try
    for S := 0 to High(FNew.Syms) do
    begin
      if (FNew.Syms[S].Proc < 0) or (FNew.TD.Procs[FNew.Syms[S].Proc].ParentOfs <> 0) then Continue;
      if (Units.Count > 0) and (Units.IndexOf(UnitOfSym(FNew, S)) < 0) then Continue;
      R := Ref.FindOcc(FNew.Syms[S].Name, FNew.Syms[S].Occ);
      if R < 0 then Continue;              // new: brought along when called
      if SameRoutine(FNew, S, Ref, R) then Continue;
      Name := FNew.Syms[S].Name;
      if (Ref.Syms[R].Proc >= 0) and (FNew.Signature(FNew.Syms[S].Proc) <> Ref.Signature(Ref.Syms[R].Proc)) then
        Fail(Format('%s: its parameters or result changed', [Name]))
      else if UnitSection(FNew, FNew.Syms[S].Proc) = usMain then
        FReport.Notes.Add(Format('%s: the program''s main block runs from its start to its end - its change takes ' +
          'effect at the next Run', [Name]))
      else if UnitSection(FNew, FNew.Syms[S].Proc) = usUnit then
        Fail(Format('%s: an initialization or finalization section changed (it has run)', [Name]))
      else if OldEntryOf(S) = 0 then
        Continue                           // new in an earlier build and never called: nothing jumps there
      else
        Wanted.Add(Pointer(S));
    end;
    if FReport.Refused.Count > 0 then Exit;
    if Wanted.Count = 0 then
    begin
      Result := True;
      Exit;
    end;
    for I := 0 to Wanted.Count - 1 do
      AddChunk(Integer(Wanted[I]), OldEntryOf(Integer(Wanted[I])));
  finally
    Wanted.Free;
    Units.Free;
  end;
  Changed := FChunks.Count;
  I := 0;
  while (I < FChunks.Count) and (FReport.Refused.Count = 0) do
  begin
    Prepare(FChunks[I]);
    Inc(I);
  end;
  if FReport.Refused.Count > 0 then Exit;
  if not ThreadsAllow then Exit;
  { the program's code is the build the table says: each entry as that build has it - the bytes of an address the
    loader relocated aside -, or a JMP an earlier Apply wrote; a routine of the running build has room for the JMP
    before the next symbol (the padding after a short routine is never run) }
  for I := 0 to Changed - 1 do
  begin
    C := FChunks[I];
    O := FOld.FindOcc(FNew.Syms[C.Sym].Name, FNew.Syms[C.Sym].Occ);
    if not FProcess.ReadMem(C.OldEntry, Check, 5) then
      Fail(Format('%s: its code cannot be read', [FNew.Syms[C.Sym].Name]))
    else if (Check[0] <> $E9) and (O >= 0) and FOld.HasBytes(FOld.Syms[O].Rva, 5) and
       not SameEntry(FOld.Syms[O].Rva, Check) then
      Fail(Format('%s: the program''s code is not the build it was started with', [FNew.Syms[C.Sym].Name]));
    if (O >= 0) and (FOldBase + FOld.Syms[O].Rva = C.OldEntry) then
    begin
      R := FOld.NextSym(O);
      if (R <= High(FOld.Syms)) and (FOld.SecOf(FOld.Syms[R].Rva) = FOld.SecOf(FOld.Syms[O].Rva)) and
         (FOld.Syms[R].Rva - FOld.Syms[O].Rva < 5) then
        Fail(Format('%s: its code is shorter than the jump to its new code (5 bytes)', [FNew.Syms[C.Sym].Name]));
    end;
  end;
  if FReport.Refused.Count > 0 then Exit;
  { the five bytes of each changed entry before its jump: as the build made them (an earlier jump's own) }
  SetLength(Entries, Changed);
  for I := 0 to Changed - 1 do
  begin
    SetLength(Entries[I], 5);
    FProcess.ReadMem(PChunk(FChunks[I]).OldEntry, Entries[I][1], 5);
    for O := 0 to High(FTable.Jumps) do
      if FTable.Jumps[O] = PChunk(FChunks[I]).OldEntry then Entries[I] := FTable.JumpCode[O];
  end;
  { the code each changed routine had until now (before the table learns of the new copies) }
  SetLength(Ranges, Changed);
  for I := 0 to Changed - 1 do
    if not OldRange(FChunks[I], Ranges[I].Lo, Ranges[I].Hi) then
    begin
      Ranges[I].Lo := 0;
      Ranges[I].Hi := 0;
    end;
  { the copies, the slots and stubs, then the jumps }
  for I := 0 to FChunks.Count - 1 do
  begin
    C := FChunks[I];
    if not FProcess.WriteCode(C.Alloc, C.Code[1], Length(C.Code)) then
    begin
      Fail(Format('%s: the copy cannot be written: %s', [FNew.Syms[C.Sym].Name, SysErrorMessage(GetLastError)]));
      Exit;
    end;
  end;
  for I := 0 to FExtras.Count - 1 do
    if not FProcess.WriteCode(PExtra(FExtras[I]).Addr, PExtra(FExtras[I]).Data[1], Length(PExtra(FExtras[I]).Data)) then
    begin
      Fail('an import''s slot cannot be written: ' + SysErrorMessage(GetLastError));
      Exit;
    end;
  { from here on the program has the new code: what the table says follows it }
  Img := FNew;
  FTable.Images.Add(Img);
  FNew := nil;
  for I := 0 to FChunks.Count - 1 do
  begin
    C := FChunks[I];
    if I < Changed then
    begin
      Jmp.Op := $E9;
      Jmp.Rel := C.Alloc + (C.Entry - C.Start) - (C.OldEntry + 5);
      if not FProcess.WriteJump(C.OldEntry, Jmp, 5) then
      begin
        Fail(Format('%s: its entry cannot be written: %s', [Img.Syms[C.Sym].Name, SysErrorMessage(GetLastError)]));
        Continue;
      end;
      SetLength(FTable.Jumps, Length(FTable.Jumps) + 1);
      FTable.Jumps[High(FTable.Jumps)] := C.OldEntry;
      SetLength(FTable.JumpCode, Length(FTable.Jumps));
      FTable.JumpCode[High(FTable.JumpCode)] := Entries[I];
      if Ranges[I].Hi > Ranges[I].Lo then
      begin
        SetLength(FTable.Replaced, Length(FTable.Replaced) + 1);
        FTable.Replaced[High(FTable.Replaced)].Lo := Ranges[I].Lo;
        FTable.Replaced[High(FTable.Replaced)].Hi := Ranges[I].Hi;
      end;
      FReport.Applied.Add(Img.Syms[C.Sym].Name);
    end
    else
      FKnown.Values[Img.SymKey(C.Sym)] := IntToHex(C.Alloc + C.Entry - C.Start, 8);
    SetLength(FTable.Copies, Length(FTable.Copies) + 1);
    with FTable.Copies[High(FTable.Copies)] do
    begin
      Name := Img.Syms[C.Sym].Name;
      Occ := Img.Syms[C.Sym].Occ;
      Addr := C.Alloc;
      Size := Length(C.Code);
      Entry := C.Alloc + C.Entry - C.Start;
      if I < Changed then OldEntry := C.OldEntry else OldEntry := 0;
      NewStart := C.Start;
      Build := FTable.Images.Count - 1;
    end;
  end;
  FTable.Known.Assign(FKnown);
  FTable.RoomNext := FRoomNext;
  Result := FReport.Refused.Count = 0;
end;

function ApplyPatch(Table: TPatchTable; Process: TPatchProcess; const OldExe, NewExe, NewMap: string;
  Report: TPatchReport): Boolean;
var
  P: TPatcher;
begin
  Report.Clear;
  P := TPatcher.Create(Table, Process, Report);
  try
    try
      Result := P.Apply(OldExe, NewExe, NewMap);
    except
      on E: Exception do
      begin
        Report.Refused.Add(E.Message);
        Result := False;
      end;
    end;
  finally
    P.Free;
  end;
  if Report.Refused.Count > 0 then Result := False;
end;

end.
