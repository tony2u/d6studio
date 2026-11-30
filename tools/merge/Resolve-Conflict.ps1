# Resolve-Conflict.ps1
#
# Settles one conflict hunk produced by Merge-D7ToD6.ps1 by keeping the D6
# side, the d7studio side, or both (D6 first).
#
#   <<<<<<< D6          <- ours
#   ...                 (kept by -Take D6 and -Take Both)
#   ||||||| D7 (original)
#   ...                 (base, dropped either way)
#   =======
#   ...                 (kept by -Take D7 and -Take Both)
#   >>>>>>> d7studio
#
# Files are round-tripped through Latin-1 so every byte outside the hunk is
# preserved exactly (a few D6 units carry 8-bit characters), and line endings
# are not touched.
#
# Example:
#   .\Resolve-Conflict.ps1 -File Rtl\Sys\System.pas -Hunk 1 -Take Both
#   .\Resolve-Conflict.ps1 -File Rtl\Sys\System.pas -Hunk 2 -Take D7
#   .\Resolve-Conflict.ps1 -File Vcl\Menus.pas -Hunk 1 -Take Both -DryRun

param(
  [Parameter(Mandatory = $true)][string]$File,
  [Parameter(Mandatory = $true)][int]$Hunk,
  [Parameter(Mandatory = $true)][ValidateSet('D6', 'D7', 'Both')][string]$Take,
  [string]$Root,
  [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
if (-not $Root) { $Root = Join-Path $repoRoot 'work\src\Source' }

$path = if ([IO.Path]::IsPathRooted($File)) { $File } else { Join-Path $Root $File }
if (-not (Test-Path -LiteralPath $path)) { throw "Missing $path" }

$latin1 = [Text.Encoding]::GetEncoding(28591)
$text = $latin1.GetString([IO.File]::ReadAllBytes($path))
# split on LF, keep the CR of CRLF at the end of each line
$lines = New-Object System.Collections.Generic.List[string]
$text.Split("`n") | ForEach-Object { $lines.Add($_) }
$hadFinalLf = $text.EndsWith("`n")
if ($hadFinalLf) { $lines.RemoveAt($lines.Count - 1) }

# locate the requested hunk
$found = 0
$start = -1
for ($i = 0; $i -lt $lines.Count; $i++) {
  if ($lines[$i] -match '^<<<<<<< ') {
    $found++
    if ($found -eq $Hunk) { $start = $i; break }
  }
}
if ($start -lt 0) {
  $total = @($lines | Where-Object { $_ -match '^<<<<<<< ' }).Count
  throw "No hunk $Hunk in $File (file has $total)"
}

$sep = -1; $bsep = -1; $end = -1
for ($i = $start + 1; $i -lt $lines.Count; $i++) {
  if ($bsep -lt 0 -and $lines[$i] -match '^\|{7} ') { $bsep = $i; continue }
  if ($lines[$i] -match '^=======\r?$') { $sep = $i; continue }
  if ($lines[$i] -match '^>>>>>>> ') { $end = $i; break }
}
if ($sep -lt 0 -or $end -lt 0) { throw "Malformed conflict at line $($start+1) of $File" }

$oursEnd = if ($bsep -ge 0) { $bsep } else { $sep }
# a side can be empty; PowerShell's range operator would then count backwards
# and pick up the marker lines
$ours = if ($oursEnd - 1 -ge $start + 1) { @($lines[($start + 1)..($oursEnd - 1)]) } else { @() }
$theirs = if ($end - 1 -ge $sep + 1) { @($lines[($sep + 1)..($end - 1)]) } else { @() }

# a conflict marker inside either side means the hunk was parsed wrong (this
# happened with a miscounted '|||||||' pattern): refuse to write a broken file
$bad = @($ours + $theirs | Where-Object { $_ -match '^(\<{7}|={7}|>{7}|\|{7})' })
if ($bad.Count -gt 0) { throw "Refusing to resolve $File hunk ${Hunk}: marker inside a side" }

$pick = @(switch ($Take) {
  'D6' { $ours }
  'D7' { $theirs }
  'Both' { @($ours) + @($theirs) }
})

$new = New-Object System.Collections.Generic.List[string]
$new.AddRange([string[]]$lines.GetRange(0, $start))
$new.AddRange([string[]]$pick)
if ($end + 1 -lt $lines.Count) { $new.AddRange([string[]]$lines.GetRange($end + 1, $lines.Count - $end - 1)) }

Write-Output ("$File hunk ${Hunk}: take $Take  (D6 $($ours.Count) -> D7 $($theirs.Count) lines, result $($pick.Count) lines)")
if ($DryRun) {
  Write-Output '--- result ---'
  $pick | ForEach-Object { $_ -replace "`r$", '' }
  exit 0
}

$out = [string]::Join("`n", $new.ToArray())
if ($hadFinalLf) { $out += "`n" }
[IO.File]::WriteAllBytes($path, $latin1.GetBytes($out))
Write-Output "written: $path"
