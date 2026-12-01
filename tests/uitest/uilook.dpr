program uilook;

{ What a Delphi 6 program's VCL looks like: a form with a menu bar (with images, so that the
  VCL draws the items itself), a tool bar, a panel, a button, a check box, an edit, a flat
  speed button, a tree view, a page control, a string grid, a rich edit, a scroll box and a
  status bar. No .dfm: everything is made here, so the same source built against the patched
  VCL and against Delphi 7's own shows what the patch changes in an ordinary program's
  drawing.

  Built by tools\port\Test-VclLook.ps1, which also runs brcc32 on uilook.rc (the manifest
  Delphi 7's new projects carry - without it Windows gives a program no visual styles) and
  takes the screenshot. }

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, StdCtrls, Buttons,
  ExtCtrls, Menus, ComCtrls, Grids, ImgList
  { the patched VCL's unit for Delphi 7's ParentBackground, which it cannot have as a property
    (PLAN 11.19): built with -DSDBUILD it uses that, else Delphi 7's property }
  {$IFDEF SDBUILD}, SdVclTheme{$ENDIF};

{ the manifest Delphi 7's new projects carry (Runtime themes): without it Windows gives a
  program no visual styles, and both VCLs then draw the classic look }
{$R 'uilook.res'}

type
  TLookForm = class(TForm)
  public
    Images: TImageList;
    Menu: TMainMenu;
    Bar: TToolBar;
    Panel: TPanel;
    Button: TButton;
    Speed: TSpeedButton;
    Check: TCheckBox;
    Edit: TEdit;
    Tree: TTreeView;
    Pages: TPageControl;
    Grid: TStringGrid;
    Rich: TRichEdit;
    Scroll: TScrollBox;
    Status: TStatusBar;
    constructor CreateNew(AOwner: TComponent; Dummy: Integer = 0); override;
    procedure ExitClick(Sender: TObject);
  end;

procedure TLookForm.ExitClick(Sender: TObject);
begin
  Close;
end;

{ a small picture for the image list: a filled rounded square }
function Glyph(Color: TColor): TBitmap;
begin
  Result := TBitmap.Create;
  Result.Width := 16;
  Result.Height := 16;
  Result.Canvas.Brush.Color := Color;
  Result.Canvas.FillRect(Rect(1, 1, 15, 15));
  Result.Canvas.Brush.Color := clGray;
  Result.Canvas.FrameRect(Rect(1, 1, 15, 15));
end;

constructor TLookForm.CreateNew(AOwner: TComponent; Dummy: Integer);
var
  Item, Sub: TMenuItem;
  Node: TTreeNode;
  Page: TTabSheet;
  B: TToolButton;
  Inner: TButton;
  I, J: Integer;
  G: TBitmap;
begin
  inherited CreateNew(AOwner, Dummy);
  Caption := 'VCL look';
  Position := poScreenCenter;
  ClientWidth := 720;
  ClientHeight := 420;
  Color := clSkyBlue;
  Font.Name := 'Segoe UI';
  Font.Size := 9;

  Images := TImageList.Create(Self);
  Images.Width := 16;
  Images.Height := 16;
  G := Glyph(clNavy);
  Images.Add(G, nil);
  G.Free;
  G := Glyph(clTeal);
  Images.Add(G, nil);
  G.Free;

  { a menu bar with images: the VCL draws these items itself (TMenuItem.AdvancedDrawItem) }
  Menu := TMainMenu.Create(Self);
  Menu.Images := Images;
  Item := TMenuItem.Create(Menu);
  Item.Caption := '&File';
  Item.ImageIndex := 0;
  Menu.Items.Add(Item);
  Sub := TMenuItem.Create(Menu);
  Sub.Caption := 'E&xit';
  Sub.OnClick := ExitClick;
  Item.Add(Sub);
  Item := TMenuItem.Create(Menu);
  Item.Caption := '&Edit';
  Item.ImageIndex := 1;
  Menu.Items.Add(Item);
  Sub := TMenuItem.Create(Menu);
  Sub.Caption := '&Undo';
  Item.Add(Sub);
  Sub := TMenuItem.Create(Menu);
  Sub.Caption := 'Cu&t';
  Item.Add(Sub);

  { a tool bar with flat buttons, and a panel with a button, a flat speed button and a check box }
  Bar := TToolBar.Create(Self);
  Bar.Parent := Self;
  Bar.SetBounds(8, 8, 704, 28);
  Bar.Images := Images;
  Bar.Flat := True;
  B := TToolButton.Create(Self);
  B.Parent := Bar;
  B.ImageIndex := 0;
  B.Caption := 'One';
  B := TToolButton.Create(Self);
  B.Parent := Bar;
  B.ImageIndex := 1;
  B.Caption := 'Two';
  B := TToolButton.Create(Self);
  B.Parent := Bar;
  B.Style := tbsSeparator;

  Panel := TPanel.Create(Self);
  Panel.Parent := Self;
  Panel.SetBounds(8, 42, 704, 44);
  Panel.BevelOuter := bvRaised;
  Panel.Caption := '';
  { the parent draws the panel's background: with themes on, the form's colour shows through
    (the panel's own Color is white, so a white panel means the flag did not take) }
  Panel.Color := clWhite;
  {$IFDEF SDBUILD}
  SdVclTheme.SetParentBackground(Panel, True);
  {$ELSE}
  Panel.ParentBackground := True;
  {$ENDIF}

  Button := TButton.Create(Self);
  Button.Parent := Panel;
  Button.SetBounds(8, 9, 90, 26);
  Button.Caption := 'Button';

  Speed := TSpeedButton.Create(Self);
  Speed.Parent := Panel;
  Speed.SetBounds(110, 9, 90, 26);
  Speed.Flat := True;
  Speed.Caption := 'Speed';

  Check := TCheckBox.Create(Self);
  Check.Parent := Panel;
  Check.SetBounds(220, 13, 120, 20);
  Check.Caption := 'CheckBox';

  Edit := TEdit.Create(Self);
  Edit.Parent := Self;
  Edit.SetBounds(8, 94, 240, 23);
  Edit.Text := 'TEdit';

  Tree := TTreeView.Create(Self);
  Tree.Parent := Self;
  Tree.SetBounds(8, 122, 240, 118);
  Node := Tree.Items.Add(nil, 'TTreeView');
  Tree.Items.AddChild(Node, 'item');

  Pages := TPageControl.Create(Self);
  Pages.Parent := Self;
  Pages.SetBounds(256, 94, 256, 146);
  Page := TTabSheet.Create(Self);
  Page.PageControl := Pages;
  Page.Caption := 'First';
  Page := TTabSheet.Create(Self);
  Page.PageControl := Pages;
  Page.Caption := 'Second';
  Pages.ActivePageIndex := 0;

  { a rich edit and a scrolling window: under the visual styles the theme paints the border
    of the rich edit (Delphi 7's csNeedsBorderPaint); a TScrollBox loses that flag again, as
    Delphi 7's own does }
  Rich := TRichEdit.Create(Self);
  Rich.Parent := Self;
  Rich.SetBounds(520, 94, 192, 100);
  Rich.Lines.Text := 'TRichEdit';

  Scroll := TScrollBox.Create(Self);
  Scroll.Parent := Self;
  Scroll.SetBounds(520, 200, 192, 94);
  Scroll.BorderStyle := bsSingle;
  Inner := TButton.Create(Self);
  Inner.Parent := Scroll;
  Inner.SetBounds(10, 10, 80, 26);
  Inner.Caption := 'Inside';

  Grid := TStringGrid.Create(Self);
  Grid.Parent := Self;
  Grid.SetBounds(8, 246, 240, 62);
  Grid.ColCount := 3;
  Grid.RowCount := 3;
  for I := 0 to 2 do
  begin
    Grid.Cells[I, 0] := 'Col ' + IntToStr(I + 1);
    for J := 1 to 2 do
      Grid.Cells[I, J] := IntToStr(I * 10 + J);
  end;

  Status := TStatusBar.Create(Self);
  Status.Parent := Self;
  Status.SimplePanel := False;
  Status.Panels.Add;
  Status.Panels.Add;
  Status.Panels[0].Text := 'Ready';
  Status.Panels[1].Text := 'TStatusBar';

  { no control has the focus: the button's focus ring appears and disappears with the
    window's active state, and a screenshot compared pixel by pixel must not depend on it }
  ActiveControl := nil;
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
