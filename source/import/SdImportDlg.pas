{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdImportDlg;

{ Tools | Import Delphi 6 Settings (offered once at D6 Studio's first start too): what of Delphi 6's
  settings that D6 Studio keeps apart to take into D6 Studio's, as a tree with check boxes - the groups
  (SdImportCore.ImportGroups), their parts (ImportParts) and, below the parts that have them, the
  items of Delphi 6's settings (ListItems: its tools); a node's box is mixed when only some of the
  nodes below it are checked -, and Import. A part is
  taken when its box is checked or mixed; an item whose box is not checked is left out
  (SdImportCore.Excluded, <part>:<name>).

  Each import writes its report, whose first lines name the folders and keys (SdImportCore's
  variables, which Execute sets), to import.log beside D6Studio.ini. One that succeeds closes the
  dialog (Execute: True - the imported settings count from D6 Studio's next start); one that fails
  shows the report below the tree (mmReport, which then takes the lower part of the tree's place)
  and the dialog stays. Cancel closes it at once. }

interface

uses
  Windows, Messages, SysUtils, Classes, Controls, Forms, StdCtrls, ExtCtrls, ComCtrls, ImgList;

type
  TImportDelphiDlg = class(TForm)
    lblNote: TLabel;
    gbParts: TGroupBox;
    tvParts: TTreeView;
    mmReport: TMemo;
    Checks: TImageList;
    pnlFooter: TPanel;
    lnFooter: TShape;
    btnImport: TButton;
    btnCancel: TButton;
    btnHelp: TButton;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure btnImportClick(Sender: TObject);
    procedure tvPartsMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure tvPartsKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure tvPartsKeyPress(Sender: TObject; var Key: Char);
  private
    { what each node stands for (its Data is the index): a part's name, <part>:<name> for an item,
      '' for a group of several parts }
    FKeys: TStringList;
    FReport: TStringList;   // the report of the last import
    procedure FillTree;
    function AddNode(Parent: TTreeNode; const Text, Key: string): TTreeNode;
    function NodeKey(Node: TTreeNode): string;
    procedure Toggle(Node: TTreeNode);
    procedure Changed;
    procedure AddLine(const Line: string);
    procedure SaveReport;
    procedure ShowReport;
  public
    { from Delphi 6 (its key under HKEY_CURRENT_USER; its folder: the key's RootDir) into D6 Studio (its
      folder, the folder of its D6Studio.ini; with or without a trailing backslash); True: imported }
    class function Execute(AOwner: TComponent; const AStudioRoot, ASettingsDir: string): Boolean;
  end;

var
  ImportDelphiDlg: TImportDelphiDlg;

implementation

uses
  SdImportCore, SdCheckImages, SdUI, SdDiag;

{$R *.dfm}

const
  { the report's file, in the folder of D6Studio.ini }
  ReportName = 'import.log';

procedure TImportDelphiDlg.FormCreate(Sender: TObject);
begin
  UIPrepareForm(Self);
  FKeys := TStringList.Create;
  FReport := TStringList.Create;
  MakeCheckImages(Checks);
  FillTree;
  Changed;
end;

procedure TImportDelphiDlg.FormDestroy(Sender: TObject);
begin
  FReport.Free;
  FKeys.Free;
end;

class function TImportDelphiDlg.Execute(AOwner: TComponent; const AStudioRoot, ASettingsDir: string): Boolean;
var
  F: TImportDelphiDlg;
begin
  StudioRoot := ExcludeTrailingPathDelimiter(AStudioRoot);
  SettingsDir := ExcludeTrailingPathDelimiter(ASettingsDir);
  F := TImportDelphiDlg.Create(AOwner);
  try
    Result := F.ShowModal = mrOk;
  finally
    F.Free;
  end;
end;
function TImportDelphiDlg.AddNode(Parent: TTreeNode; const Text, Key: string): TTreeNode;
begin
  Result := tvParts.Items.AddChildObject(Parent, Text, Pointer(FKeys.Add(Key)));
  Result.StateIndex := ciChecked;
end;

function TImportDelphiDlg.NodeKey(Node: TTreeNode): string;
begin
  Result := FKeys[Integer(Node.Data)];
end;

{ the groups with their parts, a part with its items: all checked; the groups open, the lists of
  items closed (a part with items shows their number) }
procedure TImportDelphiDlg.FillTree;
var
  Items, ItemPart, ItemKey, ItemText: TStringList;
  G, P, I, N: Integer;
  Group, Node: TTreeNode;
  S: string;
begin
  Items := TStringList.Create;
  ItemPart := TStringList.Create;
  ItemKey := TStringList.Create;
  ItemText := TStringList.Create;
  tvParts.Items.BeginUpdate;
  try
    { the items, lines <part> #9 <name> #9 <caption>: their parts, keys and texts }
    ListItems(Items);
    for I := 0 to Items.Count - 1 do
    begin
      S := Items[I];
      ItemPart.Add(Copy(S, 1, Pos(#9, S) - 1));
      Delete(S, 1, Pos(#9, S));
      ItemKey.Add(ItemPart[I] + ':' + Copy(S, 1, Pos(#9, S) - 1));
      ItemText.Add(Copy(S, Pos(#9, S) + 1, MaxInt));
    end;
    tvParts.Items.Clear;
    FKeys.Clear;
    for G := 0 to GroupCount - 1 do
    begin
      Group := nil;
      for P := 0 to PartCount - 1 do
      begin
        if PartGroup(ImportParts[P].Name) <> ImportGroups[G].Name then Continue;
        N := 0;
        for I := 0 to ItemPart.Count - 1 do
          if ItemPart[I] = ImportParts[P].Name then Inc(N);
        S := ImportParts[P].Caption;
        if N > 0 then S := Format('%s (%d)', [S, N]);
        if ImportParts[P].Name = ImportGroups[G].Name then
          Node := AddNode(nil, S, ImportParts[P].Name)
        else
        begin
          if Group = nil then Group := AddNode(nil, ImportGroups[G].Caption, '');
          Node := AddNode(Group, S, ImportParts[P].Name);
        end;
        if N > 0 then
          for I := 0 to ItemPart.Count - 1 do
            if ItemPart[I] = ImportParts[P].Name then AddNode(Node, ItemText[I], ItemKey[I]);
      end;
      if Group <> nil then Group.Expand(False);
    end;
    if tvParts.Items.Count > 0 then tvParts.Selected := tvParts.Items[0];
  finally
    tvParts.Items.EndUpdate;
    ItemText.Free;
    ItemKey.Free;
    ItemPart.Free;
    Items.Free;
  end;
end;

{ Node's box checked, or not when it is checked (SdCheckImages.ToggleCheck) }
procedure TImportDelphiDlg.Toggle(Node: TTreeNode);
begin
  if Node = nil then Exit;
  ToggleCheck(Node);
  Changed;
end;

{ Import with a part to take }
procedure TImportDelphiDlg.Changed;
var
  Node: TTreeNode;
begin
  { a node of the first level that is not unchecked: the groups' boxes follow their parts' }
  Node := tvParts.Items.GetFirstNode;
  while (Node <> nil) and (Node.StateIndex = ciUnchecked) do Node := Node.GetNextSibling;
  btnImport.Enabled := Node <> nil;
end;

procedure TImportDelphiDlg.tvPartsMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  Toggle(CheckBoxAt(tvParts, Button, X, Y));
end;

procedure TImportDelphiDlg.tvPartsKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  Toggle(CheckBoxKey(tvParts, Key, Shift));
end;

procedure TImportDelphiDlg.tvPartsKeyPress(Sender: TObject; var Key: Char);
begin
  CheckBoxKeyPress(Key);
end;

procedure TImportDelphiDlg.AddLine(const Line: string);
begin
  FReport.Add(Line);
end;

{ the report into import.log beside D6Studio.ini; a file that cannot be written is said in the
  report }
procedure TImportDelphiDlg.SaveReport;
var
  FileName: string;
begin
  FileName := SettingsDir + '\' + ReportName;
  try
    FReport.SaveToFile(FileName);
  except
    on E: Exception do AddLine(Format('The report could not be written to %s: %s', [FileName, E.Message]));
  end;
end;

{ the report below the tree, its end in view (where a failure is said): the group box ends above
  it, as far from it as from the note below it, and the tree, anchored to the group box,
  follows }
procedure TImportDelphiDlg.ShowReport;
var
  Gap: Integer;
begin
  if not mmReport.Visible then
  begin
    Gap := lblNote.Top - (gbParts.Top + gbParts.Height);
    gbParts.Height := mmReport.Top - Gap - gbParts.Top;
    mmReport.Visible := True;
  end;
  mmReport.Lines.Text := FReport.Text;
  mmReport.Perform(EM_SETSEL, MaxInt, MaxInt);
  mmReport.Perform(EM_SCROLLCARET, 0, 0);
end;

{ the parts whose boxes are checked or mixed, without the items whose boxes are not checked; the
  dialog closes when the import succeeds, else shows its report }
procedure TImportDelphiDlg.btnImportClick(Sender: TObject);
var
  Parts: TStringList;
  Node: TTreeNode;
  Key: string;
  Done: Boolean;
begin
  Done := False;
  Parts := TStringList.Create;
  Screen.Cursor := crHourGlass;
  try
    FReport.Clear;
    Excluded.Clear;
    Node := tvParts.Items.GetFirstNode;
    while Node <> nil do
    begin
      Key := NodeKey(Node);
      if Pos(':', Key) > 0 then
      begin
        if Node.StateIndex = ciUnchecked then Excluded.Add(LowerCase(Key));
      end
      else if (Key <> '') and (Node.StateIndex <> ciUnchecked) then
        Parts.Add(Key);
      Node := Node.GetNext;
    end;
    WhatIf := False;
    Overwrite := False;
    OnReport := AddLine;
    AddLine(Format('Import Delphi 6 Settings, %s', [DateTimeToStr(Now)]));
    try
      Done := RunImport(Parts);
    except
      on E: Exception do
      begin
        ReportCaughtError('Import Delphi 6 Settings', E);
        AddLine('Error: ' + E.Message);
      end;
    end;
    OnReport := nil;
    SaveReport;
  finally
    OnReport := nil;
    Screen.Cursor := crDefault;
    Parts.Free;
  end;
  if Done then ModalResult := mrOk
  else
    ShowReport;
end;

end.