{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdOtaPalette;

{ D6 Studio - Delphi 6's component palette as experts reach it.
  Experts read Delphi's palette through its main form, past the Open Tools API:
  Application.FindComponent('AppBuilder'), then the components TabControl (the pages: Tabs,
  TabIndex, OnChange) and Palette (the tools of the page shown, through the published properties
  of Palettes.TPalette: SelectedIndex, PalToolCount, SelectedToolName, SelectedTool, Selector,
  OnChange). CompBar lists every component so, and drops one by choosing its tool and clicking
  on the form.
  D6 Studio has no palette (the Components view replaced it). TSdIdePalette makes the two with
  Delphi's names, owned by the main form, in a panel that is never shown - an expert that sets
  TabControl.Visible shows nothing -, and fills them from SdDesignHost's palette: the pages and
  tools the Components view shows, hidden ones left out. A tool chosen through them is placed by
  the next left click on the designed form (SdFormDesigner.PaletteToolHook, set by the main
  form), as Delphi's palette does; then the selector is down again (Shift keeps the tool). }

interface

uses
  SysUtils, Classes, Controls, ComCtrls, Buttons, ExtCtrls, SdDesignHost, SdPaletteEngine;

type
  { Palettes.TPalette's published face: the tools of the page shown }
  TSdPalette = class(TCustomControl)
  private
    FTools: TList;                     // TPaletteItem of the page shown
    FSelectedIndex: Integer;           // -1: none, the selector is down
    FSelector: TSpeedButton;
    FEngine: TSdPaletteEngine;
    FOnChange: TNotifyEvent;
    procedure SetSelectedIndex(Value: Integer);
    procedure SetEngine(Value: TSdPaletteEngine);
    procedure EngineChanged(Sender: TObject; Change: TSdPaletteChange);
    procedure SyncTool;
    function GetSelectedToolName: string;
    function GetSelectedTool: TPersistent;
    function GetPalToolCount: Integer;
    procedure SelectorClick(Sender: TObject);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { the tools of a page (TPaletteItem; nil: none), none of the page before chosen }
    procedure ShowTools(Tools: TList);
    { the tool chosen; nil: the selector }
    function SelectedItem: TPaletteItem;
    { the palette engine, whose tool the selection is (it outlives the palette) }
    property Engine: TSdPaletteEngine read FEngine write SetEngine;
  published
    property Align;
    property AutoSize;
    property SelectedIndex: Integer read FSelectedIndex write SetSelectedIndex;
    { the chosen tool's class name (a component template: its name; the Frames tool: Frames),
      '' for the selector }
    property SelectedToolName: string read GetSelectedToolName;
    { Delphi's is its TPaletteItem: nil here - GetStrProp of it gives '' there as here }
    property SelectedTool: TPersistent read GetSelectedTool;
    { the selector button: its Click chooses no tool }
    property Selector: TSpeedButton read FSelector write FSelector;
    property PalToolCount: Integer read GetPalToolCount;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    property OnMouseWheel;
  end;

  { the main form's hidden palette }
  TSdIdePalette = class
  private
    FHost: TPanel;
    FEngine: TSdPaletteEngine;
    FTabs: TTabControl;
    FPalette: TSdPalette;
    FPages: TList;                     // the TPalettePage of each tab
    procedure TabsChange(Sender: TObject);
    procedure EngineChanged(Sender: TObject; Change: TSdPaletteChange);
  public
    { Form: the main form, the components' owner (their names are Delphi's) and parent; Engine: its
      palette engine, which outlives it }
    constructor Create(Form: TWinControl; Engine: TSdPaletteEngine);
    destructor Destroy; override;
    { the palette changed (the engine's pcPages): the pages and tools again, the page shown kept }
    procedure Reload;
    function SelectedItem: TPaletteItem;
    { after a tool was placed: the selector down again }
    procedure ClearSelection;
    { test mode: 'pages=n tab=name tools=n selected=name' }
    function DebugText: string;
    property Palette: TSdPalette read FPalette;
    property Tabs: TTabControl read FTabs;
  end;

implementation

{ ---------------------------------------------------------------- TSdPalette }

constructor TSdPalette.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FTools := TList.Create;
  FSelectedIndex := -1;
  FSelector := TSpeedButton.Create(Self);
  FSelector.GroupIndex := 1;
  FSelector.AllowAllUp := True;
  FSelector.Down := True;
  FSelector.OnClick := SelectorClick;
  FSelector.Parent := Self;
end;

destructor TSdPalette.Destroy;
begin
  Engine := nil;
  FreeAndNil(FTools);
  inherited;
end;

procedure TSdPalette.SetEngine(Value: TSdPaletteEngine);
begin
  if FEngine = Value then Exit;
  if FEngine <> nil then FEngine.RemoveListener(EngineChanged);
  FEngine := Value;
  if FEngine <> nil then FEngine.AddListener(EngineChanged);
end;

procedure TSdPalette.EngineChanged(Sender: TObject; Change: TSdPaletteChange);
begin
  if Change = pcTool then SyncTool;
end;

{ the engine's tool selected while it is one of the page's tools (the palette bar may have chosen it), else the
  selector down; OnChange when that changes, as Delphi's palette tells its listeners }
procedure TSdPalette.SyncTool;
var
  I: Integer;
begin
  I := -1;
  if (FEngine <> nil) and (FEngine.Tool <> nil) then I := FTools.IndexOf(FEngine.Tool);
  if I = FSelectedIndex then Exit;
  FSelectedIndex := I;
  FSelector.Down := I < 0;
  if Assigned(FOnChange) then FOnChange(Self);
end;

procedure TSdPalette.ShowTools(Tools: TList);
begin
  if FSelectedIndex >= 0 then SetSelectedIndex(-1);     // a tool of the page before: chosen no more
  FTools.Clear;
  if Tools <> nil then FTools.Assign(Tools);
  SyncTool;
end;

function TSdPalette.SelectedItem: TPaletteItem;
begin
  if (FTools <> nil) and (FSelectedIndex >= 0) and (FSelectedIndex < FTools.Count) then
    Result := TPaletteItem(FTools[FSelectedIndex])
  else
    Result := nil;
end;

{ the engine's tool: the item, or none (the selector) }
procedure TSdPalette.SetSelectedIndex(Value: Integer);
begin
  if (Value < 0) or (Value >= FTools.Count) then Value := -1;
  if Value = FSelectedIndex then Exit;
  FSelectedIndex := Value;
  FSelector.Down := Value < 0;
  if FEngine <> nil then FEngine.ChooseTool(SelectedItem);
  if Assigned(FOnChange) then FOnChange(Self);
end;

{ a template's name, Frames for the Frames tool, as Delphi's }
function TSdPalette.GetSelectedToolName: string;
begin
  if SelectedItem = nil then Result := '' else Result := ItemTitle(SelectedItem);
end;

function TSdPalette.GetSelectedTool: TPersistent;
begin
  Result := nil;
end;

function TSdPalette.GetPalToolCount: Integer;
begin
  Result := FTools.Count;
end;

procedure TSdPalette.SelectorClick(Sender: TObject);
begin
  SetSelectedIndex(-1);
end;

{ ---------------------------------------------------------------- TSdIdePalette }

constructor TSdIdePalette.Create(Form: TWinControl; Engine: TSdPaletteEngine);
begin
  inherited Create;
  FEngine := Engine;
  FPages := TList.Create;
  FHost := TPanel.Create(Form);
  { no ParentBackground in D6's VCL: the panel fills with its own Color }
  FHost.Visible := False;
  FHost.Parent := Form;
  FTabs := TTabControl.Create(Form);
  FTabs.Name := 'TabControl';
  FTabs.Parent := FHost;
  FTabs.OnChange := TabsChange;
  FPalette := TSdPalette.Create(Form);
  FPalette.Name := 'Palette';
  FPalette.Parent := FTabs;
  FPalette.Align := alClient;
  FPalette.Engine := Engine;
  FEngine.AddListener(EngineChanged);
  Reload;
end;

destructor TSdIdePalette.Destroy;
begin
  FEngine.RemoveListener(EngineChanged);
  FPages.Free;
  inherited;
end;

{ its pages again at every change of the palette, also inside a batch of packages: the pages may be gone }
procedure TSdIdePalette.EngineChanged(Sender: TObject; Change: TSdPaletteChange);
begin
  if Change = pcPages then Reload;
end;

procedure TSdIdePalette.Reload;
var
  I: Integer;
  Shown: string;
  Pages: TStringList;
begin
  if FTabs.TabIndex >= 0 then Shown := FTabs.Tabs[FTabs.TabIndex] else Shown := '';
  FPages.Clear;
  Pages := TStringList.Create;
  FTabs.Tabs.BeginUpdate;
  try
    FEngine.GetPages(Pages);
    FTabs.Tabs.Clear;
    for I := 0 to Pages.Count - 1 do
    begin
      FPages.Add(Pages.Objects[I]);
      FTabs.Tabs.Add(Pages[I]);
    end;
  finally
    FTabs.Tabs.EndUpdate;
    Pages.Free;
  end;
  I := FTabs.Tabs.IndexOf(Shown);
  if (I < 0) and (FTabs.Tabs.Count > 0) then I := 0;
  FTabs.TabIndex := I;
  TabsChange(FTabs);
end;

{ the tab control's OnChange: experts call it themselves after setting TabIndex, as Delphi's
  palette needs it }
procedure TSdIdePalette.TabsChange(Sender: TObject);
var
  I: Integer;
  Tools: TList;
begin
  I := FTabs.TabIndex;
  Tools := TList.Create;
  try
    if (I >= 0) and (I < FPages.Count) then FEngine.GetPageItems(TPalettePage(FPages[I]), Tools);
    FPalette.ShowTools(Tools);
  finally
    Tools.Free;
  end;
end;

function TSdIdePalette.SelectedItem: TPaletteItem;
begin
  Result := FPalette.SelectedItem;
end;

procedure TSdIdePalette.ClearSelection;
begin
  FPalette.SelectedIndex := -1;
end;

function TSdIdePalette.DebugText: string;
var
  Tab: string;
begin
  if FTabs.TabIndex >= 0 then Tab := FTabs.Tabs[FTabs.TabIndex] else Tab := '';
  Result := Format('pages=%d tab=%s tools=%d selected=%s', [FTabs.Tabs.Count, Tab,
    FPalette.PalToolCount, FPalette.SelectedToolName]);
end;

end.