# Build-RemoteDebugger.ps1
#
# Builds D6 Studio Remote Debugger, the agent another computer runs: the 32-bit
# one (D6RemoteDebugger.exe) with Delphi 6's dcc32 and the 64-bit one
# (D6RemoteDebugger64.exe) with RAD Studio's dcc64, from the same sources.
#
# What it takes from where:
#
#   <CompiledDir>\{rtl,vcl,dbrtl,vcldb,vclx}\<unit>.dcu   the modernized RTL/VCL
#   <CompiledDir>\_system\System.dcu                     ditto (SysInit beside it)
#   <ExtraDir>\<unit>.dcu                                the units no package holds
#   <ExtraDir>\*.dll                                     borlndmm, FastMM's
#   <Delphi>\Bin\brcc32.exe                              the agent's icon resource
#   <Delphi>\Lib                                         the VCL's .res files
#   <Modern64Dir>                                        the modernized units dcc64
#                                                        compiles for a Win64 agent
#   <Dcc64>                                              RAD Studio's 64-bit compiler
#
# The 64-bit agent is not identical to a Win64 build of the IDE: it links RAD
# Studio's RTL/VCL statically and only the units RAD Studio lacks come from the
# modernization (Utf8Mode, WindowsEx, WinSock2 ...), compiled here for Win64.
#
# The .dpr's `in '..\xyz\Unit.pas'` paths are relative to the current folder,
# not to the .dpr: dcc32 and dcc64 run in source\remote.
#
# Example:
#   .\Build-RemoteDebugger.ps1 -CompiledDir C:\build\d6pkg-180 -ExtraDir C:\build\d6extra-180-rel `
#     -OutDir C:\build\d6agent-180

param(
  [string]$Delphi = 'C:\Program Files (x86)\Borland\Delphi6',
  [Parameter(Mandatory = $true)][string]$CompiledDir,
  [Parameter(Mandatory = $true)][string]$ExtraDir,
  # RAD Studio's dcc64.exe; default: the newest installed RAD Studio's
  [string]$Dcc64,
  [Parameter(Mandatory = $true)][string]$OutDir,
  [string]$SourceDir,
  # the modernized units a Win64 agent compiles (Rtl\Win\..., Vcl\...)
  [string]$Modern64Dir,
  [switch]$Skip64
)

$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
if (-not $SourceDir) { $SourceDir = Join-Path $repoRoot 'source' }
if (-not $Modern64Dir) { $Modern64Dir = Join-Path $repoRoot 'work\src\Source' }
$remote = Join-Path $SourceDir 'remote'
$dcc = Join-Path $Delphi 'Bin\dcc32.exe'
$brcc = Join-Path $Delphi 'Bin\brcc32.exe'
foreach ($p in @($dcc, $brcc, $remote)) {
  if (-not (Test-Path -LiteralPath $p)) { throw "Missing: $p" }
}
if (-not (Test-Path -LiteralPath (Join-Path $CompiledDir '_system\System.dcu'))) {
  throw "No System.dcu in $CompiledDir\_system - run Build-RtlPackages.ps1 into this directory first"
}

if (-not (Test-Path -LiteralPath $OutDir)) { New-Item -ItemType Directory -Path $OutDir -Force | Out-Null }
$OutDir = (Resolve-Path -LiteralPath $OutDir).Path

# the agent's icon resource, which the .dpr links by name
if (-not $SkipResources) {
  Push-Location $remote
  try {
    $r = & $brcc 'D6RemoteDebuggerRes.rc' 2>&1
    if ($LASTEXITCODE -ne 0) { throw ("brcc32 failed: " + ($r -join ' ')) }
  }
  finally { Pop-Location }
}

# the source folders the units live in
$srcDirs = @($SourceDir, (Join-Path $SourceDir 'remote'), (Join-Path $SourceDir 'runtime'),
  (Join-Path $SourceDir 'debugger'), (Join-Path $SourceDir 'ide'), (Join-Path $SourceDir 'codeinsight'),
  (Join-Path $SourceDir 'editor'), (Join-Path $SourceDir 'designer'), (Join-Path $SourceDir 'import')) |
  Where-Object { Test-Path -LiteralPath $_ }

