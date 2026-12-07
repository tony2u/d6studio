# Test-IdeRun.ps1
#
# Runs the F9 path of a built D6 Studio on a project: starts the IDE with the project,
# waits for its designer window, brings the main window to the front and presses F9,
# then reports what came of it - the program's own window, the .exe the compiler wrote,
# and error.log.
#
# Example:
#   .\Test-IdeRun.ps1 -Dir C:\build\ide-20 -Project C:\build\idetest\Project1.dpr -Shot C:\build\run.png

param(
  [Parameter(Mandatory = $true)][string]$Dir,
  [Parameter(Mandatory = $true)][string]$Project,
  [int]$Seconds = 25,
  [string]$Shot,
  [switch]$Keep
)

$ErrorActionPreference = 'Stop'

$exe = Join-Path $Dir 'D6Studio.exe'
if (-not (Test-Path -LiteralPath $exe)) { throw "Missing: $exe" }

if (-not ('SdRunTool' -as [type])) {
  Add-Type -TypeDefinition @'
using System;
using System.Text;
using System.Collections.Generic;
using System.Runtime.InteropServices;
public static class SdRunTool {
  public delegate bool EnumProc(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc p, IntPtr l);
  [DllImport("user32.dll")] public static extern bool EnumChildWindows(IntPtr h, EnumProc p, IntPtr l);
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowTextW(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetClassNameW(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);
  [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, IntPtr extra);
  [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  [DllImport("user32.dll")] public static extern IntPtr GetMenu(IntPtr h);
  [DllImport("user32.dll")] public static extern IntPtr GetSubMenu(IntPtr m, int i);
  [DllImport("user32.dll")] public static extern int GetMenuItemID(IntPtr m, int i);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr hdc, uint f);
  public struct RECT { public int Left, Top, Right, Bottom; }
  public static string ClassOf(IntPtr h) { var c = new StringBuilder(256); GetClassNameW(h, c, 256); return c.ToString(); }
  public static string TextOf(IntPtr h) { var t = new StringBuilder(4096); GetWindowTextW(h, t, 4096); return t.ToString(); }
  public static List<IntPtr> Top(uint pid) {
    var list = new List<IntPtr>();
    EnumWindows((h, l) => { uint p; GetWindowThreadProcessId(h, out p); if (p == pid && IsWindowVisible(h)) list.Add(h); return true; }, IntPtr.Zero);
    return list;
  }
  public static string Describe(IntPtr parent) {
    var sb = new StringBuilder();
    sb.AppendFormat("[{0}] '{1}'", ClassOf(parent), TextOf(parent));
    EnumChildWindows(parent, (c, l) => { var t = TextOf(c); if (t.Length > 0) sb.AppendFormat(" <{0}: {1}>", ClassOf(c), t); return true; }, IntPtr.Zero);
    return sb.ToString();
  }
  public static void Press(byte vk) {
    keybd_event(vk, 0, 0, IntPtr.Zero);
    System.Threading.Thread.Sleep(60);
    keybd_event(vk, 0, 2, IntPtr.Zero);
  }
  public static int MenuId(IntPtr h, int top, int item) {
    IntPtr sub = GetSubMenu(GetMenu(h), top);
    if (sub == IntPtr.Zero) return -1;
    return GetMenuItemID(sub, item);
  }
}
'@
}

Add-Type -AssemblyName System.Drawing

function Save-Shot([IntPtr]$h, [string]$path) {
  $r = New-Object SdRunTool+RECT
  if (-not [SdRunTool]::GetWindowRect($h, [ref]$r)) { return $false }
  $w = $r.Right - $r.Left; $hh = $r.Bottom - $r.Top
  if ($w -le 0 -or $hh -le 0) { return $false }
  $bmp = New-Object System.Drawing.Bitmap($w, $hh)
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  try {
    $hdc = $g.GetHdc()
    try { $ok = [SdRunTool]::PrintWindow($h, $hdc, 2) } finally { $g.ReleaseHdc($hdc) }
    if (-not $ok) { $g.CopyFromScreen($r.Left, $r.Top, 0, 0, (New-Object System.Drawing.Size($w, $hh))) }
  } finally { $g.Dispose() }
  $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
  $bmp.Dispose()
  return $true
}

$log = Join-Path $Dir 'error.log'
Remove-Item -LiteralPath $log -ErrorAction SilentlyContinue
$built = [IO.Path]::ChangeExtension($Project, '.exe')
$wasThere = Test-Path -LiteralPath $built
$stampBefore = if ($wasThere) { (Get-Item -LiteralPath $built).LastWriteTimeUtc } else { [DateTime]::MinValue }

$p = Start-Process -FilePath $exe -ArgumentList $Project -WorkingDirectory $Dir -PassThru
$pid32 = [uint32]$p.Id

$main = [IntPtr]::Zero
for ($i = 0; $i -lt 30 -and $main -eq [IntPtr]::Zero -and -not $p.HasExited; $i++) {
  Start-Sleep -Milliseconds 500
  foreach ($h in [SdRunTool]::Top($pid32)) {
    if ([SdRunTool]::ClassOf($h) -eq 'TAppBuilder') { $main = $h; break }
  }
}
if ($main -eq [IntPtr]::Zero) { Write-Output 'no main window'; if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force }; exit 1 }

