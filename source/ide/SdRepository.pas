{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdRepository;

{ D6 Studio - the Object Repository and the component templates.

  * The repository (File | New | Other, Add to Repository, Tools | Repository): Delphi 6's
    Delphi32.dro of its Bin (SdDelphiDir.DelphiSharedDir), which D6 Studio shares - read and
    written as Delphi 6 does, in the system code page. An item is a section named after its
    template's files without the extension (a form's unit, a project's project file): Type
    (FormTemplate, ProjectTemplate), Name, Page, Icon, Description, Author, DefaultMainForm,
    DefaultNewForm, DefaultProject, Ancestor - every key of a section is kept as it is, also the
    ones D6 Studio does not know. The files are full paths, as Delphi 6 writes them - the section
    names, Icon and Ancestor ($(DELPHI)\... is read too).
  * The component templates (Component | Create Component Template): Delphi 6's delphi.dct of its
    Bin, which D6 Studio shares - Delphi 6's binary file, "Borland Palette Template Library.",
    #13#10#26, a version (0, 2, 0, 0), then a record per template: its size (a 32-bit number), its
    kind and name ("dfm*TPanelButton") and its palette page (short strings), its bitmap (the size,
    a .bmp file), its data (the size; the bounds - left, top, right, bottom - as TWriter writes
    integers, the components' binary streams one after another) and a 32-bit number (0 here: no
    code of the components' events). A template D6 Studio does not change is written back as it
    was read. They are items of the Components view; adding one pastes its components. }

interface

uses
  SdCompat,
  Windows, SysUtils, Classes, IniFiles;

type
  TRepoItem = class
  private
    FValues: TStringList;            // the section's keys, as they are
    function GetValue(const Key: string): string;
    procedure SetValue(const Key, Value: string);
    function GetFlag(const Key: string): Boolean;
    procedure SetFlag(const Key: string; Value: Boolean);
  public
    Path: string;                    // the section: the template's files without extension
    constructor Create;
    destructor Destroy; override;
    function IsForm: Boolean;
    function IsProject: Boolean;
    property Values[const Key: string]: string read GetValue write SetValue;
    property Flags[const Key: string]: Boolean read GetFlag write SetFlag;
  end;

  TRepository = class
  private
    FItems: TList;
    FPages: TStringList;
    function GetItem(Index: Integer): TRepoItem;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Load;
    procedure Save;
    procedure Clear;
    function Count: Integer;
    property Items[Index: Integer]: TRepoItem read GetItem; default;
    property Pages: TStringList read FPages;           // in their order
    function Find(const Path: string): TRepoItem;
    { a new item (a form or a project template at Path), or the item of Path made new }
    function Add(const Path: string; IsProject: Boolean): TRepoItem;
    procedure Delete(Item: TRepoItem);
    { the item with Key (DefaultNewForm, DefaultMainForm, DefaultProject) set, nil: none }
    function Default(const Key: string): TRepoItem;
    { Key set for Item alone }
    procedure SetDefault(const Key: string; Item: TRepoItem; Value: Boolean);
  end;

  { the components of a template, as Delphi 6 keeps them: binary streams (TPF0 ...), one per
    component the template was made of (with what it contains) }
  TTemplateStreams = array of string;

const
  { the kind of a VCL template in Delphi 6's file (a CLX one is xfm) }
  VclTemplateKind = 'dfm';

type

  TCompTemplate = class
  public
    Name, Page: string;
    Kind: string;                    // Delphi 6's: dfm (a VCL template), xfm (CLX)
    ClassName: string;               // of its first component (read from its stream)
    Icon: string;                    // the palette's bitmap, a .bmp file's bytes
    Bounds: TRect;                   // the components' place on the form they came from
    Streams: TTemplateStreams;
    Trailer: string;                 // what Delphi 6 writes after the streams (#0#0)
    { the record as read from Delphi 6's file, written back as it was (with what D6 Studio does
      not keep: the code of the components' events); '' for a new or changed template }
    Raw: string;
  end;

  TCompTemplates = class
  private
    FItems: TList;
    function GetItem(Index: Integer): TCompTemplate;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Load;
    procedure Save;
    function Count: Integer;
    property Items[Index: Integer]: TCompTemplate read GetItem; default;
    function Find(const Name: string): TCompTemplate;
    function Add(const Name: string): TCompTemplate;    // a new one, or the one of that name
    procedure Delete(T: TCompTemplate);
  end;


function DelphiRepositoryFile: string;
{ Delphi 6's component templates, which D6 Studio shares: delphi.dct of its Bin }
function DelphiTemplatesFile: string;

implementation

uses
  SdSettings, SdDelphiDir, SdFileNames, SdEncoding;

{ Delphi 6's Object Repository, which D6 Studio shares: Delphi32.dro of its Bin }
function DelphiRepositoryFile: string;
begin
  Result := DelphiSharedDir + 'Delphi32.dro';
end;

{ the keys of an item that name files: full paths, as Delphi 6 writes them ($(DELPHI)\... read
  too) }
function IsPathKey(const Key: string): Boolean;
begin
  Result := SameText(Key, 'Icon') or SameText(Key, 'Ancestor');
end;

function DelphiTemplatesFile: string;
begin
  Result := DelphiSharedDir + 'delphi.dct';
end;

{ ---------------------------------------------------------------- TRepoItem }

constructor TRepoItem.Create;
begin
  inherited Create;
  FValues := TStringList.Create;
end;

destructor TRepoItem.Destroy;
begin
  FValues.Free;
  inherited Destroy;
end;

function TRepoItem.GetValue(const Key: string): string;
begin
  Result := FValues.Values[Key];
end;

procedure TRepoItem.SetValue(const Key, Value: string);
var
  I: Integer;
begin
  I := FValues.IndexOfName(Key);
  if I >= 0 then FValues[I] := Key + '=' + Value else FValues.Add(Key + '=' + Value);
end;

function TRepoItem.GetFlag(const Key: string): Boolean;
begin
  Result := (GetValue(Key) <> '') and (GetValue(Key) <> '0');
end;

procedure TRepoItem.SetFlag(const Key: string; Value: Boolean);
begin
  SetValue(Key, IntToStr(Ord(Value)));
end;

function TRepoItem.IsForm: Boolean;
begin
  Result := SameText(GetValue('Type'), 'FormTemplate');
end;

function TRepoItem.IsProject: Boolean;
begin
  Result := SameText(GetValue('Type'), 'ProjectTemplate');
end;

{ ---------------------------------------------------------------- TRepository }

constructor TRepository.Create;
begin
  inherited Create;
  FItems := TList.Create;
  FPages := TStringList.Create;
end;

destructor TRepository.Destroy;
begin
  Clear;
  FItems.Free;
  FPages.Free;
  inherited Destroy;
end;

procedure TRepository.Clear;
var
  I: Integer;
begin
  for I := 0 to FItems.Count - 1 do TObject(FItems[I]).Free;
  FItems.Clear;
  FPages.Clear;
end;

function TRepository.Count: Integer;
begin
  Result := FItems.Count;
end;

function TRepository.GetItem(Index: Integer): TRepoItem;
begin
  Result := TRepoItem(FItems[Index]);
end;

{ Delphi 6's file (in the system code page): every section of the form and project templates,
  and the pages - [Repository Pages] in its order, then the pages the items name }
procedure TRepository.Load;
var
  Ini: TMemIniFile;
  Sections, Keys: TStringList;
  I, K: Integer;
  It: TRepoItem;
begin
  Clear;
  if not FileExists(DelphiRepositoryFile) then Exit;
  Ini := OpenSystemIniFile(DelphiRepositoryFile);
  Sections := TStringList.Create;
  Keys := TStringList.Create;
  try
    Ini.ReadSection('Repository Pages', FPages);
    Ini.ReadSections(Sections);
    for I := 0 to Sections.Count - 1 do
    begin
      if SameText(Sections[I], 'Repository Pages') then Continue;
      Ini.ReadSectionValues(Sections[I], Keys);
      It := TRepoItem.Create;
      It.Path := ExpandDelphiMacros(Sections[I]);
      It.FValues.Assign(Keys);
      for K := 0 to It.FValues.Count - 1 do
        if IsPathKey(It.FValues.Names[K]) then
          It.FValues[K] := It.FValues.Names[K] + '=' + ExpandDelphiMacros(ValueFromIndex(It.FValues, K));
      FItems.Add(It);
      if (It.IsForm or It.IsProject) and (It.Values['Page'] <> '') and (FPages.IndexOf(It.Values['Page']) < 0) then
        FPages.Add(It.Values['Page']);
    end;
    for I := 0 to FPages.Count - 1 do
    begin
      K := Pos('=', FPages[I]);
      if K > 0 then FPages[I] := Copy(FPages[I], 1, K - 1);
    end;
  finally
    Keys.Free;
    Sections.Free;
    Ini.Free;
  end;
end;

procedure TRepository.Save;
var
  L: TStringList;
  I: Integer;
begin
  L := TStringList.Create;
  try
    L.Add('[Repository Pages]');
    for I := 0 to FPages.Count - 1 do L.Add(FPages[I] + '=');
    for I := 0 to FItems.Count - 1 do
    begin
      L.Add('');
      L.Add('[' + Items[I].Path + ']');
      L.AddStrings(Items[I].FValues);
    end;
    { Delphi 6's file, in the system code page; the safe save: a failure leaves the old file }
    WriteFileU(DelphiRepositoryFile, IdeToSystemFile(L.Text));
  finally
    L.Free;
  end;
end;

function TRepository.Find(const Path: string): TRepoItem;
var
  I: Integer;
begin
  for I := 0 to FItems.Count - 1 do
  begin
    Result := Items[I];
    if SameText(Result.Path, Path) then Exit;
  end;
  Result := nil;
end;

function TRepository.Add(const Path: string; IsProject: Boolean): TRepoItem;
begin
  Result := Find(Path);
  if Result = nil then
  begin
    Result := TRepoItem.Create;
    Result.Path := Path;
    FItems.Add(Result);
  end;
  if IsProject then Result.Values['Type'] := 'ProjectTemplate' else Result.Values['Type'] := 'FormTemplate';
  if not IsProject and (Result.Values['Designer'] = '') then Result.Values['Designer'] := 'dfm';
end;

procedure TRepository.Delete(Item: TRepoItem);
begin
  if FItems.Remove(Item) >= 0 then Item.Free;
end;

function TRepository.Default(const Key: string): TRepoItem;
var
  I: Integer;
begin
  for I := 0 to FItems.Count - 1 do
  begin
    Result := Items[I];
    if Result.Flags[Key] then Exit;
  end;
  Result := nil;
end;

procedure TRepository.SetDefault(const Key: string; Item: TRepoItem; Value: Boolean);
var
  I: Integer;
begin
  for I := 0 to FItems.Count - 1 do
    if Items[I].Flags[Key] then Items[I].Flags[Key] := False;
  if Item <> nil then Item.Flags[Key] := Value;
end;

{ ---------------------------------------------------------------- the component templates }

const
  { Delphi 6's template file: its header and the version after it }
  TemplatesHeader = 'Borland Palette Template Library.'#13#10#26;
  TemplatesVersion = #0#2#0#0;
  { what Delphi 6 writes after a template's streams }
  DefaultTrailer = #0#0;

type
  { the bytes of Delphi 6's template file being read, and where (1-based) }
  TDctReader = record
    Data: string;
    Pos: Integer;
  end;

function ReadU32(var R: TDctReader; out V: Integer): Boolean;
begin
  Result := R.Pos + 3 <= Length(R.Data);
  if not Result then Exit;
  Move(R.Data[R.Pos], V, 4);
  Inc(R.Pos, 4);
end;

function ReadShort(var R: TDctReader; out S: string): Boolean;
var
  N: Integer;
begin
  S := '';
  Result := R.Pos <= Length(R.Data);
  if not Result then Exit;
  N := Ord(R.Data[R.Pos]);
  Result := R.Pos + N <= Length(R.Data);
  if not Result then Exit;
  S := Copy(R.Data, R.Pos + 1, N);
  Inc(R.Pos, N + 1);
end;

{ a template's extent - four integers as TWriter.WriteInteger writes them - at the start of Data, and
  what follows it (Rest); False when they are not there }
function ReadBounds(const Data: string; out Bounds: TRect; out Rest: string): Boolean;
var
  S: TStringStream;
  R: TReader;
begin
  S := TStringStream.Create(Data);
  try
    R := TReader.Create(S, 4096);
    try
      try
        Bounds.Left := R.ReadInteger;
        Bounds.Top := R.ReadInteger;
        Bounds.Right := R.ReadInteger;
        Bounds.Bottom := R.ReadInteger;
        Rest := Copy(Data, R.Position + 1, MaxInt);
        Result := True;
      except
        Result := False;
      end;
    finally
      R.Free;
    end;
  finally
    S.Free;
  end;
end;

function U32(V: Integer): string;
begin
  SetLength(Result, 4);
  Move(V, Result[1], 4);
end;

function ShortStr(const S: string): string;
begin
  Result := Chr(Length(S)) + S;
end;

{ a template's extent as ReadBounds reads it }
function BoundsData(const Bounds: TRect): string;
var
  S: TStringStream;
  W: TWriter;
begin
  S := TStringStream.Create('');
  try
    W := TWriter.Create(S, 4096);
    try
      W.WriteInteger(Bounds.Left);
      W.WriteInteger(Bounds.Top);
      W.WriteInteger(Bounds.Right);
      W.WriteInteger(Bounds.Bottom);
    finally
      W.Free;
    end;
    Result := S.DataString;
  finally
    S.Free;
  end;
end;

{ the binary streams one after another (TPF0 ...) as a stream each - each read to its end as a
  component with what it contains -, and what follows them (Rest) }
function SplitStreams(const Data: string; out Rest: string): TTemplateStreams;
var
  Input: TStringStream;
  Scratch: TMemoryStream;
  P, N: Integer;
begin
  Result := nil;
  Input := TStringStream.Create(Data);
  Scratch := TMemoryStream.Create;
  try
    P := 0;
    while Copy(Data, P + 1, 4) = 'TPF0' do
    begin
      Input.Position := P;
      Scratch.Clear;
      try
        ObjectBinaryToText(Input, Scratch);
      except
        Break;
      end;
      N := Length(Result);
      SetLength(Result, N + 1);
      Result[N] := Copy(Data, P + 1, Input.Position - P);
      P := Input.Position;
    end;
    Rest := Copy(Data, P + 1, MaxInt);
  finally
    Scratch.Free;
    Input.Free;
  end;
end;

{ the class of a component's binary stream: after its signature and its prefix }
function StreamClassName(const Data: string): string;
var
  S: TStringStream;
  R: TReader;
  Flags: TFilerFlags;
  ChildPos: Integer;
begin
  S := TStringStream.Create(Data);
  try
    R := TReader.Create(S, 4096);
    try
      try
        R.ReadSignature;
        R.ReadPrefix(Flags, ChildPos);
        Result := R.ReadStr;
      except
        Result := '';
      end;
    finally
      R.Free;
    end;
  finally
    S.Free;
  end;
end;

constructor TCompTemplates.Create;
begin
  inherited Create;
  FItems := TList.Create;
end;

destructor TCompTemplates.Destroy;
var
  I: Integer;
begin
  for I := 0 to FItems.Count - 1 do TObject(FItems[I]).Free;
  FItems.Free;
  inherited Destroy;
end;

function TCompTemplates.Count: Integer;
begin
  Result := FItems.Count;
end;

function TCompTemplates.GetItem(Index: Integer): TCompTemplate;
begin
  Result := TCompTemplate(FItems[Index]);
end;

procedure TCompTemplates.Load;
var
  R: TDctReader;
  Size, Start, IconSize, DataSize, K: Integer;
  T: TCompTemplate;
  S, Rest: string;
  B: TRect;
begin
  for K := 0 to FItems.Count - 1 do TObject(FItems[K]).Free;
  FItems.Clear;
  if not FileExists(DelphiTemplatesFile) then Exit;
  R.Data := ReadFileU(DelphiTemplatesFile);
  if Copy(R.Data, 1, Length(TemplatesHeader)) <> TemplatesHeader then Exit;
  R.Pos := Length(TemplatesHeader) + Length(TemplatesVersion) + 1;
  while R.Pos <= Length(R.Data) do
  begin
    if not ReadU32(R, Size) or (Size <= 0) or (R.Pos + Size - 1 > Length(R.Data)) then Break;
    Start := R.Pos;
    T := TCompTemplate.Create;
    FItems.Add(T);
    T.Raw := Copy(R.Data, Start - 4, Size + 4);
    if ReadShort(R, S) then
    begin
      K := Pos('*', S);
      T.Kind := Copy(S, 1, K - 1);
      T.Name := Copy(S, K + 1, MaxInt);
    end;
    ReadShort(R, T.Page);
    if ReadU32(R, IconSize) then
    begin
      T.Icon := Copy(R.Data, R.Pos, IconSize);
      Inc(R.Pos, IconSize);
    end;
    if ReadU32(R, DataSize) and ReadBounds(Copy(R.Data, R.Pos, DataSize), B, Rest) then
    begin
      T.Bounds := B;
      T.Streams := SplitStreams(Rest, T.Trailer);
    end;
    if Length(T.Streams) > 0 then T.ClassName := StreamClassName(T.Streams[0]);
    R.Pos := Start + Size;
  end;
end;

procedure TCompTemplates.Save;
var
  S, Data, Rec, Kind: string;
  I, K: Integer;
  T: TCompTemplate;
begin
  S := TemplatesHeader + TemplatesVersion;
  for I := 0 to FItems.Count - 1 do
  begin
    T := Items[I];
    if T.Raw <> '' then
    begin
      S := S + T.Raw;
      Continue;
    end;
    Data := BoundsData(T.Bounds);
    for K := 0 to High(T.Streams) do Data := Data + T.Streams[K];
    if T.Trailer <> '' then Data := Data + T.Trailer else Data := Data + DefaultTrailer;
    Kind := T.Kind;
    if Kind = '' then Kind := VclTemplateKind;
    Rec := ShortStr(Kind + '*' + T.Name) + ShortStr(T.Page) + U32(Length(T.Icon)) + T.Icon +
      U32(Length(Data)) + Data + U32(0);
    S := S + U32(Length(Rec)) + Rec;
  end;
  { the safe save: a failure leaves the old file }
  WriteFileU(DelphiTemplatesFile, S);
end;
function TCompTemplates.Find(const Name: string): TCompTemplate;
var
  I: Integer;
begin
  for I := 0 to FItems.Count - 1 do
  begin
    Result := Items[I];
    if SameText(Result.Name, Name) then Exit;
  end;
  Result := nil;
end;

function TCompTemplates.Add(const Name: string): TCompTemplate;
begin
  Result := Find(Name);
  if Result = nil then
  begin
    Result := TCompTemplate.Create;
    Result.Name := Name;
    FItems.Add(Result);
  end;
end;

procedure TCompTemplates.Delete(T: TCompTemplate);
begin
  if FItems.Remove(T) >= 0 then T.Free;
end;

end.