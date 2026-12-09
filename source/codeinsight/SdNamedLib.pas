{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdNamedLib;

{ D6 Studio - a library of named items in the order the user keeps them: the keystroke macros (SdMacros) and the
  structural search patterns (SdStructSearch). The names are unique (Name, Name (2) ...; a new one Base N); the
  settings' section and a library file (an ini file of one section) hold them in one format - Count, then NameN and
  the item's own keys for each (1 based). A descendant says what an item is and reads and writes its keys. }

interface

uses
  SysUtils, Classes, IniFiles;

type
  TNamedItem = class
  public
    Name: string;
  end;

  TNamedLibrary = class
  private
    FList: TList;
    FSection, FBase: string;
    function GetItem(Index: Integer): TNamedItem;
  protected
    { an empty item of the library's kind }
    function NewItem: TNamedItem; virtual; abstract;
    { item N's own keys of Ini's Section into Item; False: it does not read (it is left out) }
    function ReadItem(Ini: TCustomIniFile; const Section: string; N: Integer; Item: TNamedItem): Boolean; virtual; abstract;
    procedure WriteItem(Ini: TCustomIniFile; const Section: string; N: Integer; Item: TNamedItem); virtual; abstract;
    { an item read from Ini at FileIndex (0 based) was added: its index in the list }
    procedure ItemRead(FileIndex, Index: Integer); virtual;
    { Ini's items added at the end, those that do not read left out: their number }
    function ReadItems(Ini: TCustomIniFile): Integer;
    { Items (TNamedItem) as the section, the section's other keys gone }
    procedure WriteItems(Ini: TCustomIniFile; Items: TList);
    property List: TList read FList;
  public
    constructor Create(const Section, NameBase: string);
    destructor Destroy; override;
    procedure Clear; virtual;
    function Count: Integer;
    function IndexOf(Item: TNamedItem): Integer;
    function IndexOfName(const Name: string): Integer;
    { Item put in at Index (clipped), its name made unique: its index }
    function Insert(Item: TNamedItem; Index: Integer): Integer;
    procedure Delete(Index: Integer); virtual;
    procedure Move(Index, NewIndex: Integer); virtual;
    { Base N, N one more than the highest such name }
    function NewName: string;
    { Name, or Name (2), (3) ... when another item (not Other) has it; an empty Name: NewName }
    function UniqueName(const Name: string; Other: TNamedItem = nil): string;
    { the settings: the items, those there before dropped }
    procedure Load(Ini: TCustomIniFile); virtual;
    procedure Save(Ini: TCustomIniFile); virtual;
    { a library file: its items added at the end (their number) / Items (TNamedItem) written to it }
    function ImportFile(const FileName: string): Integer;
    procedure ExportFile(const FileName: string; Items: TList);
    property Items[Index: Integer]: TNamedItem read GetItem; default;
    property Section: string read FSection;
  end;

{ a text of several lines as one ini value and back: \ as \\, a line break as \n }
function IniLines(const S: string): string;
function LinesOfIni(const S: string): string;

implementation

function IniLines(const S: string): string;
var
  I: Integer;
begin
  Result := '';
  I := 1;
  while I <= Length(S) do
  begin
    case S[I] of
      '\': Result := Result + '\\';
      #13:
        begin
          Result := Result + '\n';
          if (I < Length(S)) and (S[I + 1] = #10) then Inc(I);
        end;
      #10: Result := Result + '\n';
    else
      Result := Result + S[I];
    end;
    Inc(I);
  end;
end;

function LinesOfIni(const S: string): string;
var
  I: Integer;
begin
  Result := '';
  I := 1;
  while I <= Length(S) do
  begin
    if (S[I] = '\') and (I < Length(S)) then
    begin
      Inc(I);
      if S[I] = 'n' then Result := Result + #13#10 else Result := Result + S[I];
    end
    else
      Result := Result + S[I];
    Inc(I);
  end;
end;

constructor TNamedLibrary.Create(const Section, NameBase: string);
begin
  inherited Create;
  FList := TList.Create;
  FSection := Section;
  FBase := NameBase;
end;

destructor TNamedLibrary.Destroy;
begin
  Clear;
  FList.Free;
  inherited Destroy;
end;

procedure TNamedLibrary.Clear;
var
  I: Integer;
begin
  for I := 0 to FList.Count - 1 do TNamedItem(FList[I]).Free;
  FList.Clear;
end;

function TNamedLibrary.Count: Integer;
begin
  Result := FList.Count;
end;

function TNamedLibrary.GetItem(Index: Integer): TNamedItem;
begin
  Result := TNamedItem(FList[Index]);
end;

function TNamedLibrary.IndexOf(Item: TNamedItem): Integer;
begin
  Result := FList.IndexOf(Item);
end;

function TNamedLibrary.IndexOfName(const Name: string): Integer;
begin
  for Result := 0 to FList.Count - 1 do
    if SameText(Items[Result].Name, Name) then Exit;
  Result := -1;
end;

function TNamedLibrary.Insert(Item: TNamedItem; Index: Integer): Integer;
begin
  Item.Name := UniqueName(Item.Name, Item);
  if Index < 0 then Index := 0;
  if Index > FList.Count then Index := FList.Count;
  FList.Insert(Index, Item);
  Result := Index;
end;

procedure TNamedLibrary.Delete(Index: Integer);
begin
  Items[Index].Free;
  FList.Delete(Index);
end;

procedure TNamedLibrary.Move(Index, NewIndex: Integer);
begin
  FList.Move(Index, NewIndex);
end;

function TNamedLibrary.NewName: string;
var
  I, N, Top: Integer;
begin
  Top := 0;
  for I := 0 to FList.Count - 1 do
    if SameText(Copy(Items[I].Name, 1, Length(FBase)), FBase) then
    begin
      N := StrToIntDef(Copy(Items[I].Name, Length(FBase) + 1, MaxInt), 0);
      if N > Top then Top := N;
    end;
  Result := FBase + IntToStr(Top + 1);
end;

function TNamedLibrary.UniqueName(const Name: string; Other: TNamedItem): string;

  function Taken(const S: string): Boolean;
  var
    I: Integer;
  begin
    Result := False;
    for I := 0 to FList.Count - 1 do
      if (Items[I] <> Other) and SameText(Items[I].Name, S) then
      begin
        Result := True;
        Exit;
      end;
  end;

var
  Base: string;
  N: Integer;
begin
  Base := Trim(Name);
  if Base = '' then Base := NewName;
  Result := Base;
  N := 1;
  while Taken(Result) do
  begin
    Inc(N);
    Result := Format('%s (%d)', [Base, N]);
  end;
end;

procedure TNamedLibrary.ItemRead(FileIndex, Index: Integer);
begin
end;

function TNamedLibrary.ReadItems(Ini: TCustomIniFile): Integer;
var
  I: Integer;
  Item: TNamedItem;
begin
  Result := 0;
  for I := 1 to Ini.ReadInteger(FSection, 'Count', 0) do
  begin
    Item := NewItem;
    if not ReadItem(Ini, FSection, I, Item) then
    begin
      Item.Free;
      Continue;
    end;
    Item.Name := UniqueName(Ini.ReadString(FSection, 'Name' + IntToStr(I), ''));
    FList.Add(Item);
    ItemRead(I - 1, FList.Count - 1);
    Inc(Result);
  end;
end;

procedure TNamedLibrary.WriteItems(Ini: TCustomIniFile; Items: TList);
var
  I: Integer;
begin
  Ini.EraseSection(FSection);
  Ini.WriteInteger(FSection, 'Count', Items.Count);
  for I := 0 to Items.Count - 1 do
  begin
    Ini.WriteString(FSection, 'Name' + IntToStr(I + 1), TNamedItem(Items[I]).Name);
    WriteItem(Ini, FSection, I + 1, TNamedItem(Items[I]));
  end;
end;

procedure TNamedLibrary.Load(Ini: TCustomIniFile);
begin
  Clear;
  ReadItems(Ini);
end;

procedure TNamedLibrary.Save(Ini: TCustomIniFile);
begin
  WriteItems(Ini, FList);
end;

function TNamedLibrary.ImportFile(const FileName: string): Integer;
var
  Ini: TMemIniFile;
begin
  Ini := TMemIniFile.Create(FileName);
  try
    Result := ReadItems(Ini);
  finally
    Ini.Free;
  end;
end;

procedure TNamedLibrary.ExportFile(const FileName: string; Items: TList);
var
  Ini: TMemIniFile;
begin
  Ini := TMemIniFile.Create('');
  try
    WriteItems(Ini, Items);
    Ini.Rename(FileName, False);
    Ini.UpdateFile;
  finally
    Ini.Free;
  end;
end;

end.
