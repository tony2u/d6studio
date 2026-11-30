# Add-NewUnits.ps1
#
# Copies the source files of the modernisation that Delphi 6 does not have into
# the D6 working tree (work\src\Source).
#
# Merge-D7ToD6.ps1 three-way merges the units that exist in both, and reports
# the rest as 'no-d6-source': Files such as Utf8Mode.pas, ShLwApi.pas or
# Themes.pas have nothing to merge with, they are simply new. d7studio's patch
# manifest is the list of every source file the modernisation touches, so the
# set to copy is 'the entries of that manifest whose file Delphi 6 does not
# have'; nothing is hardcoded here (today that is 24 files, including
# UxTheme.pas and Themes.pas, which d7studio *changes* in D7 and Delphi 6
# lacks altogether).
#
# The files come from the installed, modernised Delphi 7 - the same tree
# Merge-D7ToD6.ps1 uses as 'theirs' - so every file in work\src\Source has the
# same history and the same line endings (CRLF; d7studio's own patch copies of
# these files are identical apart from having been checked in with LF).
#
# Example:
#   .\Add-NewUnits.ps1
#   .\Add-NewUnits.ps1 -Check      # report missing/stale copies, change nothing
#
# Run it after Merge-D7ToD6.ps1: the files it copies are Delphi 7's and still
# need the D6 adaptations, so it runs D6-Fixups.ps1 (WindowsEx.pas uses UInt64,
# which Delphi 6 does not have; idempotent, harmless) as its last step. It
# overwrites whatever was in work\src, so a re-run undoes D6-Fixups' edits and
# then applies them again.

param(
  [string]$D7Root = 'C:\Program Files (x86)\Borland\Delphi7',
  [string]$D7Patch,
  [string]$D6Root = 'C:\Program Files (x86)\Borland\Delphi6',
  [string]$D6Work,
  [switch]$Check
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
if (-not $D7Patch) { $D7Patch = Join-Path (Split-Path -Parent $repoRoot) 'd7studio\patch\Update1' }
if (-not $D6Work) { $D6Work = Join-Path $repoRoot 'work\src' }

if (-not (Test-Path -LiteralPath $D6Work)) { throw "Missing D6 working tree: $D6Work" }

$manifest = Join-Path $D7Patch 'manifest.txt'
if (-not (Test-Path -LiteralPath $manifest)) { throw "Missing d7studio manifest: $manifest" }

function Get-Hash([string]$path) {
  (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash
}

# The sources to consider: everything d7studio's patch touches, plus the units
# our packages take from the modernisation that d7studio does not patch (XPMan
# is such a unit - Delphi 7 has it unchanged, Delphi 6 lacks it).
$rels = New-Object System.Collections.Generic.List[string]
foreach ($line in (Get-Content -LiteralPath $manifest)) {
  $t = $line.Trim()
  if (-not $t -or $t.StartsWith(';')) { continue }
  $f = $t.Split('|')
  if ($f.Count -lt 2) { continue }
  if (-not $f[1].StartsWith('Source\')) { continue }
  if (-not $rels.Contains($f[1])) { $rels.Add($f[1]) }
}

$extraUnits = Join-Path $PSScriptRoot '..\pkg\extra-units.txt'
if (Test-Path -LiteralPath $extraUnits) {
  foreach ($line in (Get-Content -LiteralPath $extraUnits)) {
    $t = $line.Trim()
    if (-not $t -or $t.StartsWith('#')) { continue }
    $unit = $t.Split('|')[1]
    $hit = Get-ChildItem -LiteralPath (Join-Path $D7Root 'Source') -Recurse -File -Filter "$unit.pas" |
      Where-Object { $_.Name -ieq "$unit.pas" } | Select-Object -First 1
    if (-not $hit) { throw "Delphi 7 has no $unit.pas" }
    $rel = $hit.FullName.Substring($D7Root.Length).TrimStart('\')
    if (-not $rels.Contains($rel)) { $rels.Add($rel) }
  }
}

$copied = 0
$stale = 0
# files D6-Fixups.ps1 edits after they are copied (see the -Check branch)
$postProcessed = @('Source\Rtl\Win\WindowsEx.pas')
foreach ($rel in $rels) {

  # a file the modernisation touches (new or changed) that Delphi 6 does not
  # have at all: the whole file is new to D6
  $d6 = Join-Path $D6Root $rel
  if (Test-Path -LiteralPath $d6) { continue }

  $src = Join-Path $D7Root $rel
  $dst = Join-Path $D6Work $rel
  if (-not (Test-Path -LiteralPath $src)) { throw "Delphi 7 has no $rel" }

  if ($Check) {
    if (-not (Test-Path -LiteralPath $dst)) { $stale++; Write-Output "missing      $rel"; continue }
    # D6-Fixups.ps1 rewrites this one (UInt64 -> Int64), so its content is
    # supposed to differ from Delphi 7's; only its presence can be checked.
    if ($postProcessed -contains $rel) { Write-Output "ok (fixed)   $rel"; continue }
    if ((Get-Hash $src) -ne (Get-Hash $dst)) { $stale++; Write-Output "differs      $rel"; continue }
    Write-Output "ok           $rel"
    continue
  }

  if (Test-Path -LiteralPath $dst) {
    if ((Get-Hash $src) -eq (Get-Hash $dst)) { Write-Output "same         $rel"; continue }
  }
  else {
    $parent = Split-Path -Parent $dst
    if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
  }
  Copy-Item -LiteralPath $src -Destination $dst -Force
  $copied++
  Write-Output "copied       $rel"
}

if ($Check) {
  if ($stale -gt 0) { Write-Output "new units: $stale file(s) out of date - run Add-NewUnits.ps1"; exit 1 }
  Write-Output 'new units: up to date'
}
else {
  Write-Output "new units: $copied file(s) copied"
  if ($copied -gt 0) {
    # the files are Delphi 7's: D6-Fixups.ps1 adapts them (WindowsEx.pas uses
    # UInt64, which Delphi 6 does not have). It is idempotent, so running it
    # here cannot hurt and the copy cannot be left half-adapted.
    Write-Output ''
    & (Join-Path $PSScriptRoot 'D6-Fixups.ps1')
    if ($LASTEXITCODE -ne 0) { throw 'D6-Fixups.ps1 failed' }
  }
}
