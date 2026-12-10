{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit AiText;

{ The AI harness's text helpers: UTF-8 and code pages, files with their encodings - ..\kit\KitText.inc, shared with the
  other experts -, and its own: the system code page, paths, lists, lines, Base64, DPAPI. }

interface

uses
  Windows, SysUtils, Classes;

{$DEFINE KIT_INTERFACE}
{$I ..\kit\KitText.inc}
{$UNDEF KIT_INTERFACE}

{ ---- code pages }
{ IDE string <-> the system code page (the compiler's) }
function IdeToSystem(const S: string): string;
function SystemToIde(const S: string): string;
{ at most MaxBytes of S, cut at a character boundary }
function TruncateUtf8(const S: string; MaxBytes: Integer): string;

{ ---- files and paths }
procedure WriteFileBytes(const FileName, Bytes: string);
{ the name after the last \ or / of a path (also of a UTF-8 path) }
function FileNamePart(const Path: string): string;
{ P names its drive and folder from the root ('C:\...', '\\server\share\...') }
function AiIsAbsolutePath(const P: string): Boolean;
{ P expanded against the folder Base: an absolute or drive-relative path ('C:x') as it is, a path from
  the root ('\x') on Base's drive, any other inside Base (without Base: the current folder) }
function AiPathAgainst(const Base, P: string): string;
{ the folder of the file FileName and every folder above it up to its drive or share (\\server\share), the
  outermost first, without a trailing backslash, added to Dirs; none for '' }
procedure AiFolderChain(const FileName: string; Dirs: TStrings);
{ the items of a ';' list in L (added): trimmed, the empty ones left out }
procedure AiSplitList(const S: string; L: TStrings);
{ the fields of S between the separators Sep in L (cleared first): every one as it is, an empty one too, the last
  one included }
procedure AiSplitFields(const S: string; Sep: Char; L: TStrings);

{ ---- lines (1-based lines and character positions) }
function HasCrLf(const S: string): Boolean;
function CountLines(const S: string): Integer;
{ the position of the first character of Line; Length(S) + 1 for the line after the last; 0
  when the text has fewer lines }
function LineStart(const S: string; Line: Integer): Integer;
{ the line of position P }
function LineOfPos(const S: string; P: Integer): Integer;
{ lines FirstLine .. FirstLine + MaxLines - 1 of S, each as '<number><Tab><text>' (cat -n) }
function NumberedLines(const S: string; FirstLine, MaxLines: Integer; out Shown, Total: Integer): string;
{ the position of Sub in S from Offset on (1-based), 0 when not found }
function PosFrom(const Sub, S: string; Offset: Integer): Integer;
function CountOccurrences(const S, Sub: string): Integer;

{ ---- Base64 and secrets }
function Base64Encode(const S: string): string;
function Base64Decode(const S: string): string;
{ Plain encrypted for the current Windows user (DPAPI), as Base64 }
function ProtectSecret(const Plain: string): string;
{ the secret of ProtectSecret; '' when it cannot be decrypted (another user or machine) }
function UnprotectSecret(const Stored: string): string;

{ ---- settings }
{ the locale's decimal separator (Delphi 6's DecimalSeparator, RAD Studio's FormatSettings') }
function AiDecimalSeparator: Char;

implementation

uses
  Registry;

{$I ..\kit\KitText.inc}

const
  CRYPTPROTECT_UI_FORBIDDEN = 1;

type
  TDataBlob = record
    cbData: DWORD;
    pbData: Pointer;
  end;
  PDataBlob = ^TDataBlob;

function CryptProtectData(pDataIn: PDataBlob; szDataDescr: PWideChar; pOptionalEntropy: PDataBlob;
  pvReserved: Pointer; pPromptStruct: Pointer; dwFlags: DWORD; pDataOut: PDataBlob): BOOL; stdcall;
  external 'crypt32.dll' name 'CryptProtectData';
function CryptUnprotectData(pDataIn: PDataBlob; ppszDataDescr: Pointer; pOptionalEntropy: PDataBlob;
  pvReserved: Pointer; pPromptStruct: Pointer; dwFlags: DWORD; pDataOut: PDataBlob): BOOL; stdcall;
  external 'crypt32.dll' name 'CryptUnprotectData';

{ ---------------------------------------------------------------- code pages }

{ the IDE's strings are in the system code page unless the process runs in UTF-8; RAD Studio's are UTF-16 }
function IdeIsSystem: Boolean;
begin
  {$IFDEF UNICODE}
  Result := False;
  {$ELSE}
  Result := not ProcessIsUtf8;
  {$ENDIF}
end;

function IdeToSystem(const S: string): string;
begin
  if IdeIsSystem or not HasHighBytes(S) then Result := S
  else Result := WideToCodePage(CodePageToWide(S, CP_ACP), SystemCodePage);
end;

function SystemToIde(const S: string): string;
begin
  if IdeIsSystem or not HasHighBytes(S) then Result := S
  else Result := WideToCodePage(CodePageToWide(S, SystemCodePage), CP_ACP);
end;

function TruncateUtf8(const S: string; MaxBytes: Integer): string;
var
  N: Integer;
begin
  if Length(S) <= MaxBytes then
  begin
    Result := S;
    Exit;
  end;
  N := MaxBytes;
  { back to the lead byte of a sequence }
  while (N > 0) and ((Byte(S[N + 1]) and $C0) = $80) do Dec(N);
  Result := Copy(S, 1, N);
end;

{ ---------------------------------------------------------------- files and paths }

procedure WriteFileBytes(const FileName, Bytes: string);
begin
  WriteFileW(CodePageToWide(FileName, CP_ACP), Bytes);
end;

function AiIsAbsolutePath(const P: string): Boolean;
begin
  Result := ((Length(P) >= 3) and (P[2] = ':') and (P[3] in ['\', '/'])) or
    ((Length(P) >= 2) and (P[1] in ['\', '/']) and (P[2] in ['\', '/']));
end;

function AiPathAgainst(const Base, P: string): string;
begin
  if (Base = '') or AiIsAbsolutePath(P) or ((Length(P) >= 2) and (P[2] = ':')) then Result := ExpandFileName(P)
  else if (P <> '') and (P[1] in ['\', '/']) then Result := ExpandFileName(ExtractFileDrive(Base) + P)
  else Result := ExpandFileName(IncludeTrailingPathDelimiter(Base) + P);
end;

procedure AiFolderChain(const FileName: string; Dirs: TStrings);
var
  Dir, Parent: string;
  At: Integer;
begin
  if FileName = '' then Exit;
  At := Dirs.Count;
  Dir := ExcludeTrailingPathDelimiter(ExtractFilePath(ExpandFileName(FileName)));
  while Dir <> '' do
  begin
    Dirs.Insert(At, Dir);
    if SameText(Dir, ExcludeTrailingPathDelimiter(ExtractFileDrive(Dir))) then Break;
    Parent := ExcludeTrailingPathDelimiter(ExtractFilePath(Dir));
    if SameText(Parent, Dir) then Break;
    Dir := Parent;
  end;
end;

procedure AiSplitList(const S: string; L: TStrings);
var
  P, Q: Integer;
  Item: string;
begin
  P := 1;
  while P <= Length(S) do
  begin
    Q := P;
    while (Q <= Length(S)) and (S[Q] <> ';') do Inc(Q);
    Item := Trim(Copy(S, P, Q - P));
    if Item <> '' then L.Add(Item);
    P := Q + 1;
  end;
end;

procedure AiSplitFields(const S: string; Sep: Char; L: TStrings);
var
  P, Q: Integer;
begin
  L.Clear;
  P := 1;
  repeat
    Q := P;
    while (Q <= Length(S)) and (S[Q] <> Sep) do Inc(Q);
    L.Add(Copy(S, P, Q - P));
    P := Q + 1;
  until Q > Length(S);
end;

function FileNamePart(const Path: string): string;
var
  I: Integer;
begin
  for I := Length(Path) downto 1 do
    if Path[I] in ['\', '/'] then
    begin
      Result := Copy(Path, I + 1, MaxInt);
      Exit;
    end;
  Result := Path;
end;

{ ---------------------------------------------------------------- lines }

function HasCrLf(const S: string): Boolean;
begin
  Result := Pos(#13#10, S) > 0;
end;

function CountLines(const S: string): Integer;
var
  I: Integer;
begin
  if S = '' then
  begin
    Result := 0;
    Exit;
  end;
  Result := 1;
  for I := 1 to Length(S) do
    if S[I] = #10 then Inc(Result);
  { a final line break ends the last line: no empty line after it }
  if S[Length(S)] = #10 then Dec(Result);
end;

function LineStart(const S: string; Line: Integer): Integer;
var
  I, L: Integer;
begin
  Result := 0;
  if Line < 1 then Exit;
  if Line = 1 then
  begin
    Result := 1;
    Exit;
  end;
  L := 1;
  for I := 1 to Length(S) do
    if S[I] = #10 then
    begin
      Inc(L);
      if L = Line then
      begin
        Result := I + 1;
        Exit;
      end;
    end;
end;

function LineOfPos(const S: string; P: Integer): Integer;
var
  I: Integer;
begin
  Result := 1;
  if P > Length(S) + 1 then P := Length(S) + 1;
  for I := 1 to P - 1 do
    if S[I] = #10 then Inc(Result);
end;

function NumberedLines(const S: string; FirstLine, MaxLines: Integer; out Shown, Total: Integer): string;
var
  B: TKitStringBuilder;
  I, L, Line, Start, Len: Integer;
begin
  Total := CountLines(S);
  Shown := 0;
  if FirstLine < 1 then FirstLine := 1;
  B := TKitStringBuilder.Create;
  try
    Line := 1;
    Start := 1;
    L := Length(S);
    I := 1;
    while (I <= L + 1) and (Line < FirstLine + MaxLines) do
    begin
      if (I > L) or (S[I] = #10) then
      begin
        if (I > L) and (Start > L) then Break;    // no text after the last line break
        if Line >= FirstLine then
        begin
          Len := I - Start;
          if (Len > 0) and (S[Start + Len - 1] = #13) then Dec(Len);
          B.Append(Format('%6d'#9, [Line]));
          B.Append(@S[Start], Len);
          B.AppendChar(#10);
          Inc(Shown);
        end;
        Inc(Line);
        Start := I + 1;
      end;
      Inc(I);
    end;
    Result := B.Text;
  finally
    B.Free;
  end;
end;

function PosFrom(const Sub, S: string; Offset: Integer): Integer;
var
  I, N, Last: Integer;
  First: Char;
begin
  Result := 0;
  N := Length(Sub);
  if (N = 0) or (Offset < 1) then Exit;
  Last := Length(S) - N + 1;
  First := Sub[1];
  for I := Offset to Last do
    if (S[I] = First) and ((N = 1) or CompareMem(@S[I + 1], @Sub[2], (N - 1) * SizeOf(Char))) then
    begin
      Result := I;
      Exit;
    end;
end;

function CountOccurrences(const S, Sub: string): Integer;
var
  P: Integer;
begin
  Result := 0;
  if Sub = '' then Exit;
  P := PosFrom(Sub, S, 1);
  while P > 0 do
  begin
    Inc(Result);
    P := PosFrom(Sub, S, P + Length(Sub));
  end;
end;

{ ---------------------------------------------------------------- Base64 }

const
  B64: string = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';

function Base64Encode(const S: string): string;
var
  I, N, V, O: Integer;
begin
  N := Length(S);
  SetLength(Result, ((N + 2) div 3) * 4);
  I := 1;
  O := 1;
  while I <= N do
  begin
    V := Ord(S[I]) shl 16;
    if I + 1 <= N then V := V or (Ord(S[I + 1]) shl 8);
    if I + 2 <= N then V := V or Ord(S[I + 2]);
    Result[O] := B64[(V shr 18) and 63 + 1];
    Result[O + 1] := B64[(V shr 12) and 63 + 1];
    if I + 1 <= N then Result[O + 2] := B64[(V shr 6) and 63 + 1] else Result[O + 2] := '=';
    if I + 2 <= N then Result[O + 3] := B64[V and 63 + 1] else Result[O + 3] := '=';
    Inc(I, 3);
    Inc(O, 4);
  end;
end;

function Base64Decode(const S: string): string;
var
  I, V, Bits, D, O: Integer;
  C: Char;
begin
  SetLength(Result, (Length(S) * 3) div 4 + 3);
  O := 0;
  V := 0;
  Bits := 0;
  for I := 1 to Length(S) do
  begin
    C := S[I];
    case C of
      'A'..'Z': D := Ord(C) - Ord('A');
      'a'..'z': D := Ord(C) - Ord('a') + 26;
      '0'..'9': D := Ord(C) - Ord('0') + 52;
      '+', '-': D := 62;
      '/', '_': D := 63;
    else
      D := -1;       // padding, line breaks
    end;
    if D < 0 then Continue;
    V := ((V shl 6) or D) and $FFFFFF;
    Inc(Bits, 6);
    if Bits >= 8 then
    begin
      Dec(Bits, 8);
      Inc(O);
      Result[O] := Chr((V shr Bits) and $FF);
    end;
  end;
  SetLength(Result, O);
end;

{ ---------------------------------------------------------------- secrets }

{ Plain and the secret are strings of bytes }
function ProtectSecret(const Plain: string): string;
var
  InBlob, OutBlob: TDataBlob;
  Data: string;
  B: KitBytes;
begin
  Result := '';
  if Plain = '' then Exit;
  B := KitNarrow(Plain);
  InBlob.cbData := Length(B);
  InBlob.pbData := PAnsiChar(B);
  OutBlob.cbData := 0;
  OutBlob.pbData := nil;
  if not CryptProtectData(@InBlob, nil, nil, nil, nil, CRYPTPROTECT_UI_FORBIDDEN, @OutBlob) then
    RaiseLastOSError;
  try
    Data := KitWidenBuf(OutBlob.pbData, OutBlob.cbData);
  finally
    LocalFree(HLOCAL(OutBlob.pbData));
  end;
  Result := Base64Encode(Data);
end;

function UnprotectSecret(const Stored: string): string;
var
  InBlob, OutBlob: TDataBlob;
  B: KitBytes;
begin
  Result := '';
  B := KitNarrow(Base64Decode(Stored));
  if B = '' then Exit;
  InBlob.cbData := Length(B);
  InBlob.pbData := PAnsiChar(B);
  OutBlob.cbData := 0;
  OutBlob.pbData := nil;
  if not CryptUnprotectData(@InBlob, nil, nil, nil, nil, CRYPTPROTECT_UI_FORBIDDEN, @OutBlob) then Exit;
  try
    Result := KitWidenBuf(OutBlob.pbData, OutBlob.cbData);
  finally
    LocalFree(HLOCAL(OutBlob.pbData));
  end;
end;

{ ---------------------------------------------------------------- settings }

function AiDecimalSeparator: Char;
begin
  {$IFDEF UNICODE}
  Result := FormatSettings.DecimalSeparator;
  {$ELSE}
  Result := DecimalSeparator;
  {$ENDIF}
end;

end.
