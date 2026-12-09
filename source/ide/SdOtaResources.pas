{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdOtaResources;

{ D6 Studio - a project's resource file in the Open Tools API: IOTAProjectResource, the 32-bit .res
  read into entries (IOTAResourceEntry), written back when it changed (each change through the API,
  and before a compile). The module manager keeps them: SdOtaModules. }

interface

uses
  Classes, ToolsAPI, SdOtaCore, SdFileNames, SdOtaModules;

type
  TSdOtaProjectResource = class;

  TSdOtaResEntry = class(TInterfacedObject, IOTAResourceEntry)
  private
    FOwner: TSdOtaProjectResource;     // the resource file keeps its entries: no reference back
    FTypeOrd, FNameOrd: Integer;       // -1: by name
    FTypeName, FNameName: string;
    FDataVersion, FVersion, FCharacteristics: Cardinal;
    FFlags, FLanguage: Word;
    FData: string;
  public
    { the entry of the same resource: its type, name and language }
    function SameResource(E: TSdOtaResEntry): Boolean;
    { E's header values and data (the file read again) }
    procedure TakeValues(E: TSdOtaResEntry);
    function GetResourceType: PChar;
    function GetResourceName: PChar;
    function Change(NewType, NewName: PChar): Boolean;
    function GetHeaderValue(HeaderValue: TOTAResHeaderValue; var Value: Integer): Boolean;
    function SetHeaderValue(HeaderValue: TOTAResHeaderValue; Value: Integer): Boolean;
    function GetData: Pointer;
    function GetDataSize: Integer;
    procedure SetDataSize(NewSize: Integer);
    function GetEntryHandle: TOTAHandle;
  end;

  TSdOtaProjectResource = class(TInterfacedObject, IOTAEditor, IOTAProjectResource, ISdResFile)
  private
    FProjectFile: string;
    FItems: TList;                     // the entries (TSdOtaResEntry) ...
    FEntries: TInterfaceList;          // ... and their references, in the same order
    FDiskBytes: string;                // the file as last read or written
    FStamp: TSdFileStamp;              // ... its time and size then: Sync reads it only when they change
    FBase: string;                     // the entries then, serialized (Dirty: they changed since)
    FCopy: Boolean;                    // a copy (CreateCopy): never read again, never written
    FUpdating: Integer;                // BeginUpdate's depth: Flush waits for the last EndUpdate
    function ResFile: string;
    function Dirty: Boolean;
    function WriteChanges: Boolean;
    function Serialize: string;
    procedure Parse(const Bytes: string);
    procedure Reparse(const Bytes: string);
    procedure ParseEntries(const Bytes: string; L: TList);
    procedure Sync;
    function Entry(Index: Integer): TSdOtaResEntry;
    { the first entry of the type and name - of the language, or of any (-1) }
    function IndexOfEntry(ResType, Name: PChar; Language: Integer): Integer;
    procedure AddEntry(E: TSdOtaResEntry);
    procedure ClearEntries;
  public
    constructor Create(const AProjectFile: string);
    { Source's entries as they are now (read again first when its file changed) }
    constructor CreateCopy(Source: TSdOtaProjectResource);
    destructor Destroy; override;
    procedure Flush;
    procedure Changed;
    { ISdResFile }
    function ResFileBytes: string;
    procedure BeginUpdate;
    procedure EndUpdate;
    { IOTAEditor }
    function AddNotifier(const ANotifier: IOTANotifier): Integer;
    function GetFileName: string;
    function GetModified: Boolean;
    function GetModule: IOTAModule;
    function MarkModified: Boolean;
    procedure RemoveNotifier(Index: Integer);
    procedure Show;
    { IOTAProjectResource }
    function GetEntryCount: Integer;
    function GetEntry(Index: Integer): IOTAResourceEntry;
    function GetEntryFromHandle(EntryHandle: TOTAHandle): IOTAResourceEntry;
    function FindEntry(ResType, Name: PChar): IOTAResourceEntry;
    procedure DeleteEntry(EntryHandle: TOTAHandle);
    function CreateEntry(ResType, Name: PChar; Flags, LanguageId: Word;
      DataVersion, Version, Characteristics: Integer): IOTAResourceEntry;
  end;

implementation

uses
  SysUtils, SdResImage;

{ ---------------------------------------------------------------- resources }

function TSdOtaResEntry.SameResource(E: TSdOtaResEntry): Boolean;
begin
  Result := (E.FTypeOrd = FTypeOrd) and (E.FNameOrd = FNameOrd) and SameText(E.FTypeName, FTypeName) and
    SameText(E.FNameName, FNameName) and (E.FLanguage = FLanguage);
end;

procedure TSdOtaResEntry.TakeValues(E: TSdOtaResEntry);
begin
  FDataVersion := E.FDataVersion;
  FVersion := E.FVersion;
  FCharacteristics := E.FCharacteristics;
  FFlags := E.FFlags;
  FData := E.FData;
end;

function TSdOtaResEntry.GetResourceType: PChar;
begin
  Result := ResIdPtr(FTypeOrd, FTypeName);
end;

function TSdOtaResEntry.GetResourceName: PChar;
begin
  Result := ResIdPtr(FNameOrd, FNameName);
end;

{ a type or name of the API: an ordinal (high word 0) or a string, which resource compilers
  keep in capitals }
procedure SetResId(P: PChar; var Ord: Integer; var Name: string);
begin
  SplitResId(P, Ord, Name);
  Name := UpperCase(Name);
end;

function SameResId(P: PChar; Ord: Integer; const Name: string): Boolean;
begin
  if Cardinal(P) shr 16 = 0 then Result := (Ord >= 0) and (Cardinal(P) = Cardinal(Ord))
  else Result := (Ord < 0) and SameText(StrPas(P), Name);
end;

function TSdOtaResEntry.Change(NewType, NewName: PChar): Boolean;
begin
  SetResId(NewType, FTypeOrd, FTypeName);
  SetResId(NewName, FNameOrd, FNameName);
  if FOwner <> nil then FOwner.Changed;
  Result := True;
end;

function TSdOtaResEntry.GetHeaderValue(HeaderValue: TOTAResHeaderValue; var Value: Integer): Boolean;
begin
  Result := True;
  case HeaderValue of
    hvFlags: Value := FFlags;
    hvLanguage: Value := FLanguage;
    hvDataVersion: Value := FDataVersion;
    hvVersion: Value := FVersion;
    hvCharacteristics: Value := FCharacteristics;
  else
    Result := False;
  end;
end;

function TSdOtaResEntry.SetHeaderValue(HeaderValue: TOTAResHeaderValue; Value: Integer): Boolean;
begin
  Result := True;
  case HeaderValue of
    hvFlags: FFlags := Value;
    hvLanguage: FLanguage := Value;
    hvDataVersion: FDataVersion := Value;
    hvVersion: FVersion := Value;
    hvCharacteristics: FCharacteristics := Value;
  else
    Result := False;
  end;
  if Result and (FOwner <> nil) then FOwner.Changed;
end;

function TSdOtaResEntry.GetData: Pointer;
begin
  if FData = '' then
  begin
    Result := nil;
    Exit;
  end;
  UniqueString(FData);
  Result := Pointer(FData);
end;

function TSdOtaResEntry.GetDataSize: Integer;
begin
  Result := Length(FData);
end;

procedure TSdOtaResEntry.SetDataSize(NewSize: Integer);
var
  Old: Integer;
begin
  if NewSize < 0 then NewSize := 0;
  Old := Length(FData);
  SetLength(FData, NewSize);
  if NewSize > Old then FillChar(FData[Old + 1], NewSize - Old, 0);
  if FOwner <> nil then FOwner.Changed;
end;

function TSdOtaResEntry.GetEntryHandle: TOTAHandle;
begin
  Result := Pointer(Self);
end;

constructor TSdOtaProjectResource.Create(const AProjectFile: string);
begin
  inherited Create;
  FProjectFile := AProjectFile;
  FItems := TList.Create;
  FEntries := TInterfaceList.Create;
  FDiskBytes := '';
  FStamp := FileStampU(ResFile);
  if FStamp.Exists then
    try
      FDiskBytes := ReadFileU(ResFile);
      Parse(FDiskBytes);
    except
      on E: Exception do OtaError(E, 'reading ' + ResFile);
    end;
  FBase := Serialize;
end;

constructor TSdOtaProjectResource.CreateCopy(Source: TSdOtaProjectResource);
begin
  inherited Create;
  FProjectFile := Source.FProjectFile;
  FItems := TList.Create;
  FEntries := TInterfaceList.Create;
  FCopy := True;
  Source.Sync;
  Parse(Source.Serialize);
  FBase := Serialize;
end;

destructor TSdOtaProjectResource.Destroy;
begin
  ClearEntries;
  FEntries.Free;
  FItems.Free;
  inherited;
end;

function TSdOtaProjectResource.ResFile: string;
begin
  Result := ChangeFileExt(FProjectFile, '.res');
end;

function TSdOtaProjectResource.Entry(Index: Integer): TSdOtaResEntry;
begin
  Result := TSdOtaResEntry(FItems[Index]);
end;

procedure TSdOtaProjectResource.AddEntry(E: TSdOtaResEntry);
begin
  E.FOwner := Self;
  FItems.Add(E);
  FEntries.Add(IOTAResourceEntry(E));
end;

{ the entries an expert still holds answer on their own (no owner to write to) }
procedure TSdOtaProjectResource.ClearEntries;
var
  I: Integer;
begin
  for I := 0 to FItems.Count - 1 do Entry(I).FOwner := nil;
  FItems.Clear;
  FEntries.Clear;
end;

procedure TSdOtaProjectResource.Parse(const Bytes: string);
var
  L: TList;
  I: Integer;
begin
  ClearEntries;
  L := TList.Create;
  try
    ParseEntries(Bytes, L);
    for I := 0 to L.Count - 1 do AddEntry(TSdOtaResEntry(L[I]));
  finally
    L.Free;
  end;
end;

{ The file read again (Sync): an entry an expert holds stays the entry of its resource - the one of
  the same type, name and language takes the file's values -, the others are made, the ones the
  file has no more let go (they answer on their own). }
procedure TSdOtaProjectResource.Reparse(const Bytes: string);
var
  L: TList;
  I, J: Integer;
  N, O: TSdOtaResEntry;
  Old: TList;
  Hold: TInterfaceList;
begin
  L := TList.Create;
  Old := TList.Create;
  { the old entries' references, until the new list has the ones that stay }
  Hold := TInterfaceList.Create;
  try
    ParseEntries(Bytes, L);
    Old.Assign(FItems);
    for I := 0 to FEntries.Count - 1 do Hold.Add(FEntries[I]);
    FItems.Clear;
    FEntries.Clear;
    for I := 0 to L.Count - 1 do
    begin
      N := TSdOtaResEntry(L[I]);
      O := nil;
      for J := 0 to Old.Count - 1 do
        if (Old[J] <> nil) and TSdOtaResEntry(Old[J]).SameResource(N) then
        begin
          O := TSdOtaResEntry(Old[J]);
          Old[J] := nil;
          Break;
        end;
      if O <> nil then
      begin
        O.TakeValues(N);
        L[I] := O;
        N.Free;
      end;
      AddEntry(TSdOtaResEntry(L[I]));
    end;
    for J := 0 to Old.Count - 1 do
      if Old[J] <> nil then TSdOtaResEntry(Old[J]).FOwner := nil;
  finally
    Hold.Free;
    Old.Free;
    L.Free;
  end;
end;

{ the entries of a .res file's bytes into L (made, not added) }
procedure TSdOtaProjectResource.ParseEntries(const Bytes: string; L: TList);
var
  P, Start, Q: Integer;
  DataSize, HeaderSize, Rest: Cardinal;
  E: TSdOtaResEntry;
  TOrd, NOrd: Integer;
  TName, NName: string;
begin
  P := 1;
  while P + 8 <= Length(Bytes) do
  begin
    Start := P;
    DataSize := GetD(Bytes, P);
    HeaderSize := GetD(Bytes, P + 4);
    { the sizes as they are (unsigned): a damaged file stops the reading, it never runs backwards;
      a last entry cut short keeps what is there }
    Rest := Cardinal(Length(Bytes) - Start + 1);
    if (HeaderSize < 16) or (HeaderSize > Rest) then Break;
    if DataSize > Rest - HeaderSize then DataSize := Rest - HeaderSize;
    Q := P + 8;
    ReadResId(Bytes, Q, TOrd, TName);
    ReadResId(Bytes, Q, NOrd, NName);
    { the empty entry that starts a 32-bit resource file }
    if not ((DataSize = 0) and (TOrd = 0) and (NOrd = 0)) then
    begin
      E := TSdOtaResEntry.Create;
      E.FTypeOrd := TOrd;
      E.FTypeName := TName;
      E.FNameOrd := NOrd;
      E.FNameName := NName;
      Q := Start + Integer(HeaderSize) - 16;
      E.FDataVersion := GetD(Bytes, Q);
      E.FFlags := GetW(Bytes, Q + 4);
      E.FLanguage := GetW(Bytes, Q + 6);
      E.FVersion := GetD(Bytes, Q + 8);
      E.FCharacteristics := GetD(Bytes, Q + 12);
      E.FData := Copy(Bytes, Start + Integer(HeaderSize), DataSize);
      L.Add(E);
    end;
    P := Start + Integer(HeaderSize) + Integer(DataSize);
    P := Start + (((P - Start) + 3) and not 3);
  end;
end;

function TSdOtaProjectResource.Serialize: string;
var
  I: Integer;
  E: TSdOtaResEntry;
  Ids, H: string;
begin
  { the empty entry first }
  Result := DWordStr(0) + DWordStr(32) + WordStr($FFFF) + WordStr(0) + WordStr($FFFF) +
    WordStr(0) + StringOfChar(#0, 16);
  for I := 0 to FItems.Count - 1 do
  begin
    E := Entry(I);
    Ids := ResIdBytes(E.FTypeOrd, E.FTypeName) + ResIdBytes(E.FNameOrd, E.FNameName);
    while (8 + Length(Ids)) mod 4 <> 0 do Ids := Ids + #0;
    H := Ids + DWordStr(E.FDataVersion) + WordStr(E.FFlags) + WordStr(E.FLanguage) +
      DWordStr(E.FVersion) + DWordStr(E.FCharacteristics);
    Result := Result + DWordStr(Length(E.FData)) + DWordStr(8 + Length(H)) + H + E.FData;
    while Length(Result) mod 4 <> 0 do Result := Result + #0;
  end;
end;

{ the file changed on the disk (the compiler's .res, the IDE's manifest) and nothing was changed
  here: read again. Every entry the API gives asks first - the file is read only when its time
  or size is not what it was }
procedure TSdOtaProjectResource.Sync;
var
  Disk: string;
  Stamp: TSdFileStamp;
begin
  { in an update the entries are being changed: the file is not looked at for each of them }
  if FCopy or (FUpdating > 0) then Exit;
  Stamp := FileStampU(ResFile);
  if not Stamp.Exists or SameFileStamp(Stamp, FStamp) then Exit;
  try
    Disk := ReadFileU(ResFile);
  except
    Exit;
  end;
  FStamp := Stamp;
  if Disk = FDiskBytes then Exit;
  FDiskBytes := Disk;
  { changes made here and not written yet (an entry's data changed through GetData) win: the next
    Flush writes them over the new file }
  if Dirty then Exit;
  Reparse(Disk);
  FBase := Serialize;
end;

function TSdOtaProjectResource.Dirty: Boolean;
begin
  Result := Serialize <> FBase;
end;

{ the entries into the file when they changed (True: the file was written) }
function TSdOtaProjectResource.WriteChanges: Boolean;
var
  S: string;
begin
  Result := False;
  if FUpdating > 0 then Exit;
  S := Serialize;
  if S = FBase then Exit;                // not Dirty: that would serialize the entries twice
  { a copy's changes count as written: they are its own }
  if FCopy then
  begin
    FBase := S;
    Exit;
  end;
  try
    WriteFileU(ResFile, S);
    FDiskBytes := S;
    FBase := S;
    FStamp := FileStampU(ResFile);
    Result := True;
  except
    on E: Exception do OtaError(E, 'writing ' + ResFile);
  end;
end;

{ the changes written (a save of the project, a compile, its close): the IDE's views of the file
  follow. The IDE's own commands change the entries between BeginUpdate and EndUpdate, which
  writes them without this - the command shows its result itself. }
procedure TSdOtaProjectResource.Flush;
begin
  if WriteChanges and (OtaHost <> nil) then OtaHost.ResourcesWritten(ResFile);
end;

{ a change made through the interfaces: kept until the project is saved or compiled (Delphi's);
  the IDE's views show the entries as they are now }
procedure TSdOtaProjectResource.Changed;
begin
  if (FUpdating = 0) and (OtaHost <> nil) then OtaHost.ResourcesWritten(ResFile);
end;

function TSdOtaProjectResource.ResFileBytes: string;
begin
  Result := Serialize;
end;

procedure TSdOtaProjectResource.BeginUpdate;
begin
  if FUpdating = 0 then Sync;            // the file as it is now, before the changes
  Inc(FUpdating);
end;

procedure TSdOtaProjectResource.EndUpdate;
begin
  if FUpdating > 0 then Dec(FUpdating);
  if FUpdating = 0 then WriteChanges;
end;

function TSdOtaProjectResource.AddNotifier(const ANotifier: IOTANotifier): Integer;
begin
  Result := -1;
end;

function TSdOtaProjectResource.GetFileName: string;
begin
  Result := ResFile;
end;

function TSdOtaProjectResource.GetModified: Boolean;
begin
  Result := Dirty;
end;

function TSdOtaProjectResource.GetModule: IOTAModule;
begin
  Result := OtaModules.ModuleIntf(FProjectFile);
end;

function TSdOtaProjectResource.MarkModified: Boolean;
begin
  Changed;
  Result := True;
end;

procedure TSdOtaProjectResource.RemoveNotifier(Index: Integer);
begin
end;

procedure TSdOtaProjectResource.Show;
begin
end;

function TSdOtaProjectResource.GetEntryCount: Integer;
begin
  Sync;
  Result := FEntries.Count;
end;

function TSdOtaProjectResource.GetEntry(Index: Integer): IOTAResourceEntry;
begin
  Sync;
  if (Index < 0) or (Index >= FEntries.Count) then Result := nil
  else Result := IOTAResourceEntry(FEntries[Index]);
end;

function TSdOtaProjectResource.GetEntryFromHandle(EntryHandle: TOTAHandle): IOTAResourceEntry;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to FItems.Count - 1 do
    if Pointer(Entry(I)) = EntryHandle then
    begin
      Result := IOTAResourceEntry(FEntries[I]);
      Exit;
    end;
end;

function TSdOtaProjectResource.IndexOfEntry(ResType, Name: PChar; Language: Integer): Integer;
var
  I: Integer;
  E: TSdOtaResEntry;
begin
  Sync;
  Result := -1;
  for I := 0 to FItems.Count - 1 do
  begin
    E := Entry(I);
    if ((Language < 0) or (E.FLanguage = Language)) and SameResId(ResType, E.FTypeOrd, E.FTypeName) and
      SameResId(Name, E.FNameOrd, E.FNameName) then
    begin
      Result := I;
      Exit;
    end;
  end;
end;

function TSdOtaProjectResource.FindEntry(ResType, Name: PChar): IOTAResourceEntry;
var
  I: Integer;
begin
  I := IndexOfEntry(ResType, Name, -1);
  if I >= 0 then Result := IOTAResourceEntry(FEntries[I]) else Result := nil;
end;

procedure TSdOtaProjectResource.DeleteEntry(EntryHandle: TOTAHandle);
var
  I: Integer;
begin
  for I := FItems.Count - 1 downto 0 do
    if Pointer(Entry(I)) = EntryHandle then
    begin
      Entry(I).FOwner := nil;
      FItems.Delete(I);
      FEntries.Delete(I);
      Changed;
      Exit;
    end;
end;

function TSdOtaProjectResource.CreateEntry(ResType, Name: PChar; Flags, LanguageId: Word;
  DataVersion, Version, Characteristics: Integer): IOTAResourceEntry;
var
  E: TSdOtaResEntry;
begin
  Result := nil;
  { a file holds a type and name once per language (a string table in two languages) }
  if IndexOfEntry(ResType, Name, LanguageId) >= 0 then Exit;
  E := TSdOtaResEntry.Create;
  SetResId(ResType, E.FTypeOrd, E.FTypeName);
  SetResId(Name, E.FNameOrd, E.FNameName);
  E.FFlags := Flags;
  E.FLanguage := LanguageId;
  E.FDataVersion := DataVersion;
  E.FVersion := Version;
  E.FCharacteristics := Characteristics;
  AddEntry(E);
  Result := E;
  Changed;
end;

end.
