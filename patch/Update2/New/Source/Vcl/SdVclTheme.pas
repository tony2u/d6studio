unit SdVclTheme;

{ The parent-background and themed-border flags of Delphi 7's VCL, without Delphi 7's
  control styles.

  Delphi 7 keeps "my parent paints my background" in TWinControl.ParentBackground, which
  reads and writes csParentBackground in TControlStyle; csNeedsBorderPaint tells
  TWinControl.WMNCPaint to have the theme paint the control's border. Neither the styles
  nor the property can be added to this VCL: the members of a type and of a class are part
  of the interface of the units designide60.bpl was compiled against, and a program that
  links a changed VCL is refused with "Never-build package 'designide' must be recompiled"
  - the IDE could not be built at all (PLAN 11.19).

  So the controls that ask for them are kept in tables beside them: no class gains a
  field, a property or a style bit. TWinControl erases its background and paints its
  non-client area through this unit (Controls.pas, WMEraseBkgnd and WMNCPaint) and
  TCustomPanel does not paint its own (ExtCtrls.pas, Paint); those changes are inside the
  implementation, which no unit of designide depends on.

  A control leaves the tables when it is destroyed (TWinControl.Destroy calls Forget), so
  no entry outlives its control. }

interface

uses
  Classes, Controls;

{ Control's parent paints Control's background - with the visual styles on, the theme's
  DrawParentBackground instead of the control's own colour - , or Control paints its own again }
procedure SetParentBackground(Control: TWinControl; Value: Boolean);
{ Control is in the table: its parent paints its background }
function ParentBackground(Control: TWinControl): Boolean;

{ Under the visual styles, the theme paints Control's border (WS_EX_CLIENTEDGE) -
  Delphi 7's csNeedsBorderPaint, which its grids, rich edits, data controls and scrolling
  windows ask for }
procedure SetBorderPaint(Control: TWinControl; Value: Boolean);
{ Control is in the table: its border is the theme's }
function BorderPaint(Control: TWinControl): Boolean;

{ Control is being destroyed: its entries go (no dangling pointer stays behind) }
procedure Forget(Control: TWinControl);

implementation

type
  TFlag = (tfParentBackground, tfBorderPaint);

var
  Tables: array[TFlag] of TList;   // the controls that ask for each flag

function HasFlag(Control: TWinControl; Flag: TFlag): Boolean;
begin
  Result := (Control <> nil) and (Tables[Flag] <> nil) and
    (Tables[Flag].IndexOf(Control) >= 0);
end;

procedure SetFlag(Control: TWinControl; Flag: TFlag; Value: Boolean);
begin
  if Control = nil then Exit;
  if HasFlag(Control, Flag) = Value then Exit;
  if Value then
  begin
    if Tables[Flag] = nil then Tables[Flag] := TList.Create;
    Tables[Flag].Add(Control);
  end
  else
    Tables[Flag].Remove(Control);
  Control.Invalidate;
end;

function ParentBackground(Control: TWinControl): Boolean;
begin
  Result := HasFlag(Control, tfParentBackground);
end;

procedure SetParentBackground(Control: TWinControl; Value: Boolean);
begin
  SetFlag(Control, tfParentBackground, Value);
end;

function BorderPaint(Control: TWinControl): Boolean;
begin
  Result := HasFlag(Control, tfBorderPaint);
end;

procedure SetBorderPaint(Control: TWinControl; Value: Boolean);
begin
  SetFlag(Control, tfBorderPaint, Value);
end;

procedure Forget(Control: TWinControl);
var
  F: TFlag;
begin
  for F := Low(TFlag) to High(TFlag) do
    if Tables[F] <> nil then Tables[F].Remove(Control);
end;

initialization

finalization
  Tables[tfParentBackground].Free;
  Tables[tfBorderPaint].Free;

end.
