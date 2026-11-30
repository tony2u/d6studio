# Build-DebugUnits.ps1
#
# Compiles the units the patch ships with debug information - the Lib\Debug
# set of the patch - from the same sources and against the same release
# packages, so a unit's debug .dcu has the same interface as its release one.
#
# Borland's Lib\Debug holds the RTL/VCL compiled with debug information; the
# patch replaces the .dcu of the units it changes there too, so that a program
# built with "use debug DCUs" sees the modernised units as well. Only the
# changed units are compiled: the others stay Borland's, in Lib\Debug as in Lib
# (the interfaces are the same, so mixing them is what a debug build does with
# Borland's own files anyway).
#
# System is compiled first, alone and with -Y, exactly as in
# Build-RtlPackages.ps1: dcc32 only accepts the unit named System that way, and
# SysInit comes out of that compile with it.
#
# Example:
#   .\Build-DebugUnits.ps1 -OutDir C:\build\debug-04 -CompiledDir C:\build\d6all-04 `
#       -Units Windows,Classes,Controls,Forms,...

param(
  [Parameter(Mandatory = $true)][string]$OutDir,
  # the release build of Build-RtlPackages.ps1: System.dcu and the packages'
  # .dcu are the dependencies of the units compiled here
  [Parameter(Mandatory = $true)][string]$CompiledDir,
  [Parameter(Mandatory = $true)][string[]]$Units,
  [string]$SourceRoot,
  [string]$Dcc32 = 'C:\Program Files (x86)\Borland\Delphi6\Bin\dcc32.exe',
  [string]$D6Lib = 'C:\Program Files (x86)\Borland\Delphi6\Lib',
  [string[]]$ResourceDirs,
  [string[]]$Defines = @()
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
if (-not $SourceRoot) { $SourceRoot = Join-Path $repoRoot 'work\src\Source' }
if (-not $ResourceDirs) {
  $ResourceDirs = @($D6Lib, (Join-Path $repoRoot 'work\res\Lib'))
}

if (-not (Test-Path -LiteralPath $SourceRoot)) { throw "Missing source tree: $SourceRoot" }
$CompiledDir = (Resolve-Path -LiteralPath $CompiledDir).Path
if (-not (Test-Path -LiteralPath (Join-Path $CompiledDir '_system\System.dcu'))) {
  throw "No System.dcu in $CompiledDir\_system - run Build-RtlPackages.ps1 into this directory first"
}

if (-not (Test-Path -LiteralPath $OutDir)) { New-Item -ItemType Directory -Path $OutDir -Force | Out-Null }
$OutDir = (Resolve-Path -LiteralPath $OutDir).Path

# the release switch set of the packages plus the two debug switches
$flags = @('-B', '-Q', '-$A8', '-$C-', '-$D+', '-$L+', '-$O+', '-$Q-', '-$R-', '-$T-', '-$J-', '-$H+', '-$X+')
$defines = @()
if ($Defines.Count -gt 0) { $defines = @('-D' + ($Defines -join ';')) }

$unitDirs = New-Object System.Collections.Generic.List[string]
$unitDirs.Add($OutDir)
$unitDirs.Add((Join-Path $CompiledDir '_system'))
foreach ($p in @('rtl', 'vcl', 'dbrtl', 'vcldb', 'vclx')) {
  $d = Join-Path $CompiledDir $p
  if (Test-Path -LiteralPath $d) { $unitDirs.Add($d) }
}
$unitDirs.Add((Resolve-Path -LiteralPath $D6Lib).Path)
foreach ($d in (Get-ChildItem -LiteralPath $SourceRoot -Recurse -Directory | Select-Object -ExpandProperty FullName)) {
  $unitDirs.Add($d)
}
$unitPath = $unitDirs -join ';'

$resDirs = @($ResourceDirs | Where-Object { Test-Path -LiteralPath $_ } | ForEach-Object { (Resolve-Path -LiteralPath $_).Path })
if ($resDirs.Count -eq 0) { throw 'No resource directory found: ' + ($ResourceDirs -join ', ') }
$resPath = $resDirs -join ';'

function Find-Source([string]$name) {
  $hits = @(Get-ChildItem -LiteralPath $SourceRoot -Recurse -File -Filter "$name.pas" |
    Where-Object { $_.BaseName -ieq $name })
  if ($hits.Count -eq 0) { throw "$name.pas not found under $SourceRoot" }
  if ($hits.Count -gt 1) {
    throw ("$name.pas is ambiguous: " + (($hits | ForEach-Object { $_.FullName }) -join ', '))
  }
  $hits[0]
}

$summary = New-Object System.Collections.Generic.List[object]

# ---- System (dcc32 wants it alone, with -Y) ----
$systemPas = Find-Source 'System'
$dccArgs = @(
  ('-N' + $OutDir)
  ('-I' + $unitPath)
  ('-U' + $unitPath)
) + $flags + $defines + @('-Y')
Push-Location $OutDir
try {
  $log = & $Dcc32 @dccArgs $systemPas.FullName 2>&1 | Out-String
  $code = $LASTEXITCODE
}
finally { Pop-Location }
$errors = @($log -split "`r?`n" | Where-Object { $_ -match ': (Error|Fatal): ' })
if ($code -ne 0 -or $errors.Count -gt 0 -or -not (Test-Path -LiteralPath (Join-Path $OutDir 'System.dcu'))) {
  Write-Output (($log -split "`r?`n" | Select-Object -Last 15) -join "`n")
}
$summary.Add([pscustomobject]@{ Unit = 'System'; Built = (Test-Path -LiteralPath (Join-Path $OutDir 'System.dcu'))
    ExitCode = $code; Errors = $errors.Count })

# ---- the other units ----
foreach ($name in $Units) {
  if ($name -ieq 'System') { continue }
  if ($name -ieq 'SysInit') {
    # compiled with System, in the stage above
    $summary.Add([pscustomobject]@{ Unit = 'SysInit'; Built = (Test-Path -LiteralPath (Join-Path $OutDir 'SysInit.dcu'))
        ExitCode = 0; Errors = 0 })
    continue
  }
  $file = Find-Source $name
  $dcu = Join-Path $OutDir "$name.dcu"

  $dccArgs = @(
    ('-N' + $OutDir)
    ('-I' + $unitPath)
    ('-U' + $unitPath)
    ('-R' + $resPath)
  ) + $flags + $defines
  Push-Location (Split-Path -Parent $file)
  try {
    $log = & $Dcc32 @dccArgs "$name.pas" 2>&1 | Out-String
    $code = $LASTEXITCODE
  }
  finally { Pop-Location }
  $errors = @($log -split "`r?`n" | Where-Object { $_ -match ': (Error|Fatal): ' })
  if ($code -ne 0 -or $errors.Count -gt 0 -or -not (Test-Path -LiteralPath $dcu)) {
    Write-Output (($log -split "`r?`n" | Select-Object -Last 15) -join "`n")
  }
  $summary.Add([pscustomobject]@{ Unit = $name; Built = (Test-Path -LiteralPath $dcu)
      ExitCode = $code; Errors = $errors.Count })
}

Write-Output ''
"units with debug information: $($summary.Count)"
$failed = @($summary | Where-Object { -not $_.Built -or $_.Errors -gt 0 -or $_.ExitCode -ne 0 })
if ($failed.Count -gt 0) {
  $summary | Where-Object { $_.Unit -in $failed.Unit } | Format-Table Unit, Built, ExitCode, Errors -AutoSize | Out-String -Width 80
  exit 1
}
