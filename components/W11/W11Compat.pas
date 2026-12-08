{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Compat;

{ The Windows 11 components on two VCLs: the modernized Delphi 7's (Win32 programs, dcc32) and RAD Studio's (Win64
  programs, its dcc64 - UNICODE defined, string a UTF-16 string). The modernized VCL has names RAD Studio's lacks;
  for RAD Studio this unit makes them from what it has, as the modernized VCL defines them:
  * a control's DPI and values scaled for it (GetControlDpi - RAD Studio's CurrentPPI -, ScaleForDpi, ScaleDpiValue,
    ScaleDpiRect),
  * the place of a drop-down list and a monitor's work area (DropDownListPos, MonitorWorkAreaAt),
  * the main form's taskbar button (MainFormOnTaskbar: Application's), the notification area's record
    (TNotifyIconData4W: ShellAPI's TNotifyIconDataW), an action's class (TContainedAction: System.Actions'), the
    decimal separator (FormatSettings').
  For Delphi 7 it adds RAD Studio's NativeInt and NativeUInt - an integer as wide as a pointer, for an address or an
  object kept in an integer - and CharInSet, its SysUtils function: a character in a set without the compiler's
  warning that a WideChar is cut to a byte there. A unit uses it after the VCL's units. The differences of the two
  VCLs that are not names - the DPI change a control is told of (TW11Control.ChangeScale), the form's DPI message
  (TW11Window), the image lists' resolutions (TW11GlyphImageList), the FPU's exception masks (W11D2D) - are at their
  places, under UNICODE or CPUX64. }

interface

uses
  Windows, Types, SysUtils, Controls, Forms, ShellAPI{$IFDEF UNICODE}, MultiMon, System.Actions{$ENDIF};

{$IFDEF UNICODE}
type
  TNotifyIconData4W = TNotifyIconDataW;
  TContainedAction = System.Actions.TContainedAction;

{ the DPI Control is scaled for (RAD Studio's CurrentPPI) }
function GetControlDpi(Control: TControl): Integer;
{ Value, at 96 DPI, scaled to Control's DPI }
function ScaleForDpi(Value: Integer; Control: TControl): Integer;
{ Value, a size a control keeps, scaled by M / D through its 96 DPI size, so that a round trip of DPI changes ends where
  it began }
function ScaleDpiValue(Value, M, D: Integer): Integer;
{ R's edges scaled with ScaleDpiValue }
function ScaleDpiRect(const R: TRect; M, D: Integer): TRect;
{ the work area of the monitor that holds P (the nearest one) }
function MonitorWorkAreaAt(const P: TPoint): TRect;
{ the top left corner for a drop-down list of AWidth x AHeight at X under a control at ControlRect (screen
  coordinates): below it, else above it when it fits there only, moved into the monitor's work area }
function DropDownListPos(const ControlRect: TRect; X, AWidth, AHeight: Integer): TPoint;
{ the main form has the taskbar button (Application.MainFormOnTaskbar) }
function MainFormOnTaskbar: Boolean;
{ the program's decimal separator }
function DecimalSeparator: Char;
{$ELSE}
type
  NativeInt = Integer;
  NativeUInt = Cardinal;

{ C is in CharSet }
function CharInSet(C: Char; const CharSet: TSysCharSet): Boolean;
{$ENDIF}

{ the number and date formats of Locale (SysUtils' GetLocaleFormatSettings; RAD Studio's TFormatSettings.Create) }
{$IFDEF UNICODE}
procedure LocaleFormatSettings(Locale: LCID; var Fmt: TFormatSettings);
{$ENDIF}

implementation

{$IFDEF UNICODE}
procedure LocaleFormatSettings(Locale: LCID; var Fmt: TFormatSettings);
begin
  Fmt := TFormatSettings.Create(Locale);
end;
{$ENDIF}

{$IFDEF UNICODE}
const
  DefaultDpi = 96;

function GetControlDpi(Control: TControl): Integer;
begin
  Result := Control.CurrentPPI;
  if Result <= 0 then Result := Screen.PixelsPerInch;
end;

function ScaleForDpi(Value: Integer; Control: TControl): Integer;
begin
  Result := MulDiv(Value, GetControlDpi(Control), DefaultDpi);
end;

function ScaleDpiValue(Value, M, D: Integer): Integer;
begin
  if D > 0 then
    Result := MulDiv(MulDiv(Value, DefaultDpi, D), M, DefaultDpi)
  else
    Result := Value;
end;

function ScaleDpiRect(const R: TRect; M, D: Integer): TRect;
begin
  Result := Rect(ScaleDpiValue(R.Left, M, D), ScaleDpiValue(R.Top, M, D), ScaleDpiValue(R.Right, M, D),
    ScaleDpiValue(R.Bottom, M, D));
end;

function MonitorWorkAreaAt(const P: TPoint): TRect;
var
  MonInfo: TMonitorInfo;
begin
  MonInfo.cbSize := SizeOf(MonInfo);
  if GetMonitorInfo(MonitorFromPoint(P, MONITOR_DEFAULTTONEAREST), @MonInfo) then
    Result := MonInfo.rcWork
  else
    SystemParametersInfo(SPI_GETWORKAREA, 0, @Result, 0);
end;

function DropDownListPos(const ControlRect: TRect; X, AWidth, AHeight: Integer): TPoint;
var
  Area: TRect;
begin
  Area := MonitorWorkAreaAt(ControlRect.TopLeft);
  Result.Y := ControlRect.Bottom;
  if (Result.Y + AHeight > Area.Bottom) and (ControlRect.Top - AHeight >= Area.Top) then
    Result.Y := ControlRect.Top - AHeight;
  Result.X := X;
  if Result.X + AWidth > Area.Right then Result.X := Area.Right - AWidth;
  if Result.X < Area.Left then Result.X := Area.Left;
end;

function MainFormOnTaskbar: Boolean;
begin
  Result := Application.MainFormOnTaskbar;
end;

function DecimalSeparator: Char;
begin
  Result := FormatSettings.DecimalSeparator;
end;
{$ELSE}
function CharInSet(C: Char; const CharSet: TSysCharSet): Boolean;
begin
  Result := C in CharSet;
end;
{$ENDIF}

end.
