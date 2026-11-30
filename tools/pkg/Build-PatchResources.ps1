# Build-PatchResources.ps1
#
# Compiles the resource scripts whose .res the patch installs into
# work\res\Lib, where the package and unit builds find them:
#
#   WindowsXP.res   XPMan.pas links it with {$R WindowsXP.res}. Delphi 7's Lib
#                   has it, Delphi 6's does not. The .rc and the manifest are
#                   ours (tools\pkg\resources), so the patch ships no Borland
#                   file: brcc32 builds the .res from them.
#   ModernMan.res,  the units the modernisation adds for the manifest
#   ModernManUtf8.res
#                   (ModernMan.pas has {$R ModernMan.res}). The .rc and the
#                   manifest are part of the new sources (work\src\Source\Vcl,
#                   from Delphi 7), so the patch ships them as sources too and
#                   the .res is built from them here.
#
# brcc32 writes no timestamp into a .res, so the output is reproducible; the
# SHA-256 and size that go into patch\Update2\manifest.txt are those of the
# files this script writes.
#
# Example:
#   .\Build-PatchResources.ps1
#   .\Build-PatchResources.ps1 -Check     # report stale/missing outputs

param(
  # directories searched for <name>.rc (and its .manifest), in order
  [string[]]$ResSrcs = @(
    (Join-Path $PSScriptRoot 'resources'),
    (Join-Path $PSScriptRoot '..\..\work\src\Source\Vcl')
  ),
  [string]$OutDir = (Join-Path $PSScriptRoot '..\..\work\res\Lib'),
  [string[]]$Names = @('WindowsXP', 'ModernMan', 'ModernManUtf8'),
  [string]$Brcc32,
  [switch]$Check
)

$ErrorActionPreference = 'Stop'

if (-not $Brcc32) {
  $candidates = @(
    'C:\Program Files (x86)\Borland\Delphi6\Bin\brcc32.exe',
    'C:\Program Files (x86)\Borland\Delphi7\Bin\brcc32.exe'
  )
  $Brcc32 = $candidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
}
if (-not $Brcc32 -or -not (Test-Path -LiteralPath $Brcc32)) { throw 'brcc32.exe not found; pass -Brcc32' }

$ResSrcs = @($ResSrcs | Where-Object { Test-Path -LiteralPath $_ } | ForEach-Object { (Resolve-Path -LiteralPath $_).Path })
if ($ResSrcs.Count -eq 0) { throw 'No resource source directory found' }
if (-not (Test-Path -LiteralPath $OutDir)) { New-Item -ItemType Directory -Path $OutDir -Force | Out-Null }
$OutDir = (Resolve-Path -LiteralPath $OutDir).Path

$stale = 0
foreach ($name in $Names) {
  $rc = $null
  foreach ($d in $ResSrcs) {
    $c = Join-Path $d "$name.rc"
    if (Test-Path -LiteralPath $c) { $rc = $c; break }
  }
  if (-not $rc) { throw "Missing $name.rc in: $($ResSrcs -join ', ')" }
  $res = Join-Path $OutDir "$name.res"

  if ($Check) {
    $isStale = $true
    if (Test-Path -LiteralPath $res) {
      $resTime = (Get-Item -LiteralPath $res).LastWriteTimeUtc
      $srcTime = ($rc, (Join-Path (Split-Path -Parent $rc) "$name.manifest") |
        Where-Object { Test-Path -LiteralPath $_ } |
        ForEach-Object { (Get-Item -LiteralPath $_).LastWriteTimeUtc } |
        Measure-Object -Maximum).Maximum
      $isStale = $srcTime -gt $resTime
    }
    if ($isStale) { $stale++; Write-Output "stale        $name.res" }
    else { Write-Output "ok           $name.res" }
    continue
  }

  $srcDir = Split-Path -Parent $rc
  Push-Location -LiteralPath $srcDir
  try {
    $log = & $Brcc32 "$name.rc" 2>&1 | Out-String
    $code = $LASTEXITCODE
  }
  finally {
    Pop-Location
  }
  if ($code -ne 0) { throw ("brcc32 failed for {0}.rc:`n{1}" -f $name, $log) }

  $built = Join-Path $srcDir "$name.res"
  if (-not (Test-Path -LiteralPath $built)) { throw "brcc32 did not write $built" }
  Move-Item -LiteralPath $built -Destination $res -Force
  $hash = (Get-FileHash -LiteralPath $res -Algorithm SHA256).Hash.ToLowerInvariant()
  Write-Output ("built        {0,-20} {1,6} bytes  sha256 {2}" -f "$name.res", (Get-Item -LiteralPath $res).Length, $hash)
}

if ($Check) {
  if ($stale -gt 0) { Write-Output "patch resources: $stale stale - run Build-PatchResources.ps1"; exit 1 }
  Write-Output 'patch resources: up to date'
}
