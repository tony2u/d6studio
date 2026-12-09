{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdDiagView;

{ D6 Studio - the Diagnostic Tools view: how a program the IDE runs on this machine uses it, while it runs - under
  the debugger, without it, profiled or as a test host. Its graphs (SdDiagGraph: the events, Process Memory, CPU) and
  a table of counters under them (SdTreeList: the memory, the processor, threads, handles, GDI and USER objects, page
  faults, I/O - each now and at its peak) follow one session (SdProcStats), sampled four times a second; a new run
  begins a new session. Pause Collection stops the sampling and goes on with it, Clear begins the session again,
  Copy puts its samples and events on the clipboard as CSV, Export CSV saves them. The IDE tells the view of a run
  (Start, Unavailable) and of the debugger's events (Stopped, Resumed, AddEvent), and hears each sample (OnTick).
  A view made once (TSdView), docked by the IDE. }

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, ComCtrls, ToolWin, Menus, ActnList, ExtCtrls,
  SdUI, SdBaseView, SdTreeList, SdProcStats, SdDiagGraph;

type
  TDiagToolsView = class(TSdView)
    Bar: TToolBar;
    tbPause: TToolButton;
    tbClear: TToolButton;
    tbSep1: TToolButton;
    tbCopy: TToolButton;
    tbExport: TToolButton;
    CounterList: TListView;
    Actions: TActionList;
    aDiagPause: TAction;
    aDiagClear: TAction;
    aDiagCopy: TAction;
    aDiagExport: TAction;
    DiagPopup: TPopupMenu;
    pmPause: TMenuItem;
    pmClear: TMenuItem;
    pmSep1: TMenuItem;
    pmCopy: TMenuItem;
    pmExport: TMenuItem;
    DiagTimer: TTimer;
    procedure Command(Sender: TObject);
    procedure DiagTimerTimer(Sender: TObject);
    procedure FormResize(Sender: TObject);
  private
    FStats: TSdProcStats;              // the session shown (owned); nil none
    FNote: string;                     // why there is none, or why it has no samples
    FGraph: TSdDiagGraph;
    FTree: TSdTreeList;
    FOnTick: TNotifyEvent;
    FTableLine: Integer;               // the line above the counters (0: not laid out)
    procedure ShowNote(const Note: string);
    procedure Changed;
  protected
    procedure Paint; override;
    procedure WndProc(var Message: TMessage); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure UpdateCommands; override;
    { a session of the program ProcessId (Name: its file's name), begun now; the one before goes }
    procedure Start(ProcessId: Cardinal; const Name: string);
    { a run whose figures cannot be read (a program on another machine): no session, Why shown }
    procedure Unavailable(const Why: string);
    { the debugger's events of the program sampled: a stop (Text: why and where), the run on, an exception, a
      debug string }
    procedure Stopped(const Text: string);
    procedure Resumed;
    procedure AddEvent(Kind: TProcEventKind; const Text: string);
    { the program sampled (0: none, or it ended) }
    function ProcessId: Cardinal;
    { the status line: how long the program ran, the processor and the memory (before a sample: its name) }
    function Summary: string;
    { the state for the test instance's dump: samples, events, ended, the counters' texts }
    function DebugText: string;
    property Stats: TSdProcStats read FStats;
    property Graph: TSdDiagGraph read FGraph;
    { a sample was taken (or the program ended): the IDE shows Summary }
    property OnTick: TNotifyEvent read FOnTick write FOnTick;
  end;

implementation

uses
  SdFileNames, SdEncoding, SdDialogs;

const
  WM_DIAGLAYOUT = WM_USER + 1;      // FormResize once more, after the list's window settled

{$R *.dfm}

type
  { the counters as rows: the root is the tree itself, a row the counter's ordinal + 1 }
  TCounterTree = class(TSdTreeList)
  private
    FView: TDiagToolsView;
  protected
    function ChildCount(Node: TObject): Integer; override;
    function Child(Node: TObject; I: Integer): TObject; override;
    function ParentOf(Node: TObject): TObject; override;
    function Opened(Node: TObject): Boolean; override;
    procedure SetOpened(Node: TObject; Value: Boolean); override;
    procedure RowTexts(Node: TObject; var Caption: string; var Image: Integer; Cells: TStrings); override;
    function RowName(Node: TObject): string; override;
    procedure SortTree(Col: Integer; Desc: Boolean); override;
    function ColumnHint(Col: Integer): string; override;
    function CellHint(Node: TObject; Col: Integer): string; override;
  end;

const
  { the counters that only grow: their peak is their value }
  Cumulative = [pcCpuTime, pcPageFaults, pcIoRead, pcIoWrite];
  { the rows' order }
  RowOrder: array[0..10] of TProcCounter = (pcCpu, pcCpuTime, pcPrivate, pcWorkingSet, pcThreads, pcHandles, pcGdi,
    pcUser, pcPageFaults, pcIoRead, pcIoWrite);

function CounterOf(Node: TObject): TProcCounter;
begin
  Result := RowOrder[Integer(Node) - 1];
end;

function TCounterTree.ChildCount(Node: TObject): Integer;
begin
  if Node = Self then Result := Length(RowOrder) else Result := 0;
end;

function TCounterTree.Child(Node: TObject; I: Integer): TObject;
begin
  Result := TObject(I + 1);
end;

function TCounterTree.ParentOf(Node: TObject): TObject;
begin
  if Node = Self then Result := nil else Result := Self;
end;

function TCounterTree.Opened(Node: TObject): Boolean;
begin
  Result := True;
end;

procedure TCounterTree.SetOpened(Node: TObject; Value: Boolean);
begin
end;

function TCounterTree.RowName(Node: TObject): string;
begin
  Result := ProcCounterNames[CounterOf(Node)];
end;

procedure TCounterTree.RowTexts(Node: TObject; var Caption: string; var Image: Integer; Cells: TStrings);
var
  C: TProcCounter;
  S: TSdProcStats;
begin
  C := CounterOf(Node);
  Caption := RowName(Node);
  S := FView.FStats;
  if (S = nil) or (S.Count = 0) then
  begin
    Cells.Add('');
    Cells.Add('');
    Exit;
  end;
  Cells.Add(ProcCounterText(C, S.Current(C)));
  if C in Cumulative then Cells.Add('') else Cells.Add(ProcCounterText(C, S.Peak(C)));
end;

{ the rows keep their order }
procedure TCounterTree.SortTree(Col: Integer; Desc: Boolean);
begin
end;

function TCounterTree.ColumnHint(Col: Integer): string;
begin
  case Col of
    1: Result := 'Value'#13#10'At the last sample';
    2: Result := 'Peak'#13#10'The highest value while the program ran (Windows'' own record where it keeps one)';
  else
    Result := '';
  end;
end;

function TCounterTree.CellHint(Node: TObject; Col: Integer): string;
begin
  Result := ProcCounterHints[CounterOf(Node)];
end;

constructor TDiagToolsView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FGraph := TSdDiagGraph.Create(Self);
  FGraph.Parent := Self;
  FGraph.PopupMenu := DiagPopup;
  FTree := TCounterTree.Create(CounterList);
  TCounterTree(FTree).FView := Self;
  FTree.SetColumns(['Value', 'Peak']);
  FTree.ShowRoot := False;
  { a flat list without icons: no room for glyphs or images before the names }
  CounterList.StateImages := nil;
  CounterList.SmallImages := nil;
  FTree.SetRoot(FTree);
  ShowNote('');
end;

destructor TDiagToolsView.Destroy;
begin
  FTree.Free;
  FStats.Free;
  inherited Destroy;
end;

{ one frame round the graphs and the counters' table - its top the line under the tool bar, which the dock lays out
  inside the frame -, a line above the table: the table as high as its rows where the graphs keep the height they
  need, a third at least; the names' column takes the width the values leave }
procedure TDiagToolsView.FormResize(Sender: TObject);
var
  W, Avail, H, Need, Line, Least: Integer;
  R: TRect;
  C: TProcCounter;
  Rows, Made: Boolean;
begin
  { the list's window first: made later, when the view shows, it took the bounds of the .dfm and kept them. Made now,
    its value columns take their widths only after this pass: the names' column is fitted once more then }
  Made := HandleAllocated and not CounterList.HandleAllocated;
  if Made then
  begin
    CounterList.HandleNeeded;
    PostMessage(Handle, WM_DIAGLAYOUT, 0, 0);
  end;
  W := ClientWidth;
  Avail := ClientHeight - 2;
  Rows := CounterList.HandleAllocated and (CounterList.Items.Count > 0);
  if Rows then
  begin
    R := CounterList.Items[0].DisplayRect(drBounds);
    H := R.Top + (R.Bottom - R.Top) * CounterList.Items.Count + 2;
  end
  else
    H := Avail div 3;
  Need := H;
  if H > Avail - 1 - FGraph.PreferredHeight then H := Avail - 1 - FGraph.PreferredHeight;
  if H < Avail div 3 then H := Avail div 3;
  Line := ClientHeight - 2 - H;
  if Line < 1 then Line := 1;
  { the controls where they belong (UIMoveControls moves only what is elsewhere); the frame's lines again when they
    moved }
  UIMoveControls([FGraph, CounterList], [Rect(1, 1, W - 1, Line), Rect(1, Line + 1, W - 1, ClientHeight - 1)]);
  if (Sender <> nil) or (Line <> FTableLine) then
  begin
    FTableLine := Line;
    Invalidate;
  end;
  if not Rows then Exit;
  Least := 0;
  CounterList.Canvas.Font := CounterList.Font;
  for C := Low(C) to High(C) do
    if CounterList.Canvas.TextWidth(ProcCounterNames[C]) > Least then
      Least := CounterList.Canvas.TextWidth(ProcCounterNames[C]);
  Inc(Least, CounterList.Items[0].DisplayRect(drLabel).Left - R.Left + 12);
  { the list's whole width, less a scroll bar only where the rows do not fit (one shown for a moment does not count) }
  W := CounterList.Width - CounterList.Columns[1].Width - CounterList.Columns[2].Width;
  if H < Need then Dec(W, GetSystemMetrics(SM_CXVSCROLL));
  if W < Least then W := Least;
  if CounterList.Columns[0].Width <> W then CounterList.Columns[0].Width := W;
end;

procedure TDiagToolsView.WndProc(var Message: TMessage);
begin
  if Message.Msg = WM_DIAGLAYOUT then FormResize(nil) else inherited WndProc(Message);
end;

procedure TDiagToolsView.Paint;
begin
  if FTableLine = 0 then Exit;
  UIDrawBorder(Canvas.Handle, ClientRect);
  UIHLine(Canvas.Handle, 1, ClientWidth - 1, FTableLine, clBtnShadow);
end;

procedure TDiagToolsView.ShowNote(const Note: string);
begin
  FNote := Note;
  FGraph.ShowStats(FStats, FNote);
  FTree.Refresh;
  Changed;
end;

procedure TDiagToolsView.Changed;
begin
  if Assigned(FOnTick) then FOnTick(Self);
end;

procedure TDiagToolsView.Start(ProcessId: Cardinal; const Name: string);
begin
  FreeAndNil(FStats);
  FStats := TSdProcStats.Create(ProcessId, Name);
  aDiagPause.Checked := False;
  DiagTimer.Enabled := FStats.Opened;
  if FStats.Opened then ShowNote('Starting ' + Name + '...')
  else ShowNote('Windows does not let D6 Studio read the figures of ' + Name + '.');
  FormResize(nil);
end;

procedure TDiagToolsView.Unavailable(const Why: string);
begin
  DiagTimer.Enabled := False;
  FreeAndNil(FStats);
  ShowNote(Why);
end;

procedure TDiagToolsView.Stopped(const Text: string);
begin
  if FStats = nil then Exit;
  FStats.Stopped(Text);
  FGraph.Invalidate;
end;

procedure TDiagToolsView.Resumed;
begin
  if FStats = nil then Exit;
  FStats.Resumed;
  FGraph.Invalidate;
end;

procedure TDiagToolsView.AddEvent(Kind: TProcEventKind; const Text: string);
begin
  if FStats = nil then Exit;
  FStats.AddEvent(Kind, Text);
  FGraph.Invalidate;
end;

function TDiagToolsView.ProcessId: Cardinal;
begin
  if (FStats = nil) or FStats.Ended then Result := 0 else Result := FStats.ProcessId;
end;

procedure TDiagToolsView.DiagTimerTimer(Sender: TObject);
begin
  if (FStats = nil) or aDiagPause.Checked then Exit;
  if not FStats.Sample and FStats.Ended then DiagTimer.Enabled := False;
  FGraph.Invalidate;
  { the table only while it is seen (the next sample fills it when it shows), and once more at the end }
  if Showing or FStats.Ended then
  begin
    FTree.Refresh;
    FormResize(nil);
  end;
  Changed;
end;

function TDiagToolsView.Summary: string;
begin
  if FStats = nil then
    Result := FNote
  else if FStats.Count = 0 then
    Result := FStats.Name
  else
  begin
    Result := Format('%s, CPU %s (average %.1f %%), %s', [ProcTimeText(FStats.Elapsed),
      ProcCounterText(pcCpu, FStats.Current(pcCpu)), FStats.AverageCpu, ProcBytesText(FStats.Current(pcPrivate))]);
    if FStats.Ended then Result := Result + ' - ended'
    else if aDiagPause.Checked then Result := Result + ' - paused';
  end;
end;

function TDiagToolsView.DebugText: string;
var
  I: Integer;
  S: string;
  Cells: TStringList;
begin
  if FStats = nil then
  begin
    Result := 'none;note=' + FNote + ';';
    Exit;
  end;
  Result := Format('pid=%d;samples=%d;events=%d;ended=%d;', [FStats.ProcessId, FStats.Count, FStats.EventCount,
    Ord(FStats.Ended)]);
  Cells := TStringList.Create;
  try
    for I := 0 to FTree.RowCount - 1 do
    begin
      S := FTree.RowCells(I, Cells);
      if Cells.Count >= 2 then Result := Result + S + '=' + Cells[0] + ',' + Cells[1] + ';';
    end;
  finally
    Cells.Free;
  end;
end;

procedure TDiagToolsView.UpdateCommands;
var
  Any: Boolean;
begin
  Any := (FStats <> nil) and (FStats.Count + FStats.EventCount > 0);
  aDiagPause.Enabled := (FStats <> nil) and not FStats.Ended and FStats.Opened;
  aDiagClear.Enabled := Any;
  aDiagCopy.Enabled := Any;
  aDiagExport.Enabled := Any;
end;

procedure TDiagToolsView.Command(Sender: TObject);
var
  FileName: string;
begin
  if Sender = aDiagPause then
  begin
    aDiagPause.Checked := not aDiagPause.Checked;
    Changed;
  end
  else if Sender = aDiagClear then
  begin
    { a program that runs on: a new session of it from now }
    if (FStats <> nil) and not FStats.Ended then Start(FStats.ProcessId, FStats.Name)
    else Unavailable('');
  end
  else if Sender = aDiagCopy then
    UIClipboardSetText(IdeTextToWide(FStats.CsvText))
  else if Sender = aDiagExport then
  begin
    FileName := ChangeFileExt(FStats.Name, '') + '-diagnostics.csv';
    if BrowseFile('Export Diagnostics', 'CSV file (*.csv)|*.csv', FileName, bfSave, 'csv') then
      WriteFileU(FileName, FStats.CsvText);
  end;
end;

end.
