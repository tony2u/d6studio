# VCL-Fixups.ps1
#
# Repairs the VCL merge output for the things that are neither a conflict hunk
# (Resolve-Conflict.ps1) nor a D7-only RTL declaration (D6-Fixups.ps1).
#
# A three-way merge with the D7 original as the base carries d7studio's edits
# over to D6, but anything D7 has and D6 does not that the merge sees as
# unchanged "ours" stays deleted. Where the D7 code that now sits next to it
# needs such a declaration, it is added here:
#
#   1. Vcl\ComCtrls.pas - ComCtlVersionIE6. The merge kept D6's constant block
#      (IE3..IE5) together with the D7 code that compares against IE6
#      (ViewsComCtl6); Themes.pas reads the constant through ComCtrls too.
#   2. Vcl\ComCtrls.pas - UxTheme in the implementation uses. SetWindowTheme,
#      used by SetExplorerViewTheme, comes from UxTheme.pas in D7.
#   3. Vcl\StdCtrls.pas - the Transparent support of TCustomStaticText (and
#      TStaticText): D7 has it, D6 does not, so the merge kept D6's class
#      declaration while taking the D7 bodies (CNCtlColorStatic, SetTransparent,
#      GetTransparent). The methods are non-virtual and the property sits on
#      ControlStyle, so the class layout and VMT do not change.
#   4. Vcl\Forms.pas - the implementation var SetLayeredWindowAttributes: D7
#      declares it in the interface (next to TSetLayeredWindowAttributes), and
#      the merge brought that declaration in, so D6's implementation var is a
#      redeclaration.
#   5. Vcl\ImgList.pas - the Index parameter of TCustomImageList.CopyImages:
#      D7 added one (default -1) and the merge took the D7 body but not the D6
#      signature. D6 keeps its signature - changing a method's parameters would
#      break the dcl/third-party descendants compiled against D6 - so the body
#      copies every image, as D6 always did.
#   6. Vcl\Controls.pas - the theme basics of D7 that d7studio did not change
#      and the merge therefore could not bring: the two control styles
#      csNeedsBorderPaint and csParentBackground, TWinControl.ParentBackground,
#      the parent-drawn background in WMEraseBkgnd, the invalidation of
#      csParentBackground children and the themed border in WMNCPaint. These
#      are stock D7 code, ported verbatim. TControlStyle grows from 17 to 19
#      members, i.e. it is still three bytes, so TControl's size does not
#      change; ParentBackground is a ControlStyle bit, not a field.
#
# Every edit is skipped when its marker is already present, so the script is
# idempotent and can run after each merge. The text it writes uses the line
# endings already in the file. -Check only reports.
#
# Example:
#   .\VCL-Fixups.ps1
#   .\VCL-Fixups.ps1 -Check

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

# Replaces exactly one match; a moved or duplicated anchor is an error, not a
# silent partial edit.
function Replace-Once([string]$text, [string]$pattern, [string]$replacement, [string]$where) {
  $n = ([regex]::Matches($text, $pattern)).Count
  if ($n -ne 1) { throw ("{0}: anchor matched {1} time(s): {2}" -f $where, $n, $pattern) }
  return [regex]::Replace($text, $pattern, $replacement)
}

# The same for a literal anchor: the ported D7 code is full of regex
# metacharacters, so it is matched and inserted as plain text.
function Replace-Literal([string]$text, [string]$old, [string]$new, [string]$where) {
  $i = $text.IndexOf($old, [StringComparison]::Ordinal)
  if ($i -lt 0) { throw ("{0}: anchor not found: {1}" -f $where, ($old -split "`r?`n")[0]) }
  if ($text.IndexOf($old, $i + $old.Length, [StringComparison]::Ordinal) -ge 0) {
    throw ("{0}: anchor found more than once: {1}" -f $where, ($old -split "`r?`n")[0])
  }
  return $text.Substring(0, $i) + $new + $text.Substring($i + $old.Length)
}

