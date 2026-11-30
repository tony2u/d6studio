program Utf8ModeTest;
{$APPTYPE CONSOLE}

{$IFDEF WITHMANIFEST}
{$R 'utf8.res'}
{$ENDIF}

{ Checks Utf8Mode: the helpers in both code-page modes, and - in UTF-8 mode -
  that the process really runs with the UTF-8 ANSI code page and that the -A
  import shims are installed and produce UTF-8.

  Build twice: with -DWITHMANIFEST (and utf8.res linked in) to get the UTF-8
  code page, and without it for the legacy mode. Run-Utf8Gate.ps1 does both and
  checks the results.

  Output is ASCII on purpose (the console code page is not what is under test);
  byte strings are printed as hex. }

uses
  Windows, SysUtils, Utf8Mode;

var
  Failures: Integer;

procedure Result(const Name: string; Passed: Boolean; const Detail: string);
begin
  if Passed then
    Writeln('RESULT|', Name, '|PASS|', Detail)
  else
  begin
    Writeln('RESULT|', Name, '|FAIL|', Detail);
    Inc(Failures);
  end;
end;

function HexOf(const S: string): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Length(S) do
    Result := Result + IntToHex(Ord(S[I]), 2);
end;

{ The locale's first day name, asked from the shimmed -A API. }
function DayNameA: string;
var
  Buf: array[0..255] of Char;
  N: Integer;
begin
  FillChar(Buf, SizeOf(Buf), 0);
  N := GetDateFormatA(LOCALE_USER_DEFAULT, 0, nil, 'dddd', @Buf, SizeOf(Buf));
  if N > 1 then
    Result := Copy(Buf, 1, N - 1)
  else
    Result := '';
end;

function DayNameW: WideString;
var
  Buf: array[0..255] of WideChar;
  N: Integer;
begin
  FillChar(Buf, SizeOf(Buf), 0);
  N := GetDateFormatW(LOCALE_USER_DEFAULT, 0, nil, 'dddd', @Buf, SizeOf(Buf));
  if N > 1 then
    Result := Copy(Buf, 1, N - 1)
  else
    Result := '';
end;

const
  // "aé中" + U+1F600 in UTF-8
  U8 = 'a'#$C3#$A9#$E4#$B8#$AD#$F0#$9F#$98#$80;

var
  Buf: array[0..255] of Char;
  S: string;
  W: WideString;
  N: Integer;
  Cmp: Integer;
  DayA: string;
  DayW: WideString;
  Utf8DayW: string;

begin
  Writeln('INFO|GetACP|', GetACP);
  Writeln('INFO|IsUtf8Mode|', IsUtf8Mode);
  Writeln('INFO|SystemLegacyCodePage|', SystemLegacyCodePage);
  Writeln('INFO|Utf8ShimsInstalled|', Utf8ShimsInstalled);

  { ---- helpers: same expectations in both modes ---- }

  Result('seq-len-1byte', Utf8SequenceLength('a') = 1, '');
  Result('seq-len-2byte', Utf8SequenceLength(#$C3) = 2, '');
  Result('seq-len-3byte', Utf8SequenceLength(#$E4) = 3, '');
  Result('seq-len-4byte', Utf8SequenceLength(#$F0) = 4, '');
  Result('seq-len-bad', Utf8SequenceLength(#$80) = 0, '');

  Result('valid-ascii', IsValidUtf8('abc'), '');
  Result('valid-utf8', IsValidUtf8(U8), HexOf(U8));
  Result('invalid-overlong', not IsValidUtf8(#$C0#$80), 'C080');
  Result('invalid-surrogate', not IsValidUtf8(#$ED#$A0#$80), 'EDA080');
  Result('invalid-range', not IsValidUtf8(#$F4#$90#$80#$80), 'F4908080');
  Result('invalid-truncated', not IsValidUtf8(#$E4#$B8), 'E4B8');

  Result('has-nonascii', HasNonAscii(U8, Length(U8)), '');
  Result('has-ascii', not HasNonAscii('abc', 3), '');

  { offsets: a=1, é=1 unit/2 bytes, 中=1 unit/3 bytes, U+1F600=2 units/4 bytes }
  Result('utf8-to-utf16-0', Utf8OffsetToUtf16(U8, 0) = 0, '');
  Result('utf8-to-utf16-1', Utf8OffsetToUtf16(U8, 1) = 1, '');
  Result('utf8-to-utf16-3', Utf8OffsetToUtf16(U8, 3) = 2, '');
  Result('utf8-to-utf16-6', Utf8OffsetToUtf16(U8, 6) = 3, '');
  Result('utf8-to-utf16-10', Utf8OffsetToUtf16(U8, 10) = 5, '');
  Result('utf16-to-utf8-5', Utf16OffsetToUtf8(U8, 5) = 10, '');
  Result('utf16-to-utf8-3', Utf16OffsetToUtf8(U8, 3) = 6, '');

  DayA := DayNameA;
  DayW := DayNameW;
  Writeln('INFO|DayNameA|', HexOf(DayA));
  Writeln('INFO|DayNameW|', Length(DayW));

  if IsUtf8Mode then
  begin
    Result('acp-is-utf8', GetACP = 65001, IntToStr(GetACP));
    Result('shims-installed', Utf8ShimsInstalled > 0, IntToStr(Utf8ShimsInstalled));

    { the shim converts the -W result to UTF-8: same text, byte for byte }
    Utf8DayW := WideToCodePage(DayW, CP_UTF8);
    Result('shim-getdateformat', DayA = Utf8DayW, HexOf(DayA) + ' vs ' + HexOf(Utf8DayW));
    if (DayW <> '') and (Length(DayA) > Length(DayW)) then
      Result('shim-emits-utf8', IsValidUtf8(DayA) or (DayA = DayW), HexOf(DayA))
    else
      Writeln('INFO|shim-emits-utf8|skipped (ascii day name)');

    { CompareStringA goes through the shim: case folding of non-ASCII }
    S := 'É';                    // UTF-8 C3 89
    Cmp := CompareStringA(LOCALE_USER_DEFAULT, NORM_IGNORECASE, PChar(S), -1,
      PChar(#$C3#$A9), -1);      // é
    Result('shim-comparestring', Cmp = CSTR_EQUAL, IntToStr(Cmp));

    { an ASCII string must not be touched }
    Result('ascii-untouched', CompareStringA(LOCALE_USER_DEFAULT, 0, 'abc', -1, 'abc', -1) = CSTR_EQUAL, '');

    { legacy round trip still available }
    S := LegacyToAnsi(U8);
    Result('legacy-to-ansi', S <> '', HexOf(S));
  end
  else
  begin
    Result('acp-is-legacy', GetACP <> 65001, IntToStr(GetACP));
    Result('shims-not-installed', Utf8ShimsInstalled = 0, IntToStr(Utf8ShimsInstalled));
    { legacy mode must not convert anything: the raw API result is returned }
    N := GetDateFormatA(LOCALE_USER_DEFAULT, 0, nil, 'dddd', @Buf, SizeOf(Buf));
    if N > 1 then
      Result('legacy-passthrough', Copy(Buf, 1, N - 1) = DayA, HexOf(DayA))
    else
      Writeln('INFO|legacy-passthrough|skipped (no date format)');
  end;

  if Failures = 0 then
    Writeln('SUMMARY|PASS')
  else
  begin
    Writeln('SUMMARY|FAIL|', Failures);
    Halt(1);
  end;
end.
