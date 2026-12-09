{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdPEHeader;

{ D6 Studio - the PE header of a program Delphi 6's linker wrote.

  The linker writes a header for Windows NT 4: operating system and subsystem version 4.0, no
  DLL characteristics. Windows treats a program of a subsystem before 6.0 as one of before Vista
  (its frame metrics without the padded border, ...), and Delphi 6 has no directive for the
  version (SetPESubsysVersion came with Delphi XE2). ModernizeProgramHeader gives a program
  what programs of today have (a project
  option, on by default). }

interface

{ the offset of a program's PE header in its bytes (0: not a program) }
function PEOffset(const Data: string): Integer;

{ a program's bytes B as numbers, little-endian, at offset Ofs (from 0) }
function PEWord(const B: string; Ofs: Integer): Word;
function PEDWord(const B: string; Ofs: Integer): Cardinal;
procedure SetPEWord(var B: string; Ofs: Integer; V: Word);
procedure SetPEDWord(var B: string; Ofs: Integer; V: Cardinal);

{ the TD32 debug information the linker put at the end of a 32-bit program (Linker | Include TD32
  debug info) in its last section: that section header's offset, Base the block's start; 0 when the
  program has none }
function TD32Section(const B: string; out Base: Integer): Integer;

{ a section Name (up to 8 characters) holding Data - initialized, read-only - added to a program's bytes B,
  32-bit or 64-bit: last, or before the TD32 section, which moves up and stays last (its debug directory follows
  it); At: the offset from which B's bytes after the headers changed. False: not a program, or its headers have no
  room for one more }
function AddProgramSection(var B: string; const Name, Data: string; out At: Integer): Boolean;

{ an empty section Name of Size bytes - uninitialized (no bytes in the file), executable and readable - added to
  a program's bytes B as AddProgramSection adds one: room in the running image for code written into it later,
  inside the image, so that Windows' exception dispatcher accepts the handlers there }
function AddProgramRoom(var B: string; const Name: string; Size: Cardinal; out At: Integer): Boolean;

{ the section Name of the program's bytes B: its RVA and its size in memory; False when it has none }
function FindProgramSection(const B, Name: string; out Rva, Size: Cardinal): Boolean;

{ the offset of a program's data directories in its bytes - after a 32-bit optional header's 96 bytes, a 64-bit
  one's 112 -, the count of them in the 4 bytes before; 0: neither }
function PEDirectories(const B: string; PE: Integer): Integer;

{ the checksum of the header made right for the bytes as they are (the image help's
  MapFileAndCheckSum: the file's 16-bit words summed with their carries folded back, the field
  itself counting as 0, plus the file's length) }
procedure SetPEChecksum(var Data: string; PE: Integer);

{ a 32-bit program's header: operating system and subsystem version Major.Minor - 6.0 (Windows
  Vista) by default; 5.1 for a program that must start on Windows XP, whose loader refuses a
  subsystem newer than itself -, NX compatible (DEP), dynamic base (ASLR - only with its
  relocation table, which Delphi 6 keeps), terminal-server aware; its checksum refreshed. Large
  address aware stays as it is. False: not a 32-bit program, or the file cannot be read or
  written. }
function ModernizeProgramHeader(const ExeName: string; Major: Word = 6; Minor: Word = 0): Boolean;

{ the same in a program's bytes B, its checksum left as it is; False: not a 32-bit program }
function ModernizeHeader(var B: string; Major: Word = 6; Minor: Word = 0): Boolean;

{ A program changed in place - its header, and perhaps cut short at its end - without writing it
  whole again (a virus scanner checks a file written anew): ReadProgram gives its bytes and the
  file open for writing (H: the caller closes it, also after an exception), WriteProgramBack
  writes B, the bytes as they are to be, into it - the header (SizeOfHeaders), the bytes from
  ChangedFrom (an offset) on, and the end }
function ReadProgram(const ExeName: string; out H: THandle): string;
procedure WriteProgramBack(H: THandle; const B: string; ChangedFrom: Integer = MaxInt);

implementation

uses
  Windows, SysUtils, SdFileNames;

const
  IMAGE_DLLCHARACTERISTICS_DYNAMIC_BASE_ = $0040;
  IMAGE_DLLCHARACTERISTICS_NX_COMPAT_ = $0100;
  IMAGE_DLLCHARACTERISTICS_TERMINAL_SERVER_AWARE_ = $8000;
  TD32Sig09 = $39304246;               // 'FB09'
  TD32Sig0A = $41304246;               // 'FB0A'

function PEOffset(const Data: string): Integer;
begin
  Result := 0;
  if Length(Data) < $40 then Exit;
  Move(Data[$3C + 1], Result, 4);
  if (Result <= 0) or (Result + 24 > Length(Data)) or (Copy(Data, Result + 1, 4) <> 'PE'#0#0) then
    Result := 0;
end;

function PEWord(const B: string; Ofs: Integer): Word;
begin
  Move(B[Ofs + 1], Result, 2);
end;

function PEDWord(const B: string; Ofs: Integer): Cardinal;
begin
  Move(B[Ofs + 1], Result, 4);
end;

procedure SetPEWord(var B: string; Ofs: Integer; V: Word);
begin
  Move(V, B[Ofs + 1], 2);
end;

procedure SetPEDWord(var B: string; Ofs: Integer; V: Cardinal);
begin
  Move(V, B[Ofs + 1], 4);
end;

function TD32Section(const B: string; out Base: Integer): Integer;
var
  PE, Opt, N, Last, Raw, Size: Integer;

  function IsSig(V: Cardinal): Boolean;
  begin
    Result := (V = TD32Sig09) or (V = TD32Sig0A);
  end;

begin
  Result := 0;
  Base := 0;
  Size := Length(B);
  if (Size < 1024) or not IsSig(PEDWord(B, Size - 8)) then Exit;
  Base := Size - Integer(PEDWord(B, Size - 4));
  if (Base <= 0) or (Base >= Size - 8) or not IsSig(PEDWord(B, Base)) then Exit;
  PE := PEOffset(B);
  if PE = 0 then Exit;
  N := PEWord(B, PE + 6);
  Opt := PE + 24;
  if (N < 2) or (PEDirectories(B, PE) = 0) then Exit;         // a program with more than .debug
  Last := Opt + PEWord(B, PE + 20) + 40 * (N - 1);
  Raw := Integer(PEDWord(B, Last + 20));
  { the block lies in the last section, which runs to the end of the file }
  if (Raw <= 0) or (Raw > Base) or (Raw + Integer(PEDWord(B, Last + 16)) <> Size) then Exit;
  Result := Last;
end;

function PEDirectories(const B: string; PE: Integer): Integer;
begin
  Result := 0;
  if (PE = 0) or (Length(B) < PE + 24 + 2) then Exit;
  case PEWord(B, PE + 24) of
    $10B: Result := PE + 24 + 96;
    $20B: Result := PE + 24 + 112;
  end;
end;

const
  IMAGE_SCN_CNT_UNINITIALIZED_DATA_ = $00000080;
  IMAGE_SCN_MEM_EXECUTE_ = $20000000;

{ Data's bytes in the file (none for an uninitialized section, Data ''), VSize in memory }
function AddSection(var B: string; const Name, Data: string; VSize, Characteristics: Cardinal;
  out At: Integer): Boolean;
var
  PE, Opt, N, Sec, NewHdr, Dbg, Base, I, Dirs, Dir, DirOfs, E: Integer;
  FA, SA, VA, Raw, RawLen, VLen, DVA, DRaw, DirRVA, DirSize, First: Cardinal;
  Hdr: string;

  function AlignUp(V, A: Cardinal): Cardinal;
  begin
    Result := (V + A - 1) div A * A;
  end;

begin
  Result := False;
  At := MaxInt;
  PE := PEOffset(B);
  if (PE = 0) or (VSize = 0) then Exit;
  Opt := PE + 24;
  Dirs := PEDirectories(B, PE);
  if (Dirs = 0) or (Length(B) < Dirs + 7 * 8) or (PEDWord(B, Dirs - 4) < 7) then Exit;
  N := PEWord(B, PE + 6);
  Sec := Opt + PEWord(B, PE + 20);
  SA := PEDWord(B, Opt + 32);
  FA := PEDWord(B, Opt + 36);
  if (N = 0) or (SA = 0) or (FA = 0) then Exit;
  { room for one more section header: within the headers, before the first section's data, unused -
    zeros, or the empty header Delphi 6's linker leaves after the last section (no name, no size: the
    slot of the TD32 section when it links one) }
  NewHdr := Sec + 40 * N;
  First := PEDWord(B, Opt + 60);
  for I := 0 to N - 1 do
    if (PEDWord(B, Sec + 40 * I + 16) <> 0) and (PEDWord(B, Sec + 40 * I + 20) < First) then
      First := PEDWord(B, Sec + 40 * I + 20);
  if Cardinal(NewHdr + 40) > First then Exit;
  if (Copy(B, NewHdr + 1, 8) <> StringOfChar(#0, 8)) or (PEDWord(B, NewHdr + 8) <> 0) or
     (PEDWord(B, NewHdr + 16) <> 0) then Exit;
  RawLen := AlignUp(Length(Data), FA);
  VLen := AlignUp(VSize, SA);
  Dbg := TD32Section(B, Base);
  if Dbg = 0 then
  begin
    { after the last section; an uninitialized one adds no bytes to the file }
    VA := PEDWord(B, Opt + 56);
    if RawLen = 0 then Raw := 0
    else
    begin
      Raw := AlignUp(Length(B), FA);
      B := B + StringOfChar(#0, Raw - Cardinal(Length(B))) + Data + StringOfChar(#0, RawLen - Cardinal(Length(Data)));
    end;
  end
  else
  begin
    { in the TD32 section's place: it moves up by the new section's sizes, its header one slot on }
    DVA := PEDWord(B, Dbg + 12);
    DRaw := PEDWord(B, Dbg + 20);
    VA := DVA;
    Raw := DRaw;
    B := Copy(B, 1, DRaw) + Data + StringOfChar(#0, RawLen - Cardinal(Length(Data))) + Copy(B, DRaw + 1, MaxInt);
    Hdr := Copy(B, Dbg + 1, 40);
    Move(Hdr[1], B[NewHdr + 1], 40);
    SetPEDWord(B, NewHdr + 12, DVA + VLen);
    SetPEDWord(B, NewHdr + 20, DRaw + RawLen);
    { the debug directory and the data its entries point to, in the moved section }
    Dir := Dirs + 6 * 8;
    DirRVA := PEDWord(B, Dir);
    DirSize := PEDWord(B, Dir + 4);
    if (DirRVA >= DVA) and (DirRVA < DVA + PEDWord(B, NewHdr + 8)) then
    begin
      SetPEDWord(B, Dir, DirRVA + VLen);
      DirOfs := Integer(DirRVA - DVA + DRaw + RawLen);
      E := DirOfs;
      while (E + 28 <= DirOfs + Integer(DirSize)) and (E + 28 <= Length(B)) do
      begin
        if PEDWord(B, E + 20) >= DVA then SetPEDWord(B, E + 20, PEDWord(B, E + 20) + VLen);
        if PEDWord(B, E + 24) >= DRaw then SetPEDWord(B, E + 24, PEDWord(B, E + 24) + RawLen);
        Inc(E, 28);
      end;
    end;
    NewHdr := Dbg;
  end;
  Hdr := Copy(Name, 1, 8) + StringOfChar(#0, 40);
  Move(Hdr[1], B[NewHdr + 1], 40);
  SetPEDWord(B, NewHdr + 8, VSize);
  SetPEDWord(B, NewHdr + 12, VA);
  SetPEDWord(B, NewHdr + 16, RawLen);
  if RawLen <> 0 then SetPEDWord(B, NewHdr + 20, Raw);
  SetPEDWord(B, NewHdr + 36, Characteristics);
  SetPEWord(B, PE + 6, N + 1);
  SetPEDWord(B, Opt + 56, PEDWord(B, Opt + 56) + VLen);       // SizeOfImage
  if Characteristics and IMAGE_SCN_CNT_UNINITIALIZED_DATA_ <> 0 then
    SetPEDWord(B, Opt + 12, PEDWord(B, Opt + 12) + VLen)       // SizeOfUninitializedData
  else
    SetPEDWord(B, Opt + 8, PEDWord(B, Opt + 8) + RawLen);      // SizeOfInitializedData
  { the bytes after the headers changed from the new section's data on, or from the moved TD32 section's debug
    directory on }
  if (RawLen <> 0) or (Dbg <> 0) then At := Raw;
  Result := True;
end;

function AddProgramSection(var B: string; const Name, Data: string; out At: Integer): Boolean;
begin
  At := MaxInt;
  Result := (Data <> '') and AddSection(B, Name, Data, Length(Data), $40000040, At);   // initialized data, readable
end;

function AddProgramRoom(var B: string; const Name: string; Size: Cardinal; out At: Integer): Boolean;
begin
  Result := AddSection(B, Name, '', Size, IMAGE_SCN_CNT_UNINITIALIZED_DATA_ or IMAGE_SCN_MEM_EXECUTE_ or $40000000,
    At);
end;

function FindProgramSection(const B, Name: string; out Rva, Size: Cardinal): Boolean;
var
  PE, Sec, I: Integer;
begin
  Result := False;
  Rva := 0;
  Size := 0;
  PE := PEOffset(B);
  if PE = 0 then Exit;
  Sec := PE + 24 + PEWord(B, PE + 20);
  for I := 0 to PEWord(B, PE + 6) - 1 do
    if (Sec + 40 * (I + 1) <= Length(B)) and (PChar(Copy(B, Sec + 40 * I + 1, 8)) = Copy(Name, 1, 8)) then
    begin
      Size := PEDWord(B, Sec + 40 * I + 8);
      Rva := PEDWord(B, Sec + 40 * I + 12);
      Result := True;
      Exit;
    end;
end;

procedure SetPEChecksum(var Data: string; PE: Integer);
var
  Field, I, N: Integer;
  Sum: Cardinal;
begin
  Field := PE + 24 + 64;                     // OptionalHeader.CheckSum
  if Field + 4 > Length(Data) then Exit;
  FillChar(Data[Field + 1], 4, 0);
  Sum := 0;
  N := Length(Data);
  I := 1;
  while I < N do
  begin
    Inc(Sum, Ord(Data[I]) or (Ord(Data[I + 1]) shl 8));
    Sum := (Sum and $FFFF) + (Sum shr 16);
    Inc(I, 2);
  end;
  if Odd(N) then
  begin
    Inc(Sum, Ord(Data[N]));
    Sum := (Sum and $FFFF) + (Sum shr 16);
  end;
  Sum := (Sum and $FFFF) + (Sum shr 16);
  Inc(Sum, Cardinal(N));
  Move(Sum, Data[Field + 1], 4);
end;

function ModernizeHeader(var B: string; Major: Word = 6; Minor: Word = 0): Boolean;
var
  PE, Opt: Integer;
  Dll: Word;
  Relocs: Cardinal;
begin
  Result := False;
  PE := PEOffset(B);
  if PE = 0 then Exit;
  Opt := PE + 24;
  { a 32-bit program with the data directories up to the relocations' }
  if (Length(B) < Opt + 96 + 6 * 8) or (PEWord(B, Opt) <> $10B) or (PEWord(B, PE + 22) and IMAGE_FILE_DLL <> 0) then Exit;
  SetPEWord(B, Opt + 40, Major);           // operating system version
  SetPEWord(B, Opt + 42, Minor);
  SetPEWord(B, Opt + 48, Major);           // subsystem version
  SetPEWord(B, Opt + 50, Minor);
  Dll := PEWord(B, Opt + 70) or IMAGE_DLLCHARACTERISTICS_NX_COMPAT_ or IMAGE_DLLCHARACTERISTICS_TERMINAL_SERVER_AWARE_;
  Relocs := PEDWord(B, Opt + 96 + 5 * 8 + 4);
  if (Relocs <> 0) and (PEWord(B, PE + 22) and IMAGE_FILE_RELOCS_STRIPPED = 0) then
    Dll := Dll or IMAGE_DLLCHARACTERISTICS_DYNAMIC_BASE_;
  SetPEWord(B, Opt + 70, Dll);
  Result := True;
end;

function ReadProgram(const ExeName: string; out H: THandle): string;
var
  Size, Done: DWORD;
begin
  H := OpenU(ExeName, GENERIC_READ or GENERIC_WRITE, OPEN_EXISTING);
  try
    Size := GetFileSize(H, nil);
    SetLength(Result, Size);
    if (Size > 0) and not (ReadFile(H, Result[1], Size, Done, nil) and (Done = Size)) then RaiseLastOSError;
  except
    CloseHandle(H);
    H := INVALID_HANDLE_VALUE;
    raise;
  end;
end;

procedure WriteProgramBack(H: THandle; const B: string; ChangedFrom: Integer = MaxInt);
var
  PE, Size: Integer;
  Done: DWORD;
begin
  PE := PEOffset(B);
  if PE = 0 then Exit;
  Move(B[PE + 24 + 60 + 1], Size, 4);      // OptionalHeader.SizeOfHeaders
  if (Size <= 0) or (Size > Length(B)) then Size := Length(B);
  if (SetFilePointer(H, 0, nil, FILE_BEGIN) = $FFFFFFFF) or not WriteFile(H, B[1], Size, Done, nil) or
    (Integer(Done) <> Size) then
    RaiseLastOSError;
  if (ChangedFrom > Size) and (ChangedFrom < Length(B)) and
     ((SetFilePointer(H, ChangedFrom, nil, FILE_BEGIN) = $FFFFFFFF) or
      not WriteFile(H, B[ChangedFrom + 1], Length(B) - ChangedFrom, Done, nil) or
      (Integer(Done) <> Length(B) - ChangedFrom)) then
    RaiseLastOSError;
  if (SetFilePointer(H, Length(B), nil, FILE_BEGIN) = $FFFFFFFF) or not SetEndOfFile(H) then
    RaiseLastOSError;
end;

function ModernizeProgramHeader(const ExeName: string; Major: Word = 6; Minor: Word = 0): Boolean;
var
  H: THandle;
  B: string;
begin
  Result := False;
  try
    B := ReadProgram(ExeName, H);
    try
      if not ModernizeHeader(B, Major, Minor) then Exit;
      SetPEChecksum(B, PEOffset(B));
      WriteProgramBack(H, B);
      Result := True;
    finally
      CloseHandle(H);
    end;
  except
    Result := False;
  end;
end;
end.