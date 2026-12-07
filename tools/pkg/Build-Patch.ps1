# Build-Patch.ps1
#
# Writes the patch of the modernized RTL/VCL for an installed Delphi 6 with
# Update 2 into patch\Update2, in the form patch\patch.ps1 applies and takes
# back:
#
#   Delta\<path>.delta   what makes the file from Delphi 6's (Windows'
#                        msdelta.dll), for every file the patch replaces
#   New\<path>           a file Delphi 6 does not have
#   manifest.txt         a line per file: delta|<path>|<base SHA-256>|<SHA-256>|<size>
#                        or new|<path>||<SHA-256>|<size>
#
# The files it takes from where:
#
#   System\<name>.bpl     rtl60, vcl60, dbrtl60, vcldb60, vclx60: the five
#                         run-time packages, from Build-RtlPackages.ps1's output.
#                         Delphi 6's installer puts them in the 32-bit system
#                         folder, not in Bin, hence the System\ prefix.
#   Lib\<pkg>.dcp         the same five packages' compile-time packages
#   Lib\<unit>.dcu        the units whose source changed or that are new; the
#                         units of the packages from the package build, the ones
#                         of no package (Build-ExtraUnits.ps1) from its output
#   Lib\Debug\<unit>.dcu  the same units with debug information, from
#                         Build-DebugUnits.ps1's output
#   Lib\*.res             WindowsXP, ModernMan, ModernManUtf8, compiled by
#                         Build-PatchResources.ps1 from .rc files (none of them
#                         Borland's)
#   Bin\borlndmm.dll      the FastMM-based memory manager DLL
#   Bin\FastMM_FullDebugMode.dll
#   Source\**             every Rtl/Vcl source file the modernisation changes
#                         or adds: the units' sources, the .inc files, the
#                         projects and their resources
#
# The patch holds no Borland file: a delta is only the difference, and the
# files under New\ are either written here or taken from the modernisation's
# sources (.rc + .manifest built with brcc32).
#
# Example:
#   .\Build-Patch.ps1
#   .\Build-Patch.ps1 -Check      # verify patch\Update2 against the build, change nothing

param(
  [string]$D6Root = 'C:\Program Files (x86)\Borland\Delphi6',
  [string]$SourceRoot,
  [string]$CompiledDir = 'C:\build\d6all-04',
  [string]$ExtraDir = 'C:\build\extra-rel',
  [string]$DebugDir = 'C:\build\debug-04',
  [string]$ExtraDebugDir = 'C:\build\extra-dbg',
  [string]$OutDir,
  [string]$ResourceDir,
  # units whose sources the patch ships but whose DCUs it does not: Delphi 6
  # has a DCU for them in Lib, yet no package uses them (Ole2 is only in
  # Lib\Delphi2), so nothing links the modernized one
  [string[]]$NoDcu = @('Ole2'),
  [switch]$Check
)

$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
if (-not $SourceRoot) { $SourceRoot = Join-Path $repoRoot 'work\src\Source' }
if (-not $OutDir) { $OutDir = Join-Path $repoRoot 'patch\Update2' }
if (-not $ResourceDir) { $ResourceDir = Join-Path $repoRoot 'work\res\Lib' }

$systemX86 = [Environment]::GetFolderPath('SystemX86')
$d6Bin = Join-Path $D6Root 'Bin'
$d6Lib = Join-Path $D6Root 'Lib'
$d6Source = Join-Path $D6Root 'Source'

foreach ($p in @($D6Root, $SourceRoot, $CompiledDir, $ExtraDir, $DebugDir, $ExtraDebugDir, $ResourceDir)) {
  if (-not (Test-Path -LiteralPath $p)) { throw "Missing input: $p" }
}
$SourceRoot = (Resolve-Path -LiteralPath $SourceRoot).Path
$CompiledDir = (Resolve-Path -LiteralPath $CompiledDir).Path
$ExtraDir = (Resolve-Path -LiteralPath $ExtraDir).Path
$DebugDir = (Resolve-Path -LiteralPath $DebugDir).Path
$ExtraDebugDir = (Resolve-Path -LiteralPath $ExtraDebugDir).Path
$ResourceDir = (Resolve-Path -LiteralPath $ResourceDir).Path

