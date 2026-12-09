{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Theme;

{ The Windows 11 theme: light or dark, the accent colour, and the colours and
  type ramp the controls are drawn with.

  * TW11Palette holds the colours, named after WinUI 3's theme resources
    (TextFillColorPrimary is TextPrimary, ControlFillColorDefault ControlFill
    ...). W11BuildPalette makes the light or the dark one for an accent ramp.
  * TW11ThemeManager (one per program: W11ThemeManager) keeps the palette in use. It
    follows Windows' app mode and accent colour, or a mode and an accent of the
    program's own, and tells its clients when the palette changes: every object
    registered with AddClient gets CM_W11THEMECHANGED through Dispatch.
  * TW11Theme is the component for the form designer: it sets the manager's
    Mode, AccentColor and RenderEngine and publishes its events.

  Extending: a control of one's own registers with W11ThemeManager.AddClient (the
  base class TW11Control does it) and reads W11ThemeManager.Palette when it paints.
  OnCustomizePalette changes colours of the palette before the controls get
  it (a brand colour for the cards, a darker background ...). }

interface

uses Windows, Messages, Classes, Graphics, Controls, W11Paint;

const
  { Sent (Dispatch) to every client of the theme manager after the palette
    changed: WParam 1 when the mode (light / dark) changed. }
  CM_W11THEMECHANGED = CM_BASE + $0711;

