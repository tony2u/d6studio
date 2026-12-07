# Test-IdeEditor.ps1
#
# Types into a built D6 Studio's editor: opens a source file, finds the editor's window
# (TEditControl, the Scintilla-derived control SdSciEdit uses), reads its text, types a marker
# at the caret and reads the text again; then asks the editor to undo (SCI_UNDO) and checks
# that the text is back. Nothing is saved: the process is stopped at the end (unless -Keep).
#
# Example:
#   .\Test-IdeEditor.ps1 -Dir C:\build\ide-21 -File C:\build\idetest\Unit1.pas

param(
  [Parameter(Mandatory = $true)][string]$Dir,
  [Parameter(Mandatory = $true)][string]$File,
  [int]$Seconds = 20,
  [switch]$Keep
)

$ErrorActionPreference = 'Stop'

$exe = Join-Path $Dir 'D6Studio.exe'
if (-not (Test-Path -LiteralPath $exe)) { throw "Missing: $exe" }

if (-not ('SdEditor' -as [type])) {
  Add-Type -TypeDefinition @'
using System;
using System.Text;
using System.Collections.Generic;
using System.Runtime.InteropServices;
public static class SdEditor {
  public delegate bool EnumProc(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc p, IntPtr l);
  [DllImport("user32.dll")] public static extern bool EnumChildWindows(IntPtr h, EnumProc p, IntPtr l);
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowTextW(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetClassNameW(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr SendMessage(IntPtr h, uint m, IntPtr w, StringBuilder l);
  [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  [DllImport("user32.dll")] public static extern IntPtr SetFocus(IntPtr h);
  public static string ClassOf(IntPtr h) { var c = new StringBuilder(256); GetClassNameW(h, c, 256); return c.ToString(); }
  public static string TextOf(IntPtr h) { var t = new StringBuilder(4096); GetWindowTextW(h, t, 4096); return t.ToString(); }
  public static IntPtr MainWindow(uint pid) {
    IntPtr found = IntPtr.Zero;
    EnumWindows((h, l) => { uint p; GetWindowThreadProcessId(h, out p); if (p == pid && IsWindowVisible(h) && ClassOf(h) == "TAppBuilder") found = h; return true; }, IntPtr.Zero);
    return found;
  }
  public static IntPtr FindChild(IntPtr parent, string cls) {
    IntPtr found = IntPtr.Zero;
    EnumChildWindows(parent, (c, l) => { if (found == IntPtr.Zero && ClassOf(c) == cls) found = c; return true; }, IntPtr.Zero);
    return found;
  }
  // the whole document: the control answers WM_GETTEXT with its text
  public static string DocText(IntPtr h) {
    int len = (int)SendMessage(h, 0x000E, IntPtr.Zero, IntPtr.Zero);
    var sb = new StringBuilder(len + 2);
    SendMessage(h, 0x000D, (IntPtr)(len + 1), sb);
    return sb.ToString();
  }
  public static void Type(IntPtr h, string s) { foreach (char ch in s) PostMessage(h, 0x0102, (IntPtr)ch, IntPtr.Zero); }
  // a Scintilla command (SCI_UNDO 2176, SCI_GETCURRENTPOS 2008 ...)
  public static IntPtr Sci(IntPtr h, uint msg, IntPtr w, IntPtr l) { return SendMessage(h, msg, w, l); }
}
'@
}

$p = Start-Process -FilePath $exe -ArgumentList $File -WorkingDirectory $Dir -PassThru
$id = [uint32]$p.Id

$main = [IntPtr]::Zero
for ($i = 0; $i -lt 40 -and $main -eq [IntPtr]::Zero -and -not $p.HasExited; $i++) {
  Start-Sleep -Milliseconds 500
  $main = [SdEditor]::MainWindow($id)
}
if ($main -eq [IntPtr]::Zero) { Write-Output 'no main window'; exit 1 }

$ec = [IntPtr]::Zero
for ($i = 0; $i -lt 40 -and $ec -eq [IntPtr]::Zero; $i++) {
  Start-Sleep -Milliseconds 500
  $ec = [SdEditor]::FindChild($main, 'TEditControl')
}
Write-Output ("main: " + [SdEditor]::TextOf($main))
Write-Output ("editor: " + $(if ($ec -eq [IntPtr]::Zero) { 'no TEditControl window' } else { 'yes' }))
if ($ec -eq [IntPtr]::Zero) { Stop-Process -Id $p.Id -Force; exit 1 }

$before = [SdEditor]::DocText($ec)
Write-Output ("text: " + $before.Length + " chars; first line: " + (($before -split "`r`n")[0]))

[void][SdEditor]::SetFocus($ec)
$marker = '// typed ' + (Get-Date -Format 'HH:mm:ss')
[SdEditor]::Type($ec, $marker)
Start-Sleep -Milliseconds 800

$after = [SdEditor]::DocText($ec)
Write-Output ("typed: " + ($after.Length - $before.Length) + " chars more, marker there: " + $after.Contains($marker))

[void][SdEditor]::Sci($ec, 2176, [IntPtr]::Zero, [IntPtr]::Zero)     # SCI_UNDO
Start-Sleep -Milliseconds 800
$undone = [SdEditor]::DocText($ec)
Write-Output ("undone: " + $undone.Length + " chars, marker gone: " + (-not $undone.Contains($marker)))
Write-Output ("title: " + [SdEditor]::TextOf($main))

if (-not $Keep) { Stop-Process -Id $p.Id -Force }
