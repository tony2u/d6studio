<#
  Lists the processes that use the files Setup and the uninstaller replace in an installed Delphi 6
  while they run: the five run-time packages in its Bin and in the 32-bit system folder (where Delphi
  6's installer puts them, and where Windows finds them first), and Bin's borlndmm.dll. A program
  built with run-time packages loads them wherever it runs from, so the processes are found by the
  files they have loaded, through Windows' Restart Manager - not by their folders.

  Writes one line per process, "<name> (<path>)" - the name alone when its path cannot be read -,
  then "inuse.ps1: done". Nothing but the last line when no process uses them.

  Usage:  powershell -File inuse.ps1 -Delphi <Delphi 6's folder> [-SystemFolder <folder>]
#>
param([Parameter(Mandatory = $true)][string]$Delphi, [string]$SystemFolder = '')
$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;

public static class D6InUse
{
  [StructLayout(LayoutKind.Sequential)]
  struct RM_UNIQUE_PROCESS
  {
    public int dwProcessId;
    public System.Runtime.InteropServices.ComTypes.FILETIME ProcessStartTime;
  }

  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
  struct RM_PROCESS_INFO
  {
    public RM_UNIQUE_PROCESS Process;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 256)] public string strAppName;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 64)] public string strServiceShortName;
    public int ApplicationType;
    public uint AppStatus;
    public uint TSSessionId;
    [MarshalAs(UnmanagedType.Bool)] public bool bRestartable;
  }

  const int ERROR_MORE_DATA = 234;

  [DllImport("rstrtmgr.dll", CharSet = CharSet.Unicode)]
  static extern int RmStartSession(out uint session, int flags, StringBuilder key);
  [DllImport("rstrtmgr.dll")]
  static extern int RmEndSession(uint session);
  [DllImport("rstrtmgr.dll", CharSet = CharSet.Unicode)]
  static extern int RmRegisterResources(uint session, uint files, string[] fileNames, uint processes,
    RM_UNIQUE_PROCESS[] uniqueProcesses, uint services, string[] serviceNames);
  [DllImport("rstrtmgr.dll")]
  static extern int RmGetList(uint session, out uint needed, ref uint count, [In, Out] RM_PROCESS_INFO[] info,
    ref uint reasons);

  // the ids of the processes that use one of the files; the list may grow between the two calls of
  // RmGetList, so it is asked again until it fits
  public static int[] Processes(string[] files)
  {
    List<int> ids = new List<int>();
    uint session;
    if (RmStartSession(out session, 0, new StringBuilder(64)) != 0) return ids.ToArray();
    try
    {
      if (RmRegisterResources(session, (uint)files.Length, files, 0, null, 0, null) != 0) return ids.ToArray();
      RM_PROCESS_INFO[] info = new RM_PROCESS_INFO[0];
      for (int round = 0; round < 5; round++)
      {
        uint needed, count = (uint)info.Length, reasons = 0;
        int r = RmGetList(session, out needed, ref count, info, ref reasons);
        if (r == 0)
        {
          for (int i = 0; i < count; i++) ids.Add(info[i].Process.dwProcessId);
          break;
        }
        if (r != ERROR_MORE_DATA) break;
        info = new RM_PROCESS_INFO[needed];
      }
    }
    finally { RmEndSession(session); }
    return ids.ToArray();
  }
}
'@
$packages = 'rtl60', 'vcl60', 'vclx60', 'vcldb60', 'dbrtl60'
$sysWow = if ($SystemFolder) { $SystemFolder } else {
  $w = Join-Path $env:WINDIR 'SysWOW64'
  if (Test-Path -LiteralPath $w) { $w } else { Join-Path $env:WINDIR 'System32' }
}
$files = @(foreach ($p in $packages) { Join-Path $Delphi "Bin\$p.bpl"; Join-Path $sysWow "$p.bpl" }) +
  (Join-Path $Delphi 'Bin\borlndmm.dll') | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf }
if ($files.Count) {
  foreach ($id in [D6InUse]::Processes([string[]]$files) | Sort-Object -Unique) {
    $p = Get-Process -Id $id -ErrorAction SilentlyContinue
    if (-not $p) { continue }
    $path = $null
    try { $path = $p.Path } catch { }
    if ($path) { '{0} ({1})' -f [IO.Path]::GetFileName($path), $path } else { "$($p.ProcessName).exe" }
  }
}
'inuse.ps1: done'
