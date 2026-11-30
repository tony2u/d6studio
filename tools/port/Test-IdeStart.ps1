# Test-IdeStart.ps1
#
# Starts a built D6 Studio, dismisses the message boxes it shows at start-up (a design
# package that fails to register says it in one), and reports the windows that are left -
# the main window is the one that matters. With -Shot, the main window is saved as a PNG,
# so that the look can be looked at without a person at the screen.
#
# The process is stopped again unless -Keep. error.log (SdCrashLog, next to the EXE) is
# printed after the windows.
#
# Example:
#   .\Test-IdeStart.ps1 -Dir C:\build\ide -Shot C:\build\ide.png

param(
  [Parameter(Mandatory = $true)][string]$Dir,
  [string[]]$Arguments = @(),
  [int]$Seconds = 20,
  [string]$Shot,
  [switch]$Keep
)

$ErrorActionPreference = 'Stop'

$exe = Join-Path $Dir 'D7Studio.exe'
if (-not (Test-Path -LiteralPath $exe)) { throw "Missing: $exe" }

if (-not ('SdWin' -as [type])) {
  Add-Type -TypeDefinition @'
using System;
using System.Text;
using System.Collections.Generic;
using System.Runtime.InteropServices;
public static class SdWin {
  public delegate bool EnumProc(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc p, IntPtr l);
  [DllImport("user32.dll")] public static extern bool EnumChildWindows(IntPtr h, EnumProc p, IntPtr l);
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowTextW(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetClassNameW(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr h, uint msg, IntPtr w, IntPtr l);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr hdc, uint flags);
  public struct RECT { public int Left, Top, Right, Bottom; }
  public static List<IntPtr> TopLevel(uint pid) {
    var list = new List<IntPtr>();
    EnumWindows((h, l) => { uint p; GetWindowThreadProcessId(h, out p); if (p == pid && IsWindowVisible(h)) list.Add(h); return true; }, IntPtr.Zero);
    return list;
  }
  public static string ClassOf(IntPtr h) { var c = new StringBuilder(256); GetClassNameW(h, c, 256); return c.ToString(); }
  public static string TextOf(IntPtr h) { var t = new StringBuilder(4096); GetWindowTextW(h, t, 4096); return t.ToString(); }
  public static List<IntPtr> Children(IntPtr parent) {
    var list = new List<IntPtr>();
    EnumChildWindows(parent, (h, l) => { list.Add(h); return true; }, IntPtr.Zero);
    return list;
  }
  public static string Describe(IntPtr parent) {
    var sb = new StringBuilder();
    sb.AppendFormat("[{0}] '{1}'", ClassOf(parent), TextOf(parent));
    foreach (var h in Children(parent)) {
      var t = TextOf(h);
      if (t.Length > 0) sb.AppendFormat(" <{0}: {1}>", ClassOf(h), t);
    }
    return sb.ToString();
  }
  // the error box a start-up may show (class #32770) and the IDE's own message form
  public static IntPtr FindDialog(uint pid) {
    foreach (var h in TopLevel(pid)) if (ClassOf(h) == "#32770") return h;
    return IntPtr.Zero;
  }
  public static IntPtr FindMessageForm(uint pid) {
    foreach (var h in TopLevel(pid)) if (ClassOf(h) == "TMessageForm") return h;
    return IntPtr.Zero;
  }
  public static void PressOk(IntPtr dialog) {
    foreach (var c in Children(dialog)) {
      if (ClassOf(c) == "TButton") { SendMessage(c, 0x00F5, IntPtr.Zero, IntPtr.Zero); return; }
    }
    SendMessage(dialog, 0x0010, IntPtr.Zero, IntPtr.Zero); // WM_CLOSE
  }
}
'@
}

Add-Type -AssemblyName System.Drawing

function Save-Shot([IntPtr]$h, [string]$path) {
  $r = New-Object SdWin+RECT
  if (-not [SdWin]::GetWindowRect($h, [ref]$r)) { return $false }
  $w = $r.Right - $r.Left; $hh = $r.Bottom - $r.Top
  if ($w -le 0 -or $hh -le 0) { return $false }
  $bmp = New-Object System.Drawing.Bitmap($w, $hh)
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  try {
    $hdc = $g.GetHdc()
    try { $ok = [SdWin]::PrintWindow($h, $hdc, 2) } finally { $g.ReleaseHdc($hdc) }
    if (-not $ok) { $g.CopyFromScreen($r.Left, $r.Top, 0, 0, (New-Object System.Drawing.Size($w, $hh))) }
  } finally { $g.Dispose() }
  $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
  $bmp.Dispose()
  return $true
}

$log = Join-Path $Dir 'error.log'
Remove-Item -LiteralPath $log -ErrorAction SilentlyContinue

if ($Arguments.Count -gt 0) { $p = Start-Process -FilePath $exe -ArgumentList $Arguments -WorkingDirectory $Dir -PassThru }
else { $p = Start-Process -FilePath $exe -WorkingDirectory $Dir -PassThru }
Start-Sleep -Seconds $Seconds
$p.Refresh()

$pid32 = [uint32]$p.Id
for ($i = 0; $i -lt 8 -and -not $p.HasExited; $i++) {
  $d = [SdWin]::FindDialog($pid32)
  $m = [SdWin]::FindMessageForm($pid32)
  if ($d -eq [IntPtr]::Zero -and $m -eq [IntPtr]::Zero) { break }
  if ($d -ne [IntPtr]::Zero) { Write-Output ("dialog: " + [SdWin]::Describe($d)); [SdWin]::PressOk($d) }
  if ($m -ne [IntPtr]::Zero) { Write-Output ("message: " + [SdWin]::Describe($m)); [SdWin]::PressOk($m) }
  Start-Sleep -Seconds 3
  $p.Refresh()
}

if ($p.HasExited) {
  Write-Output ("EXITED code={0}" -f $p.ExitCode)
} else {
  Write-Output ("alive pid={0} cpu={1}s" -f $p.Id, [math]::Round($p.TotalProcessorTime.TotalSeconds, 2))
  $main = [IntPtr]::Zero
  foreach ($h in [SdWin]::TopLevel($pid32)) {
    Write-Output ([SdWin]::Describe($h))
    if ($main -eq [IntPtr]::Zero -and ([SdWin]::ClassOf($h) -like 'T*Form' -or [SdWin]::ClassOf($h) -eq 'TForm')) { $main = $h }
  }
  if ($Shot -and $main -ne [IntPtr]::Zero) {
    if (Save-Shot $main $Shot) { Write-Output ("shot: " + $Shot) } else { Write-Output 'shot failed' }
  }
  if (-not $Keep) { Stop-Process -Id $p.Id -Force }
}

if (Test-Path -LiteralPath $log) {
  Write-Output '--- error.log ---'
  Get-Content -LiteralPath $log | Select-Object -First 3
}
