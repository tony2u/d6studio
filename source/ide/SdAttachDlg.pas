{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit SdAttachDlg;

{ D6 Studio - Run | Attach to Process: Delphi 7's dialog, with the computer to choose.
  Computer: this computer, the computers of D6 Studio Remote Debugger reached before
  (SdSettings.RemoteMachinesHistory), the active project's remote host, or a name typed - read when one is
  chosen, on Enter, when the box is left and on Refresh; the one of the last attach comes back. Find asks the
  network which computers run D6 Studio Remote Debugger (SdRdProto.RdFind) and offers them in a menu. The line
  under the box says which computer the list is of, or why it could not be read.
  The processes the debugger can attach to - 32-bit ones (it is a 32-bit debugger), not D6 Studio itself - with
  their icon (on this computer the program's own), name, process id, main window's title and path, narrowed by
  Filter (any part of them) and sorted by the column clicked. Show System Processes adds the ones of other
  sessions, of the Windows folder and the ones whose path cannot be read (SdDbgTarget's list of a machine's
  processes). Help shows the dialog's topic. }

interface

uses
  Windows, SysUtils, Classes, Graphics, Controls, Forms, StdCtrls, ExtCtrls, ComCtrls, ActnList, ImgList, Menus,
  SdDbgTarget, SdRdProto;

type
  TAttachDlg = class(TForm)
    xLabel1: TLabel;
    lblMachine: TLabel;
    xLabel3: TLabel;
    MachineName: TComboBox;
    FindButton: TButton;
    FilterEdit: TEdit;
    ProcessList: TListView;
    cbShowSystemProcs: TCheckBox;
    Actions: TActionList;
    aRefresh: TAction;
    aAttach: TAction;
    aFind: TAction;
    aHelp: TAction;
    ProcessIcons: TImageList;
    FindMenu: TPopupMenu;
    pnlFooter: TPanel;
    lnFooter: TShape;
    RefreshButton: TButton;
    AttachButton: TButton;
    CancelButton: TButton;
    HelpButton: TButton;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure aRefreshExecute(Sender: TObject);
    procedure aAttachExecute(Sender: TObject);
    procedure aAttachUpdate(Sender: TObject);
    procedure aFindExecute(Sender: TObject);
    procedure aHelpExecute(Sender: TObject);
    procedure ProcessListDblClick(Sender: TObject);
    procedure ProcessListColumnClick(Sender: TObject; Column: TListColumn);
    procedure ProcessListCompare(Sender: TObject; Item1, Item2: TListItem; Data: Integer; var Compare: Integer);
    procedure cbShowSystemProcsClick(Sender: TObject);
    procedure MachineNameExit(Sender: TObject);
    procedure MachineNameKeyPress(Sender: TObject; var Key: Char);
    procedure MachineNameSelect(Sender: TObject);
    procedure FilterEditChange(Sender: TObject);
    procedure FilterEditKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
  private
    FSortColumn: Integer;
    FLister: TDbgProcessLister;
    FList: TDbgProcessList;           // the machine's processes as last read ...
    FListed: string;                  // ... of the machine named then ('' this one)
    FIconPaths: TStringList;          // the programs whose image ProcessIcons has (Objects: its index)
    FDefaultIcon: Integer;            // the image of a process without an icon of its own
    FFound: TRdFoundList;             // the computers Find found: an action of FindMenu each
    function Host: string;
    procedure ReadProcesses;
    procedure ReadIfChanged;
    procedure FillProcesses;
    function IconOf(const Path: WideString): Integer;
    procedure ShowStatus(const Text: string; Error: Boolean);
    procedure AddMachine(const Name: string);
    procedure FoundExecute(Sender: TObject);
  public
    { Lister reads a machine's processes; Suggested: a computer offered among those reached before (the
      project's remote host); Machine: the one of the process chosen ('' this one) }
    class function Execute(AOwner: TComponent; Lister: TDbgProcessLister; const Suggested: string;
      out Pid: Cardinal; out Machine: string): Boolean;
  end;

var
  AttachDlg: TAttachDlg;

implementation

uses
  Messages, CommCtrl, ShellAPI, SdEncoding, SdUI, SdIcons, SdSettings, SdHelp;

const
  ThisComputer = 'This computer';     // the box's name of this computer
  FindWait = 1000;                    // ms the network's agents have to answer Find
  FoundCategory = 'Found';            // the category of Find's actions

var
  LastMachine: string;                // the computer of the last attach

{$R *.dfm}

{ where Find's agent takes connections, as the box writes it: its port only when not the default one }
function FoundHost(const F: TRdFound): string;
begin
  Result := F.Host;
  if F.Port <> RdDefaultPort then Result := Format('%s:%d', [Result, F.Port]);
end;

procedure TAttachDlg.FormCreate(Sender: TObject);
begin
  UIPrepareForm(Self);
  UIOwnerDrawMenus(Self);
  FIconPaths := TStringList.Create;
  FIconPaths.Sorted := True;
  ProcessIcons.Handle := ImageList_Create(16, 16, ILC_COLOR32 or ILC_MASK, 0, 32);
  FDefaultIcon := AddIcon(ProcessIcons.Handle, iiExeFile);
end;

procedure TAttachDlg.FormDestroy(Sender: TObject);
begin
  FIconPaths.Free;
end;

{ the computer of the box: '' this one }
function TAttachDlg.Host: string;
begin
  Result := Trim(MachineName.Text);
  if SameText(Result, ThisComputer) then Result := '';
end;

procedure TAttachDlg.AddMachine(const Name: string);
begin
  if (Trim(Name) <> '') and (MachineName.Items.IndexOf(Trim(Name)) < 0) then MachineName.Items.Add(Trim(Name));
end;

procedure TAttachDlg.ShowStatus(const Text: string; Error: Boolean);
begin
  lblMachine.Caption := StringReplace(AdjustLineBreaks(Text), #13#10, ' ', [rfReplaceAll]);
  lblMachine.Hint := lblMachine.Caption;
  lblMachine.ShowHint := True;
  if Error then lblMachine.Font.Color := UIErrorRed else lblMachine.Font.Color := clGrayText;
end;

{ the processes: 32-bit ones (on a 64-bit Windows the ones under WOW64, as D6 Studio is), and
  without Show System Processes only the user's own (this session, outside the Windows folder,
  a path that can be read) }
procedure TAttachDlg.ReadProcesses;
var
  H, About, Error: string;
  OldCursor: TCursor;
begin
  H := Host;
  if H = '' then MachineName.Text := ThisComputer;
  OldCursor := Screen.Cursor;
  Screen.Cursor := crHourGlass;
  try
    if FLister(H, FList, About, Error) then
      ShowStatus(About, False)
    else
    begin
      FList := nil;
      { the connection's errors begin with the host and port, the agent's answers do not }
      if H = '' then ShowStatus(Error, True)
      else if Pos(H, Error) = 1 then ShowStatus('Cannot reach ' + Error, True)
      else ShowStatus(Format('Cannot reach %s: %s', [H, Error]), True);
    end;
  finally
    Screen.Cursor := OldCursor;
  end;
  FListed := H;
  FillProcesses;
end;

procedure TAttachDlg.ReadIfChanged;
begin
  if Host <> FListed then ReadProcesses;
end;

{ the image of the program Path of this computer: its own icon, read once; FDefaultIcon when it has none, or for
  another computer's }
function TAttachDlg.IconOf(const Path: WideString): Integer;
var
  Key: string;
  I: Integer;
  Large, Small: HICON;
begin
  Result := FDefaultIcon;
  if (FListed <> '') or (Path = '') then Exit;
  Key := WideToIde(Path);
  if FIconPaths.Find(Key, I) then
  begin
    Result := Integer(FIconPaths.Objects[I]);
    Exit;
  end;
  Large := 0;
  Small := 0;
  if ExtractIconExW(PWideChar(Path), 0, Large, Small, 1) > 0 then
  begin
    if Small <> 0 then Result := ImageList_AddIcon(ProcessIcons.Handle, Small);
    if Result < 0 then Result := FDefaultIcon;
  end;
  if Large <> 0 then DestroyIcon(Large);
  if Small <> 0 then DestroyIcon(Small);
  FIconPaths.AddObject(Key, TObject(Result));
end;

procedure TAttachDlg.FillProcesses;
var
  I: Integer;
  Sel: DWORD;
  It: TListItem;
  Filter, Title, Path: WideString;
begin
  Sel := 0;
  if ProcessList.Selected <> nil then Sel := DWORD(ProcessList.Selected.Data);
  Filter := WideLowerCase(Trim(IdeTextToWide(FilterEdit.Text)));
  ProcessList.Items.BeginUpdate;
  try
    ProcessList.Items.Clear;
    for I := 0 to High(FList) do
    begin
      if (FList[I].Pid = 0) or FList[I].IsOwn or not FList[I].Is32Bit then Continue;
      if FList[I].IsSystem and not cbShowSystemProcs.Checked then Continue;
      Title := FList[I].Title;
      Path := FList[I].Path;
      if (Filter <> '') and (Pos(Filter, WideLowerCase(IdeTextToWide(FList[I].Name) + #1 + IntToStr(FList[I].Pid) +
        #1 + Title + #1 + Path)) = 0) then Continue;
      It := ProcessList.Items.Add;
      It.Caption := FList[I].Name;
      It.ImageIndex := IconOf(Path);
      It.SubItems.Add(IntToStr(FList[I].Pid));
      It.SubItems.Add(WideToIde(Title));
      It.SubItems.Add(WideToIde(Path));
      It.Data := Pointer(FList[I].Pid);
      if FList[I].Pid = Sel then It.Selected := True;
    end;
    ProcessList.AlphaSort;
    { a filter typed: its first process chosen, for Enter }
    if (ProcessList.Selected = nil) and (Filter <> '') and (ProcessList.Items.Count > 0) then
      ProcessList.Items[0].Selected := True;
  finally
    ProcessList.Items.EndUpdate;
  end;
  if ProcessList.Selected <> nil then
  begin
    ProcessList.ItemFocused := ProcessList.Selected;
    ProcessList.Selected.MakeVisible(False);
  end;
end;

procedure TAttachDlg.aRefreshExecute(Sender: TObject);
begin
  ReadProcesses;
end;

{ Enter in the computer's box with another computer named: that one's processes, the dialog stays }
procedure TAttachDlg.aAttachExecute(Sender: TObject);
begin
  if (ActiveControl = MachineName) and (Host <> FListed) then
  begin
    ReadProcesses;
    Exit;
  end;
  ModalResult := mrOk;
end;

procedure TAttachDlg.aAttachUpdate(Sender: TObject);
begin
  aAttach.Enabled := ProcessList.Selected <> nil;
end;

{ Find: the computers that answer within a second, in a menu under the button; one chosen is read }
procedure TAttachDlg.aFindExecute(Sender: TObject);
var
  I: Integer;
  A: TAction;
  It: TMenuItem;
  S: string;
  OldCursor: TCursor;
  P: TPoint;
begin
  OldCursor := Screen.Cursor;
  Screen.Cursor := crHourGlass;
  try
    FFound := RdFind(FindWait);
  finally
    Screen.Cursor := OldCursor;
  end;
  FindMenu.Items.Clear;
  for I := Actions.ActionCount - 1 downto 0 do
    if Actions[I].Category = FoundCategory then Actions[I].Free;
  if FFound = nil then
  begin
    ShowStatus(Format('No computer answered: D6 Studio Remote Debugger must run there, and its firewall let ' +
      'UDP port %d through.', [RdFindPort]), True);
    Exit;
  end;
  for I := 0 to High(FFound) do
  begin
    S := Format('%s - %s (%s)', [FFound[I].Name, FFound[I].Windows, FoundHost(FFound[I])]);
    if FFound[I].Busy then S := S + ' - in use by another D6 Studio';
    A := TAction.Create(Self);
    A.ActionList := Actions;
    A.Category := FoundCategory;
    A.Caption := UINoAccel(S);
    A.Tag := I;
    A.Enabled := not FFound[I].Busy;
    A.OnExecute := FoundExecute;
    It := TMenuItem.Create(FindMenu);
    It.Action := A;
    FindMenu.Items.Add(It);
    AddMachine(FoundHost(FFound[I]));
  end;
  P := FindButton.ClientToScreen(Point(0, FindButton.Height));
  FindMenu.Popup(P.X, P.Y);
end;

procedure TAttachDlg.FoundExecute(Sender: TObject);
begin
  MachineName.Text := FoundHost(FFound[TAction(Sender).Tag]);
  ReadProcesses;
end;

procedure TAttachDlg.aHelpExecute(Sender: TObject);
begin
  ShowHelpFor(Self);
end;

procedure TAttachDlg.ProcessListDblClick(Sender: TObject);
begin
  if aAttach.Enabled then aAttach.Execute;
end;

procedure TAttachDlg.ProcessListColumnClick(Sender: TObject; Column: TListColumn);
begin
  FSortColumn := Column.Index;
  ProcessList.AlphaSort;
end;

procedure TAttachDlg.ProcessListCompare(Sender: TObject; Item1, Item2: TListItem; Data: Integer;
  var Compare: Integer);
begin
  case FSortColumn of
    1: Compare := Integer(Item1.Data) - Integer(Item2.Data);
    2: Compare := AnsiCompareText(Item1.SubItems[1], Item2.SubItems[1]);
    3: Compare := AnsiCompareText(Item1.SubItems[2], Item2.SubItems[2]);
  else
    Compare := AnsiCompareText(Item1.Caption, Item2.Caption);
  end;
end;

procedure TAttachDlg.cbShowSystemProcsClick(Sender: TObject);
begin
  FillProcesses;
end;

procedure TAttachDlg.MachineNameExit(Sender: TObject);
begin
  ReadIfChanged;
end;

procedure TAttachDlg.MachineNameKeyPress(Sender: TObject; var Key: Char);
begin
  if Key = #13 then
  begin
    Key := #0;
    ReadIfChanged;
  end;
end;

procedure TAttachDlg.MachineNameSelect(Sender: TObject);
begin
  ReadIfChanged;
end;

procedure TAttachDlg.FilterEditChange(Sender: TObject);
begin
  FillProcesses;
end;

{ the arrow and page keys go on to the list }
procedure TAttachDlg.FilterEditKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if (Key in [VK_UP, VK_DOWN, VK_PRIOR, VK_NEXT]) and (ProcessList.Items.Count > 0) then
  begin
    ProcessList.SetFocus;
    if ProcessList.Selected = nil then ProcessList.Items[0].Selected := True;
    ProcessList.Perform(WM_KEYDOWN, Key, 0);
    Key := 0;
  end;
end;

class function TAttachDlg.Execute(AOwner: TComponent; Lister: TDbgProcessLister; const Suggested: string;
  out Pid: Cardinal; out Machine: string): Boolean;
var
  D: TAttachDlg;
  L: TStringList;
  I: Integer;
begin
  Pid := 0;
  Machine := '';
  D := TAttachDlg.Create(AOwner);
  try
    D.FLister := Lister;
    D.MachineName.Items.Add(ThisComputer);
    L := TStringList.Create;
    try
      LoadHistory(Settings, RemoteMachinesHistory, L);
      for I := 0 to L.Count - 1 do D.AddMachine(L[I]);
    finally
      L.Free;
    end;
    D.AddMachine(Suggested);
    D.MachineName.Text := LastMachine;
    D.ReadProcesses;
    Result := (D.ShowModal = mrOk) and (D.ProcessList.Selected <> nil);
    if Result then
    begin
      Pid := Cardinal(D.ProcessList.Selected.Data);
      Machine := D.FListed;
      LastMachine := Machine;
    end;
  finally
    D.Free;
  end;
end;

end.