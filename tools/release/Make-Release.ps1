<#
  Packs a release of D6 Studio, as its Releases page carries it:

    dist\D6Studio-<version>-setup.exe        Setup, built by Make-Installer.ps1 -Compile
    dist\D6Studio-<version>-setup.exe.sha256 its SHA-256
    dist\D6Studio-<version>.zip              the repository at HEAD, below d6studio-<version>\
    dist\D6Studio-<version>.zip.sha256       its SHA-256

  The tree is git's, so commit before packing: the zip holds the committed sources, not
  uncommitted changes.

  Usage:  .\Make-Release.ps1 [-Version 1.6.6.1] [-SkipSetup]
#>
param(
  [string]$Version = '1.9.0.1',
  [switch]$SkipSetup
)
$ErrorActionPreference = 'Stop'

$repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$dist = Join-Path $repo 'dist'
$setup = Join-Path $dist "D6Studio-$Version-setup.exe"
$zip = Join-Path $dist "D6Studio-$Version.zip"

if (Test-Path -LiteralPath (Join-Path $repo '.git')) {
  $dirty = @(git -C $repo status --porcelain)
  if ($dirty.Count) {
    throw "the repository has uncommitted changes: commit them first, or the zip is not what the setup was built from"
  }
}

if (-not $SkipSetup) {
  & (Join-Path $PSScriptRoot 'Make-Installer.ps1') -Compile
}
if (-not (Test-Path -LiteralPath $setup)) { throw "no Setup: $setup" }

function Write-Sha([string]$Path) {
  $hash = (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
  $file = Split-Path $Path -Leaf
  [IO.File]::WriteAllText($Path + '.sha256', "$hash  $file`r`n", (New-Object -TypeName Text.ASCIIEncoding))
  "{0}  {1}" -f $hash, $file
}

"setup: " + (Write-Sha $setup)

git -C $repo archive --format=zip "--prefix=d6studio-$Version/" -o $zip HEAD
"zip:   " + (Write-Sha $zip)

Get-ChildItem -LiteralPath $dist -Filter "D6Studio-$Version*" | Select-Object Name, Length
