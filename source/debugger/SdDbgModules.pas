{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdDbgModules;

{ D6 Studio debugger - a 32-bit process seen from outside: its memory, the modules loaded in it with
  their debug information (SdDbgTD32) or their export tables, the routine and source line of a code
  address, and the walk of a thread's stack.

  TDbgProcessView does all of it through two reads a descendant gives: ReadMemRaw (the process's
  memory as it is) and ReadCode (its code as the program has it - the debugger hides its breakpoints
  there). The walk is SdDiag's (TStackWalker), with the routines of the modules' debug information. The debugger (TDebugger), the profiler (TSdSampler) and the crash log - D6 Studio's own
  process - are such views; the modules are added and removed by them (AddModule, RemoveModule).

  The module list is guarded by Lock / Unlock: one thread may add and free modules while another
  asks; a caller that keeps a module beyond one call holds the lock while it uses it. }

interface

uses
  Windows, SysUtils, Classes, SdDbgTD32, SdDbgDisasm, SdDiag, SdDbgTarget;

type
  { a place in the program: a routine, its module, its source line }
  TDbgFrame = record
    Address: TDbgAddr;       // current EIP for frame 0, return address for callers
    FrameBase: TDbgAddr;     // EBP of the frame (0 if unknown)
    ProcName: string;        // e.g. 'Unit1.TForm1.Button1Click'; '' if unknown
    ModuleName: string;      // exe/dll file name
    FileName: string;        // full path when resolvable through the source folders, else the name from the debug info
    Line: Integer;           // 0 if none
  end;

  { the routine that holds an address: its name without an offset, where it begins (0: unknown), its
    module, its source line - by the debug information, else by the module's exports (Exported) }
  TDbgPlace = record
    Routine: string;         // 'Unit.TClass.Method', a DLL's 'module.Name'; '' unknown
    Start: TDbgAddr;         // the routine's first address (the export's for an exported name)
    ModuleName: string;
    FileName: string;        // resolved as ResolveSource does; '' none
    Line: Integer;           // 0 none
    Exported: Boolean;
  end;

  { a frame of a walked stack (SdDiag's walk) }
  TFrameEx = SdDiag.TFrameEx;
  TFrameExArray = SdDiag.TFrameExArray;

  { a frame of a stack of either machine - the x86 walk's (FramesOf) or the x64 unwind's (Unwind64) }
  TDbgStackFrame = SdDbgTarget.TDbgStackFrame;
  TDbgStackFrames = SdDbgTarget.TDbgStackFrames;

  TDbgModule = class
  public
    Base: TDbgAddr;
    Size: Cardinal;
    Name, Path: string;
    Info: TTD32Info;           // nil when there is no debug information
    OwnsInfo: Boolean;
    ExecLo, ExecHi: array[0..7] of TDbgAddr;
    ExecCount: Integer;
    SrcPaths: TStringList;     // resolved source file names (index = source file index)
    ExpLoaded: Boolean;        // export table (used for names when there is no debug info)
    ExpByName: array of Cardinal;   // name RVAs in the PE's (name sorted) order
    ExpOrd: array of Word;
    ExpFuncs: array of Cardinal;    // function RVAs by ordinal index
    ExpKeys: TStringList;           // 'TClass@Method' of the Delphi exports (Objects: the name index), sorted
    ExpAddr: array of Cardinal;     // function RVAs sorted by address ...
    ExpAddrName: array of Cardinal; // ... and their name RVAs
    { ... and their names, read from the process once (ExportName): '' not read yet, a name read
      ends in #0 (also one that could not be read) }
    ExpAddrNames: array of string;
    { an x64 module's function table, read once (Unwind64) }
    Unwind: TDbgUnwindTable;
    { an overlay (TDbgProcessView.AddOverlay): code copied into OverlayOf's image - its one executable range ExecLo[0]
      .. ExecHi[0], its debug information Info's at Address - Base (Info not owned); nil: a module of the process }
    OverlayOf: TDbgModule;
    destructor Destroy; override;
  end;

  TDbgProcessView = class(TStackWalker)
  private
    FLock: TRTLCriticalSection;
  protected
    FModules: TList;                 // TDbgModule
    FOverlays: TList;                // TDbgModule: code copied into a module's image (AddOverlay), the newest last
    FSrcDirs: TStringList;           // the folders ResolveSource searches
    { the routine by the module's debug information (the x86 walk's; ProcStartAt for any address) }
    function ProcAt(Addr: Cardinal; out Start: Cardinal): Boolean; override;
    { by the disassembler }
    function IsRetInstr(Addr: Cardinal): Boolean; override;
    { the source file of the name Name found some other way than the folders ('' none): the
      debugger's breakpoints name such files }
    function SourceByName(const Name: string): string; virtual;
    { M leaves the list (under the lock): what refers to its addresses goes too }
    procedure ModuleRemoving(M: TDbgModule); virtual;
    { M joined the list (under the lock) }
    procedure ModuleAdded(M: TDbgModule); virtual;
    { the #0-terminated name at Addr, at most MaxLen characters ('' when it cannot be read) }
    function ReadCStrRaw(Addr: TDbgAddr; MaxLen: Integer): string;
    procedure LoadExports(M: TDbgModule);
    procedure ExportKeys(M: TDbgModule);
    function ExportName(M: TDbgModule; I: Integer): string;
    { the code export of M nearest below Addr as it is exported (Raw), Ofs the distance; False when none
      lies near enough }
    function NearestExport(M: TDbgModule; Addr: TDbgAddr; out Raw: string; out Ofs: Cardinal): Boolean;
    { UnwindX64's module: the one that holds Addr, its function table }
    function UnwindModule(Addr: TDbgAddr; out Base: TDbgAddr; out Table: PDbgUnwindTable): Boolean;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Lock;
    procedure Unlock;
    { Size bytes of the process at Addr, of either machine: ReadMemRaw for an address of 32 bits, False above (a 64-bit
      program's view - the debugger's through its target - overrides it) }
    function ReadMemAt(Addr: TDbgAddr; var Buf; Size: Integer): Boolean; virtual;

    { modules }
    function AddModule(Base: TDbgAddr; const Path: string; Info: TTD32Info; OwnsInfo: Boolean): TDbgModule;
    function ModuleByAddr(Addr: TDbgAddr): TDbgModule;
    function ModuleByBase(Base: TDbgAddr): TDbgModule;
    procedure RemoveModule(Base: TDbgAddr);
    procedure ClearModules;
    function ModuleCount: Integer;
    { code copied into module Host's image at Lo .. Hi (Edit and Continue's copies), whose debug information is Info's
      at Address - Base (a shadow build's; the caller keeps it): ModuleByAddr finds it before Host - names, lines, the
      stack walk -, the module list (FModules) does not hold it }
    function AddOverlay(Host: TDbgModule; Lo, Hi, Base: TDbgAddr; Info: TTD32Info): TDbgModule;
    function OverlayCount: Integer;
    function Overlay(Index: Integer): TDbgModule;
    { the debug information of a module's file: its TD32 information (in the file or kept apart by D6
      Studio) - a program's (Exe) also its detailed map file -, nil when it has none; the caller owns it }
    class function DebugInfoOf(const Path: string; Exe: Boolean = False): TTD32Info;
    { the image loaded at Base is the file LocalFile: their PE headers name the same build - the
      sections' places, sizes and flags, the entry point, the sizes, the checksum, the time stamp. Delphi$16's linker writes one time stamp into every build: the rest tells its builds apart }
    function ImageMatches(Base: TDbgAddr; const LocalFile: string): Boolean;
    { exports }
    function FindExport(M: TDbgModule; const Name: string): TDbgAddr;
    { the code export of M nearest below Addr: Name its routine ('Unit.Routine' for a Delphi export, the
      exported name of a DLL's), Ofs the distance; False when none lies near enough }
    function ExportAt(M: TDbgModule; Addr: TDbgAddr; out Name: string; out Ofs: Cardinal): Boolean;
    { ExportAt as one name: 'Unit.Routine' or 'module.Name', '+$ofs' after it when Addr is past the start }
    function ExportNameAt(M: TDbgModule; Addr: TDbgAddr): string;
    { symbols }
    function IsCodeAddr(Addr: Cardinal): Boolean; override;
    { Addr lies in a code section of a module (IsCodeAddr for an address of either machine) }
    function IsCodeAt(Addr: TDbgAddr): Boolean;
    { the start of the routine of Addr by its module's debug information }
    function ProcStartAt(Addr: TDbgAddr; out Start: TDbgAddr): Boolean;
    function FindLineAbs(Addr: TDbgAddr; out M: TDbgModule; out L: TTDLine): Boolean;
    function HasLineAbs(Addr: TDbgAddr): Boolean;
    function ResolveSource(M: TDbgModule; Src: Integer): string;
    { the routine, module and source line of Addr; False when no module holds it }
    function PlaceOf(Addr: TDbgAddr; out P: TDbgPlace): Boolean;
    { PlaceOf as a frame: an exported name with '+$ofs' when Addr is past its start }
    function LocationOf(Addr: TDbgAddr; out Frame: TDbgFrame): Boolean;
    { the frames of an x64 thread's stack from its registers Ctx, at most Max (SdDbgTarget.UnwindX64 through this view's
      memory and modules) }
    function Unwind64(const Ctx: TDbgContext; Max: Integer): TDbgStackFrames;

    property SourceFolders: TStringList read FSrcDirs;
  end;

{ the long name of a file, as a usable name: a long name outside the code page stays the short
  one (SdFileNames) }
function LongPath(const S: string): string;
function IsAbsPath(const S: string): Boolean;
{ the x86 walk's frames as frames of either machine }
function FramesOf(const F: TFrameExArray): TDbgStackFrames;

implementation

uses
  SdFileNames, SdEncoding, SdDbgEval;

function LongPath(const S: string): string;
begin
  Result := UsablePath(DisplayPath(S));
end;

function FramesOf(const F: TFrameExArray): TDbgStackFrames;
var
  I: Integer;
begin
  SetLength(Result, Length(F));
  for I := 0 to High(F) do
  begin
    Result[I].Addr := F[I].Addr;
    Result[I].EBP := F[I].EBP;
    Result[I].ESP := F[I].ESP;
    Result[I].RetLoc := F[I].RetLoc;
    Result[I].Pushed := 0;
  end;
end;

{ the x64 unwind: SdDbgTarget.UnwindX64 through the view's memory and modules }

function TDbgProcessView.UnwindModule(Addr: TDbgAddr; out Base: TDbgAddr; out Table: PDbgUnwindTable): Boolean;
var
  M: TDbgModule;
begin
  M := ModuleByAddr(Addr);
  Result := M <> nil;
  if Result then
  begin
    Base := M.Base;
    Table := @M.Unwind;
  end
  else
  begin
    Base := 0;
    Table := nil;
  end;
end;

function TDbgProcessView.Unwind64(const Ctx: TDbgContext; Max: Integer): TDbgStackFrames;
begin
  Result := UnwindX64(Ctx, Max, ReadMemAt, UnwindModule);
end;

function IsAbsPath(const S: string): Boolean;
begin
  Result := (Length(S) > 2) and ((S[2] = ':') or ((S[1] = '\') and (S[2] = '\')));
end;

{ TDbgModule }

destructor TDbgModule.Destroy;
begin
  if OwnsInfo then Info.Free;
  SrcPaths.Free;
  ExpKeys.Free;
  inherited Destroy;
end;

{ TDbgProcessView }

constructor TDbgProcessView.Create;
begin
  inherited Create;
  InitializeCriticalSection(FLock);
  FModules := TList.Create;
  FOverlays := TList.Create;
  FSrcDirs := TStringList.Create;
end;

destructor TDbgProcessView.Destroy;
begin
  ClearModules;
  FModules.Free;
  FOverlays.Free;
  FSrcDirs.Free;
  DeleteCriticalSection(FLock);
  inherited Destroy;
end;

procedure TDbgProcessView.Lock;
begin
  EnterCriticalSection(FLock);
end;

procedure TDbgProcessView.Unlock;
begin
  LeaveCriticalSection(FLock);
end;


function TDbgProcessView.SourceByName(const Name: string): string;
begin
  Result := '';
end;

procedure TDbgProcessView.ModuleRemoving(M: TDbgModule);
begin
end;

procedure TDbgProcessView.ModuleAdded(M: TDbgModule);
begin
end;

function TDbgProcessView.ReadMemAt(Addr: TDbgAddr; var Buf; Size: Integer): Boolean;
begin
  Result := (Addr >= 0) and (Addr + Size <= $100000000) and ReadMemRaw(Cardinal(Addr), Buf, Size);
end;

{ '' when unreadable: export names are looked up, not shown. Read in pieces that end at a page's end, so that a name at
  the end of a readable page is read }
function TDbgProcessView.ReadCStrRaw(Addr: TDbgAddr; MaxLen: Integer): string;
const
  Piece = 64;
var
  Buf: array[0..Piece - 1] of Char;
  N, I: Integer;
begin
  Result := '';
  while Length(Result) < MaxLen do
  begin
    N := Piece - Integer(Addr and (Piece - 1));
    if not ReadMemAt(Addr, Buf, N) then
    begin
      Result := '';
      Exit;
    end;
    for I := 0 to N - 1 do
    begin
      if (Buf[I] = #0) or (Length(Result) >= MaxLen) then Exit;
      Result := Result + Buf[I];
    end;
    Inc(Addr, N);
  end;
end;

{ modules }

function TDbgProcessView.ImageMatches(Base: TDbgAddr; const LocalFile: string): Boolean;
const
  HeaderSize = $400;
var
  Mem: array[0..HeaderSize - 1] of Byte;
  Disk: string;
  H, D: TPEHeaderInfo;
  PE, I: Integer;
begin
  Result := False;
  if (LocalFile = '') or not FileExists(LocalFile) or not ReadMemAt(Base, Mem, HeaderSize) or
    not ParsePEHeader(Mem, HeaderSize, H) then Exit;
  Disk := ReadFileStart(LocalFile, HeaderSize);
  if (Length(Disk) < HeaderSize) or not ParsePEHeader(PChar(Disk)^, HeaderSize, D) then Exit;
  PE := PInteger(@Mem[$3C])^;
  if PInteger(@Disk[$3C + 1])^ <> PE then Exit;
  { the fields a build has, not the bytes: the loader rewrites the image base and zeroes some sections'
    file offsets in the image. The time stamp (file header + 8), the code and data sizes (optional header
    + 4, + 8), the checksum (+ 64), the entry point, the image's size, every section's place, sizes and
    flags }
  if (PCardinal(@Mem[PE + 8])^ <> PCardinal(@Disk[PE + 8 + 1])^) or
    not CompareMem(@Mem[PE + 24 + 4], @Disk[PE + 24 + 4 + 1], 8) or
    (PCardinal(@Mem[PE + 24 + 64])^ <> PCardinal(@Disk[PE + 24 + 64 + 1])^) or
    (H.EntryRVA <> D.EntryRVA) or (H.SizeOfImage <> D.SizeOfImage) or (Length(H.Sections) <> Length(D.Sections)) then
    Exit;
  for I := 0 to High(H.Sections) do
    if (H.Sections[I].VA <> D.Sections[I].VA) or (H.Sections[I].VSize <> D.Sections[I].VSize) or
      (H.Sections[I].RawSize <> D.Sections[I].RawSize) or (H.Sections[I].Flags <> D.Sections[I].Flags) then Exit;
  Result := True;
end;

function TDbgProcessView.AddModule(Base: TDbgAddr; const Path: string; Info: TTD32Info; OwnsInfo: Boolean): TDbgModule;
var
  Hdr: array[0..$3FF] of Byte;
  H: TPEHeaderInfo;
  I: Integer;
  VS: Cardinal;
begin
  Result := TDbgModule.Create;
  Result.Base := Base;
  Result.Path := Path;
  Result.Name := ExtractFileName(Path);
  Result.Info := Info;
  Result.OwnsInfo := OwnsInfo;
  Result.Size := $1000;
  // section table from the mapped image: its code sections
  if ReadMemAt(Base, Hdr, SizeOf(Hdr)) and ParsePEHeader(Hdr, SizeOf(Hdr), H) then
  begin
    Result.Size := H.SizeOfImage;
    for I := 0 to High(H.Sections) do
    begin
      VS := H.Sections[I].VSize;
      if H.Sections[I].RawSize > VS then VS := H.Sections[I].RawSize;
      if ((H.Sections[I].Flags and $20000020) <> 0) and (Result.ExecCount < 8) then
      begin
        Result.ExecLo[Result.ExecCount] := Base + H.Sections[I].VA;
        Result.ExecHi[Result.ExecCount] := Base + H.Sections[I].VA + VS;
        Inc(Result.ExecCount);
      end;
    end;
  end;
  if (Result.Size = $1000) and (Info <> nil) and (Info.SizeOfImage > 0) then Result.Size := Info.SizeOfImage;
  Lock;
  try
    FModules.Add(Result);
    ModuleAdded(Result);
  finally
    Unlock;
  end;
end;

{ under the lock: one thread adds and frees modules while another asks; a caller that uses the
  module afterwards holds the lock while it does }
function TDbgProcessView.ModuleByAddr(Addr: TDbgAddr): TDbgModule;
var
  I: Integer;
begin
  Lock;
  try
    for I := FOverlays.Count - 1 downto 0 do
    begin
      Result := TDbgModule(FOverlays[I]);
      if (Addr >= Result.ExecLo[0]) and (Addr < Result.ExecHi[0]) then Exit;
    end;
    for I := 0 to FModules.Count - 1 do
    begin
      Result := TDbgModule(FModules[I]);
      if (Addr >= Result.Base) and (Addr - Result.Base < Result.Size) then Exit;
    end;
    Result := nil;
  finally
    Unlock;
  end;
end;

function TDbgProcessView.ModuleByBase(Base: TDbgAddr): TDbgModule;
var
  I: Integer;
begin
  Lock;
  try
    for I := 0 to FModules.Count - 1 do
    begin
      Result := TDbgModule(FModules[I]);
      if Result.Base = Base then Exit;
    end;
    Result := nil;
  finally
    Unlock;
  end;
end;

procedure TDbgProcessView.RemoveModule(Base: TDbgAddr);
var
  I, J: Integer;
  M: TDbgModule;
begin
  Lock;
  try
    for I := 0 to FModules.Count - 1 do
    begin
      M := TDbgModule(FModules[I]);
      if M.Base = Base then
      begin
        { the code copied into its image goes with it }
        for J := FOverlays.Count - 1 downto 0 do
          if TDbgModule(FOverlays[J]).OverlayOf = M then
          begin
            ModuleRemoving(TDbgModule(FOverlays[J]));
            TObject(FOverlays[J]).Free;
            FOverlays.Delete(J);
          end;
        ModuleRemoving(M);
        FModules.Delete(I);
        M.Free;
        Break;
      end;
    end;
  finally
    Unlock;
  end;
end;

procedure TDbgProcessView.ClearModules;
var
  I: Integer;
begin
  Lock;
  try
    for I := 0 to FOverlays.Count - 1 do TObject(FOverlays[I]).Free;
    FOverlays.Clear;
    for I := 0 to FModules.Count - 1 do TObject(FModules[I]).Free;
    FModules.Clear;
  finally
    Unlock;
  end;
end;

function TDbgProcessView.ModuleCount: Integer;
begin
  Result := FModules.Count;
end;

function TDbgProcessView.AddOverlay(Host: TDbgModule; Lo, Hi, Base: TDbgAddr; Info: TTD32Info): TDbgModule;
begin
  Result := TDbgModule.Create;
  Result.OverlayOf := Host;
  Result.Base := Base;
  Result.Size := Cardinal(Hi - Base);
  Result.Path := Host.Path;
  Result.Name := Host.Name;
  Result.Info := Info;
  Result.OwnsInfo := False;
  Result.ExecLo[0] := Lo;
  Result.ExecHi[0] := Hi;
  Result.ExecCount := 1;
  Lock;
  try
    FOverlays.Add(Result);
  finally
    Unlock;
  end;
end;

function TDbgProcessView.OverlayCount: Integer;
begin
  Result := FOverlays.Count;
end;

function TDbgProcessView.Overlay(Index: Integer): TDbgModule;
begin
  Result := TDbgModule(FOverlays[Index]);
end;

class function TDbgProcessView.DebugInfoOf(const Path: string; Exe: Boolean): TTD32Info;
begin
  Result := nil;
  if not FileExists(Path) or SameText(ExtractFileExt(Path), '.drv') then Exit;
  // DLLs / packages built with -V carry their own TD32 information (or D6 Studio keeps it)
  Result := TTD32Info.Create;
  if Exe then
  begin
    Result.LoadAny(Path);
    if not (Result.HasTD32 or Result.IsMap) then FreeAndNil(Result);
  end
  else if not Result.LoadWithSide(Path) then
    FreeAndNil(Result);
end;

{ exports }

procedure TDbgProcessView.LoadExports(M: TDbgModule);
var
  Hdr: array[0..$3FF] of Byte;
  Dir: array[0..39] of Byte;
  H: TPEHeaderInfo;
  I, N: Integer;
  ExpRVA, ExpSize, NFuncs, NNames, AFuncs, ANames, AOrds, F: Cardinal;
begin
  if M.ExpLoaded then Exit;
  M.ExpLoaded := True;
  if not ReadMemAt(M.Base, Hdr, SizeOf(Hdr)) or not ParsePEHeader(Hdr, SizeOf(Hdr), H) then Exit;
  ExpRVA := H.ExportRVA;
  ExpSize := H.ExportSize;
  if (ExpRVA = 0) or not ReadMemAt(M.Base + ExpRVA, Dir, SizeOf(Dir)) then Exit;
  NFuncs := PCardinal(@Dir[20])^;
  NNames := PCardinal(@Dir[24])^;
  AFuncs := PCardinal(@Dir[28])^;
  ANames := PCardinal(@Dir[32])^;
  AOrds := PCardinal(@Dir[36])^;
  if (NFuncs = 0) or (NFuncs > 200000) or (NNames > NFuncs) then Exit;
  SetLength(M.ExpFuncs, NFuncs);
  if not ReadMemAt(M.Base + AFuncs, M.ExpFuncs[0], NFuncs * 4) then
  begin
    M.ExpFuncs := nil;
    Exit;
  end;
  if NNames > 0 then
  begin
    SetLength(M.ExpByName, NNames);
    SetLength(M.ExpOrd, NNames);
    if not ReadMemAt(M.Base + ANames, M.ExpByName[0], NNames * 4) or
      not ReadMemAt(M.Base + AOrds, M.ExpOrd[0], NNames * 2) then
    begin
      M.ExpByName := nil;
      M.ExpOrd := nil;
      Exit;
    end;
  end;
  // address sorted table of the named, non-forwarded code exports
  SetLength(M.ExpAddr, NNames);
  SetLength(M.ExpAddrName, NNames);
  N := 0;
  for I := 0 to Integer(NNames) - 1 do
    if M.ExpOrd[I] < NFuncs then
    begin
      F := M.ExpFuncs[M.ExpOrd[I]];
      if (F = 0) or ((F >= ExpRVA) and (F < ExpRVA + ExpSize)) then Continue;
      M.ExpAddr[N] := F;
      M.ExpAddrName[N] := M.ExpByName[I];
      Inc(N);
    end;
  SetLength(M.ExpAddr, N);
  SetLength(M.ExpAddrName, N);
  if N > 1 then SortPairs(M.ExpAddr, M.ExpAddrName, 0, N - 1);
  SetLength(M.ExpAddrNames, N);
end;

function TDbgProcessView.FindExport(M: TDbgModule; const Name: string): TDbgAddr;
var
  L, H, Mid, C: Integer;
  S: string;
begin
  Result := 0;
  Lock;
  try
    LoadExports(M);
  finally
    Unlock;
  end;
  L := 0;
  H := High(M.ExpByName);
  while L <= H do
  begin
    Mid := (L + H) shr 1;
    S := ReadCStrRaw(M.Base + M.ExpByName[Mid], 512);
    C := CompareStr(S, Name);
    if C = 0 then
    begin
      if M.ExpOrd[Mid] <= High(M.ExpFuncs) then Result := M.Base + M.ExpFuncs[M.ExpOrd[Mid]];
      Exit;
    end;
    if C < 0 then L := Mid + 1 else H := Mid - 1;
  end;
end;

{ 'TClass@Method' of every Delphi export of M ('@Unit@TClass@Method$signature') }
procedure TDbgProcessView.ExportKeys(M: TDbgModule);
var
  I, P: Integer;
  S, Key: string;
begin
  if M.ExpKeys <> nil then Exit;
  M.ExpKeys := TStringList.Create;
  LoadExports(M);
  for I := 0 to High(M.ExpByName) do
  begin
    S := ReadCStrRaw(M.Base + M.ExpByName[I], 256);
    if (S = '') or (S[1] <> '@') then Continue;
    P := Pos('$', S);
    if P > 0 then S := Copy(S, 1, P - 1);
    P := LastDelimiter('@', S);
    if P <= 1 then Continue;
    Key := Copy(S, P + 1, MaxInt);
    S := Copy(S, 1, P - 1);
    Key := Copy(S, LastDelimiter('@', S) + 1, MaxInt) + '@' + Key;
    if M.ExpOrd[I] <= High(M.ExpFuncs) then M.ExpKeys.AddObject(Key, TObject(I));
  end;
  M.ExpKeys.Sorted := True;
end;

{ the name of export I of the address sorted table (ExpAddr), read from the process once: the stack
  walk of every stop names its frames in the packages and system DLLs through the same ones }
function TDbgProcessView.ExportName(M: TDbgModule; I: Integer): string;
begin
  Lock;
  try
    Result := M.ExpAddrNames[I];
    if Result = '' then
    begin
      Result := ReadCStrRaw(M.Base + M.ExpAddrName[I], 256) + #0;
      M.ExpAddrNames[I] := Result;
    end;
  finally
    Unlock;
  end;
  SetLength(Result, Length(Result) - 1);
end;

function TDbgProcessView.NearestExport(M: TDbgModule; Addr: TDbgAddr; out Raw: string; out Ofs: Cardinal): Boolean;
var
  L, H, Mid, Best: Integer;
  RVA: Cardinal;
  S: string;
begin
  Result := False;
  Raw := '';
  Ofs := 0;
  if (M = nil) or (Addr < M.Base) then Exit;
  Lock;
  try
    LoadExports(M);
  finally
    Unlock;
  end;
  if Addr - M.Base >= M.Size then Exit;
  RVA := Cardinal(Addr - M.Base);
  Best := -1;
  L := 0;
  H := High(M.ExpAddr);
  while L <= H do
  begin
    Mid := (L + H) shr 1;
    if M.ExpAddr[Mid] <= RVA then
    begin
      Best := Mid;
      L := Mid + 1;
    end
    else
      H := Mid - 1;
  end;
  if Best < 0 then Exit;
  S := '';
  L := 0;
  while (Best >= 0) and (L < 12) do
  begin
    S := ExportName(M, Best);
    // Delphi packages also export data that lives between the routines (RTTI '@$xp$..',
    // class tables 'Unit@TClass@', variables): only names with a parameter signature are code
    if (S = '') or (S[1] <> '@') or (Pos('$q', S) > 0) then Break;
    S := '';
    Dec(Best);
    Inc(L);
  end;
  if (S = '') or (Best < 0) then Exit;
  Ofs := RVA - M.ExpAddr[Best];
  if Ofs > $4000 then Exit;       // too far from any export to mean anything
  Raw := S;
  Result := True;
end;

function TDbgProcessView.ExportAt(M: TDbgModule; Addr: TDbgAddr; out Name: string; out Ofs: Cardinal): Boolean;
begin
  Result := NearestExport(M, Addr, Name, Ofs);
  if Result and (Name[1] = '@') then Name := CleanProcName(Name);    // Delphi package export: Unit.Routine
end;

{ an export's name as the stacks show it: 'Unit.Routine' (Delphi), 'module.Name' (a DLL's) }
function ExportDisplayName(M: TDbgModule; const Raw: string): string;
begin
  if Raw[1] = '@' then
    Result := CleanProcName(Raw)                          // Delphi package export: Unit.Routine
  else
    Result := ChangeFileExt(M.Name, '') + '.' + Raw;      // plain DLL export
end;

function TDbgProcessView.ExportNameAt(M: TDbgModule; Addr: TDbgAddr): string;
var
  Ofs: Cardinal;
begin
  Result := '';
  if not NearestExport(M, Addr, Result, Ofs) then Exit;
  Result := ExportDisplayName(M, Result);
  if Ofs > 0 then Result := Format('%s+$%x', [Result, Ofs]);
end;

{ symbols }

function TDbgProcessView.IsCodeAddr(Addr: Cardinal): Boolean;
begin
  Result := IsCodeAt(Addr);
end;

function TDbgProcessView.IsCodeAt(Addr: TDbgAddr): Boolean;
var
  M: TDbgModule;
  I: Integer;
begin
  Result := False;
  M := ModuleByAddr(Addr);
  if M = nil then Exit;
  if M.ExecCount = 0 then
  begin
    Result := True;
    Exit;
  end;
  for I := 0 to M.ExecCount - 1 do
    if (Addr >= M.ExecLo[I]) and (Addr < M.ExecHi[I]) then
    begin
      Result := True;
      Exit;
    end;
end;

function TDbgProcessView.ProcAt(Addr: Cardinal; out Start: Cardinal): Boolean;
var
  S: TDbgAddr;
begin
  Result := ProcStartAt(Addr, S);
  Start := Cardinal(S);
end;

function TDbgProcessView.ProcStartAt(Addr: TDbgAddr; out Start: TDbgAddr): Boolean;
var
  M: TDbgModule;
  PI: Integer;
begin
  Result := False;
  Start := 0;
  M := ModuleByAddr(Addr);
  if (M = nil) or (M.Info = nil) then Exit;
  PI := M.Info.ProcByAddr(Cardinal(Addr - M.Base));
  if PI < 0 then Exit;
  Start := M.Base + M.Info.Procs[PI]^.Start;
  Result := True;
end;

function TDbgProcessView.IsRetInstr(Addr: Cardinal): Boolean;
var
  Info: TInstrInfo;
  Code: array[0..15] of Byte;
begin
  Result := ReadCode(Addr, Code, SizeOf(Code)) and DecodeInstr(@Code, SizeOf(Code), Addr, Info) and
    (Info.Kind = ikRet);
end;

function TDbgProcessView.FindLineAbs(Addr: TDbgAddr; out M: TDbgModule; out L: TTDLine): Boolean;
begin
  Result := False;
  FillChar(L, SizeOf(L), 0);
  Lock;
  try
    M := ModuleByAddr(Addr);
    if (M = nil) or (M.Info = nil) then Exit;
    Result := M.Info.AddrToLine(Cardinal(Addr - M.Base), L);
  finally
    Unlock;
  end;
end;

function TDbgProcessView.HasLineAbs(Addr: TDbgAddr): Boolean;
var
  M: TDbgModule;
  L: TTDLine;
begin
  Result := FindLineAbs(Addr, M, L);
end;

function TDbgProcessView.ResolveSource(M: TDbgModule; Src: Integer): string;
var
  Name, Dir, ExeDir, S: string;
  I: Integer;

  function TryFile(const F: string): Boolean;
  begin
    Result := FileExists(F);
    if Result then S := LongPath(ExpandFileName(F));
  end;

begin
  Result := '';
  if (M = nil) or (M.Info = nil) or (Src < 0) or (Src >= M.Info.SrcCount) then Exit;
  Lock;
  try
    if M.SrcPaths = nil then M.SrcPaths := TStringList.Create;
    while M.SrcPaths.Count < M.Info.SrcCount do M.SrcPaths.Add('');
    Result := M.SrcPaths[Src];
  finally
    Unlock;
  end;
  if (Result <> '') and (Result[1] = '*') then
  begin
    Delete(Result, 1, 1);
    Exit;
  end;
  if Result <> '' then Exit;
  { the compiler wrote the name in the system code page; D6 Studio's names are UTF-8 (UTF-8 mode) }
  Name := SystemToIde(M.Info.SrcName[Src]);
  S := '';
  ExeDir := ExtractFilePath(M.Path);
  if IsAbsPath(Name) then
    TryFile(Name);
  if S = '' then
  begin
    if not IsAbsPath(Name) then
    begin
      if not TryFile(ExeDir + Name) then
        for I := 0 to FSrcDirs.Count - 1 do
        begin
          Dir := IncludeTrailingPathDelimiter(FSrcDirs[I]);
          if TryFile(Dir + Name) then Break;
        end;
    end;
    if S = '' then
    begin
      // by bare file name
      if not TryFile(ExeDir + ExtractFileName(Name)) then
        for I := 0 to FSrcDirs.Count - 1 do
        begin
          Dir := IncludeTrailingPathDelimiter(FSrcDirs[I]);
          if TryFile(Dir + ExtractFileName(Name)) then Break;
        end;
    end;
  end;
  if S = '' then S := SourceByName(Name);
  Lock;
  try
    // '*' marks a failed lookup (the debugger retries them after the next AddBreakpoint)
    if S = '' then
      M.SrcPaths[Src] := '*' + Name
    else
      M.SrcPaths[Src] := S;
  finally
    Unlock;
  end;
  if S = '' then Result := Name else Result := S;
end;

function TDbgProcessView.PlaceOf(Addr: TDbgAddr; out P: TDbgPlace): Boolean;
var
  M: TDbgModule;
  PI: Integer;
  L: TTDLine;
  Raw: string;
  Ofs: Cardinal;
begin
  P.Routine := '';
  P.Start := 0;
  P.ModuleName := '';
  P.FileName := '';
  P.Line := 0;
  P.Exported := False;
  Result := False;
  M := ModuleByAddr(Addr);
  if M = nil then Exit;
  P.ModuleName := M.Name;
  Result := True;
  if M.Info = nil then
  begin
    // no debug information: the nearest exported symbol
    if NearestExport(M, Addr, Raw, Ofs) then
    begin
      P.Routine := ExportDisplayName(M, Raw);
      P.Start := Addr - Ofs;
      P.Exported := True;
    end;
    Exit;
  end;
  PI := M.Info.ProcByAddr(Cardinal(Addr - M.Base));
  if PI >= 0 then
  begin
    P.Routine := M.Info.ProcName(PI);
    P.Start := M.Base + M.Info.Procs[PI]^.Start;
  end;
  if M.Info.AddrToLine(Cardinal(Addr - M.Base), L) then
  begin
    P.Line := L.Line;
    P.FileName := ResolveSource(M, L.Src);
  end;
end;

function TDbgProcessView.LocationOf(Addr: TDbgAddr; out Frame: TDbgFrame): Boolean;
var
  P: TDbgPlace;
begin
  Result := PlaceOf(Addr, P);
  Frame.Address := Addr;
  Frame.FrameBase := 0;
  Frame.ProcName := P.Routine;
  if P.Exported and (Addr > P.Start) then Frame.ProcName := Format('%s+$%x', [P.Routine, Addr - P.Start]);
  Frame.ModuleName := P.ModuleName;
  Frame.FileName := P.FileName;
  Frame.Line := P.Line;
end;

end.
