# Run-Utf8Gate.ps1
#
# Builds Utf8ModeTest twice and checks both code-page modes:
#
#   manifest  - EXE carries <activeCodePage>UTF-8</activeCodePage>, so on
#               Windows 10 1903+ GetACP is 65001, Utf8Mode turns on and the -A
#               import shims are installed (Phase 1, acceptance 5b)
#   legacy    - no manifest: the process keeps the system ANSI code page,
#               Utf8Mode must stay inert and the helpers must still work
#               (the "old systems / no manifest" degradation, 5c)
#
# The test is linked statically against work\src (no runtime packages), so it
# exercises the unit itself, not the packaging.
#
# Example:
#   .\Run-Utf8Gate.ps1
#   .\Run-Utf8Gate.ps1 -SourceRoot ..\..\work\src\Source -OutDir C:\build\utf8

param(
  [string]$SourceRoot,
  [string]$OutDir,
  [string]$Dcc32 = 'C:\Program Files (x86)\Borland\Delphi6\Bin\dcc32.exe',
  [string]$Brcc32 = 'C:\Program Files (x86)\Borland\Delphi6\Bin\brcc32.exe'
)

$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$repoRoot = Split-Path -Parent (Split-Path -Parent $here)
if (-not $SourceRoot) { $SourceRoot = Join-Path $repoRoot 'work\src\Source' }
if (-not $OutDir) { $OutDir = Join-Path $repoRoot '_build\utf8' }

foreach ($p in @($SourceRoot, $Dcc32, $Brcc32)) {
  if (-not (Test-Path -LiteralPath $p)) { throw "Missing: $p" }
}
if (-not (Test-Path -LiteralPath $OutDir)) { New-Item -ItemType Directory -Path $OutDir -Force | Out-Null }
$OutDir = (Resolve-Path -LiteralPath $OutDir).Path

$srcDirs = (Get-ChildItem -LiteralPath $SourceRoot -Recurse -Directory |
  Select-Object -ExpandProperty FullName) -join ';'

# --- manifest resource ----------------------------------------------------
$res = Join-Path $OutDir 'utf8.res'
Push-Location $here
try {
  $log = & $Brcc32 -fo"$res" (Join-Path $here 'utf8.rc') 2>&1 | Out-String
} finally { Pop-Location }
if (-not (Test-Path -LiteralPath $res)) { Write-Output $log; throw 'brcc32 failed' }

function Build([string]$name, [string]$define) {
  $dir = Join-Path $OutDir $name
  if (Test-Path -LiteralPath $dir) { Remove-Item -LiteralPath $dir -Recurse -Force }
  New-Item -ItemType Directory -Path $dir -Force | Out-Null
  # the resource is found through -R; the unit sources through -U/-I
  $args = @('-Q', '-B', "-E$dir", "-N$dir", "-R$OutDir;$here", "-U$srcDirs", "-I$srcDirs")
  if ($define) { $args += "-D$define" }
  $args += (Join-Path $here 'Utf8ModeTest.dpr')
  Push-Location $dir
  try { $log = & $Dcc32 @args 2>&1 | Out-String; $code = $LASTEXITCODE }
  finally { Pop-Location }
  $exe = Join-Path $dir 'Utf8ModeTest.exe'
  if (-not (Test-Path -LiteralPath $exe)) { Write-Output $log; throw "build failed: $name" }
  return $exe
}

function Run([string]$exe) {
  $out = & $exe 2>&1 | ForEach-Object { $_.ToString() }
  return [pscustomobject]@{ ExitCode = $LASTEXITCODE; Lines = @($out) }
}

function Parse([object]$run) {
  $r = [ordered]@{ Info = @{}; Results = @(); Summary = '' }
  foreach ($line in $run.Lines) {
    if ($line -match '^INFO\|([^|]+)\|(.*)$') { $r.Info[$matches[1]] = $matches[2]; continue }
    if ($line -match '^RESULT\|([^|]+)\|(PASS|FAIL)\|(.*)$') {
      $r.Results += [pscustomobject]@{ Name = $matches[1]; Passed = $matches[2] -eq 'PASS'; Detail = $matches[3] }
      continue
    }
    if ($line -match '^SUMMARY\|(.*)$') { $r.Summary = $matches[1] }
  }
  return $r
}

$utf8Exe = Build 'manifest' 'WITHMANIFEST'
$legacyExe = Build 'legacy' ''

$utf8 = Parse (Run $utf8Exe)
$legacy = Parse (Run $legacyExe)

function Show([string]$title, [object]$r) {
  Write-Output "=== $title ==="
  foreach ($k in $r.Info.Keys) { Write-Output ("  {0,-24} {1}" -f $k, $r.Info[$k]) }
  foreach ($x in $r.Results) {
    Write-Output ("  {0,-24} {1}  {2}" -f $x.Name, $(if ($x.Passed) { 'PASS' } else { 'FAIL' }), $x.Detail)
  }
  Write-Output ("  summary: " + $r.Summary)
  Write-Output ''
}

Show 'UTF-8 manifest' $utf8
Show 'legacy (no manifest)' $legacy

$failed = @($utf8.Results | Where-Object { -not $_.Passed }) +
          @($legacy.Results | Where-Object { -not $_.Passed }) +
          @($utf8.Results | Measure-Object | Where-Object { $_.Count -eq 0 } | ForEach-Object { [pscustomobject]@{ Name = 'utf8-ran-no-tests' } }) +
          @($legacy.Results | Measure-Object | Where-Object { $_.Count -eq 0 } | ForEach-Object { [pscustomobject]@{ Name = 'legacy-ran-no-tests' } })

Write-Output ("utf8: {0} checks, legacy: {1} checks, failures: {2}" -f
  $utf8.Results.Count, $legacy.Results.Count, $failed.Count)
if ($utf8.Summary -ne 'PASS') { Write-Output 'the UTF-8 run did not report PASS'; $failed += [pscustomobject]@{ Name = 'utf8-summary' } }
if ($legacy.Summary -ne 'PASS') { Write-Output 'the legacy run did not report PASS'; $failed += [pscustomobject]@{ Name = 'legacy-summary' } }

if (@($failed).Count -gt 0) { exit 1 }
exit 0
