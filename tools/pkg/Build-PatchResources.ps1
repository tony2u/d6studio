# Build-PatchResources.ps1
#
# Compiles the resource scripts that d6studio adds (not the ones d7studio
# already ships) into the binary files the installer ships:
#
#   patch\Update1\New\Source\Vcl\<name>.rc + .manifest
#     -> patch\Update1\New\Lib\<name>.res
#
# Delphi 7's Lib has WindowsXP.res, which XPMan.pas links with {$R
# WindowsXP.res}; Delphi 6's Lib does not, so d6studio supplies its own. The
# .rc and the manifest it points at are ours, so the patch ships no Borland
# file: brcc32 builds the .res from them.
#
# brcc32 writes no timestamp into a .res, so the output is reproducible; the
# SHA-256 and size that go into patch\Update1\manifest.txt are those of the
# file this script writes.
#
# Example:
#   .\Build-PatchResources.ps1
#   .\Build-PatchResources.ps1 -Check     # report stale/missing outputs

param(
  [string]$ResSrc = (Join-Path $PSScriptRoot '..\..\patch\Update1\New\Source\Vcl'),
  [string]$OutDir = (Join-Path $PSScriptRoot '..\..\patch\Update1\New\Lib'),
  [string[]]$Names = @('WindowsXP'),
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

$ResSrc = (Resolve-Path -LiteralPath $ResSrc).Path
$OutDir = (Resolve-Path -LiteralPath $OutDir).Path

$stale = 0
foreach ($name in $Names) {
  $rc = Join-Path $ResSrc "$name.rc"
  if (-not (Test-Path -LiteralPath $rc)) { throw "Missing: $rc" }
  $res = Join-Path $OutDir "$name.res"

  if ($Check) {
    $isStale = $true
    if (Test-Path -LiteralPath $res) {
      $resTime = (Get-Item -LiteralPath $res).LastWriteTimeUtc
      $srcTime = ($rc, (Join-Path $ResSrc "$name.manifest") |
        Where-Object { Test-Path -LiteralPath $_ } |
        ForEach-Object { (Get-Item -LiteralPath $_).LastWriteTimeUtc } |
        Measure-Object -Maximum).Maximum
      $isStale = $srcTime -gt $resTime
    }
    if ($isStale) { $stale++; Write-Output "stale        $name.res" }
    else { Write-Output "ok           $name.res" }
    continue
  }

  Push-Location -LiteralPath $ResSrc
  try {
    $log = & $Brcc32 "$name.rc" 2>&1 | Out-String
    $code = $LASTEXITCODE
  }
  finally {
    Pop-Location
  }
  if ($code -ne 0) { throw ("brcc32 failed for {0}.rc:`n{1}" -f $name, $log) }

  $built = Join-Path $ResSrc "$name.res"
  if (-not (Test-Path -LiteralPath $built)) { throw "brcc32 did not write $built" }
  Move-Item -LiteralPath $built -Destination $res -Force
  $hash = (Get-FileHash -LiteralPath $res -Algorithm SHA256).Hash.ToLowerInvariant()
  Write-Output ("built        {0,-16} {1,6} bytes  sha256 {2}" -f "$name.res", (Get-Item -LiteralPath $res).Length, $hash)
}

if ($Check) {
  if ($stale -gt 0) { Write-Output "patch resources: $stale stale - run Build-PatchResources.ps1"; exit 1 }
  Write-Output 'patch resources: up to date'
}
