# Run-LoadGate.ps1
#
# Regression gate for the rebuilt Delphi 6 runtime packages.
#
# Loads every package Borland ships (Delphi6\Bin\*.bpl) twice: once against the
# original runtime packages, once against the rebuilt ones, and reports every
# package that loads with the originals but not with the rebuild. That is the
# invariant that matters - a patched rtl60/vcl60 must still satisfy
# designide60, every dcl*.bpl and third-party packages.
#
# Each package is loaded in its own process so a crashing package cannot take
# the run down and so registration side effects cannot interact. Every run
# writes its own log (LoadPkgs.exe /log=...) under <OutDir>\logs, because a
# hard crash or a loader failure produces no usable console output.
#
# Example:
#   .\Run-LoadGate.ps1 -RebuiltDir C:\build\d6rtl -OutDir C:\build\gate

param(
  [Parameter(Mandatory = $true)][string]$RebuiltDir,
  [Parameter(Mandatory = $true)][string]$OutDir,
  [string]$DelphiBin = 'C:\Program Files (x86)\Borland\Delphi6\Bin',
  [string]$RuntimeBplDir = "$env:WINDIR\SysWOW64",
  [string]$Dcc32 = 'C:\Program Files (x86)\Borland\Delphi6\Bin\dcc32.exe',
  [int]$TimeoutSec = 60,
  # only these packages (leaf names); default is everything in Bin
  [string[]]$Only = @()
)

$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot

# the D6 root, which the child processes see as %DELPHI% (see Invoke-Package)
$delphiRoot = Split-Path -Parent $DelphiBin

function Prepare-Dir([string]$dir, [string[]]$runtimeBpls) {
  if (Test-Path -LiteralPath $dir) { Remove-Item -LiteralPath $dir -Recurse -Force }
  New-Item -ItemType Directory -Path $dir -Force | Out-Null
  Copy-Item "$DelphiBin\*.bpl" $dir -Force
  foreach ($p in $runtimeBpls) { Copy-Item $p $dir -Force }
}

function Invoke-Package {
  param([string]$dir, [string]$exe, [string]$bpl, [string]$logPath)

  if (Test-Path -LiteralPath $logPath) { Remove-Item -LiteralPath $logPath -Force }

  $psi = New-Object System.Diagnostics.ProcessStartInfo
  $psi.FileName = $exe
  $psi.Arguments = '/log="' + $logPath + '" "' + $bpl + '"'
  $psi.WorkingDirectory = $dir
  $psi.UseShellExecute = $false
  $psi.RedirectStandardOutput = $true
  $psi.RedirectStandardError = $true
  $psi.CreateNoWindow = $true
  # dclite60 (ITE) resolves %DELPHI%\Bin while it registers and puts up a modal
  # "not a valid translator" dialog when DELPHI is missing, which would look
  # like a hang. The IDE sets DELPHI; the gate has to do it too.
  $psi.EnvironmentVariables['DELPHI'] = $delphiRoot

  $sw = [Diagnostics.Stopwatch]::StartNew()
  $proc = [System.Diagnostics.Process]::Start($psi)
  $timedOut = -not $proc.WaitForExit($TimeoutSec * 1000)
  if ($timedOut) {
    try { $proc.Kill() } catch { }
    try { $proc.WaitForExit(5000) | Out-Null } catch { }
  }
  $sw.Stop()

  $stdout = ''
  try { $stdout = $proc.StandardOutput.ReadToEnd() + $proc.StandardError.ReadToEnd() } catch { }

  $exitCode = if ($timedOut) { -1 } else { $proc.ExitCode }
  $log = ''
  if (Test-Path -LiteralPath $logPath) { $log = Get-Content -LiteralPath $logPath -Raw }

  $notes = ''
  if (-not $log) {
    if ($timedOut) { $notes = 'timed out and wrote no log' }
    elseif ($exitCode -ne 0) {
      $notes = 'died before writing a log (missing rtl60.bpl/vcl60.bpl next to the exe?)'
    }
  }
  if ($timedOut) { $notes = 'TIMEOUT after ' + [int]($sw.Elapsed.TotalSeconds) + 's' }

  $status = if ($timedOut) { 'TIMEOUT' } elseif ($exitCode -eq 0) { 'OK' } else { 'FAIL' }

  return [pscustomobject]@{
    Status     = $status
    ExitCode   = $exitCode
    DurationMs = [int]$sw.Elapsed.TotalMilliseconds
    StdOut     = $stdout
    Log        = $log
    Notes      = $notes
  }
}

# the interesting log line: the failure itself, stripped of its timestamp
function Get-KeyLine([string]$log) {
  if (-not $log) { return '' }
  $lines = $log -split "`r?`n" | Where-Object { $_.Trim() -ne '' }
  $fail = $lines |
    Where-Object { $_ -match '\bFAIL\b|TIMEOUT|module could not be found|not be loaded' } |
    Select-Object -First 1
  if (-not $fail) { $fail = ($lines | Select-Object -Last 2) -join ' | ' }
  return (($fail -replace '^\d{4}-\d\d-\d\d \d\d:\d\d:\d\d\.\d{3}\s*', '') -replace '\s+', ' ')
}

