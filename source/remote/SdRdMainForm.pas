{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdRdMainForm;

{ D6 Studio Remote Debugger - the agent's window: where it listens, Start with Windows, that whoever
  reaches the port debugs here (as Delphi 6's Remote Debug Server: no key), what it is doing and its
  log. Closing the window or Hide puts it into the notification area, whose icon tells the state and
  shows a balloon when D6 Studio connects; Exit ends the agent (a program being debugged runs on
  without the debugger). The agent's threads report through posted messages: the window is touched on
  its own thread only. }

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, Dialogs, StdCtrls, ExtCtrls, Menus,
  ShellAPI, {$IFDEF UNICODE}WindowsEx, {$ENDIF}SdRdAgent, SdRdConfig;

const
  WM_AGENT_LOG = WM_USER + 1;
  WM_AGENT_STATE = WM_USER + 2;
  WM_TRAY = WM_USER + 3;

type
  TRemoteDebuggerForm = class(TForm)
    lblAddress: TLabel;
    lblPort: TLabel;
    lblTrust: TLabel;
    lblState: TLabel;
    lblAdmin: TLabel;
    lblLog: TLabel;
    cbAddress: TComboBox;
    edPort: TEdit;
    cbAutoStart: TCheckBox;
    lbLog: TListBox;
    pnlFooter: TPanel;
    lnFooter: TShape;
    btnApply: TButton;
    btnHide: TButton;
    btnExit: TButton;
    TrayMenu: TPopupMenu;
    miShow: TMenuItem;
    miExit: TMenuItem;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure cbAutoStartClick(Sender: TObject);
    procedure btnApplyClick(Sender: TObject);
    procedure btnHideClick(Sender: TObject);
    procedure btnExitClick(Sender: TObject);
    procedure miShowClick(Sender: TObject);
  private
    FConfig: TRdConfig;
    FAgent: TRdAgent;
    FHidden: Boolean;                // -Hidden: no window, no icon
    FNoFind: Boolean;                // -NoFind: D6 Studio's Find gets no answer
    FExiting: Boolean;
    FTray: Boolean;
    FLogLock: TRTLCriticalSection;
    FPending: TStringList;           // log lines from the agent's threads
    FLastState: TRdAgentState;
    FListenError: string;
    procedure ReadCommandLine;
    procedure ShowSettings;
    function StartAgent: Boolean;
    procedure StopAgent;
    procedure AgentLog(Sender: TObject; const Text: string);
    procedure AgentState(Sender: TObject);
    procedure WMAgentLog(var Msg: TMessage); message WM_AGENT_LOG;
    procedure WMAgentState(var Msg: TMessage); message WM_AGENT_STATE;
    procedure WMTray(var Msg: TMessage); message WM_TRAY;
    procedure WMSysCommand(var Msg: TWMSysCommand); message WM_SYSCOMMAND;
    procedure Tray(Op: DWORD; const Balloon: string = '');
    function StateText: string;
    procedure ShowWindowAgain;
    procedure AddLog(const Text: string);
  end;

var
  RemoteDebuggerForm: TRemoteDebuggerForm;

implementation

uses
  SdRdProto, Utf8Mode{$IFDEF UNICODE}, UITypes{$ENDIF};

{$R *.dfm}

const
  MaxLogLines = 1000;
  AllAddresses = 'All addresses';

{ the process runs with a full administrator's token (Windows Vista and later); on Windows XP, which
  has no elevation, True }
function Elevated: Boolean;
const
  TokenElevation = 20;
var
  Token: THandle;
  Value, N: DWORD;
begin
  Result := True;
  if not OpenProcessToken(GetCurrentProcess, TOKEN_QUERY, Token) then Exit;
  try
    if GetTokenInformation(Token, TTokenInformationClass(TokenElevation), @Value, SizeOf(Value), N) then
      Result := Value <> 0;
  finally
    CloseHandle(Token);
  end;
end;

procedure TRemoteDebuggerForm.FormCreate(Sender: TObject);
begin
  InitializeCriticalSection(FLogLock);
  FPending := TStringList.Create;
  FConfig := TRdConfig.Create;
  FConfig.Load;
  ReadCommandLine;
  RdLocalAddresses(cbAddress.Items);
  cbAddress.Items.Insert(0, AllAddresses);
  ShowSettings;
  lblAdmin.Visible := not Elevated;
  if FHidden then Application.ShowMainForm := False
  else
  begin
    Tray(NIM_ADD);
    if FindCmdLineSwitch('Minimized', ['-', '/'], True) then Application.ShowMainForm := False;
  end;
  StartAgent;
end;

procedure TRemoteDebuggerForm.FormDestroy(Sender: TObject);
begin
  StopAgent;
  if FTray then Tray(NIM_DELETE);
  FConfig.Free;
  FPending.Free;
  DeleteCriticalSection(FLogLock);
end;

{ -Address, -Port: for this run; -Hidden; -NoFind }
procedure TRemoteDebuggerForm.ReadCommandLine;
var
  I: Integer;
  S: string;
begin
  I := 1;
  while I <= ParamCount do
  begin
    S := LowerCase(ParamStr(I));
    if (S <> '') and ((S[1] = '-') or (S[1] = '/')) then Delete(S, 1, 1);
    if S = 'hidden' then FHidden := True
    else if S = 'nofind' then FNoFind := True
    else if (S = 'address') and (I < ParamCount) then
    begin
      Inc(I);
      FConfig.Address := ParamStr(I);
    end
    else if (S = 'port') and (I < ParamCount) then
    begin
      Inc(I);
      FConfig.Port := StrToIntDef(ParamStr(I), FConfig.Port);
    end;
    Inc(I);
  end;
end;

procedure TRemoteDebuggerForm.ShowSettings;
begin
  if FConfig.Address = '' then cbAddress.ItemIndex := 0
  else
  begin
    if cbAddress.Items.IndexOf(FConfig.Address) < 0 then cbAddress.Items.Add(FConfig.Address);
    cbAddress.ItemIndex := cbAddress.Items.IndexOf(FConfig.Address);
  end;
  edPort.Text := IntToStr(FConfig.Port);
  cbAutoStart.OnClick := nil;
  cbAutoStart.Checked := FConfig.AutoStart;
  cbAutoStart.OnClick := cbAutoStartClick;
end;

function TRemoteDebuggerForm.StartAgent: Boolean;
begin
  StopAgent;
  FAgent := TRdAgent.Create(FConfig.Address, FConfig.Port);
  FAgent.OnLog := AgentLog;
  FAgent.OnState := AgentState;
  FAgent.Findable := not FNoFind;
  Result := FAgent.Start(FListenError);
  if not Result then AddLog('Cannot listen: ' + FListenError) else FListenError := '';
  PostMessage(Handle, WM_AGENT_STATE, 0, 0);
end;

procedure TRemoteDebuggerForm.StopAgent;
begin
  FreeAndNil(FAgent);
end;

procedure TRemoteDebuggerForm.AgentLog(Sender: TObject; const Text: string);
begin
  EnterCriticalSection(FLogLock);
  try
    FPending.Add(FormatDateTime('hh:nn:ss  ', Now) + Text);
  finally
    LeaveCriticalSection(FLogLock);
  end;
  PostMessage(Handle, WM_AGENT_LOG, 0, 0);
end;

procedure TRemoteDebuggerForm.AgentState(Sender: TObject);
begin
  PostMessage(Handle, WM_AGENT_STATE, 0, 0);
end;

procedure TRemoteDebuggerForm.AddLog(const Text: string);
begin
  lbLog.Items.BeginUpdate;
  try
    while lbLog.Items.Count >= MaxLogLines do lbLog.Items.Delete(0);
    lbLog.Items.Add(Text);
  finally
    lbLog.Items.EndUpdate;
  end;
  lbLog.TopIndex := lbLog.Items.Count - 1;
end;

procedure TRemoteDebuggerForm.WMAgentLog(var Msg: TMessage);
var
  Lines: TStringList;
  I: Integer;
begin
  Lines := TStringList.Create;
  try
    EnterCriticalSection(FLogLock);
    try
      Lines.Assign(FPending);
      FPending.Clear;
    finally
      LeaveCriticalSection(FLogLock);
    end;
    for I := 0 to Lines.Count - 1 do AddLog(Lines[I]);
  finally
    Lines.Free;
  end;
end;

function TRemoteDebuggerForm.StateText: string;
begin
  if FAgent = nil then
    Result := 'Not listening'
  else
    case FAgent.State of
      asListening: Result := Format('Listening on port %d: waiting for D6 Studio', [FAgent.Port]);
      asConnected: Result := 'Connected: ' + FAgent.Client;
      asDebugging: Result := 'Debugging for ' + FAgent.Client;
    else
      if FListenError <> '' then Result := 'Not listening: ' + FListenError else Result := 'Not listening';
    end;
end;

procedure TRemoteDebuggerForm.WMAgentState(var Msg: TMessage);
var
  S: TRdAgentState;
begin
  lblState.Caption := StateText;
  if FAgent = nil then Exit;
  S := FAgent.State;
  if FTray then
    if (S = asConnected) and (FLastState = asListening) then Tray(NIM_MODIFY, StateText)
    else Tray(NIM_MODIFY);
  FLastState := S;
end;

{ a text of this program's code page as UTF-16 (a Win64 build's strings are UTF-16 already) }
function WideText(const S: string): WideString;
begin
  Result := {$IFDEF UNICODE}S{$ELSE}CodePageToWide(S, CP_ACP){$ENDIF};
end;

{ the icon in the notification area: added, its tip changed (a balloon with it when Balloon is given),
  removed }
procedure TRemoteDebuggerForm.Tray(Op: DWORD; const Balloon: string);
var
  D: TNotifyIconData4W;
  W: WideString;
  Ok: Boolean;
begin
  FillChar(D, SizeOf(D), 0);
  { Windows XP's shell takes the structure without Vista's last field (hBalloonIcon) only }
  if Win32MajorVersion < 6 then D.cbSize := SizeOf(D) - SizeOf(HICON) else D.cbSize := SizeOf(D);
  D.Wnd := Handle;
  D.uID := 1;
  D.uFlags := NIF_MESSAGE or NIF_ICON or NIF_TIP;
  D.uCallbackMessage := WM_TRAY;
  D.hIcon := Application.Icon.Handle;
  W := WideText(Copy('D6 Studio Remote Debugger - ' + StateText, 1, 127));
  Move(PWideChar(W)^, D.szTip, Length(W) * SizeOf(WideChar));
  if Balloon <> '' then
  begin
    D.uFlags := D.uFlags or NIF_INFO;
    D.dwInfoFlags := NIIF_INFO;
    W := WideText(Copy(Balloon, 1, 255));
    Move(PWideChar(W)^, D.szInfo, Length(W) * SizeOf(WideChar));
    W := WideText('D6 Studio Remote Debugger');
    Move(PWideChar(W)^, D.szInfoTitle, Length(W) * SizeOf(WideChar));
  end;
  Ok := Shell_NotifyIconW(Op, PNotifyIconDataW(@D));
  if Op = NIM_ADD then FTray := Ok
  else if Op = NIM_DELETE then FTray := False;
end;

procedure TRemoteDebuggerForm.WMTray(var Msg: TMessage);
var
  P: TPoint;
begin
  case Msg.LParam of
    WM_LBUTTONDBLCLK:
      ShowWindowAgain;
    WM_RBUTTONUP:
      begin
        GetCursorPos(P);
        SetForegroundWindow(Handle);
        TrayMenu.Popup(P.X, P.Y);
        PostMessage(Handle, WM_NULL, 0, 0);
      end;
  end;
end;

{ minimized: into the notification area }
procedure TRemoteDebuggerForm.WMSysCommand(var Msg: TWMSysCommand);
begin
  if (Msg.CmdType and $FFF0 = SC_MINIMIZE) and FTray then
  begin
    Hide;
    Msg.Result := 0;
  end
  else
    inherited;
end;

procedure TRemoteDebuggerForm.ShowWindowAgain;
begin
  Show;
  WindowState := wsNormal;
  Application.Restore;
  SetForegroundWindow(Handle);
end;

procedure TRemoteDebuggerForm.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  CanClose := FExiting or not FTray;
  if not CanClose then Hide;
end;

procedure TRemoteDebuggerForm.cbAutoStartClick(Sender: TObject);
begin
  FConfig.SetAutoStart(cbAutoStart.Checked);
end;

procedure TRemoteDebuggerForm.btnApplyClick(Sender: TObject);
var
  Port: Integer;
begin
  Port := StrToIntDef(Trim(edPort.Text), 0);
  if (Port < 1) or (Port > 65535) then
  begin
    MessageDlg('The port is a number from 1 to 65535.', mtError, [mbOK], 0);
    edPort.SetFocus;
    Exit;
  end;
  if (FAgent <> nil) and (FAgent.State in [asConnected, asDebugging]) and (MessageDlg(Format('Listening anew ' +
    'disconnects %s (a program it debugs runs on without the debugger).'#13#10#13#10'Go on?', [FAgent.Client]),
    mtConfirmation, [mbYes, mbNo], 0) <> mrYes) then Exit;
  if cbAddress.ItemIndex <= 0 then FConfig.Address := '' else FConfig.Address := cbAddress.Text;
  FConfig.Port := Port;
  FConfig.Save;
  StartAgent;
end;

procedure TRemoteDebuggerForm.btnHideClick(Sender: TObject);
begin
  if FTray then Hide else WindowState := wsMinimized;
end;

procedure TRemoteDebuggerForm.btnExitClick(Sender: TObject);
begin
  if (FAgent <> nil) and (FAgent.State = asDebugging) and (MessageDlg(Format('D6 Studio on %s is debugging a ' +
    'program here. Exit lets the program run on without the debugger.'#13#10#13#10'Exit?', [FAgent.Client]),
    mtConfirmation, [mbYes, mbNo], 0) <> mrYes) then Exit;
  FExiting := True;
  Close;
end;

procedure TRemoteDebuggerForm.miShowClick(Sender: TObject);
begin
  ShowWindowAgain;
end;

end.
