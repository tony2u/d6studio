program uilook;

{ What a Delphi 6 program's VCL looks like: a form with a menu bar, a panel, a button, a check
  box, an edit, a flat speed button and a tree view. No .dfm: everything is made here, so the
  same source built against Borland's VCL, against the patched one and against Delphi 7's own
  (dcc32 from Delphi 7, -LUrtl;vcl) shows what the patch changes in an ordinary program's
  drawing.

  Built by tools\port\Test-VclLook.ps1, which also takes the screenshot. }

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, StdCtrls, Buttons,
  ExtCtrls, Menus, ComCtrls;

type
  TLookForm = class(TForm)
  public
    Panel: TPanel;
    Button: TButton;
    Check: TCheckBox;
    Edit: TEdit;
    Speed: TSpeedButton;
    Tree: TTreeView;
    Menu: TMainMenu;
    constructor CreateNew(AOwner: TComponent; Dummy: Integer = 0); override;
    procedure ExitClick(Sender: TObject);
  end;

procedure TLookForm.ExitClick(Sender: TObject);
begin
  Close;
end;

constructor TLookForm.CreateNew(AOwner: TComponent; Dummy: Integer);
var
  Item, Sub: TMenuItem;
  Node: TTreeNode;
begin
  inherited CreateNew(AOwner, Dummy);
  Caption := 'VCL look';
  Position := poScreenCenter;
  ClientWidth := 520;
  ClientHeight := 320;
  Font.Name := 'Segoe UI';
  Font.Size := 9;

  { a menu bar: two items, one of them with a submenu }
  Menu := TMainMenu.Create(Self);
  Item := TMenuItem.Create(Menu);
  Item.Caption := '&File';
  Menu.Items.Add(Item);
  Sub := TMenuItem.Create(Menu);
  Sub.Caption := 'E&xit';
  Sub.OnClick := ExitClick;
  Item.Add(Sub);
  Item := TMenuItem.Create(Menu);
  Item.Caption := '&Edit';
  Menu.Items.Add(Item);
  Sub := TMenuItem.Create(Menu);
  Sub.Caption := '&Undo';
  Item.Add(Sub);
  Sub := TMenuItem.Create(Menu);
  Sub.Caption := 'Cu&t';
  Item.Add(Sub);

  Panel := TPanel.Create(Self);
  Panel.Parent := Self;
  Panel.SetBounds(8, 8, 504, 48);
  Panel.BevelOuter := bvRaised;
  Panel.Caption := 'TPanel';

  Button := TButton.Create(Self);
  Button.Parent := Panel;
  Button.SetBounds(8, 12, 90, 26);
  Button.Caption := 'Button';

  Speed := TSpeedButton.Create(Self);
  Speed.Parent := Panel;
  Speed.SetBounds(110, 12, 90, 26);
  Speed.Flat := True;
  Speed.Caption := 'Speed';

  Check := TCheckBox.Create(Self);
  Check.Parent := Panel;
  Check.SetBounds(220, 16, 120, 20);
  Check.Caption := 'CheckBox';

  Edit := TEdit.Create(Self);
  Edit.Parent := Self;
  Edit.SetBounds(8, 70, 240, 23);
  Edit.Text := 'TEdit';

  Tree := TTreeView.Create(Self);
  Tree.Parent := Self;
  Tree.SetBounds(8, 104, 240, 200);
  Node := Tree.Items.Add(nil, 'TTreeView');
  Tree.Items.AddChild(Node, 'item');
end;

var
  F: TLookForm;
begin
  Application.Initialize;
  F := TLookForm.CreateNew(Application);
  F.Show;
  { the form is not the application's main form (no .dfm for CreateForm): the message loop is
    run here, and the window stays until it is closed }
  while F.Visible and not Application.Terminated do
  begin
    Application.ProcessMessages;
    Sleep(1);
  end;
end.
