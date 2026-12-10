{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

{ Text helpers of the IDE experts (source\experts\kit: the AI harness's unit AiText, the Git expert's
  GitText). The experts keep text as UTF-8 - the wire format of the model APIs, git's output; the
  IDE's strings are in the process code page (CP_ACP): UTF-8 in D6 Studio's UTF-8 mode, the system
  code page in Delphi 6's IDE. The conversions here go through WideString with explicit code pages,
  so they are right in both. Files on disk are read with their encoding detected (BOM, valid UTF-8,
  else the system code page) and written back in it. Text is built with TKitStringBuilder, which
  doubles its capacity: Delphi 6's TStringStream and repeated concatenation copy the whole text at
  every step.
  Also the experts' settings in the registry (KitReadRegString, KitWriteRegString) and a code
  address as module + offset (KitAddrInfo).
  RAD Studio (UNICODE: string is UTF-16): the IDE's strings are UTF-16 - the conversions take CP_ACP as
  the IDE's own strings, so CodePageToWide(S, CP_ACP) is S as it is -, and a string of bytes (UTF-8, a
  file's or a pipe's bytes) holds one byte in each character (U+0000..U+00FF), so the code that reads
  bytes is the same in both compilers. KitNarrow / KitWiden turn such a string into the bytes Windows
  reads and writes and back.
  The unit (interface: uses Windows, SysUtils, Classes; implementation: uses Registry) includes this
  file in its interface with KIT_INTERFACE defined and again in its implementation. }

{$IFDEF KIT_INTERFACE}

{$I ..\kit\KitCompiler.inc}

