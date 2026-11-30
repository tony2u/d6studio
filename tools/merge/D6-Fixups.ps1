# D6-Fixups.ps1
#
# Applies the adaptations that belong to Delphi 6 and cannot come out of the
# three-way merge with d7studio (tools\merge\Merge-D7ToD6.ps1):
#
#   1. Rtl\Win\Windows.pas   - the constants and integer types that D7 has and
#                              D6 does not: CSTR_*, SM_*FOCUSBORDER, INT_PTR ..
#                              ULONGLONG, WS_EX_COMPOSITED. D6 has no unsigned
#                              64-bit type, so ULONGLONG is Int64 (same size and
#                              layout; only the sign of arithmetic differs and
#                              nothing in the RTL/VCL does arithmetic on it).
#   2. Rtl\Win\WindowsEx.pas - UInt64 -> Int64, for the same reason; the fields
#                              are only ever assigned to or passed out.
#   3. Rtl\Sys\getmem.inc    - Delphi 6 takes FastMM4's Delphi 7+ path, because
#                              this fork's System.pas carries the D7 memory
#                              manager interface and TRuntimeError (PLAN 11.9).
#   4. Rtl\Common\StrUtils.pas - PosEx, which D7 has and D6 does not (the IDE
#                              uses it 16 times, and so do projects written for
#                              D7). Appended, with an implementation of its own.
#   5. Rtl\Win\Messages.pas  - WM_THEMECHANGED, which D7 has and D6 does not
#                              (the IDE watches it to repaint themed views).
#                              Appended only, like every declaration added here.
#   6. Rtl\Win\Windows.pas, Rtl\Win\CommCtrl.pas - ICON_SMALL2, CS_DROPSHADOW
#                              and TBSTYLE_EX_DOUBLEBUFFER, which D7 has and D6
#                              does not (the IDE asks for the small icon of a
#                              form, gives a hint window its shadow and paints
#                              toolbars double-buffered).
#
# Every edit is skipped when its marker is already present, so the script is
# idempotent and can run after each merge. The text it writes uses the line
# endings already in the file. -Check only reports.
#
# Example:
#   .\D6-Fixups.ps1
#   .\D6-Fixups.ps1 -Check

param(
  [string]$SourceRoot,
  [switch]$Check
)

$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
if (-not $SourceRoot) { $SourceRoot = Join-Path $repoRoot 'work\src\Source' }
if (-not (Test-Path -LiteralPath $SourceRoot)) { throw "Missing source tree: $SourceRoot" }

# Latin-1 round-trips every byte, so an edit elsewhere in the file cannot
# change its encoding (the units are a mix of Latin-1 and UTF-8 text).
$latin1 = [Text.Encoding]::GetEncoding(28591)

function Read-Source([string]$path) {
  return $latin1.GetString([IO.File]::ReadAllBytes($path))
}

function Write-Source([string]$path, [string]$text) {
  if ($Check) { return }
  [IO.File]::WriteAllBytes($path, $latin1.GetBytes($text))
}

function Get-Newline([string]$text) {
  if ($text.Contains("`r`n")) { return "`r`n" }
  return "`n"
}

$changes = New-Object System.Collections.Generic.List[string]

function Report([string]$what, [bool]$needed) {
  if ($needed) {
    $changes.Add($what)
    Write-Output ("{0,-12} {1}" -f $(if ($Check) { 'needed' } else { 'applied' }), $what)
  }
  else {
    Write-Output ("{0,-12} {1}" -f 'ok', $what)
  }
}

# ---------------------------------------------------------------------------
# 1. Windows.pas

