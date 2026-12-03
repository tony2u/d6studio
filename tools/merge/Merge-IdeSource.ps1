# Merge-IdeSource.ps1
#
# Three-way merges d7studio's IDE source (the units under source\, the docs and
# the OTA demo) into D6 Studio's tree. The RTL/VCL units use Merge-D7ToD6.ps1
# instead; this is the same idea for the IDE, which has no patch/backup split:
#
#   base   = d7studio at the previous release   (e.g. d7studio-1.6.0.0)
#   ours   = this repository                    (merged in place)
#   theirs = d7studio at the new release        (e.g. d7studio)
#
# A conflict is left in the file with conflict markers and counted in the
# report; resolve the hunks by hand (or with Resolve-Conflict.ps1).
#
# Line endings: d7studio's working tree is LF, this repository's is CRLF. The
# merge runs on LF copies and the result is written back with the EOL the file
# had in ours, so the merge sees the same lines on both sides and the diff of
# the result stays readable.
#
# Example:
#   .\Merge-IdeSource.ps1 -Base ..\..\..\d7studio-1.6.0.0 -Theirs ..\..\..\d7studio
#   .\Merge-IdeSource.ps1 -Base ..\..\..\d7studio-1.6.0.0 -Theirs ..\..\..\d7studio -Only SdProject.pas
#   .\Merge-IdeSource.ps1 -Base ..\..\..\d7studio-1.6.0.0 -Theirs ..\..\..\d7studio -DryRun