type
  TKitFileEncoding = (feAnsi, feUtf8, feUtf8Bom, feUtf16LE, feUtf16BE);

  { bytes as Windows reads and writes them: a string of bytes in Delphi 6; RawByteString in RAD Studio, where a
    string of bytes holds one in each character }
  KitBytes = {$IFDEF UNICODE}RawByteString{$ELSE}string{$ENDIF};

  { integers as large as a pointer (SIZE_T, DWORD_PTR, an object in a list's Objects): Delphi 6 knows NativeInt and
    NativeUInt, but makes them 64 bits }
  KitNativeInt = {$IFDEF UNICODE}NativeInt{$ELSE}Integer{$ENDIF};
  KitNativeUInt = {$IFDEF UNICODE}NativeUInt{$ELSE}Cardinal{$ENDIF};

  { a string built piece by piece in amortized linear time }
  TKitStringBuilder = class
  private
    FData: string;
    FLen: Integer;
    procedure Grow(Need: Integer);
  public
    procedure Append(const S: string); overload;
    procedure Append(P: PChar; Count: Integer); overload;
    { Count bytes at P, one in each character }
    procedure AppendBytes(P: Pointer; Count: Integer);
    procedure AppendChar(C: Char);
    procedure Clear;
    { the text built so far }
    function Text: string;
    property Length: Integer read FLen;
  end;

{ ---- code pages }
{ a string of bytes as the bytes Windows takes, and back (Delphi 6: the string itself) }
function KitNarrow(const S: string): KitBytes;
function KitWiden(const B: KitBytes): string;
{ Count bytes at P as a string of bytes }
function KitWidenBuf(P: Pointer; Count: Integer): string;
function CodePageToWide(const S: string; CodePage: Cardinal): WideString;
function WideToCodePage(const W: WideString; CodePage: Cardinal): string;
function Utf8ToWide(const S: string): WideString;
function WideToUtf8(const W: WideString): string;
{ S has a byte of $80 or more }
function HasHighBytes(const S: string): Boolean;
{ IDE string (process code page) <-> UTF-8 }
function IdeToUtf8(const S: string): string;
function Utf8ToIde(const S: string): string;
{ the system's ANSI code page of programs without a UTF-8 manifest (never 65001): the code page
  of source files without a BOM and of dcc32 }
function SystemCodePage: Cardinal;
{ the process runs with UTF-8 as its ANSI code page (D6 Studio's UTF-8 mode); False in RAD Studio, whose IDE
  strings are UTF-16 }
function ProcessIsUtf8: Boolean;
{ the IDE's strings hold any character: D6 Studio's UTF-8 mode, RAD Studio }
function IdeIsUnicode: Boolean;
function IsValidUtf8(const S: string): Boolean;
{ S with invalid UTF-8 sequences replaced by U+FFFD }
function SanitizeUtf8(const S: string): string;
{ S (an IDE string) without its last character: one of several bytes - UTF-8, a double-byte code
  page - goes whole }
function DropLastChar(const S: string): string;

{ ---- files: names in UTF-16 reach Windows as they are; the IDE's names (its code page) go through
  them. A file that cannot be opened raises EFOpenError, one that cannot be made EFCreateError }
function ReadFileW(const Name: WideString): string;
procedure WriteFileW(const Name: WideString; const Bytes: string);
function FileExistsW(const Name: WideString): Boolean;
function DirExistsW(const Name: WideString): Boolean;
function ReadFileBytes(const FileName: string): string;
{ file bytes -> UTF-8, with the encoding found }
function DecodeText(const Bytes: string; out Encoding: TKitFileEncoding): string;
{ UTF-8 -> file bytes in Encoding }
function EncodeText(const Utf8: string; Encoding: TKitFileEncoding): string;
function ReadTextFile(const FileName: string; out Encoding: TKitFileEncoding): string;
{ the encoding a file's first bytes announce by a byte order mark; False: none }
function KitBomEncoding(const Head: string; out Encoding: TKitFileEncoding): Boolean;
{ a file's last write time as a DOS date (FileAge's), -1 when it is missing: RAD Studio's FileAge of one argument is
  deprecated }
function KitFileAge(const FileName: string): Integer;
{ a file's last write time and size as a text that changes with them; '' when the file is missing }
function KitFileStamp(const FileName: string): string;
{ a middle dot in the IDE's code page, and the separator of a status line's parts made of it }
function KitMiddleDot: string;
function KitDot: string;

{ ---- lines (1-based lines and character positions) }
{ CR LF, LF and CR as NewLine }
function NormalizeNewLines(const S, NewLine: string): string;
{ S begins with Prefix (case-sensitive) }
function KitStartsWith(const S, Prefix: string): Boolean;
{ S without trailing white space }
function TrimRightText(const S: string): string;

{ ---- settings and diagnostics }
{ the string value Name of HKEY_CURRENT_USER\Key; Default when the key or the value is missing }
function KitReadRegString(const Key, Name, Default: string): string;
{ the string value Name of HKEY_CURRENT_USER\Key written, the key made when it is missing }
procedure KitWriteRegString(const Key, Name, Value: string);
{ a code address as its pointer and module + offset ('00401234 (x.bpl+$1234)'): the module's map
  names the routine }
function KitAddrInfo(P: Pointer): string;

{$ELSE}

const
  LOCALE_IDEFAULTANSICODEPAGE_ = $1004;

var
  FSystemCP: Cardinal;

{ ---------------------------------------------------------------- TKitStringBuilder }

procedure TKitStringBuilder.Grow(Need: Integer);
var
  Cap: Integer;
begin
  Cap := System.Length(FData);
  if FLen + Need <= Cap then Exit;
  Cap := Cap * 2;
  if Cap < FLen + Need then Cap := FLen + Need;
  if Cap < 64 then Cap := 64;
  SetLength(FData, Cap);
end;

procedure TKitStringBuilder.Append(P: PChar; Count: Integer);
begin
  if Count <= 0 then Exit;
  Grow(Count);
  Move(P^, FData[FLen + 1], Count * SizeOf(Char));
  Inc(FLen, Count);
end;

procedure TKitStringBuilder.AppendBytes(P: Pointer; Count: Integer);
{$IFDEF UNICODE}
var
  I: Integer;
{$ENDIF}
begin
  {$IFDEF UNICODE}
  if Count <= 0 then Exit;
  Grow(Count);
  for I := 0 to Count - 1 do FData[FLen + 1 + I] := Char(Ord(PAnsiChar(P)[I]));
  Inc(FLen, Count);
  {$ELSE}
  Append(PChar(P), Count);
  {$ENDIF}
end;

procedure TKitStringBuilder.Append(const S: string);
begin
  if S <> '' then Append(PChar(S), System.Length(S));
end;

procedure TKitStringBuilder.AppendChar(C: Char);
begin
  Grow(1);
  Inc(FLen);
  FData[FLen] := C;
end;

procedure TKitStringBuilder.Clear;
begin
  FLen := 0;
end;

function TKitStringBuilder.Text: string;
begin
  Result := Copy(FData, 1, FLen);
end;

{ ---------------------------------------------------------------- code pages }

function KitNarrow(const S: string): KitBytes;
{$IFDEF UNICODE}
var
  I: Integer;
  P: PAnsiChar;
begin
  SetLength(Result, Length(S));
  P := PAnsiChar(Pointer(Result));
  for I := 1 to Length(S) do P[I - 1] := AnsiChar(Byte(Ord(S[I])));
end;
{$ELSE}
begin
  Result := S;
end;
{$ENDIF}

function KitWiden(const B: KitBytes): string;
begin
  {$IFDEF UNICODE}
  Result := KitWidenBuf(Pointer(B), Length(B));
  {$ELSE}
  Result := B;
  {$ENDIF}
end;

function KitWidenBuf(P: Pointer; Count: Integer): string;
{$IFDEF UNICODE}
var
  I: Integer;
{$ENDIF}
begin
  if Count <= 0 then
  begin
    Result := '';
    Exit;
  end;
  {$IFDEF UNICODE}
  SetLength(Result, Count);
  for I := 0 to Count - 1 do Result[I + 1] := Char(Ord(PAnsiChar(P)[I]));
  {$ELSE}
  SetString(Result, PChar(P), Count);
  {$ENDIF}
end;

function CodePageToWide(const S: string; CodePage: Cardinal): WideString;
var
  N: Integer;
  B: KitBytes;
begin
  Result := '';
  if S = '' then Exit;
  {$IFDEF UNICODE}
  { the IDE's strings are UTF-16 already }
  if CodePage = CP_ACP then
  begin
    Result := S;
    Exit;
  end;
  {$ENDIF}
  B := KitNarrow(S);
  N := MultiByteToWideChar(CodePage, 0, PAnsiChar(B), Length(B), nil, 0);
  if N <= 0 then Exit;
  SetLength(Result, N);
  MultiByteToWideChar(CodePage, 0, PAnsiChar(B), Length(B), PWideChar(Result), N);
end;

function WideToCodePage(const W: WideString; CodePage: Cardinal): string;
var
  N: Integer;
  B: KitBytes;
begin
  Result := '';
  if W = '' then Exit;
  {$IFDEF UNICODE}
  if CodePage = CP_ACP then
  begin
    Result := W;
    Exit;
  end;
  {$ENDIF}
  N := WideCharToMultiByte(CodePage, 0, PWideChar(W), Length(W), nil, 0, nil, nil);
  if N <= 0 then Exit;
  SetLength(B, N);
  WideCharToMultiByte(CodePage, 0, PWideChar(W), Length(W), PAnsiChar(B), N, nil, nil);
  Result := KitWiden(B);
end;

function Utf8ToWide(const S: string): WideString;
begin
  Result := CodePageToWide(S, CP_UTF8);
end;

function WideToUtf8(const W: WideString): string;
begin
  Result := WideToCodePage(W, CP_UTF8);
end;

function ProcessIsUtf8: Boolean;
begin
  {$IFDEF UNICODE}
  { the IDE's strings are UTF-16, whatever the process code page }
  Result := False;
  {$ELSE}
  Result := GetACP = CP_UTF8;
  {$ENDIF}
end;

function IdeIsUnicode: Boolean;
begin
  {$IFDEF UNICODE}
  Result := True;
  {$ELSE}
  Result := ProcessIsUtf8;
  {$ENDIF}
end;

function HasHighBytes(const S: string): Boolean;
var
  I: Integer;
begin
  Result := True;
  for I := 1 to Length(S) do
    if Ord(S[I]) >= $80 then Exit;
  Result := False;
end;

function IdeToUtf8(const S: string): string;
begin
  if not HasHighBytes(S) then Result := S
  else if ProcessIsUtf8 then Result := SanitizeUtf8(S)
  else Result := WideToUtf8(CodePageToWide(S, CP_ACP));
end;

function Utf8ToIde(const S: string): string;
begin
  if ProcessIsUtf8 or not HasHighBytes(S) then Result := S
  else Result := WideToCodePage(Utf8ToWide(S), CP_ACP);
end;

function SystemCodePage: Cardinal;
var
  Buf: array[0..15] of WideChar;
  I: Integer;
  CP: Cardinal;
begin
  if FSystemCP = 0 then
  begin
    { worked out in a local: another thread may ask meanwhile }
    CP := 0;
    if GetLocaleInfoW(LOCALE_SYSTEM_DEFAULT, LOCALE_IDEFAULTANSICODEPAGE_, Buf, 16) > 0 then
    begin
      I := 0;
      while (I < 16) and (Buf[I] >= '0') and (Buf[I] <= '9') do
      begin
        CP := CP * 10 + Cardinal(Ord(Buf[I]) - Ord('0'));
        Inc(I);
      end;
    end;
    if (CP = 0) or (CP = CP_UTF8) then CP := 1252;
    FSystemCP := CP;
  end;
  Result := FSystemCP;
end;

{ the length of the valid UTF-8 sequence at P (1..4), 0 when it is not one }
function Utf8SeqLen(P: PChar; Left: Integer): Integer;
var
  B0, B1: Byte;
  I: Integer;
begin
  Result := 0;
  B0 := Byte(P[0]);
  case B0 of
    $00..$7F: begin Result := 1; Exit; end;
    $C2..$DF: Result := 2;
    $E0..$EF: Result := 3;
    $F0..$F4: Result := 4;
  else
    Exit;
  end;
  if Result > Left then
  begin
    Result := 0;
    Exit;
  end;
  for I := 1 to Result - 1 do
    if (Byte(P[I]) and $C0) <> $80 then
    begin
      Result := 0;
      Exit;
    end;
  B1 := Byte(P[1]);
  case B0 of
    $E0: if B1 < $A0 then Result := 0;          // overlong
    $ED: if B1 > $9F then Result := 0;          // surrogates
    $F0: if B1 < $90 then Result := 0;          // overlong
    $F4: if B1 > $8F then Result := 0;          // above U+10FFFF
  end;
end;

function IsValidUtf8(const S: string): Boolean;
var
  I, N, L: Integer;
begin
  Result := False;
  I := 1;
  L := Length(S);
  while I <= L do
  begin
    if Ord(S[I]) < $80 then Inc(I)
    else
    begin
      N := Utf8SeqLen(@S[I], L - I + 1);
      if N = 0 then Exit;
      Inc(I, N);
    end;
  end;
  Result := True;
end;

function SanitizeUtf8(const S: string): string;
const
  Replacement = #$00EF#$00BF#$00BD;
var
  I, N, L, Start: Integer;
  B: TKitStringBuilder;
begin
  if IsValidUtf8(S) then
  begin
    Result := S;
    Exit;
  end;
  B := TKitStringBuilder.Create;
  try
    I := 1;
    L := Length(S);
    Start := 1;
    while I <= L do
    begin
      if Ord(S[I]) < $80 then N := 1 else N := Utf8SeqLen(@S[I], L - I + 1);
      if N = 0 then
      begin
        { the valid run before it, then the replacement }
        B.Append(@S[Start], I - Start);
        B.Append(Replacement);
        Inc(I);
        Start := I;
      end
      else Inc(I, N);
    end;
    B.Append(@S[Start], L - Start + 1);
    Result := B.Text;
  finally
    B.Free;
  end;
end;

function DropLastChar(const S: string): string;
var
  N: Integer;
begin
  N := Length(S);
  if N = 0 then
  begin
    Result := '';
    Exit;
  end;
  {$IFDEF UNICODE}
  { a surrogate pair goes whole }
  if (N > 1) and (Ord(S[N]) >= $DC00) and (Ord(S[N]) <= $DFFF) and (Ord(S[N - 1]) >= $D800) and
    (Ord(S[N - 1]) <= $DBFF) then Dec(N);
  {$ELSE}
  if ProcessIsUtf8 then
    while (N > 1) and ((Byte(S[N]) and $C0) = $80) do Dec(N)
  else if (N > 1) and (ByteType(S, N) = mbTrailByte) then Dec(N);
  {$ENDIF}
  Result := Copy(S, 1, N - 1);
end;

{ ---------------------------------------------------------------- files }

{ the failure of a file's opening: the name and Windows' reason (read before anything else asks) }
function FileFailure(const Fmt: string; const Name: WideString): string;
var
  Err: DWORD;
begin
  Err := GetLastError;
  Result := Format(Fmt, [WideToCodePage(Name, CP_ACP), SysErrorMessage(Err)]);
end;

function ReadFileW(const Name: WideString): string;
var
  H: THandle;
  Size, Read: DWORD;
  B: KitBytes;
begin
  Result := '';
  H := CreateFileW(PWideChar(Name), GENERIC_READ, FILE_SHARE_READ or FILE_SHARE_WRITE or FILE_SHARE_DELETE,
    nil, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, 0);
  if H = INVALID_HANDLE_VALUE then raise EFOpenError.CreateFmt('%s', [FileFailure('Cannot open file %s. %s', Name)]);
  try
    Size := GetFileSize(H, nil);
    SetLength(B, Size);
    if (Size > 0) and (not ReadFile(H, PAnsiChar(B)^, Size, Read, nil) or (Read <> Size)) then
      raise EFOpenError.CreateFmt('%s', [FileFailure('Cannot read file %s. %s', Name)]);
  finally
    CloseHandle(H);
  end;
  Result := KitWiden(B);
end;

procedure WriteFileW(const Name: WideString; const Bytes: string);
var
  H: THandle;
  Written: DWORD;
  B: KitBytes;
begin
  B := KitNarrow(Bytes);
  H := CreateFileW(PWideChar(Name), GENERIC_WRITE, 0, nil, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, 0);
  if H = INVALID_HANDLE_VALUE then raise EFCreateError.CreateFmt('%s', [FileFailure('Cannot create file %s. %s', Name)]);
  try
    if (B <> '') and (not WriteFile(H, PAnsiChar(B)^, Length(B), Written, nil) or
      (Written <> DWORD(Length(B)))) then
      raise EFCreateError.CreateFmt('%s', [FileFailure('Cannot write file %s. %s', Name)]);
  finally
    CloseHandle(H);
  end;
end;

function FileExistsW(const Name: WideString): Boolean;
var
  A: DWORD;
begin
  A := GetFileAttributesW(PWideChar(Name));
  Result := (A <> $FFFFFFFF) and (A and FILE_ATTRIBUTE_DIRECTORY = 0);
end;

function DirExistsW(const Name: WideString): Boolean;
var
  A: DWORD;
begin
  A := GetFileAttributesW(PWideChar(Name));
  Result := (A <> $FFFFFFFF) and (A and FILE_ATTRIBUTE_DIRECTORY <> 0);
end;

function ReadFileBytes(const FileName: string): string;
begin
  Result := ReadFileW(CodePageToWide(FileName, CP_ACP));
end;

function SwapBytes16(const S: string): string;
var
  I: Integer;
  C: Char;
begin
  Result := S;
  UniqueString(Result);
  I := 1;
  while I < Length(Result) do
  begin
    C := Result[I];
    Result[I] := Result[I + 1];
    Result[I + 1] := C;
    Inc(I, 2);
  end;
end;

function Utf16BytesToUtf8(const Bytes: string): string;
var
  W: WideString;
  N: Integer;
  B: KitBytes;
begin
  B := KitNarrow(Bytes);
  N := Length(B) div 2;
  SetLength(W, N);
  if N > 0 then Move(PAnsiChar(B)^, W[1], N * 2);
  Result := WideToUtf8(W);
end;

function KitBomEncoding(const Head: string; out Encoding: TKitFileEncoding): Boolean;
begin
  Result := True;
  if Copy(Head, 1, 3) = #$00EF#$00BB#$00BF then Encoding := feUtf8Bom
  else if Copy(Head, 1, 2) = #$00FF#$00FE then Encoding := feUtf16LE
  else if Copy(Head, 1, 2) = #$00FE#$00FF then Encoding := feUtf16BE
  else
  begin
    Encoding := feAnsi;
    Result := False;
  end;
end;

function DecodeText(const Bytes: string; out Encoding: TKitFileEncoding): string;
begin
  if KitBomEncoding(Bytes, Encoding) then
    case Encoding of
      feUtf8Bom: Result := SanitizeUtf8(Copy(Bytes, 4, MaxInt));
      feUtf16LE: Result := Utf16BytesToUtf8(Copy(Bytes, 3, MaxInt));
    else
      Result := Utf16BytesToUtf8(SwapBytes16(Copy(Bytes, 3, MaxInt)));
    end
  else if not HasHighBytes(Bytes) then
  begin
    { plain ASCII is ANSI too: such a file is written back in the system code page }
    Encoding := feAnsi;
    Result := Bytes;
  end
  else if IsValidUtf8(Bytes) then
  begin
    Encoding := feUtf8;
    Result := Bytes;
  end
  else
  begin
    Encoding := feAnsi;
    Result := WideToUtf8(CodePageToWide(Bytes, SystemCodePage));
  end;
end;

function EncodeText(const Utf8: string; Encoding: TKitFileEncoding): string;
var
  W: WideString;
  B: string;
  Raw: KitBytes;
begin
  case Encoding of
    feUtf8: Result := Utf8;
    feUtf8Bom: Result := #$00EF#$00BB#$00BF + Utf8;
    feUtf16LE, feUtf16BE:
      begin
        W := Utf8ToWide(Utf8);
        SetLength(Raw, Length(W) * 2);
        if W <> '' then Move(W[1], PAnsiChar(Raw)^, Length(Raw));
        B := KitWiden(Raw);
        if Encoding = feUtf16LE then Result := #$00FF#$00FE + B
        else Result := #$00FE#$00FF + SwapBytes16(B);
      end;
  else
    if HasHighBytes(Utf8) then Result := WideToCodePage(Utf8ToWide(Utf8), SystemCodePage)
    else Result := Utf8;
  end;
end;

function ReadTextFile(const FileName: string; out Encoding: TKitFileEncoding): string;
begin
  Result := DecodeText(ReadFileBytes(FileName), Encoding);
end;

function KitFileAge(const FileName: string): Integer;
{$IFDEF UNICODE}
var
  T: TDateTime;
{$ENDIF}
begin
  {$IFDEF UNICODE}
  if FileAge(FileName, T) then Result := DateTimeToFileDate(T) else Result := -1;
  {$ELSE}
  Result := FileAge(FileName);
  {$ENDIF}
end;

function KitFileStamp(const FileName: string): string;
var
  D: TWin32FileAttributeData;
begin
  if GetFileAttributesExW(PWideChar(CodePageToWide(FileName, CP_ACP)), GetFileExInfoStandard, @D) then
    Result := Format('%x.%x.%d.%d', [D.ftLastWriteTime.dwHighDateTime, D.ftLastWriteTime.dwLowDateTime,
      D.nFileSizeHigh, D.nFileSizeLow])
  else
    Result := '';
end;

function KitMiddleDot: string;
begin
  Result := Utf8ToIde(#$00C2#$00B7);
end;

function KitDot: string;
begin
  Result := '  ' + KitMiddleDot + '  ';
end;

{ ---------------------------------------------------------------- lines }

function NormalizeNewLines(const S, NewLine: string): string;
var
  I, L, Start: Integer;
  B: TKitStringBuilder;
begin
  { nothing to do: no CR, and LF is what is asked for or there is none }
  if (Pos(#13, S) = 0) and ((NewLine = #10) or (Pos(#10, S) = 0)) then
  begin
    Result := S;
    Exit;
  end;
  B := TKitStringBuilder.Create;
  try
    I := 1;
    L := Length(S);
    Start := 1;
    while I <= L do
    begin
      if S[I] in [#13, #10] then
      begin
        B.Append(@S[Start], I - Start);
        B.Append(NewLine);
        if (S[I] = #13) and (I < L) and (S[I + 1] = #10) then Inc(I);
        Start := I + 1;
      end;
      Inc(I);
    end;
    B.Append(@S[Start], L - Start + 1);
    Result := B.Text;
  finally
    B.Free;
  end;
end;

function KitStartsWith(const S, Prefix: string): Boolean;
begin
  Result := (Length(S) >= Length(Prefix)) and
    ((Prefix = '') or CompareMem(Pointer(S), Pointer(Prefix), Length(Prefix) * SizeOf(Char)));
end;

function TrimRightText(const S: string): string;
var
  N: Integer;
begin
  N := Length(S);
  while (N > 0) and (S[N] <= ' ') do Dec(N);
  Result := Copy(S, 1, N);
end;

function KitReadRegString(const Key, Name, Default: string): string;
var
  R: TRegistry;
begin
  Result := Default;
  R := TRegistry.Create(KEY_READ);
  try
    R.RootKey := HKEY_CURRENT_USER;
    if R.OpenKeyReadOnly(Key) then
    begin
      if R.ValueExists(Name) then Result := R.ReadString(Name);
      R.CloseKey;
    end;
  finally
    R.Free;
  end;
end;

procedure KitWriteRegString(const Key, Name, Value: string);
var
  R: TRegistry;
begin
  R := TRegistry.Create;
  try
    R.RootKey := HKEY_CURRENT_USER;
    if R.OpenKey(Key, True) then
    begin
      R.WriteString(Name, Value);
      R.CloseKey;
    end;
  finally
    R.Free;
  end;
end;

function KitAddrInfo(P: Pointer): string;
var
  MBI: TMemoryBasicInformation;
  Name: array[0..MAX_PATH] of Char;
begin
  Result := Format('%p', [P]);
  if (P = nil) or (VirtualQuery(P, MBI, SizeOf(MBI)) = 0) or (MBI.AllocationBase = nil) then Exit;
  Name[0] := #0;
  GetModuleFileName(HMODULE(MBI.AllocationBase), Name, MAX_PATH);
  Result := Result + Format(' (%s+$%x)', [ExtractFileName(Name), KitNativeUInt(P) - KitNativeUInt(MBI.AllocationBase)]);
end;

{$ENDIF}