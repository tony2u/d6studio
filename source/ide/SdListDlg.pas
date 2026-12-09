{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdListDlg;

{ D6 Studio - a list to choose from: View Unit, View Form, Remove From Project, component classes
  with their palette icons (View | Component List, the components of a package). The filter box above the list keeps the rows that hold
  its text (or match its mask with * and ?), those that start with it first; the arrow keys move in
  the list while it has the focus. OK (or a double click on a row) takes the row chosen.
  Also the base of dialogs that choose from such a list and ask more under it (Import Type
  Library / Import ActiveX): they fill FAll, Refill shows it, ChosenChanged follows the row. }

interface

uses
  Windows, Classes, Graphics, Controls, Forms, StdCtrls, ExtCtrls, ActnList;

type
  TListDlg = class(TForm)
    edFilter: TEdit;
    lbItems: TListBox;
    Actions: TActionList;
    aOK: TAction;
    pnlFooter: TPanel;
    lnFooter: TShape;
    btnOK: TButton;
    btnCancel: TButton;
    procedure FormCreate(Sender: TObject);
    procedure edFilterChange(Sender: TObject);
    procedure edFilterKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure lbItemsDblClick(Sender: TObject);
    procedure aOKExecute(Sender: TObject);
    procedure aOKUpdate(Sender: TObject);
  private
    FClasses: TList;            // the rows' component classes by that index; nil: no icons
    procedure DrawClassRow(Control: TWinControl; Index: Integer; Rect: TRect; State: TOwnerDrawState);
  protected
    FAll: TStringList;          // every row; objects: the row's index in the caller's list
    FChoose: Boolean;           // a row is chosen (OK, a double click); False: the list is only shown
    procedure Refill(Chosen: Integer);
    { the row chosen was set by Refill (a click or a key in the list: the list's OnClick) }
    procedure ChosenChanged; virtual;
  public
    destructor Destroy; override;
    { Icons: Items' objects are component classes, each row shows its class's palette icon; OKCaption and
      CancelCaption: the buttons' captions - OKCaption '': the list is only shown, with the one button
      CancelCaption, and False }
    class function Execute(AOwner: TComponent; const ACaption: string; Items: TStrings;
      var Index: Integer; Icons: Boolean = False; const OKCaption: string = 'OK';
      const CancelCaption: string = 'Cancel'): Boolean;
  end;

var
  ListDlg: TListDlg;

implementation

uses
  SdUI, SdCompBar, SdPaletteEngine;

{$R *.dfm}

procedure TListDlg.FormCreate(Sender: TObject);
begin
  UIPrepareForm(Self);
  if UILayoutPass then Exit;
  FAll := TStringList.Create;
  UICueBanner(edFilter, UIFilterCue, True);
end;

destructor TListDlg.Destroy;
begin
  FAll.Free;
  FClasses.Free;
  inherited;
end;

{ a row of component classes: the class's palette icon at its own size, then the row's text; the
  brush and font are the ones the list box chose for the row's state }
procedure TListDlg.DrawClassRow(Control: TWinControl; Index: Integer; Rect: TRect; State: TOwnerDrawState);
var
  C: TCanvas;
  S: string;
begin
  C := lbItems.Canvas;
  C.FillRect(Rect);
  DrawComponentIcon(C, Rect.Left + 4, Rect.Top, Rect.Bottom, TClass(FClasses[Integer(lbItems.Items.Objects[Index])]));
  S := lbItems.Items[Index];
  C.TextOut(Rect.Left + 34, UIListTextTop(C.Handle, Rect), S);
  UIListRowWidth(lbItems, Rect.Left + 34 + C.TextWidth(S));
end;

{ the rows the filter keeps, those that start with its text before those that hold it further
  on, each in the caller's order; Chosen (an index of the caller's list) is selected when it is
  shown, else the first row }
procedure TListDlg.Refill(Chosen: Integer);
var
  Sel: Integer;
begin
  FillFiltered(edFilter.Text, FAll, lbItems.Items);
  Sel := lbItems.Items.IndexOfObject(TObject(Chosen));
  if (Sel < 0) and (lbItems.Items.Count > 0) then Sel := 0;
  lbItems.ItemIndex := Sel;
  ChosenChanged;
end;

procedure TListDlg.ChosenChanged;
begin
end;

procedure TListDlg.edFilterChange(Sender: TObject);
begin
  Refill(-1);
end;

procedure TListDlg.edFilterKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  ForwardListKey(lbItems, Key);
end;

procedure TListDlg.lbItemsDblClick(Sender: TObject);
begin
  if FChoose then aOK.Execute;
end;

procedure TListDlg.aOKExecute(Sender: TObject);
begin
  ModalResult := mrOk;
end;

procedure TListDlg.aOKUpdate(Sender: TObject);
begin
  aOK.Enabled := lbItems.ItemIndex >= 0;
end;

class function TListDlg.Execute(AOwner: TComponent; const ACaption: string; Items: TStrings;
  var Index: Integer; Icons: Boolean = False; const OKCaption: string = 'OK';
  const CancelCaption: string = 'Cancel'): Boolean;
var
  D: TListDlg;
  I: Integer;
begin
  D := TListDlg.Create(AOwner);
  try
    D.Caption := ACaption;
    D.FChoose := OKCaption <> '';
    D.aOK.Caption := OKCaption;
    D.btnCancel.Caption := CancelCaption;
    if not D.FChoose then
    begin
      { the button that closes takes OK's keys too: Enter and Esc }
      D.btnOK.Visible := False;
      D.btnCancel.Default := True;
    end;
    for I := 0 to Items.Count - 1 do D.FAll.AddObject(Items[I], TObject(I));
    if Icons then
    begin
      D.FClasses := TList.Create;
      for I := 0 to Items.Count - 1 do D.FClasses.Add(Items.Objects[I]);
      D.lbItems.ItemHeight := ComponentRowHeight;
      D.lbItems.OnDrawItem := D.DrawClassRow;
    end;
    if (Index < 0) or (Index >= Items.Count) then I := 0 else I := Index;
    D.Refill(I);
    Result := (D.ShowModal = mrOk) and (D.lbItems.ItemIndex >= 0);
    if Result then Index := Integer(D.lbItems.Items.Objects[D.lbItems.ItemIndex]);
  finally
    D.Free;
  end;
end;

end.