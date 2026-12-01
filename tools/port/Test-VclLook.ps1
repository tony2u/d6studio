# Test-VclLook.ps1
#
# Builds tests\uitest\uilook.dpr against a VCL and takes a picture of what it draws. The same
# source built three ways says what the patch changes in a program's look:
#
#   .\Test-VclLook.ps1 -Name borland -UnitDir 'C:\Program Files (x86)\Borland\Delphi6\Lib'
#   .\Test-VclLook.ps1 -Name patched -UnitDir C:\build\d6all-10\vcl -BplDir C:\build\d6all-10\vcl
#   .\Test-VclLook.ps1 -Name d7 -Dcc32 'C:\Program Files (x86)\Borland\Delphi7\Bin\dcc32.exe' -UnitDir $null
#
# Without -UnitDir, the compiler finds its own Lib (Borland's VCL, or Delphi 7's). With
# -BplDir, the run-time packages are copied beside the program (the patched ones).
#
# Example:
#   .\Test-VclLook.ps1 -Name patched -UnitDir C:\build\d6all-10\vcl -BplDir C:\build\d6all-10\vcl

param(
  [Parameter(Mandatory = $true)][string]$Name,
  [string]$UnitDir,
  [string]$BplDir,
  [string]$OutRoot = 'C:\build\vcllook',
  [string]$Dcc32 = 'C:\Program Files (x86)\Borland\Delphi6\Bin\dcc32.exe',
  [string]$Source,
  # conditional symbols for the compiler (-D): SDBUILD builds against the patched VCL
  [string[]]$Define = @(),
  [switch]$Keep
)

$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
if (-not $Source) { $Source = Join-Path $repoRoot 'tests\uitest\uilook.dpr' }
if (-not (Test-Path -LiteralPath $Source)) { throw "Missing: $Source" }
if (-not (Test-Path -LiteralPath $Dcc32)) { throw "Missing: $Dcc32" }

$outDir = Join-Path $OutRoot $Name
if (Test-Path -LiteralPath $outDir) { Remove-Item -LiteralPath $outDir -Recurse -Force }
New-Item -ItemType Directory -Path $outDir | Out-Null

$unitArg = ''
if ($UnitDir) { $unitArg = '-U"' + $UnitDir + '"' }
# dcc32 resolves the paths in `in '...'` and in {$R ... 'file.rc'} against the current folder,
# not against the .dpr's: the compiler runs in the source's folder
$srcDir = Split-Path -Parent $Source
$srcName = Split-Path -Leaf $Source

# the program's manifest: uilook.rc turns it into uilook.res, which the .dpr links (Delphi 6's
# compiler does not run brcc32 by itself)
$rc = [IO.Path]::ChangeExtension($Source, '.rc')
$brcc = Join-Path (Split-Path -Parent $Dcc32) 'brcc32.exe'
if ((Test-Path -LiteralPath $rc) -and (Test-Path -LiteralPath $brcc)) {
  Push-Location $srcDir
  try { cmd /c ('"' + $brcc + '" -fo"' + [IO.Path]::ChangeExtension($Source, '.res') + '" "' + (Split-Path -Leaf $rc) + '"') | Out-Null } finally { Pop-Location }
}

$defArg = ''
foreach ($d in $Define) { $defArg += ' -D' + $d }
$cmd = '"' + $Dcc32 + '" -B -LUrtl;vcl ' + $unitArg + $defArg + ' -N"' + $outDir + '" -E"' + $outDir + '" "' + $srcName + '"'
Push-Location $srcDir
try { $log = cmd /c $cmd 2>&1 } finally { Pop-Location }
if ($LASTEXITCODE -ne 0) { $log | Select-Object -Last 10; throw "Compile failed ($LASTEXITCODE)" }
$exe = Join-Path $outDir 'uilook.exe'
if (-not (Test-Path -LiteralPath $exe)) { throw "No uilook.exe in $outDir" }

if ($BplDir) {
  Get-ChildItem -LiteralPath $BplDir -Filter *.bpl | Copy-Item -Destination $outDir -Force
  Get-ChildItem -LiteralPath $BplDir -Filter *.dll | Copy-Item -Destination $outDir -Force
}

if (-not ('SdLook' -as [type])) {
  Add-Type -TypeDefinition @'
using System;
using System.Text;
using System.Collections.Generic;
using System.Runtime.InteropServices;
public static class SdLook {
  public delegate bool EnumProc(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc p, IntPtr l);
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetClassNameW(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr hdc, uint f);
  public struct RECT { public int Left, Top, Right, Bottom; }
  public static string ClassOf(IntPtr h) { var c = new StringBuilder(256); GetClassNameW(h, c, 256); return c.ToString(); }
  public static IntPtr Look(uint pid) {
    IntPtr found = IntPtr.Zero;
    EnumWindows((h, l) => { uint p; GetWindowThreadProcessId(h, out p); if (p == pid && IsWindowVisible(h) && ClassOf(h) == "TLookForm") found = h; return true; }, IntPtr.Zero);
    return found;
  }
}
'@
}

Add-Type -AssemblyName System.Drawing

$p = Start-Process -FilePath $exe -WorkingDirectory $outDir -PassThru
$h = [IntPtr]::Zero
for ($i = 0; $i -lt 20 -and $h -eq [IntPtr]::Zero -and -not $p.HasExited; $i++) {
  Start-Sleep -Milliseconds 300
  $h = [SdLook]::Look([uint32]$p.Id)
}
if ($h -eq [IntPtr]::Zero) {
  Write-Output 'no window: the program did not start'
  if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force }
  exit 1
}

Start-Sleep -Milliseconds 2500
$r = New-Object SdLook+RECT
[void][SdLook]::GetWindowRect($h, [ref]$r)
$w = $r.Right - $r.Left; $hh = $r.Bottom - $r.Top
$bmp = New-Object System.Drawing.Bitmap($w, $hh)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$hdc = $g.GetHdc()
try { [void][SdLook]::PrintWindow($h, $hdc, 2) } finally { $g.ReleaseHdc($hdc) }
$shot = Join-Path $OutRoot ('uilook-' + $Name + '.png')
$bmp.Save($shot, [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose(); $g.Dispose()
Write-Output ("shot: " + $shot + " (" + $w + " x " + $hh + ")")
if (-not $Keep) { Stop-Process -Id $p.Id -Force }


