{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdDbgHeap;

{ D6 Studio - a snapshot of the heap of a debugged program: the blocks its memory manager had allocated at one
  moment, counted and summed by what they hold (a row per class, AnsiString, other memory by size) and, when FastMM4
  ran in FullDebugMode, by the stack that allocated them (a row per place, its frames under it).

  The program's memory manager writes the blocks itself - the modernized RTL's System, or the FastMM4 unit in
  FullDebugMode: their HeapSnapshotProc, which the debugger calls in the program (TDebugger.TakeHeapSnapshot) - into a
  buffer of records that ReadHeapSnapshot reads: a header (signature 'D7HS', version 1, the size of a record, the
  depth of its stack, the count), then per block its address, size, class (0 none), kind (0 other memory, 1 an
  object, 2 an AnsiString) and the stack's return addresses. The classes are named and the frames resolved by the
  debugger's callbacks while the program still runs.

  A snapshot is saved as text (SaveToFile, LoadFromFile) and compared with an earlier one (CompareWith): each row gets
  the earlier count and bytes beside its own, a row the earlier one had alone is added with nothing. Nothing here
  depends on the debugger or the IDE. }

interface

uses
  SysUtils, Classes, SdDbgTarget, SdDbgModules, SdDbgLeaks;

const
  HeapSnapshotExt = '.d6heap';

type
  TDbgHeapNodeKind = (hnRoot, hnType, hnPlace, hnFrame);

  TDbgHeapNode = class
  private
    FItems: TList;
    FParent: TDbgHeapNode;
    function GetChild(I: Integer): TDbgHeapNode;
  public
    Kind: TDbgHeapNodeKind;
    Name: string;            // a type: the class, 'AnsiString', 'Other memory (...)'; a place, a frame: the routine
    Count, Bytes: Int64;     // the live blocks and their bytes (a frame: none)
    BaseCount, BaseBytes: Int64;   // ... in the snapshot compared with (CompareWith)
    Address: TDbgAddr;       // a frame's return address
    FileName: string;        // a frame's source file ('' none)
    Line: Integer;           // a frame's line (0 none)
    Tag: Integer;            // the view's (opened rows)
    constructor Create(AParent: TDbgHeapNode; AKind: TDbgHeapNodeKind; const AName: string);
    destructor Destroy; override;
    function ChildCount: Integer;
    property Children[I: Integer]: TDbgHeapNode read GetChild; default;
    property Parent: TDbgHeapNode read FParent;
    { what this row is matched by in another snapshot: a type's name, a place's frames }
    function Key: string;
    { a frame: its routine, file and line; a place: its first frame with a line }
    function Location: string;
    { the first frame with a source line at or below this row; nil none }
    function SourceFrame: TDbgHeapNode;
    { the children ordered by count (Col 1), bytes (2), the change of the count (3), of the bytes (4), or name
      (else); frames keep their order }
    procedure Sort(Col: Integer; Desc: Boolean);
  end;

  { the name of the class of the object Obj, whose class is ClassRef ('' unknown) }
  THeapClassNameFunc = function(ClassRef, Obj: TDbgAddr): string of object;

  TDbgHeapSnapshot = class
  private
    procedure ClearBase(N: TDbgHeapNode);
  public
    Module: string;          // the module whose memory manager it is
    Project: string;         // the project of the program
    Taken: TDateTime;
    StackDepth: Integer;     // the frames recorded per block (FullDebugMode), 0 none
    Count, Bytes: Int64;     // every block
    BaseCount, BaseBytes: Int64;   // ... of the snapshot compared with
    BaseName: string;        // the snapshot compared with ('' none): its time, or its file's name
    Types: TDbgHeapNode;     // a row per type
    Places: TDbgHeapNode;    // a row per allocation stack (FullDebugMode)
    constructor Create;
    destructor Destroy; override;
    procedure SaveToFile(const FileName: string);
    { raises when the file is not a snapshot }
    procedure LoadFromFile(const FileName: string);
    { Base's counts beside this snapshot's (Base is not kept); ClearCompare takes them away }
    procedure CompareWith(Base: TDbgHeapSnapshot; const Name: string);
    procedure ClearCompare;
    function Compared: Boolean;
  end;

{ the snapshot in Buf, the buffer a memory manager's HeapSnapshotProc wrote: its classes named by ClassName, its
  frames resolved by Resolve (nil: left as addresses); raises when Buf is not one }
function ReadHeapSnapshot(const Buf: string; ClassName: THeapClassNameFunc; Resolve: TLeakResolve): TDbgHeapSnapshot;
{ the rows of N and below as text: a line each, indented by its level, with its counts and their changes (Copy) }
function HeapText(N: TDbgHeapNode; Compared: Boolean): string;
{ a number of bytes as shown: '512 B', '12.4 KB', '3.1 MB' }
function HeapBytesText(Bytes: Int64): string;
{ a change as shown: '+12', '-3', '' none }
function HeapDeltaText(Delta: Int64; AsBytes: Boolean): string;

implementation

uses
  SdHash, SdFileNames;

const
  Signature = $53483744;               // 'D7HS'
  FileHeader = 'D6 Studio Heap Snapshot 1';
  HeaderSize = 20;
  RecordBase = 16;                     // a record's address, size, class and kind before its stack (version 1)
  RecordBase64 = 24;                   // ... version 2's: 64-bit addresses
  StringName = 'AnsiString';
  { other memory grouped by size: the upper bounds, the last one open }
  SizeBounds: array[0..7] of Int64 = (16, 64, 256, 1024, 4096, 65536, 1048576, 0);

{ ---------------------------------------------------------------- TDbgHeapNode }

constructor TDbgHeapNode.Create(AParent: TDbgHeapNode; AKind: TDbgHeapNodeKind; const AName: string);
begin
  inherited Create;
  FItems := TList.Create;
  Kind := AKind;
  Name := AName;
  FParent := AParent;
  if AParent <> nil then AParent.FItems.Add(Self);
end;

destructor TDbgHeapNode.Destroy;
var
  I: Integer;
begin
  for I := 0 to FItems.Count - 1 do TObject(FItems[I]).Free;
  FItems.Free;
  inherited Destroy;
end;

function TDbgHeapNode.GetChild(I: Integer): TDbgHeapNode;
begin
  Result := TDbgHeapNode(FItems[I]);
end;

function TDbgHeapNode.ChildCount: Integer;
begin
  Result := FItems.Count;
end;

function TDbgHeapNode.Key: string;
var
  I: Integer;
  F: TDbgHeapNode;
begin
  if Kind <> hnPlace then
  begin
    Result := Name;
    Exit;
  end;
  { the allocation's line: its first frame with a source line - FastMM4's stacks are raw, and return addresses left
    on the stack by earlier calls make the frames around it differ from block to block. Without one, the routines
    (a frame without a routine is named by its address); in both, names, not addresses: the same place in another
    run of the program, whose addresses may differ }
  F := SourceFrame;
  if F <> nil then
  begin
    Result := F.Name + ':' + IntToStr(F.Line) + ':' + F.FileName;
    Exit;
  end;
  Result := '';
  for I := 0 to ChildCount - 1 do
    Result := Result + Children[I].Name + ':' + IntToStr(Children[I].Line) + ';';
end;

function TDbgHeapNode.SourceFrame: TDbgHeapNode;
var
  I: Integer;
begin
  Result := nil;
  if Kind = hnFrame then
  begin
    if (Line > 0) and (FileName <> '') and not IsMemoryManagerFrame(Name) then Result := Self;
    Exit;
  end;
  for I := 0 to ChildCount - 1 do
  begin
    Result := Children[I].SourceFrame;
    if Result <> nil then Exit;
  end;
end;

function TDbgHeapNode.Location: string;
var
  F: TDbgHeapNode;
begin
  Result := '';
  case Kind of
    hnFrame:
      if Line > 0 then Result := Format('%s (%d)', [ExtractFileName(FileName), Line]);
    hnPlace:
      begin
        F := SourceFrame;
        if F <> nil then Result := F.Name + ', ' + F.Location;
      end;
  end;
end;

function CompareHeapNodes(A, B: TDbgHeapNode; Col: Integer): Integer;
var
  D: Int64;
begin
  case Col of
    1: D := A.Count - B.Count;
    2: D := A.Bytes - B.Bytes;
    3: D := (A.Count - A.BaseCount) - (B.Count - B.BaseCount);
    4: D := (A.Bytes - A.BaseBytes) - (B.Bytes - B.BaseBytes);
  else
    D := 0;
  end;
  if D < 0 then Result := -1 else if D > 0 then Result := 1 else Result := 0;
  if Result = 0 then Result := CompareText(A.Name, B.Name);
end;

var
  SortCol: Integer;
  SortDesc: Boolean;

function SortHeapNodes(Item1, Item2: Pointer): Integer;
begin
  Result := CompareHeapNodes(TDbgHeapNode(Item1), TDbgHeapNode(Item2), SortCol);
  if SortDesc then Result := -Result;
end;

procedure TDbgHeapNode.Sort(Col: Integer; Desc: Boolean);
var
  I: Integer;
begin
  if (ChildCount = 0) or (Children[0].Kind = hnFrame) then Exit;
  SortCol := Col;
  SortDesc := Desc;
  FItems.Sort(SortHeapNodes);
  for I := 0 to ChildCount - 1 do Children[I].Sort(Col, Desc);
end;

{ ---------------------------------------------------------------- reading a snapshot }

{ the type row of other memory of Size bytes }
function OtherName(Size: Int64): string;
var
  I: Integer;
  Lo: Int64;
begin
  Lo := 1;
  for I := 0 to High(SizeBounds) - 1 do
  begin
    if Size <= SizeBounds[I] then
    begin
      Result := Format('Other memory (%s - %s)', [HeapBytesText(Lo), HeapBytesText(SizeBounds[I])]);
      Exit;
    end;
    Lo := SizeBounds[I] + 1;
  end;
  Result := Format('Other memory (over %s)', [HeapBytesText(Lo - 1)]);
end;

{ the row of Name under Root (made when Root has none), found through Map }
function RowOf(Root: TDbgHeapNode; Map: TTextMap; Kind: TDbgHeapNodeKind; const Name: string): TDbgHeapNode;
var
  Obj: TObject;
begin
  if Map.Find(Name, Obj) then
  begin
    Result := TDbgHeapNode(Obj);
    Exit;
  end;
  Result := TDbgHeapNode.Create(Root, Kind, Name);
  Map.Add(Name, Result);
end;

function ReadHeapSnapshot(const Buf: string; ClassName: THeapClassNameFunc; Resolve: TLeakResolve): TDbgHeapSnapshot;
type
  PCardinals = ^TCardinals;
  TCardinals = array[0..MaxInt div 8] of Cardinal;
var
  H: PCardinals;
  R: PChar;
  N, RecSize, Depth, I, K, PtrSize, Base: Integer;
  OfsSize, OfsClass, OfsKind: Integer;
  Name, StackKey: string;
  Types, Places, Classes, Frames: TTextMap;
  Obj: TObject;
  T, P, F: TDbgHeapNode;
  Fr: TDbgFrame;
  Size: Int64;
  Cls: TDbgAddr;

  { the value of PtrSize bytes at Ofs of the record }
  function Ptr(Ofs: Integer): TDbgAddr;
  begin
    Result := 0;
    Move(R[Ofs], Result, PtrSize);
  end;

  function Card(Ofs: Integer): Cardinal;
  begin
    Move(R[Ofs], Result, 4);
  end;

  { the stack's return address K }
  function Frame(K: Integer): TDbgAddr;
  begin
    Result := Ptr(Base + K * PtrSize);
  end;

begin
  if Length(Buf) < HeaderSize then raise Exception.Create('The heap snapshot is empty.');
  H := Pointer(Buf);
  { version 1: 32-bit addresses (Delphi 6's memory managers); 2: 64-bit (the FastMM4 unit in a Win64 program) }
  if (H[0] <> Signature) or ((H[1] <> 1) and (H[1] <> 2)) then
    raise Exception.Create('The program wrote no heap snapshot D6 Studio reads.');
  if H[1] = 2 then
  begin
    PtrSize := 8;
    Base := RecordBase64;
    OfsSize := 8;
    OfsClass := 12;
    OfsKind := 20;
  end
  else
  begin
    PtrSize := 4;
    Base := RecordBase;
    OfsSize := 4;
    OfsClass := 8;
    OfsKind := 12;
  end;
  RecSize := H[2];
  Depth := H[3];
  N := H[4];
  if (RecSize < Base + Depth * PtrSize) or (HeaderSize + Int64(N) * RecSize > Length(Buf)) then
    raise Exception.Create('The heap snapshot is cut short.');
  Result := TDbgHeapSnapshot.Create;
  Types := TTextMap.Create(256);
  Places := TTextMap.Create(1024);
  Classes := TTextMap.Create(256);
  Frames := TTextMap.Create(1024);
  try
    Result.StackDepth := Depth;
    Result.Taken := Now;
    for I := 0 to N - 1 do
    begin
      R := PChar(Buf) + HeaderSize + I * RecSize;
      Size := Card(OfsSize);
      case Card(OfsKind) of
        1:
          begin
            { a class named once: the first object of it }
            Cls := Ptr(OfsClass);
            if Classes.Find(IntToHex(Cls, 8), Obj) then Name := TDbgHeapNode(Obj).Name
            else
            begin
              Name := '';
              if Assigned(ClassName) then Name := ClassName(Cls, Ptr(0));
              if Name = '' then Name := Format('Object of class $%.8x', [Cls]);
              Classes.Add(IntToHex(Cls, 8), RowOf(Result.Types, Types, hnType, Name));
            end;
          end;
        2: Name := StringName;
      else
        Name := OtherName(Size);
      end;
      T := RowOf(Result.Types, Types, hnType, Name);
      Inc(T.Count);
      Inc(T.Bytes, Size);
      Inc(Result.Count);
      Inc(Result.Bytes, Size);
      if Depth = 0 then Continue;
      { the place: the stack's return addresses, the empty ones (the end of a short stack) left out }
      StackKey := '';
      for K := 0 to Depth - 1 do
        if Frame(K) <> 0 then StackKey := StackKey + IntToHex(Frame(K), 8);
      if not Places.Find(StackKey, Obj) then
      begin
        P := TDbgHeapNode.Create(Result.Places, hnPlace, '');
        Places.Add(StackKey, P);
        for K := 0 to Depth - 1 do
        begin
          if Frame(K) = 0 then Continue;
          F := TDbgHeapNode.Create(P, hnFrame, '');
          F.Address := Frame(K);
          { a return address: the call before it is the line }
          if Assigned(Resolve) and Resolve(F.Address - 1, Fr) then
          begin
            F.Name := Fr.ProcName;
            F.FileName := Fr.FileName;
            F.Line := Fr.Line;
          end;
          if F.Name = '' then F.Name := Format('$%.8x', [F.Address]);
        end;
        if P.SourceFrame <> nil then P.Name := P.SourceFrame.Name
        else
        begin
          { the first frame past the memory manager's own (FastMM4's, a Win64 build's) }
          K := 0;
          while (K < P.ChildCount - 1) and IsMemoryManagerFrame(P[K].Name) do Inc(K);
          if P.ChildCount > 0 then P.Name := P[K].Name else P.Name := '(no stack)';
        end;
        Obj := P;
      end;
      P := TDbgHeapNode(Obj);
      Inc(P.Count);
      Inc(P.Bytes, Size);
    end;
    { places with the same routines and lines (other addresses of one line) as one }
    Frames.Clear;
    for I := Result.Places.ChildCount - 1 downto 0 do
    begin
      P := Result.Places[I];
      if Frames.Find(P.Key, Obj) then
      begin
        Inc(TDbgHeapNode(Obj).Count, P.Count);
        Inc(TDbgHeapNode(Obj).Bytes, P.Bytes);
        Result.Places.FItems.Delete(I);
        P.Free;
      end
      else
        Frames.Add(P.Key, P);
    end;
    Result.Types.Sort(2, True);
    Result.Places.Sort(2, True);
  except
    Result.Free;
    raise;
  end;
  Frames.Free;
  Classes.Free;
  Places.Free;
  Types.Free;
end;

{ ---------------------------------------------------------------- TDbgHeapSnapshot }

constructor TDbgHeapSnapshot.Create;
begin
  inherited Create;
  Types := TDbgHeapNode.Create(nil, hnRoot, 'Types');
  Places := TDbgHeapNode.Create(nil, hnRoot, 'Places');
end;

destructor TDbgHeapSnapshot.Destroy;
begin
  Types.Free;
  Places.Free;
  inherited Destroy;
end;

function TDbgHeapSnapshot.Compared: Boolean;
begin
  Result := BaseName <> '';
end;

procedure TDbgHeapSnapshot.ClearBase(N: TDbgHeapNode);
var
  I: Integer;
begin
  for I := N.ChildCount - 1 downto 0 do
    if (N[I].Count = 0) and (N[I].Kind <> hnFrame) then
    begin
      { a row only the earlier snapshot had }
      N[I].Free;
      N.FItems.Delete(I);
    end
    else
    begin
      N[I].BaseCount := 0;
      N[I].BaseBytes := 0;
    end;
end;

procedure TDbgHeapSnapshot.ClearCompare;
begin
  ClearBase(Types);
  ClearBase(Places);
  BaseCount := 0;
  BaseBytes := 0;
  BaseName := '';
end;

procedure TDbgHeapSnapshot.CompareWith(Base: TDbgHeapSnapshot; const Name: string);

  procedure Match(Mine, Theirs: TDbgHeapNode);
  var
    Map: TTextMap;
    I, K: Integer;
    Obj: TObject;
    N, B, F: TDbgHeapNode;
  begin
    Map := TTextMap.Create(1024);
    try
      for I := 0 to Mine.ChildCount - 1 do Map.Add(Mine[I].Key, Mine[I]);
      for I := 0 to Theirs.ChildCount - 1 do
      begin
        B := Theirs[I];
        { a row the earlier snapshot itself had only from the one it was compared with }
        if B.Count = 0 then Continue;
        if Map.Find(B.Key, Obj) then N := TDbgHeapNode(Obj)
        else
        begin
          { gone since: a row of nothing, with the earlier one's frames }
          N := TDbgHeapNode.Create(Mine, B.Kind, B.Name);
          for K := 0 to B.ChildCount - 1 do
          begin
            F := TDbgHeapNode.Create(N, hnFrame, B[K].Name);
            F.Address := B[K].Address;
            F.FileName := B[K].FileName;
            F.Line := B[K].Line;
          end;
          Map.Add(N.Key, N);
        end;
        N.BaseCount := B.Count;
        N.BaseBytes := B.Bytes;
      end;
    finally
      Map.Free;
    end;
  end;

begin
  ClearCompare;
  if Base = nil then Exit;
  Match(Types, Base.Types);
  Match(Places, Base.Places);
  BaseCount := Base.Count;
  BaseBytes := Base.Bytes;
  BaseName := Name;
end;

procedure TDbgHeapSnapshot.SaveToFile(const FileName: string);
var
  L: TStringList;

  procedure Rows(Root: TDbgHeapNode);
  var
    I, K: Integer;
    N: TDbgHeapNode;
  begin
    for I := 0 to Root.ChildCount - 1 do
    begin
      N := Root[I];
      if N.Count = 0 then Continue;          // a row of the snapshot compared with
      L.Add(Format('%d'#9'%d'#9'%s', [N.Count, N.Bytes, N.Name]));
      for K := 0 to N.ChildCount - 1 do
        L.Add(Format(#9'%.8x'#9'%d'#9'%s'#9'%s', [N[K].Address, N[K].Line, N[K].FileName, N[K].Name]));
    end;
  end;

begin
  L := TStringList.Create;
  try
    L.Add(FileHeader);
    L.Add('Module=' + Module);
    L.Add('Project=' + Project);
    L.Add('Taken=' + FormatDateTime('yyyy-mm-dd hh:nn:ss', Taken));
    L.Add('StackDepth=' + IntToStr(StackDepth));
    L.Add(Format('Count=%d', [Count]));
    L.Add(Format('Bytes=%d', [Bytes]));
    L.Add('[Types]');
    Rows(Types);
    L.Add('[Places]');
    Rows(Places);
    ForceDirectories(ExtractFilePath(FileName));
    WriteFileU(FileName, L.Text);
  finally
    L.Free;
  end;
end;

procedure TDbgHeapSnapshot.LoadFromFile(const FileName: string);
var
  L, Cells: TStringList;
  I: Integer;
  S, Section: string;
  Root, Row, F: TDbgHeapNode;
begin
  L := TStringList.Create;
  Cells := TStringList.Create;
  try
    L.Text := ReadFileU(FileName);
    if (L.Count = 0) or (L[0] <> FileHeader) then
      raise Exception.CreateFmt('%s is not a heap snapshot of D6 Studio.', [ExtractFileName(FileName)]);
    Types.Free;
    Places.Free;
    Types := TDbgHeapNode.Create(nil, hnRoot, 'Types');
    Places := TDbgHeapNode.Create(nil, hnRoot, 'Places');
    Section := '';
    Row := nil;
    for I := 1 to L.Count - 1 do
    begin
      S := L[I];
      if S = '' then Continue;
      if (S[1] = '[') and (S[Length(S)] = ']') then
      begin
        Section := S;
        Row := nil;
        Continue;
      end;
      if Section = '' then
      begin
        if Pos('Module=', S) = 1 then Module := Copy(S, 8, MaxInt)
        else if Pos('Project=', S) = 1 then Project := Copy(S, 9, MaxInt)
        else if Pos('Taken=', S) = 1 then
          Taken := EncodeDate(StrToIntDef(Copy(S, 7, 4), 2000), StrToIntDef(Copy(S, 12, 2), 1),
            StrToIntDef(Copy(S, 15, 2), 1)) + EncodeTime(StrToIntDef(Copy(S, 18, 2), 0),
            StrToIntDef(Copy(S, 21, 2), 0), StrToIntDef(Copy(S, 24, 2), 0), 0)
        else if Pos('StackDepth=', S) = 1 then StackDepth := StrToIntDef(Copy(S, 12, MaxInt), 0)
        else if Pos('Count=', S) = 1 then Count := StrToInt64Def(Copy(S, 7, MaxInt), 0)
        else if Pos('Bytes=', S) = 1 then Bytes := StrToInt64Def(Copy(S, 7, MaxInt), 0);
        Continue;
      end;
      { the fields between tabs, empty ones too }
      Cells.Text := StringReplace(S, #9, #13#10, [rfReplaceAll]);
      if S[Length(S)] = #9 then Cells.Add('');
      if Section = '[Types]' then Root := Types else Root := Places;
      if S[1] = #9 then
      begin
        { a frame of the place before: (nothing,) address, line, file, routine }
        if (Row = nil) or (Cells.Count < 5) then Continue;
        F := TDbgHeapNode.Create(Row, hnFrame, Cells[4]);
        F.Address := StrToInt64Def('$' + Cells[1], 0);
        F.Line := StrToIntDef(Cells[2], 0);
        F.FileName := Cells[3];
      end
      else if Cells.Count >= 3 then
      begin
        if Root = Types then Row := TDbgHeapNode.Create(Root, hnType, Cells[2])
        else Row := TDbgHeapNode.Create(Root, hnPlace, Cells[2]);
        Row.Count := StrToInt64Def(Cells[0], 0);
        Row.Bytes := StrToInt64Def(Cells[1], 0);
      end;
    end;
  finally
    Cells.Free;
    L.Free;
  end;
end;

{ ---------------------------------------------------------------- texts }

function HeapBytesText(Bytes: Int64): string;
begin
  if (Bytes < 1024) and (Bytes > -1024) then Result := Format('%d B', [Bytes])
  else if (Bytes < 1048576) and (Bytes > -1048576) then Result := Format('%.1f KB', [Bytes / 1024])
  else Result := Format('%.1f MB', [Bytes / 1048576]);
end;

function HeapDeltaText(Delta: Int64; AsBytes: Boolean): string;
begin
  if Delta = 0 then Result := ''
  else if AsBytes then Result := HeapBytesText(Delta)
  else Result := IntToStr(Delta);
  if Delta > 0 then Result := '+' + Result;
end;

function HeapText(N: TDbgHeapNode; Compared: Boolean): string;

  procedure Add(R: TDbgHeapNode; Level: Integer; var S: string);
  var
    I: Integer;
    Line: string;
  begin
    if R.Kind <> hnRoot then
    begin
      Line := StringOfChar(' ', Level * 2) + R.Name;
      if R.Kind = hnFrame then
      begin
        if R.Location <> '' then Line := Line + #9 + R.Location;
      end
      else
      begin
        Line := Line + Format(#9'%d'#9'%d', [R.Count, R.Bytes]);
        if Compared then Line := Line + #9 + HeapDeltaText(R.Count - R.BaseCount, False) + #9 +
          HeapDeltaText(R.Bytes - R.BaseBytes, False);
      end;
      S := S + Line + #13#10;
    end;
    for I := 0 to R.ChildCount - 1 do Add(R[I], Level + Ord(R.Kind <> hnRoot), S);
  end;

begin
  Result := '';
  Add(N, 0, Result);
end;

end.
