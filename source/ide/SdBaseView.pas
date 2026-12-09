{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdBaseView;

{ TSdView: the base of the views made once - a form each, docked by the IDE (a child window then,
  without a border). What every such view does is done here once:
  - the UI font when it is made: a form docked as a child does not take the main form's font;
  - the IDE's icons - the main form's list, there at run time only - for its action lists, tool bars
    and menus that name no images of their own, and its menus in D6 Studio's look (UIOwnerDrawMenus);
  - no flicker: what it holds covers it, so nothing is erased (WM_ERASEBKGND) and it paints nothing
    over its children (WS_CLIPCHILDREN; a form has no CS_HREDRAW / CS_VREDRAW). A view that paints
    a ground of its own under its children sets PaintsUnderChildren in its constructor;
  - its menus: MenuPopup is the OnPopup of each of them - the IDE's OnMenuPopup first (the states of
    the dock's commands, which the IDE adds to the menus' ends), then MenuOpening, which a view
    overrides for its own items (by default: UpdateCommands);
  - its commands' states: UpdateCommands, overridden by a view with commands. ActionsUpdate is the
    OnUpdate of an action list whose states UpdateCommands sets - once for each pass of the actions'
    updates (SdUI.UIActionPassDue), not once for every button -; an action list without an OnUpdate
    gets SdUI's UIOwnActionStates (the IDE sets its states). RunCommand runs an action, its state made
    current first (a double click's or a key's command), CommandKey the commands of a list's keys.
  A form with a .dfm of its own, so that a form designer finds the ancestor of the views derived
  from it (their .dfm begins with "inherited"). }

interface

uses
  Windows, Messages, Classes, Controls, Forms, Menus, ActnList, ComCtrls;

type
  { a view asks the IDE to open FileName at Line (the code of a row) }
  TSdOpenEvent = procedure(Sender: TObject; const FileName: string; Line: Integer) of object;

  TSdView = class(TForm)
    procedure ActionsUpdate(Action: TBasicAction; var Handled: Boolean);
    procedure MenuPopup(Sender: TObject);
  private
    FOnMenuPopup: TNotifyEvent;
    FPaintsUnderChildren: Boolean;
    FCommandsPass: Cardinal;           // the pass of the actions' updates ActionsUpdate ran UpdateCommands in
    procedure WMEraseBkgnd(var Message: TWMEraseBkgnd); message WM_ERASEBKGND;
  protected
    procedure CreateParams(var Params: TCreateParams); override;
    { a menu of the view opens (after the IDE's OnMenuPopup): its items' states - UpdateCommands }
    procedure MenuOpening(Menu: TPopupMenu); virtual;
    { A, its state made current first, when it is enabled }
    procedure RunCommand(A: TAction); virtual;
    { a key of a list or tree of the view: Enter runs Open, F2 Rename, Del Delete (nil: none) - keys of
      the control, not shortcuts of the IDE (the code editor keeps its own); nothing while a name is
      edited (Editing) or with Shift, Ctrl or Alt. Key is 0 when it ran one }
    procedure CommandKey(var Key: Word; Shift: TShiftState; Editing: Boolean; Open, Rename, Delete: TAction);
    { a message box of the view, titled with its name (Caption), on the main window: its answer }
    function Ask(const Text: string; Flags: UINT): Integer;
    { the view paints its own ground under its children: its window does not clip them (set it
      before the window is made - in the constructor) }
    property PaintsUnderChildren: Boolean read FPaintsUnderChildren write FPaintsUnderChildren;
  public
    constructor Create(AOwner: TComponent); override;
    { the states of the view's commands (none: nothing) }
    procedure UpdateCommands; virtual;
    { a menu opens (before the view's states): the dock commands' states }
    property OnMenuPopup: TNotifyEvent read FOnMenuPopup write FOnMenuPopup;
  end;

implementation

uses
  SdUI, SdIcons;

{$R *.dfm}

function TSdView.Ask(const Text: string; Flags: UINT): Integer;
begin
  Result := MessageBox(Application.MainForm.Handle, PChar(Text), PChar(Caption), Flags);
end;

constructor TSdView.Create(AOwner: TComponent);
var
  I: Integer;
  C: TComponent;
begin
  inherited Create(AOwner);
  UIApplyFont(Self);
  InitIcons;
  for I := 0 to ComponentCount - 1 do
  begin
    C := Components[I];
    if (C is TCustomActionList) and (TCustomActionList(C).Images = nil) then TCustomActionList(C).Images := IconList
    else if (C is TMenu) and (TMenu(C).Images = nil) then TMenu(C).Images := IconList
    else if (C is TToolBar) and (TToolBar(C).Images = nil) then TToolBar(C).Images := IconList;
  end;
  UIOwnerDrawMenus(Self);
  UIOwnActionStates(Self);
end;

procedure TSdView.CreateParams(var Params: TCreateParams);
begin
  inherited CreateParams(Params);
  if not FPaintsUnderChildren then Params.Style := Params.Style or WS_CLIPCHILDREN;
end;

procedure TSdView.WMEraseBkgnd(var Message: TWMEraseBkgnd);
begin
  Message.Result := 1;
end;

procedure TSdView.UpdateCommands;
begin
end;

procedure TSdView.ActionsUpdate(Action: TBasicAction; var Handled: Boolean);
begin
  if UIActionPassDue(FCommandsPass) then UpdateCommands;
  Handled := True;
end;

procedure TSdView.RunCommand(A: TAction);
begin
  UpdateCommands;
  if A.Enabled then A.Execute;
end;

procedure TSdView.CommandKey(var Key: Word; Shift: TShiftState; Editing: Boolean; Open, Rename, Delete: TAction);
var
  A: TAction;
begin
  if Editing or (Shift <> []) then Exit;
  case Key of
    VK_RETURN: A := Open;
    VK_F2: A := Rename;
    VK_DELETE: A := Delete;
  else
    A := nil;
  end;
  if A = nil then Exit;
  RunCommand(A);
  Key := 0;
end;

procedure TSdView.MenuPopup(Sender: TObject);
begin
  if Assigned(FOnMenuPopup) then FOnMenuPopup(Sender);
  MenuOpening(Sender as TPopupMenu);
end;

procedure TSdView.MenuOpening(Menu: TPopupMenu);
begin
  UpdateCommands;
end;

end.