function Get-Sha256([string]$Path) {
  (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

# ---- the entries ----
$entries = New-Object System.Collections.Generic.List[object]
$seen = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)

function Add-Entry([string]$Rel, [string]$Src, [string]$Base) {
  if (-not (Test-Path -LiteralPath $Src -PathType Leaf)) { throw "Missing file for ${Rel}: $Src" }
  if (-not $seen.Add($Rel)) { throw "Two entries for $Rel" }
  if ($Base -and -not (Test-Path -LiteralPath $Base -PathType Leaf)) { $Base = $null }
  $entries.Add([pscustomobject]@{ Rel = $Rel; Src = $Src; Base = $Base })
}

$packages = @('rtl', 'vcl', 'dbrtl', 'vcldb', 'vclx')

# the five run-time packages: in the 32-bit system folder, where Delphi 6's
# installer put them
foreach ($pkg in $packages) {
  $name = "${pkg}60.bpl"
  Add-Entry "System\$name" (Join-Path $CompiledDir "$pkg\$name") (Join-Path $systemX86 $name)
}

# their compile-time packages
foreach ($pkg in $packages) {
  $name = "$pkg.dcp"
  Add-Entry "Lib\$name" (Join-Path $CompiledDir "$pkg\$name") (Join-Path $d6Lib $name)
}

# the DLLs
Add-Entry 'Bin\borlndmm.dll' (Join-Path $ExtraDir 'borlndmm.dll') (Join-Path $d6Bin 'borlndmm.dll')
Add-Entry 'Bin\FastMM_FullDebugMode.dll' (Join-Path $ExtraDir 'FastMM_FullDebugMode.dll') $null
# the 64-bit FullDebugMode: a Win64 program's heap snapshots need it
$fastMM64 = Join-Path $ExtraDir 'FastMM_FullDebugMode64.dll'
if (-not (Test-Path -LiteralPath $fastMM64)) {
  throw ("Missing $fastMM64 - run Build-RemoteDebugger.ps1 (it builds the 64-bit agent and this DLL)")
}
Add-Entry 'Bin\FastMM_FullDebugMode64.dll' $fastMM64 $null

# the resources the units link
foreach ($name in @('WindowsXP', 'ModernMan', 'ModernManUtf8')) {
  Add-Entry "Lib\$name.res" (Join-Path $ResourceDir "$name.res") (Join-Path $d6Lib "$name.res")
}

# ---- the sources: everything of work\src\Source that Delphi 6 does not have
# or has differently, and the units it declares ----
$changed = New-Object System.Collections.Generic.List[object]
foreach ($f in (Get-ChildItem -LiteralPath $SourceRoot -Recurse -File)) {
  $rel = $f.FullName.Substring($SourceRoot.Length + 1)
  if ($f.Extension -in @('.dcu', '.dcp', '.bpl')) {
    throw "Compiled file in the source tree: $($f.FullName)"
  }
  $base = Join-Path $d6Source $rel
  if (-not (Test-Path -LiteralPath $base -PathType Leaf)) { $base = $null }
  elseif ((Get-Sha256 $base) -eq (Get-Sha256 $f.FullName)) { continue }
  $changed.Add([pscustomobject]@{ Rel = $rel; Src = $f.FullName; Base = $base })
}
if ($changed.Count -eq 0) { throw "No changed source under $SourceRoot" }

foreach ($c in $changed) {
  Add-Entry "Source\$($c.Rel)" $c.Src $c.Base
}

$unitNames = @($changed | Where-Object { $_.Rel -like '*.pas' } |
  ForEach-Object { [IO.Path]::GetFileNameWithoutExtension($_.Rel) })
$dupes = @($unitNames | Group-Object | Where-Object Count -gt 1)
if ($dupes.Count) { throw ('The same unit name in two folders: ' + (($dupes | ForEach-Object Name) -join ', ')) }

# where a unit's release DCU is: the package builds, then the extra units
$releaseDirs = @((Join-Path $CompiledDir '_system')) + @($packages | ForEach-Object { Join-Path $CompiledDir $_ }) + @($ExtraDir)
$debugDirs = @($DebugDir, $ExtraDebugDir)

function Find-Dcu([string]$Name, [string[]]$Dirs, [string]$Kind) {
  foreach ($d in $Dirs) {
    $p = Join-Path $d "$Name.dcu"
    if (Test-Path -LiteralPath $p -PathType Leaf) { return $p }
  }
  throw ("No {0} DCU of {1} in: {2}" -f $Kind, $Name, ($Dirs -join ', '))
}

# SysInit is compiled with System (Build-RtlPackages.ps1's -Y stage,
# Build-DebugUnits.ps1's first step): its source does not change, its DCU does
$units = @('SysInit') + $unitNames
foreach ($name in ($units | Select-Object -Unique)) {
  if ($NoDcu -contains $name) { continue }
  Add-Entry "Lib\$name.dcu" (Find-Dcu $name $releaseDirs 'release') (Join-Path $d6Lib "$name.dcu")
  Add-Entry "Lib\Debug\$name.dcu" (Find-Dcu $name $debugDirs 'debug') (Join-Path $d6Lib "Debug\$name.dcu")
}

foreach ($name in $NoDcu) {
  if ($unitNames -contains $name) { Write-Output "no DCU (as configured): $name" }
}

# ---- the manifest ---- begin
function Get-RootRank([string]$Rel) {
  switch -regex ($Rel) {
    '^Bin\\' { return 0 }
    '^Lib\\' { return 1 }
    '^Source\\' { return 2 }
    '^System\\' { return 3 }
  }
  return 9
}

$sorted = @($entries | Sort-Object @{ Expression = { Get-RootRank $_.Rel } }, @{ Expression = { $_.Rel } })

$header = @(
  '; tools\pkg\Build-Patch.ps1, variant Update2: the files of Bin, Lib, Source and the 32-bit'
  '; system folder, a line each - "delta|<path below Delphi 6''s folder>|<SHA-256 of Delphi 6''s file>|<SHA-256>|<size>"'
  '; (Delta\<path>.delta makes the file from Delphi 6''s) or "new|<path>||<SHA-256>|<size>" (New\<path>, a'
  '; file Delphi 6 does not have). System\<name> is the 32-bit system folder''s.'
)

$deltas = @($sorted | Where-Object { $_.Base })
$news = @($sorted | Where-Object { -not $_.Base })

if (-not ('D6xPatchDelta' -as [type])) {
  Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

[StructLayout(LayoutKind.Sequential)]
public struct D6xDeltaInput { public IntPtr lpStart; public UIntPtr uSize; public int Editable; }
[StructLayout(LayoutKind.Sequential)]
public struct D6xFileTime { public uint Low; public uint High; }

public static class D6xPatchDelta {
  [DllImport("msdelta.dll", EntryPoint = "CreateDeltaW", CharSet = CharSet.Unicode, SetLastError = true)]
  public static extern bool CreateDeltaW(long fileTypeSet, long setFlags, long resetFlags,
    string source, string target, string sourceOptions, string targetOptions,
    D6xDeltaInput globalOptions, D6xFileTime targetFileTime, long targetFileType, string delta);

  [DllImport("msdelta.dll", EntryPoint = "ApplyDeltaW", CharSet = CharSet.Unicode, SetLastError = true)]
  public static extern bool ApplyDeltaW(long flags, string source, string delta, string target);
}
'@
}

function New-Delta([string]$Base, [string]$Target, [string]$Delta) {
  $di = New-Object D6xDeltaInput
  $ft = New-Object D6xFileTime
  $ok = [D6xPatchDelta]::CreateDeltaW(1, 0, 0, $Base, $Target, $null, $null, $di, $ft, 0, $Delta)
  if (-not $ok) {
    throw ("CreateDeltaW failed for {0}: {1}" -f $Delta, [Runtime.InteropServices.Marshal]::GetLastWin32Error())
  }
}

# applies a delta to make sure it makes the file (and that the parameters are right)
function Test-Delta([string]$Base, [string]$Delta, [string]$Hash) {
  $made = Join-Path ([IO.Path]::GetTempPath()) ('d6x-delta-' + [guid]::NewGuid().ToString('N'))
  try {
    if (-not [D6xPatchDelta]::ApplyDeltaW(0, $Base, $Delta, $made)) { return $false }
    return (Get-Sha256 $made) -eq $Hash
  }
  finally {
    if (Test-Path -LiteralPath $made) { Remove-Item -LiteralPath $made -Force -ErrorAction SilentlyContinue }
  }
}

# ---- -Check: the patch in OutDir is the one these build outputs make ----
if ($Check) {
  # the script reports with its exit code; -1 is not possible, 0 is not set by
  # a script that just falls through
  $LASTEXITCODE = 0
  & (Join-Path $PSScriptRoot 'Build-PatchResources.ps1') -OutDir $ResourceDir -Check
  if ($LASTEXITCODE -ne 0) { throw 'Build-PatchResources.ps1 reports stale resources' }

  $manifest = Join-Path $OutDir 'manifest.txt'
  if (-not (Test-Path -LiteralPath $manifest -PathType Leaf)) { throw "No patch: $manifest" }

  $problems = New-Object System.Collections.Generic.List[string]
  $want = New-Object System.Collections.Generic.List[string]
  foreach ($e in $sorted) {
    $hash = Get-Sha256 $e.Src
    $size = (Get-Item -LiteralPath $e.Src).Length
    if ($e.Base) {
      $delta = Join-Path $OutDir "Delta\$($e.Rel).delta"
      if (-not (Test-Path -LiteralPath $delta -PathType Leaf)) { $problems.Add("missing  Delta\$($e.Rel).delta"); continue }
      if (-not (Test-Delta $e.Base $delta $hash)) { $problems.Add("stale    Delta\$($e.Rel).delta"); continue }
      $want.Add(('delta|{0}|{1}|{2}|{3}' -f $e.Rel, (Get-Sha256 $e.Base), $hash, $size))
    }
    else {
      $new = Join-Path $OutDir "New\$($e.Rel)"
      if (-not (Test-Path -LiteralPath $new -PathType Leaf)) { $problems.Add("missing  New\$($e.Rel)"); continue }
      if ((Get-Sha256 $new) -ne $hash) { $problems.Add("stale    New\$($e.Rel)"); continue }
      $want.Add(('new|{0}||{1}|{2}' -f $e.Rel, $hash, $size))
    }
  }
  $wantLines = @($header) + $want.ToArray()
  $haveLines = @([IO.File]::ReadAllLines($manifest) | Where-Object { $_.Trim() -and -not $_.StartsWith(';') })
  $wantBody = @($want.ToArray())
  if (($haveLines -join "`n") -ne ($wantBody -join "`n")) { $problems.Add('manifest.txt is not the one these builds make') }

  if ($problems.Count) {
    $problems | Select-Object -First 15 | ForEach-Object { Write-Output $_ }
    if ($problems.Count -gt 15) { Write-Output ("... and {0} more" -f ($problems.Count - 15)) }
    throw 'patch: out of date - run Build-Patch.ps1'
  }
  Write-Output ("patch: up to date ({0} deltas, {1} new files)" -f $deltas.Count, $news.Count)
  exit 0
}

# ---- write ----
$deltaDir = Join-Path $OutDir 'Delta'
$newDir = Join-Path $OutDir 'New'
foreach ($d in $deltaDir, $newDir) {
  if (Test-Path -LiteralPath $d) { Remove-Item -LiteralPath $d -Recurse -Force }
  New-Item -ItemType Directory -Path $d -Force | Out-Null
}

$lines = New-Object System.Collections.Generic.List[string]
$n = 0
foreach ($e in $sorted) {
  $hash = Get-Sha256 $e.Src
  $size = (Get-Item -LiteralPath $e.Src).Length
  if ($e.Base) {
    $delta = Join-Path $deltaDir "$($e.Rel).delta"
    New-Item -ItemType Directory -Force (Split-Path $delta) | Out-Null
    New-Delta $e.Base $e.Src $delta
    if (-not (Test-Delta $e.Base $delta $hash)) { throw "The delta of $($e.Rel) does not make the file" }
    $lines.Add(('delta|{0}|{1}|{2}|{3}' -f $e.Rel, (Get-Sha256 $e.Base), $hash, $size))
  }
  else {
    $new = Join-Path $newDir $e.Rel
    New-Item -ItemType Directory -Force (Split-Path $new) | Out-Null
    Copy-Item -LiteralPath $e.Src -Destination $new -Force
    $lines.Add(('new|{0}||{1}|{2}' -f $e.Rel, $hash, $size))
  }
  $n++
}

$manifestLines = @($header) + $lines.ToArray()
[IO.File]::WriteAllText((Join-Path $OutDir 'manifest.txt'), (($manifestLines -join "`r`n") + "`r`n"), [Text.Encoding]::Default)

Write-Output ''
Write-Output ("patch: {0} file(s) - {1} deltas, {2} new files" -f $n, $deltas.Count, $news.Count)
Write-Output ("  manifest: {0}" -f (Join-Path $OutDir 'manifest.txt'))
