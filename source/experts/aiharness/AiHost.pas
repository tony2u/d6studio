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
  SoundWhenNeededName = 'SoundWhenNeeded';
  { the setting of the chat window's following the active project (Chats' Follow the Active Project; default on) }
  FollowProjectName = 'FollowProject';
  { the chat window's colours: Light (the default) or Dark (AiUI's ColoursValues) }
  ColoursName = 'Colours';
  { the conversation's and the input box's font: its name ('': the code editor's; no setting: ConversationFontName)
    and size (0 or no setting: 9) - ReadConversationFont }
  FontNameSetting = 'FontName';
  FontSizeSetting = 'FontSize';
  ConversationFontSize = 9;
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
{ the setting SoundWhenNeeded: a sound with the taskbar's signal when the assistant needs the user (default off) }
function SoundWhenNeededSetting: Boolean;
{ the settings FontName and FontSize of Settings, as Settings shows them: the conversation's font ('': the code editor's
  name; Size 0: the default, ConversationFontSize) }
procedure ReadConversationFont(Settings: TAiSettings; out Name: string; out Size: Integer);
{ the conversation's font when the settings name none, or one that is not installed: JetBrains Mono, which the setups
  install, else Consolas }
function ConversationFontName: string;
{ once: the settings of a version before 1.9.4.0 that kept its default font, Courier New 9, given the new default
  (the setting FontDefaultChecked) }
procedure UpdateConversationFontDefault;
{ the settings files the user trusted, as they were then (the setting TrustedSettings: entries 'file*hash', AiRules) }
procedure ReadTrustedSettings(L: TStrings);
procedure WriteTrustedSettings(L: TStrings);
{ the settings file F (an IDE string) trusted as it is now }
function SettingsTrusted(const F: string): Boolean;
{ F trusted as it is now (Trust), or no longer, in TrustedSettings }
procedure TrustSettings(const F: string; Trust: Boolean);

implementation

uses
  Forms, ToolsAPI, AiText, AiClaude, AiOpenAI, AiCompat, AiIde, AiPrompt, AiCodeTools, AiCompile, AiFormTools, AiOptionTools,
  AiProjectTools, AiDebugTools, AiGitTools, AiCommandTools, AiWebTools, AiStudioTools, AiAgents, AiRules, AiCommands,
  AiLibraryTools, AiIdeCommandTools, Contnrs;

type
  { a file's text as the IDE has it: its editor buffer, else the disk }
  TIdeTextAccess = class(TAiTextAccess)
  public
    function ReadText(const FileName: string; out Exists: Boolean): string; override;
  end;

  { the session's check after a turn: the project's afterTurn hooks }
  THookHost = class
  public
    function TurnCheck(Context: TAiToolContext; out Ran: Integer): string;
  end;

var
  FSettings: TAiSettings;
  FHookHost: THookHost;

function THookHost.TurnCheck(Context: TAiToolContext; out Ran: Integer): string;
begin
  Result := RunHooks(Context, heAfterTurn, '', Ran);
end;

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
  AddLibraryTools(Result);
  AddIdeCommandTools(Result);
  AddDebugTools(Result);
  AddGitTools(Result);
  AddCommandTools(Result);
  AddWebTools(Result, HarnessSettings);
  { D6 Studio's own: none in Delphi 6's IDE }
  AddStudioTools(Result);
  UpdateProjectTools(Result, nil);
end;

function ProjectSystemPrompt(Files: TStrings): string;
var
  F: string;
  Skills: TObjectList;
begin
  F := KitProjectFile(ActiveProject);
  Skills := TObjectList.Create(True);
  try
    ListSkills(F, Skills);
    Result := SystemPrompt(IdeName, ProjectInstructions(F, Files), SkillsPrompt(Skills));
  finally
    Skills.Free;
  end;
end;

function CostLimitSetting: Double;
begin
  if not ParseDollars(HarnessSettings.ReadString('CostLimit', '0'), Result) then Result := 0;
end;

function CheckAfterChangesSetting: Boolean;
begin
  Result := HarnessSettings.ReadBool('CheckAfterChanges', True);
end;

function SoundWhenNeededSetting: Boolean;
begin
  Result := HarnessSettings.ReadBool(SoundWhenNeededName, False);
end;

function FontInstalled(const Name: string): Boolean;
begin
  Result := (Screen = nil) or (Screen.Fonts.IndexOf(Name) >= 0);
end;

function ConversationFontName: string;
begin
  if FontInstalled('JetBrains Mono') then Result := 'JetBrains Mono' else Result := 'Consolas';
end;

procedure ReadConversationFont(Settings: TAiSettings; out Name: string; out Size: Integer);
begin
  Name := Settings.ReadString(FontNameSetting, '?');
  if Name = '?' then Name := ConversationFontName
  else if (Name <> '') and not FontInstalled(Name) then Name := ConversationFontName;
  Size := Settings.ReadInteger(FontSizeSetting, 0);
end;

const
  FontDefaultChecked = 'FontDefaultChecked';

procedure UpdateConversationFontDefault;
begin
  if HarnessSettings.ReadBool(FontDefaultChecked, False) then Exit;
  if SameText(HarnessSettings.ReadString(FontNameSetting, ''), 'Courier New') and
    (HarnessSettings.ReadInteger(FontSizeSetting, 0) in [0, ConversationFontSize]) then
    HarnessSettings.WriteString(FontNameSetting, ConversationFontName);
  HarnessSettings.WriteBool(FontDefaultChecked, True);
end;

const
  TrustedSetting = 'TrustedSettings';

{ the entries are separated by '|', which no file name holds }
procedure ReadTrustedSettings(L: TStrings);
begin
  L.Clear;
  AiSplitFields(HarnessSettings.ReadString(TrustedSetting, ''), '|', L);
  if (L.Count = 1) and (L[0] = '') then L.Clear;
end;

procedure WriteTrustedSettings(L: TStrings);
var
  I: Integer;
  S: string;
begin
  S := '';
  for I := 0 to L.Count - 1 do
  begin
    if S <> '' then S := S + '|';
    S := S + L[I];
  end;
  HarnessSettings.WriteString(TrustedSetting, S);
end;

function SettingsTrusted(const F: string): Boolean;
var
  L: TStringList;
begin
  L := TStringList.Create;
  try
    ReadTrustedSettings(L);
    Result := IsTrusted(L, F);
  finally
    L.Free;
  end;
end;

procedure TrustSettings(const F: string; Trust: Boolean);
var
  L: TStringList;
begin
  L := TStringList.Create;
  try
    ReadTrustedSettings(L);
    TrustFile(L, F, Trust);
    WriteTrustedSettings(L);
  finally
    L.Free;
  end;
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
  if FHookHost = nil then FHookHost := THookHost.Create;
  S.TurnCheck := FHookHost.TurnCheck;
end;

initialization
finalization
  FreeHarnessSettings;
  FreeAndNil(FHookHost);
end.