type
  TW11ThemeMode = (tmSystem, tmLight, tmDark);

  { The accent colour's shades, as Windows makes them (SystemAccentColorLight3
    .. SystemAccentColorDark3). }
  TW11AccentShade = (asLight3, asLight2, asLight1, asBase, asDark1, asDark2, asDark3);
  TW11AccentRamp = array[TW11AccentShade] of TW11Color;

  { The type ramp of Windows 11 (WinUI 3's text styles). }
  TW11TextStyle = (txCaption, txBody, txBodyStrong, txBodyLarge, txSubtitle, txTitle, txTitleLarge,
    txDisplay);

  PW11Palette = ^TW11Palette;
  TW11Palette = record
    Dark: Boolean;
    { text }
    TextPrimary, TextSecondary, TextTertiary, TextDisabled: TW11Color;
    TextOnAccent, TextOnAccentSecondary, TextOnAccentDisabled: TW11Color;
    AccentText, AccentTextSecondary: TW11Color;      { hyperlinks, accent-coloured text }
    { fills of controls }
    ControlFill, ControlFillSecondary, ControlFillTertiary, ControlFillDisabled: TW11Color;
    ControlFillInputActive: TW11Color;               { a focused text box }
    ControlStrongFill, ControlStrongFillDisabled: TW11Color;   { toggle's knob, slider's track }
    ControlAltFillSecondary, ControlAltFillTertiary, ControlAltFillQuarternary: TW11Color;
    ControlSolidFill: TW11Color;                     { slider's thumb, toggle's knob when on }
    SubtleFillSecondary, SubtleFillTertiary: TW11Color;   { hover / press of subtle items }
    { strokes }
    ControlStroke, ControlStrokeSecondary: TW11Color;     { the elevation border: all round, bottom }
    ControlStrongStroke, ControlStrongStrokeDisabled: TW11Color;
    CardStroke, Divider, FocusStrokeOuter, FocusStrokeInner: TW11Color;
    { accent fills }
    Accent, AccentSecondary, AccentTertiary, AccentDisabled: TW11Color;
    { surfaces }
    SolidBackground, SolidBackgroundSecondary, SolidBackgroundTertiary: TW11Color;
    CardBackground, CardBackgroundSecondary, LayerFill: TW11Color;
    Flyout, FlyoutStroke, Smoke: TW11Color;
    { status: InfoBar, validation }
    AttentionIcon, SuccessIcon, CautionIcon, CriticalIcon: TW11Color;
    AttentionBackground, SuccessBackground, CautionBackground, CriticalBackground: TW11Color;
  end;

  TW11PaletteEvent = procedure(Sender: TObject; var Palette: TW11Palette) of object;

  TW11ThemeManager = class
  private
    FMode: TW11ThemeMode;
    FAccentColor: TColor;
    FDark: Boolean;
    FRamp: TW11AccentRamp;
    FPalette: TW11Palette;
    FClients: TList;
    FWnd: HWND;
    FUpdateCount: Integer;
    FPending: Boolean;
    FOnChange: TNotifyEvent;
    FOnCustomizePalette: TW11PaletteEvent;
    procedure WndProc(var Msg: TMessage);
    procedure SetMode(Value: TW11ThemeMode);
    procedure SetAccentColor(Value: TColor);
    procedure SetOnCustomizePalette(Value: TW11PaletteEvent);
    function GetPalette: PW11Palette;
    function GetRenderEngine: TW11RenderEngine;
    procedure SetRenderEngine(Value: TW11RenderEngine);
  public
    constructor Create;
    destructor Destroy; override;
    { Registers Client: it gets CM_W11THEMECHANGED (Client.Dispatch) after every
      change of the palette. A client must remove itself before it is freed. }
    procedure AddClient(Client: TObject);
    procedure RemoveClient(Client: TObject);
    { Reads Windows' settings again, rebuilds the palette and, when it changed
      (or Force), tells the clients. Called on WM_SETTINGCHANGE and
      WM_DWMCOLORIZATIONCOLORCHANGED. }
    procedure Refresh(Force: Boolean = False);
    { Between BeginUpdate and EndUpdate changes of Mode and AccentColor make one
      notification. }
    procedure BeginUpdate;
    procedure EndUpdate;
    { tmSystem follows Windows' app mode (Settings | Personalization | Colors). }
    property Mode: TW11ThemeMode read FMode write SetMode;
    { clDefault follows Windows' accent colour; another colour is the accent's
      base shade, its lighter and darker shades derived from it. }
    property AccentColor: TColor read FAccentColor write SetAccentColor;
    { The engine the controls draw with (W11Paint's W11RenderEngine). A change has the clients
      measure their size again (AdjustSize: text is measured with the engine it is drawn with) and
      tells them as a change of the palette does. }
    property RenderEngine: TW11RenderEngine read GetRenderEngine write SetRenderEngine;
    { True when the palette is the dark one. }
    property IsDark: Boolean read FDark;
    property Ramp: TW11AccentRamp read FRamp;
    { The palette in use. Read it when painting; do not keep the pointer. }
    property Palette: PW11Palette read GetPalette;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    { Called with every palette built, before the clients get it. }
    property OnCustomizePalette: TW11PaletteEvent read FOnCustomizePalette write SetOnCustomizePalette;
  end;

  { The theme for the form designer: drop one on the main form to give the
    program a mode, an accent colour or a drawing engine of its own. With several, the last one
    changed rules. Changes show in the designer too. }
  TW11Theme = class(TComponent)
  private
    FMode: TW11ThemeMode;
    FAccentColor: TColor;
    FRenderEngine: TW11RenderEngine;
    FOnChange: TNotifyEvent;
    FOnCustomizePalette: TW11PaletteEvent;
    procedure SetMode(Value: TW11ThemeMode);
    procedure SetAccentColor(Value: TColor);
    procedure SetRenderEngine(Value: TW11RenderEngine);
    procedure SetOnCustomizePalette(Value: TW11PaletteEvent);
    procedure Apply;
    procedure ManagerChanged(Sender: TObject);
    procedure ManagerCustomize(Sender: TObject; var Palette: TW11Palette);
  protected
    procedure Loaded; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    function IsDark: Boolean;
  published
    property Mode: TW11ThemeMode read FMode write SetMode default tmSystem;
    property AccentColor: TColor read FAccentColor write SetAccentColor default clDefault;
    { reAuto: Direct2D where Windows has it, else GDI+ }
    property RenderEngine: TW11RenderEngine read FRenderEngine write SetRenderEngine default reAuto;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    property OnCustomizePalette: TW11PaletteEvent read FOnCustomizePalette write SetOnCustomizePalette;
  end;

{ The theme manager of the program, made on first use. }
function W11ThemeManager: TW11ThemeManager;

{ The light (Dark = False) or the dark palette of WinUI 3 for an accent ramp. }
function W11BuildPalette(Dark: Boolean; const Ramp: TW11AccentRamp): TW11Palette;

{ Windows' accent ramp (AccentPalette of the current user), else Windows 11's
  default blue. }
function W11SystemAccentRamp: TW11AccentRamp;

{ An accent ramp derived from one colour (its base shade). }
function W11AccentRampFrom(Color: TColor): TW11AccentRamp;

{ True when Windows' app mode is dark. }
function W11SystemIsDark: Boolean;

{ True when Windows shows the accent colour on title bars and window borders
  (Settings | Personalization | Colors). }
function W11SystemAccentTitleBars: Boolean;

{ The font of a text style at a DPI: face, pixel height, weight. }
function W11TextStyleFont(Style: TW11TextStyle; Dpi: Integer): TW11FontSpec;

{ A text style's pixel height at 96 DPI. }
function W11TextStyleSize(Style: TW11TextStyle): Integer;

implementation

uses SysUtils, Registry;

const
  PersonalizeKey = 'Software\Microsoft\Windows\CurrentVersion\Themes\Personalize';
  AccentKey = 'Software\Microsoft\Windows\CurrentVersion\Explorer\Accent';

  DefaultRamp: TW11AccentRamp = ($FF99EBFF, $FF4CC2FF, $FF0091F8, $FF0078D4, $FF005FB8, $FF004275,
    $FF002642);

var
  Manager: TW11ThemeManager;
  ManagerDone: Boolean;

function W11ThemeManager: TW11ThemeManager;
begin
  if (Manager = nil) and not ManagerDone then
    Manager := TW11ThemeManager.Create;
  Result := Manager;
end;

function W11SystemIsDark: Boolean;
var
  R: TRegistry;
begin
  Result := False;
  R := TRegistry.Create(KEY_READ);
  try
    R.RootKey := HKEY_CURRENT_USER;
    if R.OpenKeyReadOnly(PersonalizeKey) and R.ValueExists('AppsUseLightTheme') then
      Result := R.ReadInteger('AppsUseLightTheme') = 0;
  finally
    R.Free;
  end;
end;

function W11SystemAccentTitleBars: Boolean;
var
  R: TRegistry;
begin
  Result := False;
  R := TRegistry.Create(KEY_READ);
  try
    R.RootKey := HKEY_CURRENT_USER;
    if R.OpenKeyReadOnly('Software\Microsoft\Windows\DWM') and R.ValueExists('ColorPrevalence') then
      Result := R.ReadInteger('ColorPrevalence') <> 0;
  finally
    R.Free;
  end;
end;

function W11SystemAccentRamp: TW11AccentRamp;
var
  R: TRegistry;
  Data: array[0..31] of Byte;
  S: TW11AccentShade;
begin
  Result := DefaultRamp;
  R := TRegistry.Create(KEY_READ);
  try
    R.RootKey := HKEY_CURRENT_USER;
    if R.OpenKeyReadOnly(AccentKey) and R.ValueExists('AccentPalette') and
      (R.GetDataSize('AccentPalette') >= SizeOf(Data)) then
    begin
      R.ReadBinaryData('AccentPalette', Data, SizeOf(Data));
      { eight colours of R, G, B, A: Light3 .. Dark3, then one not used }
      for S := Low(S) to High(S) do
        Result[S] := Argb(255, Data[Ord(S) * 4], Data[Ord(S) * 4 + 1], Data[Ord(S) * 4 + 2]);
    end;
  finally
    R.Free;
  end;
end;

function W11AccentRampFrom(Color: TColor): TW11AccentRamp;
const
  White = $FFFFFFFF;
  Black = $FF000000;
var
  Base: TW11Color;
begin
  Base := ColorToArgb(Color);
  Result[asLight3] := ArgbBlend(Base, White, 0.6);
  Result[asLight2] := ArgbBlend(Base, White, 0.4);
  Result[asLight1] := ArgbBlend(Base, White, 0.2);
  Result[asBase] := Base;
  Result[asDark1] := ArgbBlend(Base, Black, 0.2);
  Result[asDark2] := ArgbBlend(Base, Black, 0.4);
  Result[asDark3] := ArgbBlend(Base, Black, 0.6);
end;

{ WinUI 3's Common theme resources (light and dark), from its theme
  dictionaries; the accent fills are the shade Dark1 (light) or Light2 (dark). }
function W11BuildPalette(Dark: Boolean; const Ramp: TW11AccentRamp): TW11Palette;
var
  A: TW11Color;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.Dark := Dark;
  with Result do
    if not Dark then
    begin
      A := Ramp[asDark1];
      TextPrimary := $E4000000;  TextSecondary := $9E000000;
      TextTertiary := $72000000; TextDisabled := $5C000000;
      TextOnAccent := $FFFFFFFF; TextOnAccentSecondary := $B3FFFFFF; TextOnAccentDisabled := $FFFFFFFF;
      AccentText := Ramp[asDark2]; AccentTextSecondary := Ramp[asDark3];
      ControlFill := $B3FFFFFF; ControlFillSecondary := $80F9F9F9;
      ControlFillTertiary := $4DF9F9F9; ControlFillDisabled := $4DF9F9F9;
      ControlFillInputActive := $FFFFFFFF;
      ControlStrongFill := $72000000; ControlStrongFillDisabled := $51000000;
      ControlAltFillSecondary := $06000000; ControlAltFillTertiary := $0F000000;
      ControlAltFillQuarternary := $18000000;
      ControlSolidFill := $FFFFFFFF;
      SubtleFillSecondary := $09000000; SubtleFillTertiary := $06000000;
      ControlStroke := $0F000000; ControlStrokeSecondary := $29000000;
      ControlStrongStroke := $72000000; ControlStrongStrokeDisabled := $37000000;
      CardStroke := $0F000000; Divider := $0F000000;
      FocusStrokeOuter := $E4000000; FocusStrokeInner := $B3FFFFFF;
      Accent := A; AccentSecondary := ArgbWithAlpha(A, $E6); AccentTertiary := ArgbWithAlpha(A, $CC);
      AccentDisabled := $37000000;
      SolidBackground := $FFF3F3F3; SolidBackgroundSecondary := $FFEEEEEE;
      SolidBackgroundTertiary := $FFF9F9F9;
      CardBackground := $B3FFFFFF; CardBackgroundSecondary := $80F6F6F6; LayerFill := $80FFFFFF;
      Flyout := $FFF9F9F9; FlyoutStroke := $0F000000; Smoke := $4D000000;
      AttentionIcon := $FF005FB7; SuccessIcon := $FF0F7B0F; CautionIcon := $FF9D5D00;
      CriticalIcon := $FFC42B1C;
      AttentionBackground := $80F6F6F6; SuccessBackground := $FFDFF6DD; CautionBackground := $FFFFF4CE;
      CriticalBackground := $FFFDE7E9;
    end
    else
    begin
      A := Ramp[asLight2];
      TextPrimary := $FFFFFFFF;  TextSecondary := $C5FFFFFF;
      TextTertiary := $87FFFFFF; TextDisabled := $5DFFFFFF;
      TextOnAccent := $FF000000; TextOnAccentSecondary := $80000000; TextOnAccentDisabled := $87FFFFFF;
      AccentText := Ramp[asLight3]; AccentTextSecondary := Ramp[asLight3];
      ControlFill := $0FFFFFFF; ControlFillSecondary := $15FFFFFF;
      ControlFillTertiary := $08FFFFFF; ControlFillDisabled := $0BFFFFFF;
      ControlFillInputActive := $B31E1E1E;
      ControlStrongFill := $8BFFFFFF; ControlStrongFillDisabled := $3FFFFFFF;
      ControlAltFillSecondary := $19000000; ControlAltFillTertiary := $0BFFFFFF;
      ControlAltFillQuarternary := $12FFFFFF;
      ControlSolidFill := $FF454545;
      SubtleFillSecondary := $0FFFFFFF; SubtleFillTertiary := $0AFFFFFF;
      ControlStroke := $12FFFFFF; ControlStrokeSecondary := $18FFFFFF;
      ControlStrongStroke := $8BFFFFFF; ControlStrongStrokeDisabled := $28FFFFFF;
      CardStroke := $19000000; Divider := $15FFFFFF;
      FocusStrokeOuter := $FFFFFFFF; FocusStrokeInner := $B3000000;
      Accent := A; AccentSecondary := ArgbWithAlpha(A, $E6); AccentTertiary := ArgbWithAlpha(A, $CC);
      AccentDisabled := $28FFFFFF;
      SolidBackground := $FF202020; SolidBackgroundSecondary := $FF1C1C1C;
      SolidBackgroundTertiary := $FF282828;
      CardBackground := $0DFFFFFF; CardBackgroundSecondary := $08FFFFFF; LayerFill := $4C3A3A3A;
      Flyout := $FF2C2C2C; FlyoutStroke := $33000000; Smoke := $4D000000;
      AttentionIcon := $FF60CDFF; SuccessIcon := $FF6CCB5F; CautionIcon := $FFFCE100;
      CriticalIcon := $FFFF99A4;
      AttentionBackground := $08FFFFFF; SuccessBackground := $FF393D1B; CautionBackground := $FF433519;
      CriticalBackground := $FF442726;
    end;
end;

function W11TextStyleSize(Style: TW11TextStyle): Integer;
const
  Sizes: array[TW11TextStyle] of Integer = (12, 14, 14, 18, 20, 28, 40, 68);
begin
  Result := Sizes[Style];
end;

function W11TextStyleFont(Style: TW11TextStyle; Dpi: Integer): TW11FontSpec;
var
  Name: string;
  Weight: Integer;
begin
  if Style in [txCaption, txBody, txBodyStrong, txBodyLarge] then
    Name := W11TextFontName
  else
    Name := W11DisplayFontName;
  if Style in [txCaption, txBody, txBodyLarge] then
    Weight := FW_NORMAL
  else
    Weight := FW_SEMIBOLD;
  Result := W11FontSpec(Name, MulDiv(W11TextStyleSize(Style), Dpi, 96), Weight);
end;

{ ---- TW11ThemeManager ---- }

constructor TW11ThemeManager.Create;
begin
  inherited Create;
  FClients := TList.Create;
  FAccentColor := clDefault;
  Refresh(True);
end;

destructor TW11ThemeManager.Destroy;
begin
  if FWnd <> 0 then
    DeallocateHWnd(FWnd);
  FClients.Free;
  inherited Destroy;
end;

procedure TW11ThemeManager.AddClient(Client: TObject);
begin
  if FClients.IndexOf(Client) < 0 then
    FClients.Add(Client);
  { the window that hears Windows' setting changes, made with the first client }
  if FWnd = 0 then
    FWnd := AllocateHWnd(WndProc);
end;

procedure TW11ThemeManager.RemoveClient(Client: TObject);
begin
  FClients.Remove(Client);
end;

procedure TW11ThemeManager.WndProc(var Msg: TMessage);
begin
  case Msg.Msg of
    WM_SETTINGCHANGE, WM_DWMCOLORIZATIONCOLORCHANGED, WM_SYSCOLORCHANGE:
      Refresh;
  end;
  Msg.Result := DefWindowProc(FWnd, Msg.Msg, Msg.WParam, Msg.LParam);
end;

procedure TW11ThemeManager.BeginUpdate;
begin
  Inc(FUpdateCount);
end;

procedure TW11ThemeManager.EndUpdate;
begin
  Dec(FUpdateCount);
  if (FUpdateCount = 0) and FPending then
    Refresh(True);
end;

procedure TW11ThemeManager.Refresh(Force: Boolean);
var
  Dark, ModeChanged: Boolean;
  Ramp: TW11AccentRamp;
  Palette: TW11Palette;
  Msg: TMessage;
  I: Integer;
begin
  if FUpdateCount > 0 then
  begin
    FPending := True;
    Exit;
  end;
  FPending := False;
  case FMode of
    tmLight: Dark := False;
    tmDark: Dark := True;
  else
    Dark := W11SystemIsDark;
  end;
  if FAccentColor = clDefault then
    Ramp := W11SystemAccentRamp
  else
    Ramp := W11AccentRampFrom(FAccentColor);
  Palette := W11BuildPalette(Dark, Ramp);
  if Assigned(FOnCustomizePalette) then
    FOnCustomizePalette(Self, Palette);
  if not Force and CompareMem(@Palette, @FPalette, SizeOf(Palette)) then Exit;
  ModeChanged := Dark <> FDark;
  FDark := Dark;
  FRamp := Ramp;
  FPalette := Palette;
  Msg.Msg := CM_W11THEMECHANGED;
  Msg.WParam := Ord(ModeChanged);
  Msg.LParam := 0;
  for I := FClients.Count - 1 downto 0 do
    if I < FClients.Count then
    begin
      Msg.Result := 0;
      TObject(FClients[I]).Dispatch(Msg);
    end;
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TW11ThemeManager.SetMode(Value: TW11ThemeMode);
begin
  if Value = FMode then Exit;
  FMode := Value;
  Refresh;
end;

procedure TW11ThemeManager.SetAccentColor(Value: TColor);
begin
  if Value = FAccentColor then Exit;
  FAccentColor := Value;
  Refresh;
end;

procedure TW11ThemeManager.SetOnCustomizePalette(Value: TW11PaletteEvent);
begin
  FOnCustomizePalette := Value;
  Refresh;
end;

function TW11ThemeManager.GetPalette: PW11Palette;
begin
  Result := @FPalette;
end;

function TW11ThemeManager.GetRenderEngine: TW11RenderEngine;
begin
  Result := W11RenderEngine;
end;

type
  TControlAccess = class(TControl);

procedure TW11ThemeManager.SetRenderEngine(Value: TW11RenderEngine);
var
  I: Integer;
begin
  if Value = W11RenderEngine then Exit;
  W11SetRenderEngine(Value);
  for I := FClients.Count - 1 downto 0 do
    if (I < FClients.Count) and (TObject(FClients[I]) is TControl) then
      TControlAccess(FClients[I]).AdjustSize;
  Refresh(True);
end;

{ ---- TW11Theme ---- }

var
  ActiveTheme: TW11Theme;

constructor TW11Theme.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FAccentColor := clDefault;
end;

destructor TW11Theme.Destroy;
begin
  if (ActiveTheme = Self) and (Manager <> nil) then
  begin
    ActiveTheme := nil;
    Manager.OnChange := nil;
    Manager.OnCustomizePalette := nil;
    Manager.BeginUpdate;
    Manager.Mode := tmSystem;
    Manager.AccentColor := clDefault;
    Manager.RenderEngine := reAuto;
    Manager.EndUpdate;
  end;
  inherited Destroy;
end;

procedure TW11Theme.Loaded;
begin
  inherited Loaded;
  Apply;
end;

procedure TW11Theme.Apply;
var
  M: TW11ThemeManager;
begin
  if csLoading in ComponentState then Exit;
  M := W11ThemeManager;
  if M = nil then Exit;
  ActiveTheme := Self;
  M.BeginUpdate;
  try
    M.OnChange := ManagerChanged;
    if Assigned(FOnCustomizePalette) then
      M.OnCustomizePalette := ManagerCustomize
    else
      M.OnCustomizePalette := nil;
    M.Mode := FMode;
    M.AccentColor := FAccentColor;
    M.RenderEngine := FRenderEngine;
  finally
    M.EndUpdate;
  end;
end;

procedure TW11Theme.ManagerChanged(Sender: TObject);
begin
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TW11Theme.ManagerCustomize(Sender: TObject; var Palette: TW11Palette);
begin
  if Assigned(FOnCustomizePalette) then
    FOnCustomizePalette(Self, Palette);
end;

procedure TW11Theme.SetMode(Value: TW11ThemeMode);
begin
  FMode := Value;
  Apply;
end;

procedure TW11Theme.SetAccentColor(Value: TColor);
begin
  FAccentColor := Value;
  Apply;
end;

procedure TW11Theme.SetRenderEngine(Value: TW11RenderEngine);
begin
  FRenderEngine := Value;
  Apply;
end;

procedure TW11Theme.SetOnCustomizePalette(Value: TW11PaletteEvent);
begin
  FOnCustomizePalette := Value;
  Apply;
end;

function TW11Theme.IsDark: Boolean;
begin
  Result := (W11ThemeManager <> nil) and W11ThemeManager.IsDark;
end;

initialization

finalization
  ManagerDone := True;
  FreeAndNil(Manager);
end.
