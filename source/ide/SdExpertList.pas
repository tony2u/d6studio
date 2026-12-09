{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdExpertList;

{ D6 Studio - Environment Options | Experts: Delphi 6's DLL experts, which D6 Studio shares
  (SdSettings.ReadExpertList), in a list with check boxes - a checked one loads at the start, the
  others are kept in Disabled Experts -, their file and their state; Add (a DLL of the file dialog or
  dropped on the list; refused when it cannot be an expert: SdOtaServices.ExpertDllProblem), Remove
  (the entry, never the file), Move Up / Move Down (the order they load in). Save writes the list
  when it changed (WriteExpertList). A change counts from the next start: a loaded DLL stays loaded
  (TAppBuilder.ShowOptions offers a restart when the list changed). }

interface

uses
  SdCompat,
  Windows, SysUtils, Classes, Controls, Forms, ComCtrls, ActnList;

type
  TSdExpertList = class
  private
    FList: TListView;
    FUp, FDown: TAction;
    FFilling: Boolean;      // the list being filled or rows swapped: no change counted
    FChanged: Boolean;      // Save writes the list
    function AddRow(const Name, FileName: string; Flags: Integer): TListItem;
    procedure ShowState(Item: TListItem);
    procedure SelectRow(Row: TListItem);
    function Box(const Text: string; Flags: UINT): Integer;
    procedure AddFiles(Files: TStrings);
    procedure AddExecute(Sender: TObject);
    procedure RemoveExecute(Sender: TObject);
    procedure MoveExecute(Sender: TObject);
    procedure SelectedUpdate(Sender: TObject);
    procedure ListChange(Sender: TObject; Item: TListItem; Change: TItemChange);
    procedure FilesDropped(Control: TControl; Files: TStrings);
  public
    { the list (a report view with check boxes: name, file, state) and the page's actions: their
      handlers are set here }
    constructor Create(AList: TListView; AAdd, ARemove, AUp, ADown: TAction);
    { the list filled from Delphi 6's keys }
    procedure Fill;
    { ... written back, when it changed }
    procedure Save;
  end;

implementation

uses
  SdSettings, SdDelphiDir, SdOtaServices, SdDialogs;

const
  { the columns after the name }
  ColFile = 0;
  ColState = 1;

constructor TSdExpertList.Create(AList: TListView; AAdd, ARemove, AUp, ADown: TAction);
begin
  inherited Create;
  FList := AList;
  FUp := AUp;
  FDown := ADown;
  AAdd.OnExecute := AddExecute;
  ARemove.OnExecute := RemoveExecute;
  ARemove.OnUpdate := SelectedUpdate;
  AUp.OnExecute := MoveExecute;
  AUp.OnUpdate := SelectedUpdate;
  ADown.OnExecute := MoveExecute;
  ADown.OnUpdate := SelectedUpdate;
  FList.OnChange := ListChange;
  AcceptFileDrops(FList, FilesDropped);
end;

{ a row: its check box the entry's ExpertEnabled, its Data the entry's flags - ExpertEnabled there
  as the box was last seen (ListChange), ExpertWizard }
function TSdExpertList.AddRow(const Name, FileName: string; Flags: Integer): TListItem;
begin
  Result := FList.Items.Add;
  Result.Caption := Name;
  Result.SubItems.Add(FileName);
  Result.SubItems.Add('');
  Result.Data := Pointer(Flags);
  Result.Checked := Flags and ExpertEnabled <> 0;
  ShowState(Result);
end;

{ what the row's expert does now and at the next start: one that failed at this start says so }
procedure TSdExpertList.ShowState(Item: TListItem);
var
  F, S: string;
  Current: TDllExpertState;
begin
  F := ExpandDelphiMacros(Item.SubItems[ColFile]);
  Current := OtaDllExpertState(F);
  if not FileExists(F) then S := 'File missing'
  else if Item.Checked and (Current = desLoaded) then S := 'Loaded'
  else if Item.Checked and (Current = desFailed) then S := 'Failed to load (see error.log)'
  else if Item.Checked then S := 'Loads at the next start'
  else if Current = desLoaded then S := 'Not loaded at the next start'
  else S := 'Disabled';
  Item.SubItems[ColState] := S;
end;

procedure TSdExpertList.Fill;
var
  L: TStringList;
  I: Integer;
begin
  L := TStringList.Create;
  FFilling := True;
  FList.Items.BeginUpdate;
  try
    FList.Items.Clear;
    ReadExpertList(L);
    for I := 0 to L.Count - 1 do AddRow(L.Names[I], ValueFromIndex(L, I), Integer(L.Objects[I]));
  finally
    FList.Items.EndUpdate;
    FFilling := False;
    L.Free;
  end;
  FChanged := False;
end;

procedure TSdExpertList.Save;
var
  L: TStringList;
  I, F: Integer;
begin
  if not FChanged then Exit;
  L := TStringList.Create;
  try
    for I := 0 to FList.Items.Count - 1 do
    begin
      F := Integer(FList.Items[I].Data) and not ExpertEnabled;
      if FList.Items[I].Checked then F := F or ExpertEnabled;
      L.AddObject(FList.Items[I].Caption + '=' + FList.Items[I].SubItems[ColFile], TObject(F));
    end;
    WriteExpertList(L);
    FChanged := False;
  finally
    L.Free;
  end;
end;

{ a check box clicked - a change of the item's state that is not of its selection: the state column
  follows, the list is to be saved }
procedure TSdExpertList.ListChange(Sender: TObject; Item: TListItem; Change: TItemChange);
var
  F: Integer;
begin
  if FFilling or (Change <> ctState) or (Item.SubItems.Count <= ColState) then Exit;
  F := Integer(Item.Data);
  if (F and ExpertEnabled <> 0) = Item.Checked then Exit;
  Item.Data := Pointer(F xor ExpertEnabled);
  FFilling := True;
  try
    ShowState(Item);
  finally
    FFilling := False;
  end;
  FChanged := True;
end;

{ each DLL of Files that can be an expert, checked, after the others; its name the file's, made
  unique; one listed already is chosen; the ones refused said in one message }
procedure TSdExpertList.AddFiles(Files: TStrings);
var
  I, J, N: Integer;
  F, Name, Why, Refused: string;
  Row: TListItem;
begin
  Refused := '';
  Row := nil;
  for I := 0 to Files.Count - 1 do
  begin
    F := ExpandFileName(Files[I]);
    J := FList.Items.Count - 1;
    while (J >= 0) and not SameText(ExpandDelphiMacros(FList.Items[J].SubItems[ColFile]), F) do Dec(J);
    if J >= 0 then
    begin
      Row := FList.Items[J];
      Continue;
    end;
    Why := ExpertDllProblem(F);
    if Why <> '' then
    begin
      Refused := Refused + #13#10#13#10 + ExtractFileName(F) + ': ' + Why;
      Continue;
    end;
    Name := ChangeFileExt(ExtractFileName(F), '');
    N := 1;
    while FList.FindCaption(0, Name, False, True, False) <> nil do
    begin
      Inc(N);
      Name := ChangeFileExt(ExtractFileName(F), '') + IntToStr(N);
    end;
    Row := AddRow(Name, F, ExpertEnabled);
    FChanged := True;
  end;
  if Row <> nil then SelectRow(Row);
  if Refused <> '' then Box('These files cannot be added as experts:' + Refused, MB_OK or MB_ICONERROR);
end;

procedure TSdExpertList.AddExecute(Sender: TObject);
var
  Files: TStringList;
begin
  Files := TStringList.Create;
  try
    if BrowseFiles('Add Expert', 'Experts (*.dll)|*.dll|All files (*.*)|*.*', Files, DelphiBin) then AddFiles(Files);
  finally
    Files.Free;
  end;
end;

procedure TSdExpertList.FilesDropped(Control: TControl; Files: TStrings);
begin
  AddFiles(Files);
end;

procedure TSdExpertList.RemoveExecute(Sender: TObject);
var
  Row: TListItem;
  I: Integer;
begin
  Row := FList.Selected;
  if Row = nil then Exit;
  if Box(Format('Remove %s from the list? Its file stays.', [Row.Caption]), MB_YESNO or MB_ICONQUESTION) <> IDYES then Exit;
  I := Row.Index;
  Row.Delete;
  FChanged := True;
  I := RowAfterDelete(I, FList.Items.Count);
  if I >= 0 then SelectRow(FList.Items[I]);
end;

{ Row chosen, with the focus, scrolled into view }
procedure TSdExpertList.SelectRow(Row: TListItem);
begin
  FList.Selected := Row;
  FList.ItemFocused := Row;
  Row.MakeVisible(False);
end;

{ a message box over the page's dialog }
function TSdExpertList.Box(const Text: string; Flags: UINT): Integer;
begin
  Result := MessageBox(GetParentForm(FList).Handle, PChar(Text), PChar(Application.Title), Flags);
end;

{ the chosen row one place up (FUp) or down: its contents swapped with its neighbour's }
procedure TSdExpertList.MoveExecute(Sender: TObject);
var
  A, B: TListItem;
  Caption, FileName: string;
  Data: Pointer;
  Checked: Boolean;
  K: Integer;
begin
  A := FList.Selected;
  if A = nil then Exit;
  if Sender = FUp then K := A.Index - 1 else K := A.Index + 1;
  if (K < 0) or (K >= FList.Items.Count) then Exit;
  B := FList.Items[K];
  FFilling := True;
  FList.Items.BeginUpdate;
  try
    Caption := A.Caption;
    FileName := A.SubItems[ColFile];
    Data := A.Data;
    Checked := A.Checked;
    A.Caption := B.Caption;
    A.SubItems[ColFile] := B.SubItems[ColFile];
    A.Data := B.Data;
    A.Checked := B.Checked;
    B.Caption := Caption;
    B.SubItems[ColFile] := FileName;
    B.Data := Data;
    B.Checked := Checked;
    ShowState(A);
    ShowState(B);
  finally
    FList.Items.EndUpdate;
    FFilling := False;
  end;
  SelectRow(B);
  FChanged := True;
end;

{ Remove needs a row, Move Up / Move Down a row with a neighbour that way }
procedure TSdExpertList.SelectedUpdate(Sender: TObject);
var
  Row: TListItem;
begin
  Row := FList.Selected;
  if Row = nil then TAction(Sender).Enabled := False
  else if Sender = FUp then TAction(Sender).Enabled := Row.Index > 0
  else if Sender = FDown then TAction(Sender).Enabled := Row.Index < FList.Items.Count - 1
  else TAction(Sender).Enabled := True;
end;

end.