# ---------------- the 32-bit agent ----------------
$pkgDirs = @((Join-Path $CompiledDir '_system')) + @('rtl', 'vcl', 'dbrtl', 'vcldb', 'vclx' |
  ForEach-Object { Join-Path $CompiledDir $_ }) + @($ExtraDir)
foreach ($d in $pkgDirs) {
  if (-not (Test-Path -LiteralPath $d)) { throw "Missing unit folder: $d" }
}
$unitPath = (($pkgDirs + $srcDirs) | Select-Object -Unique) -join ';'
$resPath = (($srcDirs + @((Join-Path $repoRoot 'work\res\Lib'), (Join-Path $Delphi 'Lib'))) |
  Where-Object { Test-Path -LiteralPath $_ }) -join ';'

if (-not (Test-Path -LiteralPath (Join-Path $OutDir 'dcu'))) {
  New-Item -ItemType Directory (Join-Path $OutDir 'dcu') -Force | Out-Null
}
Push-Location $remote
try {
  $log32 = & $dcc -B -Q "-E$OutDir" "-N$(Join-Path $OutDir 'dcu')" "-U$unitPath" "-I$unitPath" `
    "-R$resPath" 'D6RemoteDebugger.dpr' 2>&1 | ForEach-Object { "$_" }
  $code32 = $LASTEXITCODE
}
finally { Pop-Location }
$exe32 = Join-Path $OutDir 'D6RemoteDebugger.exe'
if ($code32 -ne 0 -or -not (Test-Path -LiteralPath $exe32)) {
  $log32 | Select-String -Pattern 'Fatal:|Error:' | Select-Object -First 15 | ForEach-Object { Write-Output $_.Line }
  throw ("D6RemoteDebugger.exe build failed (exit {0})" -f $code32)
}
Write-Output ("D6RemoteDebugger.exe built: {0:N0} bytes" -f (Get-Item -LiteralPath $exe32).Length)

if ($Skip64) { return }

# ---------------- the 64-bit agent ----------------
if (-not $Dcc64) {
  $best = ''
  foreach ($root in 'HKCU:', 'HKLM:') {
    $key = if ($root -eq 'HKLM:') { 'HKLM:\SOFTWARE\WOW6432Node\Embarcadero\BDS' } else { 'HKCU:\SOFTWARE\Embarcadero\BDS' }
    if (-not (Test-Path -LiteralPath $key)) { continue }
    foreach ($k in (Get-ChildItem -LiteralPath $key -ErrorAction SilentlyContinue)) {
      $dir = $null
      try { $dir = (Get-ItemProperty -LiteralPath $k.PSPath -ErrorAction Stop).RootDir } catch { }
      if (-not $dir) { continue }
      $exe = Join-Path $dir 'bin\dcc64.exe'
      if (-not (Test-Path -LiteralPath $exe)) { continue }
      $ver = [int]($k.PSChildName.Split('.')[0])
      if ($null -eq $script:bestVer -or $ver -gt $script:bestVer) { $script:bestVer = $ver; $best = $exe }
    }
  }
  if (-not $best) { throw "No RAD Studio with dcc64.exe (Delphi XE2 or later) is installed" }
  $Dcc64 = $best
}
$radRoot = Split-Path -Parent (Split-Path -Parent $Dcc64)

# the modernized units dcc64 compiles, in a folder of their own: RAD Studio's
# RTL/VCL must not be shadowed by the modernization's copies of Borland's units
$modern64 = Join-Path $OutDir 'win64units'
if (Test-Path -LiteralPath $modern64) { Remove-Item -LiteralPath $modern64 -Recurse -Force }
New-Item -ItemType Directory $modern64 | Out-Null
$modernFiles = @('Rtl\Win\Utf8Mode.pas', 'Rtl\Win\WindowsEx.pas', 'Rtl\Win\WinSock2.pas',
  'Rtl\Win\BCrypt.pas', 'Rtl\Win\PowrProf.pas', 'Rtl\Win\Nsapi.pas', 'Rtl\Win\DwmApi.pas',
  'Rtl\Win\ShellScaling.pas', 'Rtl\Win\ShLwApi.pas', 'Rtl\Win\UserEnv.pas', 'Rtl\Win\WtsApi32.pas',
  'Vcl\ModernMan.pas', 'Vcl\ModernManUtf8.pas', 'Rtl\Sys\FastMM4.pas', 'Rtl\Sys\FastMM4Messages.pas')
foreach ($rel in $modernFiles) {
  $p = Join-Path $Modern64Dir $rel
  if (Test-Path -LiteralPath $p) { Copy-Item -LiteralPath $p -Destination $modern64 -Force }
  else { Write-Output ("  (no $rel)") }
}

$path64 = @((Join-Path $radRoot 'lib\win64\release'), (Join-Path $radRoot 'Imports'), $modern64) + $srcDirs
$unitPath64 = ($path64 | Select-Object -Unique) -join ';'
$resPath64 = ($srcDirs + @((Join-Path $repoRoot 'work\res\Lib'))) -join ';'
$dcu64 = Join-Path $OutDir 'dcu64'
if (-not (Test-Path -LiteralPath $dcu64)) { New-Item -ItemType Directory $dcu64 -Force | Out-Null }

Push-Location $remote
try {
  $log64 = & $Dcc64 -B -Q --no-config "-E$OutDir" "-NU$dcu64" "-U$unitPath64" "-I$unitPath64" `
    "-R$resPath64" '-NSVcl;Winapi;System;System.Win;Data;Xml;Soap;Web' 'D6RemoteDebugger64.dpr' 2>&1 |
    ForEach-Object { "$_" }
  $code64 = $LASTEXITCODE
}
finally { Pop-Location }
$exe64 = Join-Path $OutDir 'D6RemoteDebugger64.exe'
if ($code64 -ne 0 -or -not (Test-Path -LiteralPath $exe64)) {
  $log64 | Select-String -Pattern 'Fatal:|Error:' | Select-Object -First 15 | ForEach-Object { Write-Output $_.Line }
  throw ("D6RemoteDebugger64.exe build failed (exit {0})" -f $code64)
}
Write-Output ("D6RemoteDebugger64.exe built: {0:N0} bytes" -f (Get-Item -LiteralPath $exe64).Length)

