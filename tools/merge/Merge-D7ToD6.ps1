# Merge-D7ToD6.ps1
#
# Three-way merges every RTL/VCL unit that d7studio patches into the D6 working
# source tree.
#
#   base   = D7Service's original unit   (Delphi7\D7Studio\Backup\Source)
#   ours   = the D6 unit                 (work\src\Source, modified in place)
#   theirs = the modernised D7 unit      (Delphi7\Source)
#
# The result lands in work\src\Source with conflict markers, so each hunk can
# be adjudicated by hand. work\orig\Source holds the untouched D6 files and is
# used to restore a file before re-running.
#
# git merge-file writes the merged file itself and returns the number of
# conflicts as its exit code, which keeps the bytes (and the CRLF endings)
# exactly as merged instead of going through PowerShell text redirection.
#
# Example:
#   .\Merge-D7ToD6.ps1                       # merge everything
#   .\Merge-D7ToD6.ps1 -Only System.pas      # one unit
#   .\Merge-D7ToD6.ps1 -Restore System.pas   # put work\src back to pristine D6

param(
  [string]$D7Backup = 'C:\Program Files (x86)\Borland\Delphi7\D7Studio\Backup\Source',
  [string]$D7Source = 'C:\Program Files (x86)\Borland\Delphi7\Source',
  [string]$D6Orig,
  [string]$D6Work,
  [string[]]$Only = @(),
  # copy the pristine D6 file back over work\src before merging
  [switch]$Restore,
  [string]$ReportPath
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
if (-not $D6Orig) { $D6Orig = Join-Path $repoRoot 'work\orig\Source' }
if (-not $D6Work) { $D6Work = Join-Path $repoRoot 'work\src\Source' }
if (-not $ReportPath) { $ReportPath = Join-Path $repoRoot 'work\merge-report.csv' }

foreach ($p in @($D7Backup, $D7Source, $D6Orig, $D6Work)) {
  if (-not (Test-Path -LiteralPath $p)) { throw "Missing input: $p" }
}

$git = (Get-Command git -ErrorAction Stop).Source

$files = Get-ChildItem -LiteralPath $D7Backup -Recurse -File |
  Sort-Object FullName
if ($Only.Count -gt 0) {
  $files = $files | Where-Object { $Only -contains $_.Name }
}
if (@($files).Count -eq 0) { throw 'Nothing selected' }

$rows = New-Object System.Collections.Generic.List[object]

foreach ($f in $files) {
  $rel = $f.FullName.Substring($D7Backup.Length).TrimStart('\')
  $base = $f.FullName
  $theirs = Join-Path $D7Source $rel
  $ours = Join-Path $D6Work $rel
  $pristine = Join-Path $D6Orig $rel

  if (-not (Test-Path -LiteralPath $theirs)) { throw "No modernised D7 file for $rel" }
  if (-not (Test-Path -LiteralPath $pristine)) {
    $rows.Add([pscustomobject]@{ Unit = $rel; Status = 'no-d6-source'; Conflicts = 0; Bytes = 0 })
    continue
  }

  $parent = Split-Path -Parent $ours
  if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }

  if ($Restore -or -not (Test-Path -LiteralPath $ours)) {
    Copy-Item -LiteralPath $pristine -Destination $ours -Force
    if ($Restore) {
      $rows.Add([pscustomobject]@{ Unit = $rel; Status = 'restored'; Conflicts = 0; Bytes = (Get-Item $ours).Length })
      continue
    }
  }

  # git merge-file rewrites 'ours' in place; exit code = number of conflicts
  & $git merge-file --diff3 `
    -L 'D6' -L 'D7 (original)' -L 'd7studio' `
    $ours $base $theirs 2>&1 | Out-Null
  $code = $LASTEXITCODE

  if ($code -lt 0 -or $code -gt 1000) {
    $rows.Add([pscustomobject]@{ Unit = $rel; Status = 'error(' + $code + ')'; Conflicts = 0; Bytes = 0 })
    continue
  }

  $status = if ($code -eq 0) { 'clean' } else { 'conflict' }
  $rows.Add([pscustomobject]@{
      Unit      = $rel
      Status    = $status
      Conflicts = $code
      Bytes     = (Get-Item $ours).Length
    })
}

$rows | Sort-Object Unit | Format-Table Unit, Status, Conflicts, Bytes -AutoSize |
  Out-String -Width 100 | Write-Output

$rows | Export-Csv -LiteralPath $ReportPath -Encoding UTF8

$conflicted = @($rows | Where-Object { $_.Conflicts -gt 0 } | Sort-Object Conflicts -Descending)
$total = ($conflicted | Measure-Object Conflicts -Sum).Sum
Write-Output ("units: {0}  clean: {1}  with conflicts: {2}  hunks: {3}" -f `
  $rows.Count,
  @($rows | Where-Object Status -EQ 'clean').Count,
  $conflicted.Count,
  [int]$total)
Write-Output ("report: " + $ReportPath)

if ($conflicted.Count -gt 0) {
  Write-Output ''
  foreach ($c in $conflicted) { Write-Output ("  {0,-28} {1,2} hunk(s)" -f $c.Unit, $c.Conflicts) }
  exit 1
}