# --- output layout --------------------------------------------------------
$logsDir = Join-Path $OutDir 'logs'
foreach ($d in @($OutDir, $logsDir)) {
  if (-not (Test-Path -LiteralPath $d)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
}

# --- build the host -------------------------------------------------------
$work = Join-Path $OutDir 'host'
if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force }
New-Item -ItemType Directory -Path $work -Force | Out-Null

# compile from a clean directory: dcc32 resolves units/packages against the
# current directory first, so a stray .dcp nearby changes the result
Push-Location $work
try {
  $buildLog = & $Dcc32 -Q '-LUrtl;vcl' "-E$work" "-N$work" "-U$work" `
    (Join-Path $here 'LoadPkgs.dpr') 2>&1 | Out-String
}
finally {
  Pop-Location
}
$hostExe = Join-Path $work 'LoadPkgs.exe'
if (-not (Test-Path -LiteralPath $hostExe)) {
  Write-Output $buildLog
  throw "Failed to build $hostExe"
}

# --- package list ---------------------------------------------------------
$names = Get-ChildItem "$DelphiBin\*.bpl" | Select-Object -ExpandProperty Name | Sort-Object
if ($Only.Count -gt 0) { $names = $names | Where-Object { $Only -contains $_ } }
if (@($names).Count -eq 0) { throw 'No packages selected' }

# --- baseline: Borland's own runtime packages -----------------------------
$baseDir = Join-Path $OutDir 'baseline'
$runtime = @('rtl', 'vcl', 'dbrtl', 'vcldb', 'vclx') |
  ForEach-Object { Join-Path $RuntimeBplDir "$_`60.bpl" }
Prepare-Dir $baseDir $runtime

# --- candidate: the rebuilt ones -----------------------------------------
# Only the packages that were actually rebuilt are replaced; the rest stay
# Borland's. That makes the gate usable after every step (an rtl-only rebuild
# still gets exercised through Borland's vcl60, dbrtl60, ...).
$newDir = Join-Path $OutDir 'rebuilt'
$rebuilt = @(Get-ChildItem (Join-Path $RebuiltDir '*\*60.bpl') |
  Select-Object -ExpandProperty FullName)
if ($rebuilt.Count -eq 0) { throw "No rebuilt BPLs under $RebuiltDir" }
$remaining = @($runtime | Where-Object {
    $name = [IO.Path]::GetFileName($_)
    -not ($rebuilt | Where-Object { [IO.Path]::GetFileName($_) -eq $name })
  })
Prepare-Dir $newDir ($remaining + $rebuilt)

Write-Output "host: $hostExe"
Write-Output ("baseline runtime: " + (($runtime | ForEach-Object { [IO.Path]::GetFileName($_) }) -join ', '))
Write-Output ("rebuilt runtime:  " + (($rebuilt | ForEach-Object { [IO.Path]::GetFileName($_) }) -join ', '))
if ($remaining.Count -gt 0) {
  Write-Output ("from Borland:     " + (($remaining | ForEach-Object { [IO.Path]::GetFileName($_) }) -join ', '))
}
Write-Output ("logs:             " + $logsDir)
Write-Output ''

$rows = New-Object System.Collections.Generic.List[object]
foreach ($n in $names) {
  $a = Invoke-Package $baseDir $hostExe $n (Join-Path $logsDir "base-$n.log")
  $b = Invoke-Package $newDir $hostExe $n (Join-Path $logsDir "new-$n.log")

  $verdict =
    if ($a.Status -eq 'OK' -and $b.Status -eq 'OK') { 'same-ok' }
    elseif ($a.Status -ne 'OK' -and $b.Status -ne 'OK') { 'same-fail' }
    elseif ($a.Status -eq 'OK') { 'REGRESSION' }
    else { 'improved' }

  $rows.Add([pscustomobject]@{
      Package    = $n
      Baseline   = $a.Status
      Rebuilt    = $b.Status
      Verdict    = $verdict
      BaseMs     = $a.DurationMs
      NewMs      = $b.DurationMs
      Detail     = $(if ($verdict -eq 'REGRESSION' -or $verdict -eq 'improved') {
                       (($b.Notes + ' ' + (Get-KeyLine $b.Log)).Trim())
                     } elseif ($verdict -eq 'same-fail') {
                       (Get-KeyLine $b.Log)
                     } else { '' })
    })
}

$rows | Select-Object Package, Baseline, Rebuilt, Verdict, NewMs |
  Format-Table -AutoSize | Out-String -Width 90 | Write-Output

$rows | Export-Csv -LiteralPath (Join-Path $OutDir 'load-gate.csv') -Encoding UTF8

$regressions = @($rows | Where-Object Verdict -EQ 'REGRESSION')
Write-Output ("packages: {0}  same-ok: {1}  same-fail: {2}  regressions: {3}" -f `
  $rows.Count,
  @($rows | Where-Object Verdict -EQ 'same-ok').Count,
  @($rows | Where-Object Verdict -EQ 'same-fail').Count,
  $regressions.Count)

if ($regressions.Count -gt 0) {
  Write-Output ''
  Write-Output 'regressions:'
  foreach ($r in $regressions) { Write-Output ("  {0}: {1}" -f $r.Package, $r.Detail) }
  exit 1
}
