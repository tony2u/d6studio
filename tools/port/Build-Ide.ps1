# Build-Ide.ps1
#
# Builds D6 Studio (the IDE) against a patched Delphi 6.
#
# What it takes from where:
#
#   <CompiledDir>\{rtl,vcl,dbrtl,vcldb,vclx}\<pkg>.dcp   the patched compile-time
#                                                       packages (Build-RtlPackages.ps1)
#   <Delphi>\Lib\designide.dcp                          Borland's design packages
#   <ExtraDir>\<unit>.dcu                               the units no package holds
#                                                       (Build-ExtraUnits.ps1)
#
# The build must use run-time packages: designide60.bpl is loaded at start-up and
# shares the RTL/VCL with the program - a program that linked them statically
# would have its own System besides designide's (two memory managers).
#
# dcc32 (Delphi 6) prefers a unit's .dcu over a package when both are on the
# unit path, so the unit path holds the .dcp files and only those .dcu files
# that belong to no package: Lib itself must stay off it.
#
# The program's resources: D6Studio.dpr links D6Studio.res (in the repository)
# and D6StudioRes.res, which brcc32 makes from D6StudioRes.rc first.
#
# Example:
#   .\Build-Ide.ps1 -Delphi C:\build\replay6\D6 -CompiledDir C:\build\d6all-09 `
#       -ExtraDir C:\build\extra-rel -OutDir C:\build\ide

param(
  [Parameter(Mandatory = $true)][string]$Delphi,
  [Parameter(Mandatory = $true)][string]$CompiledDir,
  [Parameter(Mandatory = $true)][string]$ExtraDir,
  [Parameter(Mandatory = $true)][string]$OutDir,
  [string]$SourceDir,
  [string]$Project,
  # the units no package holds that the IDE uses
  [string[]]$ExtraUnits = @('ShLwApi', 'BCrypt', 'PowrProf', 'UserEnv', 'WinSock2',
    'WtsApi32', 'FastMM4', 'FastMM4Messages', 'ModernMan', 'ModernManUtf8',
    'ActnMan', 'dblookup'),
  [string[]]$Packages = @('rtl', 'vcl', 'dbrtl', 'vcldb', 'vclx'),
  # run cldb32; a .res next to the .rc is fine for dcc32 to find
  [switch]$SkipResources
)

$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
if (-not $SourceDir) { $SourceDir = Join-Path $repoRoot 'source' }
if (-not $Project) { $Project = Join-Path $SourceDir 'D6Studio.dpr' }