$windowsPas = Join-Path $SourceRoot 'Rtl\Win\Windows.pas'
if (-not (Test-Path -LiteralPath $windowsPas)) { throw "Missing: $windowsPas" }
$text = Read-Source $windowsPas
$marker = 'Modernization additions: the pointer-sized integers of BaseTsd.h'
if ($text.Contains($marker)) {
  Report 'Windows.pas: additions already present' $false
}
else {
  $nl = Get-Newline $text
  $lines = @(
    '{ ---------------------------------------------------------------------------'
    '  Modernization additions: the pointer-sized integers of BaseTsd.h and'
    '  ULONGLONG of WinNT.h, as the Windows SDK names them, plus the CompareString'
    '  result codes of winnls.h.'
    '  Appended only: no existing declaration above has been changed.'
    '  --------------------------------------------------------------------------- }'
    ''
    'const'
    '  {$EXTERNALSYM CSTR_LESS_THAN}'
    '  CSTR_LESS_THAN            = 1;             { string 1 less than string 2 }'
    '  {$EXTERNALSYM CSTR_EQUAL}'
    '  CSTR_EQUAL                = 2;             { string 1 equal to string 2 }'
    '  {$EXTERNALSYM CSTR_GREATER_THAN}'
    '  CSTR_GREATER_THAN         = 3;             { string 1 greater than string 2 }'
    '  {$EXTERNALSYM SM_CXFOCUSBORDER}'
    '  SM_CXFOCUSBORDER          = 83;            { width of a focus rectangle border }'
    '  {$EXTERNALSYM SM_CYFOCUSBORDER}'
    '  SM_CYFOCUSBORDER          = 84;            { height of a focus rectangle border }'
    ''
    'type'
    '  INT_PTR = Integer;'
    '  {$EXTERNALSYM INT_PTR}'
    '  LONG_PTR = Integer;'
    '  {$EXTERNALSYM LONG_PTR}'
    '  UINT_PTR = Cardinal;'
    '  {$EXTERNALSYM UINT_PTR}'
    '  ULONG_PTR = Cardinal;'
    '  {$EXTERNALSYM ULONG_PTR}'
    '  DWORD_PTR = ULONG_PTR;'
    '  {$EXTERNALSYM DWORD_PTR}'
    '  { D6 has no unsigned 64-bit type: Int64 has the same size and layout, and'
    '    only the sign of arithmetic differs - nothing in the RTL/VCL relies on it. }'
    '  ULONGLONG = Int64;'
    '  {$EXTERNALSYM ULONGLONG}'
  )
  # one blank line between the block and the interface's closing 'implementation'
  $block = ($lines -join $nl) + $nl + $nl
  $m = [regex]::Match($text, "(?m)^implementation\s*$")
  if (-not $m.Success) { throw "Windows.pas: cannot find the 'implementation' line" }
  $text = $text.Substring(0, $m.Index) + $block + $text.Substring($m.Index)
  Write-Source $windowsPas $text
  Report 'Windows.pas: appended CSTR_*/SM_*FOCUSBORDER/INT_PTR..ULONGLONG' $true
}

# ---------------------------------------------------------------------------
# 1b. Windows.pas: WS_EX_COMPOSITED
#
# The merge keeps D6's window-style constants (they are unchanged between the
# D7 base and d7studio's D7), so the one constant the modernization needs is
# added here. Kept apart from the block above so that a tree fixed before this
# step existed still gets it.

$text = Read-Source $windowsPas
if ([regex]::Matches($text, '\bWS_EX_COMPOSITED\b').Count -gt 0) {
  Report 'Windows.pas: WS_EX_COMPOSITED' $false
}
else {
  $nl = Get-Newline $text
  $lines = @(
    '{ Modernization addition: WS_EX_COMPOSITED of WinUser.h - D6''s Windows.pas'
    '  predates it. Appended only: no existing declaration above has been changed. }'
    'const'
    '  {$EXTERNALSYM WS_EX_COMPOSITED}'
    '  WS_EX_COMPOSITED          = $02000000;      { Paint children bottom-up }'
  )
  $block = ($lines -join $nl) + $nl + $nl
  $m = [regex]::Match($text, "(?m)^implementation\s*$")
  if (-not $m.Success) { throw "Windows.pas: cannot find the 'implementation' line" }
  $text = $text.Substring(0, $m.Index) + $block + $text.Substring($m.Index)
  Write-Source $windowsPas $text
  Report 'Windows.pas: appended WS_EX_COMPOSITED' $true
}

# ---------------------------------------------------------------------------
# 2. WindowsEx.pas

$windowsEx = Join-Path $SourceRoot 'Rtl\Win\WindowsEx.pas'
if (-not (Test-Path -LiteralPath $windowsEx)) { throw "Missing: $windowsEx" }
$text = Read-Source $windowsEx
$count = ([regex]::Matches($text, '\bUInt64\b')).Count
if ($count -gt 0) {
  $text = $text -replace '\bUInt64\b', 'Int64'
  Write-Source $windowsEx $text
}
Report "WindowsEx.pas: UInt64 -> Int64 ($count occurrence(s))" ($count -gt 0)

# ---------------------------------------------------------------------------
# 3. getmem.inc

