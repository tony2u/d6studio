{**********************************************************}
{                                                          }
{     D7 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit SdUnitIndex;

{ D7 Studio - the index of the units on the paths for code completion: every Pascal unit code insight
  finds from a file (the project's, the search and library paths', Delphi's own sources:
  TCodeInsight.PathUnits) with the types, routines and constants of its interface as completion items
  (TCodeInsight.UnitItems). Read in steps (Step: as much as a budget of time allows), each unit again
  only when its stamp changed (an open page's text, the file's age: TLensStampFunc, as Code Lens's);
  a pass (Sweep) walks every unit once. Lookup gives the items of the units a text does not use whose
  names begin with a prefix, each with its unit (TCIItem.UseUnit) - what completion offers to add to
  the uses clause. }

interface

uses
  SdCompat,
  Classes, SdCodeInsight, SdCodeLens;

type
  TUnitIndex = class
  private
    FCI: TCodeInsight;
    FEntries: TStringList;       // the units' files normalized, sorted; Objects: TUnitIndexEntry
    FFiles: TStringList;         // the pass's units, 'Name=File' (nil: no pass running)
    FNext: Integer;              // ... the next one to look at
    FFromFile: string;           // ... seen from this file
  public
    OnStamp: TLensStampFunc;
    constructor Create(CI: TCodeInsight);
    destructor Destroy; override;
    { everything forgotten (code insight's paths or project changed) }
    procedure Clear;
    { a new pass over the units on the paths seen from FromFile (one that runs from the same file goes on) }
    procedure Sweep(const FromFile: string);
    { the pass, as far as Budget ms allow (one unit at least); True: no pass is running any more }
    function Step(Budget: Cardinal): Boolean;
    function Busy: Boolean;
    { into List, the items of the units indexed whose names begin with Prefix (any case), but those of the units
      in Used (sorted: the text's own and those it uses), each with UseUnit its unit }
    procedure Lookup(const Prefix: string; Used: TStrings; List: TCIItemList);
    { the state as text (the test mode's state dump): 'units=N names=N pass=next/count from=file' }
    function DebugText: string;
  end;

implementation

uses
  Windows, SysUtils;

type
  TUnitIndexEntry = class
  public
    Stamp: string;
    UnitName: string;
    Items: TCIItemList;
    destructor Destroy; override;
  end;

destructor TUnitIndexEntry.Destroy;
begin
  Items.Free;
  inherited Destroy;
end;

constructor TUnitIndex.Create(CI: TCodeInsight);
begin
  inherited Create;
  FCI := CI;
  FEntries := TStringList.Create;
  FEntries.Sorted := True;
end;

destructor TUnitIndex.Destroy;
begin
  Clear;
  FEntries.Free;
  inherited Destroy;
end;

procedure TUnitIndex.Clear;
var
  I: Integer;
begin
  for I := 0 to FEntries.Count - 1 do FEntries.Objects[I].Free;
  FEntries.Clear;
  FreeAndNil(FFiles);
  FFromFile := '';
end;

procedure TUnitIndex.Sweep(const FromFile: string);
begin
  if (FFiles <> nil) and SameText(FromFile, FFromFile) then Exit;
  FreeAndNil(FFiles);
  FFromFile := FromFile;
  FNext := 0;
  FFiles := TStringList.Create;
  FCI.PathUnits(FromFile, FFiles);
end;

function TUnitIndex.Busy: Boolean;
begin
  Result := FFiles <> nil;
end;

function TUnitIndex.Step(Budget: Cardinal): Boolean;
var
  T0: Cardinal;
  F, Key, Stamp: string;
  I: Integer;
  E: TUnitIndexEntry;
  First: Boolean;
begin
  T0 := GetTickCount;
  First := True;
  while (FFiles <> nil) and (FNext < FFiles.Count) and (First or (GetTickCount - T0 < Budget)) do
  begin
    F := ValueFromIndex(FFiles, FNext);
    Inc(FNext);
    First := False;
    Key := NormName(F);
    if Assigned(OnStamp) then Stamp := OnStamp(F) else Stamp := '';
    if FEntries.Find(Key, I) then
    begin
      E := TUnitIndexEntry(FEntries.Objects[I]);
      if E.Stamp = Stamp then Continue;
      E.Items.Clear;
    end
    else
    begin
      E := TUnitIndexEntry.Create;
      E.Items := TCIItemList.Create;
      FEntries.AddObject(Key, E);
    end;
    E.Stamp := Stamp;
    E.UnitName := FFiles.Names[FNext - 1];
    if not FCI.UnitItems(F, E.Items) then E.Items.Clear;
  end;
  if (FFiles <> nil) and (FNext >= FFiles.Count) then FreeAndNil(FFiles);
  Result := FFiles = nil;
end;

procedure TUnitIndex.Lookup(const Prefix: string; Used: TStrings; List: TCIItemList);
var
  I, J, N: Integer;
  E: TUnitIndexEntry;
  It: PCIItem;
begin
  N := Length(Prefix);
  if N = 0 then Exit;
  for I := 0 to FEntries.Count - 1 do
  begin
    E := TUnitIndexEntry(FEntries.Objects[I]);
    if (E.Items.Count = 0) or (Used.IndexOf(E.UnitName) >= 0) then Continue;
    for J := 0 to E.Items.Count - 1 do
      if (Length(E.Items[J]^.Name) >= N) and (StrLIComp(PChar(E.Items[J]^.Name), PChar(Prefix), N) = 0) then
      begin
        It := List.Add;
        It^ := E.Items[J]^;
        It^.UseUnit := E.UnitName;
      end;
  end;
end;

function TUnitIndex.DebugText: string;
var
  I, N: Integer;
begin
  N := 0;
  for I := 0 to FEntries.Count - 1 do Inc(N, TUnitIndexEntry(FEntries.Objects[I]).Items.Count);
  Result := Format('units=%d names=%d', [FEntries.Count, N]);
  if FFiles <> nil then Result := Result + Format(' pass=%d/%d', [FNext, FFiles.Count]);
  Result := Result + ' from=' + ExtractFileName(FFromFile);
end;

end.
