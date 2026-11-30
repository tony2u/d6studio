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
#   3. Vcl\StdCtrls.pas - D7's Transparent support of TCustomStaticText (and
#      TStaticText): D7 has it, D6 does not, so the merge kept D6's class
#      declaration while taking the D7 bodies (CNCtlColorStatic, SetTransparent,
#      GetTransparent). Adding the declarations back would change the class,
#      and Delphi 6 then rejects every DCU compiled against the original
#      ("compiled with a different version of StdCtrls.TCustomStaticText"), so
#      the bodies go too: TStaticText stays D6's Win32 STATIC control.
#   4. Vcl\Forms.pas - the implementation var SetLayeredWindowAttributes: D7
#      declares it in the interface (next to TSetLayeredWindowAttributes), and
#      the merge brought that declaration in, so D6's implementation var is a
#      redeclaration.
#   5. Vcl\ImgList.pas - the Index parameter of TCustomImageList.CopyImages:
#      D7 added one (default -1) and the merge took the D7 body but not the D6
#      signature. D6 keeps its signature - changing a method's parameters would
#      break the dcl/third-party descendants compiled against D6 - so the body
#      copies every image, as D6 always did.
#   6. Vcl\ActnMan.pas - D6 has no TActionBarStyleList and no
#      TCustomActionBarColorMap (both D7 additions), and its GetImageSize has
#      another shape. The hunks of d7studio's ActnMan patch sit inside the D7
#      code around them, so taking the D7 side of the conflicts pulled that
#      code in. Only d7studio's own edits stay (the DPI scaling of the items'
#      image sizes and of the bars' spaces); the D7-only declarations,
#      SetDropPoint/CMItemDropPoint and the ColorMap drawing go back to D6's.
#      (D6 keeps ActionBands in dclact60.bpl, D7 in vclactnband70.bpl, so
#      nothing else of the patch compiles this unit either way.)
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
# 3. StdCtrls.pas: no TCustomStaticText.Transparent