# ---------------------------------------------------------------------------
# 1. ComCtrls.pas: ComCtlVersionIE6

$comCtrls = Join-Path $SourceRoot 'Vcl\ComCtrls.pas'
if (-not (Test-Path -LiteralPath $comCtrls)) { throw "Missing: $comCtrls" }
$text = Read-Source $comCtrls
if ([regex]::IsMatch($text, 'ComCtlVersionIE6\s*=\s*\$00060000')) {
  Report 'ComCtrls.pas: ComCtlVersionIE6' $false
}
else {
  $nl = Get-Newline $text
  $anchor = [regex]::Match($text, 'ComCtlVersionIE5\s*=\s*\$00050050;[^\r\n]*')
  if (-not $anchor.Success) { throw 'ComCtrls.pas: ComCtlVersionIE5 not found' }
  $insert = $nl + '  ComCtlVersionIE6 = $00060000;'
  $text = $text.Substring(0, $anchor.Index + $anchor.Length) + $insert +
    $text.Substring($anchor.Index + $anchor.Length)
  Write-Source $comCtrls $text
  Report 'ComCtrls.pas: added ComCtlVersionIE6' $true
}

# ---------------------------------------------------------------------------
# 2. ComCtrls.pas: UxTheme in the implementation uses

$text = Read-Source $comCtrls
if ([regex]::IsMatch($text, '(?m)^uses[\s\S]{0,200}?\bUxTheme\b')) {
  Report 'ComCtrls.pas: UxTheme' $false
}
else {
  $m = [regex]::Match($text, 'ExtActns, Types, Themes;')
  if (-not $m.Success) { throw 'ComCtrls.pas: implementation uses anchor not found' }
  $text = $text.Substring(0, $m.Index) + 'ExtActns, Types, Themes, UxTheme;' +
    $text.Substring($m.Index + $m.Length)
  Write-Source $comCtrls $text
  Report 'ComCtrls.pas: added UxTheme to the implementation uses' $true
}

# ---------------------------------------------------------------------------
# 3. StdCtrls.pas: TCustomStaticText.Transparent

$stdCtrls = Join-Path $SourceRoot 'Vcl\StdCtrls.pas'
if (-not (Test-Path -LiteralPath $stdCtrls)) { throw "Missing: $stdCtrls" }
$text = Read-Source $stdCtrls
if ([regex]::IsMatch($text, 'procedure CNCtlColorStatic\(var Message: TWMCtlColorStatic\)')) {
  Report 'StdCtrls.pas: TCustomStaticText.Transparent' $false
}
else {
  $nl = Get-Newline $text

  # the declarations, beside the other private setters of TCustomStaticText
  $pat = '(    procedure SetShowAccelChar\(Value: Boolean\);[^\r\n]*\r?\n)(  protected)'
  $ins = '$1' +
    '    procedure CNCtlColorStatic(var Message: TWMCtlColorStatic); message CN_CTLCOLORSTATIC;' + $nl +
    '    procedure SetTransparent(const Value: Boolean);' + $nl +
    '    function GetTransparent: Boolean;' + $nl +
    '$2'
  $text = Replace-Once $text $pat $ins 'StdCtrls.pas TCustomStaticText declarations'
  Report 'StdCtrls.pas: TCustomStaticText message/setters' $true

  # the protected property, with D7's default
  $pat = '(    property ShowAccelChar: Boolean read FShowAccelChar write SetShowAccelChar\r?\n      default True;\r?\n)(  public)'
  $ins = '$1' +
    '    property Transparent: Boolean read GetTransparent write SetTransparent' + $nl +
    '      default True;' + $nl +
    '$2'
  $text = Replace-Once $text $pat $ins 'StdCtrls.pas TCustomStaticText property'
  Report 'StdCtrls.pas: TCustomStaticText.Transparent property' $true

  # transparent by default: csOpaque starts out cleared, as in D7
  $pat = '(  ControlStyle := \[csCaptureMouse, csClickEvents, csSetCaption,\r?\n    )csOpaque, (csReplicatable, csDoubleClicks\];)'
  $text = Replace-Once $text $pat '$1$2' 'StdCtrls.pas TCustomStaticText.Create'
  Report 'StdCtrls.pas: TStaticText transparent by default' $true

  # and published on TStaticText, as in D7
  $pat = '(  TStaticText = class\(TCustomStaticText\)\r?\n  published\r?\n[\s\S]*?    property TabStop;\r?\n)(    property Visible;)'
  $text = Replace-Once $text $pat ('$1' + '    property Transparent;' + $nl + '$2') 'StdCtrls.pas TStaticText published'
  Report 'StdCtrls.pas: TStaticText.Transparent published' $true

  Write-Source $stdCtrls $text
}

