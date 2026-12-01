# Import-IdeSettings.ps1
#
# The first start of D6 Studio as its user meets it: it offers to import the installed
# Delphi's settings (options, colours, key mapping, Tools menu, history), then offers a restart.
# This tool answers Yes to the import, confirms the import dialog and No to the restart, so that
# the settings folder is the one a user of Delphi 6 has - which the compiler's options and the
# search paths come from (a fresh D6 Studio otherwise compiles with its own defaults).
#
# Example:
#   .\Import-IdeSettings.ps1 -Dir C:\build\ide-21

param(
  [Parameter(Mandatory = $true)][string]$Dir,
  [int]$Seconds = 30,
  # answer the first-start question with No: the settings stay D6 Studio's own defaults
  [switch]$Decline
)

$ErrorActionPreference = 'Stop'

$exe = Join-Path $Dir 'D6Studio.exe'
if (-not (Test-Path -LiteralPath $exe)) { throw "Missing: $exe" }
$ini = Join-Path $Dir 'D6Studio.ini'
if ((Test-Path -LiteralPath $ini) -and ((Get-Content -LiteralPath $ini -Raw) -match 'ImportOffered=1')) {
  Write-Output 'already imported (D6Studio.ini has ImportOffered)'
  exit 0
}

if (-not ('SdImport' -as [type])) {
  Add-Type -TypeDefinition @'
using System;
using System.Text;
using System.Collections.Generic;
using System.Runtime.InteropServices;
public static class SdImport {
  public delegate bool EnumProc(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc p, IntPtr l);
  [DllImport("user32.dll")] public static extern bool EnumChildWindows(IntPtr h, EnumProc p, IntPtr l);
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowTextW(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetClassNameW(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  public static string ClassOf(IntPtr h) { var c = new StringBuilder(256); GetClassNameW(h, c, 256); return c.ToString(); }
  public static string TextOf(IntPtr h) { var t = new StringBuilder(8192); GetWindowTextW(h, t, 8192); return t.ToString(); }
  public static List<IntPtr> Top(uint pid) {
    var list = new List<IntPtr>();
    EnumWindows((h, l) => { uint p; GetWindowThreadProcessId(h, out p); if (p == pid && IsWindowVisible(h)) list.Add(h); return true; }, IntPtr.Zero);
    return list;
  }
  public static List<IntPtr> Kids(IntPtr h) {
    var list = new List<IntPtr>();
    EnumChildWindows(h, (c, l) => { list.Add(c); return true; }, IntPtr.Zero);
    return list;
  }
  // what a window says: its title and the text of every control in it (a message box keeps its
  // question in a static, not in the title)
  public static string Body(IntPtr h) {
    var sb = new StringBuilder(TextOf(h));
    foreach (var c in Kids(h)) { var t = TextOf(c); if (t.Length > 0) sb.Append(' ').Append(t); }
    return sb.ToString();
  }
  // the button whose caption says what (Import, OK ...): BM_CLICK it
  public static bool Click(IntPtr window, string caption) {
    foreach (var c in Kids(window)) {
      if (ClassOf(c) != "TButton") continue;
      string t = TextOf(c).Replace("&", "").Trim();
      if (string.Equals(t, caption, StringComparison.OrdinalIgnoreCase)) {
        SendMessage(c, 0x00F5, IntPtr.Zero, IntPtr.Zero);
        return true;
      }
    }
    return false;
  }
  // a message box's answer by its id (IDYES 6, IDNO 7 ...): the buttons are the system's, and
  // their captions are in its language
  public static bool Answer(IntPtr dialog, int id) {
    PostMessage(dialog, 0x0111, (IntPtr)id, IntPtr.Zero);
    return true;
  }
}
'@
}

$p = Start-Process -FilePath $exe -WorkingDirectory $Dir -PassThru
$id = [uint32]$p.Id
$imported = $false
$answered = 0
for ($i = 0; $i -lt ($Seconds * 2) -and -not $p.HasExited; $i++) {
  Start-Sleep -Milliseconds 500
  foreach ($h in [SdImport]::Top($id)) {
    $cls = [SdImport]::ClassOf($h)
    $body = [SdImport]::Body($h)
    if ($cls -eq '#32770' -and $body -like '*Restart now*') {
      [void][SdImport]::Answer($h, 7); Write-Output 'restart: No'; $answered++
    }
    elseif ($cls -eq '#32770' -and $body -like '*Import the settings*') {
      if ($Decline) {
        [void][SdImport]::Answer($h, 7); Write-Output 'import offered: No'; $answered++
        $imported = $true           # nothing more to answer
      } else {
        [void][SdImport]::Answer($h, 6); Write-Output 'import offered: Yes'; $answered++
      }
    }
    elseif ($cls -like 'TImport*') {
      Write-Output ("import dialog: " + $body.Substring(0, [Math]::Min(160, $body.Length)))
      if ([SdImport]::Click($h, 'Import')) { Write-Output 'import dialog: Import'; $imported = $true; $answered++ }
      elseif ([SdImport]::Click($h, 'OK')) { Write-Output 'import dialog: OK'; $imported = $true; $answered++ }
    }
    elseif ($cls -eq 'TMessageForm') {
      Write-Output ("message: " + $body)
      [void][SdImport]::Click($h, 'OK')
      $answered++
    }
  }
  # the import is done and its restart declined: nothing left to answer
  if ($imported -and $answered -ge 2) {
    Start-Sleep -Seconds 2
    break
  }
}

$p.Refresh()
Write-Output ("alive=" + (-not $p.HasExited) + " answers=" + $answered)
if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force }
if (Test-Path -LiteralPath $ini) { Write-Output '--- D6Studio.ini ---'; Get-Content -LiteralPath $ini }
$log = Join-Path $Dir 'error.log'
if (Test-Path -LiteralPath $log) { Write-Output '--- error.log ---'; Get-Content -LiteralPath $log | Select-Object -First 10 }
