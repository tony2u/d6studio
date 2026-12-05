# Build-D6Build.ps1
#
# Builds d6build.exe (source\d6build.dpr) with Delphi 6's dcc32 against the
# rebuilt packages of the port - as Build-Ide.ps1 builds the IDE.
#
# What it takes from where:
#
#   <CompiledDir>\{rtl,vcl,dbrtl,vcldb,vclx}\<pkg>.dcp   the rebuilt compile-time
#                                                       packages (Build-RtlPackages.ps1)
#   <ExtraDir>\<unit>.dcu                                the units no package holds
#                                                       (Build-ExtraUnits.ps1)
#
# Example:
#   .\Build-D6Build.ps1 -CompiledDir C:\build\d6all-1661 -ExtraDir C:\build\extra-1661 `
#     -OutDir C:\build\d6build-1661

param(
  [string]$Delphi = 'C:\Program Files (x86)\Borland\Delphi6',
  [Parameter(Mandatory = $true)][string]$CompiledDir,
  [Parameter(Mandatory = $true)][string]$ExtraDir,
  [string]$OutDir,
  [string]$SourceDir,
  [string]$Project,
  [string[]]$ExtraUnits = @('ShLwApi', 'BCrypt', 'PowrProf', 'UserEnv', 'WinSock2',
    'WtsApi32', 'FastMM4', 'FastMM4Messages', 'ModernMan', 'ModernManUtf8',
    'ActnMan', 'dblookup'),
  [string[]]$Packages = @('rtl', 'vcl', 'dbrtl', 'vcldb', 'vclx')
)

$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
if (-not $SourceDir) { $SourceDir = Join-Path $repoRoot 'source' }
if (-not $OutDir) { $OutDir = Join-Path $repoRoot 'work\d6build' }
if (-not $Project) { $Project = Join-Path $SourceDir 'd6build.dpr' }

$bin = Join-Path $Delphi 'Bin'
$dcc = Join-Path $bin 'dcc32.exe'
$brcc = Join-Path $bin 'brcc32.exe'
foreach ($p in @($dcc, $brcc, $Project)) {
  if (-not (Test-Path -LiteralPath $p)) { throw "Missing: $p" }
}

if (-not (Test-Path -LiteralPath $OutDir)) { New-Item -ItemType Directory -Path $OutDir -Force | Out-Null }
$OutDir = (Resolve-Path -LiteralPath $OutDir).Path

# 1. the package and unit folders the compiler searches
$pkgDir = Join-Path $OutDir '_pkgs'
$unitDir = Join-Path $OutDir '_units'
foreach ($d in $pkgDir, $unitDir) {
  if (Test-Path -LiteralPath $d) { Remove-Item -LiteralPath $d -Recurse -Force }
  New-Item -ItemType Directory -Path $d | Out-Null
}
foreach ($pkg in $Packages) {
  $dcp = Join-Path (Join-Path $CompiledDir $pkg) "$pkg.dcp"
  if (-not (Test-Path -LiteralPath $dcp)) { throw "Missing package: $dcp" }
  Copy-Item -LiteralPath $dcp -Destination $pkgDir
}
foreach ($u in $ExtraUnits) {
  $dcu = Join-Path $ExtraDir "$u.dcu"
  if (-not (Test-Path -LiteralPath $dcu)) { throw "Missing extra unit: $dcu" }
  Copy-Item -LiteralPath $dcu -Destination $unitDir
}

# 2. the resource script -> .res, which the program links (the version and the
#    images of the icon and the dialogs it shares with the IDE)
$rc = Join-Path $SourceDir 'D6StudioRes.rc'
if (-not (Test-Path -LiteralPath $rc)) { throw "Missing: $rc" }
Push-Location (Split-Path -Parent $rc)
try {
  $r = & $brcc $rc 2>&1
  if ($LASTEXITCODE -ne 0) { throw ("brcc32 failed: " + ($r -join ' ')) }
}
finally { Pop-Location }

# 3. compile and link
$dirs = New-Object System.Collections.Generic.List[string]
$dirs.Add($OutDir)
$dirs.Add($SourceDir)
foreach ($d in (Get-ChildItem -LiteralPath $SourceDir -Recurse -Directory)) { $dirs.Add($d.FullName) }
$dirs.Add($pkgDir)
$dirs.Add($unitDir)
$unitPath = ($dirs | Select-Object -Unique) -join ';'

# dcc32 reads a dcc32.cfg from the current folder and from its own: Delphi 6's
# own cfg would put the unpatched Lib on the unit path, whose DCUs then win over
# the packages. The program's `in 'd6build\...pas'` paths are relative to the
# current folder, so the compiler runs in the source folder.
$cfg = Join-Path $SourceDir 'dcc32.cfg'
Get-ChildItem -LiteralPath $SourceDir -Recurse -File -Filter '*.dcu' | Remove-Item -Force
Set-Content -LiteralPath $cfg -Value ('-u"' + (Join-Path $OutDir '_none') + '"') -Encoding ASCII
$resPath = $OutDir + ';' + (Join-Path $SourceDir '..') + ';' + (Join-Path $Delphi 'Lib')
$pkgList = $Packages -join ';'
$dccArgs = @('-B', '-Q', '-GD', "-LU$pkgList",
  "-N$OutDir", "-E$OutDir", "-U$unitPath", "-I$unitPath", "-R$resPath", $Project)

Push-Location $SourceDir
try {
  $log = & $dcc @dccArgs 2>&1 | ForEach-Object { "$_" }
  $code = $LASTEXITCODE
}
finally { Pop-Location; Remove-Item -LiteralPath $cfg -Force -ErrorAction SilentlyContinue }

$errors = @($log | Select-String -Pattern 'Fatal:|Error:' | ForEach-Object { $_.Line })
$exe = Join-Path $OutDir 'd6build.exe'
if ($code -ne 0 -or $errors.Count -gt 0 -or -not (Test-Path -LiteralPath $exe)) {
  $errors | Select-Object -First 25 | ForEach-Object { Write-Output $_ }
  throw ("d6build build failed (exit {0}, {1} errors)" -f $code, $errors.Count)
}
Write-Output ("d6build built: {0} ({1:N0} bytes)" -f $exe, (Get-Item -LiteralPath $exe).Length)
