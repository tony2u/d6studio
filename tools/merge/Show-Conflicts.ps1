# Show-Conflicts.ps1
#
# Lists the conflict hunks left in the working source tree after
# Merge-D7ToD6.ps1, with the size of each side and its first line. Full hunks
# can be huge (d7studio adds whole API sections), so this gives an inventory
# first; use -Show <file> -Hunk <n> to dump one hunk.
#
# Example:
#   .\Show-Conflicts.ps1
#   .\Show-Conflicts.ps1 -Show Rtl\Win\ShlObj.pas -Hunk 1 -MaxLines 40

param(
  [string]$Root,
  [string]$Show,
  [int]$Hunk = 0,
  [int]$MaxLines = 400,
  [int]$BriefLen = 70
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
if (-not $Root) { $Root = Join-Path $repoRoot 'work\src\Source' }
if (-not (Test-Path -LiteralPath $Root)) { throw "Missing $Root" }

function Get-Hunks([string]$path) {
  $lines = Get-Content -LiteralPath $path
  $result = New-Object System.Collections.Generic.List[object]
  $i = 0
  while ($i -lt $lines.Count) {
    if ($lines[$i] -match '^<<<<<<< ') {
      $start = $i
      $end = $i
      while ($end -lt $lines.Count -and $lines[$end] -notmatch '^>>>>>>> ') { $end++ }
      $sep = $start
      while ($sep -lt $end -and $lines[$sep] -notmatch '^=======$') { $sep++ }
      $bsep = $start
      while ($bsep -lt $end -and $lines[$bsep] -notmatch '^\|\|\|\|\|\|\| ') { $bsep++ }
      $hasBase = $bsep -lt $sep
      # <<<<<<< ours | ||||||| base | ======= | >>>>>>> theirs
      $d6Lines = $bsep - $start - 1
      $baseLines = if ($hasBase) { $sep - $bsep - 1 } else { 0 }
      $d7Lines = $end - $sep - 1
      $result.Add([pscustomobject]@{
          Start    = $start + 1
          End      = $end + 1
          D6       = $d6Lines
          Base     = $baseLines
          D7       = $d7Lines
          D6First  = if ($d6Lines -gt 0) { Get-Brief $lines[$start + 1] } else { '' }
          D7First  = if ($d7Lines -gt 0) { Get-Brief $lines[$sep + 1] } else { '' }
        })
      $i = $end + 1
    }
    else { $i++ }
  }
  return , $result
}

function Get-Brief($s) {
  if ($null -eq $s) { return '' }
  $s = $s.Trim()
  if ($s.Length -gt $BriefLen) { return $s.Substring(0, $BriefLen) + '...' }
  return $s
}

if ($Show) {
  $path = Join-Path $Root $Show
  if (-not (Test-Path -LiteralPath $path)) { throw "Missing $path" }
  $hunks = Get-Hunks $path
  if ($hunks.Count -eq 0) { Write-Output "$Show : no conflicts"; exit 0 }
  $lines = Get-Content -LiteralPath $path
  $sel = if ($Hunk -gt 0) { $hunks[$Hunk - 1] } else { $hunks[0] }
  if (-not $sel) { throw "No hunk $Hunk in $Show (has $($hunks.Count))" }
  Write-Output "=== $Show hunk $(if($Hunk -gt 0){$Hunk}else{1}) of $($hunks.Count) lines $($sel.Start)-$($sel.End) ==="
  $from = $sel.Start - 1
  $to = [Math]::Min($sel.End - 1, $from + $MaxLines - 1)
  for ($i = $from; $i -le $to; $i++) { $lines[$i] }
  if ($to -lt $sel.End - 1) { Write-Output "... ($($sel.End - 1 - $to) more lines)" }
  exit 0
}

$rows = New-Object System.Collections.Generic.List[object]
Get-ChildItem -LiteralPath $Root -Recurse -File |
  Where-Object { $_.Extension -in '.pas', '.inc', '.dpr' } |
  Sort-Object FullName |
  ForEach-Object {
    $rel = $_.FullName.Substring($Root.Length).TrimStart('\')
    $h = Get-Hunks $_.FullName
    $n = 0
    foreach ($x in $h) {
      $n++
      $rows.Add([pscustomobject]@{
          Unit = $rel; Hunk = $n; At = $x.Start
          D6 = $x.D6; Base = $x.Base; D7 = $x.D7
          D6First = $x.D6First; D7First = $x.D7First
        })
    }
  }

if ($rows.Count -eq 0) { Write-Output 'No conflicts in the tree.'; exit 0 }

$rows | Format-Table Unit, Hunk, At, D6, Base, D7, D6First, D7First -AutoSize -Wrap |
  Out-String -Width 200 | Write-Output
Write-Output ("files: {0}  hunks: {1}" -f @($rows | Select-Object -ExpandProperty Unit -Unique).Count, $rows.Count)
