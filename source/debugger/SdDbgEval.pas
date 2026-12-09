{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdDbgEval;

{ D6 Studio debugger - expression evaluator and Delphi-style value formatter.

  Works on debuggee memory through an abstract host (implemented by
  SdDbgEngine) and on the TD32 type information (SdDbgTD32). }

interface

uses
  Windows, SysUtils, Classes, SdDbgTD32;

type
  { an address of the program's memory: 64 bits wide for a 64-bit program }
  TEvAddr = Int64;

  TDbgVar = record
    Name: string;
    Value: string;           // formatted Delphi-style
    TypeName: string;
    Expandable: Boolean;     // has children (record/object fields, array elements, dereferenced pointer)
    Expr: string;            // expression usable with Evaluate/GetChildren to re-evaluate this item
    { set by Evaluate only: }
    Address: TEvAddr;        // the program's memory that holds the value (0: none - a register, a constant)
    Size: Integer;           // its size in bytes (0: unknown)
    CanModify: Boolean;      // a variable (memory or register): Modify can change it
    { what a view shows beside Value: }
    Swatch: Boolean;         // a TColor shown by its visualizer: SwatchColor its value (system colours negative)
    SwatchColor: Integer;
    IsFloat: Boolean;        // a real number without a format specifier: FloatValue its value (a TDateTime is a
    FloatValue: Extended;    // Double to the debug information - its declared type is the source's)
  end;
  TDbgVarArray = array of TDbgVar;

  { the debugger visualizers: values shown in a form that says more than Delphi 6's text -
    dvDateTime a date and time (a TDateTime whose type the IDE knows, a Variant's varDate, a
    TFileTime, a TSystemTime), dvColor a TColor by its name, dvStrings a TStrings' lines (and their
    objects), dvVariant a Variant's type and a variant array's elements as its rows, dvSet a set's
    members as its rows, dvObjects a component's name (a control's place too) and an exception's message,
    dvLists a TList's, a TCollection's or a TBits' items, dvStreams a stream's size and position (a file
    stream's file), dvInterfaces the object behind an interface, dvGeometry a TRect, TPoint or TSize,
    dvGuid a TGUID as text with its registered name, dvHResult an HRESULT's name and message, dvGraphics
    a TFont, TPen or TBrush, dvThreads a TThread's ID and state, dvWindows an HWND's class and text,
    dvBytes an array of Byte as hexadecimal and text, dvData a dataset's record and fields and a field's
    value (where calls are allowed), dvEvents a method pointer as its object's method, dvItems a tree
    node's and a list item's text and data, dvMessages a window message's name and parameters, dvSettings
    a registry key's and an ini file's path }
  TDbgVisualizer = (dvDateTime, dvColor, dvStrings, dvVariant, dvSet, dvObjects, dvLists, dvStreams,
    dvInterfaces, dvGeometry, dvGuid, dvHResult, dvGraphics, dvThreads, dvWindows, dvBytes, dvData, dvEvents,
    dvItems, dvMessages, dvSettings);
  TDbgVisualizers = set of TDbgVisualizer;
  { what a view does to the rows it got before it shows them (the IDE's part of the visualizers) }
  TDbgVarsEvent = procedure(var Vars: TDbgVarArray) of object;

  { What the evaluator needs from the debugger: memory, registers, the frame being inspected
    and the debug information of the loaded modules. }
  TDbgEvalHost = class
  public
    function ReadMem(Addr: TEvAddr; var Buf; Size: Integer): Boolean; virtual; abstract;
    function WriteMem(Addr: TEvAddr; const Buf; Size: Integer): Boolean; virtual; abstract;
    function GetReg(CVReg: Integer; out Value: Int64): Boolean; virtual; abstract;
    function SetReg(CVReg: Integer; Value: Int64): Boolean; virtual; abstract;
    function FrameEIP: TEvAddr; virtual; abstract;       // address used for scope lookup
    { the base of the frame's BP-relative symbols: EBP, a 64-bit program's frame the slot below its return address }
    function FrameEBP: TEvAddr; virtual; abstract;
    function IsTopFrame: Boolean; virtual; abstract;     // register variables are only valid there
    { the program's pointer size: 4, 8 for a 64-bit program (the default 4) }
    function PtrSize: Integer; virtual;
    { a 64-bit program's frame: where its return address lies (its caller's arguments above it); 0 unknown (the
      default) }
    function FrameRetLoc: TEvAddr; virtual;
    { the text of the source file of the code at Addr and the line of Addr in it; '' unknown (the default) }
    function SourceText(Addr: TEvAddr; out Line: Integer): string; virtual;
    function InfoCount: Integer; virtual; abstract;
    function GetInfo(Index: Integer; out Info: TTD32Info; out Base: TEvAddr): Boolean; virtual; abstract;
    function InfoByAddr(Addr: TEvAddr; out Info: TTD32Info; out Base: TEvAddr): Boolean; virtual; abstract;
    { where the global variables of the code at Addr are described: InfoByAddr's (the default), or for code copied
      elsewhere - Edit and Continue's - the debug information of the module that holds its data }
    function DataInfoByAddr(Addr: TEvAddr; out Info: TTD32Info; out Base: TEvAddr): Boolean; virtual;
    function AddrToSymbol(Addr: TEvAddr): string; virtual; abstract;   // 'Unit.Proc' when Addr is a routine start
    { Calling code of the program (function calls, properties read by a method). CallScratch:
      memory of the thread for arguments and results ( bytes, 0: no calls); CallCode runs
      Addr with up to three register arguments (EAX, EDX, ECX; a 64-bit program's RCX, RDX, R8, R9) and the stack
      arguments (pushed in their order; a 64-bit program's after its register ones, the first first) and gives EAX,
      EDX (RAX's halves) and ST(0) (XMM0) back; XmmMask: the register arguments of a 64-bit program that are
      floating-point - bit i: Regs[i] goes to XMMi (its bits) instead of the general register; FindCode: the code of
      Routine of class ClassName among the packages' exports (Routine may be an export's own name). The defaults:
      none. }
    function CallScratch: TEvAddr; virtual;
    function CallCode(Addr: TEvAddr; const Regs, Stack: array of Int64; XmmMask: Integer; out EAX, EDX: Cardinal;
      out ST0: Extended; out Error: string): Boolean; virtual;
    function FindCode(const ClassName, Routine: string; out ExportName: string): TEvAddr; virtual;
    { the file the program's handle Handle is open on: its path, its size and the handle's position;
      False when it is no handle of a file on a disk. The default: none }
    function HandleFile(Handle: Cardinal; out Path: string; out Size, Position: Int64): Boolean; virtual;
  end;

  EDbgEval = class(Exception);


  { reads debuggee memory: TDbgEvalHost.ReadMem, or the debugger's own reader }
  TDbgReadMem = function(Addr: TEvAddr; var Buf; Size: Integer): Boolean of object;

  { evCall: a routine or method not yet called - Addr its code, TypeIdx its procedure type (0:
    unknown, then ModIdx the type of its result), I the object (Reg = 1: a method), S its name }
  TEvKind = (evNone, evMem, evReg, evConst, evType, evUnit, evCall);
  TEvConst = (ecInt, ecFloat, ecStr, ecBool, ecChar, ecPtr);

  TEvValue = record
    Kind: TEvKind;
    Info: TTD32Info;         // owner of TypeIdx (nil: primitive index only)
    Base: TEvAddr;           // load address of the module Info belongs to
    TypeIdx: Cardinal;       // TD32 type index, 0 = untyped constant
    Addr: TEvAddr;           // evMem
    Reg: Integer;            // evReg: CodeView register number
    CK: TEvConst;            // evConst
    I: Int64;
    F: Extended;
    S: string;
    ModIdx: Integer;         // evUnit
    HighKnown: Boolean;      // open array parameter: High() is known
    HighValue: Integer;
  end;

  { the elements of a list the evaluator shows as "(a, b, ...)": in memory one after another
    (View -1; Info, Base, Addr, ElemSize, ElemType), or the items of an object an entry of the object
    views shows as a list (View its index: a TStrings' lines, a TList's items ...; Obj) }
  TEvList = record
    View: Integer;
    Info: TTD32Info;
    Base, Addr: TEvAddr;
    ElemType: Cardinal;
    ElemSize: Integer;
    Obj: TEvValue;
  end;

  TTokKind = (ttEOF, ttIdent, ttInt, ttFloat, ttStr, ttSym);

  { a parameter of a 64-bit program's routine that dcc64 gave no symbol (one the routine does not use): its name from
    the routine's declaration in the source, its type from the routine's type, its place among the routine's
    arguments (Self and a hidden result counted; -1: unknown) }
  TEvLostParam = record
    Name: string;
    TypeIdx: Cardinal;
    Slot: Integer;
  end;

  { a variant array (not by reference): its elements' type (varInteger ...), their memory, the size of one, its
    dimensions - per dimension, the first first, its first index and number of indices -, and the indices a
    slice of it fixes, the first first (a Variant value of the program's memory whose S is "1," is the slice
    V[1] of a variant array V of two dimensions or more) }
  TEvVarArray = record
    VT: Word;
    Data: TEvAddr;
    ElemSize, Dims: Integer;
    Low, Count: array[0..31] of Integer;
    Fixed: array of Integer;
  end;

  { the rows of a list the evaluator makes (fields, elements, locals, the Debug Inspector's methods
    and properties): the array grows by doubling (a thousand elements were a thousand copies of
    the whole list); Indexed: a row is found by its name (letter case aside) in a sorted list }
  TVarRows = class
  private
    FNames: TStringList;              // Objects: the row
  public
    Vars: TDbgVarArray;
    Count: Integer;
    constructor Create(Indexed: Boolean);
    destructor Destroy; override;
    function Add(const Name: string): Integer;      // a new row at the end (its Name set)
    function Find(const Name: string): Integer;     // the row of Name, -1: none (Indexed only)
    function RowOf(const Name: string): Integer;    // the row of Name, a new one when there is none
    procedure Finish(out A: TDbgVarArray);          // the rows, as many as there are
  end;

  TDbgEvaluator = class
  private
    FHost: TDbgEvalHost;
    FText: string;
    FPos: Integer;
    FTok: TTokKind;
    FTokStr: string;
    FTokInt: Int64;
    FTokFloat: Extended;
    FFmt: Char;
    // frame
    FFrameReady: Boolean;
    FAllowCalls: Boolean;
    FVisualizers: TDbgVisualizers;
    FInView: Boolean;             // ViewValue: "_" is FViewObj, the object an entry of ObjViews shows
    FViewObj: TEvValue;
    FTopClass: Cardinal;         // SearchClass: the class the search began with (virtual methods)
    FScratch, FScratchUsed: TEvAddr;    // the memory of the calls of this evaluation
    FFrameInfo: TTD32Info;
    FFrameBase: TEvAddr;
    FPtr: Integer;                // the program's pointer size: 4, 8 (a 64-bit program)
    FVmtSelf: Integer;            // a 64-bit program's vmtSelfPtr (found in its first VMT read), 0 not yet
    FFrameProc: Integer;
    FFrameModule: Integer;
    FFrameDataInfo: TTD32Info;    // the frame's global variables: FFrameInfo's, else (copied code) its data module's ...
    FFrameDataBase: TEvAddr;
    FFrameDataModule: Integer;    // ... and the frame's unit there
    FFrameSyms: TTDSymbolArray;
    FDynName: string;
    FDynInfo: TTD32Info;
    FDynIdx: Cardinal;
    FLostReady: Boolean;          // FLost found for the frame
    FLost: array of TEvLostParam;
    procedure Err(const Msg: string);
    procedure ErrMem(Addr: TEvAddr);
    procedure ReadOrErr(Addr: TEvAddr; var Buf; Size: Integer);
    procedure InitFrame;
    { lexer }
    procedure NextTok;
    function IsSym(const S: string): Boolean;
    function IsKeyword(const S: string): Boolean;
    procedure Expect(const S: string);
    { type helpers }
    function GetT(Info: TTD32Info; Idx: Cardinal; out T: TTDTypeInfo): Boolean;
    function TypeOf(const V: TEvValue; out T: TTDTypeInfo): Boolean;
    function SizeOfType(Info: TTD32Info; Idx: Cardinal): Integer;
    function TypeNameOf(const V: TEvValue): string;
    function OrdWidth(const V: TEvValue; X: Int64; out Signed: Boolean): Integer;
    { memory helpers }
    function RdDWord(Addr: TEvAddr; out V: Cardinal): Boolean;
    { a pointer of the program (4 or 8 bytes) at Addr }
    function RdPtr(Addr: TEvAddr; out V: TEvAddr): Boolean;
    { the offset of the class name's pointer (Parent: the parent's) in the VMT at VMT }
    function VmtOffset(VMT: TEvAddr; Parent: Boolean): Integer;
    procedure LoadRaw(const V: TEvValue; var Buf; Size: Integer);
    function LoadInt(const V: TEvValue): Int64;
    function LoadFloat(const V: TEvValue): Extended;
    function LoadPtr(const V: TEvValue): TEvAddr;
    function IsFloatValue(const V: TEvValue): Boolean;
    function IsStringValue(const V: TEvValue): Boolean;
    function IsOrdinalValue(const V: TEvValue): Boolean;
    function LoadStr(const V: TEvValue): string;
    function LenAt(P: TEvAddr): Cardinal;
    function ReadCStr(P: TEvAddr; MaxLen: Integer; out Truncated: Boolean): string;
    function ReadWStr(P: TEvAddr; CharCount: Integer; ZeroTerm: Boolean; out Truncated: Boolean): string;
    function ReadLStr(P: TEvAddr; MaxLen: Integer; out S: string; out Truncated: Boolean): Boolean;
    function ReadWideStr(P: TEvAddr; out Truncated: Boolean): string;
    { a 64-bit program's string (UnicodeString): UTF-16, its length in characters before it }
    function ReadUStr(P: TEvAddr; out Truncated: Boolean): string;
    { the length of the dynamic array at P (0: nil): 4 bytes before it, a 64-bit program's 8 }
    function DynLen(P: TEvAddr): Int64;
    function LoadShortStr(const V: TEvValue): string;
    { value constructors }
    function MemValue(Info: TTD32Info; Base, Addr: TEvAddr; TypeIdx: Cardinal): TEvValue;
    function IntConst(I: Int64): TEvValue;
    function FloatConst(F: Extended): TEvValue;
    function BoolConst(B: Boolean): TEvValue;
    function StrConst(const S: string): TEvValue;
    function AutoDeref(const V: TEvValue): TEvValue;
    { a 64-bit program's register variable: dcc64's number of it (by the register's low three bits, in its own
      order) as CodeView's AMD64 number - of the register, or of its twin R8 ... R15 that has the same number, by
      which of the two the code of its live range From .. From + Len (RVAs) uses }
    function Dcc64Register(const Nm: string; Info: TTD32Info; Base: TEvAddr; Reg: Integer; From, Len: Cardinal;
      Size: Integer): Integer;
    function SymValue(Info: TTD32Info; Base: TEvAddr; const Sym: TTDSymbol; EBP, EIP: TEvAddr;
      Top: Boolean): TEvValue;
    { symbol lookup }
    function PickLocal(const Name: string; const Syms: TTDSymbolArray; out Index: Integer): Boolean;
    function LookupLocal(const Name: string; out V: TEvValue): Boolean;
    { a 64-bit program's parameters without a symbol (FLost), found once for the frame }
    procedure FindLostParams;
    { the value of the lost parameter P: in its register while the routine has not called or changed it since it
      began (the top frame), a fifth one and later in its caller's stack slot }
    function LostParamValue(const P: TEvLostParam): TEvValue;
    { a routine's result of the type RetType is passed as a hidden parameter: a string, a record that is not 1, 2 or
      4 bytes long (a 64-bit program's 8 too) and other managed results }
    function HiddenResultOf(Info: TTD32Info; RetType: Cardinal): Boolean;
    function LookupWith(const Name: string; Heuristic: Boolean; out V: TEvValue): Boolean;
    function LookupSelf(const Name: string; out V: TEvValue): Boolean;
    function LookupParents(const Name: string; out V: TEvValue): Boolean;
    function LookupGlobal(const Name: string; OnlyInfo: TTD32Info; OnlyBase: TEvAddr; OnlyModule: Integer;
      out V: TEvValue): Boolean;
    function LookupType(const Name: string; out V: TEvValue): Boolean;
    function LookupUnit(const Name: string; out V: TEvValue): Boolean;
    function LookupRegister(const Name: string; out V: TEvValue): Boolean;
    function ResolveIdent(const Name: string): TEvValue;
    function DynamicClass(Info: TTD32Info; Obj: TEvAddr; out ClassIdx: Cardinal): Boolean;
    function SearchClass(Info: TTD32Info; Base: TEvAddr; ClassIdx: Cardinal; Addr: TEvAddr; const Name: string;
      out R: TEvValue; Depth: Integer): Boolean;
    function FindMember(const V: TEvValue; const Name: string; out R: TEvValue): Boolean;
    { operations }
    function Deref(const V: TEvValue): TEvValue;
    function IndexValue(const V: TEvValue; Index: Int64): TEvValue;
    function CastValue(const T, V: TEvValue): TEvValue;
    function AddressOf(const V: TEvValue): TEvValue;
    function BinaryOp(const Op: string; const L, R: TEvValue): TEvValue;
    function Compare(const Op: string; const L, R: TEvValue): TEvValue;
    function InSet(const L, R: TEvValue): TEvValue;
    function CallIntrinsic(const Name: string; var Handled: Boolean): TEvValue;
    { calls of code of the program (AllowCalls) }
    function CodeOf(Info: TTD32Info; ClassIdx: Cardinal; const Routine: string; var C: TEvValue;
      out ExportName: string; Virt: Boolean = True): Boolean;
    function IsVirtual(Info: TTD32Info; ClassIdx: Cardinal; const Method: string): Boolean;
    function LookupRoutine(const Name: string; out V: TEvValue): Boolean;
    function ScratchAlloc(Size: Integer): TEvAddr;
    function CallValue(const C: TEvValue; const Args: array of TEvValue): TEvValue;
    { C is a class method: its own Self is a class reference in the debug information (dcc32's and dcc64's) }
    function IsClassMethod(const C: TEvValue): Boolean;
    function GetterCall(Info: TTD32Info; Base: TEvAddr; ClassIdx: Cardinal; Obj: TEvAddr; const Getter: string;
      PropType, DeclClass: Cardinal): TEvValue;
    { parser }
    function ParseExpr: TEvValue;
    function ParseSimple: TEvValue;
    function ParseTerm: TEvValue;
    function ParseFactor: TEvValue;
    function ParsePostfix(const AV: TEvValue): TEvValue;
    function EvalText(const Expr: string): TEvValue;
    { formatting }
    function QuoteStr(const S: string): string;
    function QuoteTrunc(const S: string; Truncated: Boolean): string;
    function CharLit(C: Integer): string;
    function FloatText(X: Extended; Prec: Integer): string;
    function Shows(Visualizer: TDbgVisualizer): Boolean;
    function NamedInt(const V: TEvValue; const T: TTDTypeInfo): Integer;
    procedure LoadSetBits(const V: TEvValue; const T: TTDTypeInfo; var Bits: array of Byte);
    function ViewValue(const Obj: TEvValue; const Expr: string): TEvValue;
    function ViewExprText(const Expr, ObjExpr: string): string;
    function CastTo(const TypeName: string; const V: TEvValue): TEvValue;
    function ClassNames(Obj: TEvAddr): string;
    function ObjView(const V: TEvValue; From: Integer; out Count: Integer; Swatches: Boolean = False): Integer;
    function ObjListItem(const V: TEvValue; View, Index: Integer): TEvValue;
    function RenderView(const V: TEvValue; View, Count, Depth: Integer; out S: string): Boolean;
    function RenderTemplate(const V: TEvValue; const T: string; View, Count, Depth: Integer): string;
    function ObjectText(const V: TEvValue; Depth: Integer; out S: string): Boolean;
    procedure ObjectRows(const V: TEvValue; const Expr: string; Rows: TVarRows);
    function BitsText(P: TEvAddr; Count: Integer): string;
    function BytesText(Addr: TEvAddr; Count: Integer): string;
    function IsByteType(Info: TTD32Info; TypeIdx: Cardinal): Boolean;
    function VariantArray(Addr: TEvAddr; const Slice: string; out A: TEvVarArray): Boolean;
    function VariantElem(const V: TEvValue; const A: TEvVarArray; Index: Int64): TEvValue;
    function VariantElemType(VT: Word): Cardinal;
    function RecordText(const V: TEvValue; const T: TTDTypeInfo; out S: string): Boolean;
    function IntfObject(Intf: TEvAddr): TEvAddr;
    function AsClass(const V, T: TEvValue): TEvValue;
    function ObjectName(Obj: TEvAddr): string;
    function ListItem(const L: TEvList; Index: Integer): TEvValue;
    function ListText(const L: TEvList; Count, Depth: Integer): string;
    procedure SetVisual(var R: TDbgVar; const V: TEvValue);
    function FormatSet(const V: TEvValue; const T: TTDTypeInfo): string;
    function VariantArrayText(const A: TEvVarArray): string;
    function FormatVariant(Addr: TEvAddr): string;
    function FormatOrdinal(Info: TTD32Info; TypeIdx: Cardinal; Value: Int64): string;
    function FormatValue(const V: TEvValue; Depth: Integer): string;
    function HasChildren(const V: TEvValue): Boolean;
    procedure CollectFields(Info: TTD32Info; Base: TEvAddr; ClassIdx: Cardinal; Addr: TEvAddr; const ParentExpr: string;
      Rows: TVarRows; Depth: Integer);
    procedure CollectMembers(Info: TTD32Info; Base: TEvAddr; ClassIdx: Cardinal; Addr: TEvAddr; const ParentExpr: string;
      Dynamic: Boolean; Methods, Props: TVarRows; Depth: Integer);
    function Inspected(const Expr: string; out Val: TEvValue; out T: TTDTypeInfo): Boolean;
    function SeenThrough(var Val: TEvValue; out T: TTDTypeInfo): Boolean;
    procedure ChildRows(const Val: TEvValue; const T: TTDTypeInfo; const Expr: string; Rows: TVarRows);
    procedure MemberRows(const Val: TEvValue; const T: TTDTypeInfo; const Expr: string; Dynamic: Boolean;
      MRows, PRows: TVarRows);
    function EvaluateTo(const Expr: string; out V: TDbgVar; out Error: string; out Val: TEvValue): Boolean;
    procedure AddVar(Rows: TVarRows; const Name, Expr: string; const V: TEvValue);
    function MakeVar(const Name, Expr: string; const V: TEvValue): TDbgVar;
    function ChildExpr(const Parent, Suffix: string): string;
    procedure StoreValue(const Dest, Src: TEvValue);
  public
    constructor Create(AHost: TDbgEvalHost);      // the evaluator owns AHost and frees it
    destructor Destroy; override;
    function Evaluate(const Expr: string; out V: TDbgVar; out Error: string): Boolean;
    function GetChildren(const Expr: string; out Vars: TDbgVarArray; out Error: string): Boolean;
    { the methods (Value: the signature) and properties of the object or record Expr (the Debug
      Inspector's Methods and Properties); Dynamic: also the properties read by a method }
    function GetMembers(const Expr: string; Dynamic: Boolean; out Methods, Props: TDbgVarArray;
      out Error: string): Boolean;
    { Evaluate, GetChildren (when the value has parts: V.Expandable) and GetMembers from one
      evaluation of Expr - its calls run once (the Debug Inspector's); the rows of a value that
      cannot be read are empty }
    function Inspect(const Expr: string; Dynamic: Boolean; out V: TDbgVar; out Children, Methods,
      Props: TDbgVarArray; out Error: string): Boolean;
    function GetLocals(out Vars: TDbgVarArray): Boolean;
    { methods and properties read by a method may be called (Evaluate/Modify, breakpoint conditions,
      the inspector, a watch with Allow Function Calls - not hints) }
    property AllowCalls: Boolean read FAllowCalls write FAllowCalls;
    { the visualizers the values are shown with (none: Delphi 6's text); a format specifier
      (expr,x) shows its value without them }
    property Visualizers: TDbgVisualizers read FVisualizers write FVisualizers;
    function Modify(const Expr, NewValue: string; out Error: string): Boolean;
    function EvalBoolean(const Expr: string; out Value: Boolean; out Error: string): Boolean;
    { helpers shared with the engine }
    function ReadClassName(Obj: TEvAddr): string;
    function ReadVMTClassName(VMT: TEvAddr): string;
    function ReadAnsiString(P: TEvAddr; MaxLen: Integer): string;   // '' when it cannot be read
    function InheritsFromName(Obj: TEvAddr; const AClassName: string): Boolean;
  end;

{ The #0-terminated string at P, at most MaxLen characters; Truncated: no #0 within them, or the
  memory ends before one. Reads up to the end of each page, so that a string that ends just
  before an unreadable page is still read. False when nothing at P can be read. }
function ReadCString(Read: TDbgReadMem; P: TEvAddr; MaxLen: Integer; out S: string;
  out Truncated: Boolean): Boolean;

{ the class name a VMT's name entry points at (a short string of letters, digits and underscores); '' when NamePtr
  holds none }
function ReadClassNameAt(Read: TDbgReadMem; NamePtr: TEvAddr): string;

{ a 64-bit program's VMT at VMT: the offset of its vmtSelfPtr - a slot below it that holds its own address and whose
  class name entry, 64 bytes above it, names a class (another slot holds the address too); 0: none found }
function VmtSelfOffset64(Read: TDbgReadMem; VMT: TEvAddr): Integer;

{ UTF-16 text of the debuggee in the code page the IDE's ANSI windows show (UTF-8: D6 Studio runs
  in UTF-8 mode; Delphi 6 would convert with the user locale's code page). }
function WideToAnsi(const W: WideString): string;
{ the bytes of an ANSI string of the debuggee as the IDE shows text: as they are when they are
  UTF-8 (a program in UTF-8 mode - D6 Studio's default for programs), else read in the system code
  page (a program without it) }
function ProgramText(const S: string): string;

{ the value tip (SdHints.TSdValueTip) shows a value's members at once when Value - the evaluator's
  text of a value - is a record "(Name: value; ...)" (split at the semicolons outside brackets and
  quotes), or an array "(a, b, ...)" whose elements are such values. Not: an array of plain
  values, a method pointer, the depth limit's "(...)", an empty record }
function DbgValueIsList(const Value: string): Boolean;

{ V empty: the result of an evaluation of Expr before there is one }
procedure InitDbgVar(out V: TDbgVar; const Expr: string);
{ Event, when there is one, on V alone }
procedure CallVarsEvent(Event: TDbgVarsEvent; var V: TDbgVar);

{ the date-and-time visualizer's text of X, a value of the type TypeName: 'TDate' its date,
  'TTime' its time, else both - the date alone when there is no time, the time alone on day 0 -,
  in Windows' short date and long time formats; '' out of TDateTime's range }
function DbgDateTimeText(X: Extended; const TypeName: string): string;

{ the TColor visualizer's text of Color: its name (clRed, clBtnFace), else $00BBGGRR }
function DbgColorText(Color: Integer): string;

{ the HRESULT visualizer's text of Code: its name when it is a well-known one, its number and Windows'
  message for it (E_NOINTERFACE ($80004002): No such interface supported) }
function DbgHResultText(Code: Integer): string;

{ the TGUID visualizer's text of G: the GUID in its braces, and the name of the interface or class the
  registry has for it in brackets }
function DbgGuidText(const G: TGUID): string;

{ the date-and-time visualizer's text of a TFileTime (UTC): as local time, then as UTC; '' when Windows
  cannot convert it }
function DbgFileTimeText(const FT: TFileTime): string;

{ the date-and-time visualizer's text of a TSystemTime; '' when it holds no valid date and time }
function DbgSystemTimeText(const ST: TSystemTime): string;

{ the window message visualizer's name of the message Msg: WM_LBUTTONDOWN, the VCL's CM_ and CN_ messages,
  a registered message's name, WM_USER + n, WM_APP + n }
function DbgMessageName(Msg: Cardinal): string;

{ the window message visualizer's text of a message: its name and parameters - a mouse message's place and
  keys (WM_LBUTTONDOWN (X 20, Y 16, MK_LBUTTON)), another's WParam and LParam }
function DbgMessageText(Msg, WParam, LParam: Cardinal): string;

{ the HWND visualizer's text of Wnd: $0001A2B3 (Button 'OK') - its class and text, read without a message
  to the window (its thread is stopped) -, (no window) when it names none, 0 for none }
function DbgWindowText(Wnd: Cardinal): string;

{ the message of an exception an evaluation caught: an EDbgEval is what the program's data or the expression
  says; another is a fault of the evaluator, reported as well (SdDiag.ReportCaughtError) }
function EvalFault(E: Exception): string;

implementation

uses
  Graphics, SdEncoding, SdDbgDisasm, SdDiag;

function EvalFault(E: Exception): string;
begin
  Result := E.Message;
  if not (E is EDbgEval) then ReportCaughtError('debugger, an evaluation', E);
end;

const
  MAX_STR_DISPLAY = 1024;
  MAX_ARRAY_DISPLAY = 32;
  MAX_CHILDREN = 1000;
  MAX_FORMAT_DEPTH = 3;
  { the class's name and its parent in its VMT: Delphi 6's offsets, a 64-bit program's (RAD Studio's) }
  vmtClassName = -44;
  vmtParent = -36;
  vmtClassName64 = -112;
  vmtParent64 = -96;

  T_PVOID = $0403;
  T_PPASCHAR = $0461;
  T_PWCHAR = $0471;

{ ---------------------------------------------------------------- TDbgEvalHost }

function TDbgEvalHost.DataInfoByAddr(Addr: TEvAddr; out Info: TTD32Info; out Base: TEvAddr): Boolean;
begin
  Result := InfoByAddr(Addr, Info, Base);
end;

function TDbgEvalHost.PtrSize: Integer;
begin
  Result := 4;
end;

function TDbgEvalHost.FrameRetLoc: TEvAddr;
begin
  Result := 0;
end;

function TDbgEvalHost.SourceText(Addr: TEvAddr; out Line: Integer): string;
begin
  Line := 0;
  Result := '';
end;

function TDbgEvalHost.CallScratch: TEvAddr;
begin
  Result := 0;
end;

function TDbgEvalHost.CallCode(Addr: TEvAddr; const Regs, Stack: array of Int64; XmmMask: Integer; out EAX, EDX: Cardinal;
  out ST0: Extended; out Error: string): Boolean;
begin
  EAX := 0;
  EDX := 0;
  ST0 := 0;
  Error := 'Function calls are not possible here';
  Result := False;
end;

function TDbgEvalHost.FindCode(const ClassName, Routine: string; out ExportName: string): TEvAddr;
begin
  ExportName := '';
  Result := 0;
end;

function TDbgEvalHost.HandleFile(Handle: Cardinal; out Path: string; out Size, Position: Int64): Boolean;
begin
  Path := '';
  Size := 0;
  Position := 0;
  Result := False;
end;

procedure InitValue(var V: TEvValue);
begin
  V.Kind := evNone;
  V.Info := nil;
  V.Base := 0;
  V.TypeIdx := 0;
  V.Addr := 0;
  V.Reg := 0;
  V.CK := ecInt;
  V.I := 0;
  V.F := 0;
  V.S := '';
  V.ModIdx := -1;
  V.HighKnown := False;
  V.HighValue := -1;
end;

{ a block a read - at most what MaxLen still allows and the #0 after it, never beyond the page -,
  its characters up to the #0 appended in one piece }
function ReadCString(Read: TDbgReadMem; P: TEvAddr; MaxLen: Integer; out S: string;
  out Truncated: Boolean): Boolean;
var
  Buf: array[0..1023] of Char;
  N, Z, Chunk: Integer;
  Done: Boolean;
begin
  S := '';
  Result := False;
  Done := False;
  while not Done and (Length(S) < MaxLen) do
  begin
    Chunk := SizeOf(Buf);
    N := MaxLen - Length(S) + 1;
    if N < Chunk then Chunk := N;
    N := $1000 - Integer(P and $FFF);
    if N < Chunk then Chunk := N;
    if not Read(P, Buf, Chunk) then Break;
    Result := True;
    Z := 0;
    while (Z < Chunk) and (Buf[Z] <> #0) do Inc(Z);
    Done := Z < Chunk;
    if Z > 0 then
    begin
      N := Length(S);
      SetLength(S, N + Z);
      Move(Buf[0], S[N + 1], Z);
    end;
    Inc(P, Chunk);
  end;
  Truncated := not Done or (Length(S) > MaxLen);
  if Length(S) > MaxLen then SetLength(S, MaxLen);
end;

function ReadClassNameAt(Read: TDbgReadMem; NamePtr: TEvAddr): string;
var
  S: ShortString;
  I: Integer;
begin
  Result := '';
  if NamePtr < $10000 then Exit;
  S[0] := #0;
  if not Read(NamePtr, S[0], 1) or (S[0] = #0) or (Ord(S[0]) > 100) then Exit;
  if not Read(NamePtr + 1, S[1], Ord(S[0])) then Exit;
  for I := 1 to Length(S) do
    if not (S[I] in ['A'..'Z', 'a'..'z', '0'..'9', '_']) then Exit;
  Result := S;
end;

function VmtSelfOffset64(Read: TDbgReadMem; VMT: TEvAddr): Integer;
var
  Ofs: Integer;
  P, NamePtr: TEvAddr;
begin
  Result := 0;
  Ofs := -176;
  while Ofs >= -320 do
  begin
    P := 0;
    NamePtr := 0;
    if Read(VMT + Ofs, P, 8) and (P = VMT) and Read(VMT + Ofs + 64, NamePtr, 8) and
      (ReadClassNameAt(Read, NamePtr) <> '') then
    begin
      Result := Ofs;
      Exit;
    end;
    Dec(Ofs, 8);
  end;
end;

{ ---------------------------------------------------------------- TVarRows }

constructor TVarRows.Create(Indexed: Boolean);
begin
  inherited Create;
  if Indexed then
  begin
    FNames := TStringList.Create;
    FNames.Sorted := True;
    FNames.CaseSensitive := False;
  end;
end;

destructor TVarRows.Destroy;
begin
  FNames.Free;
  inherited Destroy;
end;

function TVarRows.Add(const Name: string): Integer;
begin
  if Count >= Length(Vars) then
    if Count = 0 then SetLength(Vars, 16) else SetLength(Vars, Count * 2);
  Result := Count;
  Inc(Count);
  Vars[Result].Name := Name;
  if FNames <> nil then FNames.AddObject(Name, TObject(Result));
end;

function TVarRows.Find(const Name: string): Integer;
begin
  if (FNames <> nil) and FNames.Find(Name, Result) then
    Result := Integer(FNames.Objects[Result])
  else
    Result := -1;
end;

function TVarRows.RowOf(const Name: string): Integer;
begin
  Result := Find(Name);
  if Result < 0 then Result := Add(Name);
end;

procedure TVarRows.Finish(out A: TDbgVarArray);
begin
  SetLength(Vars, Count);
  A := Vars;
end;

function WideToAnsi(const W: WideString): string;
var
  Lost: Boolean;
begin
  Result := FromWide(W, CP_ACP, Lost);
end;

function ProgramText(const S: string): string;
begin
  if HasHighBytes(S) and not IsValidUtf8(S) then Result := SystemToIde(S) else Result := S;
end;

{ in the evaluator's text of a list "(...)": the position of the next Sep from From on that lies
  outside brackets and quotes (From: the start of a part); Length(Value) - the closing bracket -
  when there is none and the brackets match up to it; 0 when they do not }
function NextTopLevel(const Value: string; From: Integer; Sep: Char): Integer;
var
  I, Depth: Integer;
  InStr: Boolean;
begin
  Result := 0;
  Depth := 0;
  InStr := False;
  for I := From to Length(Value) - 1 do
    if Value[I] = '''' then
      InStr := not InStr                  // a doubled quote inside a string toggles twice
    else if not InStr then
      case Value[I] of
        '(', '[':
          Inc(Depth);
        ')', ']':
          begin
            Dec(Depth);
            if Depth < 0 then Exit;
          end;
      else
        if (Value[I] = Sep) and (Depth = 0) then
        begin
          Result := I;
          Exit;
        end;
      end;
  if not InStr and (Depth = 0) then Result := Length(Value);
end;

{ Value is the evaluator's text of a record: "(Name: value; ...)", every part between the
  semicolons outside brackets and quotes a field name and its value }
function IsRecordText(const Value: string): Boolean;
var
  I, Start: Integer;

  function IsField(const F: string): Boolean;
  var
    P, J: Integer;
  begin
    Result := False;
    P := Pos(': ', F);
    if (P < 2) or (F[1] in ['0'..'9']) then Exit;
    for J := 1 to P - 1 do
      if not (F[J] in ['A'..'Z', 'a'..'z', '0'..'9', '_']) then Exit;
    Result := True;
  end;

begin
  Result := False;
  if (Length(Value) < 5) or (Value[1] <> '(') or (Value[Length(Value)] <> ')') then Exit;
  Start := 2;
  repeat
    I := NextTopLevel(Value, Start, ';');
    if (I = 0) or not IsField(Copy(Value, Start, I - Start)) then Exit;
    Start := I + 1;
    if Copy(Value, Start, 1) = ' ' then Inc(Start);
  until I = Length(Value);
  Result := True;
end;

{ the first element of an array's text "(a, b, ...)": up to the first comma outside brackets and
  quotes; '' when Value is no such text }
function FirstElementText(const Value: string): string;
var
  I: Integer;
begin
  Result := '';
  if (Length(Value) < 3) or (Value[1] <> '(') or (Value[Length(Value)] <> ')') then Exit;
  I := NextTopLevel(Value, 2, ',');
  if I > 0 then Result := Copy(Value, 2, I - 2);
end;

function DbgValueIsList(const Value: string): Boolean;
var
  E: string;
begin
  Result := IsRecordText(Value);
  if not Result then
  begin
    E := FirstElementText(Value);
    Result := (E <> '') and DbgValueIsList(E);
  end;
end;

procedure InitDbgVar(out V: TDbgVar; const Expr: string);
begin
  V.Name := Expr;
  V.Expr := Expr;
  V.Value := '';
  V.TypeName := '';
  V.Expandable := False;
  V.Address := 0;
  V.Size := 0;
  V.CanModify := False;
  V.Swatch := False;
  V.SwatchColor := 0;
  V.IsFloat := False;
  V.FloatValue := 0;
end;

procedure CallVarsEvent(Event: TDbgVarsEvent; var V: TDbgVar);
var
  A: TDbgVarArray;
begin
  if not Assigned(Event) then Exit;
  SetLength(A, 1);
  A[0] := V;
  Event(A);
  V := A[0];
end;

function DbgDateTimeText(X: Extended; const TypeName: string): string;
const
  FirstDay = -693593.0;     // 0001-01-01
  PastLastDay = 2958466.0;  // 10000-01-01
var
  D: TDateTime;
  IsDate, IsTime: Boolean;
begin
  Result := '';
  // garbage of an uninitialised variable may be no number: comparing it raises
  try
    if not ((X >= FirstDay) and (X < PastLastDay)) then Exit;
    D := X;
    IsDate := SameText(TypeName, 'TDate');
    IsTime := SameText(TypeName, 'TTime');
    if not IsDate and not IsTime then
    begin
      IsDate := (Int(D) <> 0) or (Frac(D) = 0);
      IsTime := Frac(D) <> 0;
    end;
    if IsDate then Result := FormatDateTime(ShortDateFormat, D);
    if IsTime then
    begin
      if Result <> '' then Result := Result + ' ';
      Result := Result + FormatDateTime(LongTimeFormat, D);
    end;
  except
    Result := '';
  end;
end;

function DbgColorText(Color: Integer): string;
begin
  if not ColorToIdent(Color, Result) then Result := '$' + IntToHex(Color, 8);
end;

function DbgHResultText(Code: Integer): string;
type
  THResultName = record
    Code: Cardinal;
    Name: string;
  end;
const
  Names: array[0..33] of THResultName = (
    (Code: $00000000; Name: 'S_OK'), (Code: $00000001; Name: 'S_FALSE'),
    (Code: $8000FFFF; Name: 'E_UNEXPECTED'), (Code: $80004001; Name: 'E_NOTIMPL'),
    (Code: $80004002; Name: 'E_NOINTERFACE'), (Code: $80004003; Name: 'E_POINTER'),
    (Code: $80004004; Name: 'E_ABORT'), (Code: $80004005; Name: 'E_FAIL'),
    (Code: $8000000A; Name: 'E_PENDING'), (Code: $8000000B; Name: 'E_BOUNDS'),
    (Code: $80070005; Name: 'E_ACCESSDENIED'), (Code: $80070006; Name: 'E_HANDLE'),
    (Code: $8007000E; Name: 'E_OUTOFMEMORY'), (Code: $80070057; Name: 'E_INVALIDARG'),
    (Code: $80040110; Name: 'CLASS_E_NOAGGREGATION'), (Code: $80040111; Name: 'CLASS_E_CLASSNOTAVAILABLE'),
    (Code: $80040154; Name: 'REGDB_E_CLASSNOTREG'), (Code: $800401F0; Name: 'CO_E_NOTINITIALIZED'),
    (Code: $800401F3; Name: 'CO_E_CLASSSTRING'), (Code: $80010106; Name: 'RPC_E_CHANGED_MODE'),
    (Code: $8001010E; Name: 'RPC_E_WRONG_THREAD'), (Code: $80020001; Name: 'DISP_E_UNKNOWNINTERFACE'),
    (Code: $80020003; Name: 'DISP_E_MEMBERNOTFOUND'), (Code: $80020004; Name: 'DISP_E_PARAMNOTFOUND'),
    (Code: $80020005; Name: 'DISP_E_TYPEMISMATCH'), (Code: $80020006; Name: 'DISP_E_UNKNOWNNAME'),
    (Code: $80020009; Name: 'DISP_E_EXCEPTION'), (Code: $8002000A; Name: 'DISP_E_OVERFLOW'),
    (Code: $8002000B; Name: 'DISP_E_BADINDEX'), (Code: $8002000E; Name: 'DISP_E_BADPARAMCOUNT'),
    (Code: $8002802B; Name: 'TYPE_E_ELEMENTNOTFOUND'), (Code: $80030002; Name: 'STG_E_FILENOTFOUND'),
    (Code: $80030005; Name: 'STG_E_ACCESSDENIED'), (Code: $80030008; Name: 'STG_E_INSUFFICIENTMEMORY'));
var
  I: Integer;
  Msg: string;
begin
  Result := '';
  for I := Low(Names) to High(Names) do
    if Names[I].Code = Cardinal(Code) then
    begin
      Result := Names[I].Name;
      { the success codes say all with their names }
      if Code >= 0 then Exit;
      Result := Result + ' ($' + IntToHex(Code, 8) + ')';
      Break;
    end;
  if Result = '' then Result := '$' + IntToHex(Code, 8);
  { a failure's message: a success code's number would read as a Win32 error's (2: file not found) }
  if Code >= 0 then Exit;
  Msg := SysErrorMessage(Code);
  if Msg <> '' then Result := Result + ': ' + Msg;
end;

{ the default value of the registry key Key of HKEY_CLASSES_ROOT; '' when there is none }
function ClassesRootName(const Key: string): string;
var
  K: HKEY;
  Size, Kind: DWORD;
begin
  Result := '';
  if RegOpenKeyEx(HKEY_CLASSES_ROOT, PChar(Key), 0, KEY_READ, K) <> ERROR_SUCCESS then Exit;
  try
    Size := 0;
    if (RegQueryValueEx(K, nil, nil, @Kind, nil, @Size) <> ERROR_SUCCESS) or (Kind <> REG_SZ) or (Size <= 1) then
      Exit;
    SetLength(Result, Size);
    if RegQueryValueEx(K, nil, nil, @Kind, PByte(Result), @Size) <> ERROR_SUCCESS then
      Result := ''
    else
      Result := Trim(PChar(Result));
  finally
    RegCloseKey(K);
  end;
end;

function DbgGuidText(const G: TGUID): string;
var
  Name: string;
begin
  Result := GUIDToString(G);
  Name := ClassesRootName('Interface\' + Result);
  if Name = '' then Name := ClassesRootName('CLSID\' + Result);
  if Name <> '' then Result := Result + ' (' + Name + ')';
end;

function DbgFileTimeText(const FT: TFileTime): string;
var
  U, L: TSystemTime;
begin
  Result := '';
  if not FileTimeToSystemTime(FT, U) then Exit;
  if not SystemTimeToTzSpecificLocalTime(nil, U, L) then Exit;
  Result := DbgSystemTimeText(L);
  if Result <> '' then Result := Result + ' local, ' + DbgSystemTimeText(U) + ' UTC';
end;

var
  { user32's InternalGetWindowText: a window's text without a message to the window }
  PInternalGetWindowText: function(Wnd: HWND; Text: PWideChar; MaxCount: Integer): Integer; stdcall;
  InternalGetWindowTextBound: Boolean;

{ the text of the window Wnd, read without a message to it (its thread may be stopped); '' when it has none
  or is no window }
function WindowTextOf(Wnd: Cardinal): string;
var
  Buf: array[0..255] of WideChar;
begin
  Result := '';
  if (Wnd = 0) or not IsWindow(Wnd) then Exit;
  if not InternalGetWindowTextBound then
  begin
    @PInternalGetWindowText := GetProcAddress(GetModuleHandle(user32), 'InternalGetWindowText');
    InternalGetWindowTextBound := True;
  end;
  if Assigned(PInternalGetWindowText) and (PInternalGetWindowText(Wnd, Buf, Length(Buf)) > 0) then
    Result := WideToAnsi(PWideChar(@Buf));
end;

function DbgWindowText(Wnd: Cardinal): string;
var
  Buf: array[0..255] of WideChar;
  Cls, Text: string;
begin
  if Wnd = 0 then
  begin
    Result := '0';
    Exit;
  end;
  Result := '$' + IntToHex(Wnd, 8);
  { destroyed, or never one: an uninitialised variable }
  if not IsWindow(Wnd) then
  begin
    Result := Result + ' (no window)';
    Exit;
  end;
  if GetClassNameW(Wnd, Buf, Length(Buf)) > 0 then Cls := WideToAnsi(PWideChar(@Buf)) else Cls := '?';
  Text := WindowTextOf(Wnd);
  if Text <> '' then Cls := Cls + ' ' + QuotedStr(Text);
  Result := Result + ' (' + Cls + ')';
end;

{ the name of the predefined registry key K (HKEY_CURRENT_USER ...), else $hexadecimal }
function DbgKeyText(K: Cardinal): string;
const
  Names: array[0..6] of string = ('HKEY_CLASSES_ROOT', 'HKEY_CURRENT_USER', 'HKEY_LOCAL_MACHINE', 'HKEY_USERS',
    'HKEY_PERFORMANCE_DATA', 'HKEY_CURRENT_CONFIG', 'HKEY_DYN_DATA');
begin
  if (K >= $80000000) and (K <= $80000006) then Result := Names[K - $80000000] else Result := '$' + IntToHex(K, 8);
end;

function DbgSystemTimeText(const ST: TSystemTime): string;
var
  D, T: TDateTime;
begin
  Result := '';
  if TryEncodeDate(ST.wYear, ST.wMonth, ST.wDay, D) and
    TryEncodeTime(ST.wHour, ST.wMinute, ST.wSecond, ST.wMilliseconds, T) then
    Result := DbgDateTimeText(D + T, 'TDateTime');
end;

type
  (* an object a visualizer shows. Its expressions are the evaluator's, the object being "_" (ViewValue):
    Cond must be True for the entry to show it ('': always); Text is the template of its text (RenderView) -
    "{@}" the class's name, "{n}" the number of items, "{items}" the first items, "{expression}" a value as
    the debugger shows it, "{s:expression}" a string as it is (the entry does not show an object for which it
    is empty), "{r:expression}" a string as it is, empty too, "{t:expression|template}" the template when the
    expression is True, "{w:expression}" a blank and the text of the window of a handle when it has one,
    "{h:expression}" the path, size and position of the file of a handle, "{b:pointer|count}" the numbers of
    the bits set in Count bits from the pointer; a list has Count, the number of its items, and Item, item %d -
    its rows come before the fields -, Beside what a row shows after an item's value when it is an object
    (%d); Swatch a TColor the views draw beside the text *)
  TObjView = record
    Vis: TDbgVisualizer;
    Cls: string;           // the class the object inherits from
    Calls: Boolean;        // its expressions call the program's methods: only where calls are allowed
    Cond, Text, Count, Item, Beside, Swatch: string;
  end;

  { what an entry of IntViews shows of an integer of its type }
  TIntViewKind = (ivColor, ivHResult, ivWindow, ivKey);
  TIntView = record
    Vis: TDbgVisualizer;
    Name: string;          // the type's name in the debug information
    Kind: TIntViewKind;
  end;

  { what an entry of RecViews shows of a record of its type; rvMessage: a TMessage or a TWM... record (the
    message, its WParam and LParam first), rvMsg: a TMsg (the window, then the message) }
  TRecViewKind = (rvRect, rvPoint, rvSize, rvGuid, rvFileTime, rvSystemTime, rvMessage, rvMsg);
  TRecView = record
    Vis: TDbgVisualizer;
    Name: string;          // the type's name in the debug information; ending in '*': its start
    Size: Integer;         // 0: any size from 12 bytes on
    Kind: TRecViewKind;
  end;

const
  ListTemplate = '{@}({n}) {items}';
  FontSize = '(-_.FResource^.Font.Height * 144 + _.FPixelsPerInch) div (2 * _.FPixelsPerInch)';
  { a control's place and size, and whether it is hidden; its text: a windowed control's window's, while it
    has one, else the one it keeps itself }
  ControlBounds = ' ({_.FLeft}, {_.FTop}, {_.FWidth} x {_.FHeight}){t:not _.FVisible|, hidden}';
  WindowCaption = '{w:_.FHandle}' + ControlBounds;
  ControlCaption = '{t:_.FText <> nil| {_.FText}}' + ControlBounds;
  { a component's class, its name before it when it has one }
  NamedClass = '{t:_.FName <> ''''|{r:_.FName}: }{@}';
  { a tree node's or a list item's data, when it has some }
  ItemData = '{t:_.FData <> nil|, Data {_.FData}}';

  { the objects the visualizers show by their class, read through their fields, or their methods where calls
    are allowed (Calls); the first entry whose visualizer is on, whose class the object inherits from, whose
    Cond holds and whose Count and Text can be read shows it - a class before its ancestors }
  ObjViews: array[0..31] of TObjView = (
    (Vis: dvStrings; Cls: 'TStringList'; Calls: False; Cond: ''; Text: ListTemplate; Count: '_.FCount';
      Item: '_.FList^[%d].FString'; Beside: '_.FList^[%d].FObject'; Swatch: ''),
    (Vis: dvStrings; Cls: 'TStrings'; Calls: True; Cond: ''; Text: ListTemplate; Count: '_.Count';
      Item: '_.Strings[%d]'; Beside: '_.Objects[%d]'; Swatch: ''),
    (Vis: dvLists; Cls: 'TObjectList'; Calls: False; Cond: ''; Text: ListTemplate; Count: '_.FCount';
      Item: 'TObject(_.FList^[%d])'; Beside: ''; Swatch: ''),
    (Vis: dvLists; Cls: 'TList'; Calls: False; Cond: ''; Text: ListTemplate; Count: '_.FCount';
      Item: '_.FList^[%d]'; Beside: ''; Swatch: ''),
    (Vis: dvLists; Cls: 'TCollection'; Calls: False; Cond: ''; Text: ListTemplate; Count: '_.FItems.FCount';
      Item: 'TObject(_.FItems.FList^[%d])'; Beside: ''; Swatch: ''),
    (Vis: dvLists; Cls: 'TInterfaceList'; Calls: False; Cond: ''; Text: ListTemplate;
      Count: '_.FList.FList.FCount'; Item: 'IInterface(_.FList.FList.FList^[%d])'; Beside: ''; Swatch: ''),
    (Vis: dvLists; Cls: 'TBits'; Calls: False; Cond: ''; Text: '{@}({_.FSize}) {b:_.FBits|_.FSize}'; Count: '';
      Item: ''; Beside: ''; Swatch: ''),
    (Vis: dvStreams; Cls: 'TCustomMemoryStream'; Calls: False; Cond: '';
      Text: '{@}(Size {_.FSize}, Position {_.FPosition})'; Count: ''; Item: ''; Beside: ''; Swatch: ''),
    (Vis: dvStreams; Cls: 'TStringStream'; Calls: False; Cond: '';
      Text: '{@}(Size {Length(_.FDataString)}, Position {_.FPosition})'; Count: ''; Item: ''; Beside: ''; Swatch: ''),
    (Vis: dvStreams; Cls: 'THandleStream'; Calls: False; Cond: ''; Text: '{@}({h:_.FHandle})'; Count: ''; Item: '';
      Beside: ''; Swatch: ''),
    (Vis: dvStreams; Cls: 'TStream'; Calls: True; Cond: ''; Text: '{@}(Size {_.Size}, Position {_.Position})';
      Count: ''; Item: ''; Beside: ''; Swatch: ''),
    (Vis: dvData; Cls: 'TDataSet'; Calls: True; Cond: '_.Active'; Text: '{@}(record {_.RecNo} of {_.RecordCount})';
      Count: '_.FFields.FList.FCount'; Item: 'TObject(_.FFields.FList.FList^[%d])'; Beside: ''; Swatch: ''),
    (Vis: dvData; Cls: 'TDataSet'; Calls: True; Cond: ''; Text: '{@}(inactive)'; Count: ''; Item: ''; Beside: '';
      Swatch: ''),
    (Vis: dvData; Cls: 'TField'; Calls: True; Cond: '_.IsNull'; Text: '{s:_.FFieldName} = Null'; Count: '';
      Item: ''; Beside: ''; Swatch: ''),
    (Vis: dvData; Cls: 'TField'; Calls: True; Cond: ''; Text: '{s:_.FFieldName} = {_.AsString}'; Count: '';
      Item: ''; Beside: ''; Swatch: ''),
    (Vis: dvGraphics; Cls: 'TFont'; Calls: False; Cond: '';
      Text: '{@}({s:_.FResource^.Font.Name}, {' + FontSize + '} pt, {_.FResource^.Font.Style}, {_.FColor})';
      Count: ''; Item: ''; Beside: ''; Swatch: '_.FColor'),
    (Vis: dvGraphics; Cls: 'TPen'; Calls: False; Cond: '';
      Text: '{@}({_.FResource^.Pen.Style}, {_.FResource^.Pen.Width}, {_.FResource^.Pen.Color})'; Count: '';
      Item: ''; Beside: ''; Swatch: '_.FResource^.Pen.Color'),
    (Vis: dvGraphics; Cls: 'TBrush'; Calls: False; Cond: '';
      Text: '{@}({_.FResource^.Brush.Style}, {_.FResource^.Brush.Color})'; Count: ''; Item: ''; Beside: '';
      Swatch: '_.FResource^.Brush.Color'),
    (Vis: dvGraphics; Cls: 'TBitmap'; Calls: False; Cond: '';
      Text: '{@}({_.FImage.FDIB.dsBm.bmWidth} x {_.FImage.FDIB.dsBm.bmHeight}{t:_.FImage.FDIB.dsbmih.biBitCount > 0|' +
        ', {_.FImage.FDIB.dsbmih.biBitCount} bits})'; Count: ''; Item: ''; Beside: ''; Swatch: ''),
    (Vis: dvGraphics; Cls: 'TIcon'; Calls: False; Cond: ''; Text: '{@}({_.FImage.FSize.X} x {_.FImage.FSize.Y})';
      Count: ''; Item: ''; Beside: ''; Swatch: ''),
    (Vis: dvGraphics; Cls: 'TPicture'; Calls: False; Cond: ''; Text: '{@}({_.FGraphic})'; Count: ''; Item: '';
      Beside: ''; Swatch: ''),
    (Vis: dvThreads; Cls: 'TThread'; Calls: False; Cond: '';
      Text: '{@}(ThreadID {_.FThreadID}{t:_.FFinished|, finished}{t:_.FTerminated and not _.FFinished|, ' +
        'terminated}{t:_.FSuspended and not _.FFinished|, suspended}{t:not (_.FFinished or _.FTerminated or ' +
        '_.FSuspended)|, running})'; Count: ''; Item: ''; Beside: ''; Swatch: ''),
    (Vis: dvItems; Cls: 'TTreeNode'; Calls: False; Cond: ''; Text: '{@}({_.FText}' + ItemData + ')'; Count: '';
      Item: ''; Beside: ''; Swatch: ''),
    (Vis: dvItems; Cls: 'TListItem'; Calls: False; Cond: ''; Text: '{@}({_.FCaption}' + ItemData + ', {_.FSubItems})';
      Count: ''; Item: ''; Beside: ''; Swatch: ''),
    (Vis: dvSettings; Cls: 'TRegistry'; Calls: False; Cond: ''; Text: '{@}({_.FRootKey}\{r:_.FCurrentPath})';
      Count: ''; Item: ''; Beside: ''; Swatch: ''),
    (Vis: dvSettings; Cls: 'TMemIniFile'; Calls: False; Cond: ''; Text: '{@}({_.FFileName}) {items}';
      Count: '_.FSections.FCount'; Item: '_.FSections.FList^[%d].FString'; Beside: '_.FSections.FList^[%d].FObject';
      Swatch: ''),
    (Vis: dvSettings; Cls: 'TCustomIniFile'; Calls: False; Cond: ''; Text: '{@}({_.FFileName})'; Count: ''; Item: '';
      Beside: ''; Swatch: ''),
    (Vis: dvObjects; Cls: 'TWinControl'; Calls: False; Cond: '_.FHandle <> 0'; Text: NamedClass + WindowCaption;
      Count: ''; Item: ''; Beside: ''; Swatch: ''),
    (Vis: dvObjects; Cls: 'TControl'; Calls: False; Cond: ''; Text: NamedClass + ControlCaption; Count: '';
      Item: ''; Beside: ''; Swatch: ''),
    (Vis: dvObjects; Cls: 'TMenuItem'; Calls: False; Cond: ''; Text: NamedClass + ' {_.FCaption}'; Count: '';
      Item: ''; Beside: ''; Swatch: ''),
    (Vis: dvObjects; Cls: 'TComponent'; Calls: False; Cond: ''; Text: '{s:_.FName}: {@}'; Count: ''; Item: '';
      Beside: ''; Swatch: ''),
    (Vis: dvObjects; Cls: 'Exception'; Calls: False; Cond: ''; Text: '{@}({_.FMessage})'; Count: ''; Item: '';
      Beside: ''; Swatch: ''));

  { the integers the visualizers show by their type's name: types of their own, not aliases of Integer }
  IntViews: array[0..3] of TIntView = (
    (Vis: dvColor; Name: 'TColor'; Kind: ivColor),
    (Vis: dvHResult; Name: 'HRESULT'; Kind: ivHResult),
    (Vis: dvWindows; Name: 'HWND'; Kind: ivWindow),
    (Vis: dvSettings; Name: 'HKEY'; Kind: ivKey));

  { the records the visualizers show by their type's name: Delphi 6 names some by the Windows SDK's
    structure (tagSIZE, _FILETIME), others by their own (TRect) }
  RecViews: array[0..13] of TRecView = (
    (Vis: dvGeometry; Name: 'TRect'; Size: 16; Kind: rvRect),
    (Vis: dvGeometry; Name: 'tagRECT'; Size: 16; Kind: rvRect),
    (Vis: dvGeometry; Name: 'TPoint'; Size: 8; Kind: rvPoint),
    (Vis: dvGeometry; Name: 'tagPOINT'; Size: 8; Kind: rvPoint),
    (Vis: dvGeometry; Name: 'tagSIZE'; Size: 8; Kind: rvSize),
    (Vis: dvGeometry; Name: 'TSize'; Size: 8; Kind: rvSize),
    (Vis: dvGuid; Name: 'TGUID'; Size: 16; Kind: rvGuid),
    (Vis: dvDateTime; Name: '_FILETIME'; Size: 8; Kind: rvFileTime),
    (Vis: dvDateTime; Name: 'TFileTime'; Size: 8; Kind: rvFileTime),
    (Vis: dvDateTime; Name: '_SYSTEMTIME'; Size: 16; Kind: rvSystemTime),
    (Vis: dvDateTime; Name: 'TSystemTime'; Size: 16; Kind: rvSystemTime),
    (Vis: dvMessages; Name: 'TMessage'; Size: 16; Kind: rvMessage),
    (Vis: dvMessages; Name: 'TWM*'; Size: 0; Kind: rvMessage),
    (Vis: dvMessages; Name: 'tagMSG'; Size: 28; Kind: rvMsg));

  { the window messages by their numbers: Windows' WM_ (below WM_USER) and the VCL's CM_ - '|0201=WM_LBUTTONDOWN|' }
  MessageNames = 
    '|0000=WM_NULL|0001=WM_CREATE|0002=WM_DESTROY|0003=WM_MOVE|0005=WM_SIZE|0006=WM_ACTIVATE|0007=WM_SETFOCUS|' +
    '0008=WM_KILLFOCUS|000A=WM_ENABLE|000B=WM_SETREDRAW|000C=WM_SETTEXT|000D=WM_GETTEXT|000E=WM_GETTEXTLENGTH|' +
    '000F=WM_PAINT|0010=WM_CLOSE|0011=WM_QUERYENDSESSION|0012=WM_QUIT|0013=WM_QUERYOPEN|0014=WM_ERASEBKGND|' +
    '0015=WM_SYSCOLORCHANGE|0016=WM_ENDSESSION|0017=WM_SYSTEMERROR|0018=WM_SHOWWINDOW|0019=WM_CTLCOLOR|' +
    '001A=WM_WININICHANGE|001B=WM_DEVMODECHANGE|001C=WM_ACTIVATEAPP|001D=WM_FONTCHANGE|001E=WM_TIMECHANGE|' +
    '001F=WM_CANCELMODE|0020=WM_SETCURSOR|0021=WM_MOUSEACTIVATE|0022=WM_CHILDACTIVATE|0023=WM_QUEUESYNC|' +
    '0024=WM_GETMINMAXINFO|0026=WM_PAINTICON|0027=WM_ICONERASEBKGND|0028=WM_NEXTDLGCTL|002A=WM_SPOOLERSTATUS|' +
    '002B=WM_DRAWITEM|002C=WM_MEASUREITEM|002D=WM_DELETEITEM|002E=WM_VKEYTOITEM|002F=WM_CHARTOITEM|' +
    '0030=WM_SETFONT|0031=WM_GETFONT|0032=WM_SETHOTKEY|0033=WM_GETHOTKEY|0037=WM_QUERYDRAGICON|' +
    '0039=WM_COMPAREITEM|003D=WM_GETOBJECT|0041=WM_COMPACTING|0044=WM_COMMNOTIFY|0046=WM_WINDOWPOSCHANGING|' +
    '0047=WM_WINDOWPOSCHANGED|0048=WM_POWER|004A=WM_COPYDATA|004B=WM_CANCELJOURNAL|004E=WM_NOTIFY|' +
    '0050=WM_INPUTLANGCHANGEREQUEST|0051=WM_INPUTLANGCHANGE|0052=WM_TCARD|0053=WM_HELP|0054=WM_USERCHANGED|' +
    '0055=WM_NOTIFYFORMAT|007B=WM_CONTEXTMENU|007C=WM_STYLECHANGING|007D=WM_STYLECHANGED|007E=WM_DISPLAYCHANGE|' +
    '007F=WM_GETICON|0080=WM_SETICON|0081=WM_NCCREATE|0082=WM_NCDESTROY|0083=WM_NCCALCSIZE|0084=WM_NCHITTEST|' +
    '0085=WM_NCPAINT|0086=WM_NCACTIVATE|0087=WM_GETDLGCODE|00A0=WM_NCMOUSEMOVE|00A1=WM_NCLBUTTONDOWN|' +
    '00A2=WM_NCLBUTTONUP|00A3=WM_NCLBUTTONDBLCLK|00A4=WM_NCRBUTTONDOWN|00A5=WM_NCRBUTTONUP|' +
    '00A6=WM_NCRBUTTONDBLCLK|00A7=WM_NCMBUTTONDOWN|00A8=WM_NCMBUTTONUP|00A9=WM_NCMBUTTONDBLCLK|' +
    '00AB=WM_NCXBUTTONDOWN|00AC=WM_NCXBUTTONUP|00AD=WM_NCXBUTTONDBLCLK|00FE=WM_INPUT_DEVICE_CHANGE|' +
    '00FF=WM_INPUT|0100=WM_KEYDOWN|0101=WM_KEYUP|0102=WM_CHAR|0103=WM_DEADCHAR|0104=WM_SYSKEYDOWN|' +
    '0105=WM_SYSKEYUP|0106=WM_SYSCHAR|0107=WM_SYSDEADCHAR|0109=WM_UNICHAR|010D=WM_IME_STARTCOMPOSITION|' +
    '010E=WM_IME_ENDCOMPOSITION|010F=WM_IME_COMPOSITION|0110=WM_INITDIALOG|0111=WM_COMMAND|0112=WM_SYSCOMMAND|' +
    '0113=WM_TIMER|0114=WM_HSCROLL|0115=WM_VSCROLL|0116=WM_INITMENU|0117=WM_INITMENUPOPUP|0119=WM_GESTURE|' +
    '011A=WM_GESTURENOTIFY|011F=WM_MENUSELECT|0120=WM_MENUCHAR|0121=WM_ENTERIDLE|0122=WM_MENURBUTTONUP|' +
    '0123=WM_MENUDRAG|0124=WM_MENUGETOBJECT|0125=WM_UNINITMENUPOPUP|0126=WM_MENUCOMMAND|0127=WM_CHANGEUISTATE|' +
    '0128=WM_UPDATEUISTATE|0129=WM_QUERYUISTATE|0132=WM_CTLCOLORMSGBOX|0133=WM_CTLCOLOREDIT|' +
    '0134=WM_CTLCOLORLISTBOX|0135=WM_CTLCOLORBTN|0136=WM_CTLCOLORDLG|0137=WM_CTLCOLORSCROLLBAR|' +
    '0138=WM_CTLCOLORSTATIC|0200=WM_MOUSEMOVE|0201=WM_LBUTTONDOWN|0202=WM_LBUTTONUP|0203=WM_LBUTTONDBLCLK|' +
    '0204=WM_RBUTTONDOWN|0205=WM_RBUTTONUP|0206=WM_RBUTTONDBLCLK|0207=WM_MBUTTONDOWN|0208=WM_MBUTTONUP|' +
    '0209=WM_MBUTTONDBLCLK|020A=WM_MOUSEWHEEL|020B=WM_XBUTTONDOWN|020C=WM_XBUTTONUP|020D=WM_XBUTTONDBLCLK|' +
    '020E=WM_MOUSEHWHEEL|0210=WM_PARENTNOTIFY|0211=WM_ENTERMENULOOP|0212=WM_EXITMENULOOP|0213=WM_NEXTMENU|' +
    '0220=WM_MDICREATE|0221=WM_MDIDESTROY|0222=WM_MDIACTIVATE|0223=WM_MDIRESTORE|0224=WM_MDINEXT|' +
    '0225=WM_MDIMAXIMIZE|0226=WM_MDITILE|0227=WM_MDICASCADE|0228=WM_MDIICONARRANGE|0229=WM_MDIGETACTIVE|' +
    '0230=WM_MDISETMENU|0231=WM_ENTERSIZEMOVE|0232=WM_EXITSIZEMOVE|0233=WM_DROPFILES|0234=WM_MDIREFRESHMENU|' +
    '0238=WM_POINTERDEVICECHANGE|0239=WM_POINTERDEVICEINRANGE|023A=WM_POINTERDEVICEOUTOFRANGE|0240=WM_TOUCH|' +
    '0241=WM_NCPOINTERUPDATE|0242=WM_NCPOINTERDOWN|0243=WM_NCPOINTERUP|0245=WM_POINTERUPDATE|' +
    '0246=WM_POINTERDOWN|0247=WM_POINTERUP|0249=WM_POINTERENTER|024A=WM_POINTERLEAVE|024B=WM_POINTERACTIVATE|' +
    '024C=WM_POINTERCAPTURECHANGED|024D=WM_TOUCHHITTESTING|024E=WM_POINTERWHEEL|024F=WM_POINTERHWHEEL|' +
    '0251=WM_POINTERROUTEDTO|0252=WM_POINTERROUTEDAWAY|0253=WM_POINTERROUTEDRELEASED|0281=WM_IME_SETCONTEXT|' +
    '0282=WM_IME_NOTIFY|0283=WM_IME_CONTROL|0284=WM_IME_COMPOSITIONFULL|0285=WM_IME_SELECT|0286=WM_IME_CHAR|' +
    '0288=WM_IME_REQUEST|0290=WM_IME_KEYDOWN|0291=WM_IME_KEYUP|02A0=WM_NCMOUSEHOVER|02A1=WM_MOUSEHOVER|' +
    '02A2=WM_NCMOUSELEAVE|02A3=WM_MOUSELEAVE|02B1=WM_WTSSESSION_CHANGE|02E0=WM_DPICHANGED|' +
    '02E2=WM_DPICHANGED_BEFOREPARENT|02E3=WM_DPICHANGED_AFTERPARENT|02E4=WM_GETDPISCALEDSIZE|0300=WM_CUT|' +
    '0301=WM_COPY|0302=WM_PASTE|0303=WM_CLEAR|0304=WM_UNDO|0305=WM_RENDERFORMAT|0306=WM_RENDERALLFORMATS|' +
    '0307=WM_DESTROYCLIPBOARD|0308=WM_DRAWCLIPBOARD|0309=WM_PAINTCLIPBOARD|030A=WM_VSCROLLCLIPBOARD|' +
    '030B=WM_SIZECLIPBOARD|030C=WM_ASKCBFORMATNAME|030D=WM_CHANGECBCHAIN|030E=WM_HSCROLLCLIPBOARD|' +
    '030F=WM_QUERYNEWPALETTE|0310=WM_PALETTEISCHANGING|0311=WM_PALETTECHANGED|0312=WM_HOTKEY|0319=WM_APPCOMMAND|' +
    '031A=WM_THEMECHANGED|031D=WM_CLIPBOARDUPDATE|031E=WM_DWMCOMPOSITIONCHANGED|031F=WM_DWMNCRENDERINGCHANGED|' +
    '0320=WM_DWMCOLORIZATIONCOLORCHANGED|0321=WM_DWMWINDOWMAXIMIZEDCHANGE|0323=WM_DWMSENDICONICTHUMBNAIL|' +
    '0326=WM_DWMSENDICONICLIVEPREVIEWBITMAP|033F=WM_GETTITLEBARINFOEX|B000=CM_ACTIVATE|B001=CM_DEACTIVATE|' +
    'B002=CM_GOTFOCUS|B003=CM_LOSTFOCUS|B004=CM_CANCELMODE|B005=CM_DIALOGKEY|B006=CM_DIALOGCHAR|' +
    'B007=CM_FOCUSCHANGED|B008=CM_PARENTFONTCHANGED|B009=CM_PARENTCOLORCHANGED|B00A=CM_HITTEST|' +
    'B00B=CM_VISIBLECHANGED|B00C=CM_ENABLEDCHANGED|B00D=CM_COLORCHANGED|B00E=CM_FONTCHANGED|' +
    'B00F=CM_CURSORCHANGED|B010=CM_CTL3DCHANGED|B011=CM_PARENTCTL3DCHANGED|B012=CM_TEXTCHANGED|' +
    'B013=CM_MOUSEENTER|B014=CM_MOUSELEAVE|B015=CM_MENUCHANGED|B016=CM_APPKEYDOWN|B017=CM_APPSYSCOMMAND|' +
    'B018=CM_BUTTONPRESSED|B019=CM_SHOWINGCHANGED|B01A=CM_ENTER|B01B=CM_EXIT|B01C=CM_DESIGNHITTEST|' +
    'B01D=CM_ICONCHANGED|B01E=CM_WANTSPECIALKEY|B01F=CM_INVOKEHELP|B020=CM_WINDOWHOOK|B021=CM_RELEASE|' +
    'B022=CM_SHOWHINTCHANGED|B023=CM_PARENTSHOWHINTCHANGED|B024=CM_SYSCOLORCHANGE|B025=CM_WININICHANGE|' +
    'B026=CM_FONTCHANGE|B027=CM_TIMECHANGE|B028=CM_TABSTOPCHANGED|B029=CM_UIACTIVATE|B02A=CM_UIDEACTIVATE|' +
    'B02B=CM_DOCWINDOWACTIVATE|B02C=CM_CONTROLLISTCHANGE|B02D=CM_GETDATALINK|B02E=CM_CHILDKEY|B02F=CM_DRAG|' +
    'B030=CM_HINTSHOW|B031=CM_DIALOGHANDLE|B032=CM_ISTOOLCONTROL|B033=CM_RECREATEWND|B034=CM_INVALIDATE|' +
    'B035=CM_SYSFONTCHANGED|B036=CM_CONTROLCHANGE|B037=CM_CHANGED|B038=CM_DOCKCLIENT|B039=CM_UNDOCKCLIENT|' +
    'B03A=CM_FLOAT|B03B=CM_BORDERCHANGED|B03C=CM_BIDIMODECHANGED|B03D=CM_PARENTBIDIMODECHANGED|' +
    'B03E=CM_ALLCHILDRENFLIPPED|B03F=CM_ACTIONUPDATE|B040=CM_ACTIONEXECUTE|B041=CM_HINTSHOWPAUSE|' +
    'B042=CM_DOCKNOTIFICATION|B043=CM_MOUSEWHEEL|B044=CM_ISSHORTCUT|B045=CM_RAWX11EVENT|B12C=CM_DPICHANGED|';

function DbgMessageName(Msg: Cardinal): string;
const
  CN_BASE = $BC00;
var
  P: Integer;
  Buf: array[0..255] of Char;

  function TableName(M: Cardinal): string;
  begin
    Result := '';
    if M > $FFFF then Exit;
    P := Pos('|' + IntToHex(M, 4) + '=', MessageNames);
    if P = 0 then Exit;
    Result := Copy(MessageNames, P + 6, MaxInt);
    SetLength(Result, Pos('|', Result) - 1);
  end;

begin
  Result := TableName(Msg);
  if Result <> '' then Exit;
  { the VCL's notifications: CN_BASE + a WM_ message }
  if (Msg >= CN_BASE) and (Msg < $C000) then
  begin
    Result := TableName(Msg - CN_BASE);
    if Copy(Result, 1, 3) = 'WM_' then
    begin
      Result := 'CN_' + Copy(Result, 4, MaxInt);
      Exit;
    end;
  end;
  { a registered message: Windows keeps its name with the clipboard formats' }
  if (Msg >= $C000) and (Msg <= $FFFF) and (GetClipboardFormatName(Msg, Buf, SizeOf(Buf)) > 0) then
    Result := Buf
  else if (Msg >= $8000) and (Msg < $C000) then
    Result := Format('WM_APP + %d', [Msg - $8000])
  else if (Msg >= $0400) and (Msg < $8000) then
    Result := Format('WM_USER + %d', [Msg - $0400])
  else
    Result := '$' + IntToHex(Msg, 4);
end;

function DbgMessageText(Msg, WParam, LParam: Cardinal): string;
const
  KeyNames: array[0..6] of string = ('MK_LBUTTON', 'MK_RBUTTON', 'MK_SHIFT', 'MK_CONTROL', 'MK_MBUTTON',
    'MK_XBUTTON1', 'MK_XBUTTON2');
var
  I: Integer;
  Keys: string;
begin
  Result := DbgMessageName(Msg);
  { the mouse messages: the place in their LParam, the keys and buttons down in their WParam's low word (the
    wheel's: its turn in the high word) }
  if (Msg >= $0200) and (Msg <= $020E) then
  begin
    Result := Result + Format(' (X %d, Y %d', [SmallInt(LParam and $FFFF), SmallInt(LParam shr 16)]);
    if (Msg = $020A) or (Msg = $020E) then Result := Result + Format(', Delta %d', [SmallInt(WParam shr 16)]);
    Keys := '';
    for I := Low(KeyNames) to High(KeyNames) do
      if WParam and (1 shl I) <> 0 then
      begin
        if Keys <> '' then Keys := Keys + ' ';
        Keys := Keys + KeyNames[I];
      end;
    if Keys <> '' then Result := Result + ', ' + Keys;
    Result := Result + ')';
  end
  else
    Result := Result + Format(' (WParam $%.8x, LParam $%.8x)', [WParam, LParam]);
end;

{ Bit is one of the set whose Size bytes are Bits }
function SetBit(const Bits: array of Byte; Size: Integer; Bit: Int64): Boolean;
begin
  Result := (Bit >= 0) and (Bit < Size * 8) and ((Bits[Bit shr 3] and (1 shl (Bit and 7))) <> 0);
end;

{ the name of a Variant's type code (varInteger ...) }
function VariantTypeName(VT: Word): string;
const
  Names: array[0..$14] of string = ('varEmpty', 'varNull', 'varSmallint', 'varInteger', 'varSingle',
    'varDouble', 'varCurrency', 'varDate', 'varOleStr', 'varDispatch', 'varError', 'varBoolean', 'varVariant',
    'varUnknown', 'varDecimal', '', 'varShortInt', 'varByte', 'varWord', 'varLongWord', 'varInt64');
begin
  if (VT <= High(Names)) and (Names[VT] <> '') then
    Result := Names[VT]
  else if VT = $0100 then
    Result := 'varString'
  else if VT = $0101 then
    Result := 'varAny'
  else
    Result := Format('$%.4x', [VT]);
end;

{ TDbgEvaluator }

constructor TDbgEvaluator.Create(AHost: TDbgEvalHost);
begin
  inherited Create;
  FHost := AHost;
  FPtr := AHost.PtrSize;
end;

destructor TDbgEvaluator.Destroy;
begin
  FHost.Free;
  inherited Destroy;
end;

procedure TDbgEvaluator.Err(const Msg: string);
begin
  raise EDbgEval.Create(Msg);
end;

{ the program's memory at Addr cannot be read }
procedure TDbgEvaluator.ErrMem(Addr: TEvAddr);
begin
  Err(Format('Cannot read memory at $%.8x', [Addr]));
end;

{ Size bytes of the program's memory at Addr into Buf, else ErrMem }
procedure TDbgEvaluator.ReadOrErr(Addr: TEvAddr; var Buf; Size: Integer);
begin
  if not FHost.ReadMem(Addr, Buf, Size) then ErrMem(Addr);
end;

procedure TDbgEvaluator.InitFrame;
var
  EIP, Base: TEvAddr;
  Info: TTD32Info;
begin
  FFrameReady := True;
  FFrameInfo := nil;
  FFrameBase := 0;
  FFrameProc := -1;
  FFrameModule := -1;
  FFrameSyms := nil;
  FLostReady := False;
  FLost := nil;
  EIP := FHost.FrameEIP;
  if FHost.InfoByAddr(EIP, FFrameInfo, FFrameBase) and (FFrameInfo <> nil) then
  begin
    FFrameProc := FFrameInfo.ProcByAddr(EIP - FFrameBase);
    if FFrameProc >= 0 then
    begin
      FFrameModule := FFrameInfo.Procs[FFrameProc]^.Module;
      FFrameInfo.GetProcSymbols(FFrameProc, FFrameSyms);
    end
    else
      FFrameModule := FFrameInfo.ModuleByAddr(EIP - FFrameBase);
  end
  else
    FFrameInfo := nil;
  FFrameDataInfo := FFrameInfo;
  FFrameDataBase := FFrameBase;
  FFrameDataModule := FFrameModule;
  { copied code: its unit's variables are where the module that holds its data has them }
  if (FFrameInfo <> nil) and FHost.DataInfoByAddr(EIP, Info, Base) and (Info <> nil) and (Info <> FFrameInfo) then
  begin
    FFrameDataInfo := Info;
    FFrameDataBase := Base;
    FFrameDataModule := -1;
    if (FFrameModule >= 0) and (FFrameModule < FFrameInfo.ModuleCount) then
      FFrameDataModule := Info.FindModule(FFrameInfo.Modules[FFrameModule].Name);
  end;
end;

{ lexer }

procedure TDbgEvaluator.NextTok;
var
  Start, Code, N: Integer;
  S: string;
  C: Char;
  IsFloat: Boolean;
begin
  FTokStr := '';
  while (FPos <= Length(FText)) and (FText[FPos] <= ' ') do Inc(FPos);
  if FPos > Length(FText) then
  begin
    FTok := ttEOF;
    Exit;
  end;
  C := FText[FPos];
  if C in ['A'..'Z', 'a'..'z', '_'] then
  begin
    Start := FPos;
    while (FPos <= Length(FText)) and (FText[FPos] in ['A'..'Z', 'a'..'z', '0'..'9', '_']) do Inc(FPos);
    FTokStr := Copy(FText, Start, FPos - Start);
    FTok := ttIdent;
    Exit;
  end;
  if C = '$' then
  begin
    Start := FPos;
    Inc(FPos);
    while (FPos <= Length(FText)) and (FText[FPos] in ['0'..'9', 'A'..'F', 'a'..'f']) do Inc(FPos);
    S := Copy(FText, Start, FPos - Start);
    if Length(S) = 1 then
    begin
      // '$' followed by identifier characters: a compiler temporary name ($46032308) never
      // reaches here because those start with digits; treat a lone $ as an error
      Err('Invalid hexadecimal number');
    end;
    FTokInt := StrToInt64(S);
    if Length(S) <= 9 then FTokInt := FTokInt and $FFFFFFFF;
    FTok := ttInt;
    Exit;
  end;
  if C in ['0'..'9'] then
  begin
    Start := FPos;
    IsFloat := False;
    while (FPos <= Length(FText)) and (FText[FPos] in ['0'..'9']) do Inc(FPos);
    if (FPos < Length(FText)) and (FText[FPos] = '.') and (FText[FPos + 1] in ['0'..'9']) then
    begin
      IsFloat := True;
      Inc(FPos);
      while (FPos <= Length(FText)) and (FText[FPos] in ['0'..'9']) do Inc(FPos);
    end;
    if (FPos <= Length(FText)) and (FText[FPos] in ['e', 'E']) then
    begin
      N := FPos + 1;
      if (N <= Length(FText)) and (FText[N] in ['+', '-']) then Inc(N);
      if (N <= Length(FText)) and (FText[N] in ['0'..'9']) then
      begin
        IsFloat := True;
        FPos := N;
        while (FPos <= Length(FText)) and (FText[FPos] in ['0'..'9']) do Inc(FPos);
      end;
    end;
    S := Copy(FText, Start, FPos - Start);
    if IsFloat then
    begin
      Val(S, FTokFloat, Code);
      if Code <> 0 then Err('Invalid number: ' + S);
      FTok := ttFloat;
    end
    else
    begin
      Val(S, FTokInt, Code);
      if Code <> 0 then Err('Invalid number: ' + S);
      FTok := ttInt;
    end;
    Exit;
  end;
  if (C = '''') or (C = '#') then
  begin
    // string literal: 'text' and #nn pieces concatenated
    S := '';
    while FPos <= Length(FText) do
    begin
      if FText[FPos] = '''' then
      begin
        Inc(FPos);
        while True do
        begin
          if FPos > Length(FText) then Err('Unterminated string');
          if FText[FPos] = '''' then
          begin
            if (FPos < Length(FText)) and (FText[FPos + 1] = '''') then
            begin
              S := S + '''';
              Inc(FPos, 2);
            end
            else
            begin
              Inc(FPos);
              Break;
            end;
          end
          else
          begin
            S := S + FText[FPos];
            Inc(FPos);
          end;
        end;
      end
      else if FText[FPos] = '#' then
      begin
        Inc(FPos);
        Start := FPos;
        if (FPos <= Length(FText)) and (FText[FPos] = '$') then Inc(FPos);
        while (FPos <= Length(FText)) and (FText[FPos] in ['0'..'9', 'A'..'F', 'a'..'f']) do Inc(FPos);
        N := StrToIntDef(Copy(FText, Start, FPos - Start), -1);
        if (N < 0) or (N > 255) then Err('Invalid character code');
        S := S + Chr(N);
      end
      else
        Break;
    end;
    FTokStr := S;
    FTok := ttStr;
    Exit;
  end;
  // symbols
  FTok := ttSym;
  if FPos < Length(FText) then
  begin
    S := Copy(FText, FPos, 2);
    if (S = '<>') or (S = '<=') or (S = '>=') then
    begin
      FTokStr := S;
      Inc(FPos, 2);
      Exit;
    end;
  end;
  FTokStr := C;
  Inc(FPos);
  if not (C in ['+', '-', '*', '/', '(', ')', '[', ']', '.', ',', '^', '@', '=', '<', '>']) then
    Err('Unexpected character "' + C + '"');
end;

function TDbgEvaluator.IsSym(const S: string): Boolean;
begin
  Result := (FTok = ttSym) and (FTokStr = S);
end;

function TDbgEvaluator.IsKeyword(const S: string): Boolean;
begin
  Result := (FTok = ttIdent) and SameText(FTokStr, S);
end;

procedure TDbgEvaluator.Expect(const S: string);
begin
  if not IsSym(S) then Err('"' + S + '" expected');
  NextTok;
end;

{ type helpers }

function TDbgEvaluator.GetT(Info: TTD32Info; Idx: Cardinal; out T: TTDTypeInfo): Boolean;
begin
  if Idx < $1000 then
  begin
    Result := GetPrimitiveType(Idx, T);
    if T.Kind = tkPointer then T.Size := FPtr;    // a pointer of the program's size
  end
  else if Info <> nil then
    Result := Info.GetType(Idx, T)
  else
  begin
    GetPrimitiveType(0, T);
    Result := False;
  end;
end;

function TDbgEvaluator.TypeOf(const V: TEvValue; out T: TTDTypeInfo): Boolean;
begin
  Result := GetT(V.Info, V.TypeIdx, T);
end;

function TDbgEvaluator.SizeOfType(Info: TTD32Info; Idx: Cardinal): Integer;
var
  T: TTDTypeInfo;
begin
  if GetT(Info, Idx, T) then
    Result := T.Size
  else
    Result := -1;
end;

function TDbgEvaluator.TypeNameOf(const V: TEvValue): string;
begin
  Result := '';
  case V.Kind of
    evConst:
      if V.TypeIdx = 0 then
        case V.CK of
          ecInt: Result := 'Integer';
          ecFloat: Result := 'Extended';
          ecStr: Result := 'string';
          ecBool: Result := 'Boolean';
          ecChar: Result := 'Char';
          ecPtr: Result := 'Pointer';
        end;
    evUnit: Result := 'unit';
  end;
  if Result <> '' then Exit;
  if V.TypeIdx < $1000 then
    Result := PrimitiveTypeName(V.TypeIdx)
  else if V.Info <> nil then
    Result := V.Info.TypeName(V.TypeIdx)
  else
    Result := '?';
end;

{ Size in bytes of the integer type V has for "not", "shl" and "shr", which work in the operand's
  own type; Signed: Integer-like. An untyped constant is an Integer, a Cardinal or an Int64 by
  its value. X: the value of V. }
function TDbgEvaluator.OrdWidth(const V: TEvValue; X: Int64; out Signed: Boolean): Integer;
var
  T: TTDTypeInfo;
begin
  if (V.Kind <> evConst) and TypeOf(V, T) and (T.Size in [1, 2, 4, 8]) then
  begin
    Result := T.Size;
    Signed := (T.Kind = tkInteger) and T.Signed;
  end
  else
  begin
    Signed := (X >= Low(Integer)) and (X <= High(Integer));
    if Signed or ((X >= 0) and (X <= High(Cardinal))) then Result := 4 else Result := 8;
    if Result = 8 then Signed := True;
  end;
end;

{ memory helpers }

function TDbgEvaluator.RdDWord(Addr: TEvAddr; out V: Cardinal): Boolean;
begin
  V := 0;
  Result := FHost.ReadMem(Addr, V, 4);
end;

function TDbgEvaluator.RdPtr(Addr: TEvAddr; out V: TEvAddr): Boolean;
begin
  V := 0;
  Result := FHost.ReadMem(Addr, V, FPtr);
end;

{ Delphi 6's fixed offsets; a 64-bit program's RTL moves them with its version: its vmtSelfPtr found below the VMT
  (VmtSelfOffset64), the class name 64 bytes above it, the parent 80 }
function TDbgEvaluator.VmtOffset(VMT: TEvAddr; Parent: Boolean): Integer;
begin
  if FPtr = 4 then
  begin
    if Parent then Result := vmtParent else Result := vmtClassName;
    Exit;
  end;
  if FVmtSelf = 0 then FVmtSelf := VmtSelfOffset64(FHost.ReadMem, VMT);
  if FVmtSelf = 0 then
  begin
    if Parent then Result := vmtParent64 else Result := vmtClassName64;
  end
  else if Parent then Result := FVmtSelf + 80
  else Result := FVmtSelf + 64;
end;

procedure TDbgEvaluator.LoadRaw(const V: TEvValue; var Buf; Size: Integer);
var
  R: Int64;
  Tmp: Int64;
begin
  case V.Kind of
    evMem:
      ReadOrErr(V.Addr, Buf, Size);
    evReg:
      begin
        if not FHost.GetReg(V.Reg, R) then Err('Register value is not available');
        FillChar(Buf, Size, 0);
        if Size > 8 then Move(R, Buf, 8) else Move(R, Buf, Size);
      end;
    evConst:
      begin
        Tmp := V.I;
        FillChar(Buf, Size, 0);
        if Size > 8 then Move(Tmp, Buf, 8) else Move(Tmp, Buf, Size);
      end;
  else
    Err('Expression has no value');
  end;
end;

function TDbgEvaluator.LoadInt(const V: TEvValue): Int64;
var
  T: TTDTypeInfo;
  B: array[0..7] of Byte;
  Size: Integer;
begin
  Result := 0;
  if V.Kind = evConst then
  begin
    case V.CK of
      ecInt, ecBool, ecChar, ecPtr: Result := V.I;
      ecFloat: Err('Ordinal value expected');
      ecStr:
        if Length(V.S) = 1 then
          Result := Ord(V.S[1])
        else
          Err('Ordinal value expected');
    end;
    Exit;
  end;
  if not TypeOf(V, T) then Err('Unknown type');
  Size := T.Size;
  case T.Kind of
    tkInteger, tkBoolean, tkChar, tkWideChar, tkEnum: ;
    tkPointer, tkClassRef, tkObject, tkInterface, tkProcedure, tkDynArray, tkAnsiString, tkWideString,
    tkOpenArray, tkUnicodeString:
      Size := FPtr;
  else
    Err('Ordinal value expected');
  end;
  if not (Size in [1, 2, 4, 8]) then Err('Unsupported ordinal size');
  FillChar(B, SizeOf(B), 0);
  LoadRaw(V, B, Size);
  case Size of
    1: if (T.Kind = tkInteger) and T.Signed then Result := ShortInt(B[0]) else Result := B[0];
    2: if (T.Kind = tkInteger) and T.Signed then Result := PSmallInt(@B)^ else Result := PWord(@B)^;
    4: if (T.Kind = tkInteger) and T.Signed then Result := PInteger(@B)^ else Result := PCardinal(@B)^;
    8: Result := PInt64(@B)^;
  end;
end;

function TDbgEvaluator.LoadPtr(const V: TEvValue): TEvAddr;
begin
  Result := LoadInt(V);
  if FPtr = 4 then Result := Result and $FFFFFFFF;
end;

function TDbgEvaluator.IsFloatValue(const V: TEvValue): Boolean;
var
  T: TTDTypeInfo;
begin
  if V.Kind = evConst then
    Result := V.CK = ecFloat
  else
    Result := TypeOf(V, T) and (T.Kind in [tkFloat, tkCurrency]);
end;

function TDbgEvaluator.LoadFloat(const V: TEvValue): Extended;
var
  T: TTDTypeInfo;
  S: Single;
  D: Double;
  E: Extended;
  R: Real48;
  C: Int64;
begin
  Result := 0;
  if V.Kind = evConst then
  begin
    if V.CK = ecFloat then Result := V.F else Result := LoadInt(V);
    Exit;
  end;
  if not TypeOf(V, T) then Err('Unknown type');
  case T.Kind of
    tkFloat:
      case T.FloatKind of
        fkSingle: begin LoadRaw(V, S, 4); Result := S; end;
        fkDouble: begin LoadRaw(V, D, 8); Result := D; end;
        fkExtended: begin LoadRaw(V, E, 10); Result := E; end;
        fkReal48: begin LoadRaw(V, R, 6); Result := R; end;
      end;
    tkCurrency:
      begin
        LoadRaw(V, C, 8);
        Result := C / 10000;
      end;
  else
    Result := LoadInt(V);
  end;
end;

function TDbgEvaluator.IsOrdinalValue(const V: TEvValue): Boolean;
var
  T: TTDTypeInfo;
begin
  if V.Kind = evConst then
    Result := (V.CK in [ecInt, ecBool, ecChar, ecPtr]) or ((V.CK = ecStr) and (Length(V.S) = 1))
  else
    Result := TypeOf(V, T) and (T.Kind in [tkInteger, tkBoolean, tkChar, tkWideChar, tkEnum, tkPointer,
      tkClassRef, tkObject, tkInterface, tkProcedure, tkDynArray]);
end;

function TDbgEvaluator.IsStringValue(const V: TEvValue): Boolean;
var
  T, E: TTDTypeInfo;
begin
  Result := False;
  if V.Kind = evConst then
  begin
    Result := V.CK in [ecStr, ecChar];
    Exit;
  end;
  if not TypeOf(V, T) then Exit;
  case T.Kind of
    tkAnsiString, tkWideString, tkUnicodeString, tkShortString, tkChar, tkWideChar: Result := True;
    tkPointer:
      Result := not T.IsRef and GetT(V.Info, T.ElemType, E) and (E.Kind in [tkChar, tkWideChar]);
  end;
end;

function TDbgEvaluator.LenAt(P: TEvAddr): Cardinal;
begin
  // the length stored before the data of a long string or a dynamic array
  if not RdDWord(P - 4, Result) then ErrMem(P - 4);
end;

function TDbgEvaluator.ReadCStr(P: TEvAddr; MaxLen: Integer; out Truncated: Boolean): string;
begin
  // a dangling PChar is an error, not an empty string
  if not ReadCString(FHost.ReadMem, P, MaxLen, Result, Truncated) then ErrMem(P);
end;

function TDbgEvaluator.ReadWStr(P: TEvAddr; CharCount: Integer; ZeroTerm: Boolean; out Truncated: Boolean): string;
var
  W: WideString;
  Buf: array[0..127] of WideChar;
  N, Chunk, Total: Integer;
  Done: Boolean;
begin
  Truncated := False;
  W := '';
  Done := False;
  Total := 0;
  if not ZeroTerm and (CharCount > MAX_STR_DISPLAY) then
  begin
    CharCount := MAX_STR_DISPLAY;
    Truncated := True;
  end;
  while not Done do
  begin
    Chunk := SizeOf(Buf);
    N := $1000 - Integer(P and $FFF);
    if N < Chunk then Chunk := N and not 1;
    if Chunk <= 0 then Chunk := 2;
    if not ZeroTerm and (Chunk > (CharCount - Total) * 2) then Chunk := (CharCount - Total) * 2;
    if Chunk <= 0 then Break;
    if not FHost.ReadMem(P, Buf, Chunk) then
    begin
      // nothing readable is an error; a string running into an unreadable page is cut short
      if Total = 0 then ErrMem(P);
      Truncated := True;
      Break;
    end;
    { the characters of the chunk up to a #0, appended in one piece (a WideString has no spare
      room: each character on its own was a reallocation) }
    N := 0;
    while (N < Chunk div 2) and not (ZeroTerm and (Buf[N] = #0)) do Inc(N);
    Done := N < Chunk div 2;
    if N > 0 then
    begin
      SetLength(W, Total + N);
      Move(Buf[0], W[Total + 1], N * SizeOf(WideChar));
      Inc(Total, N);
    end;
    Inc(P, Chunk);
    if ZeroTerm and (Total >= MAX_STR_DISPLAY) then
    begin
      Truncated := True;
      Break;
    end;
    if not ZeroTerm and (Total >= CharCount) then Break;
  end;
  Result := WideToAnsi(W);
end;

function TDbgEvaluator.ReadLStr(P: TEvAddr; MaxLen: Integer; out S: string; out Truncated: Boolean): Boolean;
var
  Len: Cardinal;
begin
  S := '';
  Truncated := False;
  Result := P = 0;               // nil is the empty string
  if Result or not RdDWord(P - 4, Len) then Exit;
  Truncated := Len > Cardinal(MaxLen);
  if Truncated then Len := MaxLen;
  SetLength(S, Len);
  Result := (Len = 0) or FHost.ReadMem(P, S[1], Len);
  if not Result then S := '';
end;

function TDbgEvaluator.ReadWideStr(P: TEvAddr; out Truncated: Boolean): string;
begin
  Truncated := False;
  Result := '';
  // the length before the characters counts bytes
  if P <> 0 then Result := ReadWStr(P, LenAt(P) div 2, False, Truncated);
end;

function TDbgEvaluator.ReadUStr(P: TEvAddr; out Truncated: Boolean): string;
begin
  Truncated := False;
  Result := '';
  if P <> 0 then Result := ReadWStr(P, LenAt(P), False, Truncated);
end;

function TDbgEvaluator.DynLen(P: TEvAddr): Int64;
begin
  Result := 0;
  if P = 0 then Exit;
  if FPtr = 4 then Result := LenAt(P)
  else if not FHost.ReadMem(P - 8, Result, 8) then ErrMem(P - 8);
end;

function TDbgEvaluator.LoadShortStr(const V: TEvValue): string;
var
  B: Byte;
begin
  if V.Kind <> evMem then Err('Cannot read string');
  LoadRaw(V, B, 1);
  SetLength(Result, B);
  if (B > 0) and not FHost.ReadMem(V.Addr + 1, Result[1], B) then Err('Cannot read string');
end;

function TDbgEvaluator.ReadAnsiString(P: TEvAddr; MaxLen: Integer): string;
var
  Trunc: Boolean;
begin
  ReadLStr(P, MaxLen, Result, Trunc);
end;

function TDbgEvaluator.LoadStr(const V: TEvValue): string;
var
  T: TTDTypeInfo;
  P: TEvAddr;
  Trunc: Boolean;
begin
  Result := '';
  if V.Kind = evConst then
  begin
    case V.CK of
      ecStr: Result := V.S;
      ecChar: Result := Chr(V.I and $FF);
    else
      Err('String value expected');
    end;
    Exit;
  end;
  if not TypeOf(V, T) then Err('Unknown type');
  case T.Kind of
    tkAnsiString:
      if not ReadLStr(LoadPtr(V), 1024 * 1024, Result, Trunc) then Err('Cannot read string');
    tkShortString: Result := LoadShortStr(V);
    tkWideString: Result := ReadWideStr(LoadPtr(V), Trunc);
    tkUnicodeString: Result := ReadUStr(LoadPtr(V), Trunc);
    tkChar: Result := Chr(LoadInt(V) and $FF);
    tkWideChar: Result := WideToAnsi(WideChar(LoadInt(V) and $FFFF));
    tkPointer:
      begin
        P := LoadPtr(V);
        if P <> 0 then
        begin
          if IsStringValue(V) and GetT(V.Info, T.ElemType, T) and (T.Kind = tkWideChar) then
            Result := ReadWStr(P, 0, True, Trunc)
          else
            Result := ReadCStr(P, 65536, Trunc);
        end;
      end;
  else
    Err('String value expected');
  end;
end;

function TDbgEvaluator.ReadVMTClassName(VMT: TEvAddr): string;
var
  NamePtr: TEvAddr;
begin
  Result := '';
  if (VMT >= $10000) and RdPtr(VMT + VmtOffset(VMT, False), NamePtr) then
    Result := ReadClassNameAt(FHost.ReadMem, NamePtr);
end;

function TDbgEvaluator.ReadClassName(Obj: TEvAddr): string;
var
  VMT: TEvAddr;
begin
  Result := '';
  if (Obj < $10000) or not RdPtr(Obj, VMT) then Exit;
  Result := ReadVMTClassName(VMT);
end;

{ AClassName is one of Names, the class names TDbgEvaluator.ClassNames gives }
function NamesHaveClass(const Names, AClassName: string): Boolean;
begin
  Result := Pos('|' + UpperCase(AClassName) + '|', Names) > 0;
end;

function TDbgEvaluator.InheritsFromName(Obj: TEvAddr; const AClassName: string): Boolean;
begin
  Result := NamesHaveClass(ClassNames(Obj), AClassName);
end;

{ value constructors }

function TDbgEvaluator.MemValue(Info: TTD32Info; Base, Addr: TEvAddr; TypeIdx: Cardinal): TEvValue;
begin
  InitValue(Result);
  Result.Kind := evMem;
  Result.Info := Info;
  Result.Base := Base;
  Result.Addr := Addr;
  Result.TypeIdx := TypeIdx;
end;

function TDbgEvaluator.IntConst(I: Int64): TEvValue;
begin
  InitValue(Result);
  Result.Kind := evConst;
  Result.CK := ecInt;
  Result.I := I;
end;

function TDbgEvaluator.FloatConst(F: Extended): TEvValue;
begin
  InitValue(Result);
  Result.Kind := evConst;
  Result.CK := ecFloat;
  Result.F := F;
end;

function TDbgEvaluator.BoolConst(B: Boolean): TEvValue;
begin
  InitValue(Result);
  Result.Kind := evConst;
  Result.CK := ecBool;
  Result.I := Ord(B);
end;

function TDbgEvaluator.StrConst(const S: string): TEvValue;
begin
  InitValue(Result);
  Result.Kind := evConst;
  Result.CK := ecStr;
  Result.S := S;
end;

function TDbgEvaluator.AutoDeref(const V: TEvValue): TEvValue;
var
  T: TTDTypeInfo;
  P, HAt: TEvAddr;
  H: Cardinal;
begin
  Result := V;
  if (V.Kind in [evMem, evReg]) and TypeOf(V, T) then
  begin
    if (T.Kind = tkPointer) and T.IsRef then
    begin
      P := LoadPtr(V);
      Result := MemValue(V.Info, V.Base, P, T.ElemType);
    end
    else if (T.Kind = tkOpenArray) and (V.Kind = evMem) and (T.Leaf = LF_POINTER) then
    begin
      { open array parameter: the hidden High value sits in the next lower stack slot - a 64-bit program's in the
        next parameter's home slot, above }
      if FPtr = 8 then HAt := V.Addr + 8 else HAt := V.Addr - 4;
      if RdDWord(HAt, H) and (Integer(H) >= -1) and (Integer(H) < $1000000) then
      begin
        Result.HighKnown := True;
        Result.HighValue := Integer(H);
      end;
    end;
  end;
end;

function TDbgEvaluator.Dcc64Register(const Nm: string; Info: TTD32Info; Base: TEvAddr; Reg: Integer; From,
  Len: Cardinal; Size: Integer): Integer;
const
  { dcc64's numbers 17 .. 24: the register's low three bits (EAX 0, ECX 1, EDX 2, EBX 3, ESP 4, EBP 5, ESI 6, EDI 7) }
  LowBits: array[17..24] of Integer = (0, 2, 1, 3, 7, 6, 4, 5);
  { a register's (machine number) CodeView AMD64 number, less CV_AMD64_RAX }
  CVOrder: array[0..15] of Integer = (0, 2, 3, 1, 7, 6, 4, 5, 8, 9, 10, 11, 12, 13, 14, 15);
var
  M, R: Integer;
  LowUsed, HighUsed: Boolean;
  Code: array of Byte;
  P, N, I, J: Integer;
  S: string;
  VL, VH, Mask: Int64;
begin
  if (Reg < 17) or (Reg > 24) then
    Err(Format('"%s" is held in a register the debugger does not know', [Nm]));
  M := LowBits[Reg];
  { RSP and RBP hold no variable: R12, R13 }
  if M in [4, 5] then
  begin
    Result := CV_AMD64_RAX + CVOrder[M + 8];
    Exit;
  end;
  LowUsed := False;
  HighUsed := False;
  if Len > 0 then
  begin
    if Len > 4096 then Len := 4096;
    SetLength(Code, Len + 16);
    if FHost.ReadMem(Base + From, Code[0], Len) then
    begin
      P := 0;
      while P < Integer(Len) do
      begin
        N := DisasmInstr64(@Code[P], Integer(Len) - P + 15, Base + From + P, S);
        if N <= 0 then Break;
        { the registers its words name }
        I := 1;
        while I <= Length(S) do
        begin
          while (I <= Length(S)) and not (S[I] in ['a'..'z', '0'..'9']) do Inc(I);
          J := I;
          while (J <= Length(S)) and (S[J] in ['a'..'z', '0'..'9']) do Inc(J);
          if J > I then
          begin
            R := RegisterOfName(Copy(S, I, J - I));
            if R = M then LowUsed := True
            else if R = M + 8 then HighUsed := True;
          end;
          I := J;
        end;
        Inc(P, N);
      end;
    end;
  end;
  if HighUsed and not LowUsed then
    Result := CV_AMD64_RAX + CVOrder[M + 8]
  else if LowUsed and HighUsed then
  begin
    { both are used where it lives: the debug information does not tell which one holds it }
    if (Size > 0) and (Size < 8) then Mask := (Int64(1) shl (Size * 8)) - 1 else Mask := -1;
    if not FHost.GetReg(CV_AMD64_RAX + CVOrder[M], VL) then VL := 0;
    if not FHost.GetReg(CV_AMD64_RAX + CVOrder[M + 8], VH) then VH := 0;
    Err(Format('"%s" is held in %s or %s, which the debug information does not tell apart: %d or %d',
      [Nm, UpperCase(Register64Name(M)), UpperCase(Register64Name(M + 8)), VL and Mask, VH and Mask]));
    Result := 0;
  end
  else
    Result := CV_AMD64_RAX + CVOrder[M];
end;

function TDbgEvaluator.SymValue(Info: TTD32Info; Base: TEvAddr; const Sym: TTDSymbol; EBP, EIP: TEvAddr;
  Top: Boolean): TEvValue;
var
  I, Reg: Integer;
  RFrom, RLen: Cardinal;
  Nm: string;
begin
  InitValue(Result);
  Result.Info := Info;
  Result.Base := Base;
  Result.TypeIdx := Sym.TypeIdx;
  Nm := Info.NameStr(Sym.NameIdx);
  case Sym.Kind of
    S_BPREL32:
      begin
        Result.Kind := evMem;
        Result.Addr := EBP + Sym.Offset;
      end;
    S_REGISTER:
      begin
        if not Top then
          Err(Format('"%s" is held in a register and is not available in this stack frame', [Nm]));
        Reg := Sym.Reg;
        RFrom := 0;
        RLen := 0;
        if Reg = 0 then
          for I := 0 to High(Sym.Ranges) do
            if (EIP - Base >= Sym.Ranges[I].Start) and (EIP - Base < Int64(Sym.Ranges[I].Start) + Sym.Ranges[I].Len) then
            begin
              Reg := Sym.Ranges[I].Reg;
              RFrom := Sym.Ranges[I].Start;
              RLen := Sym.Ranges[I].Len;
              Break;
            end;
        if Reg = 0 then
          Err(Format('"%s" is not available here (eliminated by the optimizer)', [Nm]));
        if FPtr = 8 then Reg := Dcc64Register(Nm, Info, Base, Reg, RFrom, RLen, SizeOfType(Info, Sym.TypeIdx));
        Result.Kind := evReg;
        Result.Reg := Reg;
      end;
    S_LDATA32, S_GDATA32, S_PUB32:
      begin
        Result.Kind := evMem;
        Result.Addr := Base + Cardinal(Sym.Offset);
      end;
    S_PCONSTANT, S_CONST:
      begin
        Result.Kind := evConst;
        Result.CK := ecInt;
        Result.I := Sym.Value;
      end;
  else
    Err(Format('"%s" cannot be evaluated', [Nm]));
  end;
  Result := AutoDeref(Result);
end;

{ symbol lookup }

function TDbgEvaluator.PickLocal(const Name: string; const Syms: TTDSymbolArray; out Index: Integer): Boolean;
var
  I, Count, First, J, Best: Integer;
  Cand: array[0..31] of Integer;
  Code: array of Byte;
  ProcStart, EIP, BestAddr, A: Cardinal;
  Len, D: Integer;
begin
  Index := -1;
  Count := 0;
  First := -1;
  for I := 0 to High(Syms) do
    if ((Syms[I].Kind = S_BPREL32) or (Syms[I].Kind = S_REGISTER) or (Syms[I].Kind = S_LDATA32) or
      (Syms[I].Kind = S_PCONSTANT) or (Syms[I].Kind = S_CONST)) and
      FFrameInfo.NameEquals(Syms[I].NameIdx, Name) then
    begin
      if First < 0 then First := I;
      if Count < 32 then
      begin
        Cand[Count] := I;
        Inc(Count);
      end;
    end;
  Result := First >= 0;
  if not Result then Exit;
  Index := First;
  if Count < 2 then Exit;
  // Several locals share the name (typically "E" of several "on E: ..." handlers, which the
  // compiler does not put into separate scopes). Pick the one whose stack slot was written
  // last before the current location: mov [ebp+d],eax = 89 45 dd | 89 85 dddddddd.
  if (FFrameProc < 0) or (FFrameInfo = nil) then Exit;
  ProcStart := FFrameBase + FFrameInfo.Procs[FFrameProc]^.Start;
  EIP := FHost.FrameEIP;
  if (EIP <= ProcStart) or (EIP - ProcStart > $40000) then Exit;
  Len := EIP - ProcStart;
  SetLength(Code, Len + 8);
  if not FHost.ReadMem(ProcStart, Code[0], Len) then Exit;
  Best := -1;
  BestAddr := 0;
  for J := 0 to Count - 1 do
    if Syms[Cand[J]].Kind = S_BPREL32 then
    begin
      D := Syms[Cand[J]].Offset;
      A := 0;
      I := 0;
      while I < Len - 2 do
      begin
        if Code[I] = $89 then
        begin
          if (D >= -128) and (D <= 127) and (Code[I + 1] = $45) and (ShortInt(Code[I + 2]) = D) then
            A := ProcStart + Cardinal(I)
          else if (Code[I + 1] = $85) and (I < Len - 5) and (PInteger(@Code[I + 2])^ = D) then
            A := ProcStart + Cardinal(I);
        end;
        Inc(I);
      end;
      if (A <> 0) and (A >= BestAddr) then
      begin
        BestAddr := A;
        Best := Cand[J];
      end;
    end;
  if Best >= 0 then Index := Best;
end;

function TDbgEvaluator.LookupLocal(const Name: string; out V: TEvValue): Boolean;
var
  Idx: Integer;
begin
  Result := False;
  InitValue(V);
  if (FFrameInfo = nil) or (FFrameProc < 0) then Exit;
  if not PickLocal(Name, FFrameSyms, Idx) then
  begin
    FindLostParams;
    for Idx := 0 to High(FLost) do
      if SameText(FLost[Idx].Name, Name) then
      begin
        V := LostParamValue(FLost[Idx]);
        Result := True;
        Exit;
      end;
    Exit;
  end;
  V := SymValue(FFrameInfo, FFrameBase, FFrameSyms[Idx], FHost.FrameEBP, FHost.FrameEIP, FHost.IsTopFrame);
  Result := True;
end;

{ the parameter names of the routine Name ('TForm1.Button1Click') declared at or above the line Line of the source
  Text: the declaration's parameter list, comments left out (a name of each, in their order); False when it is not
  found }
function DeclaredParams(const Text: string; Line: Integer; const Name: string; Names: TStrings): Boolean;
const
  Kinds: array[0..3] of string = ('PROCEDURE ', 'FUNCTION ', 'CONSTRUCTOR ', 'DESTRUCTOR ');
  Modifiers: array[0..3] of string = ('CONST ', 'VAR ', 'OUT ', 'CONSTREF ');
var
  Lines: TStringList;
  I, K, P, Depth: Integer;
  U, S, Decl, Group, Part: string;
  InBrace, InParen, Found: Boolean;
begin
  Result := False;
  Names.Clear;
  Lines := TStringList.Create;
  try
    Lines.Text := Text;
    if (Line < 1) or (Line > Lines.Count) then Exit;
    { the declaration: the nearest line above that names the routine after a routine's keyword }
    I := Line - 1;
    Found := False;
    while (I >= 0) and (I >= Line - 60) and not Found do
    begin
      U := UpperCase(Lines[I]);
      P := Pos(UpperCase(Name), U);
      if P > 0 then
        for K := 0 to High(Kinds) do
          if (Pos(Kinds[K], U) > 0) and (Pos(Kinds[K], U) < P) then Found := True;
      if not Found then Dec(I);
    end;
    if not Found then Exit;
    { its text from the name on, comments out, up to the end of the parameter list }
    S := '';
    for K := I to Lines.Count - 1 do
    begin
      S := S + ' ' + Lines[K];
      if (Pos(')', Lines[K]) > 0) or ((K > I) and (Pos(';', Lines[K]) > 0)) or (K > I + 30) then Break;
    end;
    S := Copy(S, Pos(UpperCase(Name), UpperCase(S)) + Length(Name), MaxInt);
    Decl := '';
    InBrace := False;
    InParen := False;
    P := 1;
    while P <= Length(S) do
    begin
      if InBrace then
      begin
        if S[P] = '}' then InBrace := False;
      end
      else if InParen then
      begin
        if (S[P] = '*') and (P < Length(S)) and (S[P + 1] = ')') then
        begin
          InParen := False;
          Inc(P);
        end;
      end
      else if S[P] = '{' then InBrace := True
      else if (S[P] = '(') and (P < Length(S)) and (S[P + 1] = '*') then
      begin
        InParen := True;
        Inc(P);
      end
      else
        Decl := Decl + S[P];
      Inc(P);
    end;
    Decl := TrimLeft(Decl);
    Result := True;
    if (Decl = '') or (Decl[1] <> '(') then Exit;     // no parameters
    { the list's groups, ';' apart: "const A, B: T", "var C" }
    Depth := 0;
    Group := '';
    for P := 2 to Length(Decl) do
    begin
      if Decl[P] = '(' then Inc(Depth)
      else if Decl[P] = ')' then
      begin
        if Depth = 0 then Break;
        Dec(Depth);
      end;
      if (Decl[P] = ';') and (Depth = 0) then
      begin
        Group := Group + ';';
        Continue;
      end;
      Group := Group + Decl[P];
    end;
    while Group <> '' do
    begin
      K := Pos(';', Group);
      if K = 0 then K := Length(Group) + 1;
      Part := Trim(Copy(Group, 1, K - 1));
      Delete(Group, 1, K);
      K := Pos(':', Part);
      if K > 0 then Part := Copy(Part, 1, K - 1);
      U := UpperCase(Part);
      for K := 0 to High(Modifiers) do
        if Copy(U, 1, Length(Modifiers[K])) = Modifiers[K] then
        begin
          Delete(Part, 1, Length(Modifiers[K]));
          Break;
        end;
      while Part <> '' do
      begin
        K := Pos(',', Part);
        if K = 0 then K := Length(Part) + 1;
        S := Trim(Copy(Part, 1, K - 1));
        Delete(Part, 1, K);
        if S <> '' then Names.Add(S);
      end;
    end;
  finally
    Lines.Free;
  end;
end;

procedure TDbgEvaluator.FindLostParams;
var
  Names: TStringList;
  PT, AT: TTDTypeInfo;
  Args: TCardinalArray;
  Pr: PTDProc;
  Text: string;
  Line, I, Slot, N: Integer;
  Known: Boolean;
begin
  if FLostReady then Exit;
  FLostReady := True;
  FLost := nil;
  if (FPtr <> 8) or (FFrameInfo = nil) or (FFrameProc < 0) then Exit;
  Pr := FFrameInfo.Procs[FFrameProc];
  if not GetT(FFrameInfo, Pr^.TypeIdx, PT) or (PT.Kind <> tkProcedure) or
    not FFrameInfo.GetArgs(PT.ArgList, Args) or (Length(Args) = 0) then Exit;
  Text := FHost.SourceText(FFrameBase + Pr^.Start, Line);
  if Text = '' then Exit;
  Names := TStringList.Create;
  try
    if not DeclaredParams(Text, Line, FFrameInfo.ProcShortName(FFrameProc), Names) or
      (Names.Count <> Length(Args)) then Exit;
    { the places: Self first (a method's), then a hidden result, then the parameters - an open array two (its
      address, its High) }
    Slot := 0;
    if PT.ElemType <> 0 then Inc(Slot);
    if (PT.RetType <> 0) and (PT.RetType <> T_VOID) and HiddenResultOf(FFrameInfo, PT.RetType) then Inc(Slot);
    for I := 0 to Names.Count - 1 do
    begin
      Known := False;
      for N := 0 to High(FFrameSyms) do
        if FFrameInfo.NameEquals(FFrameSyms[N].NameIdx, Names[I]) then Known := True;
      if not Known then
      begin
        N := Length(FLost);
        SetLength(FLost, N + 1);
        FLost[N].Name := Names[I];
        FLost[N].TypeIdx := Args[I];
        FLost[N].Slot := Slot;
      end;
      if GetT(FFrameInfo, Args[I], AT) and (AT.Kind = tkOpenArray) then Inc(Slot, 2) else Inc(Slot);
    end;
  finally
    Names.Free;
  end;
end;

function TDbgEvaluator.LostParamValue(const P: TEvLostParam): TEvValue;
const
  { the argument registers RCX, RDX, R8, R9: machine numbers, CodeView AMD64 numbers }
  ArgReg: array[0..3] of Integer = (1, 2, 8, 9);
  ArgCV: array[0..3] of Integer = (CV_AMD64_RAX + 2, CV_AMD64_RAX + 3, CV_AMD64_RAX + 8, CV_AMD64_RAX + 9);
var
  T: TTDTypeInfo;
  Start, EIP, RetLoc: TEvAddr;
  Code: array of Byte;
  Pos_, N, K, R: Integer;
  S, Mn, Dest: string;
  Kept: Boolean;
begin
  InitValue(Result);
  if (P.Slot >= 4) and (FHost.FrameRetLoc <> 0) then
  begin
    { the caller's stack slot: above the return address and the four registers' home slots }
    RetLoc := FHost.FrameRetLoc;
    Result := AutoDeref(MemValue(FFrameInfo, FFrameBase, RetLoc + 8 + 8 * P.Slot, P.TypeIdx));
    Exit;
  end;
  Kept := (P.Slot >= 0) and (P.Slot < 4) and FHost.IsTopFrame and GetT(FFrameInfo, P.TypeIdx, T) and
    not (T.Kind in [tkFloat, tkCurrency]);
  if Kept then
  begin
    { the code from the routine's start to the stop: no call, nothing written into the register }
    Start := FFrameBase + FFrameInfo.Procs[FFrameProc]^.Start;
    EIP := FHost.FrameEIP;
    N := Integer(EIP - Start);
    if (N < 0) or (N > 4096) then Kept := False
    else if N > 0 then
    begin
      SetLength(Code, N + 16);
      Kept := FHost.ReadMem(Start, Code[0], N);
      Pos_ := 0;
      while Kept and (Pos_ < N) do
      begin
        K := DisasmInstr64(@Code[Pos_], N - Pos_ + 15, Start + Pos_, S);
        if K <= 0 then Break;
        Inc(Pos_, K);
        Mn := Copy(S, 1, System.Pos(' ', S + ' ') - 1);
        if (Mn = 'call') or (Mn = 'syscall') then
        begin
          Kept := False;
          Break;
        end;
        if (Mn = 'push') or (Mn = 'cmp') or (Mn = 'test') then Continue;
        Dest := Trim(Copy(S, Length(Mn) + 2, MaxInt));
        R := System.Pos(',', Dest);
        if R > 0 then Dest := Copy(Dest, 1, R - 1);
        if RegisterOfName(Dest) = ArgReg[P.Slot] then Kept := False;
      end;
    end;
  end;
  if not Kept then
    Err(Format('"%s" is a parameter the routine does not use: the compiler kept no copy of it, and its register ' +
      'holds other values here', [P.Name]));
  Result.Kind := evReg;
  Result.Info := FFrameInfo;
  Result.Base := FFrameBase;
  Result.TypeIdx := P.TypeIdx;
  Result.Reg := ArgCV[P.Slot];
  Result := AutoDeref(Result);
end;

function TDbgEvaluator.HiddenResultOf(Info: TTD32Info; RetType: Cardinal): Boolean;
var
  RT: TTDTypeInfo;
begin
  Result := GetT(Info, RetType, RT) and ((RT.Kind in [tkAnsiString, tkWideString, tkUnicodeString, tkVariant,
    tkInterface, tkDynArray, tkShortString, tkMethod]) or ((RT.Kind in [tkRecord, tkArray, tkSet]) and
    not (RT.Size in [1, 2, 4]) and not ((FPtr = 8) and (RT.Size = 8))));
end;

function TDbgEvaluator.LookupWith(const Name: string; Heuristic: Boolean; out V: TEvValue): Boolean;
var
  I, J, N: Integer;
  Order: array[0..31] of Integer;
  T: Integer;
  RVA: Cardinal;
  W: TEvValue;
  WName: string;
  TI: TTDTypeInfo;
  Swap: Boolean;
begin
  Result := False;
  InitValue(V);
  if (FFrameInfo = nil) or (FFrameProc < 0) then Exit;
  RVA := Cardinal(FHost.FrameEIP - FFrameBase);
  N := 0;
  for I := 0 to High(FFrameSyms) do
    if (FFrameSyms[I].Kind = S_WITH32) and (N < 32) then
    begin
      if not Heuristic then
      begin
        if (RVA < FFrameSyms[I].ScopeStart) or (RVA >= FFrameSyms[I].ScopeStart + FFrameSyms[I].ScopeLen) then
          Continue;
      end
      else
      begin
        // When the with-expression needs a temporary pointer the compiler records only the
        // range of the code that sets the temporary up, not the body of the statement.
        // Fallback: any such scope whose set-up code lies before the current location.
        WName := FFrameInfo.NameStr(FFrameSyms[I].NameIdx);
        if (WName = '') or (WName[1] <> '$') then Continue;
        if RVA < FFrameSyms[I].ScopeStart + FFrameSyms[I].ScopeLen then Continue;
      end;
      Order[N] := I;
      Inc(N);
    end;
  // exact scopes: innermost (smallest range) first; fallback scopes: most recent first
  for I := 0 to N - 2 do
    for J := I + 1 to N - 1 do
    begin
      if Heuristic then
        Swap := FFrameSyms[Order[J]].ScopeStart > FFrameSyms[Order[I]].ScopeStart
      else
        Swap := FFrameSyms[Order[J]].ScopeLen < FFrameSyms[Order[I]].ScopeLen;
      if Swap then
      begin
        T := Order[I];
        Order[I] := Order[J];
        Order[J] := T;
      end;
    end;
  for I := 0 to N - 1 do
  begin
    WName := FFrameInfo.NameStr(FFrameSyms[Order[I]].NameIdx);
    try
      if not LookupLocal(WName, W) then
        if not LookupParents(WName, W) then
          if not LookupGlobal(WName, nil, 0, -1, W) then Continue;
      // a compiler temporary holds a pointer to the with-target
      if TypeOf(W, TI) and (TI.Kind = tkPointer) then
        W := MemValue(W.Info, W.Base, LoadPtr(W), FFrameSyms[Order[I]].TypeIdx);
      if FindMember(W, Name, V) then
      begin
        Result := True;
        Exit;
      end;
    except
      on EDbgEval do ;   // try the next scope
    end;
  end;
end;

function TDbgEvaluator.LookupSelf(const Name: string; out V: TEvValue): Boolean;
var
  SelfV: TEvValue;
begin
  Result := False;
  InitValue(V);
  if SameText(Name, 'Self') then Exit;
  try
    if not LookupLocal('Self', SelfV) then
      if not LookupParents('Self', SelfV) then Exit;
    Result := FindMember(SelfV, Name, V);
  except
    on EDbgEval do Result := False;
  end;
end;

function TDbgEvaluator.LookupParents(const Name: string; out V: TEvValue): Boolean;
var
  P: PTDProc;
  EBP, ParentEBP: TEvAddr;
  Syms: TTDSymbolArray;
  I, PI, Guard, Link, Idx: Integer;
  Found: Boolean;
begin
  Result := False;
  InitValue(V);
  if (FFrameInfo = nil) or (FFrameProc < 0) then Exit;
  P := FFrameInfo.Procs[FFrameProc];
  EBP := FHost.FrameEBP;
  Syms := FFrameSyms;
  Guard := 0;
  while (P <> nil) and (P^.ParentOfs <> 0) and (Guard < 16) do
  begin
    Inc(Guard);
    Found := False;
    Link := 0;
    for I := 0 to High(Syms) do
      if Syms[I].Kind = S_SLINK32 then
      begin
        Link := Syms[I].Offset;
        Found := True;
        Break;
      end;
    if not Found then Exit;
    if not RdPtr(EBP + Link, ParentEBP) then Exit;
    PI := FFrameInfo.ProcByRecOfs(P^.ParentOfs);
    if PI < 0 then Exit;
    FFrameInfo.GetProcSymbols(PI, Syms);
    Idx := -1;
    for I := 0 to High(Syms) do
      if (Syms[I].Kind = S_BPREL32) and FFrameInfo.NameEquals(Syms[I].NameIdx, Name) then
      begin
        Idx := I;
        Break;
      end;
    if Idx >= 0 then
    begin
      V := SymValue(FFrameInfo, FFrameBase, Syms[Idx], ParentEBP, 0, False);
      Result := True;
      Exit;
    end;
    P := FFrameInfo.Procs[PI];
    EBP := ParentEBP;
  end;
end;

function TDbgEvaluator.LookupGlobal(const Name: string; OnlyInfo: TTD32Info; OnlyBase: TEvAddr;
  OnlyModule: Integer; out V: TEvValue): Boolean;
var
  Sym: TTDSymbol;
  M, I: Integer;
  Info: TTD32Info;
  Base: TEvAddr;
begin
  Result := False;
  InitValue(V);
  if OnlyInfo <> nil then
  begin
    // unit qualified: only that module (loaded at OnlyBase)
    if OnlyInfo.FindGlobal(Name, OnlyModule, True, Sym, M) then
    begin
      V := SymValue(OnlyInfo, OnlyBase, Sym, 0, 0, False);
      Result := True;
    end;
    Exit;
  end;
  if (FFrameDataInfo <> nil) and FFrameDataInfo.FindGlobal(Name, FFrameDataModule, False, Sym, M) then
  begin
    V := SymValue(FFrameDataInfo, FFrameDataBase, Sym, 0, 0, False);
    Result := True;
    Exit;
  end;
  for I := 0 to FHost.InfoCount - 1 do
    if FHost.GetInfo(I, Info, Base) and (Info <> nil) and (Info <> FFrameDataInfo) and
      Info.FindGlobal(Name, -1, False, Sym, M) then
    begin
      V := SymValue(Info, Base, Sym, 0, 0, False);
      Result := True;
      Exit;
    end;
end;

function TDbgEvaluator.LookupType(const Name: string; out V: TEvValue): Boolean;
const
  { a 64-bit program's Char is a WideChar, its NativeInt 8 bytes }
  BuiltIn64: array[0..3] of record N: string; T: Cardinal end = (
    (N: 'Char'; T: T_WCHAR), (N: 'PChar'; T: T_PWCHAR), (N: 'NativeInt'; T: T_INT8), (N: 'NativeUInt'; T: T_UINT8));
  BuiltIn: array[0..33] of record N: string; T: Cardinal end = (
    (N: 'Integer'; T: T_INT4), (N: 'Longint'; T: T_INT4), (N: 'Cardinal'; T: T_UINT4),
    (N: 'LongWord'; T: T_UINT4), (N: 'DWORD'; T: T_UINT4), (N: 'Byte'; T: T_UCHAR),
    (N: 'Word'; T: T_UINT2), (N: 'Smallint'; T: T_INT2), (N: 'Shortint'; T: T_CHAR),
    (N: 'Int64'; T: T_INT8), (N: 'Char'; T: T_PASCHAR), (N: 'AnsiChar'; T: T_PASCHAR),
    (N: 'WideChar'; T: T_WCHAR), (N: 'Boolean'; T: T_BOOL08), (N: 'Single'; T: T_REAL32),
    (N: 'Double'; T: T_REAL64), (N: 'Real'; T: T_REAL64), (N: 'Extended'; T: T_REAL80),
    (N: 'Currency'; T: T_CURRENCY), (N: 'Pointer'; T: T_PVOID), (N: 'PChar'; T: T_PPASCHAR),
    (N: 'PAnsiChar'; T: T_PPASCHAR), (N: 'PWideChar'; T: T_PWCHAR), (N: 'Real48'; T: T_REAL48),
    (N: 'Comp'; T: T_INT8), (N: 'NativeInt'; T: T_INT4), (N: 'NativeUInt'; T: T_UINT4),
    { the pointers to the simple types (a near pointer to it: mode 4 above the type), named by a unit's symbols
      that a run-time library without them lacks }
    (N: 'PInteger'; T: $0400 or T_INT4), (N: 'PCardinal'; T: $0400 or T_UINT4), (N: 'PWord'; T: $0400 or T_UINT2),
    (N: 'PSmallInt'; T: $0400 or T_INT2), (N: 'PByte'; T: $0400 or T_UCHAR), (N: 'PInt64'; T: $0400 or T_INT8),
    (N: 'PDouble'; T: $0400 or T_REAL64));
var
  I: Integer;
  Idx: Cardinal;
  Info: TTD32Info;
  Base: TEvAddr;
begin
  Result := False;
  InitValue(V);
  if FPtr = 8 then
    for I := Low(BuiltIn64) to High(BuiltIn64) do
      if SameText(BuiltIn64[I].N, Name) then
      begin
        V.Kind := evType;
        V.Info := FFrameInfo;
        V.Base := FFrameBase;
        V.TypeIdx := BuiltIn64[I].T;
        Result := True;
        Exit;
      end;
  for I := Low(BuiltIn) to High(BuiltIn) do
    if SameText(BuiltIn[I].N, Name) then
    begin
      V.Kind := evType;
      V.Info := FFrameInfo;
      V.Base := FFrameBase;
      V.TypeIdx := BuiltIn[I].T;
      Result := True;
      Exit;
    end;
  if (FFrameInfo <> nil) and FFrameInfo.FindUDT(Name, FFrameModule, Idx) then
  begin
    V.Kind := evType;
    V.Info := FFrameInfo;
    V.Base := FFrameBase;
    V.TypeIdx := Idx;
    Result := True;
    Exit;
  end;
  for I := 0 to FHost.InfoCount - 1 do
    if FHost.GetInfo(I, Info, Base) and (Info <> nil) and (Info <> FFrameInfo) and Info.FindUDT(Name, -1, Idx) then
    begin
      V.Kind := evType;
      V.Info := Info;
      V.Base := Base;
      V.TypeIdx := Idx;
      Result := True;
      Exit;
    end;
  { a type of a unit whose symbols do not name its types (a run-time library without them): by the type table - a
    pointer type 'PRect' as the pointer to 'TRect' (or to 'Rect') the table has }
  if FFrameInfo = nil then Exit;
  Result := FFrameInfo.FindNamedType(Name, Idx) or
    ((Length(Name) > 1) and (UpCase(Name[1]) = 'P') and
    ((FFrameInfo.FindNamedType('T' + Copy(Name, 2, MaxInt), Idx) and FFrameInfo.FindPointerTo(Idx, False, Idx)) or
    (FFrameInfo.FindNamedType(Copy(Name, 2, MaxInt), Idx) and FFrameInfo.FindPointerTo(Idx, False, Idx))));
  if Result then
  begin
    V.Kind := evType;
    V.Info := FFrameInfo;
    V.Base := FFrameBase;
    V.TypeIdx := Idx;
  end;
end;

function TDbgEvaluator.LookupUnit(const Name: string; out V: TEvValue): Boolean;
var
  I, M: Integer;
  Info: TTD32Info;
  Base: TEvAddr;
begin
  Result := False;
  InitValue(V);
  for I := 0 to FHost.InfoCount - 1 do
    if FHost.GetInfo(I, Info, Base) and (Info <> nil) then
    begin
      M := Info.FindModule(Name);
      if M >= 0 then
      begin
        V.Kind := evUnit;
        V.Info := Info;
        V.Base := Base;
        V.ModIdx := M;
        Result := True;
        Exit;
      end;
    end;
end;

function TDbgEvaluator.LookupRegister(const Name: string; out V: TEvValue): Boolean;
const
  Names: array[0..23] of string = ('AL', 'CL', 'DL', 'BL', 'AH', 'CH', 'DH', 'BH', 'AX', 'CX', 'DX', 'BX',
    'SP', 'BP', 'SI', 'DI', 'EAX', 'ECX', 'EDX', 'EBX', 'ESP', 'EBP', 'ESI', 'EDI');
  { a 64-bit program's registers: CodeView's AMD64 numbers from CV_AMD64_RAX (328) on }
  Names64: array[0..15] of string = ('RAX', 'RBX', 'RCX', 'RDX', 'RSI', 'RDI', 'RBP', 'RSP', 'R8', 'R9', 'R10',
    'R11', 'R12', 'R13', 'R14', 'R15');
var
  I: Integer;
begin
  Result := False;
  InitValue(V);
  if FPtr = 8 then
  begin
    for I := 0 to High(Names64) do
      if SameText(Names64[I], Name) then
      begin
        V.Kind := evReg;
        V.Reg := CV_AMD64_RAX + I;
        V.TypeIdx := T_UINT8;
        Result := True;
        Exit;
      end;
    if SameText(Name, 'RIP') then
    begin
      V.Kind := evReg;
      V.Reg := 33;
      V.TypeIdx := T_UINT8;
      Result := True;
      Exit;
    end;
  end;
  for I := 0 to High(Names) do
    if SameText(Names[I], Name) then
    begin
      V.Kind := evReg;
      V.Reg := I + 1;
      if I < 8 then
        V.TypeIdx := T_UCHAR
      else if I < 16 then
        V.TypeIdx := T_UINT2
      else
        V.TypeIdx := T_UINT4;
      Result := True;
      Exit;
    end;
  if SameText(Name, 'EIP') then
  begin
    V.Kind := evReg;
    V.Reg := 33;
    V.TypeIdx := T_UINT4;
    Result := True;
  end
  else if SameText(Name, 'EFLAGS') then
  begin
    V.Kind := evReg;
    V.Reg := 34;
    V.TypeIdx := T_UINT4;
    Result := True;
  end;
end;

function TDbgEvaluator.ResolveIdent(const Name: string): TEvValue;
begin
  { an expression of an entry of ObjViews: "_" is its object }
  if FInView and (Name = '_') then
  begin
    Result := FViewObj;
    Exit;
  end;
  if not FFrameReady then InitFrame;
  if LookupWith(Name, False, Result) then Exit;
  if LookupLocal(Name, Result) then Exit;
  if LookupParents(Name, Result) then Exit;
  if LookupSelf(Name, Result) then Exit;
  if LookupGlobal(Name, nil, 0, -1, Result) then Exit;
  if LookupWith(Name, True, Result) then Exit;
  if LookupType(Name, Result) then Exit;
  if LookupUnit(Name, Result) then Exit;
  if LookupRegister(Name, Result) then Exit;
  if FAllowCalls and LookupRoutine(Name, Result) then Exit;
  Err(Format('Undeclared identifier: "%s"', [Name]));
end;

function TDbgEvaluator.DynamicClass(Info: TTD32Info; Obj: TEvAddr; out ClassIdx: Cardinal): Boolean;
var
  Nm: string;
begin
  Result := False;
  ClassIdx := 0;
  if Info = nil then Exit;
  Nm := ReadClassName(Obj);
  if Nm = '' then Exit;
  if (FDynInfo = Info) and (FDynName = Nm) then
  begin
    ClassIdx := FDynIdx;
    Result := ClassIdx <> 0;
    Exit;
  end;
  FDynInfo := Info;
  FDynName := Nm;
  FDynIdx := 0;
  if Info.FindClassType(Nm, ClassIdx) then
  begin
    FDynIdx := ClassIdx;
    Result := True;
  end;
end;

function TDbgEvaluator.SearchClass(Info: TTD32Info; Base: TEvAddr; ClassIdx: Cardinal; Addr: TEvAddr;
  const Name: string; out R: TEvValue; Depth: Integer): Boolean;
var
  CT, PT: TTDTypeInfo;
  Fields: TTDFieldArray;
  I: Integer;
  Attr: Word;
  Exp: string;
begin
  Result := False;
  InitValue(R);
  if (Info = nil) or (Depth > 32) then Exit;
  if Depth = 0 then FTopClass := ClassIdx;
  if not Info.GetType(ClassIdx, CT) or not Info.GetFields(CT.FieldList, Fields) then Exit;
  for I := 0 to High(Fields) do
    if (Fields[I].NameIdx <> 0) and Info.NameEquals(Fields[I].NameIdx, Name) then
      case Fields[I].Kind of
        fdMember:
          begin
            R := MemValue(Info, Base, Addr + (Fields[I].Offset), Fields[I].TypeIdx);
            Result := True;
            Exit;
          end;
        fdProperty:
          begin
            if not Info.GetType(Fields[I].TypeIdx, PT) then Err('Bad property information');
            if (PT.PropFlags and PROPF_GETMETHOD) <> 0 then
            begin
              if not FAllowCalls then
                Err(Format('Property "%s" is read through the method %s; evaluating it calls code ' +
                  'in the program (Evaluate/Modify does)', [Name, CleanProcName(Info.NameStr(PT.PropGet))]));
              { called now - an array property's getter when its index follows (ParsePostfix) }
              R := GetterCall(Info, Base, FTopClass, Addr, Info.NameStr(PT.PropGet), PT.ElemType, ClassIdx);
              if not R.HighKnown then R := CallValue(R, []);
              Result := True;
              Exit;
            end;
            R := MemValue(Info, Base, Addr + PT.PropGet, PT.ElemType);
            Result := True;
            Exit;
          end;
        fdMethod:
          begin
            if not FAllowCalls then
              Err(Format('"%s" is a method; calling it runs code in the program (Evaluate/Modify does)', [Name]));
            InitValue(R);
            R.Kind := evCall;
            R.Info := Info;
            R.Base := Base;
            R.I := Addr;
            R.Reg := 1;
            R.S := Name;
            if not Info.MethodEntry(Fields[I].TypeIdx, Attr, R.TypeIdx) then R.TypeIdx := 0;
            if Attr and (MA_CONSTRUCTOR or MA_DESTRUCTOR) <> 0 then
              Err(Format('"%s" is a constructor or destructor: it is not called by the evaluator', [Name]));

            CodeOf(Info, FTopClass, Name, R, Exp);
            Result := True;
            Exit;
          end;
      end;
  for I := 0 to High(Fields) do
    if Fields[I].Kind = fdBaseClass then
      if SearchClass(Info, Base, Fields[I].TypeIdx, Addr + (Fields[I].Offset), Name, R, Depth + 1) then
      begin
        Result := True;
        Exit;
      end;
end;

function TDbgEvaluator.FindMember(const V: TEvValue; const Name: string; out R: TEvValue): Boolean;
var
  T, E: TTDTypeInfo;
  P: TEvAddr;
  Dyn: Cardinal;
begin
  Result := False;
  InitValue(R);
  if V.Kind = evUnit then
  begin
    Result := LookupGlobal(Name, V.Info, V.Base, V.ModIdx, R);
    if not Result then
    begin
      // a type declared in that unit
      if V.Info.FindUDT(Name, V.ModIdx, Dyn) then
      begin
        R.Kind := evType;
        R.Info := V.Info;
        R.Base := V.Base;
        R.TypeIdx := Dyn;
        Result := True;
      end;
    end;
    Exit;
  end;
  if not (V.Kind in [evMem, evReg, evConst]) or not TypeOf(V, T) then Exit;
  case T.Kind of
    tkRecord, tkClass:
      if V.Kind = evMem then
        Result := SearchClass(V.Info, V.Base, V.TypeIdx, V.Addr, Name, R, 0);
    tkObject, tkInterface:
      begin
        P := LoadPtr(V);
        if P = 0 then Err(Format('Cannot access "%s": the object reference is nil', [Name]));
        if (T.Kind = tkObject) and DynamicClass(V.Info, P, Dyn) and (Dyn <> T.ElemType) and
          SearchClass(V.Info, V.Base, Dyn, P, Name, R, 0) then
          Result := True
        else
          Result := SearchClass(V.Info, V.Base, T.ElemType, P, Name, R, 0);
      end;
    tkPointer:
      if GetT(V.Info, T.ElemType, E) and (E.Kind in [tkRecord, tkClass, tkObject]) then
      begin
        P := LoadPtr(V);
        if P = 0 then Err(Format('Cannot access "%s": the pointer is nil', [Name]));
        Result := FindMember(MemValue(V.Info, V.Base, P, T.ElemType), Name, R);
      end;
  end;
end;

{ operations }

function TDbgEvaluator.Deref(const V: TEvValue): TEvValue;
var
  T, E: TTDTypeInfo;
  P: TEvAddr;
begin
  if not (V.Kind in [evMem, evReg, evConst]) or not TypeOf(V, T) then Err('Pointer value expected before "^"');
  case T.Kind of
    tkPointer:
      begin
        if not GetT(V.Info, T.ElemType, E) or (E.Kind = tkVoid) then
          Err('Cannot dereference an untyped pointer; use a typecast, e.g. PInteger(p)^');
        P := LoadPtr(V);
        if P = 0 then Err('Cannot dereference a nil pointer');
        Result := MemValue(V.Info, V.Base, P, T.ElemType);
      end;
    tkObject, tkInterface:
      begin
        P := LoadPtr(V);
        if P = 0 then Err('Cannot dereference a nil reference');
        Result := MemValue(V.Info, V.Base, P, T.ElemType);
      end;
    { a dynamic array as itself: the visualizers' "FList^[i]" reads a list whose items are a pointer to an array
      (Delphi 6's TList, TStringList) and one whose items are a dynamic array (RAD Studio's) alike }
    tkDynArray:
      Result := V;
  else
    Err('Pointer value expected before "^"');
  end;
end;

function TDbgEvaluator.IndexValue(const V: TEvValue; Index: Int64): TEvValue;
var
  T: TTDTypeInfo;
  ES: Integer;
  P: TEvAddr;
  Len: Int64;
  B: Byte;
  VA: TEvVarArray;
begin
  if not (V.Kind in [evMem, evReg, evConst]) or not TypeOf(V, T) then Err('Array or string expected before "["');
  case T.Kind of
    tkArray:
      begin
        if V.Kind <> evMem then Err('Array expected before "["');
        ES := SizeOfType(V.Info, T.ElemType);
        if (T.Count > 0) and (T.Size > 0) then ES := T.Size div T.Count;
        if ES <= 0 then Err('Unknown array element size');
        if (Index < T.Low) or (Index > T.High) then
          Err(Format('Index %d is out of bounds (%d..%d)', [Index, T.Low, T.High]));
        Result := MemValue(V.Info, V.Base, V.Addr + ((Index - T.Low) * ES), T.ElemType);
      end;
    tkDynArray:
      begin
        P := LoadPtr(V);
        if P = 0 then Err('The dynamic array is empty (nil)');
        Len := DynLen(P);
        if (Index < 0) or (Index >= Len) then
          Err(Format('Index %d is out of bounds (0..%d)', [Index, Integer(Len) - 1]));
        ES := SizeOfType(V.Info, T.ElemType);
        if ES <= 0 then Err('Unknown array element size');
        Result := MemValue(V.Info, V.Base, P + (Index * ES), T.ElemType);
      end;
    tkOpenArray:
      begin
        if T.Leaf = LF_POINTER then P := LoadPtr(V) else P := V.Addr;
        if P = 0 then Err('The open array is nil');
        if V.HighKnown and ((Index < 0) or (Index > V.HighValue)) then
          Err(Format('Index %d is out of bounds (0..%d)', [Index, V.HighValue]));
        ES := SizeOfType(V.Info, T.ElemType);
        if ES <= 0 then Err('Unknown array element size');
        Result := MemValue(V.Info, V.Base, P + (Index * ES), T.ElemType);
      end;
    tkAnsiString:
      begin
        P := LoadPtr(V);
        Len := 0;
        if P <> 0 then Len := LenAt(P);
        if (Index < 1) or (Index > Len) then
          Err(Format('String index %d is out of bounds (1..%d)', [Index, Len]));
        Result := MemValue(V.Info, V.Base, P + (Index - 1), T_PASCHAR);
      end;
    tkWideString:
      begin
        P := LoadPtr(V);
        Len := 0;
        if P <> 0 then Len := LenAt(P) div 2;
        if (Index < 1) or (Index > Len) then
          Err(Format('String index %d is out of bounds (1..%d)', [Index, Len]));
        Result := MemValue(V.Info, V.Base, P + ((Index - 1) * 2), T_WCHAR);
      end;
    tkUnicodeString:
      begin
        P := LoadPtr(V);
        Len := 0;
        if P <> 0 then Len := LenAt(P);
        if (Index < 1) or (Index > Len) then
          Err(Format('String index %d is out of bounds (1..%d)', [Index, Len]));
        Result := MemValue(V.Info, V.Base, P + ((Index - 1) * 2), T_WCHAR);
      end;
    tkVariant:
      begin
        if (V.Kind <> evMem) or not VariantArray(V.Addr, V.S, VA) then
          Err('Variant array expected before "["');
        Result := VariantElem(V, VA, Index);
      end;
    tkShortString:
      begin
        if V.Kind <> evMem then Err('String expected before "["');
        LoadRaw(V, B, 1);
        if (Index < 0) or (Index > B) then
          Err(Format('String index %d is out of bounds (0..%d)', [Index, B]));
        Result := MemValue(V.Info, V.Base, V.Addr + (Index), T_PASCHAR);
      end;
    tkPointer:
      begin
        ES := SizeOfType(V.Info, T.ElemType);
        if ES <= 0 then Err('Cannot index an untyped pointer');
        P := LoadPtr(V);
        if P = 0 then Err('Cannot index a nil pointer');
        Result := MemValue(V.Info, V.Base, P + (Index * ES), T.ElemType);
      end;
  else
    Err('Array or string expected before "["');
  end;
end;

function TDbgEvaluator.CastValue(const T, V: TEvValue): TEvValue;
var
  TT, VT: TTDTypeInfo;
  SrcOrd, DstOrd: Boolean;
  X: Int64;
begin
  if not GetT(T.Info, T.TypeIdx, TT) then Err('Unknown type in typecast');
  if not (V.Kind in [evMem, evReg, evConst]) then Err('Invalid typecast');
  DstOrd := TT.Kind in [tkInteger, tkBoolean, tkChar, tkWideChar, tkEnum, tkPointer, tkClassRef, tkObject,
    tkInterface, tkProcedure, tkDynArray];
  SrcOrd := IsOrdinalValue(V);
  if DstOrd and SrcOrd then
  begin
    // value cast between ordinal / pointer types
    X := LoadInt(V);
    case TT.Size of
      1: if TT.Signed then X := ShortInt(X and $FF) else X := X and $FF;
      2: if TT.Signed then X := SmallInt(X and $FFFF) else X := X and $FFFF;
      4: if TT.Signed and (TT.Kind = tkInteger) then X := Integer(X and $FFFFFFFF) else X := X and $FFFFFFFF;
    end;
    InitValue(Result);
    Result.Kind := evConst;
    Result.CK := ecInt;
    Result.I := X;
    Result.Info := T.Info;
    Result.Base := T.Base;
    Result.TypeIdx := T.TypeIdx;
    Exit;
  end;
  if (TT.Kind in [tkFloat, tkCurrency]) and (V.Kind = evConst) then
  begin
    Result := FloatConst(LoadFloat(V));
    Exit;
  end;
  if V.Kind = evMem then
  begin
    // reinterpret the storage
    if TypeOf(V, VT) and (VT.Size > 0) and (TT.Size > VT.Size) then
      Err('Invalid typecast: the target type is larger than the value');
    Result := MemValue(T.Info, T.Base, V.Addr, T.TypeIdx);
    Exit;
  end;
  Err('Invalid typecast');
end;

function TDbgEvaluator.AddressOf(const V: TEvValue): TEvValue;
begin
  if V.Kind <> evMem then Err('Variable expected after "@"');
  InitValue(Result);
  Result.Kind := evConst;
  Result.CK := ecPtr;
  Result.I := V.Addr;
end;

function TDbgEvaluator.InSet(const L, R: TEvValue): TEvValue;
var
  T: TTDTypeInfo;
  X: Int64;
  Bits: array[0..31] of Byte;
  Bit: Int64;
begin
  if (R.Kind <> evMem) or not TypeOf(R, T) or (T.Kind <> tkSet) then Err('Set expected after "in"');
  X := LoadInt(L);
  FillChar(Bits, SizeOf(Bits), 0);
  if (T.Size < 1) or (T.Size > 32) then Err('Unsupported set size');
  LoadRaw(R, Bits, T.Size);
  Bit := X - Int64(T.SetLowByte) * 8;
  if (Bit < 0) or (Bit >= T.Size * 8) then
    Result := BoolConst(False)
  else
    Result := BoolConst((Bits[Bit shr 3] and (1 shl (Bit and 7))) <> 0);
end;

function TDbgEvaluator.Compare(const Op: string; const L, R: TEvValue): TEvValue;
var
  C: Integer;
  A, B: Extended;
  X, Y: Int64;
  LS, RS: Boolean;
begin
  LS := IsStringValue(L);
  RS := IsStringValue(R);
  // a single character against a single character compares as ordinals
  if LS and RS and not (IsOrdinalValue(L) and IsOrdinalValue(R)) then
    C := CompareStr(LoadStr(L), LoadStr(R))
  else if IsFloatValue(L) or IsFloatValue(R) then
  begin
    A := LoadFloat(L);
    B := LoadFloat(R);
    if A < B then C := -1 else if A > B then C := 1 else C := 0;
  end
  else
  begin
    X := LoadInt(L);
    Y := LoadInt(R);
    if X < Y then C := -1 else if X > Y then C := 1 else C := 0;
  end;
  if Op = '=' then Result := BoolConst(C = 0)
  else if Op = '<>' then Result := BoolConst(C <> 0)
  else if Op = '<' then Result := BoolConst(C < 0)
  else if Op = '>' then Result := BoolConst(C > 0)
  else if Op = '<=' then Result := BoolConst(C <= 0)
  else Result := BoolConst(C >= 0);
end;

function TDbgEvaluator.BinaryOp(const Op: string; const L, R: TEvValue): TEvValue;

  function IsBool(const V: TEvValue): Boolean;
  var
    T: TTDTypeInfo;
  begin
    if V.Kind = evConst then
      Result := V.CK = ecBool
    else
      Result := TypeOf(V, T) and (T.Kind = tkBoolean);
  end;

var
  X, Y: Int64;
  A, B: Extended;
  C: Cardinal;
  W: Integer;
  Signed: Boolean;
begin
  if (Op = '+') and IsStringValue(L) and IsStringValue(R) then
  begin
    Result := StrConst(LoadStr(L) + LoadStr(R));
    Exit;
  end;
  if (Op = 'and') or (Op = 'or') or (Op = 'xor') then
  begin
    X := LoadInt(L);
    Y := LoadInt(R);
    if IsBool(L) and IsBool(R) then
    begin
      if Op = 'and' then Result := BoolConst((X <> 0) and (Y <> 0))
      else if Op = 'or' then Result := BoolConst((X <> 0) or (Y <> 0))
      else Result := BoolConst((X <> 0) xor (Y <> 0));
    end
    else if Op = 'and' then Result := IntConst(X and Y)
    else if Op = 'or' then Result := IntConst(X or Y)
    else Result := IntConst(X xor Y);
    Exit;
  end;
  if (Op = '/') or IsFloatValue(L) or IsFloatValue(R) then
  begin
    if (Op = 'div') or (Op = 'mod') or (Op = 'shl') or (Op = 'shr') then
      Err('Operator "' + Op + '" needs integer operands');
    A := LoadFloat(L);
    B := LoadFloat(R);
    if Op = '+' then Result := FloatConst(A + B)
    else if Op = '-' then Result := FloatConst(A - B)
    else if Op = '*' then Result := FloatConst(A * B)
    else
    begin
      if B = 0 then Err('Division by zero');
      Result := FloatConst(A / B);
    end;
    Exit;
  end;
  X := LoadInt(L);
  Y := LoadInt(R);
  if Op = '+' then Result := IntConst(X + Y)
  else if Op = '-' then Result := IntConst(X - Y)
  else if Op = '*' then Result := IntConst(X * Y)
  else if Op = 'div' then
  begin
    if Y = 0 then Err('Division by zero');
    Result := IntConst(X div Y);
  end
  else if Op = 'mod' then
  begin
    if Y = 0 then Err('Division by zero');
    Result := IntConst(X mod Y);
  end
  else if (Op = 'shl') or (Op = 'shr') then
  begin
    // in the left operand's type, as Delphi computes it: Int64 for 8 bytes, else 32 bits -
    // Cardinal for an unsigned 4-byte value, Integer for the rest (Byte, Word ... are promoted)
    W := OrdWidth(L, X, Signed);
    if W = 8 then
    begin
      if Op = 'shl' then X := X shl (Y and 63) else X := X shr (Y and 63);
      Result := IntConst(X);
    end
    else
    begin
      if W < 4 then Signed := True;
      if Op = 'shl' then C := Cardinal(X) shl (Y and 31) else C := Cardinal(X) shr (Y and 31);
      if Signed then Result := IntConst(Integer(C)) else Result := IntConst(C);
    end;
  end
  else
    Err('Unknown operator ' + Op);
end;

function TDbgEvaluator.CallIntrinsic(const Name: string; var Handled: Boolean): TEvValue;
var
  A: TEvValue;
  T: TTDTypeInfo;
  P: TEvAddr;
  Len: Int64;
  B: Byte;
  Which: Integer;
begin
  Handled := True;
  InitValue(Result);
  if SameText(Name, 'Length') then Which := 0
  else if SameText(Name, 'High') then Which := 1
  else if SameText(Name, 'Low') then Which := 2
  else if SameText(Name, 'Ord') then Which := 3
  else if SameText(Name, 'Chr') then Which := 4
  else if SameText(Name, 'SizeOf') then Which := 5
  else if SameText(Name, 'Assigned') then Which := 6
  else if SameText(Name, 'Abs') then Which := 7
  else if SameText(Name, 'Trunc') then Which := 8
  else if SameText(Name, 'Round') then Which := 9
  else if SameText(Name, 'Odd') then Which := 10
  else if SameText(Name, 'Addr') then Which := 11
  else
  begin
    Handled := False;
    Exit;
  end;
  // only an intrinsic when followed by '('
  if not IsSym('(') then
  begin
    Handled := False;
    Exit;
  end;
  NextTok;
  A := ParseExpr;
  Expect(')');
  case Which of
    0, 1, 2:
      begin
        if A.Kind = evType then
        begin
          if not GetT(A.Info, A.TypeIdx, T) then Err('Unknown type');
          case T.Kind of
            tkArray, tkEnum:
              if Which = 0 then Result := IntConst(T.High - T.Low + 1)
              else if Which = 1 then Result := IntConst(T.High)
              else Result := IntConst(T.Low);
            tkInteger, tkChar, tkBoolean:
              if T.Leaf = LF_SUBRANGE then
              begin
                if Which = 1 then Result := IntConst(T.High) else Result := IntConst(T.Low);
              end
              else
                Err('Low/High of this type is not supported');
          else
            Err('Array or ordinal type expected');
          end;
          Exit;
        end;
        if A.Kind = evConst then
        begin
          if A.CK in [ecStr, ecChar] then
          begin
            if Which = 0 then Result := IntConst(Length(LoadStr(A)))
            else Err('Variable expected');
            Exit;
          end;
          Err('Array or string expected');
        end;
        if not TypeOf(A, T) then Err('Unknown type');
        case T.Kind of
          tkArray:
            if Which = 0 then Result := IntConst(T.Count)
            else if Which = 1 then Result := IntConst(T.High)
            else Result := IntConst(T.Low);
          tkDynArray:
            begin
              P := LoadPtr(A);
              Len := DynLen(P);
              if Which = 0 then Result := IntConst(Len)
              else if Which = 1 then Result := IntConst(Len - 1)
              else Result := IntConst(0);
            end;
          tkOpenArray:
            begin
              if not A.HighKnown then Err('The size of the open array is not known');
              if Which = 0 then Result := IntConst(A.HighValue + 1)
              else if Which = 1 then Result := IntConst(A.HighValue)
              else Result := IntConst(0);
            end;
          tkAnsiString, tkWideString, tkUnicodeString:
            begin
              P := LoadPtr(A);
              Len := 0;
              if P <> 0 then Len := LenAt(P);
              if T.Kind = tkWideString then Len := Len div 2;
              if Which = 0 then Result := IntConst(Len)
              else if Which = 1 then Result := IntConst(Len)
              else Result := IntConst(1);
            end;
          tkShortString:
            begin
              LoadRaw(A, B, 1);
              if Which = 0 then Result := IntConst(B)
              else if Which = 1 then Result := IntConst(T.Size - 1)
              else Result := IntConst(0);
            end;
          tkPointer:
            if IsStringValue(A) and (Which = 0) then
              Result := IntConst(Length(LoadStr(A)))
            else
              Err('Array or string expected');
          tkInteger, tkChar, tkBoolean, tkEnum:
            if (T.Leaf = LF_SUBRANGE) or (T.Kind = tkEnum) then
            begin
              if Which = 0 then Err('Array or string expected');
              if Which = 1 then Result := IntConst(T.High) else Result := IntConst(T.Low);
            end
            else
              Err('Array or string expected');
        else
          Err('Array or string expected');
        end;
      end;
    3: Result := IntConst(LoadInt(A));
    4:
      begin
        InitValue(Result);
        Result.Kind := evConst;
        Result.CK := ecChar;
        Result.I := LoadInt(A) and $FF;
      end;
    5:
      begin
        if not GetT(A.Info, A.TypeIdx, T) or (T.Size < 0) then Err('Size is not known');
        Result := IntConst(T.Size);
      end;
    6: Result := BoolConst(LoadInt(A) <> 0);
    7:
      if IsFloatValue(A) then Result := FloatConst(Abs(LoadFloat(A))) else Result := IntConst(Abs(LoadInt(A)));
    8: Result := IntConst(Trunc(LoadFloat(A)));
    9: Result := IntConst(Round(LoadFloat(A)));
    10: Result := BoolConst(Odd(LoadInt(A)));
    11: Result := AddressOf(A);
  end;
end;

{ parser }

function TDbgEvaluator.ParseExpr: TEvValue;
var
  Op: string;
  R: TEvValue;
begin
  Result := ParseSimple;
  while True do
  begin
    if (FTok = ttSym) and ((FTokStr = '=') or (FTokStr = '<>') or (FTokStr = '<') or (FTokStr = '>') or
      (FTokStr = '<=') or (FTokStr = '>=')) then
    begin
      Op := FTokStr;
      NextTok;
      R := ParseSimple;
      Result := Compare(Op, Result, R);
    end
    else if IsKeyword('in') then
    begin
      NextTok;
      R := ParseSimple;
      Result := InSet(Result, R);
    end
    else
      Break;
  end;
end;

function TDbgEvaluator.ParseSimple: TEvValue;
var
  Op: string;
  R: TEvValue;
begin
  Result := ParseTerm;
  while True do
  begin
    if IsSym('+') or IsSym('-') then
      Op := FTokStr
    else if IsKeyword('or') or IsKeyword('xor') then
      Op := LowerCase(FTokStr)
    else
      Break;
    NextTok;
    R := ParseTerm;
    Result := BinaryOp(Op, Result, R);
  end;
end;

function TDbgEvaluator.ParseTerm: TEvValue;
var
  Op: string;
  R: TEvValue;
begin
  Result := ParseFactor;
  while True do
  begin
    if IsKeyword('as') then
    begin
      NextTok;
      Result := AsClass(Result, ParseFactor);
      Continue;
    end;
    if IsSym('*') or IsSym('/') then
      Op := FTokStr
    else if IsKeyword('div') or IsKeyword('mod') or IsKeyword('and') or IsKeyword('shl') or IsKeyword('shr') then
      Op := LowerCase(FTokStr)
    else
      Break;
    NextTok;
    R := ParseFactor;
    Result := BinaryOp(Op, Result, R);
  end;
end;

function TDbgEvaluator.ParseFactor: TEvValue;
var
  Name: string;
  Handled, Signed: Boolean;
  V: TEvValue;
  T: TTDTypeInfo;
  X: Int64;
  W: Integer;
begin
  InitValue(Result);
  case FTok of
    ttInt:
      begin
        Result := IntConst(FTokInt);
        NextTok;
      end;
    ttFloat:
      begin
        Result := FloatConst(FTokFloat);
        NextTok;
      end;
    ttStr:
      begin
        Result := StrConst(FTokStr);
        NextTok;
        Result := ParsePostfix(Result);
      end;
    ttSym:
      if FTokStr = '(' then
      begin
        NextTok;
        Result := ParseExpr;
        Expect(')');
        Result := ParsePostfix(Result);
      end
      else if FTokStr = '-' then
      begin
        NextTok;
        V := ParseFactor;
        if IsFloatValue(V) then Result := FloatConst(-LoadFloat(V)) else Result := IntConst(-LoadInt(V));
      end
      else if FTokStr = '+' then
      begin
        NextTok;
        Result := ParseFactor;
      end
      else if FTokStr = '@' then
      begin
        NextTok;
        V := ParseFactor;
        Result := AddressOf(V);
      end
      else
        Err('Unexpected "' + FTokStr + '"');
    ttIdent:
      begin
        Name := FTokStr;
        if SameText(Name, 'not') then
        begin
          NextTok;
          V := ParseFactor;
          if ((V.Kind = evConst) and (V.CK = ecBool)) or
            ((V.Kind <> evConst) and TypeOf(V, T) and (T.Kind = tkBoolean)) then
            Result := BoolConst(LoadInt(V) = 0)
          else
          begin
            // in the operand's own type: not Byte(5) = 250, not Cardinal(0) = 4294967295
            X := LoadInt(V);
            W := OrdWidth(V, X, Signed);
            if Signed or (W = 8) then
              Result := IntConst(not X)
            else
              Result := IntConst((not X) and ((Int64(1) shl (W * 8)) - 1));
          end;
          Exit;
        end;
        NextTok;
        if SameText(Name, 'nil') then
        begin
          InitValue(Result);
          Result.Kind := evConst;
          Result.CK := ecPtr;
          Result.I := 0;
          Exit;
        end;
        if SameText(Name, 'True') then
        begin
          Result := BoolConst(True);
          Exit;
        end;
        if SameText(Name, 'False') then
        begin
          Result := BoolConst(False);
          Exit;
        end;
        Handled := False;
        Result := CallIntrinsic(Name, Handled);
        if not Handled then Result := ResolveIdent(Name);
        Result := ParsePostfix(Result);
      end;
  else
    Err('Expression expected');
  end;
end;

{ ---------------------------------------------------------------- calls }

{ the parameters a mangled routine name gives beyond the object ('@TClass@GetX$qqrv': none):
  0, 1 (one or more: an array property's index), -1 unknown }
function MangledArity(const Name: string): Integer;
var
  P: Integer;
begin
  Result := -1;
  P := Pos('$qqr', Name);
  if P = 0 then Exit;
  if Copy(Name, P + 4, 1) = 'v' then Result := 0 else Result := 1;
end;

{ the call of a property's getter Getter (its mangled name in the debug information) for the
  object Obj of class ClassIdx; an array property's getter needs its index (HighValue: the
  arguments it needs at least) }
function TDbgEvaluator.GetterCall(Info: TTD32Info; Base: TEvAddr; ClassIdx: Cardinal; Obj: TEvAddr; const Getter: string;
  PropType, DeclClass: Cardinal): TEvValue;
var
  PT: TTDTypeInfo;
  Exp, Clean: string;
begin
  InitValue(Result);
  Result.Kind := evCall;
  Result.Info := Info;
  Result.Base := Base;
  Result.I := Obj;
  Result.Reg := 1;
  Result.S := CleanProcName(Getter);
  Result.ModIdx := Integer(PropType);
  Clean := CleanProcName(Getter);
  CodeOf(Info, ClassIdx, Getter, Result, Exp,
    IsVirtual(Info, DeclClass, Copy(Clean, LastDelimiter('.', Clean) + 1, MaxInt)));
  { an array property's getter takes its index: its type says so, else its export's or its own
    mangled name ('$qqri') }
  if (Result.TypeIdx <> 0) and GetT(Result.Info, Result.TypeIdx, PT) and (PT.Kind = tkProcedure) then
    Result.HighKnown := PT.ArgCount > 0
  else
    Result.HighKnown := (MangledArity(Exp) > 0) or (MangledArity(Getter) > 0);
  Result.HighValue := Ord(Result.HighKnown);
end;

{ The code of Routine for an object of class ClassIdx, into C: Addr, and - when the debug
  information has the routine - TypeIdx with Info and Base of its module. A virtual method (Virt)
  is looked for in the object's class and then its ancestors (the first one that has the code: an
  override before what it overrides), a static one of a 'TClass.Method' name in that class first;
  the debug information first, then the packages' exports (FindCode). }
function TDbgEvaluator.CodeOf(Info: TTD32Info; ClassIdx: Cardinal; const Routine: string; var C: TEvValue;
  out ExportName: string; Virt: Boolean): Boolean;

  function Find(const Cls, Method: string): Boolean;
  var
    I, P: Integer;
    MI: TTD32Info;
    MB: TEvAddr;
  begin
    for I := 0 to FHost.InfoCount - 1 do
      if FHost.GetInfo(I, MI, MB) and (MI <> nil) then
      begin
        P := MI.FindProcByName(Cls + '.' + Method);
        if P < 0 then Continue;
        C.Addr := MB + MI.Procs[P].Start;
        C.TypeIdx := MI.Procs[P].TypeIdx;
        C.Info := MI;
        C.Base := MB;
        Result := True;
        Exit;
      end;
    C.Addr := FHost.FindCode(Cls, Method, ExportName);
    Result := C.Addr <> 0;
  end;

var
  CT: TTDTypeInfo;
  Fields: TTDFieldArray;
  I, Depth, P: Integer;
  Found: Boolean;
  Clean, Cls, Method: string;
begin
  Result := True;
  ExportName := '';
  if (Routine <> '') and (Routine[1] = '@') then
  begin
    C.Addr := FHost.FindCode('', Routine, ExportName);
    if C.Addr <> 0 then Exit;
  end;
  { 'TClass.Method' (or 'Unit.TClass.Method'): that class, without its unit }
  Clean := CleanProcName(Routine);
  P := LastDelimiter('.', Clean);
  Method := Copy(Clean, P + 1, MaxInt);
  Cls := '';
  if P > 0 then
  begin
    Cls := Copy(Clean, 1, P - 1);
    Cls := Copy(Cls, LastDelimiter('.', Cls) + 1, MaxInt);
    if not Virt and Find(Cls, Method) then Exit;
  end;
  Depth := 0;
  while (Info <> nil) and (ClassIdx <> 0) and (Depth < 32) do
  begin
    Inc(Depth);
    if Find(Info.TypeName(ClassIdx), Method) then Exit;
    if not Info.GetType(ClassIdx, CT) or not Info.GetFields(CT.FieldList, Fields) then Break;
    Found := False;
    for I := 0 to High(Fields) do
      if Fields[I].Kind = fdBaseClass then
      begin
        ClassIdx := Fields[I].TypeIdx;
        Found := True;
        Break;
      end;
    if not Found then Break;
  end;
  if (Cls <> '') and Find(Cls, Method) then Exit;
  C.Addr := 0;
  Result := False;
end;

{ whether Method of class ClassIdx (or of an ancestor) is virtual: the method list's attribute
  (mprop: virtual, introducing virtual, pure virtual, pure introducing virtual) }
function TDbgEvaluator.IsVirtual(Info: TTD32Info; ClassIdx: Cardinal; const Method: string): Boolean;
var
  CT: TTDTypeInfo;
  Fields: TTDFieldArray;
  I, Depth: Integer;
  Attr: Word;
  MT, Base: Cardinal;
begin
  Result := False;
  Depth := 0;
  while (Info <> nil) and (ClassIdx <> 0) and (Depth < 32) do
  begin
    Inc(Depth);
    if not Info.GetType(ClassIdx, CT) or not Info.GetFields(CT.FieldList, Fields) then Exit;
    Base := 0;
    for I := 0 to High(Fields) do
      if (Fields[I].Kind = fdMethod) and Info.NameEquals(Fields[I].NameIdx, Method) then
      begin
        Result := Info.MethodEntry(Fields[I].TypeIdx, Attr, MT) and (((Attr shr 2) and 7) in [1, 4, 5, 6]);
        Exit;
      end
      else if Fields[I].Kind = fdBaseClass then
        Base := Fields[I].TypeIdx;
    ClassIdx := Base;
  end;
end;

{ a routine of the program by its name ('Proc', 'Unit.Proc', 'TClass.Method' for a class method) }
function TDbgEvaluator.LookupRoutine(const Name: string; out V: TEvValue): Boolean;
var
  I, P: Integer;
  Info: TTD32Info;
  Base: TEvAddr;
  Pr: PTDProc;
begin
  Result := False;
  InitValue(V);
  for I := 0 to FHost.InfoCount - 1 do
    if FHost.GetInfo(I, Info, Base) and (Info <> nil) then
    begin
      P := Info.FindProcByName(Name);
      if P < 0 then Continue;
      Pr := Info.Procs[P];
      V.Kind := evCall;
      V.Info := Info;
      V.Base := Base;
      V.Addr := Base + Pr.Start;
      V.TypeIdx := Pr.TypeIdx;
      V.S := Name;
      Result := True;
      Exit;
    end;
end;

{ memory of the thread for this evaluation's calls (results, literals), zeroed }
function TDbgEvaluator.ScratchAlloc(Size: Integer): TEvAddr;
const
  ScratchSize = $C00;
var
  Z: array of Byte;
begin
  if FScratch = 0 then FScratch := FHost.CallScratch;
  if FScratch = 0 then Err('Function calls are not possible here');
  Size := (Size + 7) and not 7;
  if FScratchUsed + Size > ScratchSize then Err('The expression calls too much');
  Result := FScratch + FScratchUsed;
  Inc(FScratchUsed, Size);
  SetLength(Z, Size);
  FillChar(Z[0], Size, 0);
  if not FHost.WriteMem(Result, Z[0], Size) then Err('Cannot write the memory of the call');
end;

{ C called with Args in Delphi's register convention: the object and the first parameters that
  fit in EAX, EDX, ECX, the others on the stack in their order; a string, a record that is not 1,
  2 or 4 bytes long and other managed results go to a variable passed as a hidden last
  parameter, ordinal results come in EAX (Int64: EDX:EAX), floating-point ones in ST(0). A 64-bit
  program's: RCX, RDX, R8, R9, then the stack, a parameter a slot of 8 bytes (an Int64 too, a
  record of 1, 2, 4 or 8 bytes by value), the result in RAX or XMM0. The result is a value in the
  memory of the call. }
function TDbgEvaluator.CallValue(const C: TEvValue; const Args: array of TEvValue): TEvValue;
var
  PT, AT, RT: TTDTypeInfo;
  ArgTypes: TCardinalArray;
  Regs, Stack: array of Int64;
  RetType: Cardinal;
  Slot, P: TEvAddr;
  EAX, EDX: Cardinal;
  ST0: Extended;
  I, Size: Integer;
  HiddenResult, Void: Boolean;
  Err0: string;
  X: Int64;
  Bits: Comp;
  S4: Single;
  D8: Double;
  E10: array[0..2] of Cardinal;
  XmmMask: Integer;

  procedure Push(Value: Int64);
  var
    N: Integer;
  begin
    N := Length(Stack);
    SetLength(Stack, N + 1);
    Stack[N] := Value;
  end;

  { the next parameter: in EAX, EDX, ECX (RCX, RDX, R8, R9 - XMM0 ... XMM3 by the same place when Float) while one
    is free, else on the stack }
  procedure Pass(Value: Int64; Float: Boolean = False);
  var
    N: Integer;
  begin
    if (Length(Regs) < 3) or ((FPtr = 8) and (Length(Regs) < 4)) then
    begin
      N := Length(Regs);
      SetLength(Regs, N + 1);
      Regs[N] := Value;
      if Float then XmmMask := XmmMask or (1 shl N);
    end
    else
      Push(Value);
  end;

  { a floating-point argument of the type AT: a 64-bit program's in an XMM register or a stack slot (a Single's 4
    bytes, any other's 8 - its Extended is a Double, its Currency an integer), a 32-bit program's on the stack in
    the parameters' order (a Single's 4 bytes, a Double's or Currency's 8, an Extended's 10 in 12) }
  procedure PassFloat(const V: TEvValue; const AT: TTDTypeInfo);
  var
    F: Extended;
  begin
    F := LoadFloat(V);
    if AT.Kind = tkCurrency then
    begin
      X := Round(F * 10000);
      if FPtr = 8 then Pass(X)
      else
      begin
        Push(Cardinal(X shr 32));
        Push(Cardinal(X and $FFFFFFFF));
      end;
    end
    else if AT.FloatKind = fkSingle then
    begin
      S4 := F;
      X := PCardinal(@S4)^;
      if FPtr = 8 then Pass(X, True) else Push(X);
    end
    else if (FPtr = 8) or (AT.FloatKind = fkDouble) then
    begin
      D8 := F;
      X := PInt64(@D8)^;
      if FPtr = 8 then Pass(X, True)
      else
      begin
        Push(Cardinal(X shr 32));
        Push(Cardinal(X and $FFFFFFFF));
      end;
    end
    else if AT.FloatKind = fkExtended then
    begin
      FillChar(E10, SizeOf(E10), 0);
      PExtended(@E10)^ := F;
      Push(E10[2]);
      Push(E10[1]);
      Push(E10[0]);
    end
    else
      Err('Real48 arguments are not supported in calls');
  end;

  { a string constant as Delphi keeps a literal: reference count -1, length, characters, #0. A 64-bit program's
    string (Wide: UnicodeString) has its code page and character size first, 16 bytes in all before them }
  function Literal(const Text: string; Wide: Boolean = False): TEvAddr;
  var
    Buf: array of Byte;
    W: WideString;
    L, Hdr, Bytes: Integer;
  begin
    if FPtr = 8 then Hdr := 16 else Hdr := 8;
    if Wide then
    begin
      W := ToWide(Text, CP_UTF8);
      L := Length(W);
      Bytes := 2 * L;
    end
    else
    begin
      L := Length(Text);
      Bytes := L;
    end;
    SetLength(Buf, Hdr + Bytes + 2);
    FillChar(Buf[0], Length(Buf), 0);
    if FPtr = 8 then
    begin
      if Wide then PWord(@Buf[0])^ := 1200 else PWord(@Buf[0])^ := CP_UTF8;
      if Wide then PWord(@Buf[2])^ := 2 else PWord(@Buf[2])^ := 1;
    end;
    PInteger(@Buf[Hdr - 8])^ := -1;
    PInteger(@Buf[Hdr - 4])^ := L;
    if Bytes > 0 then
      if Wide then Move(W[1], Buf[Hdr], Bytes) else Move(Text[1], Buf[Hdr], Bytes);
    Result := ScratchAlloc(Length(Buf));
    if not FHost.WriteMem(Result, Buf[0], Length(Buf)) then Err('Cannot write the memory of the call');
    Inc(Result, Hdr);
  end;

begin
  InitValue(Result);
  if C.Addr = 0 then
    Err(Format('The code of %s is not in the program (the linker left it out: it is never called), or in ' +
      'neither its debug information nor its exports', [C.S]));
  ArgTypes := nil;
  if (C.TypeIdx <> 0) and GetT(C.Info, C.TypeIdx, PT) and (PT.Kind = tkProcedure) then
  begin
    RetType := PT.RetType;
    if not C.Info.GetArgs(PT.ArgList, ArgTypes) then ArgTypes := nil;
  end
  else
    RetType := Cardinal(C.ModIdx);           // a getter: its property's type
  if C.HighKnown and (Length(Args) < C.HighValue) then
    Err(Format('%s reads an array property: give its index in [ ]', [C.S]));
  if C.TypeIdx <> 0 then
  begin
    if Length(Args) < Length(ArgTypes) then Err(Format('Not enough actual parameters for %s', [C.S]));
    if Length(Args) > Length(ArgTypes) then Err(Format('Too many actual parameters for %s', [C.S]));
  end;
  { the result: a string, a record that is not 1, 2 or 4 bytes long (a 64-bit program's 8 too) and other managed
    results to a variable passed as a hidden parameter - the last, a 64-bit program's the first after Self }
  Void := (RetType = 0) or (RetType = T_VOID);
  HiddenResult := False;
  Size := 4;
  if not Void then
  begin
    if not GetT(C.Info, RetType, RT) then Err('Unknown result type');
    Size := SizeOfType(C.Info, RetType);
    if Size < 4 then Size := 4;
    HiddenResult := HiddenResultOf(C.Info, RetType);
  end;
  if Size > 1024 then Err('The result is too large');
  Slot := ScratchAlloc(Size + 4);
  Regs := nil;
  Stack := nil;
  XmmMask := 0;
  if C.Reg = 1 then
  begin
    { Self: a class method's is the object's class }
    X := C.I;
    if (X <> 0) and IsClassMethod(C) and not RdPtr(C.I, X) then ErrMem(C.I);
    Pass(X);
  end;
  if HiddenResult and (FPtr = 8) then Pass(Slot);
  for I := 0 to High(Args) do
  begin
    if I > High(ArgTypes) then
    begin
      { a getter known by its mangled name only: an index as it is - a string, or a number }
      if IsStringValue(Args[I]) then
      begin
        if Args[I].Kind = evMem then Pass(LoadPtr(Args[I])) else Pass(Literal(LoadStr(Args[I])));
      end
      else
        Pass(LoadPtr(Args[I]));
      Continue;
    end;
    if not GetT(C.Info, ArgTypes[I], AT) then Err('Unknown parameter type');
    if (AT.Kind = tkPointer) and AT.IsRef then
    begin
      { var, out, const by reference: the address of the argument (a value of its own when it
        has none) }
      if Args[I].Kind = evMem then
        Pass(Args[I].Addr)
      else
      begin
        Size := SizeOfType(C.Info, AT.ElemType);
        if (Size <= 0) or (Size > 8) then Err('The argument needs a variable');
        P := ScratchAlloc(Size);
        X := LoadInt(Args[I]);
        if not FHost.WriteMem(P, X, Size) then Err('Cannot write the memory of the call');
        Pass(P);
      end;
    end
    else if AT.Kind in [tkAnsiString, tkUnicodeString] then
    begin
      if Args[I].Kind = evMem then Pass(LoadPtr(Args[I]))
      else Pass(Literal(LoadStr(Args[I]), AT.Kind = tkUnicodeString));
    end
    else if (FPtr = 8) and (AT.Kind = tkRecord) and (AT.Size in [1, 2, 4, 8]) then
    begin
      if Args[I].Kind <> evMem then Err('The argument needs a variable');
      X := 0;
      LoadRaw(Args[I], X, AT.Size);
      Pass(X);
    end
    else if AT.Kind in [tkFloat, tkCurrency] then
      PassFloat(Args[I], AT)
    else if (AT.Kind in [tkRecord, tkArray, tkShortString, tkVariant, tkWideString]) then
    begin
      if Args[I].Kind <> evMem then Err('The argument needs a variable');
      Pass(Args[I].Addr);
    end
    else if (AT.Size = 8) and (FPtr = 4) then
    begin
      X := LoadInt(Args[I]);
      Push(Cardinal(X shr 32));
      Push(Cardinal(X and $FFFFFFFF));
    end
    else if AT.Size = 8 then
      Pass(LoadInt(Args[I]))
    else
      Pass(Cardinal(LoadInt(Args[I]) and $FFFFFFFF));
  end;
  if HiddenResult and (FPtr = 4) then Pass(Slot);
  if not FHost.CallCode(C.Addr, Regs, Stack, XmmMask, EAX, EDX, ST0, Err0) then
    Err(Format('%s: %s', [C.S, Err0]));
  if Void then
  begin
    Result.Kind := evNone;
    Exit;
  end;
  if not HiddenResult then
    if (FPtr = 8) and (RT.Kind = tkFloat) then
    begin
      { XMM0's low bytes, which the host gives as the integer of their bits: a Single's 4, a Double's 8 }
      Bits := ST0;
      FHost.WriteMem(Slot, Bits, RT.Size);
    end
    else if (FPtr = 8) and (RT.Kind = tkCurrency) then
    begin
      FHost.WriteMem(Slot, EAX, 4);                     // in RAX
      FHost.WriteMem(Slot + 4, EDX, 4);
    end
    else if RT.Kind in [tkFloat, tkCurrency] then
      case RT.Size of
        4:
          begin
            S4 := ST0;
            FHost.WriteMem(Slot, S4, 4);
          end;
        8:
          if RT.Kind = tkCurrency then
          begin
            X := Round(ST0);
            FHost.WriteMem(Slot, X, 8);
          end
          else
          begin
            D8 := ST0;
            FHost.WriteMem(Slot, D8, 8);
          end;
      else
        FHost.WriteMem(Slot, ST0, 10);
      end
    else
    begin
      FHost.WriteMem(Slot, EAX, 4);
      if RT.Size >= 8 then FHost.WriteMem(Slot + 4, EDX, 4);
    end;
  Result := MemValue(C.Info, C.Base, Slot, RetType);
end;

function TDbgEvaluator.IsClassMethod(const C: TEvValue): Boolean;
var
  P, I: Integer;
  RVA: Cardinal;
  Syms: TTDSymbolArray;
  T: TTDTypeInfo;
  Info: TTD32Info;
  Base: TEvAddr;
begin
  Result := False;
  { the debug information of the module the code lies in (a package's export: not the object's module) }
  if (C.Addr = 0) or not FHost.InfoByAddr(C.Addr, Info, Base) or (Info = nil) then Exit;
  RVA := Cardinal(C.Addr - Base);
  P := Info.ProcByAddr(RVA);
  if (P < 0) or (Info.Procs[P]^.Start <> RVA) or not Info.GetProcSymbols(P, Syms) then Exit;
  for I := 0 to High(Syms) do
    if Info.NameEquals(Syms[I].NameIdx, 'Self') then
    begin
      Result := GetT(Info, Syms[I].TypeIdx, T) and (T.Kind = tkClassRef);
      Exit;
    end;
end;

function TDbgEvaluator.ParsePostfix(const AV: TEvValue): TEvValue;
var
  V, Idx, R: TEvValue;
  Name: string;
  Args: array of TEvValue;
  N: Integer;
begin
  V := AV;
  while True do
  begin
    if V.Kind = evCall then
    begin
      { a routine or method: called, with its arguments when it has some }
      Args := nil;
      if IsSym('(') or (V.HighKnown and IsSym('[')) then
      begin
        if IsSym('(') then Name := ')' else Name := ']';
        NextTok;
        if not IsSym(Name) then
          repeat
            N := Length(Args);
            SetLength(Args, N + 1);
            Args[N] := ParseExpr;
            if IsSym(',') then NextTok else Break;
          until False;
        Expect(Name);
      end;
      V := CallValue(V, Args);
    end
    else if IsSym('.') then
    begin
      NextTok;
      if FTok <> ttIdent then Err('Identifier expected after "."');
      Name := FTokStr;
      NextTok;
      if not FindMember(V, Name, R) then
      begin
        if V.Kind = evUnit then
          Err(Format('"%s" is not declared in unit %s', [Name, V.Info.Modules[V.ModIdx].Name]))
        else
          Err(Format('"%s" is not a member of %s', [Name, TypeNameOf(V)]));
      end;
      if R.Kind = evCall then V := R else V := AutoDeref(R);
    end
    else if IsSym('[') then
    begin
      NextTok;
      while True do
      begin
        Idx := ParseExpr;
        V := IndexValue(V, LoadInt(Idx));
        if IsSym(',') then
          NextTok
        else
          Break;
      end;
      Expect(']');
    end
    else if IsSym('^') then
    begin
      NextTok;
      V := Deref(V);
    end
    else if IsSym('(') and (V.Kind = evType) then
    begin
      NextTok;
      R := ParseExpr;
      Expect(')');
      V := CastValue(V, R);
    end
    else
      Break;
  end;
  Result := V;
end;

function TDbgEvaluator.EvalText(const Expr: string): TEvValue;
begin
  FText := Expr;
  FPos := 1;
  FScratch := 0;
  FScratchUsed := 0;
  if not FFrameReady then InitFrame;
  NextTok;
  if FTok = ttEOF then Err('Expression expected');
  Result := ParseExpr;
  if FTok <> ttEOF then Err('Unexpected text after the expression: ' + Copy(FText, FPos - Length(FTokStr), 20));
  if Result.Kind = evType then Err('Expression expected, but a type name was found');
  if Result.Kind = evUnit then Err('Expression expected, but a unit name was found');
  if Result.Kind = evNone then Err('Expression has no value');
end;

{ formatting }

function TDbgEvaluator.CharLit(C: Integer): string;
begin
  if (C >= 32) and (C <= 255) and (C <> 127) then
  begin
    if C = Ord('''') then
      Result := ''''''''''
    else
      Result := '''' + ProgramText(Chr(C)) + '''';
  end
  else
    Result := '#' + IntToStr(C);
end;

function TDbgEvaluator.QuoteStr(const S: string): string;
var
  I: Integer;
  InQuote: Boolean;
  C: Char;
begin
  if S = '' then
  begin
    Result := '''''';
    Exit;
  end;
  Result := '';
  InQuote := False;
  for I := 1 to Length(S) do
  begin
    C := S[I];
    if (C < ' ') or (C = #127) then
    begin
      if InQuote then
      begin
        Result := Result + '''';
        InQuote := False;
      end;
      Result := Result + '#' + IntToStr(Ord(C));
    end
    else
    begin
      if not InQuote then
      begin
        Result := Result + '''';
        InQuote := True;
      end;
      if C = '''' then Result := Result + '''''' else Result := Result + C;
    end;
  end;
  if InQuote then Result := Result + '''';
end;

{ '...' after a string of which only the start was read }
function TDbgEvaluator.QuoteTrunc(const S: string; Truncated: Boolean): string;
begin
  Result := QuoteStr(S);
  if Truncated then Result := Result + '...';
end;

function TDbgEvaluator.FloatText(X: Extended; Prec: Integer): string;
var
  I: Integer;
begin
  Result := FloatToStrF(X, ffGeneral, Prec, 0);
  if DecimalSeparator <> '.' then
    for I := 1 to Length(Result) do
      if Result[I] = DecimalSeparator then Result[I] := '.';
end;

{ --- visualizers --- }

{ Visualizer is on for the value being shown: a format specifier shows it without them }
function TDbgEvaluator.Shows(Visualizer: TDbgVisualizer): Boolean;
begin
  Result := (FFmt = #0) and (Visualizer in FVisualizers);
end;

{ the entry of IntViews that shows V (of type T), a 4-byte integer of a type known by its name - a TColor
  (Graphics' subrange), an HRESULT (System's "type Longint"), an HWND -, when its visualizer is on; -1: none }
function TDbgEvaluator.NamedInt(const V: TEvValue; const T: TTDTypeInfo): Integer;
var
  Name: string;
  I: Integer;
begin
  Result := -1;
  if (T.Kind <> tkInteger) or (T.Size <> 4) then Exit;
  Name := TypeNameOf(V);
  for I := Low(IntViews) to High(IntViews) do
    if SameText(Name, IntViews[I].Name) and Shows(IntViews[I].Vis) then
    begin
      Result := I;
      Exit;
    end;
end;

{ the bytes of the set V (of type T, 1 to 32 bytes) }
procedure TDbgEvaluator.LoadSetBits(const V: TEvValue; const T: TTDTypeInfo; var Bits: array of Byte);
begin
  FillChar(Bits[0], Length(Bits), 0);
  LoadRaw(V, Bits[0], T.Size);
end;

{ the value of Expr, an expression of an entry of ObjViews in which "_" is the object Obj - '_.FCount',
  'Length(_.FDataString)', a property read by its method where calls are allowed -, parsed by the
  evaluator's own parser; the expression being parsed, when there is one, goes on afterwards }
function TDbgEvaluator.ViewValue(const Obj: TEvValue; const Expr: string): TEvValue;
var
  SaveText, SaveStr: string;
  SavePos: Integer;
  SaveTok: TTokKind;
  SaveInt: Int64;
  SaveFloat: Extended;
  SaveInView: Boolean;
  SaveObj: TEvValue;
begin
  SaveText := FText;
  SavePos := FPos;
  SaveTok := FTok;
  SaveStr := FTokStr;
  SaveInt := FTokInt;
  SaveFloat := FTokFloat;
  SaveInView := FInView;
  SaveObj := FViewObj;
  try
    FInView := True;
    FViewObj := Obj;
    FText := Expr;
    FPos := 1;
    NextTok;
    Result := ParseExpr;
    if FTok <> ttEOF then Err('Cannot read ' + Expr);
  finally
    FText := SaveText;
    FPos := SavePos;
    FTok := SaveTok;
    FTokStr := SaveStr;
    FTokInt := SaveInt;
    FTokFloat := SaveFloat;
    FInView := SaveInView;
    FViewObj := SaveObj;
  end;
end;

{ Expr, an expression of an entry of ObjViews, as a user would write it: its "_" the object's expression
  ObjExpr ('TObject(_.FList^[0])' of 'OL': 'TObject(OL.FList^[0])') }
function TDbgEvaluator.ViewExprText(const Expr, ObjExpr: string): string;
const
  IdentChars = ['A'..'Z', 'a'..'z', '0'..'9', '_'];
var
  I: Integer;
  Quoted: Boolean;
begin
  Result := '';
  Quoted := False;
  for I := 1 to Length(Expr) do
  begin
    if Expr[I] = '''' then Quoted := not Quoted;
    if not Quoted and (Expr[I] = '_') and ((I = 1) or not (Expr[I - 1] in IdentChars)) and
      ((I = Length(Expr)) or not (Expr[I + 1] in IdentChars)) then
      Result := Result + ChildExpr(ObjExpr, '')
    else
      Result := Result + Expr[I];
  end;
end;

{ V as a value of the type TypeName (its typecast) }
function TDbgEvaluator.CastTo(const TypeName: string; const V: TEvValue): TEvValue;
var
  T: TEvValue;
begin
  if not LookupType(TypeName, T) then Err(Format('Undeclared identifier: "%s"', [TypeName]));
  Result := CastValue(T, V);
end;

{ '|TSTRINGLIST|TSTRINGS|TPERSISTENT|TOBJECT|': the names of the object's class and its ancestors, read
  once for every entry the object is compared with }
function TDbgEvaluator.ClassNames(Obj: TEvAddr): string;
var
  VMT, P: TEvAddr;
  Guard: Integer;
begin
  Result := '|';
  if (Obj < $10000) or not RdPtr(Obj, VMT) then Exit;
  Guard := 0;
  while (VMT >= $10000) and (Guard < 64) do
  begin
    Inc(Guard);
    Result := Result + UpperCase(ReadVMTClassName(VMT)) + '|';
    // vmtParent holds a pointer to a variable containing the parent class
    if not RdPtr(VMT + VmtOffset(VMT, True), P) or (P < $10000) or not RdPtr(P, VMT) then Exit;
  end;
end;

{ the entry of ObjViews from From on that shows the object V - the first whose visualizer is on, whose class
  V's object inherits from, whose Cond holds and whose Count, when it has one, can be read (Count: the number
  of items; -1 without) -; -1: none. Swatches: only the entries with a Swatch (the others' expressions are not
  read - they may call the program) }
function TDbgEvaluator.ObjView(const V: TEvValue; From: Integer; out Count: Integer; Swatches: Boolean): Integer;
var
  T: TTDTypeInfo;
  P: TEvAddr;
  N: Int64;
  Names: string;
  I: Integer;
begin
  Result := -1;
  Count := -1;
  if not TypeOf(V, T) or (T.Kind <> tkObject) then Exit;
  try
    P := LoadPtr(V);
    if P = 0 then Exit;
  except
    on EDbgEval do Exit;
  end;
  Names := '';
  for I := From to High(ObjViews) do
    if Shows(ObjViews[I].Vis) and (FAllowCalls or not ObjViews[I].Calls) and
      (not Swatches or (ObjViews[I].Swatch <> '')) then
    begin
      if Names = '' then Names := ClassNames(P);
      if not NamesHaveClass(Names, ObjViews[I].Cls) then Continue;
      try
        if (ObjViews[I].Cond <> '') and (LoadInt(ViewValue(V, ObjViews[I].Cond)) = 0) then Continue;
        if ObjViews[I].Count <> '' then
        begin
          N := LoadInt(ViewValue(V, ObjViews[I].Count));
          if (N < 0) or (N >= $8000000) then Continue;
          Count := N;
        end;
        Result := I;
        Exit;
      except
        on EDbgEval do ;
      end;
    end;
end;

{ item Index of the object V that ObjViews' entry View shows as a list }
function TDbgEvaluator.ObjListItem(const V: TEvValue; View, Index: Integer): TEvValue;
begin
  Result := ViewValue(V, Format(ObjViews[View].Item, [Index]));
end;

{ the text of the object V by the template of ObjViews' entry View (Count: its number of items); False when a
  part of it cannot be read or a string part (s:) is empty }
function TDbgEvaluator.RenderView(const V: TEvValue; View, Count, Depth: Integer; out S: string): Boolean;
begin
  try
    S := TrimRight(RenderTemplate(V, ObjViews[View].Text, View, Count, Depth));
    Result := True;
  except
    // any exception: garbage of an object not made yet can make the RTL fail - Delphi 6's text then
    Result := False;
  end;
end;

{ the text of the template T for the object V (RenderView); raises EDbgEval when a part cannot be read or a
  string part (s:) is empty }
function TDbgEvaluator.RenderTemplate(const V: TEvValue; const T: string; View, Count, Depth: Integer): string;
var
  Part, Expr, Alt, Path: string;
  I, J, K, Level: Integer;
  L: TEvList;
  Size, Position: Int64;
begin
  Result := '';
  I := 1;
  while I <= Length(T) do
  begin
    if T[I] <> '{' then
    begin
      Result := Result + T[I];
      Inc(I);
      Continue;
    end;
    { the part up to its brace: a "t:" part holds a template, its braces included }
    J := I + 1;
    Level := 1;
    while J <= Length(T) do
    begin
      if T[J] = '{' then Inc(Level)
      else if T[J] = '}' then
      begin
        Dec(Level);
        if Level = 0 then Break;
      end;
      Inc(J);
    end;
    Part := Copy(T, I + 1, J - I - 1);
    I := J + 1;
    Expr := Copy(Part, 3, MaxInt);
    Alt := '';
    K := Pos('|', Expr);
    if K > 0 then
    begin
      Alt := Copy(Expr, K + 1, MaxInt);
      Expr := Copy(Expr, 1, K - 1);
    end;
    if Part = '@' then
      Result := Result + ReadClassName(LoadPtr(V))
    else if Part = 'n' then
      Result := Result + IntToStr(Count)
    else if Part = 'items' then
    begin
      { the items may be lists again, a list may hold itself: as deep as records and arrays }
      if (Count > 0) and (Depth > MAX_FORMAT_DEPTH) then
        Result := Result + '(...)'
      else if Count > 0 then
      begin
        L.View := View;
        L.Obj := V;
        Result := Result + ListText(L, Count, Depth);
      end;
    end
    else if (Length(Part) > 2) and (Part[2] = ':') and (Part[1] in ['s', 'r', 't', 'w', 'h', 'b']) then
      case Part[1] of
        's', 'r':
          begin
            Path := LoadStr(ViewValue(V, Expr));
            if (Path = '') and (Part[1] = 's') then Err('Empty');
            Result := Result + Path;
          end;
        't': if LoadInt(ViewValue(V, Expr)) <> 0 then Result := Result + RenderTemplate(V, Alt, View, Count, Depth);
        'w':
          begin
            Part := WindowTextOf(LoadPtr(ViewValue(V, Expr)));
            if Part <> '' then Result := Result + ' ' + QuoteStr(Part);
          end;
        'h':
          begin
            if not FHost.HandleFile(LoadPtr(ViewValue(V, Expr)), Path, Size, Position) then Err('No file');
            Result := Result + Format('%s, Size %d, Position %d', [QuoteStr(Path), Size, Position]);
          end;
        'b': Result := Result + BitsText(LoadPtr(ViewValue(V, Expr)), LoadInt(ViewValue(V, Alt)));
      end
    else
      Result := Result + FormatValue(ViewValue(V, Part), Depth + 1);
  end;
end;

{ the visualizers' text of the object V (ObjViews): the first entry that shows it and whose template can be
  read; False: Delphi 6's text }
function TDbgEvaluator.ObjectText(const V: TEvValue; Depth: Integer; out S: string): Boolean;
var
  View, Count: Integer;
begin
  Result := False;
  View := ObjView(V, 0, Count);
  while (View >= 0) and not Result do
  begin
    Result := RenderView(V, View, Count, Depth, S);
    if not Result then View := ObjView(V, View + 1, Count);
  end;
end;

{ the rows of the items of the object V (the value of Expr) that an entry of ObjViews shows as a list,
  before its fields: an item's expression is the entry's Item for that object; an object Beside it (a
  string list's) follows its value }
procedure TDbgEvaluator.ObjectRows(const V: TEvValue; const Expr: string; Rows: TVarRows);
var
  View, N, I: Integer;
  B: TEvValue;
  R: TDbgVar;
begin
  View := ObjView(V, 0, N);
  if (View < 0) or (ObjViews[View].Item = '') then Exit;
  if N > MAX_CHILDREN then N := MAX_CHILDREN;
  for I := 0 to N - 1 do
  begin
    { an item that cannot be read gets its message; the others and the fields are still listed }
    InitDbgVar(R, ViewExprText(Format(ObjViews[View].Item, [I]), Expr));
    R.Name := Format('[%d]', [I]);
    try
      R := MakeVar(R.Name, R.Expr, ObjListItem(V, View, I));
      if ObjViews[View].Beside <> '' then
      begin
        B := ViewValue(V, Format(ObjViews[View].Beside, [I]));
        if LoadPtr(B) <> 0 then R.Value := R.Value + ' -> ' + FormatValue(B, 1);
      end;
    except
      on E: EDbgEval do if R.Value = '' then R.Value := '<' + E.Message + '>';
    end;
    Rows.Vars[Rows.Add(R.Name)] := R;
  end;
end;

{ the TBits visualizer's text of the Count bits at P: the numbers of the set ones, '[1, 3, 8]' - the first
  MAX_ARRAY_DISPLAY of them }
function TDbgEvaluator.BitsText(P: TEvAddr; Count: Integer): string;
var
  Buf: array of Byte;
  I, N, Shown: Integer;
begin
  if Count > 65536 then Count := 65536;
  N := (Count + 7) div 8;
  SetLength(Buf, N + 1);
  if N > 0 then ReadOrErr(P, Buf[0], N);
  Result := '[';
  Shown := 0;
  for I := 0 to Count - 1 do
    if Buf[I shr 3] and (1 shl (I and 7)) <> 0 then
    begin
      if Shown = MAX_ARRAY_DISPLAY then
      begin
        Result := Result + ', ...';
        Break;
      end;
      if Shown > 0 then Result := Result + ', ';
      Result := Result + IntToStr(I);
      Inc(Shown);
    end;
  Result := Result + ']';
end;

{ the byte array visualizer's text of Count bytes at Addr: the first MAX_ARRAY_DISPLAY in hexadecimal, then
  as text between bars, a byte that is no printable ASCII character as '.' - '48 65 6C 6C 6F 00 |Hello.|' }
function TDbgEvaluator.BytesText(Addr: TEvAddr; Count: Integer): string;
var
  Buf: array[0..MAX_ARRAY_DISPLAY - 1] of Byte;
  I, N: Integer;
  Text: string;
begin
  N := Count;
  if N > MAX_ARRAY_DISPLAY then N := MAX_ARRAY_DISPLAY;
  ReadOrErr(Addr, Buf, N);
  Result := '';
  Text := '';
  for I := 0 to N - 1 do
  begin
    if I > 0 then Result := Result + ' ';
    Result := Result + IntToHex(Buf[I], 2);
    if (Buf[I] >= 32) and (Buf[I] < 127) then Text := Text + Chr(Buf[I]) else Text := Text + '.';
  end;
  Result := Result + ' |' + Text + '|';
  if Count > N then Result := Result + Format(' ... (%d bytes)', [Count]);
end;

{ the type TypeIdx is Byte - by its name, not any subrange of one unsigned byte (an array of 10..20 is no
  array of bytes): the elements the byte array visualizer shows }
function TDbgEvaluator.IsByteType(Info: TTD32Info; TypeIdx: Cardinal): Boolean;
var
  T: TTDTypeInfo;
begin
  Result := GetT(Info, TypeIdx, T) and (T.Kind = tkInteger) and (T.Size = 1) and not T.Signed and
    ((TypeIdx = T_UCHAR) or ((Info <> nil) and SameText(Info.TypeName(TypeIdx), 'Byte')));
end;

{ the variant at Addr is a variant array (not by reference) - of its SAFEARRAY, the header (cDims and
  fFeatures, cbElements, cLocks, pvData) and per dimension, the last first, cElements and lLbound -; Slice the
  indices of the slice of it a value stands for ("1,"; '': the whole); A what it holds }
function TDbgEvaluator.VariantArray(Addr: TEvAddr; const Slice: string; out A: TEvVarArray): Boolean;
var
  VD: array[0..15] of Byte;
  H: array[0..5] of Cardinal;
  Bounds: array[0..63] of Cardinal;
  SA: TEvAddr;
  D, P, N, BoundsAt: Integer;
  S: string;
begin
  Result := False;
  A.Dims := 0;
  A.Fixed := nil;
  if not FHost.ReadMem(Addr, VD, 16) then Exit;
  A.VT := PWord(@VD[0])^;
  if (A.VT and $2000 = 0) or (A.VT and $4000 <> 0) then Exit;
  A.VT := A.VT and $0FFF;
  SA := 0;
  Move(VD[8], SA, FPtr);
  if (SA = 0) or not FHost.ReadMem(SA, H, SizeOf(H)) then Exit;
  A.Dims := H[0] and $FFFF;
  A.ElemSize := H[1];
  { pvData after cLocks: 4 bytes at 12, a 64-bit program's 8 at 16 (the bounds after it) }
  if FPtr = 8 then
  begin
    A.Data := Int64(H[4]) or (Int64(H[5]) shl 32);
    BoundsAt := 24;
  end
  else
  begin
    A.Data := H[3];
    BoundsAt := 16;
  end;
  if (A.Dims < 1) or (A.Dims > 32) or (A.ElemSize <= 0) or (A.Data = 0) or
    not FHost.ReadMem(SA + BoundsAt, Bounds, A.Dims * 8) then Exit;
  for D := 0 to A.Dims - 1 do
  begin
    A.Count[D] := Bounds[(A.Dims - 1 - D) * 2];
    A.Low[D] := Integer(Bounds[(A.Dims - 1 - D) * 2 + 1]);
    if A.Count[D] < 0 then Exit;
  end;
  S := Slice;
  P := Pos(',', S);
  while P > 0 do
  begin
    N := Length(A.Fixed);
    if N >= A.Dims - 1 then Exit;
    SetLength(A.Fixed, N + 1);
    A.Fixed[N] := StrToIntDef(Copy(S, 1, P - 1), 0);
    Delete(S, 1, P);
    P := Pos(',', S);
  end;
  Result := True;
end;

{ element Index of the variant array A of the Variant V along its next dimension: a slice while dimensions are
  left, else the element - of the type VariantElemType gives, a varOleStr's as a string, a varVariant's as a
  Variant -; the elements lie with the first index running fastest }
function TDbgEvaluator.VariantElem(const V: TEvValue; const A: TEvVarArray; Index: Int64): TEvValue;
var
  P, BStr: TEvAddr;
  Trunc: Boolean;
  D, Next: Integer;
  Offset, Stride: Int64;
begin
  Next := Length(A.Fixed);
  if (Index < A.Low[Next]) or (Index >= A.Low[Next] + A.Count[Next]) then
    Err(Format('Index %d is out of bounds (%d..%d)', [Index, A.Low[Next], A.Low[Next] + A.Count[Next] - 1]));
  if Next < A.Dims - 1 then
  begin
    Result := V;
    Result.S := V.S + IntToStr(Index) + ',';
    Exit;
  end;
  Offset := 0;
  Stride := 1;
  for D := 0 to A.Dims - 1 do
  begin
    if D < Next then Offset := Offset + (A.Fixed[D] - A.Low[D]) * Stride
    else Offset := Offset + (Index - A.Low[D]) * Stride;
    Stride := Stride * A.Count[D];
  end;
  P := A.Data + (Offset * A.ElemSize);
  case A.VT of
    $0008:                                      // varOleStr: the element is a BSTR
      begin
        if not RdPtr(P, BStr) then ErrMem(P);
        Result := StrConst(ReadWideStr(BStr, Trunc));
      end;
    $000C: Result := MemValue(V.Info, V.Base, P, V.TypeIdx);   // varVariant: a Variant
  else
    if VariantElemType(A.VT) = 0 then Err('The elements of this variant array cannot be read');
    Result := MemValue(V.Info, V.Base, P, VariantElemType(A.VT));
  end;
end;

{ the type of the debug information of the elements of a variant array of the type VT; 0: none of its own
  (varOleStr, varVariant: IndexValue reads them) }
function TDbgEvaluator.VariantElemType(VT: Word): Cardinal;
begin
  case VT of
    $0002: Result := T_INT2;          // varSmallint
    $0003: Result := T_INT4;          // varInteger
    $0004: Result := T_REAL32;        // varSingle
    $0005, $0007: Result := T_REAL64; // varDouble, varDate
    $0006: Result := T_CURRENCY;      // varCurrency
    $000A: Result := T_UINT4;         // varError
    $000B: Result := T_BOOL16;        // varBoolean (WordBool)
    $0010: Result := T_CHAR;          // varShortInt
    $0011: Result := T_UCHAR;         // varByte
    $0012: Result := T_UINT2;         // varWord
    $0013: Result := T_UINT4;         // varLongWord
    $0014: Result := T_INT8;          // varInt64
    $0009, $000D: Result := T_PVOID;  // varDispatch, varUnknown
  else
    Result := 0;
  end;
end;

{ the record view of RecViews for a type named Name of Size bytes: the name the same, or beginning with an
  entry's name before its '*' (TWM...); the size the entry's, or any from 12 bytes on for an entry of size 0 }
function RecViewMatches(I: Integer; const Name: string; Size: Integer): Boolean;
var
  Pattern: string;
begin
  Pattern := RecViews[I].Name;
  if Pattern[Length(Pattern)] = '*' then
    Result := SameText(Copy(Name, 1, Length(Pattern) - 1), Copy(Pattern, 1, Length(Pattern) - 1))
  else
    Result := SameText(Name, Pattern);
  if RecViews[I].Size = 0 then Result := Result and (Size >= 12)
  else Result := Result and (Size = RecViews[I].Size);
end;

{ the visualizers' text of the record V of type T (RecViews): a TRect's corners and size, a TPoint, a
  TSize, a TGUID, a TFileTime's or a TSystemTime's date and time, a window message; False: Delphi 6's text }
function TDbgEvaluator.RecordText(const V: TEvValue; const T: TTDTypeInfo; out S: string): Boolean;
var
  Name: string;
  I: Integer;
  B: array[0..7] of Integer;
begin
  Result := False;
  Name := TypeNameOf(V);
  for I := Low(RecViews) to High(RecViews) do
    if RecViewMatches(I, Name, T.Size) then
    begin
      if not Shows(RecViews[I].Vis) then Exit;
      { an entry of any size shows what lies in the record's first 12 bytes }
      if RecViews[I].Size = 0 then LoadRaw(V, B, 12) else LoadRaw(V, B, T.Size);
      case RecViews[I].Kind of
        rvRect: S := Format('(%d, %d)-(%d, %d) %d x %d', [B[0], B[1], B[2], B[3], B[2] - B[0], B[3] - B[1]]);
        rvPoint: S := Format('(%d, %d)', [B[0], B[1]]);
        rvSize: S := Format('%d x %d', [B[0], B[1]]);
        rvGuid: S := DbgGuidText(PGUID(@B)^);
        rvFileTime: S := DbgFileTimeText(PFileTime(@B)^);
        rvSystemTime: S := DbgSystemTimeText(PSystemTime(@B)^);
        rvMessage: S := DbgMessageText(B[0], B[1], B[2]);
        rvMsg: S := DbgMessageText(B[1], B[2], B[3]) + Format(' to $%.8x', [B[0]]);
      end;
      Result := S <> '';
      Exit;
    end;
end;

{ the object behind the interface reference Intf, when a Delphi class implements the interface: the
  first method of the class's interface table is the compiler's stub "add dword ptr [esp+4], -Offset"
  (Offset: where the interface lies in the object) before it jumps to QueryInterface - a 64-bit program's
  "add rcx, -Offset"; 0: none }
function TDbgEvaluator.IntfObject(Intf: TEvAddr): TEvAddr;
var
  IMT, Code: TEvAddr;
  B: array[0..7] of Byte;
  Offset: Integer;
begin
  Result := 0;
  if (Intf < $10000) or not RdPtr(Intf, IMT) or not RdPtr(IMT, Code) or not FHost.ReadMem(Code, B, 8) then
    Exit;
  if FPtr = 8 then
  begin
    if (B[0] <> $48) or (B[2] <> $C1) then Exit;
    case B[1] of
      $83: Offset := ShortInt(B[3]);
      $81: Offset := PInteger(@B[3])^;
    else
      Exit;
    end;
  end
  else
  begin
    if (B[1] <> $44) or (B[2] <> $24) or (B[3] <> $04) then Exit;
    case B[0] of
      $83: Offset := ShortInt(B[4]);
      $81: Offset := PInteger(@B[4])^;
    else
      Exit;
    end;
  end;
  if ReadClassName(Intf + Offset) <> '' then Result := Intf + Offset;
end;

{ the object Obj as an event handler's text names it: a component by its name, another by its class and address }
function TDbgEvaluator.ObjectName(Obj: TEvAddr): string;
begin
  Result := '';
  if InheritsFromName(Obj, 'TComponent') then
  try
    Result := LoadStr(ViewValue(CastTo('TObject', IntConst(Obj)), '_.FName'));
  except
    on EDbgEval do Result := '';
  end;
  if Result = '' then Result := Format('%s($%.8x)', [ReadClassName(Obj), Obj]);
end;

{ "V as T": the object V refers to - an object, or the object behind an interface - as the class T, which
  it must inherit from }
function TDbgEvaluator.AsClass(const V, T: TEvValue): TEvValue;
var
  TT, VT: TTDTypeInfo;
  P, Obj: TEvAddr;
begin
  if (T.Kind <> evType) or not GetT(T.Info, T.TypeIdx, TT) or (TT.Kind <> tkObject) then
    Err('Class type expected after "as"');
  if not (V.Kind in [evMem, evReg, evConst]) or not TypeOf(V, VT) or not (VT.Kind in [tkObject, tkInterface]) then
    Err('Object or interface expected before "as"');
  P := LoadPtr(V);
  Obj := P;
  if (P <> 0) and (VT.Kind = tkInterface) then
  begin
    Obj := IntfObject(P);
    if Obj = 0 then Err('The object behind the interface cannot be found');
  end;
  if (Obj <> 0) and not InheritsFromName(Obj, TypeNameOf(T)) then Err('Invalid class typecast');
  Result := CastValue(T, IntConst(Obj));
end;

{ element Index of the list L }
function TDbgEvaluator.ListItem(const L: TEvList; Index: Integer): TEvValue;
begin
  if L.View >= 0 then
    Result := ObjListItem(L.Obj, L.View, Index)
  else
    Result := MemValue(L.Info, L.Base, L.Addr + (Index * L.ElemSize), L.ElemType);
end;

{ "(a, b, ...)": the first elements of the list L of Count, shown at Depth }
function TDbgEvaluator.ListText(const L: TEvList; Count, Depth: Integer): string;
var
  K, Shown: Integer;
begin
  Result := '(';
  Shown := Count;
  if Shown > MAX_ARRAY_DISPLAY then Shown := MAX_ARRAY_DISPLAY;
  for K := 0 to Shown - 1 do
  begin
    if K > 0 then Result := Result + ', ';
    // one element that cannot be shown (unreadable, a float that is no number) spoils no other
    try
      Result := Result + FormatValue(ListItem(L, K), Depth + 1);
    except
      Result := Result + '?';
    end;
  end;
  if Count > Shown then Result := Result + ', ...';
  Result := Result + ')';
end;

{ what the views show beside the text of V (R): a TColor's swatch, the colour of an object an entry of
  ObjViews with a Swatch shows (a TFont's), a real number's value }
procedure TDbgEvaluator.SetVisual(var R: TDbgVar; const V: TEvValue);
var
  T: TTDTypeInfo;
  View, N: Integer;
begin
  R.Swatch := False;
  R.IsFloat := False;
  if (FFmt <> #0) or not (V.Kind in [evMem, evReg, evConst]) or not TypeOf(V, T) then Exit;
  // garbage of an uninitialised variable may make the RTL fail: no swatch, no number then
  try
    if T.Kind = tkFloat then
    begin
      R.FloatValue := LoadFloat(V);
      R.IsFloat := True;
    end
    else if T.Kind = tkInteger then
    begin
      View := NamedInt(V, T);
      if (View >= 0) and (IntViews[View].Kind = ivColor) then
      begin
        R.SwatchColor := LoadInt(V);
        R.Swatch := True;
      end;
    end
    else if T.Kind = tkObject then
    begin
      View := ObjView(V, 0, N, True);
      if View >= 0 then
      begin
        R.SwatchColor := LoadInt(ViewValue(V, ObjViews[View].Swatch));
        R.Swatch := True;
      end;
    end;
  except
    R.IsFloat := False;
    R.Swatch := False;
  end;
end;

{ the Variant visualizer's text of a variant array or a slice of it: its element type, the indices the slice
  fixes and the bounds of the others - 'Variant array of varInteger [1, 0..2]' }
function TDbgEvaluator.VariantArrayText(const A: TEvVarArray): string;
var
  D: Integer;
begin
  Result := 'Variant array of ' + VariantTypeName(A.VT) + ' [';
  for D := 0 to A.Dims - 1 do
  begin
    if D > 0 then Result := Result + ', ';
    if D < Length(A.Fixed) then
      Result := Result + IntToStr(A.Fixed[D])
    else
      Result := Result + Format('%d..%d', [A.Low[D], A.Low[D] + A.Count[D] - 1]);
  end;
  Result := Result + ']';
end;

function TDbgEvaluator.FormatOrdinal(Info: TTD32Info; TypeIdx: Cardinal; Value: Int64): string;
var
  T: TTDTypeInfo;
  Nm: string;
begin
  if not GetT(Info, TypeIdx, T) then
  begin
    Result := IntToStr(Value);
    Exit;
  end;
  case T.Kind of
    tkBoolean:
      if Value = 0 then Result := 'False' else Result := 'True';
    tkChar: Result := CharLit(Value and $FF);
    tkWideChar:
      if (Value >= 32) and (Value < 127) then
        Result := CharLit(Value)
      else
        Result := '#' + IntToStr(Value);
    tkEnum:
      if (Info <> nil) and Info.EnumName(T, Value, Nm) then
        Result := Nm
      else
        Result := Format('%s(%d)', [Info.TypeName(TypeIdx), Value]);
  else
    Result := IntToStr(Value);
  end;
end;

function TDbgEvaluator.FormatSet(const V: TEvValue; const T: TTDTypeInfo): string;
var
  Bits: array[0..31] of Byte;
  I, N, RunStart: Integer;
  Base: Integer;

  function IsSet(Bit: Integer): Boolean;
  begin
    Result := SetBit(Bits, T.Size, Bit);
  end;

  procedure AddItem(const S: string);
  begin
    if Result <> '[' then Result := Result + ',';
    Result := Result + S;
  end;

var
  ET: TTDTypeInfo;
  UseRanges: Boolean;
begin
  Result := '[';
  if (T.Size < 1) or (T.Size > 32) then
  begin
    Result := '[?]';
    Exit;
  end;
  LoadSetBits(V, T, Bits);
  Base := T.SetLowByte * 8;
  N := T.Size * 8;
  UseRanges := not (GetT(V.Info, T.ElemType, ET) and (ET.Kind = tkEnum));
  I := 0;
  while I < N do
  begin
    if IsSet(I) then
    begin
      RunStart := I;
      while IsSet(I + 1) do Inc(I);
      if UseRanges and (I - RunStart >= 2) then
        AddItem(FormatOrdinal(V.Info, T.ElemType, Base + RunStart) + '..' +
          FormatOrdinal(V.Info, T.ElemType, Base + I))
      else
        for RunStart := RunStart to I do
          AddItem(FormatOrdinal(V.Info, T.ElemType, Base + RunStart));
    end;
    Inc(I);
  end;
  Result := Result + ']';
end;

function TDbgEvaluator.FormatVariant(Addr: TEvAddr): string;
var
  VD: array[0..15] of Byte;
  VT: Word;
  Trunc: Boolean;
  S: string;
  A: TEvVarArray;

  { the pointer the variant holds }
  function VPtr: TEvAddr;
  begin
    Result := 0;
    Move(VD[8], Result, FPtr);
  end;

begin
  if not FHost.ReadMem(Addr, VD, 16) then
  begin
    Result := '?';
    Exit;
  end;
  VT := PWord(@VD[0])^;
  if (VT and $2000) <> 0 then
  begin
    if Shows(dvVariant) and VariantArray(Addr, '', A) then
      Result := VariantArrayText(A)
    else if Shows(dvVariant) and (VT and $4000 = 0) then
      Result := 'Variant array of ' + VariantTypeName(VT and $0FFF)
    else
      Result := 'Variant array';
    Exit;
  end;
  if (VT and $4000) <> 0 then
  begin
    Result := Format('Variant by reference ($%.8x)', [VPtr]);
    Exit;
  end;
  case VT of
    $0000: Result := 'Unassigned';
    $0001: Result := 'Null';
    $0002: Result := IntToStr(PSmallInt(@VD[8])^);
    $0003: Result := IntToStr(PInteger(@VD[8])^);
    $0004: Result := FloatText(PSingle(@VD[8])^, 8);
    $0005: Result := FloatText(PDouble(@VD[8])^, 15);
    $0006: Result := FloatText(PInt64(@VD[8])^ / 10000, 18);
    $0007: Result := FloatText(PDouble(@VD[8])^, 15);
    $0008:
      begin
        S := ReadWideStr(VPtr, Trunc);
        Result := QuoteTrunc(S, Trunc);
      end;
    $000B: if PWord(@VD[8])^ <> 0 then Result := 'True' else Result := 'False';
    $0010: Result := IntToStr(PShortInt(@VD[8])^);
    $0011: Result := IntToStr(VD[8]);
    $0012: Result := IntToStr(PWord(@VD[8])^);
    $0013: Result := IntToStr(PCardinal(@VD[8])^);
    $0014: Result := IntToStr(PInt64(@VD[8])^);
    $0100:
      if ReadLStr(VPtr, MAX_STR_DISPLAY, S, Trunc) then
        Result := QuoteTrunc(S, Trunc)
      else
        Result := '?';
    $0102:                                     // varUString: a 64-bit program's string
      begin
        S := ReadUStr(VPtr, Trunc);
        Result := QuoteTrunc(S, Trunc);
      end;
    $0009: Result := Format('IDispatch($%.8x)', [VPtr]);
    $000D: Result := Format('IUnknown($%.8x)', [VPtr]);
  else
    if Shows(dvVariant) and (VT = $000A) then
      Result := Format('$%.8x', [PCardinal(@VD[8])^])
    else
    begin
      Result := Format('Variant(type $%.4x)', [VT]);
      Exit;
    end;
  end;
  { the Variant visualizer: a date as a date, then the type of every value but Unassigned and Null }
  if not Shows(dvVariant) or (VT <= $0001) then Exit;
  if (VT = $0007) and Shows(dvDateTime) then
  begin
    S := DbgDateTimeText(PDouble(@VD[8])^, 'TDateTime');
    if S <> '' then Result := S;
  end;
  Result := Result + ' (' + VariantTypeName(VT) + ')';
end;

function TDbgEvaluator.FormatValue(const V: TEvValue; Depth: Integer): string;
var
  T, E: TTDTypeInfo;
  X: Int64;
  P, Code, Data, Obj: TEvAddr;
  Len: Int64;
  S, Nm: string;
  Trunc: Boolean;
  I, N, ES: Integer;
  Fields: TTDFieldArray;
  C: Int64;
  Elem: TEvValue;
  MP: array[0..15] of Byte;
  VA: TEvVarArray;

  function Hex(Value: Int64; Size: Integer): string;
  begin
    if Size <= 0 then Size := 4;
    if Size >= 8 then
      Result := '$' + IntToHex(Value, 16)
    else
      Result := '$' + IntToHex(Value and ((Int64(1) shl (Size * 8)) - 1), Size * 2);
  end;

  function ElemList(BaseAddr: TEvAddr; Count, ElemSize: Integer; ElemType: Cardinal): string;
  var
    L: TEvList;
  begin
    { the byte array visualizer: hexadecimal and text }
    if Shows(dvBytes) and (Count > 0) and IsByteType(V.Info, ElemType) then
    begin
      Result := BytesText(BaseAddr, Count);
      Exit;
    end;
    L.View := -1;
    L.Info := V.Info;
    L.Base := V.Base;
    L.Addr := BaseAddr;
    L.ElemSize := ElemSize;
    L.ElemType := ElemType;
    Result := ListText(L, Count, Depth);
  end;

begin
  Result := '';
  if V.Kind = evConst then
  begin
    if V.TypeIdx = 0 then
    begin
      case V.CK of
        ecInt:
          if FFmt = 'x' then Result := '$' + IntToHex(V.I, 1) else Result := IntToStr(V.I);
        ecFloat: Result := FloatText(V.F, 18);
        ecStr: Result := QuoteStr(V.S);
        ecBool: if V.I <> 0 then Result := 'True' else Result := 'False';
        ecChar: Result := CharLit(V.I);
        ecPtr: if V.I = 0 then Result := 'nil' else Result := '$' + IntToHex(V.I, 8);
      end;
      Exit;
    end;
  end;
  if not (V.Kind in [evMem, evReg, evConst]) then Err('Expression has no value');
  if not TypeOf(V, T) then
  begin
    Result := '?';
    Exit;
  end;
  case T.Kind of
    tkInteger:
      begin
        X := LoadInt(V);
        if FFmt = 'x' then
          Result := Hex(X, T.Size)
        else if FFmt = 'c' then
          Result := CharLit(X and $FF)
        else
        begin
          N := NamedInt(V, T);
          if N >= 0 then
            case IntViews[N].Kind of
              ivColor: Result := DbgColorText(X);
              ivHResult: Result := DbgHResultText(X);
              ivWindow: Result := DbgWindowText(X);
              ivKey: Result := DbgKeyText(X);
            end
          else if (T.Size = 4) and not T.Signed then
            Result := IntToStr(X and $FFFFFFFF)
          else
            Result := IntToStr(X);
        end;
      end;
    tkBoolean, tkChar, tkWideChar, tkEnum:
      begin
        X := LoadInt(V);
        if (FFmt = 'x') or (FFmt = 'd') then
        begin
          if FFmt = 'x' then Result := Hex(X, T.Size) else Result := IntToStr(X);
        end
        else
          Result := FormatOrdinal(V.Info, V.TypeIdx, X);
      end;
    tkFloat:
      case T.FloatKind of
        fkSingle: Result := FloatText(LoadFloat(V), 8);
        fkDouble, fkReal48: Result := FloatText(LoadFloat(V), 15);
      else
        Result := FloatText(LoadFloat(V), 18);
      end;
    tkCurrency:
      begin
        LoadRaw(V, C, 8);
        Result := FloatText(C / 10000, 18);
      end;
    tkSet: Result := FormatSet(V, T);
    tkPointer:
      begin
        P := LoadPtr(V);
        if T.IsRef then
        begin
          if P = 0 then
            Result := 'nil'
          else
            Result := FormatValue(MemValue(V.Info, V.Base, P, T.ElemType), Depth);
        end
        else if P = 0 then
          Result := 'nil'
        else if (FFmt <> 'p') and (FFmt <> 'x') and GetT(V.Info, T.ElemType, E) and
          (E.Kind in [tkChar, tkWideChar]) then
        begin
          if E.Kind = tkChar then S := ReadCStr(P, MAX_STR_DISPLAY, Trunc) else S := ReadWStr(P, 0, True, Trunc);
          Result := QuoteTrunc(S, Trunc);
        end
        else
          Result := '$' + IntToHex(P, 8);
      end;
    tkClassRef:
      begin
        P := LoadPtr(V);
        if P = 0 then
          Result := 'nil'
        else
        begin
          Nm := ReadVMTClassName(P);
          if Nm <> '' then Result := Nm else Result := '$' + IntToHex(P, 8);
        end;
      end;
    tkObject:
      begin
        P := LoadPtr(V);
        if P = 0 then
          Result := 'nil'
        else if not ObjectText(V, Depth, Result) then
        begin
          Nm := ReadClassName(P);
          if Nm = '' then Nm := TypeNameOf(V);
          Result := Format('%s($%.8x)', [Nm, P]);
        end;
      end;
    tkInterface:
      begin
        P := LoadPtr(V);
        if P = 0 then
          Result := 'nil'
        else
        begin
          { the interface visualizer: the object behind it, as an object is shown }
          Obj := 0;
          if Shows(dvInterfaces) then Obj := IntfObject(P);
          if Obj <> 0 then
          try
            Result := TypeNameOf(V) + ' -> ' + FormatValue(CastTo('TObject', IntConst(Obj)), Depth + 1);
          except
            on EDbgEval do Obj := 0;
          end;
          if Obj = 0 then Result := Format('%s($%.8x)', [TypeNameOf(V), P]);
        end;
      end;
    tkProcedure:
      begin
        P := LoadPtr(V);
        if P = 0 then
          Result := 'nil'
        else
        begin
          Nm := FHost.AddrToSymbol(P);
          if Nm <> '' then Result := Format('%s ($%.8x)', [Nm, P]) else Result := '$' + IntToHex(P, 8);
        end;
      end;
    tkMethod:
      begin
        { Code and Data: two pointers }
        LoadRaw(V, MP, 2 * FPtr);
        Code := 0;
        Data := 0;
        Move(MP[0], Code, FPtr);
        Move(MP[FPtr], Data, FPtr);
        if Code = 0 then
          Result := 'nil'
        else
        begin
          Nm := FHost.AddrToSymbol(Code);
          { the event handler visualizer: the object's method - Target1.Clicked }
          if Shows(dvEvents) and (Nm <> '') and (Data <> 0) and (ReadClassName(Data) <> '') then
          begin
            while Pos('.', Nm) > 0 do Delete(Nm, 1, Pos('.', Nm));
            Result := ObjectName(Data) + '.' + Nm;
          end
          else
          begin
            if Nm = '' then Nm := '$' + IntToHex(Code, 8);
            Result := Format('(%s, $%.8x)', [Nm, Data]);
          end;
        end;
      end;
    tkVariant:
      if V.Kind <> evMem then
        Result := '?'
      else if V.S = '' then
        Result := FormatVariant(V.Addr)
      else if VariantArray(V.Addr, V.S, VA) then        // a slice of a variant array
        Result := VariantArrayText(VA)
      else
        Err('The variant array has changed');
    tkShortString: Result := QuoteStr(ProgramText(LoadShortStr(V)));
    tkAnsiString:
      begin
        P := LoadPtr(V);
        if not ReadLStr(P, MAX_STR_DISPLAY, S, Trunc) then Err(Format('Cannot read string at $%.8x', [P]));
        Result := QuoteTrunc(ProgramText(S), Trunc);
      end;
    tkWideString:
      begin
        S := ReadWideStr(LoadPtr(V), Trunc);
        Result := QuoteTrunc(S, Trunc);
      end;
    tkUnicodeString:
      begin
        S := ReadUStr(LoadPtr(V), Trunc);
        Result := QuoteTrunc(S, Trunc);
      end;
    tkArray:
      begin
        if V.Kind <> evMem then Err('Cannot read array');
        if Depth > MAX_FORMAT_DEPTH then
        begin
          Result := '(...)';
          Exit;
        end;
        ES := SizeOfType(V.Info, T.ElemType);
        if (T.Count > 0) and (T.Size > 0) then ES := T.Size div T.Count;
        if ES <= 0 then Err('Unknown array element size');
        Result := ElemList(V.Addr, T.Count, ES, T.ElemType);
      end;
    tkDynArray:
      begin
        P := LoadPtr(V);
        if P = 0 then
          Result := '()'
        else
        begin
          Len := DynLen(P);
          if Depth > MAX_FORMAT_DEPTH then
          begin
            Result := '(...)';
            Exit;
          end;
          ES := SizeOfType(V.Info, T.ElemType);
          if ES <= 0 then Err('Unknown array element size');
          if Len > $1000000 then Err('Invalid dynamic array');
          Result := ElemList(P, Len, ES, T.ElemType);
        end;
      end;
    tkOpenArray:
      begin
        if T.Leaf = LF_POINTER then P := LoadPtr(V) else P := V.Addr;
        if P = 0 then
          Result := 'nil'
        else if V.HighKnown then
        begin
          ES := SizeOfType(V.Info, T.ElemType);
          if ES <= 0 then Err('Unknown array element size');
          Result := ElemList(P, V.HighValue + 1, ES, T.ElemType);
        end
        else
          Result := '$' + IntToHex(P, 8);
      end;
    tkRecord, tkClass:
      begin
        if V.Kind <> evMem then Err('Cannot read record');
        if RecordText(V, T, Result) then Exit;
        if Depth > MAX_FORMAT_DEPTH then
        begin
          Result := '(...)';
          Exit;
        end;
        Result := '(';
        N := 0;
        if (V.Info <> nil) and V.Info.GetFields(T.FieldList, Fields) then
          for I := 0 to High(Fields) do
            if Fields[I].Kind = fdMember then
            begin
              if N > 0 then Result := Result + '; ';
              Inc(N);
              Elem := MemValue(V.Info, V.Base, V.Addr + (Fields[I].Offset), Fields[I].TypeIdx);
              // one field that cannot be shown spoils no other
              try
                S := FormatValue(Elem, Depth + 1);
              except
                S := '?';
              end;
              Result := Result + V.Info.NameStr(Fields[I].NameIdx) + ': ' + S;
            end;
        Result := Result + ')';
      end;
    tkVoid: Result := '(void)';
  else
    Result := '?';
  end;
end;

function TDbgEvaluator.HasChildren(const V: TEvValue): Boolean;
var
  T, E: TTDTypeInfo;
  P: TEvAddr;
  VA: TEvVarArray;
begin
  Result := False;
  if not (V.Kind in [evMem, evReg, evConst]) or (V.TypeIdx = 0) or not TypeOf(V, T) then Exit;
  try
    case T.Kind of
      tkRecord, tkClass: Result := V.Kind = evMem;
      tkSet: Result := Shows(dvSet) and (T.Size >= 1) and (T.Size <= 32);
      tkArray: Result := (V.Kind = evMem) and (T.Count > 0);
      tkObject: Result := LoadPtr(V) <> 0;
      tkInterface: Result := Shows(dvInterfaces) and (IntfObject(LoadPtr(V)) <> 0);
      tkVariant: Result := Shows(dvVariant) and (V.Kind = evMem) and VariantArray(V.Addr, V.S, VA) and
        (VA.Count[Length(VA.Fixed)] > 0);
      tkDynArray:
        begin
          P := LoadPtr(V);
          Result := (P <> 0) and (DynLen(P) > 0);
        end;
      tkOpenArray: Result := V.HighKnown and (V.HighValue >= 0);
      tkPointer:
        if T.IsRef then
        begin
          P := LoadPtr(V);
          Result := (P <> 0) and HasChildren(MemValue(V.Info, V.Base, P, T.ElemType));
        end
        else
        begin
          P := LoadPtr(V);
          Result := (P <> 0) and GetT(V.Info, T.ElemType, E) and
            not (E.Kind in [tkVoid, tkUnknown, tkChar, tkWideChar, tkProcedure]);
        end;
    end;
  except
    on EDbgEval do Result := False;
  end;
end;

function TDbgEvaluator.MakeVar(const Name, Expr: string; const V: TEvValue): TDbgVar;
begin
  InitDbgVar(Result, Expr);
  Result.Name := Name;
  Result.TypeName := TypeNameOf(V);
  // any exception: garbage in an uninitialised variable can also make the RTL fail (an Extended
  // that is no number raises EInvalidOp when formatted) - it belongs to this row only
  try
    Result.Value := FormatValue(V, 0);
    Result.Expandable := HasChildren(V);
    SetVisual(Result, V);
  except
    on E: Exception do
    begin
      Result.Value := '<' + EvalFault(E) + '>';
      Result.Expandable := False;
    end;
  end;
end;

procedure TDbgEvaluator.AddVar(Rows: TVarRows; const Name, Expr: string; const V: TEvValue);
var
  R: TDbgVar;
begin
  R := MakeVar(Name, Expr, V);
  Rows.Vars[Rows.Add(Name)] := R;
end;

function TDbgEvaluator.ChildExpr(const Parent, Suffix: string): string;
var
  I, Depth: Integer;
  Simple, Quoted: Boolean;
begin
  Simple := Parent <> '';
  for I := 1 to Length(Parent) do
    if not (Parent[I] in ['A'..'Z', 'a'..'z', '0'..'9', '_', '.', '[', ']', '^', ',', ' ', '$']) then
    begin
      Simple := False;
      Break;
    end;
  { one pair of brackets round the whole of it: "(Intf as TClass)" }
  if not Simple and (Parent <> '') and (Parent[1] = '(') and (Parent[Length(Parent)] = ')') then
  begin
    Depth := 0;
    Quoted := False;
    for I := 1 to Length(Parent) do
    begin
      if Parent[I] = '''' then Quoted := not Quoted
      else if not Quoted and (Parent[I] = '(') then Inc(Depth)
      else if not Quoted and (Parent[I] = ')') then Dec(Depth);
      if (Depth = 0) and (I < Length(Parent)) then Break;
      Simple := I = Length(Parent);
    end;
  end;
  if Simple then
    Result := Parent + Suffix
  else
    Result := '(' + Parent + ')' + Suffix;
end;

procedure TDbgEvaluator.CollectFields(Info: TTD32Info; Base: TEvAddr; ClassIdx: Cardinal; Addr: TEvAddr;
  const ParentExpr: string; Rows: TVarRows; Depth: Integer);
var
  CT: TTDTypeInfo;
  Fields: TTDFieldArray;
  I: Integer;
  Nm: string;
begin
  if (Info = nil) or (Depth > 32) then Exit;
  if not Info.GetType(ClassIdx, CT) or not Info.GetFields(CT.FieldList, Fields) then Exit;
  // inherited fields first
  for I := 0 to High(Fields) do
    if Fields[I].Kind = fdBaseClass then
      CollectFields(Info, Base, Fields[I].TypeIdx, Addr + (Fields[I].Offset), ParentExpr, Rows, Depth + 1);
  for I := 0 to High(Fields) do
    if Fields[I].Kind = fdMember then
    begin
      Nm := Info.NameStr(Fields[I].NameIdx);
      AddVar(Rows, Nm, ChildExpr(ParentExpr, '.' + Nm),
        MemValue(Info, Base, Addr + (Fields[I].Offset), Fields[I].TypeIdx));
    end;
end;

{ the methods and properties of a class and its ancestors, the ancestors' first (as the fields);
  a name once, in the place of the ancestor's and as the class itself declares it (a constructor
  with its own parameters). A property read through a field shows its value, one read by a method
  says so (the program's code is not called). }
procedure TDbgEvaluator.CollectMembers(Info: TTD32Info; Base: TEvAddr; ClassIdx: Cardinal; Addr: TEvAddr;
  const ParentExpr: string; Dynamic: Boolean; Methods, Props: TVarRows; Depth: Integer);

  { the row of Name (a new one at the end when the ancestors have none) with these texts }
  procedure AddText(Rows: TVarRows; const Name, Expr, Value, TypeName: string);
  var
    N: Integer;
  begin
    N := Rows.RowOf(Name);
    Rows.Vars[N].Name := Name;
    Rows.Vars[N].Expr := Expr;
    Rows.Vars[N].Value := Value;
    Rows.Vars[N].TypeName := TypeName;
    Rows.Vars[N].Expandable := False;
  end;

  { the row of Name with the value V }
  procedure AddValue(Rows: TVarRows; const Name, Expr: string; const V: TEvValue);
  var
    R: TDbgVar;
  begin
    R := MakeVar(Name, Expr, V);
    Rows.Vars[Rows.RowOf(Name)] := R;
  end;

var
  CT, PT: TTDTypeInfo;
  Fields: TTDFieldArray;
  I: Integer;
  Nm: string;
  Getter: TEvValue;
begin
  if (Info = nil) or (Depth > 32) then Exit;
  if Depth = 0 then FTopClass := ClassIdx;
  if not Info.GetType(ClassIdx, CT) or not Info.GetFields(CT.FieldList, Fields) then Exit;
  for I := 0 to High(Fields) do
    if Fields[I].Kind = fdBaseClass then
      CollectMembers(Info, Base, Fields[I].TypeIdx, Addr + (Fields[I].Offset), ParentExpr,
        Dynamic, Methods, Props, Depth + 1);
  for I := 0 to High(Fields) do
  begin
    if Fields[I].NameIdx = 0 then Continue;
    Nm := Info.NameStr(Fields[I].NameIdx);
    case Fields[I].Kind of
      fdMethod:
        AddText(Methods, Nm, '', Info.MethodSignature(Fields[I].TypeIdx), Info.TypeName(ClassIdx));
      fdProperty:
        if Info.GetType(Fields[I].TypeIdx, PT) then
          if (PT.PropFlags and PROPF_GETMETHOD) <> 0 then
          begin
            { Show Dynamic Properties: their getters are called (Delphi's inspector does) }
            if Dynamic then
              try
                FScratchUsed := 0;      // each value is read before the next call
                Getter := GetterCall(Info, Base, FTopClass, Addr, Info.NameStr(PT.PropGet), PT.ElemType, ClassIdx);
                if Getter.HighKnown then
                  AddText(Props, Nm, ChildExpr(ParentExpr, '.' + Nm), '<array property>', Info.TypeName(PT.ElemType))
                else
                  AddValue(Props, Nm, ChildExpr(ParentExpr, '.' + Nm), CallValue(Getter, []));
              except
                on E: Exception do
                  AddText(Props, Nm, ChildExpr(ParentExpr, '.' + Nm), '<' + EvalFault(E) + '>', Info.TypeName(PT.ElemType));
              end;
          end
          else
            try
              AddValue(Props, Nm, ChildExpr(ParentExpr, '.' + Nm), MemValue(Info, Base, Addr + PT.PropGet, PT.ElemType));
            except
              on E: Exception do
                AddText(Props, Nm, ChildExpr(ParentExpr, '.' + Nm), '<' + EvalFault(E) + '>', Info.TypeName(PT.ElemType));
            end;
    end;
  end;
end;

procedure TDbgEvaluator.StoreValue(const Dest, Src: TEvValue);
var
  T, ST: TTDTypeInfo;
  X: Int64;
  W: WideString;
  F: Extended;
  S4: Single;
  D8: Double;
  R6: Real48;
  C8: Int64;
  Str: string;
  SS: ShortString;
  Buf: array[0..7] of Byte;
begin
  if not (Dest.Kind in [evMem, evReg]) then Err('The expression cannot be modified');
  if not TypeOf(Dest, T) then Err('Unknown type');
  case T.Kind of
    tkInteger, tkBoolean, tkChar, tkWideChar, tkEnum, tkPointer, tkClassRef, tkObject, tkInterface,
    tkProcedure:
      begin
        if (T.Kind = tkPointer) and T.IsRef then Err('The expression cannot be modified');
        X := LoadInt(Src);
        // an ANSI character into a WideChar: the character it shows, not its code (euro sign: $80 -> U+20AC)
        if (T.Kind = tkWideChar) and (X >= $80) and (X <= $FF) and
          (((Src.Kind = evConst) and (Src.CK in [ecStr, ecChar])) or (TypeOf(Src, ST) and (ST.Kind = tkChar))) then
        begin
          W := ToWide(Chr(Byte(X)), CP_ACP);
          if W <> '' then X := Ord(W[1]);
        end;
        if Dest.Kind = evReg then
        begin
          if not FHost.SetReg(Dest.Reg, X) then Err('Cannot write the register');
          Exit;
        end;
        if not (T.Size in [1, 2, 4, 8]) then Err('Unsupported size');
        if (T.Kind = tkInteger) and (T.Leaf = LF_SUBRANGE) and (T.ElemType >= $1000) and
          ((X < T.Low) or (X > T.High)) then
          Err(Format('Value %d is out of range (%d..%d)', [X, T.Low, T.High]));
        Move(X, Buf, 8);
        if not FHost.WriteMem(Dest.Addr, Buf, T.Size) then Err(Format('Cannot write memory at $%.8x', [Dest.Addr]));
      end;
    tkFloat:
      begin
        if Dest.Kind <> evMem then Err('The expression cannot be modified');
        F := LoadFloat(Src);
        case T.FloatKind of
          fkSingle:
            begin
              S4 := F;
              if not FHost.WriteMem(Dest.Addr, S4, 4) then Err('Cannot write memory');
            end;
          fkDouble:
            begin
              D8 := F;
              if not FHost.WriteMem(Dest.Addr, D8, 8) then Err('Cannot write memory');
            end;
          fkExtended:
            if not FHost.WriteMem(Dest.Addr, F, 10) then Err('Cannot write memory');
          fkReal48:
            begin
              R6 := F;
              if not FHost.WriteMem(Dest.Addr, R6, 6) then Err('Cannot write memory');
            end;
        end;
      end;
    tkCurrency:
      begin
        if Dest.Kind <> evMem then Err('The expression cannot be modified');
        C8 := Round(LoadFloat(Src) * 10000);
        if not FHost.WriteMem(Dest.Addr, C8, 8) then Err('Cannot write memory');
      end;
    tkShortString:
      begin
        if Dest.Kind <> evMem then Err('The expression cannot be modified');
        Str := LoadStr(Src);
        if (T.Size > 0) and (Length(Str) > T.Size - 1) then
          Err(Format('The string is too long (maximum %d characters)', [T.Size - 1]));
        SS := Str;
        if not FHost.WriteMem(Dest.Addr, SS, Length(SS) + 1) then Err('Cannot write memory');
      end;
    tkAnsiString, tkWideString, tkUnicodeString, tkDynArray:
      Err('Long strings and dynamic arrays cannot be modified (that needs memory allocation in the program)');
  else
    Err('Values of this type cannot be modified');
  end;
end;

{ public API }

function TDbgEvaluator.Evaluate(const Expr: string; out V: TDbgVar; out Error: string): Boolean;
var
  Val: TEvValue;
begin
  Result := EvaluateTo(Expr, V, Error, Val);
end;

{ Evaluate, and the value itself (Val) for what is read of it after its text }
function TDbgEvaluator.EvaluateTo(const Expr: string; out V: TDbgVar; out Error: string; out Val: TEvValue): Boolean;
var
  S, Spec: string;
  I: Integer;
begin
  Result := False;
  InitValue(Val);
  Error := '';
  InitDbgVar(V, Expr);
  FFmt := #0;
  FFrameReady := False;
  // optional format specifier: "expr,x" - only letters follow the last comma
  S := Trim(Expr);
  I := Length(S);
  while (I > 0) and (S[I] in ['A'..'Z', 'a'..'z', ' ']) do Dec(I);
  if (I > 0) and (S[I] = ',') then
  begin
    Spec := LowerCase(Trim(Copy(S, I + 1, MaxInt)));
    if Spec = 'h' then Spec := 'x';
    if (Spec = 'x') or (Spec = 'd') or (Spec = 'c') or (Spec = 'p') or (Spec = 's') then
    begin
      FFmt := Spec[1];
      S := Trim(Copy(S, 1, I - 1));
    end;
  end;
  // the expression without the specifier: GetChildren gets it to expand the item
  V.Expr := S;
  try
    Val := EvalText(S);
    V.TypeName := TypeNameOf(Val);
    V.Value := FormatValue(Val, 0);
    V.Expandable := HasChildren(Val);
    SetVisual(V, Val);
    { a slice of a variant array (S) lies in no memory of its own: no address, nothing to modify }
    if (Val.Kind = evMem) and (Val.S = '') then V.Address := Val.Addr;
    if Val.TypeIdx <> 0 then V.Size := SizeOfType(Val.Info, Val.TypeIdx);
    if V.Size < 0 then V.Size := 0;
    V.CanModify := (Val.Kind = evReg) or ((Val.Kind = evMem) and (Val.S = ''));
    Result := True;
  except
    on E: EDbgEval do Error := E.Message;
    on E: Exception do Error := 'Evaluation failed: ' + EvalFault(E);
  end;
  FFmt := #0;
end;

function TDbgEvaluator.EvalBoolean(const Expr: string; out Value: Boolean; out Error: string): Boolean;
var
  Val: TEvValue;
begin
  Result := False;
  Value := False;
  Error := '';
  FFmt := #0;
  FFrameReady := False;
  try
    Val := EvalText(Expr);
    if IsFloatValue(Val) then
      Value := LoadFloat(Val) <> 0
    else
      Value := LoadInt(Val) <> 0;
    Result := True;
  except
    on E: EDbgEval do Error := E.Message;
    on E: Exception do Error := 'Evaluation failed: ' + EvalFault(E);
  end;
end;

{ Expr's value seen through references (SeenThrough) }
function TDbgEvaluator.Inspected(const Expr: string; out Val: TEvValue; out T: TTDTypeInfo): Boolean;
begin
  Val := EvalText(Expr);
  Result := SeenThrough(Val, T);
end;

{ Val seen through references (var parameters, Self), T its type: False for a nil reference, which
  has no children or members }
function TDbgEvaluator.SeenThrough(var Val: TEvValue; out T: TTDTypeInfo): Boolean;
var
  P: TEvAddr;
  Guard: Integer;
begin
  Result := False;
  Guard := 0;
  while (Guard < 4) and TypeOf(Val, T) and (T.Kind = tkPointer) and T.IsRef do
  begin
    Inc(Guard);
    P := LoadPtr(Val);
    if P = 0 then Exit;
    Val := MemValue(Val.Info, Val.Base, P, T.ElemType);
  end;
  if not TypeOf(Val, T) then Err('Unknown type');
  Result := True;
end;

{ the rows of the parts of Val (of type T, the value of Expr): fields, elements, what it points to }
procedure TDbgEvaluator.ChildRows(const Val: TEvValue; const T: TTDTypeInfo; const Expr: string; Rows: TVarRows);
var
  E, OT: TTDTypeInfo;
  P: TEvAddr;
  Len: Int64;
  Dyn: Cardinal;
  I, ES, N: Integer;
  VA: TEvVarArray;
  Bits: array[0..31] of Byte;
  Fields: TTDFieldArray;
  Nm: string;
  Obj: TEvValue;

begin
  case T.Kind of
    tkVariant:
      { the Variant visualizer: a variant array's elements, read as IndexValue reads them }
      if Shows(dvVariant) and (Val.Kind = evMem) and VariantArray(Val.Addr, Val.S, VA) then
      begin
        N := VA.Count[Length(VA.Fixed)];
        if N > MAX_CHILDREN then N := MAX_CHILDREN;
        for I := VA.Low[Length(VA.Fixed)] to VA.Low[Length(VA.Fixed)] + N - 1 do
          AddVar(Rows, Format('[%d]', [I]), ChildExpr(Expr, Format('[%d]', [I])), VariantElem(Val, VA, I));
      end;
    tkRecord, tkClass:
      if Val.Kind = evMem then
        CollectFields(Val.Info, Val.Base, Val.TypeIdx, Val.Addr, Expr, Rows, 0);
    tkObject:
      begin
        P := LoadPtr(Val);
        if P <> 0 then
        begin
          { the list visualizers (a TStrings' lines, a TList's items ...): the items before the fields }
          ObjectRows(Val, Expr, Rows);
          if not DynamicClass(Val.Info, P, Dyn) then Dyn := T.ElemType;
          CollectFields(Val.Info, Val.Base, Dyn, P, Expr, Rows, 0);
        end;
      end;
    tkInterface:
      { the interface visualizer: the rows of the object behind it, read through "Expr as TClass" }
      if Shows(dvInterfaces) then
      begin
        P := IntfObject(LoadPtr(Val));
        if P <> 0 then
        begin
          Nm := ReadClassName(P);
          if not LookupType(Nm, Obj) then Nm := 'TObject';    // a class without debug information
          Obj := CastTo(Nm, IntConst(P));
          if TypeOf(Obj, OT) then ChildRows(Obj, OT, '(' + Expr + ' as ' + Nm + ')', Rows);
        end;
      end;
    tkSet:
      { the set visualizer: an enumeration's every value with True or False, as the Object
        Inspector shows a set; another set's members }
      if Shows(dvSet) and (T.Size >= 1) and (T.Size <= 32) then
      begin
        LoadSetBits(Val, T, Bits);
        if GetT(Val.Info, T.ElemType, E) and (E.Kind = tkEnum) and Val.Info.GetFields(E.FieldList, Fields) then
        begin
          for I := 0 to High(Fields) do
            if Fields[I].Kind = fdEnumerate then
            begin
              Nm := Val.Info.NameStr(Fields[I].NameIdx);
              AddVar(Rows, Nm, Nm + ' in ' + ChildExpr(Expr, ''), BoolConst(SetBit(Bits, T.Size, Fields[I].Value - T.SetLowByte * 8)));
            end;
        end
        else
          for I := 0 to T.Size * 8 - 1 do
            if SetBit(Bits, T.Size, I) then
            begin
              Nm := FormatOrdinal(Val.Info, T.ElemType, T.SetLowByte * 8 + I);
              AddVar(Rows, Nm, Nm + ' in ' + ChildExpr(Expr, ''), BoolConst(True));
            end;
      end;
    tkArray:
      if Val.Kind = evMem then
      begin
        ES := SizeOfType(Val.Info, T.ElemType);
        if (T.Count > 0) and (T.Size > 0) then ES := T.Size div T.Count;
        if ES <= 0 then Err('Unknown array element size');
        N := T.Count;
        if N > MAX_CHILDREN then N := MAX_CHILDREN;
        for I := 0 to N - 1 do
          AddVar(Rows, Format('[%d]', [T.Low + I]), ChildExpr(Expr, Format('[%d]', [T.Low + I])),
            MemValue(Val.Info, Val.Base, Val.Addr + (I * ES), T.ElemType));
      end;
    tkDynArray, tkOpenArray:
      begin
        if (T.Kind = tkOpenArray) and (T.Leaf <> LF_POINTER) then P := Val.Addr else P := LoadPtr(Val);
        if P <> 0 then
        begin
          if T.Kind = tkDynArray then
            Len := DynLen(P)
          else if Val.HighKnown then
            Len := Val.HighValue + 1
          else
            Len := 0;
          ES := SizeOfType(Val.Info, T.ElemType);
          if ES <= 0 then Err('Unknown array element size');
          if (Len > MAX_CHILDREN) or (Len < 0) then N := MAX_CHILDREN else N := Len;
          for I := 0 to N - 1 do
            AddVar(Rows, Format('[%d]', [I]), ChildExpr(Expr, Format('[%d]', [I])),
              MemValue(Val.Info, Val.Base, P + (I * ES), T.ElemType));
        end;
      end;
    tkPointer:
      begin
        P := LoadPtr(Val);
        if (P <> 0) and GetT(Val.Info, T.ElemType, E) and not (E.Kind in [tkVoid, tkUnknown]) then
          AddVar(Rows, ChildExpr(Expr, '^'), ChildExpr(Expr, '^'), MemValue(Val.Info, Val.Base, P, T.ElemType));
      end;
  end;
end;

{ the methods and properties of Val (of type T, the value of Expr): an object's, as its own class
  has them, or a record's }
procedure TDbgEvaluator.MemberRows(const Val: TEvValue; const T: TTDTypeInfo; const Expr: string; Dynamic: Boolean;
  MRows, PRows: TVarRows);
var
  ClassIdx: Cardinal;
  Addr: TEvAddr;
begin
  case T.Kind of
    tkRecord, tkClass:
      if Val.Kind = evMem then
        CollectMembers(Val.Info, Val.Base, Val.TypeIdx, Val.Addr, Expr, Dynamic, MRows, PRows, 0);
    tkObject:
      begin
        Addr := LoadPtr(Val);
        if Addr <> 0 then
        begin
          if not DynamicClass(Val.Info, Addr, ClassIdx) then ClassIdx := T.ElemType;
          CollectMembers(Val.Info, Val.Base, ClassIdx, Addr, Expr, Dynamic, MRows, PRows, 0);
        end;
      end;
  end;
end;

function TDbgEvaluator.GetChildren(const Expr: string; out Vars: TDbgVarArray; out Error: string): Boolean;
var
  Val: TEvValue;
  T: TTDTypeInfo;
  Rows: TVarRows;
begin
  Result := False;
  Vars := nil;
  Error := '';
  FFmt := #0;
  FFrameReady := False;
  Rows := TVarRows.Create(False);
  try
    try
      if not Inspected(Expr, Val, T) then
      begin
        Result := True;
        Exit;
      end;
      ChildRows(Val, T, Expr, Rows);
      Rows.Finish(Vars);
      Result := True;
    except
      on Ex: EDbgEval do Error := Ex.Message;
      on Ex: Exception do Error := 'Evaluation failed: ' + EvalFault(Ex);
    end;
  finally
    Rows.Free;
  end;
end;

function TDbgEvaluator.GetMembers(const Expr: string; Dynamic: Boolean; out Methods, Props: TDbgVarArray;
  out Error: string): Boolean;
var
  Val: TEvValue;
  T: TTDTypeInfo;
  MRows, PRows: TVarRows;
begin
  Result := False;
  Methods := nil;
  Props := nil;
  Error := '';
  FFmt := #0;
  FFrameReady := False;
  FAllowCalls := Dynamic;
  MRows := TVarRows.Create(True);
  PRows := TVarRows.Create(True);
  try
    try
      if Inspected(Expr, Val, T) then MemberRows(Val, T, Expr, Dynamic, MRows, PRows);
      MRows.Finish(Methods);
      PRows.Finish(Props);
      Result := True;
    except
      on Ex: EDbgEval do Error := Ex.Message;
      on Ex: Exception do Error := 'Evaluation failed: ' + EvalFault(Ex);
    end;
  finally
    MRows.Free;
    PRows.Free;
  end;
end;

{ the value's text as Evaluate gives it; its parts and members as GetChildren and GetMembers give
  them for the expression without its format specifier (V.Expr), each part on its own: one that
  cannot be read leaves its rows empty (the error of the last one in Error) }
function TDbgEvaluator.Inspect(const Expr: string; Dynamic: Boolean; out V: TDbgVar; out Children, Methods,
  Props: TDbgVarArray; out Error: string): Boolean;
var
  Val: TEvValue;
  T: TTDTypeInfo;
  Seen: Boolean;
  Rows, MRows, PRows: TVarRows;
begin
  Children := nil;
  Methods := nil;
  Props := nil;
  Result := EvaluateTo(Expr, V, Error, Val);
  if not Result then Exit;
  Rows := TVarRows.Create(False);
  MRows := TVarRows.Create(True);
  PRows := TVarRows.Create(True);
  try
    Seen := False;
    try
      Seen := SeenThrough(Val, T);
      if Seen and V.Expandable then
      begin
        ChildRows(Val, T, V.Expr, Rows);
        Rows.Finish(Children);
      end;
    except
      on Ex: EDbgEval do Error := Ex.Message;
      on Ex: Exception do Error := 'Evaluation failed: ' + EvalFault(Ex);
    end;
    if Seen then
      try
        MemberRows(Val, T, V.Expr, Dynamic, MRows, PRows);
        MRows.Finish(Methods);
        PRows.Finish(Props);
      except
        on Ex: EDbgEval do Error := Ex.Message;
        on Ex: Exception do Error := 'Evaluation failed: ' + EvalFault(Ex);
      end;
  finally
    Rows.Free;
    MRows.Free;
    PRows.Free;
  end;
end;

function TDbgEvaluator.GetLocals(out Vars: TDbgVarArray): Boolean;
var
  I, Idx, N: Integer;
  Nm: string;
  R: TDbgVar;
  Rows: TVarRows;
begin
  Vars := nil;
  Result := False;
  FFmt := #0;
  FFrameReady := False;
  Rows := TVarRows.Create(True);
  try
    try
      InitFrame;
      if (FFrameInfo = nil) or (FFrameProc < 0) then Exit;
      for I := 0 to High(FFrameSyms) do
        if (FFrameSyms[I].Kind = S_BPREL32) or (FFrameSyms[I].Kind = S_REGISTER) then
        begin
          Nm := FFrameInfo.NameStr(FFrameSyms[I].NameIdx);
          if (Nm = '') or (Nm[1] = '$') then Continue;      // compiler temporaries
          // several locals with one name: show only the live one
          if Rows.Find(Nm) >= 0 then Continue;
          if not PickLocal(Nm, FFrameSyms, Idx) then Idx := I;
          // a local that cannot be shown gets its message; the others are still listed
          InitDbgVar(R, Nm);
          try
            R := MakeVar(Nm, Nm, SymValue(FFrameInfo, FFrameBase, FFrameSyms[Idx], FHost.FrameEBP, FHost.FrameEIP,
              FHost.IsTopFrame));
          except
            on E: Exception do
            begin
              R.Value := '<' + EvalFault(E) + '>';
              R.TypeName := FFrameInfo.TypeName(FFrameSyms[Idx].TypeIdx);
            end;
          end;
          N := Rows.Add(Nm);
          Rows.Vars[N] := R;
        end;
      { a 64-bit program's parameters dcc64 gave no symbol: by their declaration }
      FindLostParams;
      for I := 0 to High(FLost) do
      begin
        if Rows.Find(FLost[I].Name) >= 0 then Continue;
        InitDbgVar(R, FLost[I].Name);
        try
          R := MakeVar(FLost[I].Name, FLost[I].Name, LostParamValue(FLost[I]));
        except
          on E: Exception do
          begin
            R.Value := '<' + EvalFault(E) + '>';
            R.TypeName := FFrameInfo.TypeName(FLost[I].TypeIdx);
          end;
        end;
        Rows.Vars[Rows.Add(FLost[I].Name)] := R;
      end;
      Rows.Finish(Vars);
      Result := True;
    except
      on E: Exception do
      begin
        EvalFault(E);
        Result := False;
      end;
    end;
  finally
    Rows.Free;
  end;
end;

function TDbgEvaluator.Modify(const Expr, NewValue: string; out Error: string): Boolean;
var
  Dest, Src: TEvValue;
begin
  Result := False;
  Error := '';
  FFmt := #0;
  FFrameReady := False;
  try
    Dest := EvalText(Expr);
    Src := EvalText(NewValue);
    StoreValue(Dest, Src);
    Result := True;
  except
    on E: EDbgEval do Error := E.Message;
    on E: Exception do Error := 'Modify failed: ' + EvalFault(E);
  end;
end;

end.