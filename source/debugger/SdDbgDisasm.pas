{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdDbgDisasm;

{ D6 Studio debugger - IA-32 and x64 instruction decoder.

  DecodeInstr gives the length and control-flow classification of the
  instruction at a code pointer (needed for source stepping); DisasmInstr
  additionally renders it as text in the style of the Delphi CPU view.
  DecodeInstr64 / DisasmInstr64 do the same for x64 code, through one
  decoder in its 64-bit mode. }

interface

type
  TInstrKind = (ikNormal, ikCall, ikJmp, ikJcc, ikRet, ikInt3, ikInvalid);

  TInstrInfo = record
    Len: Integer;            // total length in bytes (0 when undecodable)
    Kind: TInstrKind;
    HasTarget: Boolean;      // direct branch: Target is valid
    Target: Int64;           // an address of either machine
    Indirect: Boolean;       // call/jmp through register or memory
    RepPrefix: Boolean;      // F2/F3 prefix present
    IsString: Boolean;       // MOVS/CMPS/STOS/LODS/SCAS/INS/OUTS
    ModRM: Byte;
    HasSIB: Boolean;
    SIB: Byte;
    Disp: Integer;
    DispSize: Integer;
  end;

{ Decodes one instruction. Code points to Avail readable bytes located at Addr. }
function DecodeInstr(Code: Pointer; Avail: Integer; Addr: Cardinal; out Info: TInstrInfo): Boolean;

{ Decodes one x64 instruction (a 64-bit program's code) as DecodeInstr does: its length and control flow, a relative
  branch's target; ModRM, SIB and the displacement as found (a RIP-relative operand's displacement in Disp). REX, the
  legacy prefixes, VEX and EVEX are taken }
function DecodeInstr64(Code: Pointer; Avail: Integer; Addr: Int64; out Info: TInstrInfo): Boolean;

{ Decodes and formats one instruction; returns its length (0 if undecodable). }
function DisasmInstr(Code: Pointer; Avail: Integer; Addr: Cardinal; out Text: string): Integer;

{ The same for an x64 instruction: 64-bit registers, R8 - R15, a RIP-relative operand as the address it names }
function DisasmInstr64(Code: Pointer; Avail: Integer; Addr: Int64; out Text: string): Integer;
{ the machine number (0 .. 15) of the general register Name names in the text of DisasmInstr / DisasmInstr64, any
  of its sizes (rax, eax, ax, al, ah; r8, r8d, r8w, r8b; spl ...); -1: none }
function RegisterOfName(const Name: string): Integer;
{ the 64-bit name of the general register of machine number N (0 .. 15): rax ... r15 }
function Register64Name(N: Integer): string;

implementation

uses
  SysUtils;

type
  PByteArr = ^TByteArr;
  TByteArr = array[0..65535] of Byte;

const
  Reg32: array[0..7] of string = ('eax', 'ecx', 'edx', 'ebx', 'esp', 'ebp', 'esi', 'edi');
  Reg16: array[0..7] of string = ('ax', 'cx', 'dx', 'bx', 'sp', 'bp', 'si', 'di');
  Reg8: array[0..7] of string = ('al', 'cl', 'dl', 'bl', 'ah', 'ch', 'dh', 'bh');
  SegNames: array[0..7] of string = ('es', 'cs', 'ss', 'ds', 'fs', 'gs', 'seg6', 'seg7');
  Cond: array[0..15] of string = ('o', 'no', 'b', 'nb', 'z', 'nz', 'be', 'nbe', 's', 'ns', 'p', 'np',
    'l', 'nl', 'le', 'nle');
  Arith: array[0..7] of string = ('add', 'or', 'adc', 'sbb', 'and', 'sub', 'xor', 'cmp');
  Shifts: array[0..7] of string = ('rol', 'ror', 'rcl', 'rcr', 'shl', 'shr', 'sal', 'sar');
  Grp3: array[0..7] of string = ('test', 'test', 'not', 'neg', 'mul', 'imul', 'div', 'idiv');
  Addr16: array[0..7] of string = ('bx+si', 'bx+di', 'bp+si', 'bp+di', 'si', 'di', 'bp', 'bx');
  RipMark = #1'rip'#1;
  { x64's: the registers 8 - 15 and the low bytes REX gives (spl ... dil) }
  Reg64: array[0..15] of string = ('rax', 'rcx', 'rdx', 'rbx', 'rsp', 'rbp', 'rsi', 'rdi', 'r8', 'r9', 'r10', 'r11',
    'r12', 'r13', 'r14', 'r15');
  Reg8Rex: array[0..7] of string = ('al', 'cl', 'dl', 'bl', 'spl', 'bpl', 'sil', 'dil');

type
  TOpSize = (osNone, osByte, osWord, osDword, osFword, osQword, osTbyte);

  TDecoder = class
    Code: PByteArr;
    Avail: Integer;
    Addr: Int64;
    P: Integer;
    Fail: Boolean;
    WantText: Boolean;
    OpSize16, AddrSize16: Boolean;
    SegPrefix: string;
    Rep: Byte;
    Lock: Boolean;
    Md, Rg, Rm: Byte;
    { x64 (Mode64): a REX prefix and its bits; RgX / RmX the registers its R and B bits extend (Rg / Rm stay the ModRM
      fields, an opcode's extension) }
    Mode64: Boolean;
    Addr32: Boolean;         // x64's 67 prefix: 32-bit addresses
    Rex: Byte;
    RexW, RexR, RexX, RexB: Boolean;
    RgX, RmX: Byte;
    Info: TInstrInfo;
    Text: string;
    function Fetch8: Byte;
    function Fetch16: Word;
    function Fetch32: Cardinal;
    function Fetch64: Int64;
    procedure ParseModRM;
    function ImmV: Cardinal;
    function HexB(V: Byte): string;
    function HexV(V: Cardinal): string;
    function HexAddr(V: Int64): string;
    { a relative branch's target: wrapped to 32 bits for x86 }
    function RelTarget(Rel: Integer): Int64;
    { the register in an opcode's low bits (push r, mov r, imm ...), REX.B extending it }
    function OpReg(Op: Byte): Byte;
    function Reg8N(R: Byte): string;
    function Reg16N(R: Byte): string;
    function Reg32N(R: Byte): string;
    function RegV(R: Byte): string;
    function RegName(R: Byte; Size: TOpSize): string;
    function MemText(Size: TOpSize): string;
    function RMText(Size: TOpSize): string;
    function VSize: TOpSize;
    { the operand size of movzx / movsx's destination: 32 or 64 bits }
    function VSizeNo16: TOpSize;
    { push and pop's: 64 bits by default on x64 }
    function StackSize: TOpSize;
    { an instruction x64 lacks: no length, as DecodeInstr64 has none for it }
    procedure Invalid64;
    procedure DecodeVex(Op: Byte);
    { the opcodes x64 decodes otherwise than x86; False: x86's decoding holds }
    function Run64(Op: Byte): Boolean;
    { a string instruction's size letter: b is the caller's }
    function StrSuffix: string;
    procedure Emit(const Mn: string; const Ops: string);
    procedure DecodeFPU(Op: Byte);
    { the text of an SSE / SSE2 instruction of the 0F map whose ModRM is parsed (its prefix 66, F3 or F2 choosing
      the form); False: none of them }
    function SseText(Op: Byte): Boolean;
    procedure DecodeTwoByte;
    procedure Run;
  end;

function TDecoder.Fetch8: Byte;
begin
  if P < Avail then
  begin
    Result := Code^[P];
    Inc(P);
  end
  else
  begin
    Fail := True;
    Result := 0;
  end;
end;

function TDecoder.Fetch16: Word;
var
  A, B: Byte;
begin
  A := Fetch8;
  B := Fetch8;
  Result := A or (Word(B) shl 8);
end;

function TDecoder.Fetch32: Cardinal;
var
  A, B: Word;
begin
  A := Fetch16;
  B := Fetch16;
  Result := A or (Cardinal(B) shl 16);
end;

function TDecoder.Fetch64: Int64;
var
  Lo, Hi: Cardinal;
begin
  Lo := Fetch32;
  Hi := Fetch32;
  Result := Int64(Lo) or (Int64(Hi) shl 32);
end;

function TDecoder.RelTarget(Rel: Integer): Int64;
begin
  Result := Addr + P + Rel;
  if not Mode64 then Result := Result and $FFFFFFFF;
end;

function TDecoder.OpReg(Op: Byte): Byte;
begin
  Result := Op and 7;
  if RexB then Inc(Result, 8);
end;

function TDecoder.Reg8N(R: Byte): string;
begin
  if R >= 8 then Result := Reg64[R] + 'b'
  else if Rex <> 0 then Result := Reg8Rex[R]
  else Result := Reg8[R];
end;

function TDecoder.Reg16N(R: Byte): string;
begin
  if R >= 8 then Result := Reg64[R] + 'w' else Result := Reg16[R];
end;

function TDecoder.Reg32N(R: Byte): string;
begin
  if R >= 8 then Result := Reg64[R] + 'd' else Result := Reg32[R];
end;

procedure TDecoder.ParseModRM;
begin
  Info.ModRM := Fetch8;
  Md := Info.ModRM shr 6;
  Rg := (Info.ModRM shr 3) and 7;
  Rm := Info.ModRM and 7;
  RgX := Rg;
  RmX := Rm;
  if RexR then Inc(RgX, 8);
  if RexB then Inc(RmX, 8);
  Info.Disp := 0;
  Info.DispSize := 0;
  if Md = 3 then Exit;
  if AddrSize16 then
  begin
    if ((Md = 0) and (Rm = 6)) or (Md = 2) then
    begin
      Info.Disp := SmallInt(Fetch16);
      Info.DispSize := 2;
    end
    else if Md = 1 then
    begin
      Info.Disp := ShortInt(Fetch8);
      Info.DispSize := 1;
    end;
  end
  else
  begin
    if Rm = 4 then
    begin
      Info.SIB := Fetch8;
      Info.HasSIB := True;
    end;
    if Md = 0 then
    begin
      if (Rm = 5) or (Info.HasSIB and ((Info.SIB and 7) = 5)) then
      begin
        Info.Disp := Integer(Fetch32);
        Info.DispSize := 4;
      end;
    end
    else if Md = 1 then
    begin
      Info.Disp := ShortInt(Fetch8);
      Info.DispSize := 1;
    end
    else
    begin
      Info.Disp := Integer(Fetch32);
      Info.DispSize := 4;
    end;
  end;
end;

function TDecoder.ImmV: Cardinal;
begin
  if OpSize16 then
    Result := Fetch16
  else
    Result := Fetch32;
end;

function TDecoder.HexB(V: Byte): string;
begin
  Result := '$' + IntToHex(V, 2);
end;

function TDecoder.HexV(V: Cardinal): string;
begin
  if RexW then
    Result := '$' + IntToHex(Int64(Integer(V)), 16)   // a 64-bit operand's immediate, sign-extended
  else if OpSize16 then
    Result := '$' + IntToHex(V and $FFFF, 4)
  else
    Result := '$' + IntToHex(V, 8);
end;

function TDecoder.HexAddr(V: Int64): string;
begin
  if Mode64 then Result := '$' + IntToHex(V, 16) else Result := '$' + IntToHex(V, 8);
end;

function TDecoder.VSize: TOpSize;
begin
  if RexW then Result := osQword
  else if OpSize16 then Result := osWord
  else Result := osDword;
end;

function TDecoder.VSizeNo16: TOpSize;
begin
  if RexW then Result := osQword else Result := osDword;
end;

function TDecoder.StackSize: TOpSize;
begin
  if OpSize16 then Result := osWord
  else if Mode64 then Result := osQword
  else Result := osDword;
end;

{ R: a register number of 0 - 15 (an x86 program's 0 - 7) }
function TDecoder.RegV(R: Byte): string;
begin
  if RexW then Result := Reg64[R and 15]
  else if OpSize16 then Result := Reg16N(R and 15)
  else Result := Reg32N(R and 15);
end;

function TDecoder.RegName(R: Byte; Size: TOpSize): string;
begin
  case Size of
    osByte: Result := Reg8N(R and 15);
    osWord: Result := Reg16N(R and 15);
    osQword: Result := Reg64[R and 15];
  else
    Result := Reg32N(R and 15);
  end;
end;

function TDecoder.MemText(Size: TOpSize): string;
var
  S: string;
  Base, Index, Scale: Integer;
  HasBase: Boolean;
begin
  S := '';
  if AddrSize16 then
  begin
    if (Md = 0) and (Rm = 6) then
      S := '$' + IntToHex(Info.Disp and $FFFF, 4)
    else
    begin
      S := Addr16[Rm];
      if Info.DispSize > 0 then
      begin
        if Info.Disp < 0 then
          S := S + '-$' + IntToHex(-Info.Disp, 2)
        else
          S := S + '+$' + IntToHex(Info.Disp, 2);
      end;
    end;
  end
  else if Mode64 and not Info.HasSIB and (Md = 0) and (Rm = 5) then
    { RIP-relative: the address it names is the end of the instruction plus the displacement; an immediate may still
      follow, so Run puts the address in for RipMark once the instruction's length is known }
    S := 'rel ' + RipMark
  else
  begin
    HasBase := True;
    Index := -1;
    Scale := 1;
    if Info.HasSIB then
    begin
      Base := Info.SIB and 7;
      Index := (Info.SIB shr 3) and 7;
      Scale := 1 shl (Info.SIB shr 6);
      if RexX then Inc(Index, 8);
      if Index = 4 then Index := -1;
      if (Base = 5) and (Md = 0) then HasBase := False;
    end
    else
    begin
      Base := Rm;
      if (Md = 0) and (Rm = 5) then HasBase := False;
    end;
    if RexB then Inc(Base, 8);
    if Mode64 then
    begin
      if HasBase then
        if Addr32 then S := Reg32N(Base) else S := Reg64[Base];
      if Index >= 0 then
      begin
        if S <> '' then S := S + '+';
        if Addr32 then S := S + Reg32N(Index) else S := S + Reg64[Index];
        if Scale > 1 then S := S + '*' + IntToStr(Scale);
      end;
    end
    else
    begin
      if HasBase then S := Reg32[Base];
      if Index >= 0 then
      begin
        if S <> '' then S := S + '+';
        S := S + Reg32[Index];
        if Scale > 1 then S := S + '*' + IntToStr(Scale);
      end;
    end;
    if Info.DispSize > 0 then
    begin
      if S = '' then
        S := '$' + IntToHex(Cardinal(Info.Disp), 8)
      else if Info.Disp < 0 then
      begin
        if Info.DispSize = 1 then
          S := S + '-$' + IntToHex(-Info.Disp, 2)
        else
          S := S + '-$' + IntToHex(Cardinal(-Info.Disp), 8);
      end
      else if Info.DispSize = 1 then
        S := S + '+$' + IntToHex(Info.Disp, 2)
      else
        S := S + '+$' + IntToHex(Cardinal(Info.Disp), 8);
    end;
  end;
  S := '[' + S + ']';
  if SegPrefix <> '' then S := SegPrefix + ':' + S;
  case Size of
    osByte: Result := 'byte ptr ' + S;
    osWord: Result := 'word ptr ' + S;
    osDword: Result := 'dword ptr ' + S;
    osFword: Result := 'fword ptr ' + S;
    osQword: Result := 'qword ptr ' + S;
    osTbyte: Result := 'tbyte ptr ' + S;
  else
    Result := S;
  end;
end;

function TDecoder.RMText(Size: TOpSize): string;
begin
  if Md = 3 then
    Result := RegName(RmX, Size)
  else
    Result := MemText(Size);
end;

procedure TDecoder.Invalid64;
begin
  Fail := True;
end;

{ VEX (C4, C5) and EVEX (62) on x64: the opcode map from the prefix, a ModRM after the opcode, an immediate byte in
  map 3; shown by its bytes }
procedure TDecoder.DecodeVex(Op: Byte);
var
  Map: Byte;
  I, Start: Integer;
  S: string;
begin
  Start := P - 1;
  case Op of
    $C5: begin Map := 1; Fetch8; end;
    $C4: begin Map := Fetch8 and $1F; Fetch8; end;
  else
    begin Map := Fetch8 and 3; Fetch8; Fetch8; end;
  end;
  Fetch8;
  ParseModRM;
  if Map = 3 then Fetch8;
  if WantText and not Fail then
  begin
    S := '';
    for I := Start to P - 1 do
    begin
      if S <> '' then S := S + ',';
      S := S + HexB(Code^[I]);
    end;
    Emit('db', S);
  end;
end;

procedure TDecoder.Emit(const Mn: string; const Ops: string);
begin
  if not WantText then Exit;
  Text := Mn;
  if Lock then Text := 'lock ' + Text;
  if Ops <> '' then Text := Text + ' ' + Ops;
end;

procedure TDecoder.DecodeFPU(Op: Byte);
const
  D8Names: array[0..7] of string = ('fadd', 'fmul', 'fcom', 'fcomp', 'fsub', 'fsubr', 'fdiv', 'fdivr');
  D9Mem: array[0..7] of string = ('fld', '?', 'fst', 'fstp', 'fldenv', 'fldcw', 'fnstenv', 'fnstcw');
  DAMem: array[0..7] of string = ('fiadd', 'fimul', 'ficom', 'ficomp', 'fisub', 'fisubr', 'fidiv', 'fidivr');
  DBMem: array[0..7] of string = ('fild', 'fisttp', 'fist', 'fistp', '?', 'fld', '?', 'fstp');
  DDMem: array[0..7] of string = ('fld', 'fisttp', 'fst', 'fstp', 'frstor', '?', 'fnsave', 'fnstsw');
  DFMem: array[0..7] of string = ('fild', 'fisttp', 'fist', 'fistp', 'fbld', 'fild', 'fbstp', 'fistp');
  D9E0: array[0..31] of string = ('fchs', 'fabs', '?', '?', 'ftst', 'fxam', '?', '?',
    'fld1', 'fldl2t', 'fldl2e', 'fldpi', 'fldlg2', 'fldln2', 'fldz', '?',
    'f2xm1', 'fyl2x', 'fptan', 'fpatan', 'fxtract', 'fprem1', 'fdecstp', 'fincstp',
    'fprem', 'fyl2xp1', 'fsqrt', 'fsincos', 'frndint', 'fscale', 'fsin', 'fcos');
  DEReg: array[0..7] of string = ('faddp', 'fmulp', '?', 'fcompp', 'fsubrp', 'fsubp', 'fdivrp', 'fdivp');
  DCReg: array[0..7] of string = ('fadd', 'fmul', 'fcom', 'fcomp', 'fsubr', 'fsub', 'fdivr', 'fdiv');
  DAReg: array[0..7] of string = ('fcmovb', 'fcmove', 'fcmovbe', 'fcmovu', '?', 'fucompp', '?', '?');
  DBReg: array[0..7] of string = ('fcmovnb', 'fcmovne', 'fcmovnbe', 'fcmovnu', '?', 'fucomi', 'fcomi', '?');
  DDReg: array[0..7] of string = ('ffree', '?', 'fst', 'fstp', 'fucom', 'fucomp', '?', '?');
  DFReg: array[0..7] of string = ('ffreep', '?', '?', '?', 'fnstsw', 'fucomip', 'fcomip', '?');
var
  STi: string;
begin
  ParseModRM;
  if not WantText then Exit;
  STi := 'st(' + IntToStr(Rm) + ')';
  if Md <> 3 then
  begin
    case Op of
      $D8: Emit(D8Names[Rg], MemText(osDword));
      $D9:
        if Rg in [0, 2, 3] then
          Emit(D9Mem[Rg], MemText(osDword))
        else if Rg in [5, 7] then
          Emit(D9Mem[Rg], MemText(osWord))
        else
          Emit(D9Mem[Rg], MemText(osNone));
      $DA: Emit(DAMem[Rg], MemText(osDword));
      $DB:
        if Rg in [5, 7] then
          Emit(DBMem[Rg], MemText(osTbyte))
        else
          Emit(DBMem[Rg], MemText(osDword));
      $DC: Emit(D8Names[Rg], MemText(osQword));
      $DD:
        if Rg in [0, 1, 2, 3] then
          Emit(DDMem[Rg], MemText(osQword))
        else if Rg = 7 then
          Emit(DDMem[Rg], MemText(osWord))
        else
          Emit(DDMem[Rg], MemText(osNone));
      $DE: Emit(DAMem[Rg], MemText(osWord));
      $DF:
        if Rg in [0, 1, 2, 3] then
          Emit(DFMem[Rg], MemText(osWord))
        else if Rg in [5, 7] then
          Emit(DFMem[Rg], MemText(osQword))
        else
          Emit(DFMem[Rg], MemText(osTbyte));
    end;
    Exit;
  end;
  case Op of
    $D8: Emit(D8Names[Rg], 'st,' + STi);
    $D9:
      case Rg of
        0: Emit('fld', STi);
        1: Emit('fxch', STi);
        2: Emit('fnop', '');
        4..7: Emit(D9E0[Info.ModRM - $E0], '');
      else
        Emit('fpu', HexB(Op) + ',' + HexB(Info.ModRM));
      end;
    $DA: Emit(DAReg[Rg], 'st,' + STi);
    $DB:
      if Info.ModRM = $E2 then
        Emit('fnclex', '')
      else if Info.ModRM = $E3 then
        Emit('fninit', '')
      else
        Emit(DBReg[Rg], 'st,' + STi);
    $DC: Emit(DCReg[Rg], STi + ',st');
    $DD: Emit(DDReg[Rg], STi);
    $DE:
      if Info.ModRM = $D9 then
        Emit('fcompp', '')
      else
        Emit(DEReg[Rg], STi + ',st');
    $DF:
      if Info.ModRM = $E0 then
        Emit('fnstsw', 'ax')
      else
        Emit(DFReg[Rg], 'st,' + STi);
  end;
end;

function TDecoder.SseText(Op: Byte): Boolean;
const
  SseArith: array[$51..$5F] of string = ('sqrt', '', '', 'and', 'andn', 'or', 'xor', 'add', 'mul', '', '', 'sub',
    'min', 'div', 'max');
var
  Pf: Integer;              // the form: 0 none, 1 66, 2 F3, 3 F2
  X, R: string;

  { xmm register N }
  function Xmm(N: Byte): string;
  begin
    Result := 'xmm' + IntToStr(N);
  end;

  { the ModRM operand: an XMM register, or memory of Size }
  function XRM(Size: TOpSize): string;
  begin
    if Md = 3 then Result := Xmm(RmX) else Result := MemText(Size);
  end;

  { a scalar's size: a single's dword, a double's qword, a packed one none (16 bytes) }
  function ElemSize: TOpSize;
  begin
    case Pf of
      2: Result := osDword;
      3: Result := osQword;
    else
      Result := osNone;
    end;
  end;

  function Suffix: string;
  begin
    case Pf of
      1: Result := 'pd';
      2: Result := 'ss';
      3: Result := 'sd';
    else
      Result := 'ps';
    end;
  end;

  { a general register of 32 bits, 64 with REX.W }
  function GReg(N: Byte): string;
  begin
    if RexW then Result := RegName(N, osQword) else Result := RegName(N, osDword);
  end;

  function GRM: string;
  begin
    if RexW then Result := RMText(osQword) else Result := RMText(osDword);
  end;

begin
  Result := True;
  if Rep = $F3 then Pf := 2
  else if Rep = $F2 then Pf := 3
  else if OpSize16 then Pf := 1
  else Pf := 0;
  X := Xmm(RgX);
  case Op of
    $10, $11:
      begin
        case Pf of
          1: R := 'movupd';
          2: R := 'movss';
          3: R := 'movsd';
        else
          R := 'movups';
        end;
        if Op = $10 then Emit(R, X + ',' + XRM(ElemSize)) else Emit(R, XRM(ElemSize) + ',' + X);
      end;
    $12, $13, $16, $17:
      begin
        if Op in [$12, $13] then R := 'movl' else R := 'movh';
        if Pf = 1 then R := R + 'pd' else R := R + 'ps';
        if Op in [$12, $16] then Emit(R, X + ',' + XRM(osQword)) else Emit(R, XRM(osQword) + ',' + X);
      end;
    $14, $15:
      begin
        if Op = $14 then R := 'unpckl' else R := 'unpckh';
        if Pf = 1 then R := R + 'pd' else R := R + 'ps';
        Emit(R, X + ',' + XRM(osNone));
      end;
    $28, $29:
      begin
        if Pf = 1 then R := 'movapd' else R := 'movaps';
        if Op = $28 then Emit(R, X + ',' + XRM(osNone)) else Emit(R, XRM(osNone) + ',' + X);
      end;
    $2A:
      if Pf in [2, 3] then Emit('cvtsi2' + Suffix, X + ',' + GRM)
      else Result := False;
    $2C, $2D:
      if Pf in [2, 3] then
      begin
        if Op = $2C then R := 'cvtt' else R := 'cvt';
        Emit(R + Suffix + '2si', GReg(RgX) + ',' + XRM(ElemSize));
      end
      else
        Result := False;
    $2E, $2F:
      begin
        if Op = $2E then R := 'ucomis' else R := 'comis';
        if Pf = 1 then R := R + 'd' else R := R + 's';
        if Pf = 1 then Emit(R, X + ',' + XRM(osQword)) else Emit(R, X + ',' + XRM(osDword));
      end;
    $51, $54..$59, $5C..$5F:
      if (Op in [$54..$57]) and (Pf >= 2) then Result := False
      else Emit(SseArith[Op] + Suffix, X + ',' + XRM(ElemSize));
    $5A:
      begin
        case Pf of
          1: R := 'cvtpd2ps';
          2: R := 'cvtss2sd';
          3: R := 'cvtsd2ss';
        else
          R := 'cvtps2pd';
        end;
        Emit(R, X + ',' + XRM(ElemSize));
      end;
    $5B:
      begin
        case Pf of
          1: R := 'cvtps2dq';
          2: R := 'cvttps2dq';
        else
          R := 'cvtdq2ps';
        end;
        Emit(R, X + ',' + XRM(osNone));
      end;
    $6E:
      if Pf = 1 then
      begin
        if RexW then R := 'movq' else R := 'movd';
        Emit(R, X + ',' + GRM);
      end
      else
        Result := False;
    $7E:
      if Pf = 1 then
      begin
        if RexW then R := 'movq' else R := 'movd';
        Emit(R, GRM + ',' + X);
      end
      else if Pf = 2 then
        Emit('movq', X + ',' + XRM(osQword))
      else
        Result := False;
    $D6:
      if Pf = 1 then Emit('movq', XRM(osQword) + ',' + X) else Result := False;
    $6F, $7F:
      if Pf in [1, 2] then
      begin
        if Pf = 1 then R := 'movdqa' else R := 'movdqu';
        if Op = $6F then Emit(R, X + ',' + XRM(osNone)) else Emit(R, XRM(osNone) + ',' + X);
      end
      else
        Result := False;
    $D4, $DB, $EB, $EF, $FA, $FB, $FE:
      if Pf = 1 then
      begin
        case Op of
          $D4: R := 'paddq';
          $DB: R := 'pand';
          $EB: R := 'por';
          $EF: R := 'pxor';
          $FA: R := 'psubd';
          $FB: R := 'psubq';
        else
          R := 'paddd';
        end;
        Emit(R, X + ',' + XRM(osNone));
      end
      else
        Result := False;
    $E6:
      begin
        case Pf of
          1: R := 'cvttpd2dq';
          2: R := 'cvtdq2pd';
          3: R := 'cvtpd2dq';
        else
          R := '';
        end;
        if R = '' then Result := False else Emit(R, X + ',' + XRM(osNone));
      end;
  else
    Result := False;
  end;
end;

procedure TDecoder.DecodeTwoByte;
var
  Op: Byte;
  Rel: Integer;
  Imm: Byte;
begin
  Op := Fetch8;
  case Op of
    $80..$8F:
      begin
        if OpSize16 and not Mode64 then Rel := SmallInt(Fetch16) else Rel := Integer(Fetch32);
        Info.Kind := ikJcc;
        Info.HasTarget := True;
        Info.Target := RelTarget(Rel);
        Emit('j' + Cond[Op and 15], HexAddr(Info.Target));
      end;
    $05: Emit('syscall', '');
    $06: Emit('clts', '');
    $07: Emit('sysret', '');
    $08: Emit('invd', '');
    $09: Emit('wbinvd', '');
    $0B: Emit('ud2', '');
    $0E: Emit('femms', '');
    $30: Emit('wrmsr', '');
    $31: Emit('rdtsc', '');
    $32: Emit('rdmsr', '');
    $33: Emit('rdpmc', '');
    $34: Emit('sysenter', '');
    $35: Emit('sysexit', '');
    $37: Emit('getsec', '');
    $77: Emit('emms', '');
    $A0: Emit('push', 'fs');
    $A1: Emit('pop', 'fs');
    $A2: Emit('cpuid', '');
    $A8: Emit('push', 'gs');
    $A9: Emit('pop', 'gs');
    $AA: Emit('rsm', '');
    $C8..$CF: if RexW then Emit('bswap', Reg64[OpReg(Op)]) else Emit('bswap', Reg32N(OpReg(Op)));
    $40..$4F:
      begin
        ParseModRM;
        Emit('cmov' + Cond[Op and 15], RegV(RgX) + ',' + RMText(VSize));
      end;
    $90..$9F:
      begin
        ParseModRM;
        Emit('set' + Cond[Op and 15], RMText(osByte));
      end;
    $A3, $AB, $B3, $BB:
      begin
        ParseModRM;
        case Op of
          $A3: Emit('bt', RMText(VSize) + ',' + RegV(RgX));
          $AB: Emit('bts', RMText(VSize) + ',' + RegV(RgX));
          $B3: Emit('btr', RMText(VSize) + ',' + RegV(RgX));
          $BB: Emit('btc', RMText(VSize) + ',' + RegV(RgX));
        end;
      end;
    $A4, $AC:
      begin
        ParseModRM;
        Imm := Fetch8;
        if Op = $A4 then
          Emit('shld', RMText(VSize) + ',' + RegV(RgX) + ',' + HexB(Imm))
        else
          Emit('shrd', RMText(VSize) + ',' + RegV(RgX) + ',' + HexB(Imm));
      end;
    $A5, $AD:
      begin
        ParseModRM;
        if Op = $A5 then
          Emit('shld', RMText(VSize) + ',' + RegV(RgX) + ',cl')
        else
          Emit('shrd', RMText(VSize) + ',' + RegV(RgX) + ',cl');
      end;
    $AF:
      begin
        ParseModRM;
        Emit('imul', RegV(RgX) + ',' + RMText(VSize));
      end;
    $B0, $B1:
      begin
        ParseModRM;
        if Op = $B0 then
          Emit('cmpxchg', RMText(osByte) + ',' + Reg8N(RgX))
        else
          Emit('cmpxchg', RMText(VSize) + ',' + RegV(RgX));
      end;
    $B6, $B7, $BE, $BF:
      begin
        ParseModRM;
        case Op of
          $B6: Emit('movzx', RegV(RgX) + ',' + RMText(osByte));
          $B7: Emit('movzx', RegName(RgX, VSizeNo16) + ',' + RMText(osWord));
          $BE: Emit('movsx', RegV(RgX) + ',' + RMText(osByte));
          $BF: Emit('movsx', RegName(RgX, VSizeNo16) + ',' + RMText(osWord));
        end;
      end;
    $BA:
      begin
        ParseModRM;
        Imm := Fetch8;
        case Rg of
          4: Emit('bt', RMText(VSize) + ',' + HexB(Imm));
          5: Emit('bts', RMText(VSize) + ',' + HexB(Imm));
          6: Emit('btr', RMText(VSize) + ',' + HexB(Imm));
          7: Emit('btc', RMText(VSize) + ',' + HexB(Imm));
        else
          Emit('db', '$0F,$BA');
        end;
      end;
    $BC, $BD:
      begin
        ParseModRM;
        if Op = $BC then
          Emit('bsf', RegV(RgX) + ',' + RMText(VSize))
        else
          Emit('bsr', RegV(RgX) + ',' + RMText(VSize));
      end;
    $C0, $C1:
      begin
        ParseModRM;
        if Op = $C0 then
          Emit('xadd', RMText(osByte) + ',' + Reg8N(RgX))
        else
          Emit('xadd', RMText(VSize) + ',' + RegV(RgX));
      end;
    $70, $71, $72, $73, $C2, $C4, $C5, $C6, $0F:
      begin
        // MMX/SSE forms with ModRM + imm8
        ParseModRM;
        Imm := Fetch8;
        Emit('db', '$0F,' + HexB(Op) + ',...,' + HexB(Imm));
      end;
    $38:
      begin
        Fetch8;
        ParseModRM;
        Emit('db', '$0F,$38,...');
      end;
    $3A:
      begin
        Fetch8;
        ParseModRM;
        Fetch8;
        Emit('db', '$0F,$3A,...');
      end;
  else
    // everything else in the 0F map takes a ModRM byte and no immediate
    ParseModRM;
    if WantText and not SseText(Op) then
    begin
      case Op of
        $00: Emit('grp6', RMText(osWord));
        $01: Emit('grp7', RMText(osNone));
        $1F: Emit('nop', RMText(VSize));
        $C7: if RexW then Emit('cmpxchg16b', RMText(osNone)) else Emit('cmpxchg8b', RMText(osQword));
      else
        Emit('db', '$0F,' + HexB(Op) + ',' + HexB(Info.ModRM));
      end;
    end;
  end;
end;

function TDecoder.StrSuffix: string;
begin
  if RexW then Result := 'q'
  else if OpSize16 then Result := 'w'
  else Result := 'd';
end;

function TDecoder.Run64(Op: Byte): Boolean;
var
  Rel: Integer;
  S: string;
  V: Int64;
begin
  Result := True;
  case Op of
    $06, $07, $0E, $16, $17, $1E, $1F, $27, $2F, $37, $3F, $60, $61, $82, $9A, $CE, $D4, $D5, $D6, $EA:
      Invalid64;
    $C4, $C5, $62: DecodeVex(Op);
    $50..$57: Emit('push', RegName(OpReg(Op), StackSize));
    $58..$5F: Emit('pop', RegName(OpReg(Op), StackSize));
    $63: begin ParseModRM; Emit('movsxd', RegV(RgX) + ',' + RMText(osDword)); end;
    $8F: begin ParseModRM; Emit('pop', RMText(StackSize)); end;
    $90: if RexB then Emit('xchg', RegV(0) + ',' + RegV(OpReg(Op))) else Result := False;
    $98: if RexW then Emit('cdqe', '') else Result := False;
    $99: if RexW then Emit('cqo', '') else Result := False;
    $9C: if OpSize16 then Emit('pushf', '') else Emit('pushfq', '');
    $9D: if OpSize16 then Emit('popf', '') else Emit('popfq', '');
    $A0..$A3:
      begin
        if Addr32 then V := Fetch32 else V := Fetch64;
        S := '[' + HexAddr(V) + ']';
        if SegPrefix <> '' then S := SegPrefix + ':' + S;
        case Op of
          $A0: Emit('mov', 'al,' + S);
          $A1: Emit('mov', RegV(0) + ',' + S);
          $A2: Emit('mov', S + ',al');
          $A3: Emit('mov', S + ',' + RegV(0));
        end;
      end;
    $B8..$BF:
      if RexW then
      begin
        V := Fetch64;
        Emit('mov', Reg64[OpReg(Op)] + ',$' + IntToHex(V, 16));
      end
      else
        Result := False;
    $CF:
      begin
        Info.Kind := ikRet;
        if RexW then Emit('iretq', '') else Emit('iretd', '');
      end;
    $E3:
      begin
        Rel := ShortInt(Fetch8);
        Info.Kind := ikJcc;
        Info.HasTarget := True;
        Info.Target := RelTarget(Rel);
        if Addr32 then Emit('jecxz', HexAddr(Info.Target)) else Emit('jrcxz', HexAddr(Info.Target));
      end;
    $FF:
      begin
        ParseModRM;
        case Rg of
          0: Emit('inc', RMText(VSize));
          1: Emit('dec', RMText(VSize));
          2, 3:
            begin
              Info.Kind := ikCall;
              Info.Indirect := True;
              if Rg = 2 then Emit('call', RMText(osQword)) else Emit('call far', MemText(osTbyte));
            end;
          4, 5:
            begin
              Info.Kind := ikJmp;
              Info.Indirect := True;
              if Rg = 4 then Emit('jmp', RMText(osQword)) else Emit('jmp far', MemText(osTbyte));
            end;
          6: Emit('push', RMText(StackSize));
        else
          Emit('db', '$FF,' + HexB(Info.ModRM));
        end;
      end;
  else
    Result := False;
  end;
end;

procedure TDecoder.Run;
var
  Op, Imm8: Byte;
  ImmW: Word;
  Imm: Cardinal;
  Rel: Integer;
  Done: Boolean;
  Sz: TOpSize;
  S: string;
begin
  FillChar(Info, SizeOf(Info), 0);
  Text := '';
  P := 0;
  Fail := False;
  OpSize16 := False;
  AddrSize16 := False;
  Addr32 := False;
  Rex := 0;
  RexW := False;
  RexR := False;
  RexX := False;
  RexB := False;
  SegPrefix := '';
  Rep := 0;
  Lock := False;
  // prefixes
  Done := False;
  Op := 0;
  while not Done and not Fail and (P < 15) do
  begin
    Op := Fetch8;
    case Op of
      $F0: Lock := True;
      $F2, $F3:
        begin
          Rep := Op;
          Info.RepPrefix := True;
        end;
      $2E: SegPrefix := 'cs';
      $36: SegPrefix := 'ss';
      $3E: SegPrefix := 'ds';
      $26: SegPrefix := 'es';
      $64: SegPrefix := 'fs';
      $65: SegPrefix := 'gs';
      $66: OpSize16 := True;
      $67: if Mode64 then Addr32 := True else AddrSize16 := True;
    else
      Done := True;
    end;
  end;
  { x64: a REX prefix right before the opcode }
  if Done and not Fail and Mode64 and (Op in [$40..$4F]) then
  begin
    Rex := Op;
    RexW := Op and 8 <> 0;
    RexR := Op and 4 <> 0;
    RexX := Op and 2 <> 0;
    RexB := Op and 1 <> 0;
    Op := Fetch8;
    { a REX not right before the opcode is no instruction a compiler writes }
    if Op in [$40..$4F, $26, $2E, $36, $3E, $64..$67, $F0, $F2, $F3] then Fail := True;
  end;
  if Fail or not Done then
  begin
    Info.Kind := ikInvalid;
    Exit;
  end;
  if not (Mode64 and Run64(Op)) then
  case Op of
    $00..$3F:
      if (Op and 7) < 6 then
      begin
        S := Arith[(Op shr 3) and 7];
        case Op and 7 of
          0: begin ParseModRM; Emit(S, RMText(osByte) + ',' + Reg8N(RgX)); end;
          1: begin ParseModRM; Emit(S, RMText(VSize) + ',' + RegV(RgX)); end;
          2: begin ParseModRM; Emit(S, Reg8N(RgX) + ',' + RMText(osByte)); end;
          3: begin ParseModRM; Emit(S, RegV(RgX) + ',' + RMText(VSize)); end;
          4: begin Imm8 := Fetch8; Emit(S, 'al,' + HexB(Imm8)); end;
          5: begin Imm := ImmV; Emit(S, RegV(0) + ',' + HexV(Imm)); end;
        end;
      end
      else
        case Op of
          $06: Emit('push', 'es');
          $07: Emit('pop', 'es');
          $0E: Emit('push', 'cs');
          $0F: DecodeTwoByte;
          $16: Emit('push', 'ss');
          $17: Emit('pop', 'ss');
          $1E: Emit('push', 'ds');
          $1F: Emit('pop', 'ds');
          $27: Emit('daa', '');
          $2F: Emit('das', '');
          $37: Emit('aaa', '');
          $3F: Emit('aas', '');
        end;
    $40..$47: Emit('inc', RegV(OpReg(Op)));
    $48..$4F: Emit('dec', RegV(OpReg(Op)));
    $50..$57: Emit('push', RegV(OpReg(Op)));
    $58..$5F: Emit('pop', RegV(OpReg(Op)));
    $60: Emit('pushad', '');
    $61: Emit('popad', '');
    $62: begin ParseModRM; Emit('bound', RegV(RgX) + ',' + RMText(osNone)); end;
    $63: begin ParseModRM; Emit('arpl', RMText(osWord) + ',' + Reg16N(RgX)); end;
    $68: begin Imm := ImmV; Emit('push', HexV(Imm)); end;
    $69: begin ParseModRM; Imm := ImmV; Emit('imul', RegV(RgX) + ',' + RMText(VSize) + ',' + HexV(Imm)); end;
    $6A: begin Imm8 := Fetch8; Emit('push', HexB(Imm8)); end;
    $6B: begin ParseModRM; Imm8 := Fetch8; Emit('imul', RegV(RgX) + ',' + RMText(VSize) + ',' + HexB(Imm8)); end;
    $6C..$6F:
      begin
        Info.IsString := True;
        case Op of
          $6C: Emit('insb', '');
          $6D: Emit('insd', '');
          $6E: Emit('outsb', '');
          $6F: Emit('outsd', '');
        end;
      end;
    $70..$7F:
      begin
        Rel := ShortInt(Fetch8);
        Info.Kind := ikJcc;
        Info.HasTarget := True;
        Info.Target := RelTarget(Rel);
        Emit('j' + Cond[Op and 15], HexAddr(Info.Target));
      end;
    $80, $82: begin ParseModRM; Imm8 := Fetch8; Emit(Arith[Rg], RMText(osByte) + ',' + HexB(Imm8)); end;
    $81: begin ParseModRM; Imm := ImmV; Emit(Arith[Rg], RMText(VSize) + ',' + HexV(Imm)); end;
    $83:
      begin
        ParseModRM;
        Imm8 := Fetch8;
        if Imm8 >= $80 then
          Emit(Arith[Rg], RMText(VSize) + ',-$' + IntToHex(256 - Imm8, 2))
        else
          Emit(Arith[Rg], RMText(VSize) + ',' + HexB(Imm8));
      end;
    $84: begin ParseModRM; Emit('test', RMText(osByte) + ',' + Reg8N(RgX)); end;
    $85: begin ParseModRM; Emit('test', RMText(VSize) + ',' + RegV(RgX)); end;
    $86: begin ParseModRM; Emit('xchg', RMText(osByte) + ',' + Reg8N(RgX)); end;
    $87: begin ParseModRM; Emit('xchg', RMText(VSize) + ',' + RegV(RgX)); end;
    $88: begin ParseModRM; Emit('mov', RMText(osByte) + ',' + Reg8N(RgX)); end;
    $89: begin ParseModRM; Emit('mov', RMText(VSize) + ',' + RegV(RgX)); end;
    $8A: begin ParseModRM; Emit('mov', Reg8N(RgX) + ',' + RMText(osByte)); end;
    $8B: begin ParseModRM; Emit('mov', RegV(RgX) + ',' + RMText(VSize)); end;
    $8C: begin ParseModRM; Emit('mov', RMText(osWord) + ',' + SegNames[Rg]); end;
    $8D: begin ParseModRM; Emit('lea', RegV(RgX) + ',' + RMText(osNone)); end;
    $8E: begin ParseModRM; Emit('mov', SegNames[Rg] + ',' + RMText(osWord)); end;
    $8F: begin ParseModRM; Emit('pop', RMText(VSize)); end;
    $90: if Rep = $F3 then Emit('pause', '') else Emit('nop', '');
    $91..$97: Emit('xchg', RegV(0) + ',' + RegV(OpReg(Op)));
    $98: if OpSize16 then Emit('cbw', '') else Emit('cwde', '');
    $99: if OpSize16 then Emit('cwd', '') else Emit('cdq', '');
    $9A, $EA:
      begin
        Imm := ImmV;
        ImmW := Fetch16;
        if Op = $9A then Info.Kind := ikCall else Info.Kind := ikJmp;
        Info.Indirect := True;      // far transfer: treat target as unknown
        if Op = $9A then
          Emit('call', IntToHex(ImmW, 4) + ':' + HexV(Imm))
        else
          Emit('jmp', IntToHex(ImmW, 4) + ':' + HexV(Imm));
      end;
    $9B: Emit('wait', '');
    $9C: Emit('pushfd', '');
    $9D: Emit('popfd', '');
    $9E: Emit('sahf', '');
    $9F: Emit('lahf', '');
    $A0..$A3:
      begin
        if AddrSize16 then Imm := Fetch16 else Imm := Fetch32;
        S := '[' + HexAddr(Imm) + ']';
        if SegPrefix <> '' then S := SegPrefix + ':' + S;
        case Op of
          $A0: Emit('mov', 'al,' + S);
          $A1: Emit('mov', RegV(0) + ',' + S);
          $A2: Emit('mov', S + ',al');
          $A3: Emit('mov', S + ',' + RegV(0));
        end;
      end;
    $A4..$A7, $AA..$AF:
      begin
        Info.IsString := True;
        if WantText then
        begin
          case Op of
            $A4: S := 'movsb';
            $A5: S := 'movs' + StrSuffix;
            $A6: S := 'cmpsb';
            $A7: S := 'cmps' + StrSuffix;
            $AA: S := 'stosb';
            $AB: S := 'stos' + StrSuffix;
            $AC: S := 'lodsb';
            $AD: S := 'lods' + StrSuffix;
            $AE: S := 'scasb';
          else
            S := 'scas' + StrSuffix;
          end;
          if Rep = $F3 then
          begin
            if Op in [$A6, $A7, $AE, $AF] then S := 'repe ' + S else S := 'rep ' + S;
          end
          else if Rep = $F2 then
            S := 'repne ' + S;
          Emit(S, '');
        end;
      end;
    $A8: begin Imm8 := Fetch8; Emit('test', 'al,' + HexB(Imm8)); end;
    $A9: begin Imm := ImmV; Emit('test', RegV(0) + ',' + HexV(Imm)); end;
    $B0..$B7: begin Imm8 := Fetch8; Emit('mov', Reg8N(OpReg(Op)) + ',' + HexB(Imm8)); end;
    $B8..$BF: begin Imm := ImmV; Emit('mov', RegV(OpReg(Op)) + ',' + HexV(Imm)); end;
    $C0: begin ParseModRM; Imm8 := Fetch8; Emit(Shifts[Rg], RMText(osByte) + ',' + HexB(Imm8)); end;
    $C1: begin ParseModRM; Imm8 := Fetch8; Emit(Shifts[Rg], RMText(VSize) + ',' + HexB(Imm8)); end;
    $C2, $CA:
      begin
        ImmW := Fetch16;
        Info.Kind := ikRet;
        if Op = $C2 then Emit('ret', '$' + IntToHex(ImmW, 4)) else Emit('retf', '$' + IntToHex(ImmW, 4));
      end;
    $C3, $CB:
      begin
        Info.Kind := ikRet;
        if Op = $C3 then Emit('ret', '') else Emit('retf', '');
      end;
    $C4: begin ParseModRM; Emit('les', RegV(RgX) + ',' + RMText(osNone)); end;
    $C5: begin ParseModRM; Emit('lds', RegV(RgX) + ',' + RMText(osNone)); end;
    $C6: begin ParseModRM; Imm8 := Fetch8; Emit('mov', RMText(osByte) + ',' + HexB(Imm8)); end;
    $C7: begin ParseModRM; Imm := ImmV; Emit('mov', RMText(VSize) + ',' + HexV(Imm)); end;
    $C8:
      begin
        ImmW := Fetch16;
        Imm8 := Fetch8;
        Emit('enter', '$' + IntToHex(ImmW, 4) + ',' + HexB(Imm8));
      end;
    $C9: Emit('leave', '');
    $CC:
      begin
        Info.Kind := ikInt3;
        Emit('int', '3');
      end;
    $CD:
      begin
        Imm8 := Fetch8;
        if Imm8 = 3 then Info.Kind := ikInt3;
        Emit('int', HexB(Imm8));
      end;
    $CE: Emit('into', '');
    $CF:
      begin
        Info.Kind := ikRet;
        Emit('iretd', '');
      end;
    $D0: begin ParseModRM; Emit(Shifts[Rg], RMText(osByte) + ',1'); end;
    $D1: begin ParseModRM; Emit(Shifts[Rg], RMText(VSize) + ',1'); end;
    $D2: begin ParseModRM; Emit(Shifts[Rg], RMText(osByte) + ',cl'); end;
    $D3: begin ParseModRM; Emit(Shifts[Rg], RMText(VSize) + ',cl'); end;
    $D4: begin Imm8 := Fetch8; Emit('aam', HexB(Imm8)); end;
    $D5: begin Imm8 := Fetch8; Emit('aad', HexB(Imm8)); end;
    $D6: Emit('salc', '');
    $D7: Emit('xlat', '');
    $D8..$DF: DecodeFPU(Op);
    $E0..$E3:
      begin
        Rel := ShortInt(Fetch8);
        Info.Kind := ikJcc;
        Info.HasTarget := True;
        Info.Target := RelTarget(Rel);
        case Op of
          $E0: Emit('loopne', HexAddr(Info.Target));
          $E1: Emit('loope', HexAddr(Info.Target));
          $E2: Emit('loop', HexAddr(Info.Target));
          $E3: Emit('jecxz', HexAddr(Info.Target));
        end;
      end;
    $E4: begin Imm8 := Fetch8; Emit('in', 'al,' + HexB(Imm8)); end;
    $E5: begin Imm8 := Fetch8; Emit('in', RegV(0) + ',' + HexB(Imm8)); end;
    $E6: begin Imm8 := Fetch8; Emit('out', HexB(Imm8) + ',al'); end;
    $E7: begin Imm8 := Fetch8; Emit('out', HexB(Imm8) + ',' + RegV(0)); end;
    $E8, $E9:
      begin
        if OpSize16 and not Mode64 then Rel := SmallInt(Fetch16) else Rel := Integer(Fetch32);
        if Op = $E8 then Info.Kind := ikCall else Info.Kind := ikJmp;
        Info.HasTarget := True;
        Info.Target := RelTarget(Rel);
        if Op = $E8 then Emit('call', HexAddr(Info.Target)) else Emit('jmp', HexAddr(Info.Target));
      end;
    $EB:
      begin
        Rel := ShortInt(Fetch8);
        Info.Kind := ikJmp;
        Info.HasTarget := True;
        Info.Target := RelTarget(Rel);
        Emit('jmp', HexAddr(Info.Target));
      end;
    $EC: Emit('in', 'al,dx');
    $ED: Emit('in', RegV(0) + ',dx');
    $EE: Emit('out', 'dx,al');
    $EF: Emit('out', 'dx,' + RegV(0));
    $F1: Emit('int1', '');
    $F4: Emit('hlt', '');
    $F5: Emit('cmc', '');
    $F6:
      begin
        ParseModRM;
        if Rg < 2 then
        begin
          Imm8 := Fetch8;
          Emit('test', RMText(osByte) + ',' + HexB(Imm8));
        end
        else
          Emit(Grp3[Rg], RMText(osByte));
      end;
    $F7:
      begin
        ParseModRM;
        if Rg < 2 then
        begin
          Imm := ImmV;
          Emit('test', RMText(VSize) + ',' + HexV(Imm));
        end
        else
          Emit(Grp3[Rg], RMText(VSize));
      end;
    $F8: Emit('clc', '');
    $F9: Emit('stc', '');
    $FA: Emit('cli', '');
    $FB: Emit('sti', '');
    $FC: Emit('cld', '');
    $FD: Emit('std', '');
    $FE:
      begin
        ParseModRM;
        case Rg of
          0: Emit('inc', RMText(osByte));
          1: Emit('dec', RMText(osByte));
        else
          Emit('db', '$FE,' + HexB(Info.ModRM));
        end;
      end;
    $FF:
      begin
        ParseModRM;
        Sz := VSize;
        case Rg of
          0: Emit('inc', RMText(Sz));
          1: Emit('dec', RMText(Sz));
          2, 3:
            begin
              Info.Kind := ikCall;
              Info.Indirect := True;
              if Rg = 2 then Emit('call', RMText(Sz)) else Emit('call far', RMText(osFword));
            end;
          4, 5:
            begin
              Info.Kind := ikJmp;
              Info.Indirect := True;
              if Rg = 4 then Emit('jmp', RMText(Sz)) else Emit('jmp far', RMText(osFword));
            end;
          6: Emit('push', RMText(Sz));
        else
          Emit('db', '$FF,' + HexB(Info.ModRM));
        end;
      end;
  else
    Emit('db', HexB(Op));
  end;
  if Mode64 and (P > 15) then Fail := True;
  if Fail then
  begin
    Info.Kind := ikInvalid;
    Info.Len := 0;
    Text := '';
  end
  else
  begin
    Info.Len := P;
    if WantText and (Text = '') then Text := 'db ' + HexB(Op);
    if WantText and Mode64 then Text := StringReplace(Text, RipMark, HexAddr(Addr + P + Info.Disp), []);
  end;
end;

{ one instruction decoded by a decoder of either machine }
function RunDecoder(Code: Pointer; Avail: Integer; Addr: Int64; X64, WantText: Boolean; out Info: TInstrInfo;
  out Text: string): Boolean;
var
  D: TDecoder;
begin
  D := TDecoder.Create;
  try
    D.Code := Code;
    D.Avail := Avail;
    D.Addr := Addr;
    D.Mode64 := X64;
    D.WantText := WantText;
    D.Run;
    Info := D.Info;
    Text := D.Text;
  finally
    D.Free;
  end;
  Result := Info.Len > 0;
end;

function DecodeInstr(Code: Pointer; Avail: Integer; Addr: Cardinal; out Info: TInstrInfo): Boolean;
var
  S: string;
begin
  Result := RunDecoder(Code, Avail, Addr, False, False, Info, S);
end;

function DisasmInstr(Code: Pointer; Avail: Integer; Addr: Cardinal; out Text: string): Integer;
var
  Info: TInstrInfo;
begin
  RunDecoder(Code, Avail, Addr, False, True, Info, Text);
  Result := Info.Len;
end;

function DecodeInstr64(Code: Pointer; Avail: Integer; Addr: Int64; out Info: TInstrInfo): Boolean;
var
  S: string;
begin
  Result := RunDecoder(Code, Avail, Addr, True, False, Info, S);
end;

function RegisterOfName(const Name: string): Integer;
var
  I: Integer;
  S: string;
begin
  S := LowerCase(Name);
  for I := 0 to 15 do
    if (S = Reg64[I]) or ((I >= 8) and ((S = Reg64[I] + 'd') or (S = Reg64[I] + 'w') or (S = Reg64[I] + 'b'))) then
    begin
      Result := I;
      Exit;
    end;
  for I := 0 to 7 do
    if (S = Reg32[I]) or (S = Reg16[I]) or (S = Reg8Rex[I]) then
    begin
      Result := I;
      Exit;
    end;
  for I := 4 to 7 do
    if S = Reg8[I] then
    begin
      Result := I - 4;           // ah ... bh: the second byte of eax ... ebx
      Exit;
    end;
  Result := -1;
end;

function Register64Name(N: Integer): string;
begin
  Result := Reg64[N and 15];
end;

function DisasmInstr64(Code: Pointer; Avail: Integer; Addr: Int64; out Text: string): Integer;
var
  Info: TInstrInfo;
begin
  RunDecoder(Code, Avail, Addr, True, True, Info, Text);
  Result := Info.Len;
end;
end.