# ---------------------------------------------------------------------------
# 4. Forms.pas: the implementation var SetLayeredWindowAttributes

$forms = Join-Path $SourceRoot 'Vcl\Forms.pas'
if (-not (Test-Path -LiteralPath $forms)) { throw "Missing: $forms" }
$text = Read-Source $forms
$pat = '(  FocusCount: Integer = 0;\r?\n)  SetLayeredWindowAttributes: TSetLayeredWindowAttributes = nil;\r?\n'
if (-not [regex]::IsMatch($text, $pat)) {
  Report 'Forms.pas: duplicate SetLayeredWindowAttributes var' $false
}
else {
  $text = Replace-Once $text $pat '$1' 'Forms.pas duplicate SetLayeredWindowAttributes var'
  Write-Source $forms $text
  Report 'Forms.pas: removed the duplicate SetLayeredWindowAttributes var' $true
}

# ---------------------------------------------------------------------------
# 5. ImgList.pas: CopyImages without D7's Index parameter

$imgList = Join-Path $SourceRoot 'Vcl\ImgList.pas'
if (-not (Test-Path -LiteralPath $imgList)) { throw "Missing: $imgList" }
$text = Read-Source $imgList
$pat = '(\r?\n)          if \(Index = -1\) or \(Index = I\) then\r?\n            ManagedCopy\(Self, Info, Value, I, SW, SH\);'
if (-not [regex]::IsMatch($text, $pat)) {
  Report 'ImgList.pas: CopyImages Index parameter' $false
}
else {
  $nl = Get-Newline $text
  $ins = '$1' +
    '          { D6''s CopyImages has no Index parameter (D7 added one): copy' + $nl +
    '            every image, as D6 always did. }' + $nl +
    '          ManagedCopy(Self, Info, Value, I, SW, SH);'
  $text = Replace-Once $text $pat $ins 'ImgList.pas CopyImages Index parameter'
  Write-Source $imgList $text
  Report 'ImgList.pas: CopyImages drops D7''s Index filter' $true
}

# ---------------------------------------------------------------------------
# 6. Controls.pas: the D7 theme basics (ParentBackground, csNeedsBorderPaint)