# the 64-bit FullDebugMode DLL of FastMM4, which a Win64 program's heap
# snapshots need: from the same source as the 32-bit one, in a folder of its
# own so that no Borland unit shadows RAD Studio's SysUtils
$fdm = Join-Path $OutDir 'fastmm64'
if (Test-Path -LiteralPath $fdm) { Remove-Item -LiteralPath $fdm -Recurse -Force }
New-Item -ItemType Directory $fdm | Out-Null
foreach ($n in 'FastMM_FullDebugMode.dpr', 'FastMM_FullDebugMode.res') {
  $p = Join-Path $Modern64Dir ('Rtl\Sys\' + $n)
  if (Test-Path -LiteralPath $p) { Copy-Item -LiteralPath $p -Destination $fdm -Force }
}
Push-Location $fdm
try {
  $logD = & $Dcc64 -B -Q --no-config "-E$OutDir" "-NU$dcu64" "-U$(Join-Path $radRoot 'lib\win64\release')" `
    "-I$(Join-Path $radRoot 'lib\win64\release')" '-NSSystem;Winapi;System.Win' 'FastMM_FullDebugMode.dpr' 2>&1 |
    ForEach-Object { "$_" }
  $codeD = $LASTEXITCODE
}
finally { Pop-Location }
$dll64 = Join-Path $OutDir 'FastMM_FullDebugMode64.dll'
if ($codeD -eq 0 -and (Test-Path -LiteralPath $dll64)) {
  Write-Output ("FastMM_FullDebugMode64.dll built: {0:N0} bytes" -f (Get-Item -LiteralPath $dll64).Length)
  # the patch ships it beside the 32-bit one
  Copy-Item -LiteralPath $dll64 -Destination (Join-Path $ExtraDir 'FastMM_FullDebugMode64.dll') -Force
}
else {
  $logD | Select-String -Pattern 'Fatal:|Error:' | Select-Object -First 15 | ForEach-Object { Write-Output $_.Line }
  throw ("FastMM_FullDebugMode64.dll build failed (exit {0})" -f $codeD)
}
