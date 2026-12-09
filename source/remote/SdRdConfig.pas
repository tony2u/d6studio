{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdRdConfig;

{ D6 Studio Remote Debugger - the agent's settings: the address and port it listens on, in
  D6RemoteDebugger.ini beside the program, or in the user's local application data folder
  (D6RemoteDebugger\) when that folder cannot be written. Start with Windows is the user's Run key. }

interface

uses
  Windows, SysUtils;

type
  TRdConfig = class
  private
    FFileName: string;
  public
    Address: string;          // '' every IPv4 address of the machine
    Port: Word;
    constructor Create;
    procedure Load;
    procedure Save;
    function AutoStart: Boolean;
    procedure SetAutoStart(Value: Boolean);
    property FileName: string read FFileName;
  end;

implementation

uses
  IniFiles, Registry, SdRdProto{$IFNDEF UNICODE}, SdFileNames{$ENDIF};

const
  Section = 'Agent';
  RunKey = 'Software\Microsoft\Windows\CurrentVersion\Run';
  RunValue = 'D6 Studio Remote Debugger';

{ a folder the program may write into: its own, else the user's local application data }
function SettingsFolder: string;
var
  Probe: string;
  H: THandle;
begin
  Result := ExtractFilePath(ParamStr(0));
  Probe := Result + '~rdprobe.tmp';
  H := CreateFile(PChar(Probe), GENERIC_WRITE or _DELETE, 0, nil, CREATE_ALWAYS, FILE_FLAG_DELETE_ON_CLOSE, 0);
  if H <> INVALID_HANDLE_VALUE then
  begin
    CloseHandle(H);
    Exit;
  end;
  if LocalAppDataDir = '' then Exit;
  Result := LocalAppDataDir + 'D6RemoteDebugger\';
  ForceDirectoriesU(Result);
end;

constructor TRdConfig.Create;
begin
  inherited Create;
  FFileName := SettingsFolder + 'D6RemoteDebugger.ini';
  Port := RdDefaultPort;
end;

procedure TRdConfig.Load;
var
  Ini: TIniFile;
begin
  Ini := TIniFile.Create(FFileName);
  try
    Address := Ini.ReadString(Section, 'Address', '');
    Port := Ini.ReadInteger(Section, 'Port', RdDefaultPort);
  finally
    Ini.Free;
  end;
end;

procedure TRdConfig.Save;
var
  Ini: TIniFile;
begin
  Ini := TIniFile.Create(FFileName);
  try
    Ini.WriteString(Section, 'Address', Address);
    Ini.WriteInteger(Section, 'Port', Port);
  finally
    Ini.Free;
  end;
end;

function TRdConfig.AutoStart: Boolean;
var
  R: TRegistry;
begin
  R := TRegistry.Create(KEY_READ);
  try
    R.RootKey := HKEY_CURRENT_USER;
    Result := R.OpenKeyReadOnly(RunKey) and R.ValueExists(RunValue);
  finally
    R.Free;
  end;
end;

procedure TRdConfig.SetAutoStart(Value: Boolean);
var
  R: TRegistry;
begin
  R := TRegistry.Create;
  try
    R.RootKey := HKEY_CURRENT_USER;
    if not R.OpenKey(RunKey, True) then Exit;
    if Value then R.WriteString(RunValue, '"' + ParamStr(0) + '" -Minimized')
    else if R.ValueExists(RunValue) then R.DeleteValue(RunValue);
  finally
    R.Free;
  end;
end;

end.