$stdCtrls = Join-Path $SourceRoot 'Vcl\StdCtrls.pas'
if (-not (Test-Path -LiteralPath $stdCtrls)) { throw "Missing: $stdCtrls" }
$text = Read-Source $stdCtrls
if (-not [regex]::IsMatch($text, 'TCustomStaticText\.CNCtlColorStatic')) {
  Report 'StdCtrls.pas: TCustomStaticText.Transparent' $false
}
else {
  $nl = Get-Newline $text

  # the declarations, the protected property and the published one
  $old = @(
    '    procedure SetShowAccelChar(Value: Boolean);'
    '    procedure CNCtlColorStatic(var Message: TWMCtlColorStatic); message CN_CTLCOLORSTATIC;'
    '    procedure SetTransparent(const Value: Boolean);'
    '    function GetTransparent: Boolean;'
  ) -join $nl
  $text = Replace-Literal $text $old '    procedure SetShowAccelChar(Value: Boolean);' 'StdCtrls.pas TCustomStaticText declarations'

  $old = @(
    '    property ShowAccelChar: Boolean read FShowAccelChar write SetShowAccelChar'
    '      default True;'
    '    property Transparent: Boolean read GetTransparent write SetTransparent'
    '      default True;'
  ) -join $nl
  $text = Replace-Literal $text $old (@(
    '    property ShowAccelChar: Boolean read FShowAccelChar write SetShowAccelChar'
    '      default True;'
  ) -join $nl) 'StdCtrls.pas TCustomStaticText property'

  $old = @(
    '    property TabStop;'
    '    property Transparent;'
  ) -join $nl
  $text = Replace-Literal $text $old '    property TabStop;' 'StdCtrls.pas TStaticText published'

  # csOpaque back: D6's Create sets it, D7's clears it to start transparent
  $old = @(
    '  ControlStyle := [csCaptureMouse, csClickEvents, csSetCaption,'
    '    csReplicatable, csDoubleClicks];'
  ) -join $nl
  $text = Replace-Literal $text $old (@(
    '  ControlStyle := [csCaptureMouse, csClickEvents, csSetCaption,'
    '    csOpaque, csReplicatable, csDoubleClicks];'
  ) -join $nl) 'StdCtrls.pas TCustomStaticText.Create'

  # the bodies, between SetShowAccelChar and the DPI hooks
  $old = @(
    'procedure TCustomStaticText.CNCtlColorStatic('
    '  var Message: TWMCtlColorStatic);'
    'begin'
    '  with ThemeServices do'
    '    if ThemesEnabled and Transparent then'
    '    begin'
    '      SetBkMode(Message.ChildDC, Windows.TRANSPARENT);'
    '      DrawParentBackground(Handle, Message.ChildDC, nil, False);'
    '      { Return an empty brush to prevent Windows from overpainting what we just have created. }'
    '      Message.Result := GetStockObject(NULL_BRUSH);'
    '    end'
    '    else'
    '      inherited;'
    'end;'
    ''
    'procedure TCustomStaticText.SetTransparent(const Value: Boolean);'
    'begin'
    '  if Transparent <> Value then'
    '  begin'
    '    if Value then'
    '      ControlStyle := ControlStyle - [csOpaque]'
    '    else'
    '      ControlStyle := ControlStyle + [csOpaque];'
    '    Invalidate;'
    '  end;'
    'end;'
    ''
    'function TCustomStaticText.GetTransparent: Boolean;'
    'begin'
    '  Result := not (csOpaque in ControlStyle);'
    'end;'
    ''
  ) -join $nl
  $text = Replace-Literal $text $old '' 'StdCtrls.pas TCustomStaticText bodies'

  Write-Source $stdCtrls $text
  Report 'StdCtrls.pas: removed D7''s TCustomStaticText.Transparent' $true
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
# 6. ActnMan.pas: D6's ActionBands, with d7studio's DPI scaling only

$actnMan = Join-Path $SourceRoot 'Vcl\ActnMan.pas'
if (-not (Test-Path -LiteralPath $actnMan)) { throw "Missing: $actnMan" }
$text = Read-Source $actnMan
if (-not [regex]::IsMatch($text, '\bTActionBarStyleList\b')) {
  Report 'ActnMan.pas: D6 action bands with DPI scaling' $false
}
else {
  $nl = Get-Newline $text

  # 7a. Themes came in with the D7 ColorMap drawing; D6's unit does not use it
  $text = Replace-Literal $text `
    'uses Consts, Dialogs, CommCtrl, GraphUtil, Math, ActnMenus, Themes;' `
    'uses Consts, Dialogs, CommCtrl, GraphUtil, Math, ActnMenus;' `
    'ActnMan.pas implementation uses'
  Report 'ActnMan.pas: implementation uses without Themes' $true

  # 7b. DrawBackground: D6 paints the brush itself (D7's ColorMap is not in D6)
  $old = @(
    'procedure TCustomActionControl.DrawBackground(var PaintRect: TRect);'
    'const'
    '  BrushStyle: array[Boolean] of TBrushStyle = (bsSolid, bsClear);'
    'var'
    '  { the themed parent background of D7 needs the rectangle }'
    '  ARect: TRect;'
    'begin'
    '  if Assigned(ActionBar) and Assigned(ActionClient) and'
    '     (not ActionBar.ActionClient.HasBackground or'
    '     (ActionBar.ActionClient.HasBackground and'
    '     (ActionBar.ActionClient.BackgroundLayout in [blLeftBanner, blRightBanner]))) and'
    '     ThemeServices.ThemesEnabled and (Canvas.Brush.Color = ActionBar.ColorMap.Color) then'
    '  begin'
    '    ARect := BoundsRect;'
    '    ThemeServices.DrawParentBackground(ActionBar.Handle, Canvas.Handle, nil, False, @ARect);'
    '    Canvas.Font.Handle := 0;  // Hack: reset the font because it gets destroyed'
    '    Canvas.Font := Font;'
    '  end'
    '  else'
    '    Canvas.Brush.Style := BrushStyle[FTransparent and not FSelected];'
  ) -join $nl
  $new = @(
    'procedure TCustomActionControl.DrawBackground(var PaintRect: TRect);'
    'const'
    '  BrushStyle: array[Boolean] of TBrushStyle = (bsSolid, bsClear);'
    'begin'
    '  if csDesigning in ComponentState then'
    '    Canvas.Brush.Style := BrushStyle[FTransparent]'
    '  else'
    '    Canvas.Brush.Style := BrushStyle[FTransparent and not FSelected];'
  ) -join $nl
  $text = Replace-Literal $text $old $new 'ActnMan.pas TCustomActionControl.DrawBackground'
  Report 'ActnMan.pas: D6 DrawBackground' $true

  # 7c. DrawText: the font colours live on D7's ColorMap too
  $old = @(
    '      Canvas.Brush.Style := bsClear;'
    '      Canvas.Font.Color := ActionBar.ColorMap.FontColor;'
    '      // Hack: Themes delete the font so it must be reassigned'
    '      // Occurs when there is a gradient background on the ActionBand'
    '      if ThemeServices.ThemesEnabled then'
    '        Canvas.Font := Self.Font;'
    '      if not ActionBar.DesignMode then'
    '        if Enabled or (not Enabled and Selected) then'
    '        begin'
    '          if Selected then'
    '            Canvas.Font.Color := ActionBar.ColorMap.SelectedFontColor;'
    '          if not Enabled then'
    '            Canvas.Font.Color := ActionBar.ColorMap.DisabledFontColor;'
    '        end;'
    '      if ActionBar.DesignMode or (Enabled or (not Enabled and Selected)) then'
    '        DrawText(TextRect, Flags, Caption)'
    '      else'
    '        DrawText(TextRect, Flags, Caption);'
  ) -join $nl
  $new = @(
    '      if Assigned(ActionClient) then'
    '        DrawText(TextRect, Flags, ActionClient.Caption)'
    '      else'
    '        DrawText(TextRect, Flags, Caption);'
  ) -join $nl
  $text = Replace-Literal $text $old $new 'ActnMan.pas TCustomActionControl.DrawText'
  Report 'ActnMan.pas: D6 DrawText' $true

  # 7d. GetImageSize: D6's shape (one condition, not D7's two-branch rewrite),
  #     with d7studio's DPI-aware image size
  $old = @(
    'function TCustomActionControl.GetImageSize: TPoint;'
    ''
    '  { Modernization: during a DPI change the size the list''s images get for the'
    '    new DPI. The form scales its image lists after its controls, and a size'
    '    taken with the old images stayed: from 144 to 96 DPI an item measured the'
    '    new 16 px text against the old 24 px images and was 32 px high, not 24. }'
    '  function ListImageSize(Images: TCustomImageList): TPoint;'
    '  begin'
    '    if DpiChangeTarget <> 0 then'
    '      Result := ImageListSizeAtDpi(Images, DpiChangeTarget)'
    '    else'
    '      Result := Point(Images.Width, Images.Height);'
    '  end;'
    ''
    'begin'
    '  Result := Point(0,0);'
    '  if not HasGlyph or not ActionClient.ShowGlyph then Exit;'
    '  if not ActionClient.ActionClients.SmallIcons then'
    '    Result := Point(32, 32)'
    '  else'
    '  begin'
    '    if Assigned(ActionClient.Action) then'
    '    begin'
    '      if Assigned(ActionClient.Action.ActionList) and'
    '         Assigned(ActionClient.Action.ActionList.Images) then'
    '        Result := ListImageSize(ActionClient.Action.ActionList.Images);'
    '    end'
    '    else if Assigned(ActionClient.OwningCollection.ActionManager.Images) then'
    '      Result := ListImageSize(ActionClient.OwningCollection.ActionManager.Images);'
    '  end'
    '  else'
    '    { Modernization: the large icons'' room at the DPI of the form }'
    '    Result := Point(ScaleForDpi(32, Self), ScaleForDpi(32, Self));'
    'end;'
  ) -join $nl
  $new = @(
    'function TCustomActionControl.GetImageSize: TPoint;'
    'var'
    '  ActionList: TCustomActionList;'
    ''
    '  { Modernization: during a DPI change the size the list''s images get for the'
    '    new DPI. The form scales its image lists after its controls, and a size'
    '    taken with the old images stayed: from 144 to 96 DPI an item measured the'
    '    new 16 px text against the old 24 px images and was 32 px high, not 24. }'
    '  function ListImageSize(Images: TCustomImageList): TPoint;'
    '  begin'
    '    if DpiChangeTarget <> 0 then'
    '      Result := ImageListSizeAtDpi(Images, DpiChangeTarget)'
    '    else'
    '      Result := Point(Images.Width, Images.Height);'
    '  end;'
    ''
    'begin'
    '  Result := Point(0,0);'
    '  if not HasGlyph or not ActionClient.ShowGlyph then Exit;'
    '  if not ActionClient.ActionClients.SmallIcons then'
    '    { Modernization: the large icons'' room at the DPI of the form }'
    '    Result := Point(ScaleForDpi(32, Self), ScaleForDpi(32, Self))'
    '  else'
    '  begin'
    '    ActionList := nil;'
    '    if Action is TContainedAction then'
    '      ActionList := TContainedAction(Action).ActionList;'
    '    if Assigned(ActionList) and Assigned(ActionList.Images) then'
    '      Result := ListImageSize(ActionList.Images);'
    '  end;'
    'end;'
  ) -join $nl
  $text = Replace-Literal $text $old $new 'ActnMan.pas TCustomActionControl.GetImageSize'
  Report 'ActnMan.pas: D6-shaped DPI-aware GetImageSize' $true

  # 7e. SetDropPoint and CMItemDropPoint are D7's; so is TActionBarStyleList
  $pat = 'procedure TCustomActionControl\.SetDropPoint\(Value: Boolean\);[\s\S]*?\r?\n\r?\n(?=\{ ---- Modernization: DPI scaling)'
  $text = Replace-Once $text $pat '' 'ActnMan.pas D7-only action style methods'
  Report 'ActnMan.pas: dropped SetDropPoint, CMItemDropPoint, TActionBarStyleList' $true

  # 7f. the initialization: D7 also reset ActionBarStyles and registered the
  #     colour map, neither of which D6 has
  $old = @(
    'initialization'
    '  RegisterDpiScaleHook(TCustomActionControl, ScaleActionControlSpaces);'
    '  RegisterDpiScaleHook(TCustomActionBar, ScaleActionBarSpaces);'
    '  ActionBarStyles := nil;'
    '  GroupDescendentsWith(TCustomActionBarColorMap, TControl);'
    'end.'
  ) -join $nl
  $new = @(
    'initialization'
    '  RegisterDpiScaleHook(TCustomActionControl, ScaleActionControlSpaces);'
    '  RegisterDpiScaleHook(TCustomActionBar, ScaleActionBarSpaces);'
    'end.'
  ) -join $nl
  $text = Replace-Literal $text $old $new 'ActnMan.pas initialization'
  Report 'ActnMan.pas: initialization without D7 action styles' $true

  Write-Source $actnMan $text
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
