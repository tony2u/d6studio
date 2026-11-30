{**********************************************************}
{                                                          }
{     D7 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11Duration;

{ A duration picker: TW11DurationPicker.

  Class tree, and what to override:

    TW11CustomTimePicker (W11Pickers)
    +- TW11DurationPicker  hours, minutes and seconds in segments ('1 h',
                           '05 min', '30 s'); its flyout has a looping column
                           for each, with accept and dismiss buttons. The
                           field, the flyout's place and its keys and wheel
                           are the time picker's. SegmentTexts (and
                           PartText) for other texts.
    TW11TimeFlyout (W11Pickers)
    +- TW11DurationFlyout  the columns of the parts shown (hours up to
                           MaxHours, minutes by MinuteIncrement, seconds);
                           ValueText for other texts.

  It derives from the time picker, so the time picker's Time and
  ClockIdentifier are published too; they do nothing here. }

interface

uses Windows, Messages, Classes, Graphics, Controls, W11Paint, W11Theme, W11Visuals, W11Controls, W11Lists,
  W11Pickers;

type
  TW11DurationPart = (dpHours, dpMinutes, dpSeconds);
  TW11DurationParts = set of TW11DurationPart;

  TW11DurationFlyout = class(TW11TimeFlyout)
  private
    FParts: array of TW11DurationPart;
    FIncrement: Integer;
  protected
    function ValueText(Col, Index: Integer): WideString; override;
  public
    { Fills the columns of Parts for a duration of Seconds, the hours' column going to MaxHours,
      the minutes' by Increment. }
    procedure SetupDuration(Seconds: Integer; Parts: TW11DurationParts; MaxHours, Increment: Integer);
    { The duration the columns show, in seconds. }
    function Duration: Integer;
  end;

  TW11DurationPicker = class(TW11CustomTimePicker)
  private
    FDuration: Integer;
    FShowHours: Boolean;
    FShowSeconds: Boolean;
    FMaxHours: Integer;
    procedure SetDuration(Value: Integer);
    procedure SetShow(Index: Integer; Value: Boolean);
    procedure SetMaxHours(Value: Integer);
    procedure FlyoutAccept(Sender: TObject);
  protected
    function CreateFlyout: TW11PopupWindow; override;
    procedure PrepareFlyout(AFlyout: TW11PopupWindow); override;
    function SegmentTexts: TW11TimeSegments; override;
    { The parts shown: minutes always, hours and seconds as ShowHours and ShowSeconds say. }
    function Parts: TW11DurationParts;
    { The text of Value of Part in the field: '1 h', '05 min', '30 s'. }
    function PartText(Part: TW11DurationPart; Value: Integer): WideString; virtual;
  public
    constructor Create(AOwner: TComponent); override;
  published
    { The duration in seconds. }
    property Duration: Integer read FDuration write SetDuration default 0;
    property Header;
    property MinuteIncrement;
    property SystemFont;
    property TabOrder;
    property TabStop default True;
    property OnChange;
    { The most hours (23 by default, up to 999). }
    property MaxHours: Integer read FMaxHours write SetMaxHours default 23;
    property ShowHours: Boolean index 0 read FShowHours write SetShow default True;
    property ShowSeconds: Boolean index 1 read FShowSeconds write SetShow default True;
  end;

implementation

uses SysUtils;

resourcestring
  SDurationHours = '%d h';
  SDurationMinutes = '%.2d min';
  SDurationSeconds = '%.2d s';

{ ---- TW11DurationFlyout ---- }

procedure TW11DurationFlyout.SetupDuration(Seconds: Integer; Parts: TW11DurationParts; MaxHours,
  Increment: Integer);
var
  P: TW11DurationPart;
  N, H, M, S: Integer;
  Counts, Indexes: array of Integer;
begin
  if Increment < 1 then Increment := 1;
  FIncrement := Increment;
  H := Seconds div 3600;
  M := (Seconds div 60) mod 60;
  S := Seconds mod 60;
  { without an hours' column the minutes hold the hours too }
  if not (dpHours in Parts) then M := Seconds div 60;
  FParts := nil;
  for P := Low(TW11DurationPart) to High(TW11DurationPart) do
    if P in Parts then
    begin
      N := Length(FParts);
      SetLength(FParts, N + 1);
      FParts[N] := P;
    end;
  SetLength(Counts, Length(FParts));
  SetLength(Indexes, Length(FParts));
  for N := 0 to High(FParts) do
    case FParts[N] of
      dpHours:
        begin
          Counts[N] := MaxHours + 1;
          if H > MaxHours then Indexes[N] := MaxHours else Indexes[N] := H;
        end;
      dpMinutes:
        begin
          Counts[N] := 59 div Increment + 1;
          Indexes[N] := M div Increment;
          if Indexes[N] >= Counts[N] then Indexes[N] := Counts[N] - 1;
        end;
    else
      begin
        Counts[N] := 60;
        Indexes[N] := S;
      end;
    end;
  SetColumns(Counts, Indexes);
end;
function TW11DurationFlyout.ValueText(Col, Index: Integer): WideString;
begin
  if (Col < 0) or (Col > High(FParts)) then
  begin
    Result := '';
    Exit;
  end;
  case FParts[Col] of
    dpHours: Result := IntToStr(Index);
    dpMinutes: Result := Format('%.2d', [Index * FIncrement]);
  else
    Result := Format('%.2d', [Index]);
  end;
end;

function TW11DurationFlyout.Duration: Integer;
var
  N: Integer;
begin
  Result := 0;
  for N := 0 to High(FParts) do
    case FParts[N] of
      dpHours: Inc(Result, ColumnIndex(N) * 3600);
      dpMinutes: Inc(Result, ColumnIndex(N) * FIncrement * 60);
      dpSeconds: Inc(Result, ColumnIndex(N));
    end;
end;
{ ---- TW11DurationPicker ---- }

constructor TW11DurationPicker.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FShowHours := True;
  FShowSeconds := True;
  FMaxHours := 23;
end;

function TW11DurationPicker.Parts: TW11DurationParts;
begin
  Result := [dpMinutes];
  if FShowHours then Include(Result, dpHours);
  if FShowSeconds then Include(Result, dpSeconds);
end;

procedure TW11DurationPicker.SetDuration(Value: Integer);
var
  Most: Integer;
begin
  if Value < 0 then Value := 0;
  Most := FMaxHours * 3600 + 3599;
  if Value > Most then Value := Most;
  if Value = FDuration then Exit;
  FDuration := Value;
  Invalidate;
  if not (csLoading in ComponentState) then
    Change;
end;

procedure TW11DurationPicker.SetShow(Index: Integer; Value: Boolean);
begin
  if Index = 0 then FShowHours := Value else FShowSeconds := Value;
  Invalidate;
end;

procedure TW11DurationPicker.SetMaxHours(Value: Integer);
begin
  if Value < 0 then Value := 0;
  if Value > 999 then Value := 999;
  FMaxHours := Value;
  if not (csLoading in ComponentState) then
    SetDuration(FDuration);
end;

function TW11DurationPicker.PartText(Part: TW11DurationPart; Value: Integer): WideString;
begin
  case Part of
    dpHours: Result := Format(SDurationHours, [Value]);
    dpMinutes: Result := Format(SDurationMinutes, [Value]);
  else
    Result := Format(SDurationSeconds, [Value]);
  end;
end;

function TW11DurationPicker.SegmentTexts: TW11TimeSegments;
var
  P: TW11DurationPart;
  N, M: Integer;
begin
  Result := nil;
  for P := Low(TW11DurationPart) to High(TW11DurationPart) do
    if P in Parts then
    begin
      N := Length(Result);
      SetLength(Result, N + 1);
      case P of
        dpHours: Result[N] := PartText(P, FDuration div 3600);
        dpMinutes:
          begin
            if FShowHours then M := (FDuration div 60) mod 60 else M := FDuration div 60;
            Result[N] := PartText(P, M);
          end;
      else
        Result[N] := PartText(P, FDuration mod 60);
      end;
    end;
end;

function TW11DurationPicker.CreateFlyout: TW11PopupWindow;
begin
  Result := TW11DurationFlyout.Create(Self);
  TW11DurationFlyout(Result).OnAccept := FlyoutAccept;
end;

procedure TW11DurationPicker.PrepareFlyout(AFlyout: TW11PopupWindow);
begin
  TW11DurationFlyout(AFlyout).SetupDuration(FDuration, Parts, FMaxHours, MinuteIncrement);
end;

procedure TW11DurationPicker.FlyoutAccept(Sender: TObject);
begin
  SetDuration(TW11DurationFlyout(Sender).Duration);
end;

end.
