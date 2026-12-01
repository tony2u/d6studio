# Build-RtlPackages.ps1
#
# Rebuilds the Delphi 6 runtime packages from the installed RTL/VCL source and
# compares the result against Borland's binaries.
#
# Delphi 6 ships no .dpk for rtl/vcl/dbrtl/vcldb/vclx and keeps the runtime
# BPLs in Windows\System32 (SysWOW64) instead of Bin, so the unit lists here
# are reconstructed from the packages' own metadata (PkgInfoProbe.dpr) and the
# packages are compiled in dependency order.
#
# Example:
#   .\Build-RtlPackages.ps1 -OutDir C:\build\d6rtl

param(
  [Parameter(Mandatory = $true)][string]$OutDir,
  [string]$SourceRoot = 'C:\Program Files (x86)\Borland\Delphi6\Source',
  [string]$UnitsFile,
  [string]$Dcc32 = 'C:\Program Files (x86)\Borland\Delphi6\Bin\dcc32.exe',
  [string]$Tdump = 'C:\Program Files (x86)\Borland\Delphi7\Bin\tdump.exe',
  [string[]]$Packages = @('rtl', 'vcl', 'dbrtl', 'vcldb', 'vclx'),
  # the runtime packages are installed here, not in Bin
  [string[]]$RuntimeBplDirs = @("$env:WINDIR\SysWOW64", "$env:WINDIR\System32"),
  # VCL units pull their bitmaps from Lib\*.res (Controls.res, Buttons.res, ...)
  # VCL units pull their bitmaps from Lib\*.res (Controls.res, Buttons.res, ...)
  [string[]]$ResourceDirs,
  [string[]]$Defines = @(),
  # units added on top of what Borland's package metadata lists
  # (see tools/pkg/extra-units.txt)
  [string]$ExtraUnitsFile,
  [switch]$SkipExportCompare
)

$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
if (-not $UnitsFile) { $UnitsFile = Join-Path $repoRoot 'tests\spikes\s6\packages.txt' }
if (-not (Test-Path -LiteralPath $UnitsFile)) { throw "Missing unit metadata: $UnitsFile" }

$gen = Join-Path $PSScriptRoot 'New-DpkFromBpl.ps1'
if (-not (Test-Path -LiteralPath $gen)) { throw "Missing generator: $gen" }

if (-not $ExtraUnitsFile) { $ExtraUnitsFile = Join-Path $PSScriptRoot 'extra-units.txt' }
$extraByPkg = @{}
if (Test-Path -LiteralPath $ExtraUnitsFile) {
  foreach ($line in (Get-Content -LiteralPath $ExtraUnitsFile)) {
    $t = $line.Trim()
    if (-not $t -or $t.StartsWith('#')) { continue }
    $p = $t.Split('|')
    if ($p.Count -lt 2) { throw "Bad line in ${ExtraUnitsFile}: $line" }
    if (-not $extraByPkg.ContainsKey($p[0])) {
      $extraByPkg[$p[0]] = New-Object System.Collections.Generic.List[string]
    }
    $extraByPkg[$p[0]].Add($p[1])
  }
}

function Find-RuntimeBpl([string]$pkg) {
  $fileName = "$pkg" + '60.bpl'
  foreach ($d in $RuntimeBplDirs) {
    $p = Join-Path $d $fileName
    if (Test-Path -LiteralPath $p) { return (Resolve-Path -LiteralPath $p).Path }
  }
  throw "Cannot find $fileName in: $($RuntimeBplDirs -join ', ')"
}

function Get-Exports([string]$bpl) {
  if (-not (Test-Path -LiteralPath $Tdump)) { throw "tdump not found: $Tdump" }
  $raw = & $Tdump -q -ee $bpl 2>$null
  $set = New-Object System.Collections.Generic.List[string]
  foreach ($line in $raw) {
    if ($line -match "EXPORT ord:\d+='(.+)'") { $set.Add($matches[1]) }
  }
  return , $set
}

if (-not (Test-Path -LiteralPath $OutDir)) { New-Item -ItemType Directory -Path $OutDir -Force | Out-Null }
$OutDir = (Resolve-Path -LiteralPath $OutDir).Path

# all source directories, for -U (interface units of the packages themselves)
$srcDirs = Get-ChildItem -LiteralPath $SourceRoot -Recurse -Directory |
  Select-Object -ExpandProperty FullName

# nothing compiled in the source tree: such a .dcu is in the unit path, and the
# packages would link it instead of compiling the unit, silently (dcc32 writes
# one next to System.pas when it compiles SysConst/Types for -Y, for instance).
$stray = @(Get-ChildItem -LiteralPath $SourceRoot -Recurse -Include *.dcu, *.dcp, *.bpl -File |
  Select-Object -ExpandProperty FullName)