param(
  [Parameter(Mandatory = $true)][string]$Base,
  [Parameter(Mandatory = $true)][string]$Theirs,
  [string]$Ours,
  # relative files or directories to merge
  [string[]]$Paths = @('source', 'demos\ota\OtaDemoTestToDo.pas', 'README.md', 'LICENSE.txt', 'RELEASE-NOTES.md'),
  [string[]]$Extensions = @('.pas', '.dfm', '.inc', '.dpr', '.md', '.txt'),
  # keep the repository's own resources and project options
  [string[]]$Exclude = @('*.dof', '*.res', '*.dcu', '*.dcp', '*.bpl', '*.exe'),
  [string[]]$Only = @(),
  [string]$ReportPath,
  [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
if (-not $Ours) { $Ours = $repoRoot }
if (-not $ReportPath) { $ReportPath = Join-Path $repoRoot 'work\ide-merge-report.csv' }

foreach ($p in @($Base, $Ours, $Theirs)) {
  if (-not (Test-Path -LiteralPath $p)) { throw "Missing input: $p" }
}
$Base = (Resolve-Path -LiteralPath $Base).Path
$Ours = (Resolve-Path -LiteralPath $Ours).Path
$Theirs = (Resolve-Path -LiteralPath $Theirs).Path

$git = (Get-Command git -ErrorAction Stop).Source

function Get-Text([string]$path) {
  # Latin-1 round-trips every byte, so the merge never rewrites characters
  $bytes = [IO.File]::ReadAllBytes($path)
  return [Text.Encoding]::GetEncoding(28591).GetString($bytes)
}

function Set-Text([string]$path, [string]$text) {
  [IO.File]::WriteAllBytes($path, [Text.Encoding]::GetEncoding(28591).GetBytes($text))
}

function Convert-ToLf([string]$text) { return $text.Replace("`r`n", "`n") }

function Convert-ToCrlf([string]$text) {
  $lf = Convert-ToLf $text
  return $lf.Replace("`n", "`r`n")
}

# ---- select the files ----
$files = New-Object System.Collections.Generic.List[string]
foreach ($rel in $Paths) {
  $theirsPath = Join-Path $Theirs $rel
  if (-not (Test-Path -LiteralPath $theirsPath)) { throw "Missing in theirs: $rel" }
  if (Test-Path -LiteralPath $theirsPath -PathType Container) {
    Get-ChildItem -LiteralPath $theirsPath -Recurse -File |
      ForEach-Object { $_.FullName.Substring($Theirs.Length).TrimStart('\') } |
      ForEach-Object {
        $ext = [IO.Path]::GetExtension($_).ToLowerInvariant()
        if ($Extensions -contains $ext) { $files.Add($_) }
      }
  }
  else {
    $files.Add($rel)
  }
}
foreach ($pattern in $Exclude) {
  $files = @($files | Where-Object { -not ($_ -like $pattern) })
}
if ($Only.Count -gt 0) {
  $files = @($files | Where-Object { $Only -contains (Split-Path $_ -Leaf) })
}
$files = @($files | Sort-Object -Unique)
if ($files.Count -eq 0) { throw 'Nothing selected' }

# ---- merge ----
$temp = Join-Path ([IO.Path]::GetTempPath()) ('idesrc-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $temp -Force | Out-Null
$rows = New-Object System.Collections.Generic.List[object]

try {
  foreach ($rel in $files) {
    $baseFile = Join-Path $Base $rel
    $oursFile = Join-Path $Ours $rel
    $theirsFile = Join-Path $Theirs $rel

    if (-not (Test-Path -LiteralPath $baseFile)) {
      $rows.Add([pscustomobject]@{ File = $rel; Status = 'new'; Conflicts = 0; Bytes = 0 })
      if (-not $DryRun) {
        $parent = Split-Path -Parent $oursFile
        if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
        Set-Text $oursFile (Convert-ToCrlf (Get-Text $theirsFile))
      }
      continue
    }
    if (-not (Test-Path -LiteralPath $oursFile)) {
      $rows.Add([pscustomobject]@{ File = $rel; Status = 'no-ours'; Conflicts = 0; Bytes = 0 })
      continue
    }

    $oursText = Get-Text $oursFile
    $oursCrlf = $oursText.Contains("`r`n")
    $merged = Join-Path $temp 'merged.txt'
    Set-Text (Join-Path $temp 'o.txt') (Convert-ToLf $oursText)
    Set-Text (Join-Path $temp 'b.txt') (Convert-ToLf (Get-Text $baseFile))
    Set-Text (Join-Path $temp 't.txt') (Convert-ToLf (Get-Text $theirsFile))

    & $git merge-file -p --diff3 `
      -L 'D6' -L 'D7 (original)' -L 'd7studio' `
      (Join-Path $temp 'o.txt') (Join-Path $temp 'b.txt') (Join-Path $temp 't.txt') > $merged
    $code = $LASTEXITCODE

    $result = Get-Text $merged
    $conflicts = ([regex]::Matches($result, '(?m)^<<<<<<< ')).Count

    if ($DryRun) {
      $rows.Add([pscustomobject]@{ File = $rel; Status = ($(if ($conflicts) { 'conflict' } else { 'clean' }) + ' (dry)'); Conflicts = $conflicts; Bytes = $result.Length })
      continue
    }

    if ($oursCrlf) { $result = Convert-ToCrlf $result }
    Set-Text $oursFile $result
    $rows.Add([pscustomobject]@{
        File      = $rel
        Status    = $(if ($conflicts) { 'conflict' } else { 'clean' })
        Conflicts = $conflicts
        Bytes     = (Get-Item -LiteralPath $oursFile).Length
      })
  }
}
finally {
  Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue
}

$rows | Sort-Object File | Format-Table File, Status, Conflicts, Bytes -AutoSize | Out-String -Width 120 | Write-Output
$rows | Export-Csv -LiteralPath $ReportPath -Encoding UTF8 -NoTypeInformation

$conflicted = @($rows | Where-Object { $_.Conflicts -gt 0 } | Sort-Object Conflicts -Descending)
$total = ($conflicted | Measure-Object Conflicts -Sum).Sum
Write-Output ("files: {0}  clean: {1}  with conflicts: {2}  hunks: {3}" -f `
  $rows.Count,
  @($rows | Where-Object Status -EQ 'clean').Count,
  $conflicted.Count,
  [int]$total)
Write-Output ("report: " + $ReportPath)

if ($conflicted.Count -gt 0) {
  Write-Output ''
  foreach ($c in $conflicted) { Write-Output ("  {0,-40} {1,2} hunk(s)" -f $c.File, $c.Conflicts) }
  exit 1
}
