# How the patch is made

The patch turns an installed Delphi 6 with Update 2 into the modernized RTL/VCL. It lives in
`patch\Update2\`, and `tools\pkg\Build-Patch.ps1` writes it from the outputs of the build scripts
beside it. This document explains where each of its bytes comes from.

There is one **variant**, `Update2`, for the English Delphi 6 with Update 2 (build 6.240). A
Delphi 6 whose RTL/VCL files differ is refused: the patch is made from that build's files, and
every one of them is checked by SHA-256.

**There is no decompilation step.** No part of the build decompiles, disassembles or
reverse-engineers Borland's code:

- Every modernized unit, package and DLL is **compiled from source** by Delphi 6's own compiler.
- From Borland's binaries the build reads only **metadata** that Delphi itself writes for every
  package: the package's description, its list of units and required packages, and its load
  address. It reads the export and import name tables only to check that the result links.
- The units that the modernization leaves alone are **linked** from Borland's compiled units in
  Delphi 6's `Lib`, exactly as when any Delphi 6 project uses them.
- The patch then records, for each modernized file, **how it differs** from the Borland file it
  replaces. This is a binary difference used as compression: on its own it is unreadable and
  useless. It works only together with Borland's original file, which the user already has.
- **No original source is deployed.** The patch carries none of Borland's source files (see
  "No original sources" below).

You don't have to take this on trust: [PATCH-AUDIT.md](PATCH-AUDIT.md) shows how to compare
Borland's files with the patched ones on your own disk.

## What the patch contains

| Item | What it is |
|---|---|
| `Update2\Delta\<path>.delta` | For each modernized file that replaces one of that Delphi 6's: the difference that turns its file into the modernized one. `<path>` is relative to Delphi 6's folder (`Lib\Forms.dcu`, `Lib\vcl.dcp`, `Source\Vcl\Forms.pas` ...) or `System\<name>` for a runtime package in the 32-bit system folder. |
| `Update2\New\<path>` | Files Delphi 6 does not have, whole: this project's new units and include files, as sources and compiled, with the resources and DLLs built from them. None of them is part of Delphi 6. |
| `Update2\manifest.txt` | One line per file: its kind, its path, the SHA-256 of the file of that Delphi 6 it is made from (deltas only), its own SHA-256 and its size. |
| `patch.ps1` | Applies the patch and takes it back. |
| `README.md` | This document. |
| `MODERNIZATION.md` | What the patch installs: the modernized RTL/VCL's features and what a developer should know. D6 Studio's Setup installs it into Delphi 6's `Bin`. |
| `PATCH-AUDIT.md` | How to check the patch yourself: since it cannot carry Borland's code, you compare Borland's files with the patched ones on your own disk; then the report of the audit made that way. D6 Studio's Setup installs it into Delphi 6's `Bin`. |

**No file of Borland's is in the patch**, not even in part. A delta holds only what the
modernized file has that Borland's does not, plus the instructions for putting it together.

## No original sources

The patch deploys no original sources: none of Borland's RTL/VCL source files, changed or
unchanged, travels with it.

- **Borland's sources that the modernization changes are not deployed either.** For each of
  them (`Forms.pas`, `Classes.pas` ...) the patch carries only this project's own edits to it,
  as a delta. It carries no Borland text: the parts of the file that stay the same are only
  referred to, by their place in Borland's file. The edits are applied on the user's machine, to
  the copy of that source that the user's own Delphi 6 installed. Without that copy, the patch
  has no source to apply them to.
- **The sources that the modernization does not change** are not in the patch at all. Delphi 6's
  copies stay where they are.
- **The sources in `New\` are new units and include files.** They are this project's own work, plus
  open-source code - the FastMM4 memory manager, and the Fastcode project's string and memory
  routines (FastMove 3.03, zlib license; the Fastcode Libraries 0.6.4, MPL 1.1), copied unchanged
  from their published sources with each file's license notice - and they are not part of Delphi
  6's original sources: Borland's Delphi 6 source tree has no file of the same name. The build
  enforces this: a file whose path Delphi 6 already has can never go into `New\`. It either
  becomes a delta of Borland's file, or
  the build stops.

The same holds for the compiled files. Every modernized package, compiled unit and `.dcp` that
replaces one of Borland's is a delta from the user's own copy. The patch carries none of
Borland's compiled units, packages or DLLs.

## Delphi 6's licensing is left alone

The patch does not crack, bypass or otherwise get around Borland's serial numbers, authorization
keys, registration or licensing, and it is no way to obtain Delphi 6.

- It works only on top of a Delphi 6 with Update 2 that is already installed. A Delphi 6 whose
  files are not exactly the ones it expects is refused and left unchanged.
- It changes nothing that Delphi 6's registration or licensing uses: not the IDE
  (`delphi32.exe` and its packages), the compiler, or any file or registry entry holding
  Delphi 6's serial number, key or registration. What it replaces is listed in
  `Update2\manifest.txt`: the five runtime packages, `borlndmm.dll`, and the RTL/VCL's compiled
  units and sources.
- From the registry it only reads where Delphi 6 is installed (`RootDir`). It writes nothing there.
- Applying it is the user's own act under their Delphi 6 license. The patch gives no rights to
  Delphi 6 itself.

## The inputs

1. **The source tree**: Borland's Delphi 6 Update 2 RTL/VCL sources, changed, and new units and
   include files - among them the Fastcode project's string and memory routines.
   The build scripts read it from `-SourceRoot` (during development, a copy of Delphi 6's
   `Source` folder with the changes applied: `work\src\Source`); the patch itself carries only
   the differences.
2. **The installed Delphi 6**: its compiler (`dcc32`), its resource compiler (`brcc32`), its
   compiled units and resources in `Lib`, its runtime packages in the 32-bit system folder
   (`SysWOW64`), the source of `SysInit` (`Source\Rtl\Sys\SysInit.pas`), which `System` must be
   compiled with, and the design packages (`designide60.bpl`, `dcl*60.bpl`) whose imports the
   built packages must satisfy.
3. **The unit metadata**: `tests\spikes\s6\packages.txt`, read from Borland's runtime packages
   with `PkgInfoProbe` - Delphi 6 ships no `.dpk` for them.
4. **`tools\pkg\extra-units.txt`**: the new units each runtime package takes in addition to
   Borland's list.

## The steps

### 1. Build the runtime packages

`tools\pkg\Build-RtlPackages.ps1` writes a `.dpk` for each of the five runtime packages
(`rtl`, `vcl`, `dbrtl`, `vcldb`, `vclx`) from the metadata above, and compiles it with
Delphi 6's compiler. `System` is compiled first, together with `SysInit`'s source; the packages
follow in dependency order, with the same switches as Borland's own RTL (assertions off, no
debug information), and the new units (Themes, XPMan, SdVclTheme ...) are added where
`extra-units.txt` says (see [extra-units.txt](../tools/pkg/extra-units.txt)).

Every package is then compared with Borland's: the build reads the exported names of both
(when Borland's binary, from `SysWOW64`) and requires that every export of Borland's is still
there, and that no unit of another package was taken in. A missing export stops the build. The
new exports are listed in `tools\pkg\export-baseline\<package>.txt`, so that a later build
cannot lose one.

### 2. Build the units in no package, and the DLLs

`tools\pkg\Build-ExtraUnits.ps1` compiles the units that Delphi 6 ships as DCUs only (and that
Delphi 6's packages do not contain), against the packages built in step 1: `BCrypt`,
`PowrProf`, `ShLwApi`, `UserEnv`, `WinSock2`, `WtsApi32`, `FastMM4`, `FastMM4Messages`,
`ModernMan`, `ModernManUtf8`, `ActnMan` and `dblookup`, and the two DLL projects
(`borlndmm.dpr` - FastMM4 for `ShareMem` - and `FastMM_FullDebugMode.dpr`).

### 3. Build the debug units

`tools\pkg\Build-DebugUnits.ps1` compiles the units whose source changed once more, with debug
information, into the patch's `Lib\Debug` set: a program built with *use debug DCUs* sees the
modernized units as well. `System` is compiled first, with `-Y`, as in step 1.

### 4. Build the resources

`tools\pkg\Build-PatchResources.ps1` runs `brcc32` on the resource scripts the units link
(`WindowsXP.rc`, `ModernMan.rc`, `ModernManUtf8.rc`) into `.res` files that the build takes from
`work\res\Lib` (or the folder `-ResourceDir` names).

### 5. Make the deltas and the manifest

`tools\pkg\Build-Patch.ps1` takes the outputs of steps 1-4 and writes `patch\Update2\`. For
every file - the five runtime packages, the `.dcp` files, the DLLs, the resources, every source
that differs from Borland's, and the DCUs of the changed units in `Lib` and `Lib\Debug` - it:

- computes how the file differs from the Borland file it replaces (Windows' `msdelta.dll`), for
  packages and DLLs in its executable mode, which allows for addresses that shift between two
  builds so that a routine that moved does not make every reference to it a difference;
- applies the delta to Borland's file at once and requires the result to equal the built file
  byte for byte; if not, the build fails;
- writes the file's line into `manifest.txt`: the delta's base SHA-256, the result's SHA-256 and
  its size. A file Delphi 6 does not have goes whole into `New\` and its line names its SHA-256.

The source tree is checked for compiled files, and every unit whose source changed must have
its release and debug DCU in the build's output; a missing one stops the build.

## Applying it

`patch.ps1` runs on the user's machine, and D6 Studio's installer runs the same script. Before it
changes anything, it:

- checks that the five runtime packages are Update 2's;
- checks, for every delta, that the file of Delphi 6 it applies to has exactly the SHA-256 the
  manifest names;
- applies every delta in a temporary folder and checks each result's SHA-256.

Only then does it back up the Borland files into `<Delphi 6>\D6Studio\Backup`, write the new
ones, and replace the five runtime packages in the 32-bit system folder (`SysWOW64`), where
Delphi 6's installer put them and where Windows looks before the `PATH`. Their originals go to
`Backup\System`. `patch.ps1 -Restore` puts the backup back.

A Delphi 6 whose files are not exactly those of Update 2 is refused and left unchanged. A delta
made against one file cannot rebuild another.