$controls = Join-Path $SourceRoot 'Vcl\Controls.pas'
if (-not (Test-Path -LiteralPath $controls)) { throw "Missing: $controls" }
$text = Read-Source $controls
if ([regex]::IsMatch($text, 'csParentBackground in FControlStyle')) {
  Report 'Controls.pas: D7 parent background and themed border' $false
}
else {
  $nl = Get-Newline $text

  # 6a. the two control styles (still 19 members, still three bytes)
  $old = @(
    '  TControlStyle = set of (csAcceptsControls, csCaptureMouse,'
    '    csDesignInteractive, csClickEvents, csFramed, csSetCaption, csOpaque,'
    '    csDoubleClicks, csFixedWidth, csFixedHeight, csNoDesignVisible,'
    '    csReplicatable, csNoStdEvents, csDisplayDragImage, csReflector,'
    '    csActionClient, csMenuEvents);'
  ) -join $nl
  $new = @(
    '  { Modernization: the two control styles of D7. csParentBackground lets'
    '    TWinControl.WMEraseBkgnd have the parent draw the background, so a'
    '    themed control (TPageControl, TToolBar) sits on its parent''s themed'
    '    background; csNeedsBorderPaint has TWinControl.WMNCPaint draw the'
    '    themed border. Two more members keep the set at three bytes, so the'
    '    size and layout of TControl do not change. }'
    '  TControlStyle = set of (csAcceptsControls, csCaptureMouse,'
    '    csDesignInteractive, csClickEvents, csFramed, csSetCaption, csOpaque,'
    '    csDoubleClicks, csFixedWidth, csFixedHeight, csNoDesignVisible,'
    '    csReplicatable, csNoStdEvents, csDisplayDragImage, csReflector,'
    '    csActionClient, csMenuEvents, csNeedsBorderPaint, csParentBackground);'
  ) -join $nl
  $text = Replace-Literal $text $old $new 'Controls.pas TControlStyle'

  # 6b/6c/6d. the property of TWinControl (a ControlStyle bit, no field)
  $text = Replace-Literal $text `
    ('    function GetHandle: HWnd;') `
    ('    function GetHandle: HWnd;' + $nl + '    function GetParentBackground: Boolean;') `
    'Controls.pas TWinControl.GetParentBackground'
  $text = Replace-Literal $text `
    ('    function SetImeCompositionWindow(Font: TFont; XPos, YPos: Integer): Boolean;') `
    (@(
      '    function SetImeCompositionWindow(Font: TFont; XPos, YPos: Integer): Boolean;'
      '    { Modernization: D7 declares this virtual so that TCustomPanel can'
      '      react; descendants compiled against D6 carry a TWinControl VMT'
      '      without that slot, so here it is not virtual. The setter already'
      '      invalidates, which is all the property itself needs. }'
      '    procedure SetParentBackground(Value: Boolean);'
    ) -join $nl) `
    'Controls.pas TWinControl.SetParentBackground'
  $text = Replace-Literal $text `
    (@(
      '    property ImeName: TImeName read FImeName write FImeName;'
      '    property ParentCtl3D: Boolean read FParentCtl3D write SetParentCtl3D default True;'
    ) -join $nl) `
    (@(
      '    property ImeName: TImeName read FImeName write FImeName;'
      '    property ParentBackground: Boolean read GetParentBackground write SetParentBackground;'
      '    property ParentCtl3D: Boolean read FParentCtl3D write SetParentCtl3D default True;'
    ) -join $nl) `
    'Controls.pas TWinControl.ParentBackground property'

  # 6e. WMEraseBkgnd: let the parent draw the background when themed
  $old = @(
    'procedure TWinControl.WMEraseBkgnd(var Message: TWMEraseBkgnd);'
    'begin'
    '  { Only erase background if we''re not doublebuffering or painting to memory. }'
    '  if not FDoubleBuffered or'
    '     (TMessage(Message).wParam = TMessage(Message).lParam) then'
    '    FillRect(Message.DC, ClientRect, FBrush.Handle);'
    '  Message.Result := 1;'
    'end;'
  ) -join $nl
  $new = @(
    'procedure TWinControl.WMEraseBkgnd(var Message: TWMEraseBkgnd);'
    'begin'
    '  with ThemeServices do'
    '  if ThemesEnabled and Assigned(Parent) and (csParentBackground in FControlStyle) then'
    '    begin'
    '      { Get the parent to draw its background into the control''s background. }'
    '      DrawParentBackground(Handle, Message.DC, nil, False);'
    '    end'
    '    else'
    '    begin'
    '      { Only erase background if we''re not doublebuffering or painting to memory. }'
    '      if not FDoubleBuffered or'
    '         (TMessage(Message).wParam = TMessage(Message).lParam) then'
    '        FillRect(Message.DC, ClientRect, FBrush.Handle);'
    '    end;'
    ''
    '  Message.Result := 1;'
    'end;'
  ) -join $nl
  $text = Replace-Literal $text $old $new 'Controls.pas TWinControl.WMEraseBkgnd'

  # 6f. CMInvalidate: invalidate the themed children that draw the parent
  $old = @(
    'procedure TWinControl.CMInvalidate(var Message: TMessage);'
    'begin'
    '  if HandleAllocated then'
    '  begin'
    '    if Parent <> nil then Parent.Perform(CM_INVALIDATE, 1, 0);'
    '    if Message.WParam = 0 then'
    '      InvalidateRect(FHandle, nil, not (csOpaque in ControlStyle));'
    '  end;'
    'end;'
  ) -join $nl
  $new = @(
    'procedure TWinControl.CMInvalidate(var Message: TMessage);'
    'var'
    '  I: Integer;'
    'begin'
    '  if HandleAllocated then'
    '  begin'
    '    if Parent <> nil then Parent.Perform(CM_INVALIDATE, 1, 0);'
    '    if Message.WParam = 0 then'
    '    begin'
    '      InvalidateRect(FHandle, nil, not (csOpaque in ControlStyle));'
    '      { Invalidate child windows which use the parentbackground when themed }'
    '      if ThemeServices.ThemesEnabled then'
    '        for I := 0 to ControlCount - 1 do'
    '          if csParentBackground in Controls[I].ControlStyle then'
    '            Controls[I].Invalidate;'
    '    end;'
    '  end;'
    'end;'
  ) -join $nl
  $text = Replace-Literal $text $old $new 'Controls.pas TWinControl.CMInvalidate'

  # 6g. WMNCPaint: the themed border of csNeedsBorderPaint
  $old = @(
    '  inherited;'
    'end;'
    ''
    'function TWinControl.FindChildControl(const ControlName: string): TControl;'
  ) -join $nl
  $new = @(
    '  inherited;'
    ''
    '  if ThemeServices.ThemesEnabled and (csNeedsBorderPaint in ControlStyle) then'
    '    ThemeServices.PaintBorder(Self, False);'
    'end;'
    ''
    'function TWinControl.FindChildControl(const ControlName: string): TControl;'
  ) -join $nl
  $text = Replace-Literal $text $old $new 'Controls.pas TWinControl.WMNCPaint'

  # 6h. the getter and setter, next to the other TWinControl methods
  $old = 'end;' + $nl + $nl + '{ TGraphicControl }'
  $new = @(
    'end;'
    ''
    'function TWinControl.GetParentBackground: Boolean;'
    'begin'
    '  Result := csParentBackground in ControlStyle;'
    'end;'
    ''
    'procedure TWinControl.SetParentBackground(Value: Boolean);'
    'begin'
    '  if ParentBackground <> Value then'
    '  begin'
    '    if Value then'
    '      ControlStyle := ControlStyle + [csParentBackground]'
    '    else'
    '      ControlStyle := ControlStyle - [csParentBackground];'
    '    Invalidate;'
    '  end;'
    'end;'
    ''
    '{ TGraphicControl }'
  ) -join $nl
  $text = Replace-Literal $text $old $new 'Controls.pas Get/SetParentBackground'

  Write-Source $controls $text
  Report 'Controls.pas: D7 parent background and themed border' $true
}

Write-Output ''
if ($changes.Count -eq 0) {
  Write-Output 'VCL fixups: nothing to do'
  exit 0
}
if ($Check) {
  Write-Output ("VCL fixups: {0} edit(s) needed - run VCL-Fixups.ps1" -f $changes.Count)
  exit 1
}
Write-Output ("VCL fixups: {0} edit(s) applied" -f $changes.Count)
