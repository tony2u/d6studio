{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit AiHost;

{ The harness in the IDE: its settings (the registry, under the IDE's own key) and the sessions
  made from them - the backend the settings name (default Claude; the units of the backends
  register them), the IDE's tools and the system prompt. }

interface

uses
  Windows, SysUtils, Classes, AiCore, AiAgent;

const
  SettingsSubKey = 'AI Harness';
  DefaultBackendId = 'Claude';

type
  { values under HKEY_CURRENT_USER\<the IDE's base key>\AI Harness }
  TAiRegistrySettings = class(TAiSettings)
  private
    FKey: string;
  public
    constructor Create(const AKey: string);
    function ReadString(const Name, Default: string): string; override;
    procedure WriteString(const Name, Value: string); override;
    property Key: string read FKey;
  end;

{ the harness's settings (made at the first call) }
function HarnessSettings: TAiSettings;
procedure FreeHarnessSettings;
{ the provider the settings name (else the default one), and a backend for it }
function SelectedProvider: TAiProvider;
function NewBackend: TAiBackend;
{ the tools of the harness }
function NewTools: TAiToolList;
{ the tools of a sub-agent (AiAgents): the harness's but run_agents and ask_user }
function NewAgentTools: TAiToolList;
{ the system prompt for the active project: with its instruction files (Files, may be nil: their
  names) }
function ProjectSystemPrompt(Files: TStrings): string;
{ a session with the selected backend, the tools and the system prompt }
function NewSession: TAiSession;
{ the settings of a session that a chat's next message goes with: the tool rounds, the compile after changes and the
  cost limit - CostFactor times the setting (Continue past the limit raises it) }
procedure ApplySessionSettings(S: TAiSession; CostFactor: Integer);
{ how a session's checkpoints read a file: its editor buffer, else the disk (the caller owns it) }
function NewTextAccess: TAiTextAccess;
{ the setting CostLimit: a chat's cost limit in US dollars ('2.50'; 0 or none: no limit) }
function CostLimitSetting: Double;
{ the setting CheckAfterChanges: a turn that changed code ends with a compile of the project (default
  on) }
function CheckAfterChangesSetting: Boolean;

implementation

uses
  ToolsAPI, AiText, AiClaude, AiOpenAI, AiCompat, AiIde, AiPrompt, AiCodeTools, AiCompile, AiFormTools, AiOptionTools,
  AiProjectTools, AiDebugTools, AiGitTools, AiStudioTools, AiAgents;

type
  { a file's text as the IDE has it: its editor buffer, else the disk }
  TIdeTextAccess = class(TAiTextAccess)
  public
    function ReadText(const FileName: string; out Exists: Boolean): string; override;
  end;

var
  FSettings: TAiSettings;

function TIdeTextAccess.ReadText(const FileName: string; out Exists: Boolean): string;
var
  FromEditor, Modified: Boolean;
begin
  Exists := (FindSourceEditor(FileName) <> nil) or FileExists(FileName);
  if Exists then Result := ReadFileUtf8(FileName, FromEditor, Modified) else Result := '';
end;

function NewTextAccess: TAiTextAccess;
begin
  Result := TIdeTextAccess.Create;
end;

constructor TAiRegistrySettings.Create(const AKey: string);
begin
  inherited Create;
  FKey := AKey;
end;

function TAiRegistrySettings.ReadString(const Name, Default: string): string;
begin
  Result := KitReadRegString(FKey, Name, Default);
end;

procedure TAiRegistrySettings.WriteString(const Name, Value: string);
begin
  KitWriteRegString(FKey, Name, Value);
end;

function HarnessSettings: TAiSettings;
begin
  if FSettings = nil then
    FSettings := TAiRegistrySettings.Create(KitIdeRegKey(SettingsSubKey, 'Software\D6AiHarness'));
  Result := FSettings;
end;

procedure FreeHarnessSettings;
begin
  FreeAndNil(FSettings);
end;

function SelectedProvider: TAiProvider;
begin
  Result := FindAiProvider(HarnessSettings.ReadString('Backend', DefaultBackendId));
  if Result = nil then Result := FindAiProvider(DefaultBackendId);
  if (Result = nil) and (AiProviderCount > 0) then Result := AiProvider(0);
end;

function NewBackend: TAiBackend;
var
  P: TAiProvider;
begin
  P := SelectedProvider;
  if P = nil then raise Exception.Create('No AI provider is registered.');
  Result := P.NewBackend(HarnessSettings);
end;

function NewTools: TAiToolList;
begin
  Result := NewAgentTools;
  AddAgentTools(Result);
  AddChatTools(Result);
end;

function NewAgentTools: TAiToolList;
begin
  Result := TAiToolList.Create;
  AddCodeTools(Result);
  AddCompileTools(Result);
  AddFormTools(Result);
  AddOptionTools(Result);
  AddProjectTools(Result);
  AddDebugTools(Result);
  AddGitTools(Result);
  { D6 Studio's own: none in Delphi 6's IDE }
  AddStudioTools(Result);
end;

function ProjectSystemPrompt(Files: TStrings): string;
var
  P: IOTAProject;
  F: string;
begin
  P := ActiveProject;
  if P <> nil then F := KitProjectFile(P) else F := '';
  Result := SystemPrompt(IdeName, ProjectInstructions(F, Files));
end;

function CostLimitSetting: Double;
begin
  if not ParseDollars(HarnessSettings.ReadString('CostLimit', '0'), Result) then Result := 0;
end;

function CheckAfterChangesSetting: Boolean;
begin
  Result := HarnessSettings.ReadBool('CheckAfterChanges', True);
end;

function NewSession: TAiSession;
begin
  Result := TAiSession.Create(NewBackend, NewTools, ProjectSystemPrompt(nil));
  ApplySessionSettings(Result, 1);
  Result.Files := NewTextAccess;
end;

procedure ApplySessionSettings(S: TAiSession; CostFactor: Integer);
begin
  S.MaxRounds := HarnessSettings.ReadInteger('MaxRounds', 60);
  S.CheckCode := CheckAfterChangesSetting;
  S.CostLimit := CostLimitSetting * CostFactor;
end;

initialization
finalization
  FreeHarnessSettings;
end.