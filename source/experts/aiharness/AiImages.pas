{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit AiImages;

{ Pictures for the models that see them: a control painted into a bitmap (the designed form), a bitmap
  (the clipboard's) or a picture file, as Base64 of a PNG - a PNG, JPEG or GIF file as it is - no larger
  than the models take (MaxSide on the long side, made smaller with halftone when larger). PNG through
  GDI+'s flat API, which Windows has: Delphi 6 has no PNG. }

interface

uses
  Windows, SysUtils, Classes, Graphics, Controls, AiCore;

type
  TAiImage = record
    Mime: string;          // image/png, image/jpeg, image/gif
    Data: string;          // Base64
    Width, Height: Integer;
  end;

const
  { the longest side the models take without making it smaller themselves }
  MaxSide = 1568;
  { the largest picture file sent as it is (Base64 makes it a third larger; the APIs take 5 MB) }
  MaxFileBytes = 3 * 1024 * 1024;

{ C painted as it is shown (its client area, with its controls) }
function ControlImage(C: TWinControl; out Image: TAiImage; out Problem: string): Boolean;
{ C as it is on screen: its client area cut from a picture of its top-level window as Windows shows it; False (Problem)
  when it is not shown - a hidden designed form's native controls draw their content into no other picture }
function ScreenControlImage(C: TWinControl; out Image: TAiImage; out Problem: string): Boolean;
function BitmapImage(B: TBitmap; out Image: TAiImage; out Problem: string): Boolean;
{ the top-level window H as Windows shows it, its frame too (PrintWindow: also a window off the screen or under others) }
function WindowImage(H: HWND; out Image: TAiImage; out Problem: string): Boolean;
{ Image as the picture a tool's result sends the model after the round's results; Name (UTF-8) for its line }
procedure PutImage(Res: TAiToolResult; const Image: TAiImage; const Name: string);
{ a picture file: PNG, JPEG, GIF, BMP (an IDE string) }
function FileImage(const FileName: string; out Image: TAiImage; out Problem: string): Boolean;
function IsImageFile(const FileName: string): Boolean;
{ 'a picture, 800 x 600' }
function ImageText(const Image: TAiImage): string;

implementation

uses
  ActiveX, ComObj, AiText;

type
  TGdiplusStartupInput = record
    GdiplusVersion: UINT;
    DebugEventCallback: Pointer;
    SuppressBackgroundThread: BOOL;
    SuppressExternalCodecs: BOOL;
  end;

const
  GdiPlusDll = 'gdiplus.dll';
  PngEncoder: TGUID = '{557CF406-1A04-11D3-9A73-0000F81EF32E}';

function GdiplusStartup(out Token: KitNativeUInt; const Input: TGdiplusStartupInput; Output: Pointer): Integer; stdcall;
  external GdiPlusDll;
procedure GdiplusShutdown(Token: KitNativeUInt); stdcall; external GdiPlusDll;
function GdipCreateBitmapFromHBITMAP(Hbm: HBITMAP; Hpal: HPALETTE; out Bitmap: Pointer): Integer; stdcall;
  external GdiPlusDll;
function GdipSaveImageToStream(Image: Pointer; Stream: IStream; ClsidEncoder: PGUID; Params: Pointer): Integer;
  stdcall; external GdiPlusDll;
function GdipLoadImageFromFile(FileName: PWideChar; out Image: Pointer): Integer; stdcall; external GdiPlusDll;
function GdipGetImageWidth(Image: Pointer; out Width: UINT): Integer; stdcall; external GdiPlusDll;
function GdipGetImageHeight(Image: Pointer; out Height: UINT): Integer; stdcall; external GdiPlusDll;
function GdipCreateHBITMAPFromBitmap(Bitmap: Pointer; out Hbm: HBITMAP; Background: DWORD): Integer; stdcall;
  external GdiPlusDll;
function GdipDisposeImage(Image: Pointer): Integer; stdcall; external GdiPlusDll;

var
  GdiToken: KitNativeUInt;     // ULONG_PTR
  GdiStarted: Boolean;

function StartGdiPlus: Boolean;
var
  Input: TGdiplusStartupInput;
begin
  if not GdiStarted then
  begin
    FillChar(Input, SizeOf(Input), 0);
    Input.GdiplusVersion := 1;
    GdiStarted := GdiplusStartup(GdiToken, Input, nil) = 0;
  end;
  Result := GdiStarted;
end;

function ImageText(const Image: TAiImage): string;
begin
  Result := Format('a picture, %d x %d', [Image.Width, Image.Height]);
end;

const
  { the files the input box takes as pictures }
  ImageExtensions: array[0..4] of string = ('.png', '.jpg', '.jpeg', '.gif', '.bmp');

function IsImageFile(const FileName: string): Boolean;
var
  E: string;
  I: Integer;
begin
  E := LowerCase(ExtractFileExt(FileName));
  Result := True;
  for I := 0 to High(ImageExtensions) do
    if E = ImageExtensions[I] then Exit;
  Result := False;
end;

{ the media type of a picture the models take as it is - PNG, JPEG or GIF -, by the signature its bytes begin with
  (a file's extension may say otherwise); '' for another }
function MimeOfBytes(const Bytes: string): string;
begin
  if Copy(Bytes, 1, 8) = #$0089'PNG'#13#10#$1A#10 then Result := 'image/png'
  else if Copy(Bytes, 1, 3) = #$00FF#$00D8#$00FF then Result := 'image/jpeg'
  else if (Copy(Bytes, 1, 6) = 'GIF87a') or (Copy(Bytes, 1, 6) = 'GIF89a') then Result := 'image/gif'
  else Result := '';
end;

{ B no larger than MaxSide on its long side: itself, or a new bitmap made smaller (the caller frees it) }
function Fitted(B: TBitmap): TBitmap;
var
  W, H: Integer;
begin
  Result := B;
  if (B.Width <= MaxSide) and (B.Height <= MaxSide) then Exit;
  if B.Width >= B.Height then
  begin
    W := MaxSide;
    H := MulDiv(B.Height, MaxSide, B.Width);
  end
  else
  begin
    H := MaxSide;
    W := MulDiv(B.Width, MaxSide, B.Height);
  end;
  if W < 1 then W := 1;
  if H < 1 then H := 1;
  Result := TBitmap.Create;
  Result.PixelFormat := pf24bit;
  Result.Width := W;
  Result.Height := H;
  SetStretchBltMode(Result.Canvas.Handle, HALFTONE);
  SetBrushOrgEx(Result.Canvas.Handle, 0, 0, nil);
  StretchBlt(Result.Canvas.Handle, 0, 0, W, H, B.Canvas.Handle, 0, 0, B.Width, B.Height, SRCCOPY);
end;

{ the bytes of B as PNG }
function PngBytes(B: TBitmap): string;
var
  Bmp: Pointer;
  S: IStream;
  H: HGLOBAL;
  Size: {$IFDEF UNICODE}UInt64{$ELSE}Largeint{$ENDIF};
  P: Pointer;
begin
  Result := '';
  if not StartGdiPlus then raise Exception.Create('GDI+ could not be started.');
  if GdipCreateBitmapFromHBITMAP(B.Handle, B.Palette, Bmp) <> 0 then
    raise Exception.Create('GDI+ could not take the bitmap.');
  try
    OleCheck(CreateStreamOnHGlobal(0, True, S));
    if GdipSaveImageToStream(Bmp, S, @PngEncoder, nil) <> 0 then raise Exception.Create('GDI+ could not write PNG.');
    OleCheck(S.Seek(0, STREAM_SEEK_END, Size));
    OleCheck(GetHGlobalFromStream(S, H));
    P := GlobalLock(H);
    try
      Result := KitWidenBuf(P, Integer(Size));
    finally
      GlobalUnlock(H);
    end;
  finally
    GdipDisposeImage(Bmp);
  end;
end;

function BitmapImage(B: TBitmap; out Image: TAiImage; out Problem: string): Boolean;
var
  F: TBitmap;
begin
  Result := False;
  Problem := '';
  if (B = nil) or (B.Width < 1) or (B.Height < 1) then
  begin
    Problem := 'The picture is empty.';
    Exit;
  end;
  F := Fitted(B);
  try
    try
      Image.Mime := 'image/png';
      Image.Data := Base64Encode(PngBytes(F));
      Image.Width := F.Width;
      Image.Height := F.Height;
      Result := True;
    except
      on E: Exception do Problem := E.Message;
    end;
  finally
    if F <> B then F.Free;
  end;
end;

function ControlImage(C: TWinControl; out Image: TAiImage; out Problem: string): Boolean;
var
  B: TBitmap;
begin
  B := TBitmap.Create;
  try
    B.PixelFormat := pf24bit;
    B.Width := C.ClientWidth;
    B.Height := C.ClientHeight;
    B.Canvas.Brush.Color := clBtnFace;
    B.Canvas.FillRect(Rect(0, 0, B.Width, B.Height));
    { through the canvas, which PaintTo locks: a native control sends its parent messages while it paints, and the
      VCL frees an unlocked bitmap canvas's device context after each one (FreeMemoryContexts) - the controls after
      the first native one went nowhere }
    C.PaintTo(B.Canvas, 0, 0);
    Result := BitmapImage(B, Image, Problem);
  finally
    B.Free;
  end;
end;

function PrintWindow_(Wnd: HWND; DC: HDC; Flags: UINT): BOOL; stdcall; external user32 name 'PrintWindow';

{ the top-level window H as Windows shows it (PW_RENDERFULLCONTENT, else its plain picture) into B, as large as the
  window }
function WindowBitmap(H: HWND; B: TBitmap): Boolean;
var
  R: TRect;
begin
  Result := GetWindowRect(H, R) and (R.Right > R.Left) and (R.Bottom > R.Top);
  if not Result then Exit;
  B.PixelFormat := pf32bit;
  B.Width := R.Right - R.Left;
  B.Height := R.Bottom - R.Top;
  { locked: a window of the IDE's own process paints through its window procedure, which frees an unlocked bitmap
    canvas's device context (ControlImage) }
  B.Canvas.Lock;
  try
    Result := PrintWindow_(H, B.Canvas.Handle, 2) or PrintWindow_(H, B.Canvas.Handle, 0);
  finally
    B.Canvas.Unlock;
  end;
end;

function WindowImage(H: HWND; out Image: TAiImage; out Problem: string): Boolean;
var
  B: TBitmap;
begin
  Result := False;
  Problem := 'The window could not be pictured.';
  B := TBitmap.Create;
  try
    if not WindowBitmap(H, B) then Exit;
    B.PixelFormat := pf24bit;
    Result := BitmapImage(B, Image, Problem);
  finally
    B.Free;
  end;
end;

procedure PutImage(Res: TAiToolResult; const Image: TAiImage; const Name: string);
begin
  Res.ImageMime := Image.Mime;
  Res.ImageData := Image.Data;
  Res.ImageText := Name + ': ' + ImageText(Image);
end;

function ScreenControlImage(C: TWinControl; out Image: TAiImage; out Problem: string): Boolean;
var
  Top: HWND;
  R: TRect;
  P: TPoint;
  Whole, B: TBitmap;
  DC: HDC;
  Copied: Boolean;
begin
  Result := False;
  Problem := 'It is not shown.';
  if not C.HandleAllocated or not IsWindowVisible(C.Handle) then Exit;
  Whole := TBitmap.Create;
  B := TBitmap.Create;
  try
    B.PixelFormat := pf32bit;
    B.Width := C.ClientWidth;
    B.Height := C.ClientHeight;
    { its pixels as Windows has them (every window is composited: its device context reads them, under other windows
      too) }
    DC := GetDC(C.Handle);
    Copied := (DC <> 0) and BitBlt(B.Canvas.Handle, 0, 0, B.Width, B.Height, DC, 0, 0, SRCCOPY);
    if DC <> 0 then ReleaseDC(C.Handle, DC);
    if not Copied then
    begin
      { else its top-level window's picture, its area cut from it }
      Top := GetAncestor(C.Handle, GA_ROOT);
      if (Top = 0) or not GetWindowRect(Top, R) or not WindowBitmap(Top, Whole) then Exit;
      P := C.ClientToScreen(Point(0, 0));
      BitBlt(B.Canvas.Handle, 0, 0, B.Width, B.Height, Whole.Canvas.Handle, P.X - R.Left, P.Y - R.Top, SRCCOPY);
    end;
    B.PixelFormat := pf24bit;
    Result := BitmapImage(B, Image, Problem);
  finally
    B.Free;
    Whole.Free;
  end;
end;

function FileImage(const FileName: string; out Image: TAiImage; out Problem: string): Boolean;
var  Img: Pointer;
  W, H: UINT;
  Hbm: HBITMAP;
  B: TBitmap;
  Mime, Bytes: string;
begin
  Result := False;
  Problem := '';
  if not StartGdiPlus then
  begin
    Problem := 'GDI+ could not be started.';
    Exit;
  end;
  if GdipLoadImageFromFile(PWideChar(CodePageToWide(FileName, CP_ACP)), Img) <> 0 then
  begin
    Problem := ExtractFileName(FileName) + ' is no picture that can be read.';
    Exit;
  end;
  try
    GdipGetImageWidth(Img, W);
    GdipGetImageHeight(Img, H);
    { a PNG, JPEG or GIF the models take as it is - its media type its bytes' }
    if (Integer(W) <= MaxSide) and (Integer(H) <= MaxSide) then
    begin
      Bytes := ReadFileBytes(FileName);
      Mime := MimeOfBytes(Bytes);
      if (Mime <> '') and (Length(Bytes) <= MaxFileBytes) then
      begin
        Image.Mime := Mime;
        Image.Data := Base64Encode(Bytes);
        Image.Width := W;
        Image.Height := H;
        Result := True;
        Exit;
      end;
    end;
    { any other: drawn into a bitmap, made smaller, written as PNG }
    if GdipCreateHBITMAPFromBitmap(Img, Hbm, $FFFFFFFF) <> 0 then
    begin
      Problem := ExtractFileName(FileName) + ' could not be drawn.';
      Exit;
    end;
    B := TBitmap.Create;
    try
      B.Handle := Hbm;
      Result := BitmapImage(B, Image, Problem);
    finally
      B.Free;
    end;
  finally
    GdipDisposeImage(Img);
  end;
end;

initialization
finalization
  if GdiStarted then GdiplusShutdown(GdiToken);
end.