if ($stray.Count -gt 0) {
  throw ("Compiled files in the source tree (they would be linked instead of the sources):`n  " +
    (($stray | Select-Object -First 10) -join "`n  "))
}

$defines = @()
if ($Defines.Count -gt 0) { $defines = @('-D' + ($Defines -join ';')) }

# System.pas has to be compiled first, on its own: dcc32 refuses a unit named
# System unless -Y says "this file *is* System" (and with -Y set, other units do
# not compile). Its System.dcu then goes in front of every unit path, which is
# how the packages below pick it up instead of <root>\Lib\System.dcu - the
# patched System.pas carries FastMM4 (getmem.inc), so it must not be skipped.
# SysInit, which System.pas is compiled with, lands in the same directory.
$stageDir = Join-Path $OutDir '_system'
if (Test-Path -LiteralPath $stageDir) { Remove-Item -LiteralPath $stageDir -Recurse -Force }
New-Item -ItemType Directory -Path $stageDir -Force | Out-Null
$systemPas = $null
foreach ($d in $srcDirs) {
  $c = Join-Path $d 'System.pas'
  if (Test-Path -LiteralPath $c -PathType Leaf) { $systemPas = Get-Item -LiteralPath $c; break }
}
if (-not $systemPas) { throw "System.pas not found under $SourceRoot" }
$stagePath = ($srcDirs -join ';')
Write-Output "=== compiling System (stage: $stageDir) ==="
Push-Location $stageDir
try {
  $stageLog = & $Dcc32 -B -Q -Y "-N$stageDir" "-U$stagePath" "-I$stagePath" $systemPas.FullName 2>&1 | Out-String
  $stageExit = $LASTEXITCODE
}
finally { Pop-Location }
if ($stageExit -ne 0 -or -not (Test-Path -LiteralPath (Join-Path $stageDir 'System.dcu'))) {
  Write-Output ($stageLog -split "`r?`n" | Select-Object -Last 20)
  throw 'System.pas did not compile'
}

if ($ResourceDirs.Count -eq 0) { $ResourceDirs = @(Join-Path (Split-Path -Parent $SourceRoot) 'Lib') }
$resPath = ($ResourceDirs | Where-Object { Test-Path -LiteralPath $_ } | ForEach-Object { (Resolve-Path -LiteralPath $_).Path }) -join ';'
if (-not $resPath) { throw 'No resource directory found: ' + ($ResourceDirs -join ', ') }

$summary = New-Object System.Collections.Generic.List[object]

