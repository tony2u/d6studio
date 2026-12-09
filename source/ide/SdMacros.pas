{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdMacros;

{ D6 Studio - the macro library: keystroke macros (SdOtaRecord's records) kept by name, in the
  order the Macro Library view shows them. A recording of the IDE's macro that ends with keys is
  added at the top; the current one is the macro Shift+Ctrl+P plays.

  * The settings ([Macros] of D6Studio.ini) and macro files (*.d6macros) hold them in one format:
    Count, then NameN and KeysN for each (1 based) - KeysN the record in the Open Tools API's stream
    format (IOTARecord.WriteToStream: 'TPOR', the items, 0) as hexadecimal digits -, and in the
    settings Current, the index of the current macro (-1 none), Times and ToEnd, what Play Macro
    Repeatedly was last asked. A macro whose keys do not read is left out.
  * MacroText: what a macro does, for the view - typed text in quotes, keys by their names (Ctrl+C,
    Enter), commands by their names in brackets. }

interface

uses
  SysUtils, Classes, IniFiles, ActiveX, Menus, ToolsAPI, SdOtaRecord, SdNamedLib;

const
  MacroSection = 'Macros';            // the section of D6Studio.ini and of a macro file
  MacroFileExt = '.d6macros';
  MacroFileFilter = 'D6 Studio macros (*.d6macros)|*.d6macros|Any file (*.*)|*.*';

type
  TSdMacro = class(TNamedItem)
  private
    FRec: IOTARecord;
    function GetItems: TSdOtaRecord;
  public
    constructor Create(const AName: string);
    property Rec: IOTARecord read FRec;              // the macro's own record
    property Items: TSdOtaRecord read GetItems;
  end;

  { the macros (SdNamedLib's library: names, order, the settings and macro files) and the current one, which Add,
    Delete and Move keep by itself, not by its index }
  TSdMacroLibrary = class(TNamedLibrary)
  private
    FCurrent, FTimes: Integer;
    FToEnd: Boolean;
    FLoadCurrent: Integer;           // while the settings are read: the index of the current macro there
    function GetMacro(Index: Integer): TSdMacro;
  protected
    function NewItem: TNamedItem; override;
    function ReadItem(Ini: TCustomIniFile; const Section: string; N: Integer; Item: TNamedItem): Boolean; override;
    procedure WriteItem(Ini: TCustomIniFile; const Section: string; N: Integer; Item: TNamedItem); override;
    procedure ItemRead(FileIndex, Index: Integer); override;
  public
    constructor Create;
    procedure Clear; override;
    { the current macro (nil: none) }
    function CurrentMacro: TSdMacro;
    { a copy of Rec's items under Name (made unique) at Index (clipped); its index }
    function Add(const Name: string; const Rec: IOTARecord; Index: Integer): Integer;
    procedure Delete(Index: Integer); override;
    procedure Move(Index, NewIndex: Integer); override;
    { the settings: the macros and the current one, those there before dropped }
    procedure Load(Ini: TCustomIniFile); override;
    procedure Save(Ini: TCustomIniFile); override;
    property Macros[Index: Integer]: TSdMacro read GetMacro; default;
    property Current: Integer read FCurrent write FCurrent;
    { Play Macro Repeatedly: the number of times, until the end of the file }
    property Times: Integer read FTimes write FTimes;
    property ToEnd: Boolean read FToEnd write FToEnd;
  end;

{ what a record does, in one line of at most MaxLen characters }
function MacroText(R: TSdOtaRecord; MaxLen: Integer = 200): string;

implementation

{ ---------------------------------------------------------------- TSdMacro }

constructor TSdMacro.Create(const AName: string);
begin
  inherited Create;
  Name := AName;
  FRec := TSdOtaRecord.Create;
end;

function TSdMacro.GetItems: TSdOtaRecord;
begin
  Result := OwnRecord(FRec);
end;

{ ---------------------------------------------------------------- the format }

{ the adapter is held by a variable: an object made in the call and passed as a const interface
  would never be released }
function RecordToHex(R: IOTARecord): string;
var
  M: TMemoryStream;
  S: IStream;
begin
  M := TMemoryStream.Create;
  try
    S := TStreamAdapter.Create(M, soReference);
    R.WriteToStream(S);
    S := nil;
    SetLength(Result, M.Size * 2);
    if M.Size > 0 then BinToHex(PChar(M.Memory), PChar(Result), M.Size);
  finally
    M.Free;
  end;
end;

{ False: not an even number of hexadecimal digits, or not a record }
function HexToRecord(const Hex: string; R: IOTARecord): Boolean;
var
  M: TMemoryStream;
  S: IStream;
  N: Integer;
begin
  Result := False;
  if (Hex = '') or Odd(Length(Hex)) then Exit;
  M := TMemoryStream.Create;
  try
    M.Size := Length(Hex) div 2;
    N := HexToBin(PChar(Hex), PChar(M.Memory), M.Size);
    if N <> M.Size then Exit;
    S := TStreamAdapter.Create(M, soReference);
    try
      R.ReadFromStream(S);
      Result := True;
    except
      on Exception do R.Clear;
    end;
    S := nil;
  finally
    M.Free;
  end;
end;

function MacroText(R: TSdOtaRecord; MaxLen: Integer): string;
var
  I: Integer;
  It: TSdMacroItem;
  Typed: string;

  procedure Put(const S: string);
  begin
    if Result <> '' then Result := Result + ' ';
    Result := Result + S;
  end;

  procedure EndTyped;
  begin
    if Typed <> '' then Put('"' + Typed + '"');
    Typed := '';
  end;

begin
  Result := '';
  Typed := '';
  if R = nil then Exit;
  for I := 0 to R.Count - 1 do
  begin
    It := R.Items[I];
    if It.IsCommand then
    begin
      EndTyped;
      Put('[' + It.Command + ']');
    end
    { a typed character: no flags in the high word, not a control character }
    else if (It.Code and Integer($FFFF0000) = 0) and (It.Code and $FF >= 32) then
      Typed := Typed + Char(It.Code and $FF)
    else
    begin
      EndTyped;
      Put(ShortCutToText(KeyCodeToShortCut(It.Code)));
    end;
    if Length(Result) + Length(Typed) > MaxLen then Break;
  end;
  EndTyped;
  if Length(Result) > MaxLen then Result := Copy(Result, 1, MaxLen - 3) + '...';
end;

{ ---------------------------------------------------------------- TSdMacroLibrary }

constructor TSdMacroLibrary.Create;
begin
  inherited Create(MacroSection, 'Macro ');
  FCurrent := -1;
  FLoadCurrent := -1;
  FTimes := 1;
end;

procedure TSdMacroLibrary.Clear;
begin
  inherited Clear;
  FCurrent := -1;
end;

function TSdMacroLibrary.GetMacro(Index: Integer): TSdMacro;
begin
  Result := TSdMacro(Items[Index]);
end;

function TSdMacroLibrary.NewItem: TNamedItem;
begin
  Result := TSdMacro.Create('');
end;

{ a macro whose keys do not read, or that has none, is left out }
function TSdMacroLibrary.ReadItem(Ini: TCustomIniFile; const Section: string; N: Integer; Item: TNamedItem): Boolean;
begin
  Result := HexToRecord(Ini.ReadString(Section, 'Keys' + IntToStr(N), ''), TSdMacro(Item).Rec) and
    (TSdMacro(Item).Items.Count > 0);
end;

procedure TSdMacroLibrary.WriteItem(Ini: TCustomIniFile; const Section: string; N: Integer; Item: TNamedItem);
begin
  Ini.WriteString(Section, 'Keys' + IntToStr(N), RecordToHex(TSdMacro(Item).Rec));
end;

procedure TSdMacroLibrary.ItemRead(FileIndex, Index: Integer);
begin
  if FileIndex = FLoadCurrent then FCurrent := Index;
end;

function TSdMacroLibrary.CurrentMacro: TSdMacro;
begin
  if FCurrent >= 0 then Result := Macros[FCurrent] else Result := nil;
end;

function TSdMacroLibrary.Add(const Name: string; const Rec: IOTARecord; Index: Integer): Integer;
var
  M, Cur: TSdMacro;
begin
  M := TSdMacro.Create(Name);
  M.Rec.Append(Rec);
  Cur := CurrentMacro;
  Result := Insert(M, Index);
  FCurrent := IndexOf(Cur);
end;

procedure TSdMacroLibrary.Delete(Index: Integer);
var
  Cur: TSdMacro;
begin
  Cur := CurrentMacro;
  if Index = FCurrent then Cur := nil;
  inherited Delete(Index);
  FCurrent := IndexOf(Cur);
end;

procedure TSdMacroLibrary.Move(Index, NewIndex: Integer);
var
  Cur: TSdMacro;
begin
  Cur := CurrentMacro;
  inherited Move(Index, NewIndex);
  FCurrent := IndexOf(Cur);
end;

procedure TSdMacroLibrary.Load(Ini: TCustomIniFile);
begin
  Clear;
  FTimes := Ini.ReadInteger(MacroSection, 'Times', 1);
  FToEnd := Ini.ReadBool(MacroSection, 'ToEnd', False);
  FLoadCurrent := Ini.ReadInteger(MacroSection, 'Current', -1);
  try
    ReadItems(Ini);
  finally
    FLoadCurrent := -1;
  end;
end;

procedure TSdMacroLibrary.Save(Ini: TCustomIniFile);
begin
  inherited Save(Ini);
  Ini.WriteInteger(MacroSection, 'Current', FCurrent);
  Ini.WriteInteger(MacroSection, 'Times', FTimes);
  Ini.WriteBool(MacroSection, 'ToEnd', FToEnd);
end;

end.
