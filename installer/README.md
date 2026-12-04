# D6 Studio's Setup

`D6Studio.iss` is Setup's source (Inno Setup 6). It installs D6 Studio into an installed Delphi 6
with Update 2 and patches that Delphi 6's RTL and VCL in place; [source/README.md](../source/README.md)
describes what it changes and what uninstalling gives back.

## Building it

`tools\release\Make-Installer.ps1` assembles `payload\` and `payload-files.iss` and, with
`-Compile`, runs Inno Setup 6's `ISCC.exe`:

```powershell
.\tools\release\Make-Installer.ps1 -Compile
```

It takes the IDE from `C:\build\ide-163` (or `-IdeDir`), `bugreport.exe` from
`C:\build\bugreport` (or `-BugReportExe`) and the Windows 11 units from `C:\build\w11-163` (or
`-W11DcuDir`) - builds of `tools\port\Build-Ide.ps1`, `source\bugreport.dpr` and
`components\W11\W11Components.dpk` - and the experts, packages, demos, documents and patch from
this repository. The resulting Setup is `dist\D6Studio-<version>-setup.exe`.

## Testing it on a copy of Delphi 6

Setup finds Delphi 6 through `RootDir` of its registry key. For a test, it also takes:

- `/Delphi=<folder>` - the Delphi 6 folder to install into;
- `/SystemFolder=<folder>` - the 32-bit system folder whose run-time packages `patch.ps1` and
  `inuse.ps1` read (a copy of `SysWOW64`);
- `/WinHelp=no` - do not touch Microsoft's WinHelp viewer.

For example:

```powershell
.\dist\D6Studio-1.6.3.0-setup.exe /VERYSILENT /SUPPRESSMSGBOXES /NORESTART `
  /Delphi=C:\build\sandbox-163\D6 /SystemFolder=C:\build\sandbox-163\System /WinHelp=no
```

The uninstaller is `<Delphi 6>\D6Studio\unins000.exe`.

## What runs while it installs

- `patch\patch.ps1` (the patch's own script): `-Check`, then the patch; on uninstall
  `-Restore -Setup` (`-Setup` lets it run before the uninstaller's own files are gone);
- `inuse.ps1` - the programs that use Delphi 6's run-time packages, so Setup asks to close them;
- `winhelp.ps1` - writes the WinHelp viewer's Resource-Protected files: takes their ownership,
  copies, gives the owner back to TrustedInstaller.

`redist\winhelp` is Microsoft's WinHelp viewer from KB917607 (Windows 8.1), the same files
Microsoft lets a program redistribute.
