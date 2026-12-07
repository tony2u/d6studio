{**********************************************************}
{                                                          }
{     Delphi 7 Runtime Library - Modernization             }
{     Heap snapshots for a debugger                        }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

{ Included by System's memory manager (getmem.inc, through getmem-rtl.inc) and by the FastMM4 unit: TakeHeapSnapshot,
  which the unit's HeapSnapshotProc points to once its memory manager runs. A debugger calls it in the program while
  it holds the program's other threads, and reads what it wrote.

  TakeHeapSnapshot(False) writes every block this memory manager has allocated into a buffer of its own, taken from
  Windows (VirtualAlloc), not from the heap it walks: a header (THeapSnapshotHeader), then a record per block - its
  address, its size, the class of the object it holds (nil: none), what it holds (0 other memory, 1 an object, 2 an
  AnsiString) and, in FullDebugMode, the return addresses of the stack that allocated it. The result is the
  buffer's address in its low 32 bits and its size in bytes in its high 32 bits; 0 when Windows has no memory for
  it. A size of 1 without an address: a thread the debugger holds is inside the memory manager (one of its locks is
  taken), or the walk met a block it could not read - the debugger lets the program run on a moment and asks again.
  The buffer stays until the next call; TakeHeapSnapshot(True) gives it back and returns 0.

  Compiled by dcc64 (the FastMM4 unit in a Win64 program) the buffer is of version 2: its records' addresses and
  return addresses are 64-bit, and the result is the buffer's address itself - its size is in its header -, 1 when
  busy. }

const
  HeapSnapshotSignature = $53483744;       { 'D7HS' }
{$ifdef CPUX64}
  HeapSnapshotVersion = 2;
  HeapSnapshotBusy = 1;
{$else}
  HeapSnapshotVersion = 1;
  HeapSnapshotBusy = Int64(1) shl 32;
{$endif}
{$ifdef FullDebugMode}
  HeapSnapshotStackDepth = StackTraceDepth;
{$else}
  HeapSnapshotStackDepth = 0;
{$endif}

type
  { a block's size and an address as a number: 32-bit in Delphi 7 (System's memory manager, the FastMM4 unit), 64-bit
    when dcc64 compiles the FastMM4 unit for a Win64 program }
  THeapSnapshotInt = {$ifdef CPUX64}NativeInt{$else}Integer{$endif};
  THeapSnapshotUInt = {$ifdef CPUX64}NativeUInt{$else}Cardinal{$endif};

  PHeapSnapshotHeader = ^THeapSnapshotHeader;
  THeapSnapshotHeader = packed record
    Signature: Cardinal;
    Version: Cardinal;
    RecordSize: Cardinal;    { the bytes of a block's record }
    StackDepth: Cardinal;    { the return addresses at the end of a record (0: none) }
    Count: Cardinal;         { the records after the header }
  end;

  PHeapSnapshotRecord = ^THeapSnapshotRecord;
  THeapSnapshotRecord = packed record
    Address: Pointer;        { what the program got from GetMem }
    Size: Cardinal;          { the bytes it asked for (FullDebugMode), else the bytes it can use }
    ClassRef: Pointer;       { the class of the object in the block, nil none }
    Kind: Cardinal;          { 0 other memory, 1 an object, 2 an AnsiString }
{$ifdef FullDebugMode}
    Stack: array[0..HeapSnapshotStackDepth - 1] of THeapSnapshotUInt;
{$endif}
  end;

  PHeapSnapshotWalk = ^THeapSnapshotWalk;
  THeapSnapshotWalk = record
    Count: Cardinal;
    Capacity: Cardinal;
    Next: PHeapSnapshotRecord;
  end;

var
  HeapSnapshotBuffer: Pointer;

procedure CountHeapSnapshotBlock(APBlock: Pointer; ABlockSize: THeapSnapshotInt; AUserData: Pointer);
begin
  Inc(PHeapSnapshotWalk(AUserData).Count);
end;

procedure StoreHeapSnapshotBlock(APBlock: Pointer; ABlockSize: THeapSnapshotInt; AUserData: Pointer);
var
  W: PHeapSnapshotWalk;
  C: TClass;
{$ifdef FullDebugMode}
  H: PFullDebugBlockHeader;
  I: Integer;
{$endif}
begin
  W := AUserData;
  { the second walk finds what the first counted: the program's threads stand still }
  if W.Count >= W.Capacity then Exit;
  W.Next.Address := APBlock;
{$ifdef FullDebugMode}
  H := PFullDebugBlockHeader(THeapSnapshotUInt(APBlock) - SizeOf(TFullDebugBlockHeader));
  W.Next.Size := H.UserSize;
  for I := 0 to HeapSnapshotStackDepth - 1 do
    W.Next.Stack[I] := H.AllocationStackTrace[I];
{$else}
  W.Next.Size := ABlockSize;
{$endif}
  C := DetectClassInstance(APBlock);
  W.Next.ClassRef := Pointer(C);
  if C <> nil then
    W.Next.Kind := 1
  else if DetectStringData(APBlock, ABlockSize) = stAnsiString then
    W.Next.Kind := 2
  else
    W.Next.Kind := 0;
  Inc(W.Next);
  Inc(W.Count);
end;

function TakeHeapSnapshot(Release: Boolean): Int64;
var
  W: THeapSnapshotWalk;
  H: PHeapSnapshotHeader;
  Busy: Boolean;
  I: Integer;
begin
  Result := 0;
  if HeapSnapshotBuffer <> nil then
  begin
    VirtualFree(HeapSnapshotBuffer, 0, MEM_RELEASE);
    HeapSnapshotBuffer := nil;
  end;
  if Release then
    Exit;
  { a lock taken: a thread stands inside the memory manager, and the walk would wait for it forever }
  Busy := MediumBlocksLocked or LargeBlocksLocked;
  for I := 0 to NumSmallBlockTypes - 1 do
    Busy := Busy or SmallBlockTypes[I].BlockTypeLocked;
  if Busy then
  begin
    Result := HeapSnapshotBusy;
    Exit;
  end;
  try
    W.Count := 0;
    W.Capacity := 0;
    W.Next := nil;
    WalkAllocatedBlocks(CountHeapSnapshotBlock, @W);
    W.Capacity := W.Count;
    HeapSnapshotBuffer := VirtualAlloc(nil, SizeOf(THeapSnapshotHeader) + W.Capacity * SizeOf(THeapSnapshotRecord),
      MEM_COMMIT, PAGE_READWRITE);
    if HeapSnapshotBuffer = nil then
      Exit;
    H := HeapSnapshotBuffer;
    W.Count := 0;
    W.Next := PHeapSnapshotRecord(THeapSnapshotUInt(H) + SizeOf(THeapSnapshotHeader));
    WalkAllocatedBlocks(StoreHeapSnapshotBlock, @W);
    H.Signature := HeapSnapshotSignature;
    H.Version := HeapSnapshotVersion;
    H.RecordSize := SizeOf(THeapSnapshotRecord);
    H.StackDepth := HeapSnapshotStackDepth;
    H.Count := W.Count;
{$ifdef CPUX64}
    Result := Int64(NativeUInt(HeapSnapshotBuffer));
{$else}
    Result := Int64(Cardinal(HeapSnapshotBuffer)) or
      (Int64(SizeOf(THeapSnapshotHeader) + W.Count * SizeOf(THeapSnapshotRecord)) shl 32);
{$endif}
  except
    { a block that could not be read: a thread was held while it changed the heap without a lock (a program
      with one thread takes none) }
    Result := HeapSnapshotBusy;
  end;
end;