$d6Bin = Join-Path $Delphi 'Bin'
$dcc = Join-Path $d6Bin 'dcc32.exe'
$brcc = Join-Path $d6Bin 'brcc32.exe'
foreach ($p in @($dcc, $Project)) {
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
$designide = Join-Path (Join-Path $Delphi 'Lib') 'designide.dcp'
if (-not (Test-Path -LiteralPath $designide)) { throw "Missing: $designide" }
Copy-Item -LiteralPath $designide -Destination $pkgDir
foreach ($u in $ExtraUnits) {
  $dcu = Join-Path $ExtraDir "$u.dcu"
  if (-not (Test-Path -LiteralPath $dcu)) { throw "Missing extra unit: $dcu" }
  Copy-Item -LiteralPath $dcu -Destination $unitDir
}

# 2. the resource script -> .res, which the compiler links
if (-not $SkipResources) {
  $rc = Join-Path $SourceDir 'D6StudioRes.rc'
  if (-not (Test-Path -LiteralPath $rc)) { throw "Missing: $rc" }
  Push-Location (Split-Path -Parent $rc)
  try {
    $r = & $brcc $rc 2>&1
    if ($LASTEXITCODE -ne 0) { throw ("brcc32 failed: " + ($r -join ' ')) }
  }
  finally { Pop-Location }
}

# 3. compile and link
$dirs = New-Object System.Collections.Generic.List[string]
$dirs.Add($OutDir)
$dirs.Add($SourceDir)
foreach ($d in (Get-ChildItem -LiteralPath $SourceDir -Recurse -Directory)) { $dirs.Add($d.FullName) }
$dirs.Add($pkgDir)
$dirs.Add($unitDir)
$unitPath = ($dirs | Select-Object -Unique) -join ';'

# dcc32 reads a dcc32.cfg from the current folder and from its own: Delphi 6's
# own cfg would put the *unpatched* Lib on the unit path, whose DCUs then win
# over the packages. The program's `in 'ide\...pas'` paths are relative to the
# current folder, not to the .dpr, so the compiler runs in the source folder
# where it also reads the cfg.
$cfg = Join-Path $SourceDir 'dcc32.cfg'
# DCUs that an earlier per-unit compile left beside the sources would be taken
# for up-to-date and linked instead of what this build compiles
Get-ChildItem -LiteralPath $SourceDir -Recurse -File -Filter '*.dcu' |
  Remove-Item -Force
Set-Content -LiteralPath $cfg -Value ('-u"' + (Join-Path $OutDir '_none') + '"') -Encoding ASCII

$resPath = $OutDir + ';' + (Join-Path $SourceDir '..') + ';' + (Join-Path $Delphi 'Lib')
$pkgList = ($Packages + 'designide') -join ';'
$dccArgs = @('-B', '-Q', '-GD', "-LU$pkgList",
  "-N$OutDir", "-E$OutDir", "-U$unitPath", "-I$unitPath", "-R$resPath", $Project)

Push-Location $SourceDir
try {
  $log = & $dcc @dccArgs 2>&1 | ForEach-Object { "$_" }
  $code = $LASTEXITCODE
}
finally { Pop-Location; Remove-Item -LiteralPath $cfg -Force -ErrorAction SilentlyContinue }

$errors = @($log | Select-String -Pattern 'Fatal:|Error:' | ForEach-Object { $_.Line })
$exe = Join-Path $OutDir ([IO.Path]::GetFileNameWithoutExtension($Project) + '.exe')
if ($code -ne 0 -or $errors.Count -gt 0 -or -not (Test-Path -LiteralPath $exe)) {
  $errors | Select-Object -First 15 | ForEach-Object { Write-Output $_ }
  throw ("IDE build failed (exit {0})" -f $code)
}

Write-Output ("IDE built: {0} ({1:N0} bytes)" -f $exe, (Get-Item -LiteralPath $exe).Length)

# 4. the files the program needs beside it: the packages it links (the loader finds
#    a package in the EXE's folder before the PATH, where Delphi 6's - and C++
#    Builder 6's, which ship the same names - older packages sit), the compiler's
#    memory manager DLL and the editor's DLLs. A missing one does not fail the
#    start: the loader silently takes another copy from the PATH.
$copied = @()
foreach ($pkg in $Packages) {
  $bpl = Join-Path (Join-Path $CompiledDir $pkg) ($pkg + '60.bpl')
  if (-not (Test-Path -LiteralPath $bpl)) { throw "Missing run-time package: $bpl" }
  Copy-Item -LiteralPath $bpl -Destination $OutDir -Force
  $copied += (Split-Path -Leaf $bpl)
}
foreach ($name in 'designide60.bpl', 'borlndmm.dll') {
  $src = Join-Path $d6Bin $name
  if (-not (Test-Path -LiteralPath $src)) { throw "Missing: $src" }
  Copy-Item -LiteralPath $src -Destination $OutDir -Force
  $copied += $name
}
foreach ($name in 'Scintilla.dll', 'Lexilla.dll') {
  $src = Join-Path (Join-Path $repoRoot 'scintilla') $name
  if (Test-Path -LiteralPath $src) {
    Copy-Item -LiteralPath $src -Destination $OutDir -Force
    $copied += $name
  }
}
# borlndmm.dll is Delphi 6's own, unless the extra units were built against another
$extraMm = Join-Path $ExtraDir 'borlndmm.dll'
if (Test-Path -LiteralPath $extraMm) { Copy-Item -LiteralPath $extraMm -Destination $OutDir -Force }

Write-Output ("  beside it: " + ($copied -join ', '))
