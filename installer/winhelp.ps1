<#
  Puts the WinHelp viewer's files where Windows has them, or gives Windows' own back (Setup's
  uninstaller). The files in the Windows folder are Windows Resource Protection's: Setup cannot
  overwrite them as it is, so one that cannot be copied gets its ownership taken, Administrators
  full control, the copy made, and its owner set back to TrustedInstaller.

  D6Studio.iss extracts this beside the viewer and runs it for the files whose copy failed (and,
  uninstalling, for the backup of the files that were there). Writes nothing but
  "winhelp.ps1: done" when every file was written.

  Usage:  powershell -File winhelp.ps1 -Win <Windows folder> -Sys <32-bit system folder>
            -Targets "winhlp32.exe|en-US\winhlp32.exe.mui|..." -Source <folder>
            [-Backup <folder>]
#>
param(
  [Parameter(Mandatory = $true)][string]$Win,
  [Parameter(Mandatory = $true)][string]$Sys,
  [Parameter(Mandatory = $true)][string]$Targets,
  [string]$Source = '',
  [string]$Backup = ''
)
$ErrorActionPreference = 'Stop'

$trustedInstaller = '*S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464'
$administrators = '*S-1-5-32-544'

function TargetOf([string]$Rel) {
  if ($Rel -match '(?i)\.dll$' -or [IO.Path]::GetFileName($Rel) -ieq 'ftsrch.dll.mui') {
    return Join-Path $Sys $Rel
  }
  Join-Path $Win $Rel
}

function WriteWithOwnership([string]$From, [string]$To) {
  try {
    Copy-Item -LiteralPath $From -Destination $To -Force -ErrorAction Stop
    return
  }
  catch { }
  & takeown.exe /f $To *> $null
  & icacls.exe $To /grant "${administrators}:F" *> $null
  Copy-Item -LiteralPath $From -Destination $To -Force -ErrorAction Stop
}

$failed = New-Object System.Collections.Generic.List[string]
foreach ($rel in $Targets.Split('|')) {
  if (-not $rel) { continue }
  $from = if ($Backup) { Join-Path $Backup $rel } else { Join-Path $Source $rel }
  if (-not (Test-Path -LiteralPath $from -PathType Leaf)) { continue }
  $to = TargetOf $rel
  try {
    WriteWithOwnership $from $to
  }
  catch {
    $failed.Add($rel)
    continue
  }
  & icacls.exe $to /setowner $trustedInstaller *> $null
  try {
    if ((Get-FileHash -LiteralPath $from -Algorithm SHA256).Hash -ne
        (Get-FileHash -LiteralPath $to -Algorithm SHA256).Hash) {
      $failed.Add($rel)
    }
  }
  catch { $failed.Add($rel) }
}
if ($failed.Count) {
  $failed -join '|'
  exit 1
}
'winhelp.ps1: done'