$getmem = Join-Path $SourceRoot 'Rtl\Sys\getmem.inc'
if (-not (Test-Path -LiteralPath $getmem)) { throw "Missing: $getmem" }
$text = Read-Source $getmem
$marker = "Delphi 6 (this fork's RTL takes the D7+ path)"
if ($text.Contains($marker)) {
  Report 'getmem.inc: Delphi 6 already takes the D7+ path' $false
}
else {
  $nl = Get-Newline $text
  $anchorPattern = '(?m)^[ \t]*\{\$ifndef Delphi6\}[ \t]*\r?\n[ \t]*\{\$define BCB6OrDelphi7AndUp\}[ \t]*\r?\n'
  $anchor = [regex]::Match($text, $anchorPattern)
  if (-not $anchor.Success) { throw 'getmem.inc: version-define anchor not found' }
  $lines = @(
    "    { Delphi 6 (this fork's RTL takes the D7+ path): System.pas carries the"
    '      Delphi 7 memory manager interface (TMemoryManagerState,'
    '      GetMemoryManagerState) and TRuntimeError, so System.Error(reOutOfMemory)'
    '      and friends below compile; without this getmem.inc would redefine'
    '      reOutOfMemory/reInvalidPtr and clash with TRuntimeError''s members. }'
    '    {$ifdef Delphi6}'
    '      {$define BCB6OrDelphi7AndUp}'
    '    {$endif}'
  )
  $block = ($lines -join $nl) + $nl
  $text = $text.Substring(0, $anchor.Index) + $block + $text.Substring($anchor.Index)
  Write-Source $getmem $text
  Report 'getmem.inc: Delphi 6 defined BCB6OrDelphi7AndUp' $true
}

# ---------------------------------------------------------------------------
# 4. StrUtils.pas: PosEx

