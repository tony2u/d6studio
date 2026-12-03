{**********************************************************}
{                                                          }
{     Delphi 6 Runtime Library - Modernization             }
{     CPU instruction sets for the Fastcode routines       }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

{ Included in the implementation of System and SysUtils, which choose among the
  routines of fastmove.inc, fastcode-system.inc and fastcode-sysutils.inc by what
  the processor reports through CPUID. Windows 98, Windows 2000 and every later
  Windows enable SSE and save its registers on a task switch, so a reported set
  is usable there; FastMove and Fastcode decide by CPUID alone too. }

const
  cfMMX  = 1;
  cfSSE  = 2;
  cfSSE2 = 4;
  cfSSE3 = 8;
  cfERMS = 16;  { fast REP MOVSB / STOSB for large blocks (leaf 7, EBX bit 9) }

type
  TCpuidRegs = record
    RegEAX, RegEBX, RegECX, RegEDX: Cardinal;
  end;

{ True when the processor has the CPUID instruction: the ID flag of EFLAGS can
  be changed }
function CpuidAvailable: Boolean;
asm
        PUSHFD
        POP     EAX
        MOV     EDX,EAX
        XOR     EAX,$200000
        PUSH    EAX
        POPFD
        PUSHFD
        POP     EAX
        PUSH    EDX             { EFLAGS as they were }
        POPFD
        XOR     EAX,EDX
        SETNZ   AL
end;

procedure Cpuid(Leaf, SubLeaf: Cardinal; var Regs: TCpuidRegs);
asm
        PUSH    EBX
        PUSH    EDI
        MOV     EDI,ECX         { EDI = @Regs                   }
        MOV     ECX,EDX         { EAX = Leaf, ECX = SubLeaf     }
        CPUID
        MOV     TCpuidRegs[EDI].RegEAX,EAX
        MOV     TCpuidRegs[EDI].RegEBX,EBX
        MOV     TCpuidRegs[EDI].RegECX,ECX
        MOV     TCpuidRegs[EDI].RegEDX,EDX
        POP     EDI
        POP     EBX
end;

{ cfMMX, cfSSE, cfSSE2, cfSSE3 and cfERMS of the processor }
function GetCpuFeatures: Integer;
var
  Regs: TCpuidRegs;
  MaxLeaf: Cardinal;
begin
  Result := 0;
  if not CpuidAvailable then
    Exit;
  Cpuid(0, 0, Regs);
  MaxLeaf := Regs.RegEAX;
  if MaxLeaf < 1 then
    Exit;
  Cpuid(1, 0, Regs);
  if Regs.RegEDX and $00800000 <> 0 then
    Result := Result or cfMMX;
  if Regs.RegEDX and $02000000 <> 0 then
    Result := Result or cfSSE;
  if Regs.RegEDX and $04000000 <> 0 then
    Result := Result or cfSSE2;
  if Regs.RegECX and 1 <> 0 then
    Result := Result or cfSSE3;
  if MaxLeaf >= 7 then
  begin
    Cpuid(7, 0, Regs);
    if Regs.RegEBX and $200 <> 0 then
      Result := Result or cfERMS;
  end;
end;

{ the largest cache, in KB, that a "deterministic cache parameters" leaf lists:
  leaf 4 (Intel), $8000001D (AMD) }
function CacheLeafKB(Leaf: Cardinal): Integer;
var
  Regs: TCpuidRegs;
  I, Size: Cardinal;
begin
  Result := 0;
  for I := 0 to 15 do
  begin
    Cpuid(Leaf, I, Regs);
    if Regs.RegEAX and $1F = 0 then
      Break;
    { ways * partitions * line size * sets }
    Size := ((Regs.RegEBX shr 22) + 1) * (((Regs.RegEBX shr 12) and $3FF) + 1) *
      ((Regs.RegEBX and $FFF) + 1) * (Regs.RegECX + 1);
    if Integer(Size shr 10) > Result then
      Result := Size shr 10;
  end;
end;

{ the size of the processor's largest cache in KB, 0 when it reports none: from
  leaf 4 or $8000001D, else from $80000006 (the level 3 cache in EDX, the level
  2 cache in ECX), which current AMD processors leave without their level 3 }
function GetLastLevelCacheKB: Integer;
var
  Regs: TCpuidRegs;
  MaxExt: Cardinal;
  KB: Integer;
begin
  Result := 0;
  if not CpuidAvailable then
    Exit;
  Cpuid(0, 0, Regs);
  if Regs.RegEAX >= 4 then
    Result := CacheLeafKB(4);
  Cpuid($80000000, 0, Regs);
  MaxExt := Regs.RegEAX;
  if MaxExt >= $8000001D then
  begin
    KB := CacheLeafKB($8000001D);
    if KB > Result then
      Result := KB;
  end;
  if (Result = 0) and (MaxExt >= $80000006) then
  begin
    Cpuid($80000006, 0, Regs);
    Result := (Regs.RegEDX shr 18) * 512;
    if Result = 0 then
      Result := Regs.RegECX shr 16;
  end;
end;