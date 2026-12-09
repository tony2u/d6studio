{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Adaptive;

{ TW11AdaptiveTrigger: a layout that adapts to the window's width, as WinUI's
  visual states with AdaptiveTrigger do.

  States holds states each with a MinWidth (pixels at 96 DPI) and Setters - a
  control and what to give it: Visible, Align, Width, Height. While the target
  (the owner form, or Target) is at least a state's MinWidth wide, and less than
  the next one's, that state applies: its setters are given to their controls.
  When the width crosses into another state, the controls take back what they
  had before the old state's setters, and the new state's apply - so a state
  lists only what differs from the form as designed. Nothing happens in the
  designer.

    Narrow (MinWidth 0):    NavigationView1.Visible := False ...
    Wide   (MinWidth 900):  (no setter: the form as designed)

  The width comes from the target's WM_SIZE through W11ListenWindow, so it
  follows a live resize and a change of DPI.

  Descendants: StateForWidth for another rule (the height, the aspect),
  ApplyState / RevertState for other properties. }

interface

uses Windows, Messages, Classes, Controls, Forms, W11Controls;

type
  TW11SetterVisible = (svKeep, svShow, svHide);
  TW11SetterAlign = (saKeep, saNone, saTop, saBottom, saLeft, saRight, saClient);

  { A control and what a state gives it; Width and Height in pixels at 96 DPI, 0 to keep them. }
  TW11AdaptiveSetter = class(TCollectionItem)
  private
    FControl: TControl;
    FVisible: TW11SetterVisible;
    FAlign: TW11SetterAlign;
    FWidth, FHeight: Integer;
    { what the control had before this setter: given back when the state ends }
    FSaved: Boolean;
    FOldVisible: Boolean;
    FOldAlign: TAlign;
    FOldWidth, FOldHeight: Integer;
    procedure SetControl(Value: TControl);
  protected
    function GetDisplayName: string; override;
  public
    procedure Assign(Source: TPersistent); override;
  published
    property Control: TControl read FControl write SetControl;
    property Visible: TW11SetterVisible read FVisible write FVisible default svKeep;
    property Align: TW11SetterAlign read FAlign write FAlign default saKeep;
    property Width: Integer read FWidth write FWidth default 0;
    property Height: Integer read FHeight write FHeight default 0;
  end;

  TW11AdaptiveSetters = class(TOwnedCollection)
  private
    function GetItem(Index: Integer): TW11AdaptiveSetter;
  public
    function Add: TW11AdaptiveSetter;
    property Items[Index: Integer]: TW11AdaptiveSetter read GetItem; default;
  end;

  TW11AdaptiveState = class(TCollectionItem)
  private
    FCaption: string;
    FMinWidth: Integer;
    FSetters: TW11AdaptiveSetters;
    procedure SetSetters(Value: TW11AdaptiveSetters);
  protected
    function GetDisplayName: string; override;
  public
    constructor Create(Collection: TCollection); override;
    destructor Destroy; override;
    procedure Assign(Source: TPersistent); override;
  published
    property Caption: string read FCaption write FCaption;
    { The state applies from this width on (pixels at 96 DPI). }
    property MinWidth: Integer read FMinWidth write FMinWidth default 0;
    property Setters: TW11AdaptiveSetters read FSetters write SetSetters;
  end;

  TW11AdaptiveStates = class(TOwnedCollection)
  private
    function GetItem(Index: Integer): TW11AdaptiveState;
  public
    function Add: TW11AdaptiveState;
    property Items[Index: Integer]: TW11AdaptiveState read GetItem; default;
  end;

  TW11AdaptiveTrigger = class(TComponent)
  private
    FStates: TW11AdaptiveStates;
    FTarget: TWinControl;
    FListened: TWinControl;
    FCurrent: Integer;
    FOnStateChanged: TNotifyEvent;
    procedure SetStates(Value: TW11AdaptiveStates);
    procedure SetTarget(Value: TWinControl);
    procedure TargetMessage(var Msg: TMessage; var Handled: Boolean);
    procedure Listen;
    procedure Unlisten;
  protected
    procedure Loaded; override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    { The control whose width counts: Target, else the owner form. }
    function WatchedControl: TWinControl;
    { The state for Width (pixels at 96 DPI): the one with the largest MinWidth not above it;
      -1 for none. }
    function StateForWidth(Width: Integer): Integer; virtual;
    { Gives state Index's setters to their controls, saving what they had. }
    procedure ApplyState(Index: Integer); virtual;
    { Gives the controls back what they had before state Index. }
    procedure RevertState(Index: Integer); virtual;
    { The state changed: OnStateChanged. }
    procedure StateChanged; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { Looks at the width again and applies the state it calls for. }
    procedure Update;
    { The state that applies now, -1 for none. }
    property CurrentState: Integer read FCurrent;
  published
    property States: TW11AdaptiveStates read FStates write SetStates;
    { The control whose width counts; nil: the form that owns the trigger. }
    property Target: TWinControl read FTarget write SetTarget;
    property OnStateChanged: TNotifyEvent read FOnStateChanged write FOnStateChanged;
  end;

implementation

uses SysUtils, W11Compat;

const
  Aligns: array[saNone..saClient] of TAlign = (alNone, alTop, alBottom, alLeft, alRight, alClient);

{ The trigger a setter belongs to: setter -> setters -> state -> states -> trigger. }
function SetterTrigger(Setter: TW11AdaptiveSetter): TW11AdaptiveTrigger;
var
  O: TPersistent;
begin
  Result := nil;
  O := TOwnedCollection(Setter.Collection).Owner;
  if O is TW11AdaptiveState then
  begin
    O := TOwnedCollection(TW11AdaptiveState(O).Collection).Owner;
    if O is TW11AdaptiveTrigger then Result := TW11AdaptiveTrigger(O);
  end;
end;

{ ---- TW11AdaptiveSetter ---- }

procedure TW11AdaptiveSetter.SetControl(Value: TControl);
var
  T: TW11AdaptiveTrigger;
begin
  FControl := Value;
  FSaved := False;
  T := SetterTrigger(Self);
  if (Value <> nil) and (T <> nil) then
    Value.FreeNotification(T);
end;

function TW11AdaptiveSetter.GetDisplayName: string;
begin
  if FControl <> nil then Result := FControl.Name else Result := inherited GetDisplayName;
end;

procedure TW11AdaptiveSetter.Assign(Source: TPersistent);
begin
  if Source is TW11AdaptiveSetter then
  begin
    Control := TW11AdaptiveSetter(Source).Control;
    FVisible := TW11AdaptiveSetter(Source).Visible;
    FAlign := TW11AdaptiveSetter(Source).Align;
    FWidth := TW11AdaptiveSetter(Source).Width;
    FHeight := TW11AdaptiveSetter(Source).Height;
  end
  else
    inherited Assign(Source);
end;

function TW11AdaptiveSetters.GetItem(Index: Integer): TW11AdaptiveSetter;
begin
  Result := TW11AdaptiveSetter(inherited Items[Index]);
end;

function TW11AdaptiveSetters.Add: TW11AdaptiveSetter;
begin
  Result := TW11AdaptiveSetter(inherited Add);
end;

{ ---- TW11AdaptiveState ---- }

constructor TW11AdaptiveState.Create(Collection: TCollection);
begin
  inherited Create(Collection);
  FSetters := TW11AdaptiveSetters.Create(Self, TW11AdaptiveSetter);
end;

destructor TW11AdaptiveState.Destroy;
begin
  FSetters.Free;
  inherited Destroy;
end;

procedure TW11AdaptiveState.SetSetters(Value: TW11AdaptiveSetters);
begin
  FSetters.Assign(Value);
end;

function TW11AdaptiveState.GetDisplayName: string;
begin
  if FCaption <> '' then
    Result := Format('%s (%d)', [FCaption, FMinWidth])
  else
    Result := Format('%d px and wider', [FMinWidth]);
end;

procedure TW11AdaptiveState.Assign(Source: TPersistent);
begin
  if Source is TW11AdaptiveState then
  begin
    FCaption := TW11AdaptiveState(Source).Caption;
    FMinWidth := TW11AdaptiveState(Source).MinWidth;
    FSetters.Assign(TW11AdaptiveState(Source).Setters);
  end
  else
    inherited Assign(Source);
end;

function TW11AdaptiveStates.GetItem(Index: Integer): TW11AdaptiveState;
begin
  Result := TW11AdaptiveState(inherited Items[Index]);
end;

function TW11AdaptiveStates.Add: TW11AdaptiveState;
begin
  Result := TW11AdaptiveState(inherited Add);
end;

{ ---- TW11AdaptiveTrigger ---- }

constructor TW11AdaptiveTrigger.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FStates := TW11AdaptiveStates.Create(Self, TW11AdaptiveState);
  FCurrent := -1;
  { made in code: no Loaded will come (a form being read is loading: Loaded listens) }
  if (AOwner = nil) or not (csLoading in AOwner.ComponentState) then
    Listen;
end;

destructor TW11AdaptiveTrigger.Destroy;
begin
  Unlisten;
  FStates.Free;
  { the owner's removal notice reaches this component too, inside inherited Destroy }
  FStates := nil;
  inherited Destroy;
end;

procedure TW11AdaptiveTrigger.SetStates(Value: TW11AdaptiveStates);
begin
  FStates.Assign(Value);
end;

procedure TW11AdaptiveTrigger.SetTarget(Value: TWinControl);
begin
  if Value = FTarget then Exit;
  Unlisten;
  FTarget := Value;
  if Value <> nil then Value.FreeNotification(Self);
  if not (csLoading in ComponentState) then
  begin
    Listen;
    Update;
  end;
end;

function TW11AdaptiveTrigger.WatchedControl: TWinControl;
begin
  Result := FTarget;
  if (Result = nil) and (Owner is TWinControl) then
    Result := TWinControl(Owner);
end;

procedure TW11AdaptiveTrigger.Listen;
begin
  if (FListened <> nil) or (csDesigning in ComponentState) then Exit;
  FListened := WatchedControl;
  if FListened <> nil then
    W11ListenWindow(FListened, TargetMessage, True);
end;

procedure TW11AdaptiveTrigger.Unlisten;
begin
  if FListened = nil then Exit;
  W11UnlistenWindow(FListened, TargetMessage);
  FListened := nil;
end;

procedure TW11AdaptiveTrigger.Loaded;
var
  I, J: Integer;
begin
  inherited Loaded;
  { the setters' controls were read before the trigger knew them: their notices now }
  for I := 0 to FStates.Count - 1 do
    for J := 0 to FStates[I].Setters.Count - 1 do
      if FStates[I].Setters[J].Control <> nil then
        FStates[I].Setters[J].Control.FreeNotification(Self);
  Listen;
  Update;
end;

procedure TW11AdaptiveTrigger.Notification(AComponent: TComponent; Operation: TOperation);
var
  I, J: Integer;
begin
  inherited Notification(AComponent, Operation);
  if Operation <> opRemove then Exit;
  if AComponent = FListened then FListened := nil;
  if AComponent = FTarget then FTarget := nil;
  if FStates <> nil then
    for I := 0 to FStates.Count - 1 do
      for J := 0 to FStates[I].Setters.Count - 1 do
        if FStates[I].Setters[J].FControl = AComponent then
          FStates[I].Setters[J].FControl := nil;
end;

procedure TW11AdaptiveTrigger.TargetMessage(var Msg: TMessage; var Handled: Boolean);
begin
  if Msg.Msg = WM_SIZE then
    Update;
end;

function TW11AdaptiveTrigger.StateForWidth(Width: Integer): Integer;
var
  I: Integer;
begin
  Result := -1;
  for I := 0 to FStates.Count - 1 do
    if (FStates[I].MinWidth <= Width) and
      ((Result < 0) or (FStates[I].MinWidth >= FStates[Result].MinWidth)) then
      Result := I;
end;

procedure TW11AdaptiveTrigger.Update;
var
  C: TWinControl;
  S: Integer;
begin
  if (csDesigning in ComponentState) or (csLoading in ComponentState) then Exit;
  Listen;
  C := WatchedControl;
  if (C = nil) or not C.HandleAllocated then Exit;
  S := StateForWidth(MulDiv(C.ClientWidth, 96, GetControlDpi(C)));
  if S = FCurrent then Exit;
  if FCurrent >= 0 then RevertState(FCurrent);
  FCurrent := S;
  if S >= 0 then ApplyState(S);
  StateChanged;
end;

procedure TW11AdaptiveTrigger.ApplyState(Index: Integer);
var
  J, Dpi: Integer;
  St: TW11AdaptiveSetter;
  C: TControl;
begin
  for J := 0 to FStates[Index].Setters.Count - 1 do
  begin
    St := FStates[Index].Setters[J];
    C := St.Control;
    if C = nil then Continue;
    St.FOldVisible := C.Visible;
    St.FOldAlign := C.Align;
    St.FOldWidth := C.Width;
    St.FOldHeight := C.Height;
    St.FSaved := True;
    Dpi := GetControlDpi(C);
    if St.FAlign <> saKeep then C.Align := Aligns[St.FAlign];
    if St.FWidth > 0 then C.Width := MulDiv(St.FWidth, Dpi, 96);
    if St.FHeight > 0 then C.Height := MulDiv(St.FHeight, Dpi, 96);
    case St.FVisible of
      svShow: C.Visible := True;
      svHide: C.Visible := False;
    end;
  end;
end;

procedure TW11AdaptiveTrigger.RevertState(Index: Integer);
var
  J: Integer;
  St: TW11AdaptiveSetter;
  C: TControl;
begin
  { in the reverse order, so a control two setters touched gets its first value back }
  for J := FStates[Index].Setters.Count - 1 downto 0 do
  begin
    St := FStates[Index].Setters[J];
    C := St.Control;
    if (C = nil) or not St.FSaved then Continue;
    St.FSaved := False;
    if St.FVisible <> svKeep then C.Visible := St.FOldVisible;
    if St.FAlign <> saKeep then C.Align := St.FOldAlign;
    if St.FWidth > 0 then C.Width := St.FOldWidth;
    if St.FHeight > 0 then C.Height := St.FOldHeight;
  end;
end;

procedure TW11AdaptiveTrigger.StateChanged;
begin
  if Assigned(FOnStateChanged) then
    FOnStateChanged(Self);
end;

end.
