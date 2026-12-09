{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdDataTools;

{ D6 Studio - the Data Explorer's work for the main window: the Data Explorer view (SdDataExplorer) and what it asks
  of the IDE, the SQL of the .sql pages - each file's connection, the SQL bar, Run Statement and Run Script on that
  connection (SdSqlScript, SdDataDrivers), the question before a statement that changes data, Messages' SQL group,
  the completion of tables and fields -, and the Query Results view (SdQueryResults). The main form (SdMain's
  TAppBuilder) owns one TSdDataTools and gives it its commands. }

interface

uses
  Windows, Classes, Controls, Forms, IniFiles, SdDock, SdEditorPage, SdMessageView, SdCodeInsight, SdDataExplorer,
  SdQueryResults;

type
  TSdDataTools = class
  private
    FMain: TForm;                    // the main form (TAppBuilder: this unit's interface cannot name it)
    FHost: TDataExplorerHost;        // what the Data Explorer asks of the IDE
    FExplorer: TDataExplorerView;    // View | Project Windows | Data Explorer
    FExplorerPanel: TSdDockPanel;    // ... its view of the dock
    FResults: TQueryResultsView;     // the rows of a .sql page's last query
    FResultsPanel: TSdDockPanel;     // ... its view of the dock
    FMsgs: TSdMessageGroup;          // Messages' SQL group: what the statements did, their errors
    FFiles: TStringList;             // a .sql file's connection: file=connection ([SQL Files])
    FNoAsk: TStringList;             // the connections whose changing statements run without a question
    FKeys: Boolean;                  // Ctrl+Enter is Run Statement's (a .sql page is shown), not Open File at Cursor's
    FOpenFileKey: TShortCut;         // ... Open File at Cursor's key meanwhile
    function ConnectionOf(P: TEditorPage): string;
    { the Data Explorer's New SQL File (Table '') and Select Rows }
    procedure NewSql(Sender: TObject; const Connection, Table: string);
    procedure Renamed(Sender: TObject; const OldName, NewName: string);
  public
    { the Data Explorer as a tab of Group's in Dock, the .sql files' connections from the settings }
    constructor Create(Main: TForm; Dock: TSdDock; Group: TSdDockPanel);
    destructor Destroy; override;
    { the Query Results view, a tab of Group's in Dock, hidden until a query shows rows }
    procedure MakeResultsView(Dock: TSdDock; Group: TSdDockPanel);
    { the SQL group of MsgView's Messages }
    procedure MakeMessages(MsgView: TSdMessageView);
    { the SQL bar for the page shown: its connections, the page's; Ctrl+Enter Run Statement's on a .sql page }
    procedure Follow(Doc: TWinControl);
    { the SQL bar's box: the connection of the .sql page shown }
    procedure ConnectionChanged;
    { Run Statement (Script False) and Run Script of the .sql page shown }
    procedure Run(Script: Boolean);
    { a .sql page's completion: after "table." that table's fields, else its connection's tables }
    function Completions(P: TEditorPage; List: TCIItemList; var Start: Integer): Boolean;
    { Page has the name now that was Old: a .sql file keeps its connection }
    procedure PageMoved(Page: TEditorPage; const Old: string);
    { the view's and the .sql files' settings into Ini }
    procedure Save(Ini: TCustomIniFile);
    { the test command state's lines }
    procedure DumpState(L: TStrings);
    property Explorer: TDataExplorerView read FExplorer;
    property ExplorerPanel: TSdDockPanel read FExplorerPanel;
    property Results: TQueryResultsView read FResults;
    property ResultsPanel: TSdDockPanel read FResultsPanel;
  end;

implementation

uses
  SysUtils, Menus, SdMain, SdUI, SdHash, SdDialogs, SdSettings, SdDataDrivers, SdDataDrop, SdSqlScript, SdCompat;

type
  { what the Data Explorer asks of the IDE: the active project, its forms' texts, a drop on the designed form }
  TDataExpMainHost = class(TDataExplorerHost)
  private
    FMain: TAppBuilder;
  public
    function ProjectFile: string; override;
    procedure GetFormUnits(Units: TStrings); override;
    function FormText(const UnitFile: string; out Text, FormFile: string): Boolean; override;
    function CanDropData(const ScreenPt: TPoint): Boolean; override;
    function DropData(const Drop: TSdDataDrop; const ScreenPt: TPoint): Boolean; override;
  end;

function TDataExpMainHost.CanDropData(const ScreenPt: TPoint): Boolean;
begin
  Result := FMain.DesignDropAllowed(ScreenPt);
end;

function TDataExpMainHost.DropData(const Drop: TSdDataDrop; const ScreenPt: TPoint): Boolean;
begin
  Result := FMain.DropDataAt(Drop, ScreenPt);
end;

function TDataExpMainHost.ProjectFile: string;
begin
  if FMain.CurrentProject <> nil then Result := FMain.CurrentProject.FileName else Result := '';
end;

procedure TDataExpMainHost.GetFormUnits(Units: TStrings);
var
  I: Integer;
begin
  if FMain.CurrentProject = nil then Exit;
  for I := 0 to FMain.CurrentProject.UnitCount - 1 do
    if FMain.CurrentProject.Units[I].HasForm then Units.Add(FMain.CurrentProject.Units[I].FileName);
end;

function TDataExpMainHost.FormText(const UnitFile: string; out Text, FormFile: string): Boolean;
begin
  Result := FMain.FormTextOf(UnitFile, Text, FormFile);
end;

{ a statement as a message names it: its first line, shortened }
function SqlShort(const Sql: string): string;
var
  P: Integer;
begin
  Result := Sql;
  P := Pos(#10, Result);
  if P > 0 then Result := TrimRight(Copy(Result, 1, P - 1)) + ' ...';
  if Length(Result) > 60 then Result := Copy(Result, 1, 57) + '...';
end;

constructor TSdDataTools.Create(Main: TForm; Dock: TSdDock; Group: TSdDockPanel);
var
  App: TAppBuilder;
begin
  inherited Create;
  FMain := Main;
  App := TAppBuilder(FMain);
  FHost := TDataExpMainHost.Create;
  TDataExpMainHost(FHost).FMain := App;
  FExplorer := TDataExplorerView.Create(App);
  FExplorer.Host := FHost;
  FExplorer.OnMenuPopup := App.PaneMenuPopup;
  FExplorer.Load(Settings);
  FExplorerPanel := Dock.AddTab(FExplorer, 'DataExplorer', 'Data Explorer', Group);
  FExplorerPanel.ToolBar := FExplorer.Bar;
  FExplorerPanel.FocusControl := FExplorer.Tree;
  FExplorerPanel.PopupMenu := FExplorer.DxPopup;
  FExplorerPanel.ShowStatus := True;
  FExplorer.Panel := FExplorerPanel;
  FExplorer.OnSql := NewSql;
  FExplorer.OnRename := Renamed;
  { a .sql page's SQL: the files' connections, the SQL bar's box }
  FFiles := TStringList.Create;
  FNoAsk := TStringList.Create;
  Settings.ReadSectionValues('SQL Files', FFiles);
  Settings.ReadSection('SQL No Questions', FNoAsk);
  UIFlatBorder(App.cbSqlConnection);
end;

destructor TSdDataTools.Destroy;
begin
  FHost.Free;                      // the views themselves are the main form's
  FMsgs.Free;
  FFiles.Free;
  FNoAsk.Free;
  inherited Destroy;
end;

procedure TSdDataTools.MakeResultsView(Dock: TSdDock; Group: TSdDockPanel);
begin
  FResults := TQueryResultsView.Create(FMain);
  FResults.OnMenuPopup := TAppBuilder(FMain).PaneMenuPopup;
  FResultsPanel := Dock.AddTab(FResults, 'QueryResults', 'Query Results', Group);
  FResultsPanel.ToolBar := FResults.Bar;
  FResultsPanel.FocusControl := FResults.ResultList;
  FResultsPanel.PopupMenu := FResults.ResultsPopup;
  FResultsPanel.ShowStatus := True;
  FResults.Panel := FResultsPanel;
  Dock.HidePanel(FResultsPanel);
end;

procedure TSdDataTools.MakeMessages(MsgView: TSdMessageView);
begin
  FMsgs := TSdMessageGroup.Create(MsgView, 'SQL', TAppBuilder(FMain).MsgGroupDblClick);
end;

procedure TSdDataTools.Follow(Doc: TWinControl);
var
  App: TAppBuilder;
  P: TEditorPage;
  Sql: Boolean;
  Names: TStringList;
begin
  App := TAppBuilder(FMain);
  if App.IsClosing or (FExplorer = nil) then Exit;
  P := nil;
  if Doc is TEditorPage then P := TEditorPage(Doc);
  Sql := (P <> nil) and P.IsSql;
  { Ctrl+Enter: Run Statement on a .sql page, Open File at Cursor (its key as the key mapping gave it) elsewhere }
  if Sql <> FKeys then
  begin
    FKeys := Sql;
    if Sql then
    begin
      FOpenFileKey := App.aOpenFileAtCursor.ShortCut;
      App.aOpenFileAtCursor.ShortCut := 0;
      App.aSqlRunStatement.ShortCut := ShortCut(VK_RETURN, [ssCtrl]);
    end
    else
    begin
      App.aSqlRunStatement.ShortCut := 0;
      App.aOpenFileAtCursor.ShortCut := FOpenFileKey;
    end;
  end;
  if not Sql then Exit;
  Names := TStringList.Create;
  try
    FExplorer.ConnectionNames(Names);
    if not App.cbSqlConnection.Items.Equals(Names) then App.cbSqlConnection.Items.Assign(Names);
    App.cbSqlConnection.ItemIndex := App.cbSqlConnection.Items.IndexOf(ConnectionOf(P));
  finally
    Names.Free;
  end;
end;

function TSdDataTools.ConnectionOf(P: TEditorPage): string;
begin
  Result := FFiles.Values[P.FileName];
end;

procedure TSdDataTools.ConnectionChanged;
var
  P: TEditorPage;
begin
  P := TAppBuilder(FMain).ActivePage;
  if (P <> nil) and P.IsSql then FFiles.Values[P.FileName] := TAppBuilder(FMain).cbSqlConnection.Text;
end;

{ Run Statement (the statement at the caret, or those of the selection) and Run Script (every statement) of the .sql
  page shown, on its connection: a statement that gives rows into the Query Results view, another's rows changed
  into Messages' SQL group; one that changes data or structure asked about first (not for a connection the user
  said not to ask about again); the first error stops the run, its line marked and Messages shown }
procedure TSdDataTools.Run(Script: Boolean);
var
  App: TAppBuilder;
  P: TEditorPage;
  Name, Sql, Msg, Where, Last: string;
  L: TSqlStatements;
  Names: TStringList;
  S: TSdDataSession;
  R: TSdResultSet;
  I, N, LineOffset: Integer;
  Started: Cardinal;
  Checked, Failed, Rows: Boolean;
begin
  App := TAppBuilder(FMain);
  P := App.ActivePage;
  if (P = nil) or not P.IsSql then Exit;
  Name := ConnectionOf(P);
  Names := TStringList.Create;
  try
    FExplorer.ConnectionNames(Names);
    if (Name = '') or (Names.IndexOf(Name) < 0) then
    begin
      MessageBox(App.Handle, 'Choose the connection the file runs on in the box of the SQL bar.', AppTitle,
        MB_OK or MB_ICONINFORMATION);
      Exit;
    end;
  finally
    Names.Free;
  end;
  { the statements: the selection's (their lines counted from the selection's), the one at the caret or all of them }
  LineOffset := 0;
  if not Script and (P.Editor.SelEnd > P.Editor.SelStart) then
  begin
    SplitSql(P.Editor.SelText, L);
    LineOffset := P.Editor.LineFromPos(P.Editor.SelStart);
  end
  else
  begin
    SplitSql(P.GetSource, L);
    if not Script then
    begin
      I := StatementAt(L, P.Editor.CaretPos);
      if I < 0 then SetLength(L, 0)
      else
      begin
        L[0] := L[I];
        SetLength(L, 1);
      end;
    end;
  end;
  if Length(L) = 0 then
  begin
    IDE.ShowStatus('No SQL statement at the caret.');
    Exit;
  end;
  S := FExplorer.SessionFor(Name, False);
  if S = nil then Exit;                  // the Data Explorer said why
  FMsgs.Clear;
  App.ClearErrorLine;
  Failed := False;
  Rows := False;
  Last := '';
  Where := ExtractFileName(P.FileName);
  for I := 0 to High(L) do
  begin
    Sql := L[I].Text;
    if SqlChangesData(Sql) and (FNoAsk.IndexOf(Name) < 0) then
    begin
      Checked := False;
      if not AskYesNoCheck(AppTitle, 'Run a statement that changes data or structure?',
        SqlShort(Sql) + #13#10#13#10 + 'on ' + Name, 'Do not ask again for this connection', Checked) then
      begin
        Last := Format('[Skipped] %s(%d): %s', [Where, LineOffset + L[I].Line + 1, SqlShort(Sql)]);
        FMsgs.Add(Last, P.FileName, LineOffset + L[I].Line + 1);
        Break;
      end;
      if Checked then FNoAsk.Add(Name);
    end;
    Started := GetTickCount;
    Screen.Cursor := crHourGlass;
    try
      try
        if SqlReturnsRows(Sql) then
        begin
          R := TSdResultSet.Create(S, S.OpenQuery(Sql));
          try
            R.Fetch(QueryPage);
          except
            R.Free;
            raise;
          end;
          FResults.ShowResult(R, Name, GetTickCount - Started);
          Rows := True;
          Msg := CountText(R.RowCount, 'row');
          if not R.Done then Msg := Msg + ' and more';
        end
        else
        begin
          N := S.Execute(Sql);
          if N >= 0 then Msg := CountText(N, 'row') + ' changed' else Msg := 'done';
        end;
        Last := Format('[Done] %s(%d): %s - %s', [Where, LineOffset + L[I].Line + 1, SqlShort(Sql), Msg]);
        FMsgs.Add(Last, P.FileName, LineOffset + L[I].Line + 1);
      except
        on E: Exception do
        begin
          Failed := True;
          Last := Format('[Error] %s(%d): %s', [Where, LineOffset + L[I].Line + 1,
            StringReplace(E.Message, #13#10, ' ', [rfReplaceAll])]);
          FMsgs.Add(Last, P.FileName, LineOffset + L[I].Line + 1);
          App.MarkErrorLine(P, LineOffset + L[I].Line + 1);
        end;
      end;
    finally
      Screen.Cursor := crDefault;
    end;
    if Failed then Break;
  end;
  if Failed then
  begin
    FMsgs.Show;
    App.ShowBottom(BT_MESSAGES, False);
  end
  else if Rows then App.ShowDockPanel(FResultsPanel);
  if Last <> '' then IDE.ShowStatus(Last);
end;

{ a saved connection renamed or deleted (NewName ''): the .sql files bound to it and "Do not ask again" follow - a
  connection made later under the old name is no longer taken for it }
procedure TSdDataTools.Renamed(Sender: TObject; const OldName, NewName: string);
var
  I: Integer;
begin
  I := FNoAsk.IndexOf(OldName);
  if I >= 0 then
    if NewName = '' then FNoAsk.Delete(I) else FNoAsk[I] := NewName;
  for I := FFiles.Count - 1 downto 0 do
    if ValueFromIndex(FFiles, I) = OldName then
      if NewName = '' then FFiles.Delete(I) else FFiles[I] := FFiles.Names[I] + '=' + NewName;
  Follow(TAppBuilder(FMain).ActivePage);
end;

{ New SQL File on a connection (a new .sql page bound to it) and Select Rows of a table (its rows, at once) }
procedure TSdDataTools.NewSql(Sender: TObject; const Connection, Table: string);
var
  Name, Text: string;
  N: Integer;
begin
  N := 1;
  repeat
    Name := 'Query' + IntToStr(N) + '.sql';
    Inc(N);
  until (TAppBuilder(FMain).FindPage(Name) = nil) and (FFiles.IndexOfName(Name) < 0);
  if Table <> '' then Text := 'select * from ' + Table else Text := '';
  FFiles.Values[Name] := Connection;
  TAppBuilder(FMain).NewUntitledPage(Name, Text);
  if Table <> '' then Run(False);
end;

{ the connection opened quietly, its names read once (TSdDataSession) }
function TSdDataTools.Completions(P: TEditorPage; List: TCIItemList; var Start: Integer): Boolean;
var
  S: TSdDataSession;
  Names: TStrings;
  Pos0, D: Integer;
  Table: string;
  It: PCIItem;
  I: Integer;
  Kind: TCIKind;
begin
  Result := False;
  if ConnectionOf(P) = '' then Exit;
  Pos0 := P.Editor.CaretPos;
  Start := Pos0;
  while (Start > 0) and P.Editor.IsIdentChar(P.Editor.CharAt(Start - 1)) do Dec(Start);
  if P.Editor.IsCommentOrString(Pos0 - 1) then Exit;
  S := FExplorer.SessionFor(ConnectionOf(P), True);
  if S = nil then Exit;
  try
    if (Start > 0) and (P.Editor.CharAt(Start - 1) = '.') then
    begin
      D := Start - 1;
      while (D > 0) and P.Editor.IsIdentChar(P.Editor.CharAt(D - 1)) do Dec(D);
      Table := P.Editor.GetRange(D, Start - 1);
      if S.Tables.IndexOf(Table) < 0 then Exit;
      Names := S.FieldNames(Table);
      Kind := ckField;
    end
    else
    begin
      Names := S.Tables;
      Kind := ckType;
    end;
  except
    Exit;
  end;
  for I := 0 to Names.Count - 1 do
  begin
    It := List.Add;
    It^.Name := Names[I];
    It^.Kind := Kind;
  end;
  Result := List.Count > 0;
end;

procedure TSdDataTools.PageMoved(Page: TEditorPage; const Old: string);
begin
  if FFiles.IndexOfName(Old) >= 0 then
  begin
    FFiles.Values[Page.FileName] := FFiles.Values[Old];
    if not SameText(Old, Page.FileName) then FFiles.Values[Old] := '';
  end;
end;

procedure TSdDataTools.Save(Ini: TCustomIniFile);
var
  I: Integer;
begin
  FExplorer.Save(Ini);
  Ini.EraseSection('SQL Files');
  { a named file's: an untitled page's goes with the page }
  for I := 0 to FFiles.Count - 1 do
    if (ExtractFilePath(FFiles.Names[I]) <> '') and (ValueFromIndex(FFiles, I) <> '') then
      Ini.WriteString('SQL Files', FFiles.Names[I], ValueFromIndex(FFiles, I));
  Ini.EraseSection('SQL No Questions');
  for I := 0 to FNoAsk.Count - 1 do Ini.WriteBool('SQL No Questions', FNoAsk[I], True);
end;

procedure TSdDataTools.DumpState(L: TStrings);
var
  App: TAppBuilder;
begin
  App := TAppBuilder(FMain);
  { the Data Explorer: its nodes, '>' per level, and the node chosen }
  L.Add('dataexp=' + UITreeText(FExplorer.Tree, 300) + ' | ' + FExplorer.DebugText);
  L.Add('queryresults=' + FResults.DebugText + ' status=' + FResultsPanel.StatusText);
  L.Add('sqlbar=' + App.cbSqlConnection.Text + ' of ' + App.cbSqlConnection.Items.CommaText + ' runkey=' +
    ShortCutToText(App.aSqlRunStatement.ShortCut) + ' openkey=' + ShortCutToText(App.aOpenFileAtCursor.ShortCut));
  if FExplorer.Tree.Selected <> nil then
    L.Add('dxsel=' + FExplorer.Tree.Selected.Text + ' dxstatus=' + FExplorerPanel.StatusText)
  else
    L.Add('dxsel=');
end;

end.
