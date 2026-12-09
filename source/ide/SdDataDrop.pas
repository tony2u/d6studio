{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdDataDrop;

{ D6 Studio - what the Data Explorer drops on a designed form or data module, as form text the designer pastes there
  (TFormDesigner.DropText): a connection, a table, a stored procedure or a field, with the components it needs.
  - A connection: its component - one of the form's own when it has one that connects to the same database (the
    form's component itself when it is the connection dragged), else one made from the definition by the kind's
    driver (TSdDataDriver.FormConnectionText: its user kept, its password left out, a login prompt instead).
    InterBase Express's database gets a transaction (the form's that serves it, else a new one).
  - A table: the connection, the kind's table (dbExpress: a TSQLDataSet of the table, a TDataSetProvider and a
    TClientDataSet, so that a grid can move both ways), a TDataSource and - on a form - a TDBGrid.
  - A stored procedure: the connection and the kind's stored procedure, named.
  - A field: a label and the control of its type (TDBEdit, a TDBMemo, a TDBImage, a TDBCheckBox) on the form's
    data source of the table, the table and its data source added first when the form has none.
  The text's Left / Top count from 0, 0: the non-visual components in a row, the controls under it. The names are
  new on the form (the class's name without its T, a number). Only class names and published properties: none of
  the kinds' packages is linked. }

interface

uses
  SysUtils, Classes, DB, SdDataDrivers;

type
  TSdDropKind = (dropConnection, dropTable, dropProcedure, dropField);

  { what is dragged from the Data Explorer }
  TSdDataDrop = record
    Kind: TSdDropKind;
    Def: TSdConnectionDef;           // its connection
    Table: string;                   // a table, a field's table
    Name: string;                    // a procedure, a field
    FieldType: TFieldType;           // a field's type
  end;

{ the components of Drop for Root, as form text ('': nothing to add - the form has the connection dragged, or a field
  dropped on a data module); FormFile: Root's form file or unit (a connection of the project's forms that is Root's
  own is its component); Visual: Root takes controls (a form or a frame, not a data module). An exception when the
  kind's package cannot make the connection }
function DataDropText(const Drop: TSdDataDrop; Root: TComponent; const FormFile: string; Visual: Boolean): string;

implementation

uses
  TypInfo, SdHash;

type
  { the kind's components besides the connection }
  TDropClasses = record
    Table: string;                   // a table's dataset
    TableProp: string;               // ... the property that names the table
    Proc: string;                    // a stored procedure
    ProcProp: string;                // ... the property that names it
  end;

const
  DropClasses: array[TSdDataKind] of TDropClasses = (
    (Table: 'TADOTable'; TableProp: 'TableName'; Proc: 'TADOStoredProc'; ProcProp: 'ProcedureName'),
    (Table: 'TSQLDataSet'; TableProp: 'CommandText'; Proc: 'TSQLStoredProc'; ProcProp: 'StoredProcName'),
    (Table: 'TIBTable'; TableProp: 'TableName'; Proc: 'TIBStoredProc'; ProcProp: 'StoredProcName'),
    (Table: 'TTable'; TableProp: 'TableName'; Proc: 'TStoredProc'; ProcProp: 'StoredProcName'));

  IconStep = 80;                     // a non-visual component's place after the one before (room for its caption)
  ControlsTop = 56;                  // the controls' first row, under the non-visual components and their captions

type
  TDropBuilder = class
  private
    FDrop: TSdDataDrop;
    FRoot: TComponent;
    FFormFile: string;
    FText: string;
    FNames: TStringList;             // the names given in this drop
    FX: Integer;                     // the next non-visual component's Left
    FConn: TComponent;               // the form's connection (nil: a new one, FConnName)
    FConnName: string;
    FDbName: string;                 // the BDE: the database's name the datasets give
    FTransName: string;              // InterBase Express: the transaction's
    function NewName(const AClassName: string): string;
    { an object's text: its place (Left, Top), its size when Width > 0, its properties }
    procedure AddObject(const AName, AClassName, Props: string; Left, Top, Width, Height: Integer);
    function NonVisual(const AClassName, Props: string): string;
    procedure Control(const AName, AClassName, Props: string; Top, Width, Height: Integer);
    function LinkProps: string;
    function FindConnection: TComponent;
    function FindTransaction: TComponent;
    function FindDataSource: string;
    procedure AddConnection;
    function AddTable: string;
    procedure AddField(const Source: string; Top: Integer);
  public
    constructor Create(const Drop: TSdDataDrop; Root: TComponent; const FormFile: string);
    destructor Destroy; override;
    function Build(Visual: Boolean): string;
  end;

{ a string as form text writes it: quoted, a character beyond ASCII as #nnnn }
function FormString(const S: string): string;
var
  W: WideString;
  I: Integer;
  InQuote: Boolean;
begin
  W := UTF8Decode(S);
  if (W = '') and (S <> '') then W := S;
  Result := '';
  InQuote := False;
  for I := 1 to Length(W) do
    if (Ord(W[I]) >= 32) and (Ord(W[I]) < 127) then
    begin
      if not InQuote then Result := Result + '''';
      InQuote := True;
      if W[I] = '''' then Result := Result + '''''' else Result := Result + Char(W[I]);
    end
    else
    begin
      if InQuote then Result := Result + '''';
      InQuote := False;
      Result := Result + '#' + IntToStr(Ord(W[I]));
    end;
  if InQuote then Result := Result + '''';
  if Result = '' then Result := '''''';
end;

{ C's class or one of its ancestors is named AClassName (the kinds' classes are known by name only) }
function IsClass(C: TObject; const AClassName: string): Boolean;
var
  T: TClass;
begin
  Result := False;
  if C = nil then Exit;
  T := C.ClassType;
  while (T <> nil) and not SameText(T.ClassName, AClassName) do T := T.ClassParent;
  Result := T <> nil;
end;

function ParamOf(C: TObject; const Name: string): string;
var
  P: TStrings;
begin
  P := ConnectionParams(C);
  if P <> nil then Result := P.Values[Name] else Result := '';
end;

{ the database a connection component of Kind connects to, without its login: two that connect to the same one have
  the same key }
function ConnectionKey(C: TObject; Kind: TSdDataKind): string;
var
  Login: Boolean;
begin
  case Kind of
    dkADO:
      begin
        { the user and the password aside }
        Login := False;
        Result := StringReplace(DropEntries(PropString(C, 'ConnectionString'), 'user id,uid,password,pwd', Login), ' ',
          '', [rfReplaceAll]);
      end;
    dkDbExpress:
      if PropString(C, 'ConnectionName') <> '' then Result := PropString(C, 'ConnectionName')
      else Result := PropString(C, 'DriverName') + '|' + ParamOf(C, 'Database') + '|' + ParamOf(C, 'HostName');
    dkIBX: Result := PropString(C, 'DatabaseName');
  else
    Result := PropString(C, 'AliasName') + '|' + PropString(C, 'DriverName') + '|' + ParamOf(C, 'PATH') + '|' +
      ParamOf(C, 'SERVER NAME') + '|' + ParamOf(C, 'DATABASE NAME');
  end;
  Result := LowerCase(Result);
end;

{ ---------------------------------------------------------------- TDropBuilder }

constructor TDropBuilder.Create(const Drop: TSdDataDrop; Root: TComponent; const FormFile: string);
begin
  inherited Create;
  FDrop := Drop;
  FRoot := Root;
  FFormFile := FormFile;
  FNames := TStringList.Create;
end;

destructor TDropBuilder.Destroy;
begin
  FNames.Free;
  inherited;
end;

function TDropBuilder.NewName(const AClassName: string): string;
var
  Base: string;
  N: Integer;
begin
  Base := AClassName;
  if (Length(Base) > 1) and (UpCase(Base[1]) = 'T') then Delete(Base, 1, 1);
  N := 1;
  repeat
    Result := Base + IntToStr(N);
    Inc(N);
  until (FRoot.FindComponent(Result) = nil) and (FNames.IndexOf(Result) < 0);
  FNames.Add(Result);
end;

procedure TDropBuilder.AddObject(const AName, AClassName, Props: string; Left, Top, Width, Height: Integer);
var
  Size: string;
begin
  if Width > 0 then Size := Format('  Width = %d'#13#10'  Height = %d'#13#10, [Width, Height]) else Size := '';
  FText := FText + Format('object %s: %s'#13#10'  Left = %d'#13#10'  Top = %d'#13#10'%s%send'#13#10,
    [AName, AClassName, Left, Top, Size, Props]);
end;

{ a non-visual component in the row, after the one before }
function TDropBuilder.NonVisual(const AClassName, Props: string): string;
begin
  Result := NewName(AClassName);
  AddObject(Result, AClassName, Props, FX, 0, 0, 0);
  Inc(FX, IconStep);
end;

{ a control at the controls' left edge (Width 0: its own size) }
procedure TDropBuilder.Control(const AName, AClassName, Props: string; Top, Width, Height: Integer);
begin
  AddObject(AName, AClassName, Props, 0, Top, Width, Height);
end;

{ a dataset's lines that give it the connection }
function TDropBuilder.LinkProps: string;
begin
  case FDrop.Def.Kind of
    dkADO: Result := '  Connection = ' + FConnName + #13#10;
    dkDbExpress: Result := '  SQLConnection = ' + FConnName + #13#10;
    dkIBX: Result := '  Database = ' + FConnName + #13#10'  Transaction = ' + FTransName + #13#10;
  else
    Result := '  DatabaseName = ' + FormString(FDbName) + #13#10;
  end;
end;

{ the form's component of the connection: the connection dragged itself, else one of its class that connects to the
  same database }
function TDropBuilder.FindConnection: TComponent;
var
  Cls, Own, Key: string;
  Ref: TComponent;
  I: Integer;
  Any: Boolean;
begin
  Result := nil;
  Cls := DataKindClassName(FDrop.Def.Kind);
  if FDrop.Def.IsProject and SameText(ChangeFileExt(FDrop.Def.FormFile, ''), ChangeFileExt(FFormFile, '')) then
  begin
    { a project's connection is named <form>.<component> }
    Own := FDrop.Def.Name;
    Delete(Own, 1, LastDelimiter('.', Own));
    Result := FRoot.FindComponent(Own);
    if not IsClass(Result, Cls) then Result := nil;
    if Result <> nil then Exit;
  end;
  { the definition's own key only when the form has a connection of the kind to compare it with }
  Any := False;
  for I := 0 to FRoot.ComponentCount - 1 do Any := Any or IsClass(FRoot.Components[I], Cls);
  if not Any then Exit;
  Ref := DataDriver(FDrop.Def.Kind).FormConnection(FDrop.Def, 'Reference');
  try
    Key := ConnectionKey(Ref, FDrop.Def.Kind);
  finally
    Ref.Free;
  end;
  for I := 0 to FRoot.ComponentCount - 1 do
    if IsClass(FRoot.Components[I], Cls) and (ConnectionKey(FRoot.Components[I], FDrop.Def.Kind) = Key) then
    begin
      Result := FRoot.Components[I];
      Exit;
    end;
end;

{ InterBase Express: the form's transaction of FConn - its default one, else one whose default database it is }
function TDropBuilder.FindTransaction: TComponent;
var
  I: Integer;
  T: TObject;
begin
  T := PropObject(FConn, 'DefaultTransaction');
  if (T is TComponent) and (TComponent(T).Owner = FRoot) then
  begin
    Result := TComponent(T);
    Exit;
  end;
  Result := nil;
  for I := 0 to FRoot.ComponentCount - 1 do
    if IsClass(FRoot.Components[I], 'TIBTransaction') and (PropObject(FRoot.Components[I], 'DefaultDatabase') = FConn) then
    begin
      Result := FRoot.Components[I];
      Exit;
    end;
end;

procedure TDropBuilder.AddConnection;
var
  T: TComponent;
  Text: string;
  P: Integer;
begin
  FConn := FindConnection;
  if FConn <> nil then
  begin
    FConnName := FConn.Name;
    FDbName := PropString(FConn, 'DatabaseName');
    if FDrop.Def.Kind = dkIBX then
    begin
      T := FindTransaction;
      if T <> nil then FTransName := T.Name
      else FTransName := NonVisual('TIBTransaction', '  DefaultDatabase = ' + FConnName + #13#10);
    end;
    Exit;
  end;
  FConnName := NewName(DataKindClassName(FDrop.Def.Kind));
  FDbName := FConnName;
  Text := DataDriver(FDrop.Def.Kind).FormConnectionText(FDrop.Def, FConnName);
  { its place, after its header line; InterBase Express: its transaction }
  P := Pos(#10, Text);
  Insert(Format('  Left = %d'#13#10'  Top = 0'#13#10, [FX]), Text, P + 1);
  Inc(FX, IconStep);
  if FDrop.Def.Kind = dkIBX then
  begin
    FTransName := NewName('TIBTransaction');
    P := Length(Text);
    while (P > 0) and (Copy(Text, P, 3) <> 'end') do Dec(P);
    if P > 0 then Insert('  DefaultTransaction = ' + FTransName + #13#10, Text, P);
  end;
  FText := FText + Text;
  if FDrop.Def.Kind = dkIBX then
  begin
    AddObject(FTransName, 'TIBTransaction', '  DefaultDatabase = ' + FConnName + #13#10, FX, 0, 0, 0);
    Inc(FX, IconStep);
  end;
end;

{ the table's dataset and its data source; the data source's name }
function TDropBuilder.AddTable: string;
var
  DataSet, Provider: string;
begin
  with DropClasses[FDrop.Def.Kind] do
    if FDrop.Def.Kind = dkDbExpress then
    begin
      DataSet := NonVisual(Table, LinkProps + '  CommandText = ' + FormString(FDrop.Table) + #13#10 +
        '  CommandType = ctTable'#13#10);
      Provider := NonVisual('TDataSetProvider', '  DataSet = ' + DataSet + #13#10);
      DataSet := NonVisual('TClientDataSet', '  ProviderName = ' + FormString(Provider) + #13#10);
    end
    else
      DataSet := NonVisual(Table, LinkProps + '  ' + TableProp + ' = ' +
        FormString(DataDriver(FDrop.Def.Kind).TableNameOf(FDrop.Table)) + #13#10);
  Result := NonVisual('TDataSource', '  DataSet = ' + DataSet + #13#10);
end;

{ the table's dataset on the form: one of the kind's that names the table and uses the connection (dbExpress: a
  TSQLTable, a TSQLDataSet of the table, or a TClientDataSet of a provider of either) }
function TableDataSet(D: TObject; const Drop: TSdDataDrop; Conn: TComponent; Root: TComponent): Boolean;
var
  Linked: Boolean;
  P: TComponent;
begin
  Result := False;
  if D = nil then Exit;
  if IsClass(D, 'TClientDataSet') then
  begin
    P := Root.FindComponent(PropString(D, 'ProviderName'));
    Result := (P <> nil) and TableDataSet(PropObject(P, 'DataSet'), Drop, Conn, Root);
    Exit;
  end;
  if Drop.Def.Kind = dkBDE then Linked := SameText(PropString(D, 'DatabaseName'), PropString(Conn, 'DatabaseName'))
  else Linked := PropObject(D, DataKinds[Drop.Def.Kind].LinkProp) = Conn;
  if not Linked then Exit;
  if IsPublishedProp(D, 'TableName') then
    Result := SameText(PropString(D, 'TableName'), Drop.Table) or
      SameText(PropString(D, 'TableName'), DataDriver(Drop.Def.Kind).TableNameOf(Drop.Table))
  else if IsClass(D, 'TSQLDataSet') and IsPublishedProp(D, 'CommandType') then
    Result := SameText(GetEnumProp(D, 'CommandType'), 'ctTable') and SameText(PropString(D, 'CommandText'), Drop.Table);
end;

{ the form's data source of the table ('': none) }
function TDropBuilder.FindDataSource: string;
var
  I: Integer;
  C: TComponent;
begin
  Result := '';
  if FConn = nil then Exit;
  for I := 0 to FRoot.ComponentCount - 1 do
  begin
    C := FRoot.Components[I];
    if IsClass(C, 'TDataSource') and TableDataSet(PropObject(C, 'DataSet'), FDrop, FConn, FRoot) then
    begin
      Result := C.Name;
      Exit;
    end;
  end;
end;

{ the field's control of its type on the data source Source, under a label that names the field (a check box: its
  own caption) }
procedure TDropBuilder.AddField(const Source: string; Top: Integer);
var
  Data, Cls, Name: string;
  W, H: Integer;
begin
  Data := '  DataField = ' + FormString(FDrop.Name) + #13#10'  DataSource = ' + Source + #13#10;
  if FDrop.FieldType = ftBoolean then
  begin
    Control(NewName('TDBCheckBox'), 'TDBCheckBox', '  Caption = ' + FormString(FDrop.Name) + #13#10 + Data, Top,
      97, 17);
    Exit;
  end;
  case FDrop.FieldType of
    ftMemo, ftFmtMemo, ftOraClob:
      begin
        Cls := 'TDBMemo';
        W := 185;
        H := 89;
      end;
    ftGraphic:
      begin
        Cls := 'TDBImage';
        W := 105;
        H := 105;
      end;
  else
    Cls := 'TDBEdit';
    W := 121;
    H := 21;
  end;
  Name := NewName(Cls);
  Control(NewName('TLabel'), 'TLabel', '  Caption = ' + FormString(FDrop.Name) + #13#10'  FocusControl = ' + Name +
    #13#10, Top, 0, 0);
  Control(Name, Cls, Data, Top + 16, W, H);
end;

function TDropBuilder.Build(Visual: Boolean): string;
var
  Source: string;
begin
  Result := '';
  if (FDrop.Kind = dropField) and not Visual then Exit;
  AddConnection;
  case FDrop.Kind of
    dropTable:
      begin
        Source := AddTable;
        if Visual then Control(NewName('TDBGrid'), 'TDBGrid', '  DataSource = ' + Source + #13#10, ControlsTop, 320, 120);
      end;
    dropProcedure:
      with DropClasses[FDrop.Def.Kind] do
        NonVisual(Proc, LinkProps + '  ' + ProcProp + ' = ' + FormString(FDrop.Name) + #13#10);
    dropField:
      begin
        Source := FindDataSource;
        if Source = '' then Source := AddTable;
        if FX > 0 then AddField(Source, ControlsTop) else AddField(Source, 0);
      end;
  end;
  Result := FText;
end;

function DataDropText(const Drop: TSdDataDrop; Root: TComponent; const FormFile: string; Visual: Boolean): string;
var
  B: TDropBuilder;
begin
  Result := '';
  if (Root = nil) or (Drop.Def = nil) then Exit;
  B := TDropBuilder.Create(Drop, Root, FormFile);
  try
    Result := B.Build(Visual);
  finally
    B.Free;
  end;
end;

end.
