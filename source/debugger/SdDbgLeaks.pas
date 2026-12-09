{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdDbgLeaks;

{ D6 Studio - FastMM4's report of the memory a debugged program leaked, as a tree: a report per
  module whose memory manager reported (lnReport), what leaked in it (lnType: a class, AnsiString,
  Unknown, the medium and large blocks), and from FullDebugMode's event log every leaked block
  (lnBlock) with the stack that allocated it (lnFrame).

  FastMM4 shows its report in a message box titled '<module>: Memory Leak Detected' when the program
  ends (System's FastMM4 when ReportMemoryLeaksOnShutdown is set, the FastMM4 unit in FullDebugMode
  under a debugger). ParseLeakMessage reads the box's text; ParseLeakLog adds the blocks of the
  event log FullDebugMode wrote before the box, '<module>_MemoryManager_EventLog.txt'. The frames
  are only addresses here: the debugger resolves them while the program still runs (ResolveFrames).
  Nothing here depends on the debugger or the IDE. }

interface

uses
  SysUtils, Classes, SdDbgModules, SdDbgTarget;

const
  LeakBoxTitle = 'Memory Leak Detected';            // FastMM4's LeakMessageTitle
  LeakBoxTitleRtl = 'Unexpected Memory Leak';      // RAD Studio's own memory manager's (a 64-bit program's)
  LeakLogSuffix = '_MemoryManager_EventLog.txt';    // FastMM4's LogFileExtension

type
  TDbgLeakNodeKind = (lnReport, lnType, lnBlock, lnFrame);

  TDbgLeakNode = class
  private
    FItems: TList;
    FParent: TDbgLeakNode;
    function GetChild(I: Integer): TDbgLeakNode;
  public
    Kind: TDbgLeakNodeKind;
    Name: string;          // the module; the type's name; 'Block of N bytes'; the routine
    Count: Integer;        // the blocks of a report or a type, 1 for a block
    MinBytes, MaxBytes: Integer;   // the sizes of a type's blocks (a range of FastMM4's), a block's
    Address: TDbgAddr;     // a frame's return address
    FileName: string;      // a frame's source file ('' none); a report's event log
    Line: Integer;         // a frame's line (0 none)
    Text: string;          // a report: FastMM4's message; a block: its allocation and thread
    Tag: Integer;          // the view's (opened rows)
    constructor Create(AParent: TDbgLeakNode; AKind: TDbgLeakNodeKind; const AName: string);
    destructor Destroy; override;
    function ChildCount: Integer;
    { Child (a node without a parent) becomes the last child }
    procedure Add(Child: TDbgLeakNode);
    property Children[I: Integer]: TDbgLeakNode read GetChild; default;
    property Parent: TDbgLeakNode read FParent;
    { the sizes as shown: 'N', 'N - M' }
    function SizeText: string;
    { a frame: its routine, file and line; a block: its SourceFrame's }
    function Location: string;
    { the block's frame that shows where it was allocated: the first one with a source line outside the
      FastMM4 unit, else the first; nil: no frames }
    function SourceFrame: TDbgLeakNode;
    { the first frame at or below this row with a source line - a block's allocation, a type's first
      such block's, a report's first such type's -; nil none (LeakNoCodeText says why) }
    function FirstSourceFrame: TDbgLeakNode;
    { the children ordered by count (Col 1), size (2) or name (else); frames keep their order }
    procedure Sort(Col: Integer; Desc: Boolean);
  end;

  { what a type row stands for: objects of a class, strings, other memory (FastMM4's Unknown - GetMem, New,
    dynamic arrays, a list's own array - and the medium and large blocks) }
  TDbgLeakTypeKind = (ltClass, ltString, ltOther);

  { the frames' addresses resolved: Addr gives the routine, file and line of a return address }
  TLeakResolve = function(Addr: TDbgAddr; out Frame: TDbgFrame): Boolean of object;

{ Caption is FastMM4's leak box's title: Module gets its module's file name }
function IsLeakCaption(const Caption: string; out Module: string): Boolean;
{ the event log FullDebugMode writes for the module at ModulePath }
function LeakLogName(const ModulePath: string): string;
{ the report of FastMM4's message Text of Module }
function ParseLeakMessage(const Module, Text: string): TDbgLeakNode;
{ the leaked blocks of LogText (the part of the event log the run wrote) added to Report under their
  types (a type the message lacks is added) }
procedure ParseLeakLog(Report: TDbgLeakNode; const LogText: string);
{ every frame of Report named and placed by Resolve }
procedure ResolveFrames(Report: TDbgLeakNode; Resolve: TLeakResolve);
{ Report as text: a line per row, indented by its level (Copy) }
function LeakText(Node: TDbgLeakNode): string;
{ where the row N was allocated as shown: a frame's file and line, a block's first line of code with its
  allocation number and thread }
function LeakWhere(N: TDbgLeakNode): string;
{ what the type row N stands for }
function LeakTypeKind(N: TDbgLeakNode): TDbgLeakTypeKind;
{ the name a row is shown with: FastMM4's Unknown as what it is }
function LeakCaption(N: TDbgLeakNode): string;
{ what a type row holds, for its hint ('' a class) }
function LeakTypeHint(N: TDbgLeakNode): string;
{ why the row N has no line of code to go to, and what gives it one }
function LeakNoCodeText(N: TDbgLeakNode): string;
{ the row N or a row below it is a frame of an allocation's stack: FastMM4 ran in FullDebugMode }
function LeakHasStacks(N: TDbgLeakNode): Boolean;
{ the frame of routine Name is the memory manager's own: the FastMM4 unit's, which a Win64 build compiles from its
  source with the program's debug information, so its frames have lines }
function IsMemoryManagerFrame(const Name: string): Boolean;

implementation

const
  LeakedHeader = 'A memory block has been leaked. The size is: ';
  ThreadPart = 'allocated by thread 0x';
  StackPart = 'at the time was:';
  ClassPart = 'object of class: ';
  AllocPart = 'The allocation number is: ';
  LargePart = 'medium and large blocks are';
  LargeName = 'Medium and large blocks';
  UnknownName = 'Unknown';                         // FastMM4's UnknownClassNameMsg
  OtherCaption = 'Other memory (GetMem, records, arrays)';
  NoStackText = 'FastMM4 records where a block was allocated only in FullDebugMode: Record Stacks puts the ' +
    'FastMM4 unit first in the project''s uses clause, under the define FULLDEBUG, and runs the program again.';
  NoLineText = 'The stack that allocated this block has no line of the program''s code: its routines have no ' +
    'debug information. Project | Options | Compiler | Debug information gives the program''s units lines, ' +
    'Use Debug DCUs Delphi''s.';

constructor TDbgLeakNode.Create(AParent: TDbgLeakNode; AKind: TDbgLeakNodeKind; const AName: string);
begin
  inherited Create;
  FItems := TList.Create;
  Kind := AKind;
  Name := AName;
  FParent := AParent;
  if AParent <> nil then AParent.FItems.Add(Self);
end;

destructor TDbgLeakNode.Destroy;
var
  I: Integer;
begin
  for I := 0 to FItems.Count - 1 do TObject(FItems[I]).Free;
  FItems.Free;
  inherited Destroy;
end;

function TDbgLeakNode.GetChild(I: Integer): TDbgLeakNode;
begin
  Result := TDbgLeakNode(FItems[I]);
end;

function TDbgLeakNode.ChildCount: Integer;
begin
  Result := FItems.Count;
end;

procedure TDbgLeakNode.Add(Child: TDbgLeakNode);
begin
  Child.FParent := Self;
  FItems.Add(Child);
end;

function TDbgLeakNode.SizeText: string;
begin
  if (Kind = lnFrame) or (MaxBytes = 0) then Result := ''
  else if MinBytes = MaxBytes then Result := IntToStr(MaxBytes)
  else Result := Format('%d - %d', [MinBytes, MaxBytes]);
end;

function TDbgLeakNode.FirstSourceFrame: TDbgLeakNode;
var
  I: Integer;
begin
  Result := nil;
  case Kind of
    lnFrame:
      if (Line > 0) and (FileName <> '') then Result := Self;
    lnBlock:
      begin
        Result := SourceFrame;
        if (Result <> nil) and ((Result.Line = 0) or (Result.FileName = '')) then Result := nil;
      end;
  else
    for I := 0 to ChildCount - 1 do
    begin
      Result := Children[I].FirstSourceFrame;
      if Result <> nil then Exit;
    end;
  end;
end;

function IsMemoryManagerFrame(const Name: string): Boolean;
const
  MemoryManagerUnit = 'FastMM4.';
begin
  Result := SameText(Copy(Name, 1, Length(MemoryManagerUnit)), MemoryManagerUnit);
end;

function TDbgLeakNode.SourceFrame: TDbgLeakNode;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to ChildCount - 1 do
    if Children[I].Kind = lnFrame then
    begin
      if Result = nil then Result := Children[I];
      if (Children[I].Line > 0) and not IsMemoryManagerFrame(Children[I].Name) then
      begin
        Result := Children[I];
        Exit;
      end;
    end;
end;

function TDbgLeakNode.Location: string;
var
  F: TDbgLeakNode;
begin
  Result := '';
  case Kind of
    lnFrame:
      if Line > 0 then Result := Format('%s (%d)', [ExtractFileName(FileName), Line]);
    lnBlock:
      begin
        F := SourceFrame;
        if F <> nil then
        begin
          Result := F.Name;
          if F.Line > 0 then Result := Result + ', ' + F.Location;
        end;
      end;
  end;
end;

function CompareNodes(A, B: TDbgLeakNode; Col: Integer): Integer;
begin
  case Col of
    1: Result := A.Count - B.Count;
    2: Result := A.MaxBytes - B.MaxBytes;
  else
    Result := 0;
  end;
  if Result = 0 then Result := CompareText(A.Name, B.Name);
end;

procedure TDbgLeakNode.Sort(Col: Integer; Desc: Boolean);
var
  I, J: Integer;
  P: Pointer;
  C: Integer;
begin
  if (ChildCount = 0) or (Children[0].Kind = lnFrame) then Exit;
  { insertion sort: stable, and the lists are short }
  for I := 1 to FItems.Count - 1 do
  begin
    P := FItems[I];
    J := I - 1;
    while J >= 0 do
    begin
      C := CompareNodes(TDbgLeakNode(FItems[J]), TDbgLeakNode(P), Col);
      if Desc then C := -C;
      if C <= 0 then Break;
      FItems[J + 1] := FItems[J];
      Dec(J);
    end;
    FItems[J + 1] := P;
  end;
  for I := 0 to ChildCount - 1 do Children[I].Sort(Col, Desc);
end;

function IsLeakCaption(const Caption: string; out Module: string): Boolean;
var
  N: Integer;
begin
  Module := '';
  N := Length(Caption) - Length(LeakBoxTitle);
  Result := (N >= 0) and (Copy(Caption, N + 1, MaxInt) = LeakBoxTitle);
  if not Result then
  begin
    N := Length(Caption) - Length(LeakBoxTitleRtl);
    Result := (N >= 0) and (Copy(Caption, N + 1, MaxInt) = LeakBoxTitleRtl);
  end;
  if Result and (N > 2) and (Copy(Caption, N - 1, 2) = ': ') then Module := Copy(Caption, 1, N - 2);
end;

function LeakLogName(const ModulePath: string): string;
begin
  { FastMM4 puts the suffix in place of the module's last four characters, its extension }
  Result := Copy(ModulePath, 1, Length(ModulePath) - 4) + LeakLogSuffix;
end;

{ the number at the start of S (decimal, or hexadecimal with Hex), S past it }
function TakeNumber(var S: string; Hex: Boolean): Int64;
var
  I: Integer;
begin
  S := TrimLeft(S);
  I := 1;
  if Hex then
    while (I <= Length(S)) and (S[I] in ['0'..'9', 'A'..'F', 'a'..'f']) do Inc(I)
  else
    while (I <= Length(S)) and (S[I] in ['0'..'9']) do Inc(I);
  if I = 1 then Result := -1
  else if Hex then Result := StrToInt64Def('$' + Copy(S, 1, I - 1), -1)
  else Result := StrToInt64Def(Copy(S, 1, I - 1), -1);
  Delete(S, 1, I - 1);
end;

function FindType(Report: TDbgLeakNode; const Name: string; Bytes: Integer): TDbgLeakNode;
var
  I: Integer;
  T: TDbgLeakNode;
begin
  Result := nil;
  for I := 0 to Report.ChildCount - 1 do
  begin
    T := Report[I];
    if SameText(T.Name, Name) and ((Bytes < 0) or (Bytes >= T.MinBytes) and (Bytes <= T.MaxBytes)) then
    begin
      Result := T;
      Exit;
    end;
  end;
end;

{ the type Name, its sizes widened by Lo to Hi bytes (FastMM4 lists a type once per range of sizes),
  made when the report has none (Count not yet added) }
function TypeOf(Report: TDbgLeakNode; const Name: string; Lo, Hi: Integer): TDbgLeakNode;
begin
  Result := FindType(Report, Name, -1);
  if Result <> nil then
  begin
    if Lo < Result.MinBytes then Result.MinBytes := Lo;
    if Hi > Result.MaxBytes then Result.MaxBytes := Hi;
    Exit;
  end;
  Result := TDbgLeakNode.Create(Report, lnType, Name);
  Result.MinBytes := Lo;
  Result.MaxBytes := Hi;
end;

function ParseLeakMessage(const Module, Text: string): TDbgLeakNode;
var
  Lines: TStringList;
  I, P: Integer;
  S, Item, Name: string;
  Lo, Hi, N: Int64;
  T: TDbgLeakNode;
begin
  Result := TDbgLeakNode.Create(nil, lnReport, Module);
  Result.Text := Text;
  Lines := TStringList.Create;
  try
    Lines.Text := Text;
    for I := 0 to Lines.Count - 1 do
    begin
      S := Lines[I];
      { '13 - 20 bytes: TFoo x 1, AnsiString x 2' }
      Item := S;
      Lo := TakeNumber(Item, False);
      if (Lo >= 0) and (Copy(Item, 1, 3) = ' - ') then
      begin
        Delete(Item, 1, 3);
        Hi := TakeNumber(Item, False);
        P := Pos(' bytes: ', Item);
        if (Hi < 0) or (P <> 1) then Continue;
        Delete(Item, 1, Length(' bytes: '));
        while Item <> '' do
        begin
          P := Pos(', ', Item);
          if P = 0 then P := Length(Item) + 1;
          S := Copy(Item, 1, P - 1);
          Delete(Item, 1, P + 1);
          P := Length(S);
          while (P > 0) and (S[P] <> 'x') do Dec(P);
          if (P < 2) or (S[P - 1] <> ' ') then Continue;
          Name := Trim(Copy(S, 1, P - 2));
          S := Copy(S, P + 1, MaxInt);
          N := TakeNumber(S, False);
          if (Name = '') or (N <= 0) then Continue;
          T := TypeOf(Result, Name, Lo, Hi);
          Inc(T.Count, N);
        end;
        Continue;
      end;
      { 'The sizes of leaked medium and large blocks are ...: 1234, 5678' }
      P := Pos(LargePart, S);
      if P > 0 then
      begin
        Item := Copy(S, P, MaxInt);
        P := Pos(': ', Item);
        if P = 0 then Continue;
        Delete(Item, 1, P + 1);
        repeat
          N := TakeNumber(Item, False);
          if N <= 0 then Break;
          T := TypeOf(Result, LargeName, N, N);
          Inc(T.Count);
          if Copy(Item, 1, 1) = ',' then Delete(Item, 1, 1) else Break;
        until False;
      end;
    end;
  finally
    Lines.Free;
  end;
  for I := 0 to Result.ChildCount - 1 do Inc(Result.Count, Result[I].Count);
end;

procedure ParseLeakLog(Report: TDbgLeakNode; const LogText: string);
var
  Lines: TStringList;
  I, Size, AllocNo: Integer;
  S, Cls, Thread: string;
  Addrs: array of TDbgAddr;
  InStack: Boolean;
  A: Int64;

  procedure Flush;
  var
    T, B: TDbgLeakNode;
    K: Integer;
  begin
    if Size < 0 then Exit;
    if Cls = '' then Cls := 'Unknown';
    T := FindType(Report, Cls, Size);
    if T = nil then T := FindType(Report, LargeName, Size);
    if T = nil then
    begin
      { a block the message did not list (it is cut at 32 KB): its own type }
      T := TypeOf(Report, Cls, Size, Size);
      Inc(T.Count);
      Inc(Report.Count);
    end;
    B := TDbgLeakNode.Create(T, lnBlock, Format('Block of %d bytes', [Size]));
    B.Count := 1;
    B.MinBytes := Size;
    B.MaxBytes := Size;
    if AllocNo >= 0 then B.Text := Format('allocation %d', [AllocNo]);
    if Thread <> '' then
    begin
      if B.Text <> '' then B.Text := B.Text + ', ';
      B.Text := B.Text + 'thread $' + Thread;
    end;
    for K := 0 to High(Addrs) do
      TDbgLeakNode.Create(B, lnFrame, Format('$%.8x', [Addrs[K]])).Address := Addrs[K];
    Size := -1;
  end;

begin
  if Report = nil then Exit;
  Lines := TStringList.Create;
  try
    Lines.Text := LogText;
    Size := -1;
    InStack := False;
    for I := 0 to Lines.Count - 1 do
    begin
      S := Lines[I];
      if Copy(S, 1, Length(LeakedHeader)) = LeakedHeader then
      begin
        Flush;
        S := Copy(S, Length(LeakedHeader) + 1, MaxInt);
        Size := TakeNumber(S, False);
        Cls := '';
        Thread := '';
        AllocNo := -1;
        SetLength(Addrs, 0);
        InStack := False;
        Continue;
      end;
      if Size < 0 then Continue;
      if InStack then
      begin
        A := TakeNumber(S, True);
        if (A > 0) and ((S = '') or (S[1] = ' ')) then
        begin
          SetLength(Addrs, Length(Addrs) + 1);
          Addrs[High(Addrs)] := A;
          Continue;
        end;
        InStack := False;
      end;
      if Pos(ThreadPart, S) > 0 then
      begin
        Thread := Copy(S, Pos(ThreadPart, S) + Length(ThreadPart), MaxInt);
        Thread := Copy(Thread, 1, Pos(',', Thread + ',') - 1);
        InStack := Pos(StackPart, S) > 0;
      end
      else if Pos(ClassPart, S) > 0 then
        Cls := Trim(Copy(S, Pos(ClassPart, S) + Length(ClassPart), MaxInt))
      else if Copy(S, 1, Length(AllocPart)) = AllocPart then
      begin
        S := Copy(S, Length(AllocPart) + 1, MaxInt);
        AllocNo := TakeNumber(S, False);
      end
      else if Copy(S, 1, 32) = StringOfChar('-', 32) then
        Flush;
    end;
    Flush;
  finally
    Lines.Free;
  end;
end;

procedure ResolveFrames(Report: TDbgLeakNode; Resolve: TLeakResolve);

  procedure Walk(N: TDbgLeakNode);
  var
    I: Integer;
    F: TDbgFrame;
  begin
    if N.Kind = lnFrame then
    begin
      { a return address: the calling line is the call's, one byte before it }
      if Resolve(N.Address - 1, F) then
      begin
        if F.ProcName <> '' then N.Name := F.ProcName
        else if F.ModuleName <> '' then N.Name := Format('%s + $%x', [F.ModuleName, N.Address]);
        N.FileName := F.FileName;
        N.Line := F.Line;
      end;
      Exit;
    end;
    for I := 0 to N.ChildCount - 1 do Walk(N[I]);
  end;

begin
  if (Report <> nil) and Assigned(Resolve) then Walk(Report);
end;

function LeakWhere(N: TDbgLeakNode): string;
begin
  Result := N.Location;
  if (N.Kind = lnBlock) and (N.Text <> '') then
    if Result = '' then Result := N.Text else Result := Result + ' (' + N.Text + ')';
end;

function LeakTypeKind(N: TDbgLeakNode): TDbgLeakTypeKind;
var
  S: string;
begin
  S := N.Name;
  if (S = UnknownName) or (S = LargeName) then Result := ltOther
  else if (S = 'AnsiString') or (S = 'UnicodeString') then Result := ltString
  else Result := ltClass;
end;

function LeakCaption(N: TDbgLeakNode): string;
begin
  if (N.Kind = lnType) and (N.Name = UnknownName) then Result := OtherCaption else Result := N.Name;
end;

function LeakTypeHint(N: TDbgLeakNode): string;
begin
  Result := '';
  if N.Kind <> lnType then Exit;
  if N.Name = UnknownName then
    Result := 'Blocks that hold neither an object nor a string: GetMem and New, records, dynamic arrays, a ' +
      'list''s own array (FastMM4 calls them Unknown)'
  else if N.Name = LargeName then
    Result := 'Blocks too large for FastMM4 to tell what they hold'
  else if LeakTypeKind(N) = ltString then
    Result := 'Strings whose last reference was never released';
end;

function LeakHasStacks(N: TDbgLeakNode): Boolean;
var
  I: Integer;
begin
  Result := N.Kind = lnFrame;
  for I := 0 to N.ChildCount - 1 do
    if not Result then Result := LeakHasStacks(N[I]);
end;

function LeakNoCodeText(N: TDbgLeakNode): string;
begin
  if LeakHasStacks(N) then Result := NoLineText else Result := NoStackText;
end;

function LeakText(Node: TDbgLeakNode): string;

  procedure Add(N: TDbgLeakNode; Level: Integer);
  var
    I: Integer;
    S: string;
  begin
    S := StringOfChar(' ', Level * 2) + LeakCaption(N);
    if N.Kind in [lnType, lnReport] then S := S + Format(' x %d', [N.Count]);
    if N.SizeText <> '' then S := S + ', ' + N.SizeText + ' bytes';
    if LeakWhere(N) <> '' then S := S + ', ' + LeakWhere(N);
    Result := Result + S + #13#10;
    for I := 0 to N.ChildCount - 1 do Add(N[I], Level + 1);
  end;

begin
  Result := '';
  if Node <> nil then Add(Node, 0);
end;

end.
