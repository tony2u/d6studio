# Run-CompileGate.ps1
#
# Compiles small programs against a Delphi 6 whose Lib folder carries the
# patch, and fails when one of them does not compile.
#
# The point is DCU compatibility. Delphi 6 checks a unit's interface symbol by
# symbol when it loads it: if a patch changes even one declaration of an
# existing unit - a member added to a class, a property, a changed signature -
# every DCU compiled against the original (Borland's own units, design
# packages, third-party components) reports "Unit X was compiled with a
# different version of Y". The patch may only append declarations.
#
# Each program uses a group of units that all end up in one program of a real
# project, so the compiler loads the patch's DCUs and Borland's side by side.
#
# Example:
#   .\Run-CompileGate.ps1 -Delphi C:\build\replay\D6 -OutDir C:\build\compilegate
#
# With the patch applied by patch\patch.ps1 -Delphi <a copy of Delphi 6>
# -SystemFolder <a copy of SysWOW64>, this is the gate that says the patch's
# DCUs still link with everything else.

param(
  [Parameter(Mandatory = $true)][string]$Delphi,
  [Parameter(Mandatory = $true)][string]$OutDir,
  [string]$Dcc32,
  # name|Units - one program per line
  [string[]]$Sets = @(
    'forms|Forms, Printers',
    'vcl|Windows, SysUtils, Classes, Graphics, Menus, Controls, Forms, StdCtrls, ExtCtrls, ComCtrls, Grids, Mask, Tabs, Buttons, CheckLst, Dialogs, ImgList, ToolWin, Printers, Clipbrd, ExtDlgs, Outline, DBCtrls, DBGrids, DBTables',
    'newunits|ActnMan, dblookup, Themes, UxTheme, WindowsEx, ComObj, ActiveX, ShellAPI, WinSock',
    'xpman|XPMan, Forms',
    'modernman|ModernMan, Forms'
  )
)

$ErrorActionPreference = 'Stop'

if (-not $Dcc32) { $Dcc32 = Join-Path $Delphi 'Bin\dcc32.exe' }
$lib = Join-Path $Delphi 'Lib'
foreach ($p in @($Delphi, $lib, $Dcc32)) {
  if (-not (Test-Path -LiteralPath $p)) { throw "Missing: $p" }
}

if (-not (Test-Path -LiteralPath $OutDir)) { New-Item -ItemType Directory -Path $OutDir -Force | Out-Null }
$OutDir = (Resolve-Path -LiteralPath $OutDir).Path

# the assembly switches the packages use, so the DCUs the patch ships are the
# ones the compiler reads here
$flags = @('-B', '-Q', '-$A8', '-$C-', '-$D-', '-$L-', '-$O+', '-$Q-', '-$R-', '-$T-',
  '-$J-', '-$H+', '-$X+', "-U$lib", "-I$lib", "-R$lib")

$failed = 0
$results = New-Object System.Collections.Generic.List[object]

foreach ($set in $Sets) {
  $parts = $set.Split('|', 2)
  if ($parts.Count -ne 2) { throw "Bad unit set: $set" }
  $name = $parts[0].Trim()
  $uses = $parts[1].Trim()

  $dir = Join-Path $OutDir $name
  if (Test-Path -LiteralPath $dir) { Remove-Item -LiteralPath $dir -Recurse -Force }
  New-Item -ItemType Directory -Path $dir -Force | Out-Null

  $prog = "pg_$name"
  $text = "program $prog;`r`n{`$APPTYPE CONSOLE}`r`nuses`r`n  $uses;`r`nbegin`r`n  Writeln('ok');`r`nend.`r`n"
  $src = Join-Path $dir "$prog.dpr"
  [IO.File]::WriteAllText($src, $text, (New-Object Text.ASCIIEncoding))

  Push-Location $dir
  try {
    $o = & $Dcc32 @flags $src 2>&1
    $code = $LASTEXITCODE
  }
  finally { Pop-Location }

  # the duplicate-manifest error of a program that links both XPMan and
  # ModernMan is not a DCU problem; the sets above keep them apart anyway
  $errors = @($o | Select-String -Pattern '(^|\s)(Error|Fatal):' | ForEach-Object { $_.Line.Trim() })
  $ok = ($code -eq 0) -and ($errors.Count -eq 0)
  if (-not $ok) { $failed++ }
  $results.Add([pscustomobject]@{
      Set = $name
      Units = $uses
      Ok = $ok
      ExitCode = $code
      Errors = ($errors -join ' / ')
    })
}

$results | Format-Table Set, Ok, ExitCode, Errors -AutoSize -Wrap
if ($failed -gt 0) {
  Write-Output ''
  Write-Output ("compile gate: {0} of {1} program(s) failed - a DCU in Lib no longer links" -f $failed, $results.Count)
  exit 1
}
Write-Output ''
Write-Output ("compile gate: all {0} program(s) compile" -f $results.Count)
exit 0