# the designer has to be there before Run compiles the project (the form is docked in the main
# window's client, so it is a child there, not a top-level window)
$designer = [IntPtr]::Zero
for ($i = 0; $i -lt 40 -and $designer -eq [IntPtr]::Zero; $i++) {
  Start-Sleep -Milliseconds 500
  foreach ($h in [SdRunTool]::Top($pid32)) {
    if ([SdRunTool]::ClassOf($h) -eq 'TForm1') { $designer = $h; break }
    if (([SdRunTool]::Describe($h)) -match '<TForm1:') { $designer = $h; break }
  }
}
Write-Output ("main: " + [SdRunTool]::TextOf($main))
Write-Output ("designer: " + $(if ($designer -eq [IntPtr]::Zero) { 'no' } else { 'yes' }))

[void][SdRunTool]::ShowWindow($main, 3)
[void][SdRunTool]::SetForegroundWindow($main)
Start-Sleep -Milliseconds 600
[SdRunTool]::Press(0x78)          # VK_F9: Run
Start-Sleep -Seconds 4
$p.Refresh()
if (-not (Test-Path -LiteralPath $built)) {
  # the keystroke went to whatever had the focus: the IDE's own Run command is posted to its
  # main window instead (WM_COMMAND with the menu item's id; the menus are owner-drawn, so the
  # Run menu is found by its place in the menu bar - 0 File, 1 Edit, 2 Search, 3 View,
  # 4 Project, 5 Run - and its first item is Run)
  $cmd = [SdRunTool]::MenuId($main, 5, 0)
  Write-Output ("run command id: " + $cmd)
  if ($cmd -gt 0) { [void][SdRunTool]::PostMessage($main, 0x0111, [IntPtr]$cmd, [IntPtr]::Zero) }
}
Start-Sleep -Seconds $Seconds

$p.Refresh()
$exeNow = Test-Path -LiteralPath $built
$stampAfter = if ($exeNow) { (Get-Item -LiteralPath $built).LastWriteTimeUtc } else { [DateTime]::MinValue }
Write-Output ("built: " + $exeNow + $(if ($exeNow) { " ($([math]::Round((Get-Item -LiteralPath $built).Length / 1KB)) KB, new=" + ($stampAfter -gt $stampBefore) + ")" } else { '' }))

# the program F9 started runs in a process of its own: the IDE's MainForm says "- Running"
$running = $false
$prog = [IntPtr]::Zero
foreach ($h in [SdRunTool]::Top($pid32)) {
  $cl = [SdRunTool]::ClassOf($h)
  if ($cl -eq 'TAppBuilder') { Write-Output ("ide: " + [SdRunTool]::TextOf($h)) }
  if ($cl -eq 'TForm1') { $prog = $h }
}
foreach ($q in Get-Process -Name Project1 -ErrorAction SilentlyContinue) {
  $running = $true
  foreach ($h in [SdRunTool]::Top([uint32]$q.Id)) { Write-Output ("program: " + [SdRunTool]::Describe($h)) }
}
Write-Output ("program process: " + $running)

foreach ($h in [SdRunTool]::Top($pid32)) { Write-Output ("window: " + [SdRunTool]::Describe($h)) }
if ($Shot -and $main -ne [IntPtr]::Zero) { if (Save-Shot $main $Shot) { Write-Output ("shot: " + $Shot) } }

foreach ($q in Get-Process -Name Project1 -ErrorAction SilentlyContinue) { Stop-Process -Id $q.Id -Force -ErrorAction SilentlyContinue }
if (-not $Keep -and -not $p.HasExited) { Stop-Process -Id $p.Id -Force }

if (Test-Path -LiteralPath $log) {
  Write-Output '--- error.log ---'
  Get-Content -LiteralPath $log | Select-Object -First 25
}
