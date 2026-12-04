{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit SdDataDrivers;

{ D6 Studio - the Data Explorer's way to databases. Four kinds of connection, each in the run-time package of
  Delphi 6 that holds it, loaded when a connection of its kind is first used - D6Studio.exe links none of them:
  ADO (adortl60: TADOConnection, TADOTable, TADOQuery), dbExpress (dbexpress60: TSQLConnection ...), InterBase
  Express (ibxpress60: TIBDatabase ...) and the BDE (bdertl60: TDatabase ...). A package exports its classes and
  their methods by their names: a class is taken from its export and a component made of it, its published
  properties set through RTTI, the methods TCustomConnection lacks (GetTableNames ...) called at their exports'
  addresses, and what every dataset has (DB's TDataSet, TFieldDefs, IProviderSupport, in dbrtl, which D6 Studio
  links) does the rest. A package that does not load - or the engine it needs - makes its kind unavailable, with
  the reason. The packages stay loaded: the design packages share them, and the process ends with
  TerminateProcess.

  TSdConnectionDef is a connection's definition: a saved one (D6Studio.ini, [Data Connection <n>], its password
  protected for the user by Windows' DPAPI) or a connection component of one of the project's forms (its
  object's text, streamed into a new component by the VCL as the form would be). TSdDataSession is one of them
  opened: its component, the names of its tables and procedures, a table's fields. }

interface

uses
  Windows, SysUtils, Classes, DB, IniFiles;

type
  TSdDataKind = (dkADO, dkDbExpress, dkIBX, dkBDE);
  TSdDataKinds = set of TSdDataKind;

  { what a kind of connection is in its package }
  TSdDataKindInfo = record
    Title: string;            // its name in the UI
    Key: string;              // ... in the settings
    Package: string;          // its run-time package
    Connection: string;       // the exports of its classes, '@Unit@Class'
    Table: string;
    Query: string;
    LinkProp: string;         // the dataset's property that names the connection
    UserParam: string;        // the Params entries of the user and the password ('': ADO, Open's arguments)
    PasswordParam: string;
    FormProps: string;        // the properties of a form's component a connection takes, ',' between them
  end;

const
  DataKinds: array[TSdDataKind] of TSdDataKindInfo = (
    (Title: 'ADO'; Key: 'ADO'; Package: 'adortl60.bpl'; Connection: '@Adodb@TADOConnection';
     Table: '@Adodb@TADOTable'; Query: '@Adodb@TADOQuery'; LinkProp: 'Connection'; UserParam: '';
     PasswordParam: ''; FormProps: 'ConnectionString,DefaultDatabase,ConnectionTimeout,CommandTimeout,' +
     'CursorLocation,IsolationLevel,Mode'),
    (Title: 'dbExpress'; Key: 'dbExpress'; Package: 'dbexpress60.bpl'; Connection: '@Sqlexpr@TSQLConnection';
     Table: '@Sqlexpr@TSQLTable'; Query: '@Sqlexpr@TSQLQuery'; LinkProp: 'SQLConnection'; UserParam: 'User_Name';
     PasswordParam: 'Password'; FormProps: 'ConnectionName,DriverName,GetDriverFunc,LibraryName,VendorLib,Params'),
    (Title: 'InterBase Express'; Key: 'IBX'; Package: 'ibxpress60.bpl'; Connection: '@Ibdatabase@TIBDatabase';
     Table: '@Ibtable@TIBTable'; Query: '@Ibquery@TIBQuery'; LinkProp: 'Database'; UserParam: 'user_name';
     PasswordParam: 'password'; FormProps: 'DatabaseName,Params,SQLDialect'),
    (Title: 'BDE'; Key: 'BDE'; Package: 'bdertl60.bpl'; Connection: '@Dbtables@TDatabase';
     Table: '@Dbtables@TTable'; Query: '@Dbtables@TQuery'; LinkProp: 'DatabaseName'; UserParam: 'USER NAME';
     PasswordParam: 'PASSWORD'; FormProps: 'AliasName,DriverName,Params,TransIsolation'));

type
  { a connection's definition: what the New Connection dialog edits and the settings keep, or a component of
    one of the project's forms }
  TSdConnectionDef = class
  private
    FProps: TStringList;
    FParams: TStringList;
  public
    Name: string;
    Kind: TSdDataKind;
    UserName: string;
    Password: string;           // kept in the settings, protected, only with SavePassword
    SavePassword: Boolean;
    FormFile: string;           // a form's component: the form's file ...
    ObjectText: string;         // ... and its object's text, the properties of FormProps alone
    constructor Create;
    destructor Destroy; override;
    procedure Assign(Source: TSdConnectionDef);
    { a component of one of the project's forms (not saved, not edited) }
    function IsProject: Boolean;
    { the published properties of the connection, Name=Value, set in their order (dbExpress: ConnectionName or
      DriverName first - each loads its parameters) }
    property Props: TStringList read FProps;
    { its Params, Name=Value: over those the properties gave }
    property Params: TStringList read FParams;
  end;

  { a field of a table }
  TSdFieldInfo = record
    Name: string;
    DataType: TFieldType;
    Size: Integer;
    Required: Boolean;
  end;
  TSdFieldInfos = array of TSdFieldInfo;

  { a kind's package and what it does: one for each kind (DataDriver) }
  TSdDataDriver = class
  private
    FKind: TSdDataKind;
    FLoaded: Boolean;
    FModule: HMODULE;
    FError: string;
  protected
    { an export of the package (nil: none) }
    function Symbol(const Name: string): Pointer;
    { ... which must be there }
    function Need(const Name: string): Pointer;
    { a component of the class ClassExport names }
    function NewComponent(const ClassExport: string; Owner: TComponent): TComponent;
    { Obj's method of the export ClassExport + '@' + NameAndSig (the name, '$', its signature) }
    function Method(Obj: TObject; const ClassExport, NameAndSig: string): TMethod;
    { the connection's properties and parameters set from Def, no login prompt }
    procedure Configure(Conn: TCustomConnection; Def: TSdConnectionDef); virtual;
    { a connection of the kind configured from Def, not opened (the caller frees it) }
    function Configured(Def: TSdConnectionDef): TCustomConnection;
    { a query's dataset made, before its SQL is set (ADO: a server cursor read forward, so that rows come as they
      are fetched) }
    procedure QueryMade(DataSet: TDataSet); virtual;
    { between the properties and Def's parameters: what the properties name and the component does not load
      by itself at run time (dbExpress: a named connection's driver and parameters) }
    procedure LoadNamed(Conn: TCustomConnection); virtual;
    procedure OpenConnection(Conn: TCustomConnection; Def: TSdConnectionDef); virtual;
    { a dataset of the kind given the connection }
    procedure LinkDataSet(DataSet: TDataSet; Conn: TCustomConnection); virtual;
    { after a statement without rows ran: what makes its changes stay (InterBase Express: the transaction committed) }
    procedure Executed(Conn: TCustomConnection); virtual;
    { a connection Configure made, as a form keeps it: named AName, nothing of its own besides (InterBase Express:
      no transaction; the BDE: AName its database's name) }
    procedure ForForm(Conn: TCustomConnection; const AName: string); virtual;
  public
    constructor Create(AKind: TSdDataKind);
    { the package loaded (once): False with Error }
    function Available: Boolean;
    { a connection of Def, opened; an exception when it cannot be }
    function Connect(Def: TSdConnectionDef): TCustomConnection;
    { a connection of Def as a form gets it, not opened, named AName (the caller frees it): its user kept, its
      password left out - a login prompt then asks for it -, nothing of D6 Studio's own }
    function FormConnection(Def: TSdConnectionDef; const AName: string): TCustomConnection;
    { ... as the text of a form's object ("object <AName>: <class>" ... "end") }
    function FormConnectionText(Def: TSdConnectionDef; const AName: string): string;
    procedure TableNames(Conn: TCustomConnection; List: TStrings); virtual;
    procedure ProcedureNames(Conn: TCustomConnection; List: TStrings); virtual;
    { a table's dataset, not opened; the caller frees it }
    function NewTable(Conn: TCustomConnection; const TableName: string): TDataSet;
    { a query's dataset, not opened; the caller frees it }
    function NewQuery(Conn: TCustomConnection; const SQL: string): TDataSet;
    { SQL run without rows: the number of rows it changed (-1: not told) }
    function Execute(Conn: TCustomConnection; const SQL: string): Integer; virtual;
    { a table's name as the kind's SQL writes it: as it is when it is a plain name (with its owner's: dbo.T), else
      in the kind's quotes }
    function SqlName(const Table: string): string; virtual;
    { ... as the kind's table component takes it in its TableName (ADO's TADOTable writes it into its SQL as it is:
      SqlName's) }
    function TableNameOf(const Table: string): string; virtual;
    { the connection's text is the IDE's (ADO's goes through Unicode; a connection of UTF-8's character set): else
      the system code page's, converted where it meets the IDE's (TSdDataSession, TSdResultSet) }
    function TextIsIde(Conn: TCustomConnection): Boolean; virtual;
    property Kind: TSdDataKind read FKind;
    property Error: string read FError;
  end;

  { a connection opened from a definition; the names of its tables and their fields read once while it is open
    (completion and the Data Explorer ask them often), until Forget }
  TSdDataSession = class
  private
    FDef: TSdConnectionDef;
    FConn: TCustomConnection;
    FTables: TStringList;            // the tables' names (nil: not read yet)
    FFields: TStringList;            // a table's name -> its fields' names (TStringList), sorted
    FResults: TList;                 // the results whose datasets are this connection's (TSdResultSet)
    FIdeText: Boolean;               // the connection's text is the IDE's (TSdDataDriver.TextIsIde)
    function Driver: TSdDataDriver;
    { text of the connection -> the IDE's, and back }
    function FromDb(const S: string): string;
    function ToDb(const S: string): string;
  public
    { Def is copied }
    constructor Create(Def: TSdConnectionDef);
    destructor Destroy; override;
    { an exception when it cannot be opened }
    procedure Open;
    procedure Close;
    function Active: Boolean;
    procedure TableNames(List: TStrings);
    procedure ProcedureNames(List: TStrings);
    procedure Fields(const Table: string; var List: TSdFieldInfos);
    { the tables' names, sorted, and a table's fields' names, read once; Forget: read again }
    function Tables: TStrings;
    function FieldNames(const Table: string): TStrings;
    procedure Forget;
    { a query of SQL opened: its rows to fetch; the caller frees it before the session closes }
    function OpenQuery(const SQL: string): TDataSet;
    { SQL run without rows: the number of rows it changed (-1: not told) }
    function Execute(const SQL: string): Integer;
    property Def: TSdConnectionDef read FDef;
    property Connection: TCustomConnection read FConn;
  end;

  { the rows a query gave, fetched from its dataset in batches; the dataset is the result's (freed when its last row
    was read or Release says the session closes) }
  TSdResultRow = class
  public
    Index: Integer;                  // its place in the query's order, from 1
    Values: array of string;         // the text of each field
    Nulls: array of Boolean;         // ... NULL
  end;

  TSdResultSet = class
  private
    FDataSet: TDataSet;
    FSession: TSdDataSession;
    FNames: TStringList;
    FNumeric: array of Boolean;
    FKinds: array of Byte;           // a field's kind: 0 a value, 1 a text (shown on one line, cut), 2 a BLOB (its size)
    FRows: TList;
    FDone: Boolean;
    FIdeText: Boolean;               // the connection's text is the IDE's (else converted as it is fetched)
    function GetRow(I: Integer): TSdResultRow;
  public
    { the result of DataSet (opened), Session's; DataSet is the result's }
    constructor Create(Session: TSdDataSession; DataSet: TDataSet);
    destructor Destroy; override;
    { up to Count rows more (0: all of them); the number fetched }
    function Fetch(Count: Integer): Integer;
    { no more rows: the dataset freed (its session closes) }
    procedure Release;
    { every row is there }
    function Done: Boolean;
    { more rows can be fetched (not every row is there, the session still open) }
    function CanFetch: Boolean;
    function FieldCount: Integer;
    function FieldName(I: Integer): string;
    { a number (aligned right, sorted as one) }
    function FieldNumeric(I: Integer): Boolean;
    function RowCount: Integer;
    { a cell as the list shows it: (null), a text on one line and at most 1000 characters }
    function CellText(R: TSdResultRow; Col: Integer): string;
    { Rows (TSdResultRow; nil: every row fetched) with the fields' names first: CSV (NULL empty, a text whole), or
      tab-separated (a text on one line) }
    function AsText(Rows: TList; Csv: Boolean): string;
    { the rows in the order of field Col (-1: the query's), Desc the other way; NULL first, a number as one }
    procedure Sort(Col: Integer; Desc: Boolean);
    property Rows[I: Integer]: TSdResultRow read GetRow; default;
    property Session: TSdDataSession read FSession;
  end;
{ the driver of a kind }
function DataDriver(Kind: TSdDataKind): TSdDataDriver;
{ the kind of a settings key (False: none) }
function DataKindOfKey(const Key: string; var Kind: TSdDataKind): Boolean;
{ the kind of a connection component's class name (TADOConnection ...; False: none) }
function DataKindOfClass(const AClassName: string; var Kind: TSdDataKind): Boolean;
{ the class of a kind's connection (TADOConnection ...) }
function DataKindClassName(Kind: TSdDataKind): string;
{ a connection component's Params (nil: it has none) }
function ConnectionParams(Conn: TObject): TStrings;

{ a field's type and size as the Data Explorer shows them: 'String(30)', 'Integer', with ', required' }
function FieldText(const F: TSdFieldInfo): string;

{ ADO: Windows' Data Link Properties on S - the connection string chosen, S itself on Cancel }
function AdoEditConnectionString(Parent: HWND; const S: WideString): WideString;
{ an ADO connection string's entries, ';' between them (none inside a quoted value), without those named Names (','
  between them, in lower case); Found: one was there }
function DropEntries(const S, Names: string; var Found: Boolean): string;
{ dbExpress: its installed drivers (Connections False) or its named connections }
procedure DbxNames(Connections: Boolean; List: TStrings);
{ ... a driver's or a named connection's entries, all of them }
procedure DbxSection(Connections: Boolean; const Name: string; Entries: TStrings);
{ ... its parameters, those the properties hold left out }
procedure DbxParams(Connections: Boolean; const Name: string; Params: TStrings);
{ BDE: the aliases of its configuration }
procedure BdeAliasNames(List: TStrings);

{ the connections saved in the settings: TSdConnectionDef objects added to List, saved in its order }
procedure LoadConnections(Ini: TCustomIniFile; List: TList);
procedure SaveConnections(Ini: TCustomIniFile; List: TList);

{ Plain protected for the user (DPAPI), and back ('' when it cannot be read: another user's, damaged) }
function ProtectSecret(const Plain: string): string;
function UnprotectSecret(const Data: string): string;

implementation

uses
  TypInfo, Utf8Mode, SdHash, SdEncoding, SdCompat;

const
  ConnSection = 'Data Explorer';
  ConnPrefix = 'Data Connection ';

type
  TNamesMethod = procedure(List: TStrings) of object;
  TProcMethod = procedure of object;
  TIntMethod = function: Integer of object;
  TTableNamesMethod = procedure(List: TStrings; SystemTables: Boolean) of object;
  TDbNamesMethod = procedure(const DatabaseName: string; List: TStrings) of object;
  TSessionTablesMethod = procedure(const DatabaseName, Pattern: string; Extensions, SystemTables: Boolean;
    List: TStrings) of object;
  TOpenMethod = procedure(const UserID, Password: WideString) of object;
  TPromptFunc = function(ParentHandle: THandle; InitialString: WideString): WideString;
  TRegFileFunc = function(DesignMode: Boolean): string;

  { Delphi 6's IProviderSupport has no GUID, so a dataset cannot be cast to it (`as`): its
    methods, which Delphi 7's code reaches through that interface, are reached through a
    descendant instead - they are virtual, so the dataset's own answer runs }
  TDataSetSQL = class(TDataSet)
  public
    procedure SetCommandText(const SQL: string);
    function ExecuteSQL(const SQL: string; Params: TParams): Integer;
  end;

  TAdoDriver = class(TSdDataDriver)
  protected
    procedure OpenConnection(Conn: TCustomConnection; Def: TSdConnectionDef); override;
    procedure QueryMade(DataSet: TDataSet); override;
  public
    function SqlName(const Table: string): string; override;
    function TableNameOf(const Table: string): string; override;
    function TextIsIde(Conn: TCustomConnection): Boolean; override;
  end;

  TDbxDriver = class(TSdDataDriver)
  protected
    procedure LoadNamed(Conn: TCustomConnection); override;
  public
    function TextIsIde(Conn: TCustomConnection): Boolean; override;
  end;

  TIbxDriver = class(TSdDataDriver)
  protected
    procedure Configure(Conn: TCustomConnection; Def: TSdConnectionDef); override;
    procedure ForForm(Conn: TCustomConnection; const AName: string); override;
    procedure LinkDataSet(DataSet: TDataSet; Conn: TCustomConnection); override;
    procedure Executed(Conn: TCustomConnection); override;
  public
    procedure ProcedureNames(Conn: TCustomConnection; List: TStrings); override;
    function TextIsIde(Conn: TCustomConnection): Boolean; override;
  end;

  TBdeDriver = class(TSdDataDriver)
  private
    FAnsiSql: Boolean;               // IDAPI32's GetACP answers the system's code page
    { the package's default session (TSession) }
    function Session: TObject;
  protected
    procedure OpenConnection(Conn: TCustomConnection; Def: TSdConnectionDef); override;
    procedure Configure(Conn: TCustomConnection; Def: TSdConnectionDef); override;
    procedure LinkDataSet(DataSet: TDataSet; Conn: TCustomConnection); override;
    procedure ForForm(Conn: TCustomConnection; const AName: string); override;
  public
    procedure TableNames(Conn: TCustomConnection; List: TStrings); override;
    procedure ProcedureNames(Conn: TCustomConnection; List: TStrings); override;
    function Execute(Conn: TCustomConnection; const SQL: string): Integer; override;
    function SqlName(const Table: string): string; override;
  end;

var
  Drivers: array[TSdDataKind] of TSdDataDriver;
  BdeNames: Integer;                 // the BDE's databases made: their names (BDE's are unique in a session)

function DataDriver(Kind: TSdDataKind): TSdDataDriver;
begin
  if Drivers[Kind] = nil then
    case Kind of
      dkADO: Drivers[Kind] := TAdoDriver.Create(Kind);
      dkDbExpress: Drivers[Kind] := TDbxDriver.Create(Kind);
      dkIBX: Drivers[Kind] := TIbxDriver.Create(Kind);
    else
      Drivers[Kind] := TBdeDriver.Create(Kind);
    end;
  Result := Drivers[Kind];
end;

function DataKindOfKey(const Key: string; var Kind: TSdDataKind): Boolean;
var
  K: TSdDataKind;
begin
  for K := Low(TSdDataKind) to High(TSdDataKind) do
    if SameText(DataKinds[K].Key, Key) then
    begin
      Kind := K;
      Result := True;
      Exit;
    end;
  Result := False;
end;

function DataKindClassName(Kind: TSdDataKind): string;
begin
  Result := DataKinds[Kind].Connection;
  Delete(Result, 1, LastDelimiter('@', Result));
end;

function ConnectionParams(Conn: TObject): TStrings;
var
  P: TObject;
begin
  P := PropObject(Conn, 'Params');
  if P is TStrings then Result := TStrings(P) else Result := nil;
end;

function DataKindOfClass(const AClassName: string; var Kind: TSdDataKind): Boolean;
var
  K: TSdDataKind;
begin
  for K := Low(TSdDataKind) to High(TSdDataKind) do
  begin
    if SameText(DataKindClassName(K), AClassName) then
    begin
      Kind := K;
      Result := True;
      Exit;
    end;
  end;
  Result := False;
end;


function FieldText(const F: TSdFieldInfo): string;
begin
  Result := FieldTypeNames[F.DataType];
  if F.DataType in [ftString, ftWideString, ftFixedChar, ftBytes, ftVarBytes, ftGuid] then
    Result := Format('%s(%d)', [Result, F.Size])
  else if (F.DataType in [ftBCD, ftFMTBcd]) and (F.Size > 0) then
    Result := Format('%s(%d)', [Result, F.Size]);
  if F.Required then Result := Result + ', required';
end;

{ ---------------------------------------------------------------- TSdConnectionDef }

constructor TSdConnectionDef.Create;
begin
  inherited Create;
  FProps := TStringList.Create;
  FParams := TStringList.Create;
end;

destructor TSdConnectionDef.Destroy;
begin
  FProps.Free;
  FParams.Free;
  inherited;
end;

procedure TSdConnectionDef.Assign(Source: TSdConnectionDef);
begin
  Name := Source.Name;
  Kind := Source.Kind;
  UserName := Source.UserName;
  Password := Source.Password;
  SavePassword := Source.SavePassword;
  FormFile := Source.FormFile;
  ObjectText := Source.ObjectText;
  FProps.Assign(Source.FProps);
  FParams.Assign(Source.FParams);
end;

function TSdConnectionDef.IsProject: Boolean;
begin
  Result := FormFile <> '';
end;

{ ---------------------------------------------------------------- TSdDataDriver }

constructor TSdDataDriver.Create(AKind: TSdDataKind);
begin
  inherited Create;
  FKind := AKind;
end;

function TSdDataDriver.Available: Boolean;
begin
  if not FLoaded then
  begin
    FLoaded := True;
    try
      FModule := LoadPackage(DataKinds[FKind].Package);
      if Symbol(DataKinds[FKind].Connection + '@') = nil then
        FError := Format('%s holds no %s.', [DataKinds[FKind].Package, DataKinds[FKind].Title]);
    except
      on E: Exception do
        FError := Format('%s cannot be loaded: %s', [DataKinds[FKind].Package, E.Message]);
    end;
  end;
  Result := FError = '';
end;

function TSdDataDriver.Symbol(const Name: string): Pointer;
begin
  if FModule <> 0 then Result := GetProcAddress(FModule, PChar(Name)) else Result := nil;
end;

function TSdDataDriver.Need(const Name: string): Pointer;
begin
  if not Available then DatabaseError(FError);
  Result := Symbol(Name);
  if Result = nil then
    DatabaseErrorFmt('%s does not export %s.', [DataKinds[FKind].Package, Name]);
end;

function TSdDataDriver.NewComponent(const ClassExport: string; Owner: TComponent): TComponent;
begin
  Result := TComponentClass(Need(ClassExport + '@')).Create(Owner);
end;

function TSdDataDriver.Method(Obj: TObject; const ClassExport, NameAndSig: string): TMethod;
begin
  Result.Code := Need(ClassExport + '@' + NameAndSig);
  Result.Data := Obj;
end;

procedure TSdDataDriver.Configure(Conn: TCustomConnection; Def: TSdConnectionDef);
var
  I: Integer;
  P: TStrings;
  Src: TStringStream;
  Bin: TMemoryStream;
begin
  if Def.ObjectText <> '' then
  begin
    { a form's component: its properties as the VCL streams them into a form }
    Src := TStringStream.Create(Def.ObjectText);
    Bin := TMemoryStream.Create;
    try
      ObjectTextToBinary(Src, Bin);
      Bin.Position := 0;
      Bin.ReadComponent(Conn);
    finally
      Bin.Free;
      Src.Free;
    end;
  end;
  for I := 0 to Def.Props.Count - 1 do
    SetPropValue(Conn, Def.Props.Names[I], ValueFromIndex(Def.Props, I));
  LoadNamed(Conn);
  P := ConnectionParams(Conn);
  if P <> nil then
  begin
    for I := 0 to Def.Params.Count - 1 do P.Values[Def.Params.Names[I]] := ValueFromIndex(Def.Params, I);
    with DataKinds[FKind] do
    begin
      if (UserParam <> '') and (Def.UserName <> '') then P.Values[UserParam] := Def.UserName;
      if (PasswordParam <> '') and (Def.Password <> '') then P.Values[PasswordParam] := Def.Password;
    end;
  end;
  { no login dialog: the user and the password come from the definition }
  SetOrdProp(Conn, 'LoginPrompt', 0);
end;

procedure TSdDataDriver.LoadNamed(Conn: TCustomConnection);
begin
end;

procedure TSdDataDriver.OpenConnection(Conn: TCustomConnection; Def: TSdConnectionDef);
begin
  Conn.Open;
end;

procedure TSdDataDriver.LinkDataSet(DataSet: TDataSet; Conn: TCustomConnection);
begin
  SetObjectProp(DataSet, DataKinds[FKind].LinkProp, Conn);
end;

procedure TSdDataDriver.Executed(Conn: TCustomConnection);
begin
end;

procedure TSdDataDriver.ForForm(Conn: TCustomConnection; const AName: string);
begin
end;

procedure TSdDataDriver.QueryMade(DataSet: TDataSet);
begin
end;

function TSdDataDriver.Configured(Def: TSdConnectionDef): TCustomConnection;
var
  C: TComponent;
begin
  C := NewComponent(DataKinds[FKind].Connection, nil);
  if not (C is TCustomConnection) then
  begin
    C.Free;
    DatabaseErrorFmt('%s is no connection.', [DataKinds[FKind].Connection]);
  end;
  Result := TCustomConnection(C);
  try
    Configure(Result, Def);
  except
    Result.Free;
    raise;
  end;
end;

function TSdDataDriver.TextIsIde(Conn: TCustomConnection): Boolean;
begin
  Result := False;
end;

function DropEntries(const S, Names: string; var Found: Boolean): string;
var
  I, Start: Integer;
  Quote: Char;
  Part: string;
  Equals, AtValue: Boolean;          // the entry's '=' was read; nothing but blanks after it yet

  procedure Take(Stop: Integer);
  var
    Key: string;
  begin
    Part := Copy(S, Start, Stop - Start);
    Start := Stop + 1;
    Equals := False;
    AtValue := False;
    if Trim(Part) = '' then Exit;
    Key := LowerCase(Trim(Copy(Part, 1, Pos('=', Part) - 1)));
    if Pos(',' + Key + ',', ',' + Names + ',') > 0 then Found := True
    else if Result = '' then Result := Part
    else Result := Result + ';' + Part;
  end;

begin
  Result := '';
  Start := 1;
  Quote := #0;
  Equals := False;
  AtValue := False;
  { a quote quotes a value only where the value begins (OLE DB's rule): one inside a value is its character }
  for I := 1 to Length(S) do
    if Quote <> #0 then
    begin
      if S[I] = Quote then Quote := #0;
    end
    else if S[I] = ';' then Take(I)
    else if (S[I] = '=') and not Equals then
    begin
      Equals := True;
      AtValue := True;
    end
    else if not (S[I] in [' ', #9]) then
    begin
      if AtValue and ((S[I] = '"') or (S[I] = '''')) then Quote := S[I];
      AtValue := False;
    end;
  Take(Length(S) + 1);
end;

function TSdDataDriver.FormConnection(Def: TSdConnectionDef; const AName: string): TCustomConnection;
var
  P: TStrings;
  Login, HasUser: Boolean;
  S: string;
  I: Integer;
begin
  Result := Configured(Def);
  try
    Login := (Def.UserName <> '') or (Def.Password <> '');
    P := ConnectionParams(Result);
    if P <> nil then
    begin
      I := P.IndexOfName(DataKinds[FKind].PasswordParam);
      if I >= 0 then
      begin
        Login := Login or (ValueFromIndex(P, I) <> '');
        P.Delete(I);
      end;
    end;
    if IsPublishedProp(Result, 'ConnectionString') then
    begin
      S := DropEntries(GetStrProp(Result, 'ConnectionString'), 'password,pwd', Login);
      HasUser := False;
      DropEntries(S, 'user id,uid', HasUser);
      if (Def.UserName <> '') and not HasUser then
      begin
        if S <> '' then S := S + ';';
        S := S + 'User ID=' + Def.UserName;
      end;
      SetStrProp(Result, 'ConnectionString', S);
    end;
    SetOrdProp(Result, 'LoginPrompt', Ord(Login));
    ForForm(Result, AName);
    Result.Name := AName;
  except
    Result.Free;
    raise;
  end;
end;

function TSdDataDriver.FormConnectionText(Def: TSdConnectionDef; const AName: string): string;
var
  Conn: TCustomConnection;
  Bin: TMemoryStream;
  Txt: TStringStream;
begin
  Conn := FormConnection(Def, AName);
  Bin := TMemoryStream.Create;
  Txt := TStringStream.Create('');
  try
    Bin.WriteComponent(Conn);
    Bin.Position := 0;
    ObjectBinaryToText(Bin, Txt);
    Result := Txt.DataString;
  finally
    Txt.Free;
    Bin.Free;
    Conn.Free;
  end;
end;

function TSdDataDriver.Connect(Def: TSdConnectionDef): TCustomConnection;
begin
  Result := Configured(Def);
  try
    OpenConnection(Result, Def);
  except
    Result.Free;
    raise;
  end;
end;

procedure TSdDataDriver.TableNames(Conn: TCustomConnection; List: TStrings);
begin
  List.Clear;
  TTableNamesMethod(Method(Conn, DataKinds[FKind].Connection, 'GetTableNames$qqrp16Classes@TStringso'))(List, False);
end;

function TSdDataDriver.TableNameOf(const Table: string): string;
begin
  Result := Table;
end;

{ a name of letters, digits, _ $ #, beginning with a letter or _, and owners' names before it after dots }
function PlainSqlName(const S: string): Boolean;
var
  I: Integer;
begin
  Result := (S <> '') and (S[1] in ['A'..'Z', 'a'..'z', '_']);
  for I := 2 to Length(S) do
    if not (S[I] in ['A'..'Z', 'a'..'z', '_', '0'..'9', '$', '#', '.']) then Result := False;
end;

function TSdDataDriver.SqlName(const Table: string): string;
begin
  if PlainSqlName(Table) then Result := Table
  else Result := '"' + StringReplace(Table, '"', '""', [rfReplaceAll]) + '"';
end;

{ the connection's GetProcedureNames(List), where its class has one (ADO, dbExpress); none else }
procedure TSdDataDriver.ProcedureNames(Conn: TCustomConnection; List: TStrings);
const
  Sig = '@GetProcedureNames$qqrp16Classes@TStrings';
begin
  List.Clear;
  if Symbol(DataKinds[FKind].Connection + Sig) <> nil then
    TNamesMethod(Method(Conn, DataKinds[FKind].Connection, Copy(Sig, 2, MaxInt)))(List);
end;

function TSdDataDriver.NewTable(Conn: TCustomConnection; const TableName: string): TDataSet;
begin
  Result := NewComponent(DataKinds[FKind].Table, nil) as TDataSet;
  try
    LinkDataSet(Result, Conn);
    SetStrProp(Result, 'TableName', TableNameOf(TableName));
  except
    Result.Free;
    raise;
  end;
end;

function TSdDataDriver.NewQuery(Conn: TCustomConnection; const SQL: string): TDataSet;
begin
  Result := NewComponent(DataKinds[FKind].Query, nil) as TDataSet;
  try
    QueryMade(Result);
    LinkDataSet(Result, Conn);
    TDataSetSQL(Result).SetCommandText(SQL);
  except
    Result.Free;
    raise;
  end;
end;

{ through the dataset's PSExecuteStatement, with no parameters (ADO wants a list, if an empty one) }
function TSdDataDriver.Execute(Conn: TCustomConnection; const SQL: string): Integer;
var
  Q: TDataSet;
  P: TParams;
begin
  Q := NewQuery(Conn, '');
  P := TParams.Create;
  try
    Result := TDataSetSQL(Q).ExecuteSQL(SQL, P);
  finally
    P.Free;
    Q.Free;
  end;
  Executed(Conn);
end;

{ the first column of a query's rows, trimmed }
procedure QueryNames(Driver: TSdDataDriver; Conn: TCustomConnection; const SQL: string; List: TStrings);
var
  Q: TDataSet;
begin
  List.Clear;
  Q := Driver.NewQuery(Conn, SQL);
  try
    Q.Open;
    while not Q.Eof do
    begin
      List.Add(Trim(Q.Fields[0].AsString));
      Q.Next;
    end;
  finally
    Q.Free;
  end;
end;

{ ---------------------------------------------------------------- the kinds }

procedure TAdoDriver.OpenConnection(Conn: TCustomConnection; Def: TSdConnectionDef);
begin
  if (Def.UserName = '') and (Def.Password = '') then Conn.Open
  else TOpenMethod(Method(Conn, DataKinds[dkADO].Connection, 'Open$qqrx17System@WideStringt1'))(Def.UserName,
    Def.Password);
end;

{ ADO opens a query with a client cursor that reads every row at once: a server cursor read forward gives them as
  they are fetched }
procedure TAdoDriver.QueryMade(DataSet: TDataSet);
begin
  SetEnumProp(DataSet, 'CursorLocation', 'clUseServer');
  SetEnumProp(DataSet, 'CursorType', 'ctOpenForwardOnly');
  SetEnumProp(DataSet, 'LockType', 'ltReadOnly');
end;

{ Jet's and SQL Server's brackets round anything but letters, digits and _ (an Excel sheet's Customers$ too) }
function TAdoDriver.SqlName(const Table: string): string;
var
  I: Integer;
  Plain: Boolean;
begin
  Plain := (Table <> '') and (Table[1] in ['A'..'Z', 'a'..'z', '_']);
  for I := 2 to Length(Table) do
    if not (Table[I] in ['A'..'Z', 'a'..'z', '_', '0'..'9']) then Plain := False;
  if Plain then Result := Table else Result := '[' + StringReplace(Table, ']', ']]', [rfReplaceAll]) + ']';
end;

function TAdoDriver.TableNameOf(const Table: string): string;
begin
  Result := SqlName(Table);
end;

{ ADO's text is Unicode, turned into the IDE's by the VCL }
function TAdoDriver.TextIsIde(Conn: TCustomConnection): Boolean;
begin
  Result := True;
end;

{ a connection whose character set is named UTF-8 gives the IDE's text }
function Utf8CharSet(Conn: TObject; const Param: string): Boolean;
var
  P: TStrings;
  S: string;
begin
  P := ConnectionParams(Conn);
  if P <> nil then S := UpperCase(Trim(P.Values[Param])) else S := '';
  Result := (S = 'UTF8') or (S = 'UTF-8') or (S = 'UNICODE_FSS');
end;

function TDbxDriver.TextIsIde(Conn: TCustomConnection): Boolean;
begin
  Result := Utf8CharSet(Conn, 'ServerCharSet');
end;

function TIbxDriver.TextIsIde(Conn: TCustomConnection): Boolean;
begin
  Result := Utf8CharSet(Conn, 'lc_ctype');
end;

{ TSQLConnection loads dbExpress's files at design time only (a named connection also with LoadParamsOnConnect,
  then over the definition's own parameters): a named connection without its driver gets its driver and its
  parameters from dbxconnections.ini, a driver without its library the driver's entry, library and client from
  dbxdrivers.ini }
procedure TDbxDriver.LoadNamed(Conn: TCustomConnection);
const
  LibProps: array[0..2] of string = ('GetDriverFunc', 'LibraryName', 'VendorLib');
var
  Name: string;
  L, P: TStrings;
  I: Integer;
begin
  L := TStringList.Create;
  try
    Name := GetStrProp(Conn, 'ConnectionName');
    if (Name <> '') and (GetStrProp(Conn, 'DriverName') = '') then
    begin
      DbxSection(True, Name, L);
      if L.Values['DriverName'] = '' then DatabaseErrorFmt('dbExpress has no connection %s.', [Name]);
      SetStrProp(Conn, 'DriverName', L.Values['DriverName']);
      DbxParams(True, Name, L);
      P := ConnectionParams(Conn);
      for I := 0 to L.Count - 1 do P.Values[L.Names[I]] := ValueFromIndex(L, I);
    end;
    Name := GetStrProp(Conn, 'DriverName');
    if (Name <> '') and (GetStrProp(Conn, 'LibraryName') = '') then
    begin
      DbxSection(False, Name, L);
      if L.Values['LibraryName'] = '' then DatabaseErrorFmt('dbExpress has no driver %s.', [Name]);
      for I := 0 to High(LibProps) do SetStrProp(Conn, LibProps[I], L.Values[LibProps[I]]);
    end;
  finally
    L.Free;
  end;
end;

{ a database of IBX reads through a transaction: one of its own, freed with it - read committed, so that what
  others commit shows (InterBase's default, a snapshot that CommitRetaining keeps, would never see it) }
procedure TIbxDriver.Configure(Conn: TCustomConnection; Def: TSdConnectionDef);
var
  T: TComponent;
begin
  inherited Configure(Conn, Def);
  T := NewComponent('@Ibdatabase@TIBTransaction', Conn);
  (PropObject(T, 'Params') as TStrings).Text := 'read_committed'#13#10'rec_version'#13#10'nowait';
  SetObjectProp(T, 'DefaultDatabase', Conn);
  SetObjectProp(Conn, 'DefaultTransaction', T);
end;

procedure TIbxDriver.ForForm(Conn: TCustomConnection; const AName: string);
begin
  SetObjectProp(Conn, 'DefaultTransaction', nil);
end;

procedure TIbxDriver.LinkDataSet(DataSet: TDataSet; Conn: TCustomConnection);
begin
  inherited LinkDataSet(DataSet, Conn);
  SetObjectProp(DataSet, 'Transaction', GetObjectProp(Conn, 'DefaultTransaction'));
end;

{ IBX's statements run in the connection's transaction: committed, kept open for the next one }
procedure TIbxDriver.Executed(Conn: TCustomConnection);
var
  Commit: TProcMethod;
begin
  Commit := TProcMethod(Method(GetObjectProp(Conn, 'DefaultTransaction'), '@Ibdatabase@TIBTransaction',
    'CommitRetaining$qqrv'));
  Commit;
end;

procedure TIbxDriver.ProcedureNames(Conn: TCustomConnection; List: TStrings);
begin
  QueryNames(Self, Conn, 'select rdb$procedure_name from rdb$procedures order by 1', List);
end;

function TBdeDriver.Session: TObject;
begin
  Result := TObject(PPointer(Need('@Dbtables@Session'))^);
end;

{ the database's name is its own: a form open in the designer may have a TDatabase of the same name }
procedure TBdeDriver.Configure(Conn: TCustomConnection; Def: TSdConnectionDef);
begin
  inherited Configure(Conn, Def);
  Inc(BdeNames);
  SetStrProp(Conn, 'DatabaseName', 'D6StudioData' + IntToStr(BdeNames));
end;

procedure TBdeDriver.ForForm(Conn: TCustomConnection; const AName: string);
begin
  SetStrProp(Conn, 'DatabaseName', AName);
end;

procedure TBdeDriver.LinkDataSet(DataSet: TDataSet; Conn: TCustomConnection);
begin
  SetStrProp(DataSet, 'DatabaseName', GetStrProp(Conn, 'DatabaseName'));
end;

{ the BDE's PSExecuteStatement tells no number of rows: TQuery's ExecSQL and RowsAffected do }
function TBdeDriver.Execute(Conn: TCustomConnection; const SQL: string): Integer;
var
  Q: TDataSet;
  Run: TProcMethod;
  Rows: TIntMethod;
begin
  Q := NewQuery(Conn, SQL);
  try
    Run := TProcMethod(Method(Q, '@Dbtables@TQuery', 'ExecSQL$qqrv'));
    Run;
    Rows := TIntMethod(Method(Q, '@Dbtables@TQuery', 'GetRowsAffected$qqrv'));
    Result := Rows;
  finally
    Q.Free;
  end;
end;

{ a driver without procedures (Paradox, dBASE) answers "Capability not supported": none }
{ A desktop database's tables with their extensions, as only they open a table that is not Paradox's (a TTable of
  'animals' looks for animals.DB, not animals.dbf); Paradox's own .db left off, as the BDE lists them otherwise. A
  server's tables have none. }
procedure TBdeDriver.TableNames(Conn: TCustomConnection; List: TStrings);
var
  I: Integer;
begin
  List.Clear;
  TSessionTablesMethod(Method(Session, '@Dbtables@TSession',
    'GetTableNames$qqrx17System@AnsiStringt1oop16Classes@TStrings'))(GetStrProp(Conn, 'DatabaseName'), '', True,
    False, List);
  for I := 0 to List.Count - 1 do
    if SameText(ExtractFileExt(List[I]), '.db') then List[I] := ChangeFileExt(List[I], '');
end;

{ the BDE's local SQL: a name with its extension in double quotes }
function TBdeDriver.SqlName(const Table: string): string;
var
  E: string;
begin
  E := LowerCase(ExtractFileExt(Table));
  if (E = '.dbf') or (E = '.db') or (E = '.txt') then Result := '"' + Table + '"'
  else Result := inherited SqlName(Table);
end;

procedure TBdeDriver.ProcedureNames(Conn: TCustomConnection; List: TStrings);
var
  S: TObject;
begin
  List.Clear;
  S := Session;
  try
    TDbNamesMethod(Method(S, '@Dbtables@TSession', 'GetStoredProcNames$qqrx17System@AnsiStringp16Classes@TStrings'))(
      GetStrProp(Conn, 'DatabaseName'), List);
  except
    on EDatabaseError do List.Clear;
  end;
end;

{ ---------------------------------------------------------------- the BDE in UTF-8 mode }

type
  PImportDescriptor = ^TImportDescriptor;
  TImportDescriptor = packed record
    OriginalFirstThunk: DWORD;
    TimeDateStamp: DWORD;
    ForwarderChain: DWORD;
    Name: DWORD;
    FirstThunk: DWORD;
  end;

{ Module's imports of Target made calls of Replacement: the number of its slots changed }
function RedirectImport(Module: HMODULE; Target, Replacement: Pointer): Integer;
var
  Nt: PImageNtHeaders;
  Dir: TImageDataDirectory;
  Desc: PImportDescriptor;
  Slot: ^Pointer;
  Old: DWORD;
begin
  Result := 0;
  if (Module = 0) or (Target = nil) or (PImageDosHeader(Module).e_magic <> IMAGE_DOS_SIGNATURE) then Exit;
  Nt := PImageNtHeaders(Cardinal(Module) + Cardinal(PImageDosHeader(Module)._lfanew));
  if Nt.Signature <> IMAGE_NT_SIGNATURE then Exit;
  Dir := Nt.OptionalHeader.DataDirectory[IMAGE_DIRECTORY_ENTRY_IMPORT];
  if Dir.VirtualAddress = 0 then Exit;
  Desc := PImportDescriptor(Cardinal(Module) + Dir.VirtualAddress);
  while Desc.Name <> 0 do
  begin
    if Desc.FirstThunk <> 0 then
    begin
      Slot := Pointer(Cardinal(Module) + Desc.FirstThunk);
      while Slot^ <> nil do
      begin
        if (Slot^ = Target) and VirtualProtect(Slot, SizeOf(Pointer), PAGE_READWRITE, Old) then
        begin
          Slot^ := Replacement;
          VirtualProtect(Slot, SizeOf(Pointer), Old, Old);
          Inc(Result);
        end;
        Inc(Slot);
      end;
    end;
    Inc(Desc);
  end;
end;

function LegacyACP: UINT; stdcall;
begin
  Result := SystemLegacyCodePage;
end;

{ The BDE knows no code page 65001: with UTF-8 as the process's code page (D6 Studio's) its SQL engine fails in
  IDAPI32.DLL (an access violation at a query's open, measured) - its tables and lists work. Once the BDE has started,
  IDAPI32's GetACP answers the system's code page of programs without UTF-8, the one the BDE's language drivers are
  made for - not before: started so, it fails to open a table ("Unknown internal operating system error", measured) }
procedure TBdeDriver.OpenConnection(Conn: TCustomConnection; Def: TSdConnectionDef);
begin
  inherited OpenConnection(Conn, Def);
  if not FAnsiSql and IsUtf8Mode then
  begin
    FAnsiSql := True;
    RedirectImport(GetModuleHandle('idapi32.dll'), GetProcAddress(GetModuleHandle(kernel32), 'GetACP'), @LegacyACP);
  end;
end;
{ ---------------------------------------------------------------- what the dialog asks of the kinds }

function AdoEditConnectionString(Parent: HWND; const S: WideString): WideString;
begin
  Result := TPromptFunc(DataDriver(dkADO).Need('@Adodb@PromptDataSource$qqrui17System@WideString'))(Parent, S);
end;

{ dbExpress's drivers' or connections' file, as TSQLConnection finds it }
function DbxFile(Connections: Boolean): string;
const
  RegFiles: array[Boolean] of string = ('@Sqlexpr@GetDriverRegistryFile$qqro',
    '@Sqlexpr@GetConnectionRegistryFile$qqro');
begin
  Result := TRegFileFunc(DataDriver(dkDbExpress).Need(RegFiles[Connections]))(False);
end;

procedure DbxNames(Connections: Boolean; List: TStrings);
var
  Ini: TIniFile;
begin
  List.Clear;
  Ini := TIniFile.Create(DbxFile(Connections));
  try
    if Connections then Ini.ReadSections(List) else Ini.ReadSection('Installed Drivers', List);
  finally
    Ini.Free;
  end;
end;

procedure DbxSection(Connections: Boolean; const Name: string; Entries: TStrings);
var
  Ini: TIniFile;
begin
  Entries.Clear;
  Ini := TIniFile.Create(DbxFile(Connections));
  try
    Ini.ReadSectionValues(Name, Entries);
  finally
    Ini.Free;
  end;
end;

procedure DbxParams(Connections: Boolean; const Name: string; Params: TStrings);
const
  { the driver's library, entry and client: TSQLConnection's properties }
  PropKeys = ';DriverName;GetDriverFunc;LibraryName;VendorLib;';
var
  I: Integer;
begin
  DbxSection(Connections, Name, Params);
  for I := Params.Count - 1 downto 0 do
    if Pos(';' + LowerCase(Params.Names[I]) + ';', LowerCase(PropKeys)) > 0 then Params.Delete(I);
end;

procedure BdeAliasNames(List: TStrings);
var
  D: TBdeDriver;
begin
  List.Clear;
  D := TBdeDriver(DataDriver(dkBDE));
  TNamesMethod(D.Method(D.Session, '@Dbtables@TSession', 'GetAliasNames$qqrp16Classes@TStrings'))(List);
end;

{ ---------------------------------------------------------------- TSdDataSession }

constructor TSdDataSession.Create(Def: TSdConnectionDef);
begin
  inherited Create;
  FDef := TSdConnectionDef.Create;
  FDef.Assign(Def);
end;

destructor TSdDataSession.Destroy;
var
  I: Integer;
begin
  Close;
  { a result kept after its session (the Query Results view's) keeps its rows, without the session }
  if FResults <> nil then
    for I := 0 to FResults.Count - 1 do TSdResultSet(FResults[I]).FSession := nil;
  FResults.Free;
  FDef.Free;
  inherited;
end;

function TSdDataSession.Driver: TSdDataDriver;
begin
  Result := DataDriver(FDef.Kind);
end;

procedure TSdDataSession.Open;
begin
  if FConn = nil then
  begin
    FConn := Driver.Connect(FDef);
    FIdeText := Driver.TextIsIde(FConn);
  end;
end;

function TSdDataSession.FromDb(const S: string): string;
begin
  if FIdeText then Result := S else Result := SystemToIde(S);
end;

function TSdDataSession.ToDb(const S: string): string;
var
  Lost: Boolean;
begin
  if FIdeText then Result := S else Result := IdeToSystem(S, Lost);
end;

{ the names of List, of the connection, as the IDE's text }
procedure NamesFromDb(Session: TSdDataSession; List: TStrings);
var
  I: Integer;
begin
  for I := 0 to List.Count - 1 do List[I] := Session.FromDb(List[I]);
end;

{ the results' datasets go first: they are the connection's }
procedure TSdDataSession.Close;
var
  I: Integer;
begin
  if FResults <> nil then
    for I := 0 to FResults.Count - 1 do TSdResultSet(FResults[I]).Release;
  Forget;
  FreeAndNil(FConn);
end;

function TSdDataSession.Active: Boolean;
begin
  Result := (FConn <> nil) and FConn.Connected;
end;

procedure TSdDataSession.TableNames(List: TStrings);
begin
  Open;
  Driver.TableNames(FConn, List);
  NamesFromDb(Self, List);
end;

procedure TSdDataSession.ProcedureNames(List: TStrings);
begin
  Open;
  Driver.ProcedureNames(FConn, List);
  NamesFromDb(Self, List);
end;

procedure TSdDataSession.Fields(const Table: string; var List: TSdFieldInfos);
var
  T: TDataSet;
  I: Integer;
begin
  Open;
  T := Driver.NewTable(FConn, ToDb(Table));
  try
    T.FieldDefs.Update;
    SetLength(List, T.FieldDefs.Count);
    for I := 0 to T.FieldDefs.Count - 1 do
      with T.FieldDefs[I] do
      begin
        List[I].Name := FromDb(Name);
        List[I].DataType := DataType;
        List[I].Size := Size;
        List[I].Required := Required;
      end;
  finally
    T.Free;
  end;
end;

function TSdDataSession.Tables: TStrings;
begin
  if FTables = nil then
  begin
    FTables := TStringList.Create;
    try
      TableNames(FTables);
      FTables.Sort;
    except
      FreeAndNil(FTables);
      raise;
    end;
  end;
  Result := FTables;
end;

function TSdDataSession.FieldNames(const Table: string): TStrings;
var
  I: Integer;
  L: TStringList;
  F: TSdFieldInfos;
begin
  if FFields = nil then
  begin
    FFields := TStringList.Create;
    FFields.Sorted := True;
  end;
  if FFields.Find(Table, I) then
  begin
    Result := TStrings(FFields.Objects[I]);
    Exit;
  end;
  Fields(Table, F);
  L := TStringList.Create;
  for I := 0 to High(F) do L.Add(F[I].Name);
  FFields.AddObject(Table, L);
  Result := L;
end;

procedure TSdDataSession.Forget;
var
  I: Integer;
begin
  FreeAndNil(FTables);
  if FFields <> nil then
    for I := 0 to FFields.Count - 1 do FFields.Objects[I].Free;
  FreeAndNil(FFields);
end;

function TSdDataSession.OpenQuery(const SQL: string): TDataSet;
begin
  Open;
  Result := Driver.NewQuery(FConn, ToDb(SQL));
  try
    Result.Open;
  except
    Result.Free;
    raise;
  end;
end;

function TSdDataSession.Execute(const SQL: string): Integer;
begin
  Open;
  Result := Driver.Execute(FConn, ToDb(SQL));
end;

{ ---------------------------------------------------------------- TSdResultSet }

constructor TSdResultSet.Create(Session: TSdDataSession; DataSet: TDataSet);
var
  I: Integer;
begin
  inherited Create;
  FSession := Session;
  FDataSet := DataSet;
  FIdeText := Session.FIdeText;
  if Session.FResults = nil then Session.FResults := TList.Create;
  Session.FResults.Add(Self);
  FNames := TStringList.Create;
  FRows := TList.Create;
  SetLength(FNumeric, DataSet.FieldCount);
  SetLength(FKinds, DataSet.FieldCount);
  for I := 0 to DataSet.FieldCount - 1 do
  begin
    FNames.Add(Session.FromDb(DataSet.Fields[I].FieldName));
    if DataSet.Fields[I].DataType in [ftBlob, ftGraphic, ftTypedBinary, ftOraBlob, ftBytes, ftVarBytes] then FKinds[I] := 2
    else if DataSet.Fields[I].DataType in [ftMemo, ftFmtMemo, ftOraClob, ftWideString, ftString] then FKinds[I] := 1
    else FKinds[I] := 0;
    FNumeric[I] := DataSet.Fields[I].DataType in [ftSmallint, ftInteger, ftWord, ftFloat, ftCurrency, ftBCD,
      ftAutoInc, ftLargeint, ftFMTBcd];
  end;
end;

destructor TSdResultSet.Destroy;
var
  I: Integer;
begin
  Release;
  if (FSession <> nil) and (FSession.FResults <> nil) then FSession.FResults.Remove(Self);
  for I := 0 to FRows.Count - 1 do TObject(FRows[I]).Free;
  FRows.Free;
  FNames.Free;
  inherited;
end;

{ a field's text: a BLOB by its size (Kind 2), else its value - the IDE's text (IdeText), else converted }
function FieldValue(F: TField; Kind: Byte; IdeText: Boolean): string;
begin
  if Kind = 2 then
  begin
    if F is TBlobField then Result := Format('(blob, %d bytes)', [TBlobField(F).BlobSize])
    else Result := Format('(binary, %d bytes)', [F.DataSize]);
  end
  else if IdeText then Result := F.AsString
  else Result := SystemToIde(F.AsString);
end;

{ a text on one line: its line breaks blanks (looked for before the string is made again); at most Max characters
  and '...' (a UTF-8 character not cut; 0: whole) }
function OneLine(const S: string; Max: Integer): string;
var
  I, J, N: Integer;
begin
  Result := S;
  if (Max > 0) and (Length(Result) > Max) then
  begin
    N := Max;
    while (N > 0) and (Ord(Result[N + 1]) and $C0 = $80) do Dec(N);
    Result := Copy(Result, 1, N) + '...';
  end;
  for I := 1 to Length(Result) do
    if Result[I] in [#10, #13] then
    begin
      UniqueString(Result);
      for J := I to Length(Result) do
        if Result[J] in [#10, #13] then Result[J] := ' ';
      Break;
    end;
end;
function TSdResultSet.Fetch(Count: Integer): Integer;
var
  R: TSdResultRow;
  I, N: Integer;
  Fields: array of TField;
begin
  Result := 0;
  if FDataSet = nil then Exit;
  N := FNames.Count;
  SetLength(Fields, N);
  for I := 0 to N - 1 do Fields[I] := FDataSet.Fields[I];
  { no data-aware notices for each row read }
  FDataSet.DisableControls;
  try
    while not FDataSet.Eof and ((Count = 0) or (Result < Count)) do
    begin
      R := TSdResultRow.Create;
      try
        R.Index := FRows.Count + 1;
        SetLength(R.Values, N);
        SetLength(R.Nulls, N);
        for I := 0 to N - 1 do
        begin
          R.Nulls[I] := Fields[I].IsNull;
          if not R.Nulls[I] then R.Values[I] := FieldValue(Fields[I], FKinds[I], FIdeText);
        end;
      except
        R.Free;
        raise;
      end;
      FRows.Add(R);
      Inc(Result);
      FDataSet.Next;
    end;
  finally
    FDataSet.EnableControls;
  end;
  if FDataSet.Eof then
  begin
    FDone := True;
    Release;
  end;
end;
procedure TSdResultSet.Release;
begin
  FreeAndNil(FDataSet);
end;

function TSdResultSet.Done: Boolean;
begin
  Result := FDone;
end;

function TSdResultSet.CanFetch: Boolean;
begin
  Result := FDataSet <> nil;
end;

function TSdResultSet.FieldCount: Integer;
begin
  Result := FNames.Count;
end;

function TSdResultSet.FieldName(I: Integer): string;
begin
  Result := FNames[I];
end;

function TSdResultSet.FieldNumeric(I: Integer): Boolean;
begin
  Result := FNumeric[I];
end;

function TSdResultSet.RowCount: Integer;
begin
  Result := FRows.Count;
end;

function TSdResultSet.GetRow(I: Integer): TSdResultRow;
begin
  Result := TSdResultRow(FRows[I]);
end;

function TSdResultSet.CellText(R: TSdResultRow; Col: Integer): string;
const
  MaxText = 1000;
begin
  if R.Nulls[Col] then Result := '(null)'
  else if FKinds[Col] = 1 then Result := OneLine(R.Values[Col], MaxText)
  else Result := R.Values[Col];
end;

function TSdResultSet.AsText(Rows: TList; Csv: Boolean): string;
var
  L: TStringList;
  I, K: Integer;
  R: TSdResultRow;
  S, V: string;
  Sep: Char;
begin
  if Rows = nil then Rows := FRows;
  if Csv then Sep := ',' else Sep := #9;
  L := TStringList.Create;
  try
    S := '';
    for K := 0 to FNames.Count - 1 do
    begin
      if K > 0 then S := S + Sep;
      if Csv then S := S + CsvField(FNames[K]) else S := S + FNames[K];
    end;
    L.Add(S);
    for I := 0 to Rows.Count - 1 do
    begin
      R := TSdResultRow(Rows[I]);
      S := '';
      for K := 0 to FNames.Count - 1 do
      begin
        if K > 0 then S := S + Sep;
        if R.Nulls[K] then V := '' else V := R.Values[K];
        if Csv then S := S + CsvField(V) else S := S + StringReplace(OneLine(V, 0), #9, ' ', [rfReplaceAll]);
      end;
      L.Add(S);
    end;
    Result := L.Text;
  finally
    L.Free;
  end;
end;
var
  SortField: Integer;                // TSdResultSet.Sort's field (-1: the query's order) ...
  SortNumber, SortDesc: Boolean;     // ... a number, the other way

function CompareRows(A, B: Pointer): Integer;
var
  X, Y: TSdResultRow;
  U, V: Double;
begin
  X := TSdResultRow(A);
  Y := TSdResultRow(B);
  if SortField < 0 then Result := X.Index - Y.Index
  else if X.Nulls[SortField] or Y.Nulls[SortField] then Result := Ord(Y.Nulls[SortField]) - Ord(X.Nulls[SortField])
  else if SortNumber and TryStrToFloat(X.Values[SortField], U) and TryStrToFloat(Y.Values[SortField], V) then
  begin
    if U < V then Result := -1 else if U > V then Result := 1 else Result := 0;
  end
  else
    Result := AnsiCompareText(X.Values[SortField], Y.Values[SortField]);
  if Result = 0 then Result := X.Index - Y.Index;
  if SortDesc then Result := -Result;
end;

procedure TSdResultSet.Sort(Col: Integer; Desc: Boolean);
begin
  SortField := Col;
  SortNumber := (Col >= 0) and FNumeric[Col];
  SortDesc := Desc;
  FRows.Sort(CompareRows);
end;
{ ---------------------------------------------------------------- the settings }

procedure LoadConnections(Ini: TCustomIniFile; List: TList);
var
  I, K, N: Integer;
  Section, Key, Secret: string;
  Keys: TStringList;
  Def: TSdConnectionDef;
  Kind: TSdDataKind;
  Stream: TMemoryStream;
begin
  N := Ini.ReadInteger(ConnSection, 'Connections', 0);
  Keys := TStringList.Create;
  try
    for I := 1 to N do
    begin
      Section := ConnPrefix + IntToStr(I);
      if not DataKindOfKey(Ini.ReadString(Section, 'Kind', ''), Kind) then Continue;
      Def := TSdConnectionDef.Create;
      List.Add(Def);
      Def.Kind := Kind;
      Def.Name := Ini.ReadString(Section, 'Name', '');
      Def.UserName := Ini.ReadString(Section, 'User', '');
      Def.SavePassword := Ini.ReadBool(Section, 'SavePassword', False);
      Ini.ReadSection(Section, Keys);
      for K := 0 to Keys.Count - 1 do
      begin
        Key := Keys[K];
        if SameText(Copy(Key, 1, 5), 'Prop.') then
          Def.Props.Add(Copy(Key, 6, MaxInt) + '=' + Ini.ReadString(Section, Key, ''))
        else if SameText(Copy(Key, 1, 5), 'Param') and (Length(Key) > 5) and (Key[6] in ['0'..'9']) then
          Def.Params.Add(Ini.ReadString(Section, Key, ''));
      end;
      if Def.SavePassword and Ini.ValueExists(Section, 'Password') then
      begin
        Stream := TMemoryStream.Create;
        try
          Ini.ReadBinaryStream(Section, 'Password', Stream);
          SetString(Secret, PChar(Stream.Memory), Stream.Size);
        finally
          Stream.Free;
        end;
        Def.Password := UnprotectSecret(Secret);
      end;
    end;
  finally
    Keys.Free;
  end;
end;

procedure SaveConnections(Ini: TCustomIniFile; List: TList);
var
  I, K: Integer;
  Section, Secret: string;
  Def: TSdConnectionDef;
  Stream: TMemoryStream;
  Sections: TStringList;
begin
  { the sections of before, also those of connections since deleted }
  Sections := TStringList.Create;
  try
    Ini.ReadSections(Sections);
    for I := 0 to Sections.Count - 1 do
      if SameText(Copy(Sections[I], 1, Length(ConnPrefix)), ConnPrefix) then Ini.EraseSection(Sections[I]);
  finally
    Sections.Free;
  end;
  Ini.WriteInteger(ConnSection, 'Connections', List.Count);
  for I := 0 to List.Count - 1 do
  begin
    Def := TSdConnectionDef(List[I]);
    Section := ConnPrefix + IntToStr(I + 1);
    Ini.WriteString(Section, 'Name', Def.Name);
    Ini.WriteString(Section, 'Kind', DataKinds[Def.Kind].Key);
    for K := 0 to Def.Props.Count - 1 do
      Ini.WriteString(Section, 'Prop.' + Def.Props.Names[K], ValueFromIndex(Def.Props, K));
    for K := 0 to Def.Params.Count - 1 do
      Ini.WriteString(Section, 'Param' + IntToStr(K + 1), Def.Params[K]);
    if Def.UserName <> '' then Ini.WriteString(Section, 'User', Def.UserName);
    Ini.WriteBool(Section, 'SavePassword', Def.SavePassword);
    if Def.SavePassword and (Def.Password <> '') then
    begin
      Secret := ProtectSecret(Def.Password);
      Stream := TMemoryStream.Create;
      try
        Stream.WriteBuffer(PChar(Secret)^, Length(Secret));
        Stream.Position := 0;
        Ini.WriteBinaryStream(Section, 'Password', Stream);
      finally
        Stream.Free;
      end;
    end;
  end;
end;

{ ---------------------------------------------------------------- DPAPI }

type
  PDataBlob = ^TDataBlob;
  TDataBlob = record
    cbData: DWORD;
    pbData: PChar;
  end;

const
  CRYPTPROTECT_UI_FORBIDDEN = 1;

function CryptProtectData(pDataIn: PDataBlob; szDataDescr: PWideChar; pOptionalEntropy: PDataBlob;
  pvReserved, pPromptStruct: Pointer; dwFlags: DWORD; pDataOut: PDataBlob): BOOL; stdcall;
  external 'crypt32.dll' name 'CryptProtectData';
function CryptUnprotectData(pDataIn: PDataBlob; ppszDataDescr: Pointer; pOptionalEntropy: PDataBlob;
  pvReserved, pPromptStruct: Pointer; dwFlags: DWORD; pDataOut: PDataBlob): BOOL; stdcall;
  external 'crypt32.dll' name 'CryptUnprotectData';

{ In through CryptProtectData (Protect) or CryptUnprotectData; '' when Windows refuses }
function Crypt(const Data: string; Protect: Boolean): string;
var
  InBlob, OutBlob: TDataBlob;
  Ok: BOOL;
begin
  Result := '';
  if Data = '' then Exit;
  InBlob.cbData := Length(Data);
  InBlob.pbData := PChar(Data);
  OutBlob.cbData := 0;
  OutBlob.pbData := nil;
  if Protect then Ok := CryptProtectData(@InBlob, nil, nil, nil, nil, CRYPTPROTECT_UI_FORBIDDEN, @OutBlob)
  else Ok := CryptUnprotectData(@InBlob, nil, nil, nil, nil, CRYPTPROTECT_UI_FORBIDDEN, @OutBlob);
  if not Ok then Exit;
  try
    SetString(Result, OutBlob.pbData, OutBlob.cbData);
  finally
    LocalFree(HLOCAL(OutBlob.pbData));
  end;
end;

function ProtectSecret(const Plain: string): string;
begin
  Result := Crypt(Plain, True);
end;

function UnprotectSecret(const Data: string): string;
begin
  Result := Crypt(Data, False);
end;

procedure FreeDrivers;
var
  K: TSdDataKind;
begin
  for K := Low(TSdDataKind) to High(TSdDataKind) do FreeAndNil(Drivers[K]);
end;

{ Delphi 6's TDataSet declares IProviderSupport's methods protected: a descendant calls them,
  and they are virtual, so the dataset's own override (ADO's, dbExpress's) runs }

procedure TDataSetSQL.SetCommandText(const SQL: string);
begin
  PSSetCommandText(SQL);
end;

function TDataSetSQL.ExecuteSQL(const SQL: string; Params: TParams): Integer;
begin
  Result := PSExecuteStatement(SQL, Params, nil);
end;

initialization

finalization
  FreeDrivers;

end.