$strUtils = Join-Path $SourceRoot 'Rtl\Common\StrUtils.pas'
if (-not (Test-Path -LiteralPath $strUtils)) { throw "Missing: $strUtils" }
$text = Read-Source $strUtils
if ($text.Contains('function PosEx(const SubStr, S: string; Offset: Cardinal = 1): Integer;')) {
  Report 'StrUtils.pas: PosEx' $false
}
else {
  $nl = Get-Newline $text
  $decl = @(
    '{ Modernization addition: PosEx, which D7 has and D6 does not. Appended only:'
    '  no existing declaration of this unit has been changed. }'
    'function PosEx(const SubStr, S: string; Offset: Cardinal = 1): Integer;'
  ) -join $nl
  $block = $decl + $nl + $nl
  $m = [regex]::Match($text, "(?m)^implementation\s*$")
  if (-not $m.Success) { throw "StrUtils.pas: cannot find the 'implementation' line" }
  $text = $text.Substring(0, $m.Index) + $block + $text.Substring($m.Index)

  # the body, before the unit's final 'end.'
  $impl = @(
    'function PosEx(const SubStr, S: string; Offset: Cardinal): Integer;'
    'var'
    '  I, J, Last: Integer;'
    'begin'
    '  Result := 0;'
    '  if Offset = 0 then Exit;'
    '  if Offset = 1 then'
    '  begin'
    '    Result := Pos(SubStr, S);'
    '    Exit;'
    '  end;'
    '  if SubStr = '''' then Exit;'
    '  Last := Length(S) - Length(SubStr) + 1;'
    '  I := Integer(Offset);'
    '  while I <= Last do'
    '  begin'
    '    J := 1;'
    '    while (J <= Length(SubStr)) and (S[I + J - 1] = SubStr[J]) do'
    '      Inc(J);'
    '    if J > Length(SubStr) then'
    '    begin'
    '      Result := I;'
    '      Exit;'
    '    end;'
    '    Inc(I);'
    '  end;'
    'end;'
  ) -join $nl
  $endMatch = [regex]::Match($text, '(?m)^end\.\s*$')
  if (-not $endMatch.Success) { throw "StrUtils.pas: cannot find the final 'end.'" }
  $text = $text.Substring(0, $endMatch.Index) + $impl + $nl + $nl + $text.Substring($endMatch.Index)
  Write-Source $strUtils $text
  Report 'StrUtils.pas: appended PosEx' $true
}

# ---------------------------------------------------------------------------
# 5. Messages.pas: WM_THEMECHANGED

$messages = Join-Path $SourceRoot 'Rtl\Win\Messages.pas'
if (-not (Test-Path -LiteralPath $messages)) { throw "Missing: $messages" }
$text = Read-Source $messages
if ([regex]::IsMatch($text, '\bWM_THEMECHANGED\b')) {
  Report 'Messages.pas: WM_THEMECHANGED' $false
}
else {
  $nl = Get-Newline $text
  $lines = @(
    '{ Modernization addition: WM_THEMECHANGED of WinUser.h - D6''s Messages.pas'
    '  predates it. Appended only: no existing declaration above has been changed. }'
    'const'
    '  {$EXTERNALSYM WM_THEMECHANGED}'
    '  WM_THEMECHANGED     = $031A;'
  )
  $block = ($lines -join $nl) + $nl + $nl
  $m = [regex]::Match($text, "(?m)^implementation\s*$")
  if (-not $m.Success) { throw "Messages.pas: cannot find the 'implementation' line" }
  $text = $text.Substring(0, $m.Index) + $block + $text.Substring($m.Index)
  Write-Source $messages $text
  Report 'Messages.pas: appended WM_THEMECHANGED' $true
}

# ---------------------------------------------------------------------------
# 6. Windows.pas / CommCtrl.pas: the Win32 constants D7 has and D6 does not

$text = Read-Source $windowsPas
if ([regex]::IsMatch($text, '\bICON_SMALL2\b')) {
  Report 'Windows.pas: ICON_SMALL2/CS_DROPSHADOW' $false
}
else {
  $nl = Get-Newline $text
  $lines = @(
    '{ Modernization additions: ICON_SMALL2 of winuser.h (WM_GETICON''s second'
    '  small icon) and CS_DROPSHADOW of winuser.h - D6''s Windows.pas predates'
    '  them. Appended only: no existing declaration above has been changed. }'
    'const'
    '  {$EXTERNALSYM ICON_SMALL2}'
    '  ICON_SMALL2               = 2;'
    '  {$EXTERNALSYM CS_DROPSHADOW}'
    '  CS_DROPSHADOW             = $00020000;     { Drop shadow effect on a window }'
  )
  $block = ($lines -join $nl) + $nl + $nl
  $m = [regex]::Match($text, "(?m)^implementation\s*$")
  if (-not $m.Success) { throw "Windows.pas: cannot find the 'implementation' line" }
  $text = $text.Substring(0, $m.Index) + $block + $text.Substring($m.Index)
  Write-Source $windowsPas $text
  Report 'Windows.pas: appended ICON_SMALL2 and CS_DROPSHADOW' $true
}

# 6b. Windows.pas: CF_DIBV5 (kept apart, so a tree fixed before it existed gets it)

$text = Read-Source $windowsPas
if ([regex]::IsMatch($text, '\bCF_DIBV5\b')) {
  Report 'Windows.pas: CF_DIBV5' $false
}
else {
  $nl = Get-Newline $text
  $lines = @(
    '{ Modernization addition: CF_DIBV5 of winuser.h - D6''s Windows.pas stops at'
    '  CF_DIB. Appended only: no existing declaration above has been changed. }'
    'const'
    '  {$EXTERNALSYM CF_DIBV5}'
    '  CF_DIBV5                  = 17;            { BITMAPV5HEADER clipboard format }'
  )
  $block = ($lines -join $nl) + $nl + $nl
  $m = [regex]::Match($text, "(?m)^implementation\s*$")
  if (-not $m.Success) { throw "Windows.pas: cannot find the 'implementation' line" }
  $text = $text.Substring(0, $m.Index) + $block + $text.Substring($m.Index)
  Write-Source $windowsPas $text
  Report 'Windows.pas: appended CF_DIBV5' $true
}

$commCtrl = Join-Path $SourceRoot 'Rtl\Win\CommCtrl.pas'
if (-not (Test-Path -LiteralPath $commCtrl)) { throw "Missing: $commCtrl" }
$text = Read-Source $commCtrl
if ([regex]::IsMatch($text, '\bTBSTYLE_EX_DOUBLEBUFFER\b')) {
  Report 'CommCtrl.pas: TBSTYLE_EX_DOUBLEBUFFER' $false
}
else {
  $nl = Get-Newline $text
  $lines = @(
    '{ Modernization addition: TBSTYLE_EX_DOUBLEBUFFER of CommCtrl.h - D6''s'
    '  CommCtrl.pas predates it. Appended only: no existing declaration above'
    '  has been changed. }'
    'const'
    '  {$EXTERNALSYM TBSTYLE_EX_DOUBLEBUFFER}'
    '  TBSTYLE_EX_DOUBLEBUFFER   = $00000080;     { Double buffer the toolbar }'
  )
  $block = ($lines -join $nl) + $nl + $nl
  $m = [regex]::Match($text, "(?m)^implementation\s*$")
  if (-not $m.Success) { throw "CommCtrl.pas: cannot find the 'implementation' line" }
  $text = $text.Substring(0, $m.Index) + $block + $text.Substring($m.Index)
  Write-Source $commCtrl $text
  Report 'CommCtrl.pas: appended TBSTYLE_EX_DOUBLEBUFFER' $true
}

Write-Output ''
if ($changes.Count -eq 0) {  Write-Output 'D6 fixups: nothing to do'
  exit 0
}
if ($Check) {
  Write-Output ("D6 fixups: {0} edit(s) needed - run D6-Fixups.ps1" -f $changes.Count)
  exit 1
}
Write-Output ("D6 fixups: {0} edit(s) applied" -f $changes.Count)
