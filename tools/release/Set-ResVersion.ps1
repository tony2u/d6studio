# Set-ResVersion.ps1
#
# Writes a new version into a Delphi project resource's RT_VERSION: its fixed
# file information (VS_FIXEDFILEINFO) and its version strings. The version text
# must have the same length as the one in the resource (a release of the same
# 1.8.0.x family), so that nothing else in the resource moves.
#
# Usage:
#   .\Set-ResVersion.ps1 -Res ..\..\source\D6Studio.res -Version 1.8.0.2

param(
  [Parameter(Mandatory = $true)][string]$Res,
  [Parameter(Mandatory = $true)][string]$Version
)

$ErrorActionPreference = 'Stop'

$parts = $Version.Split('.')
if ($parts.Count -ne 4) { throw "Not a version: $Version" }
$v = @($parts | ForEach-Object { [int]$_ })
$newMS = ($v[0] -shl 16) -bor $v[1]
$newLS = ($v[2] -shl 16) -bor $v[3]

$Res = [IO.Path]::GetFullPath($Res)
$bytes = [IO.File]::ReadAllBytes($Res)

# find the RT_VERSION entry (type 16)
$p = 0
$dataOff = -1; $dataSize = 0
while ($p + 16 -le $bytes.Length) {
  $size = [BitConverter]::ToUInt32($bytes, $p)
  $header = [BitConverter]::ToUInt32($bytes, $p + 4)
  if ($header -lt 16 -or [int64]$p + $header + $size -gt $bytes.Length) { throw "Invalid resource entry at $p" }
  $q = $p + 8
  $typeWord = [BitConverter]::ToUInt16($bytes, $q); $q += 2
  $typeId = -1
  if ($typeWord -eq 0xFFFF) { $typeId = [BitConverter]::ToUInt16($bytes, $q) }
  if ($typeId -eq 16) { $dataOff = $p + $header; $dataSize = $size; break }
  $p += $header + $size
  if ($size % 4 -ne 0) { $p += 4 - ($size % 4) }
}
if ($dataOff -lt 0) { throw "No RT_VERSION in $Res" }

$d = New-Object byte[] $dataSize
[Array]::Copy($bytes, $dataOff, $d, 0, $dataSize)

# the fixed file information: signature 0xFEEF04BD, then the two versions
$sig = -1
for ($i = 0; $i + 24 -le $d.Length; $i++) {
  if ($d[$i] -eq 0xBD -and $d[$i + 1] -eq 0x04 -and $d[$i + 2] -eq 0xEF -and $d[$i + 3] -eq 0xFE) { $sig = $i; break }
}
if ($sig -lt 0) { throw "No fixed file information in $Res" }
$msOff = $sig + 8
$lsOff = $sig + 12
$pmsOff = $sig + 16
$plsOff = $sig + 20
$oldMS = [BitConverter]::ToUInt32($d, $msOff)
$oldLS = [BitConverter]::ToUInt32($d, $lsOff)
$old = '{0}.{1}.{2}.{3}' -f ($oldMS -shr 16), ($oldMS -band 0xFFFF), ($oldLS -shr 16), ($oldLS -band 0xFFFF)

if ($old.Length -ne $Version.Length) {
  throw "The version in $Res is $old; $Version has another length (the resource would grow)"
}

# the version strings (FileVersion, ProductVersion)
$oldBytes = [Text.Encoding]::Unicode.GetBytes($old)
$newBytes = [Text.Encoding]::Unicode.GetBytes($Version)
$count = 0
for ($i = 0; $i + $oldBytes.Length -le $d.Length; $i++) {
  $same = $true
  for ($k = 0; $k -lt $oldBytes.Length; $k++) {
    if ($d[$i + $k] -ne $oldBytes[$k]) { $same = $false; break }
  }
  if ($same) {
    [Array]::Copy($newBytes, 0, $d, $i, $newBytes.Length)
    $count++
    $i += $oldBytes.Length - 1
  }
}
if ($count -lt 2) { throw "Found $count version string(s) of $old in $Res" }

[Array]::Copy([BitConverter]::GetBytes([uint32]$newMS), 0, $d, $msOff, 4)
[Array]::Copy([BitConverter]::GetBytes([uint32]$newLS), 0, $d, $lsOff, 4)
[Array]::Copy([BitConverter]::GetBytes([uint32]$newMS), 0, $d, $pmsOff, 4)
[Array]::Copy([BitConverter]::GetBytes([uint32]$newLS), 0, $d, $plsOff, 4)

[Array]::Copy($d, 0, $bytes, $dataOff, $dataSize)
[IO.File]::WriteAllBytes($Res, $bytes)
Write-Output ("{0}: {1} -> {2}, {3} version strings" -f $Res, $old, $Version, $count)