foreach ($pkg in $Packages) {
  $pkgDir = Join-Path $OutDir $pkg
  if (-not (Test-Path -LiteralPath $pkgDir)) { New-Item -ItemType Directory -Path $pkgDir -Force | Out-Null }
  $dpk = Join-Path $pkgDir "$pkg.dpk"
  $bpl = Find-RuntimeBpl $pkg

  $genArgs = @{
    Name        = $pkg
    Bpl         = $bpl
    UnitsFile   = $UnitsFile
    SourceRoot  = $SourceRoot
    OutFile     = $dpk
  }
  if ($extraByPkg.ContainsKey($pkg)) { $genArgs.ExtraUnits = $extraByPkg[$pkg].ToArray() }
  & $gen @genArgs | Out-Null

  # out dirs first so a package's dependencies resolve to the .dcp we just
  # built, then the source tree for the units listed in 'contains'. All the
  # package dirs that exist are used, not just the ones in -Packages: building
  # vcl alone must still resolve 'requires rtl' to our rtl.dcp, never to
  # <root>\Lib\rtl60.dcp (whose units predate this fork's changes).
  $builtDirs = @()
  foreach ($p in @('rtl', 'vcl', 'dbrtl', 'vcldb', 'vclx')) {
    $d = Join-Path $OutDir $p
    if (Test-Path -LiteralPath $d) { $builtDirs += $d }
  }
  if ($pkg -ne 'rtl' -and -not (Test-Path -LiteralPath (Join-Path $OutDir 'rtl\rtl.dcp'))) {
    throw "No rtl.dcp in $OutDir - build rtl into this OutDir first (-Packages rtl)"
  }
  $unitPath = (@($stageDir) + $builtDirs + $srcDirs) -join ';'

  $dccArgs = @('-B', '-Q', '-Z', "-E$pkgDir", "-N$pkgDir", "-O$pkgDir", "-I$unitPath", "-U$unitPath", "-R$resPath")
  $dccArgs += $defines
  $dccArgs += $dpk

  Write-Output "=== building $pkg ($([System.IO.Path]::GetFileName($dpk))) ==="
  # Delphi 6's dcc32 writes <dpk name>.bpl and <package name>.dcp into the
  # *current directory* and ignores -E for both, so build from the package dir.
  Push-Location $pkgDir
  try {
    $log = & $Dcc32 @dccArgs 2>&1 | Out-String
    $dccExit = $LASTEXITCODE
  }
  finally {
    Pop-Location
  }

  $errors = @($log -split "`r?`n" | Where-Object { $_ -match ': (Error|Fatal): ' })
  $outputBpl = Join-Path $pkgDir "$pkg`60.bpl"

  $entry = [pscustomobject]@{
    Package   = $pkg
    Built     = (Test-Path -LiteralPath $outputBpl)
    ExitCode  = $dccExit
    Errors    = $errors.Count
    Missing   = $null
    Extra     = $null
    ExportOK  = $null
  }

  if ($errors.Count -gt 0 -or $dccExit -ne 0) {
    Write-Output (($log -split "`r?`n" | Select-Object -Last 15) -join "`n")
  }

  if ($entry.Built -and -not $SkipExportCompare) {
    $orig = Get-Exports $bpl
    $new = Get-Exports $outputBpl
    $diff = Compare-Object -ReferenceObject $orig -DifferenceObject $new
    $missing = @($diff | Where-Object SideIndicator -eq '<=' | Select-Object -ExpandProperty InputObject)
    $extra = @($diff | Where-Object SideIndicator -eq '=>' | Select-Object -ExpandProperty InputObject)
    $entry.Missing = $missing.Count
    $entry.Extra = $extra.Count
    if ($missing.Count -gt 0) {
      Set-Content -LiteralPath (Join-Path $OutDir "$pkg-missing-exports.txt") `
        -Value ($missing | Sort-Object) -Encoding utf8
    }
    if ($extra.Count -gt 0) {
      Set-Content -LiteralPath (Join-Path $OutDir "$pkg-extra-exports.txt") `
        -Value ($extra | Sort-Object) -Encoding utf8
    }
    Write-Output ("    exports: orig={0} new={1} missing={2} extra={3}" -f $orig.Count, $new.Count, $missing.Count, $extra.Count)

    # Accepted differences, one per line in export-baseline\<pkg>.txt:
    # "-<name>" for a Borland export the rebuild does not have, "+<name>" for
    # one it adds. Only those are allowed - any other difference fails the
    # build, so a new unit or a changed declaration cannot slip through.
    $baselineFile = Join-Path $PSScriptRoot "export-baseline\$pkg.txt"
    $allowedMissing = @()
    $allowedExtra = @()
    if (Test-Path -LiteralPath $baselineFile) {
      foreach ($line in (Get-Content -LiteralPath $baselineFile)) {
        $t = $line.Trim()
        if (-not $t -or $t.StartsWith(';')) { continue }
        if ($t.StartsWith('-')) { $allowedMissing += $t.Substring(1) }
        elseif ($t.StartsWith('+')) { $allowedExtra += $t.Substring(1) }
        else { throw "Bad line in ${baselineFile}: $line" }
      }
    }
    $unexpected = @()
    $unexpected += @($missing | Where-Object { $allowedMissing -notcontains $_ } | ForEach-Object { "-$_" })
    $unexpected += @($extra | Where-Object { $allowedExtra -notcontains $_ } | ForEach-Object { "+$_" })
    $noLongerMissing = @($allowedMissing | Where-Object { $missing -notcontains $_ })
    $noLongerExtra = @($allowedExtra | Where-Object { $extra -notcontains $_ })
    $entry.ExportOK = ($unexpected.Count -eq 0)
    if ($unexpected.Count -gt 0) {
      Set-Content -LiteralPath (Join-Path $OutDir "$pkg-unexpected-exports.txt") `
        -Value ($unexpected | Sort-Object) -Encoding utf8
      Write-Output ("    UNEXPECTED export differences ({0}); see {1}-unexpected-exports.txt" -f $unexpected.Count, $pkg)
      $unexpected | Sort-Object | Select-Object -First 10 | ForEach-Object { Write-Output "      $_" }
    }
    if ($noLongerMissing.Count -gt 0) {
      Write-Output ("    note: {0} symbol(s) the baseline lists as missing are back" -f $noLongerMissing.Count)
    }
    if ($noLongerExtra.Count -gt 0) {
      Write-Output ("    note: {0} symbol(s) the baseline lists as extra are gone" -f $noLongerExtra.Count)
    }
  }

  $summary.Add($entry)
}

Write-Output ''
$summary | Format-Table Package, Built, ExitCode, Errors, Missing, Extra, ExportOK -AutoSize | Out-String -Width 80

$failed = @($summary | Where-Object { -not $_.Built -or $_.Errors -gt 0 -or $_.ExitCode -ne 0 -or $_.ExportOK -eq $false })
if ($failed.Count -gt 0) { exit 1 }
