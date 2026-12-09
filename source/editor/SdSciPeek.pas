{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdSciPeek;

{ D6 Studio - Peek Definition's window: a code editor laid into the code editor's text under a line
  (TSciInset), so the lines after it move down and it scrolls with them. A header - the file's name,
  its line, a close box - over a Scintilla window of its own (TSciPeekView) that shows another file's
  editor, or a second view of the document the host window shows (TSciEdit.ShareDocument) when the
  definition is in the same file. Its text is edited there as in the file's own page.

  Esc in it closes it unless OnEscape says the key is taken (a list or a hint of the code is open), so
  does the close box; the file's name in the header (a click, or a double click on the header) asks
  for the file in its own page (OnPromote). The editor of the line leaving the window, or the line
  going, closes it too (OnClose, after the notification). The owner frees it with Discard. }

interface

uses
  Windows, Messages, Classes, Graphics, Controls, SdUI, SdSciEdit;

const
  WM_SCIPEEKFREE = WM_USER + 403;    // the peek is freed after the message that ended it

type
  TSciPeek = class;

  { the peek's Scintilla window: Esc is the peek's before the editor's }
  TSciPeekView = class(TSciWindow)
  private
    FPeek: TSciPeek;
  protected
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
  end;

  { Esc in the peek: True when it closes the peek (nothing of the code takes the key) }
  TSciPeekEscapeEvent = function(Sender: TObject): Boolean of object;

  TSciPeekPart = (ppNone, ppTitle, ppClose);

  TSciPeek = class(TSciInset)
  private
    FView: TSciPeekView;
    FShared: TSciEdit;          // the second view of the host's document it shows (nil: none)
    FTitle: string;             // the header: the file's name ...
    FNote: string;              // ... and after it, in grey, its line
    FBoxes: TSdPressBoxes;      // the header's parts that act on a click: 0 the close box, 1 the file's name
    FOnClose: TNotifyEvent;
    FOnPromote: TNotifyEvent;
    FOnEscape: TSciPeekEscapeEvent;
    FLines: Integer;            // the lines of code it shows
    FTitleWidth: Integer;       // ... its width as last painted (the link under the pointer)
    function HeaderHeight: Integer;
    procedure SetLines(Value: Integer);
    function PartRect(Part: TSciPeekPart): TRect;
    function BoxOf(Index: Integer; out R: TRect): Boolean;
    procedure Layout;
    procedure CMMouseLeave(var Message: TMessage); message CM_MOUSELEAVE;
    procedure WMCaptureChanged(var Message: TMessage); message WM_CAPTURECHANGED;
    procedure WMSetCursor(var Message: TWMSetCursor); message WM_SETCURSOR;
    procedure CMFontChanged(var Message: TMessage); message CM_FONTCHANGED;
    procedure WMFree(var Message: TMessage); message WM_SCIPEEKFREE;
  protected
    procedure CreateParams(var Params: TCreateParams); override;
    procedure Dismissed; override;
    function Wanted(LineHeight: Integer): Integer; override;
    procedure Resize; override;
    procedure PaintBuffer(C: TCanvas); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure DblClick; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { E's text shown - Shared: a second view of E's document, which the host window shows -, the
      caret at Line, ByteCol (0-based) with the line before it at the view's top; ATitle and ANote
      the header's }
    procedure ShowEdit(E: TSciEdit; Shared: Boolean; const ATitle, ANote: string; Line, ByteCol: Integer);
    { no editor shown any more: another file's leaves the window, the second view goes }
    procedure ReleaseEdit;
    { the height that shows Lines lines of LineHeight: the frame, the header, the lines }
    function HeightFor(Lines, LineHeight: Integer): Integer;
    { the room given back, the editor released, freed after the message being handled }
    procedure Discard;
    { the editor shown (nil: none) }
    function ViewEdit: TSciEdit;
    property View: TSciPeekView read FView;
    { the lines of code it shows: its height (the header's and the frame's added) }
    property Lines: Integer read FLines write SetLines;
    property Title: string read FTitle;
    property Note: string read FNote;
    property OnClose: TNotifyEvent read FOnClose write FOnClose;
    property OnPromote: TNotifyEvent read FOnPromote write FOnPromote;
    property OnEscape: TSciPeekEscapeEvent read FOnEscape write FOnEscape;
  end;

implementation

uses
  SysUtils, Math, Forms, SdEditorThemes, SdEditorOptions;

const
  HeaderPad = 4;                 // above and below the header's text
  TextIndent = 8;                // the header's text from its left

{ ---------------------------------------------------------------- TSciPeekView }

procedure TSciPeekView.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if (Key = VK_ESCAPE) and (Shift = []) and (FPeek <> nil) and
    (not Assigned(FPeek.FOnEscape) or FPeek.FOnEscape(FPeek)) then
  begin
    Key := 0;
    if Assigned(FPeek.FOnClose) then FPeek.FOnClose(FPeek);
    Exit;
  end;
  inherited KeyDown(Key, Shift);
end;

{ ---------------------------------------------------------------- TSciPeek }

constructor TSciPeek.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Buffered := True;
  FLines := 10;
  ControlStyle := ControlStyle - [csCaptureMouse] + [csOpaque];
  FView := TSciPeekView.CreateShared(Self);
  FView.FPeek := Self;
  FView.Borderless := True;
  FView.TabStop := True;
  FView.Parent := Self;
  FBoxes := TSdPressBoxes.Create(Self, BoxOf);
end;

destructor TSciPeek.Destroy;
begin
  ReleaseEdit;
  FBoxes.Free;
  inherited Destroy;
end;

procedure TSciPeek.CreateParams(var Params: TCreateParams);
begin
  inherited CreateParams(Params);
  { the view paints itself: the header's buffer is not copied over it }
  Params.Style := Params.Style or WS_CLIPCHILDREN;
end;

function TSciPeek.ViewEdit: TSciEdit;
begin
  Result := FView.Edit;
end;

procedure TSciPeek.ShowEdit(E: TSciEdit; Shared: Boolean; const ATitle, ANote: string; Line, ByteCol: Integer);
var
  Shown: TSciEdit;
begin
  ReleaseEdit;
  if E = nil then Exit;
  if Shared then
  begin
    FShared := TSciEdit.Create(Self);
    FShared.ShareDocument(E);
    FShared.OnZoom := E.OnZoom;      // a file's editor: the editors' zoom
    FShared.HideAnnotations := True; // the room this peek takes in the host's view: no blank rows here
    Shown := FShared;
  end
  else
    Shown := E;
  FTitle := ATitle;
  FNote := ANote;
  FView.Edit := Shown;
  Shown.ApplyZoom;
  Shown.GotoLineByte(Line, ByteCol, False);
  Shown.ShowLineAtTop(Max(0, Line - 1));
  Layout;
  Invalidate;
end;

procedure TSciPeek.ReleaseEdit;
begin
  if (FView <> nil) and (FView.Edit <> nil) then FView.Edit := nil;
  FreeAndNil(FShared);
end;

procedure TSciPeek.Discard;
begin
  ReleaseEdit;
  Remove;
  FOnClose := nil;
  FOnPromote := nil;
  FOnEscape := nil;
  if HandleAllocated then PostMessage(Handle, WM_SCIPEEKFREE, 0, 0)
  else Free;
end;

{ as TCustomForm.Release: nothing touches the control after its message handler }
procedure TSciPeek.WMFree(var Message: TMessage);
begin
  Free;
end;

procedure TSciPeek.Dismissed;
begin
  inherited Dismissed;
  if Assigned(FOnClose) then FOnClose(Self);
end;

{ the control's font measured on the screen: also before the control has a window; at least the
  close box and a pixel above and below it }
function TSciPeek.HeaderHeight: Integer;
begin
  Result := Max(UIFontHeight(Font) + 2 * HeaderPad, UICloseBoxSize + 2);
end;

function TSciPeek.HeightFor(Lines, LineHeight: Integer): Integer;
begin
  Result := 1 + HeaderHeight + Max(1, Lines) * LineHeight + 1;
end;

procedure TSciPeek.Layout;
var
  H: Integer;
begin
  H := HeaderHeight;
  FView.SetBounds(1, 1 + H, Max(0, ClientWidth - 2), Max(0, ClientHeight - H - 2));
end;

procedure TSciPeek.Resize;
begin
  inherited Resize;
  Layout;
end;

procedure TSciPeek.CMFontChanged(var Message: TMessage);
begin
  inherited;
  Place;
  Layout;
  Invalidate;
end;

procedure TSciPeek.SetLines(Value: Integer);
begin
  Value := Max(1, Value);
  if Value = FLines then Exit;
  FLines := Value;
  Place;
end;

function TSciPeek.Wanted(LineHeight: Integer): Integer;
begin
  Result := HeightFor(FLines, LineHeight);
end;

{ the header's parts: the file's name (its text) and the close box at the right - a caption's
  size (UICloseBoxSize), in the header's middle }
function TSciPeek.PartRect(Part: TSciPeekPart): TRect;
var
  H, S: Integer;
begin
  H := HeaderHeight;
  case Part of
    ppClose:
      begin
        S := UICloseBoxSize;
        Result := Bounds(ClientWidth - 1 - HeaderPad - S, 1 + (H - S) div 2, S, S);
      end;
    ppTitle:
        Result := Bounds(1 + TextIndent, 1 + HeaderPad, FTitleWidth, H - 2 * HeaderPad);
  else
    Result := Rect(0, 0, 0, 0);
  end;
end;

{ FBoxes' boxes: 0 the close box, 1 the file's name while there is one }
function TSciPeek.BoxOf(Index: Integer; out R: TRect): Boolean;
begin
  case Index of
    0: R := PartRect(ppClose);
    1: R := PartRect(ppTitle);
  else
    R := Rect(0, 0, 0, 0);
  end;
  Result := (Index = 0) or ((Index = 1) and (FTitle <> ''));
end;

{ the frame in the accent colour around it, the header on a tint of it over the text's ground with a grey line under it:
  the file's name in the text's colour (underlined under the pointer: it opens the file), its line in grey,
  the close box at the right }
procedure TSciPeek.PaintBuffer(C: TCanvas);
var
  DC: HDC;
  Ground, Fore, Accent, Head: TColor;
  R, T: TRect;
  H: Integer;
begin
  DC := C.Handle;
  Ground := ElementBack(EditorOptions.Colors, eePlainText);
  Fore := ElementFore(EditorOptions.Colors, eePlainText);
  Accent := ColorToRGB(clHighlight);
  Head := UIBlend(Accent, Ground, 14);
  H := HeaderHeight;
  R := ClientRect;
  UIFill(DC, Rect(1, 1, R.Right - 1, 1 + H), Head);
  { a grey line under the header, between it and the code }
  UIFill(DC, Rect(1, H, R.Right - 1, 1 + H), UIBlend(Fore, Ground, 25));
  UIFrame(DC, R, Accent);
  C.Font := Font;
  T := Rect(1 + TextIndent, 1 + HeaderPad, PartRect(ppClose).Left - HeaderPad, 1 + H - HeaderPad);
  if FTitle <> '' then
  begin
    if FBoxes.Hot = 1 then C.Font.Style := [fsUnderline];
    SetBkMode(DC, TRANSPARENT);
    UIText(DC, FTitle, T, DT_SINGLELINE or DT_VCENTER or DT_NOPREFIX or DT_END_ELLIPSIS, Fore);
    C.Font.Style := [];
    FTitleWidth := Min(C.TextWidth(FTitle), T.Right - T.Left);
    T.Left := Min(T.Right, T.Left + FTitleWidth + C.TextWidth('  '));
  end;
  if FNote <> '' then
    UIText(DC, FNote, T, DT_SINGLELINE or DT_VCENTER or DT_NOPREFIX or DT_END_ELLIPSIS, UIBlend(Fore, Head, 55));
  UIDrawCloseBox(DC, PartRect(ppClose), FBoxes.State(0), Fore);
end;

procedure TSciPeek.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  Was: Integer;
begin
  inherited MouseMove(Shift, X, Y);
  Was := FBoxes.Hot;
  FBoxes.Move(X, Y);
  { the parts that act on a click: Windows' link hand at once (WMSetCursor keeps it) }
  if (FBoxes.Hot >= 0) and (FBoxes.Hot <> Was) then Windows.SetCursor(Screen.Cursors[crHandPoint]);
end;

{ over the file's name and the close box the link hand (crHandPoint: Windows' IDC_HAND) }
procedure TSciPeek.WMSetCursor(var Message: TWMSetCursor);
begin
  if (Message.HitTest = HTCLIENT) and (FBoxes.Hot >= 0) then
  begin
    Windows.SetCursor(Screen.Cursors[crHandPoint]);
    Message.Result := 1;
  end
  else
    inherited;
end;

procedure TSciPeek.CMMouseLeave(var Message: TMessage);
begin
  inherited;
  if not FBoxes.Pressed then FBoxes.Reset;
end;

procedure TSciPeek.WMCaptureChanged(var Message: TMessage);
begin
  inherited;
  if UICaptureLost(Self, Message) then FBoxes.Reset;
end;

procedure TSciPeek.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseDown(Button, Shift, X, Y);
  if (Button = mbLeft) and FBoxes.Press(X, Y) then MouseCapture := True;
end;

procedure TSciPeek.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  Box: Integer;
begin
  inherited MouseUp(Button, Shift, X, Y);
  if Button <> mbLeft then Exit;
  Box := FBoxes.Release(X, Y);
  MouseCapture := False;
  case Box of
    0: if Assigned(FOnClose) then FOnClose(Self);
    1: if Assigned(FOnPromote) then FOnPromote(Self);
  end;
end;

{ a double click on the header opens the file in its page, as its name does }
procedure TSciPeek.DblClick;
begin
  inherited DblClick;
  if not FBoxes.Pressed and Assigned(FOnPromote) then FOnPromote(Self);
end;

end.