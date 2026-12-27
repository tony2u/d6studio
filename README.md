# D6 Studio

An IDE for Borland Delphi 6 projects, written in Delphi 6. It builds Windows programs - 32-bit, and
64-bit with RAD Studio's compiler - and Android apps from the same Delphi 6 Pascal and forms, the latter
by its own compiler, with no Android SDK. It keeps the layout and the muscle
memory of the Delphi 6 IDE, with the look of the running Windows. Its setup also modernizes the
installed Delphi 6's RTL and VCL in place: native Unicode, per-monitor DPI awareness and the
current Windows API.

<div align="center">
<table>
<tr>
<td align="center" colspan="2"><a href="screenshots/00-default-layout.png"><img src="screenshots/00-default-layout.png" width="420" alt="D6 Studio in its default layout designing a small form with an image collection and a virtual image list: its components in the Object TreeView, the form's properties in the Object Inspector, the palette bar above the form"></a><br><sub>Default layout</sub></td>
<td align="center" colspan="2"><a href="screenshots/02-code-editor.png"><img src="screenshots/02-code-editor.png" width="420" alt="D6 Studio: code completion between folded routines, with the Code Explorer, the Object Inspector, the Project Manager and the Components view"></a><br><sub>Code editor</sub></td>
</tr>
<tr>
<td align="center"><a href="screenshots/01-form-designer.png"><img src="screenshots/01-form-designer.png" width="200" alt="The form designer at 1:1 with the form positioner open, its snap lines on the monitor the form opens on"></a><br><sub>Form designer</sub></td>
<td align="center"><a href="screenshots/03-refactorings.png"><img src="screenshots/03-refactorings.png" width="200" alt="A Rename refactoring previewed in the Refactorings view, with its diff, before it is applied"></a><br><sub>Refactorings</sub></td>
<td align="center"><a href="screenshots/04-file-history.png"><img src="screenshots/04-file-history.png" width="200" alt="The History tab: a file's versions and a side-by-side diff"></a><br><sub>File history</sub></td>
<td align="center"><a href="screenshots/05-code-metrics.png"><img src="screenshots/05-code-metrics.png" width="200" alt="Code metrics of the whole project, the values outside their limits in red"></a><br><sub>Code metrics</sub></td>
</tr>
<tr>
<td align="center"><a href="screenshots/06-class-diagram.png"><img src="screenshots/06-class-diagram.png" width="200" alt="The Diagram tab: a unit's classes with their inheritance"></a><br><sub>Class diagram</sub></td>
<td align="center"><a href="screenshots/07-dock-guides.png"><img src="screenshots/07-dock-guides.png" width="200" alt="Dock guides while a view is dragged, the drop marker on the editor area's left side"></a><br><sub>Docking</sub></td>
<td align="center"><a href="screenshots/08-designer-zoom-out-new.png"><img src="screenshots/08-designer-zoom-out-new.png" width="200" alt="The form designer zoomed out to fit a large form: the IDE's own main window with its non-visual components"></a><br><sub>Designer zoom</sub></td>
<td align="center"><a href="screenshots/09-git.png"><img src="screenshots/09-git.png" width="200" alt="The Git expert: the changes and the commit message, the history of the commits and a diff"></a><br><sub>Git</sub></td>
</tr>
</table>
</div>

## Download

The setup is on the [Releases](https://github.com/iznoguuud/d6studio/releases/latest) page:
`D6Studio-<version>-setup.exe`, with its SHA-256 in `D6Studio-<version>-setup.exe.sha256`.

It needs:
- an installed Delphi 6 with Update 2 (the English build: Help | About shows "Version 6.0
  (Build 6.240)"); Setup checks every file it patches and changes nothing when one is not that
  build's;
- for Win64 programs only: RAD Studio (Delphi XE2 or later) with its 64-bit compiler, in an edition that
  compiles from the command line (not the Community Edition or a trial);
- for running Android programs from the IDE only: Android's platform tools (`adb`);
- Windows 10 1903 or later, with the visual styles on;
- administrator rights.

A newer setup updates an installed D6 Studio in place and keeps its settings; D6 Studio finds a
newer release itself (*Help | Check for Updates*, and once a day at start-up), downloads its setup,
checks its SHA-256 and starts it, and shows the release notes at the new version's first start (and
from *Help | Release Notes*). Setup also installs the JetBrains Mono font, the code editor's default, and Roboto, Android's, for all users.
Uninstalling D6 Studio gives Delphi 6 its own files back (the font stays). Packages built while it was
installed keep loading in Delphi 6 unless they call the modernized RTL/VCL's own routines; those built
with 2.0.0.0 or earlier need building again in Delphi 6.

The same page has **DXTools**, `DXTools-<version>-setup.exe` (with its `.sha256`): the AI assistant, Git
and the Windows 11 components without D6 Studio, for the IDEs you choose on its *Select IDEs* page -
Delphi 6 with the modernized RTL/VCL of D6 Studio's patch (where D6 Studio itself is installed, its own
setup installs them), and the 32-bit and 64-bit IDE of the RAD Studio version they were built with, which
that page names; the W11Demo gallery comes with the components and builds with either. An IDE must have started once.
Uninstalling takes the packages and library paths out again.

## What you get

- **The IDE**: one main window with docked, tabbed views, in light and dark themes. It loads
  Delphi 6's experts and design packages.
  - **Designing**: Delphi 6's form designer with Borland's design-time packages; the Object
    Inspector and Code Explorer in Delphi 6's layout.
  - **Finding your way**: a File Explorer of the project's folders; IDE Insight (Ctrl+.), which
    finds any command, file, option page, component or desktop by name; a Markdown preview.
  - **Code editor**: Scintilla, with code insight (completion that adds the unit to the uses
    clause), names coloured by kind, Error Insight with code inspections, quick fixes and unused
    code faded, spell checking of comments, strings and captions, Code Lens reference counts, a call hierarchy, a type hierarchy with override markers
    in the gutter, Go to Symbol, Peek Definition, parameter names inside the line, a minimap, sticky
    scroll and a bookmarks view.
  - **Code tools**: refactorings (Rename, Extract Method, Change Parameters ...), code metrics, a
    unit dependency graph and matrix with its circular references and a source formatter; Find and Replace in Forms
    finds components across the forms by class, name and property and sets a property, replaces their class
    or renames them, previewed first; Structural Search and Replace find and rewrite code by patterns with
    placeholders, and a saved pattern can be a code inspection of your own; Inspect Project runs the inspections
    over a whole project, tells new findings from known ones by a baseline file and fixes many at once; Find
    Duplicate Code finds copied code, shows where the copies differ and merges them into one routine.
  - **Building**: build configurations - Debug, Release or your own - for each project, switched in
    the Project Manager; pre-build and post-build commands with macros.
  - **Win64**: 64-bit programs built with RAD Studio's 64-bit compiler, then run, debugged, profiled and
    tested from the IDE as 32-bit ones are, with 64-bit checks in the editor; `d6build` builds them too.
    Within the limits [source/README.md](source/README.md#win64-programs) lists: Delphi 6's packages
    and components that come only as Delphi 6 DCUs do not carry over.
  - **Android**: Delphi 6 Pascal built into a signed Android package by D6 Studio's own compiler - no RAD
    Studio, Free Pascal or Android SDK -, its forms designed with Delphi 6's components and shown as Android's
    own views - lists, combo boxes, images, menus, trees, grids, pickers, Align and Anchors -, Material 3's own controls on a palette page of their own (switches, sliders, text fields, a search bar, cards, chips, segmented buttons, a floating action button, lists, badges, bottom navigation, tabs, a snackbar, a navigation drawer, a bottom sheet, date and time pickers, the top app bar's actions), Delphi 6's sockets and Indy's TCP and UDP components, Indy's HTTP client over http:// and https://, Delphi 6's ADO components and data-aware controls on SQLite, its XML documents, actions, tool bars, rich and masked edits, the common dialogs, a media player, a web browser, the device's sensors, location, camera, notifications and speech, a place in Android's share sheet, work in the background, Bluetooth and NFC, with a runtime of `SysUtils`, `Classes`,
    `Math`, `DateUtils`, `IniFiles` and more; installed on the device or emulator chosen and debugged there from Run
    (Evaluate/Modify and conditional breakpoints too), its forms' changes applied to it while it runs, its log in a Logcat view; a `library` builds an Android library (`.aar`) for the apps Android Studio makes; `d6build` builds it too. The language without `asm` or Windows API
    ([source/ANDROID.md](source/ANDROID.md)).
  - **Data Explorer**: your database connections and those of your forms - ADO, dbExpress, InterBase
    Express and the BDE - with their tables, fields and procedures; SQL files run on them, their rows in a Query
    Results view; a table, field or procedure dragged onto a form brings its components along.
  - **Exception reports**: the unhandled exceptions of the programs it builds reported with every
    thread's stack down to the routine and source line, the modules and the system, linked in at the
    compile without touching the sources; a Crash Reports window reads them back, the same crash's
    grouped, and names every frame from the map each build keeps in a build archive.
  - **Debugger**: Edit and Continue - code changed while the program stands applied to it, which goes
    on with the new code and its state, and forms changed in the designer given to the running program; remote debugging of programs on other computers down to Windows XP; the values of
    a stop at the lines' ends; visualizers for dates, colours, string lists, Variants, sets, lists
    and collections, streams and files, components and controls, event handlers, exceptions,
    interfaces, fonts and pictures, threads, window handles and messages, tree and list items,
    registry keys and ini files, byte arrays, datasets, rectangles, GUIDs and HRESULTs; the
    program's memory leaks in a view, with the stacks that allocated them; heap snapshots of the running program,
    compared, to find memory that keeps growing.
  - **Diagnostic Tools**: graphs of the CPU and memory of the program it runs, with its stops,
    exceptions and counters.
  - **Profiler**: a sampling profiler with a call tree, a flame graph and the hot lines marked in
    the editor.
  - **Test Explorer**: runs the DUnit tests of your projects, debugs them and shows their code
    coverage beside the code.
- **A command-line build** for build servers: `d6build` builds a project or project group as the IDE
  does - each build configuration, sources in UTF-8 -, runs its DUnit tests with their code coverage and writes
  JUnit and Cobertura reports, its messages in the formats of MSBuild and GitHub Actions
  ([source/D6BUILD.md](source/D6BUILD.md)).
- **Help in Delphi 6's style**: a WinHelp file about the whole IDE, with F1 in every dialog, Options page and
  view; Delphi 6's own help stays for the language.
- **An AI assistant** (*View | AI Assistant*): a chat that works with your projects inside the IDE. It
  reads and searches the code, edits it in the editor, compiles it, changes forms, and builds, runs and
  debugs the program - and shows you every change in the conversation before it makes it, so nothing happens behind your back;
  its changes to code, forms and options can be put back afterwards. It sets event handlers, looks at the
  designed form and at pictures you paste, commits to the project's Git repository when you allow it (never a
  push), runs command lines with rules of your own for what may run without asking, hooks for your formatter
  and checks and tools of the project's own, keeps notes for later chats in `AGENTS.md` and reads your skills when a
  task needs one, looks at the running program's window, explains why the program stopped in the debugger, and
  searches the web and reads web pages. You can steer it with a message while it works. For larger work it hands
  independent tasks to up to four sub-agents that work at the same time - on a cheaper model if you like -, their
  changes shown to you as its own, and when
  it needs your choice it asks you with answers to click.
  It talks to Claude, OpenAI, OpenRouter or a model on your own computer (Ollama, LM Studio); it has slash
  commands, `@` to hand it a file (its attachments shown above the box), Ctrl+F to find in the conversation, your
  earlier messages on Up, an Ask mode that only explains and plans, and its commands in the code
  editor's menu; the files the conversation names open in the editor with a click, each change shows its lines in the
  conversation, and a code block goes into the editor with one click. It follows the project's `AGENTS.md` / `CLAUDE.md` and works in Delphi 6's own IDE too.
- **Git**: the changes, history, diffs and blame of the project's repository, as docked views of the IDE.
  The sources of both experts also build for RAD Studio's IDE, 32-bit and 64-bit, and follow its light or dark theme there.
- **The modernized RTL/VCL**: programs built with it can run with UTF-8 as their code page, scale
  per monitor (per-monitor DPI awareness V2), use the current file and folder dialogs, task
  dialogs, Windows' own menus with icons, tooltips in Windows' style and its current look, show PNG images with their transparency
  (in form files as RAD Studio keeps them), have image lists drawn for every scale (`TImageCollection` and `TVirtualImageList`,
  RAD Studio's names and form data), and call the Windows API up to Windows 11. Its string and
  memory routines are the Fastcode project's, as in later Delphi versions, its message dispatch
  is faster, and long-known Delphi 6 bugs are fixed. It stays binary
  compatible with Delphi 6: existing DCUs, packages and Borland's design packages still link and
  load, and programs start on Windows XP unless they opt into the newer features.
- **Windows 11 components**: VCL controls for programs with the look of a native Windows 11
  application - buttons, text fields, pickers, lists, trees, grids, a navigation pane, menus, command
  bars, dialogs, Windows' own notifications, cards, charts and more, drawn as WinUI 3 draws them, crisp at every scale - with the
  window's Mica backdrop and title bar and light and dark themes that follow Windows; they run on
  Windows XP and later, the backdrop on Windows 11. Setup installs them into the patched Delphi 6 - the
  packages on four palette pages, the units on the library path, the gallery in its `Demos\D6Studio` -, and for
  Win64 programs their run-time package and units built with RAD Studio's dcc64; their sources are in
  `source\components\W11\` and also build for RAD Studio's IDE, 32-bit and 64-bit.

Setup's Components page lists the two experts, the Windows 11 components and the Material controls of Android forms, each on by default.

### What 1.5 adds

D6 Studio is now based on **d7studio 1.5.0.0**. The shared IDE gained the reworked Components view,
Default and Debug layouts, the Profiler, Diagnostic Tools, Memory Leaks and Coverage views, the DUnit
Test Explorer, build configurations and exception reports for Delphi projects, the release notes on
update, the new grouped menus, the AI project/debug tools and its own WinHelp sources. The setup and
the modernized RTL/VCL carry the same additions as d7studio 1.5.0.0.

### What 1.6 adds

D6 Studio now carries **d7studio 1.6.0.0**'s IDE changes as well:

- **spelling** in the code editor, the Object Inspector and *Project | Check Spelling*;
- the reorganized **View** menu, floating **Browser / Call Hierarchy / Type Hierarchy / Debug Inspector**
  windows, and **file tabs at the right**;
- the reworked **minimap**, **comment paragraphs** in code tips, and the redrawn **AI Assistant** and
  **Git** views.

The modernized RTL/VCL did not change in 1.6, so only the IDE and the two experts were rebuilt.

### What 1.6.1 adds

D6 Studio now carries **d7studio 1.6.1.0**'s IDE changes as well: large projects stay quick (Code
Lens, Error Insight, the inspections, the Project Manager, Find in Files), the form designer
handles forms of thousands of components faster and a zoomed form stays sharp, and a To-Do item
ticks with Space on its row. The modernized RTL/VCL gained the Fastcode project's string and
memory routines, faster message dispatch and record finalization, and the 1.6.1 bug fixes.

### What 1.6.2 adds

D6 Studio now carries **d7studio 1.6.2.0**'s IDE changes as well: downloads and the update check
go through a proxy as git and curl do (`HTTPS_PROXY` with its login, `NO_PROXY`), else Windows'
proxy settings (automatic detection and the setup script) or netsh's, with retries and a download
that resumes where it stopped; the update notes render as the Markdown preview does, their links
opening in the browser; a control added to a form gets *ParentBackground* off, so a themed panel,
group box or radio group paints its own colour, and the designer no longer flickers when one
repaints; docked views keep their least size and the groups they are in when the layout is
rearranged; new forms use Tahoma and open centred. The Windows 11 components gained
TW11SearchBox and a sample control (*Writing controls of your own*); the AI assistant follows the
project's `AGENTS.md` and `CLAUDE.md` and shows the effort the next message goes with.

The modernized RTL/VCL did not change in 1.6.2, so only the IDE, the two experts and the Windows 11
components were rebuilt.

### What 1.6.3 adds

D6 Studio now carries **d7studio 1.6.3.0**'s IDE changes as well: the Diagram tab's mouse pointer
zooms with the diagram, a view that floats for the first time opens centred on the main window, an
expert's key binding that hands a key on lets the IDE's own command run, and a data module, frame or
form a creator makes without a name is named after its unit. The AI assistant saves every chat and
reopens one where it was, reviews the changes it made and puts them back, changes a proposed text
with *Edit Text* before you allow it, searches with regular expressions, takes slash commands and
`@file`, has an Ask mode that only reads and plans, adds its commands to the code editor's and the
Messages view's menus, compiles after a change and reads the errors, sends and receives pictures, and
reads the project's Git repository; in D6 Studio it also finds declarations and references and shows
the diagnostics through code insight, Rename in the Refactorings view, and the DUnit tests in the Test
Explorer. The experts' tool buttons show the highlight under the mouse in Delphi 6's IDE, not a black
frame. The fixed OTA demo self-test checks key bindings and new data modules as Delphi 6 has them.

The modernized RTL/VCL and the Windows 11 components did not change in 1.6.3, so only the IDE and the
two experts were rebuilt.

### What 1.6.4 adds

D6 Studio now carries **d7studio 1.6.4.0**'s IDE changes as well: a Data Explorer that shows the
project's database connections - the saved ones and those of its forms, ADO, dbExpress, InterBase
Express and the BDE - with their tables, fields and procedures; SQL files that run on a connection,
with a question before a statement that changes data, and completion of the connection's tables and
their fields; the rows a query returns in a Query Results view, a page at a time, sorted by a column,
copied or exported; and a table, field, procedure or connection dragged onto a form with its
components. Every dialog now opens centred on the main window, also one opened from a floating view. The
image editor has its drawing tools in a second tool bar with *Tool Options* at its end, its list of an
icon's images at the left edge, and its colours as high as the palette. A designed form's title bar is
the one the running program shows. Enter in a view's tree or list no longer beeps.

The modernized RTL/VCL and the Windows 11 components did not change in 1.6.4, so only the IDE was
rebuilt.

C++Builder 6 users should read [RAD6 Studio](https://github.com/tony2u/rad6studio), which rebases
this code onto C++Builder 6 and adds the C++ project model.

### What 1.6.5 adds

D6 Studio now carries **d7studio 1.6.5.1**'s IDE changes as well: *Search | Find in Forms* finds the
components of forms by their class (with *Descendants*), name and property values - as text, as the
whole value or as a regular expression - in the active project, the project group, the open forms or a
folder, and lists them in Search Results; a double click opens the form with the component selected.
*Search | Replace in Forms* sets or removes a property, replaces the class of components or renames
them by a pattern, the changes previewed in the Refactorings view. *Search | Structural Search* and
*Structural Replace* find Pascal code by its structure, with placeholders for expressions, names and
statements, saved patterns (`.d6patterns` files) and each pattern as an editor inspection. The code
of the views and dialogs moved to units of their own; no feature changed with it.

The modernized RTL/VCL and the Windows 11 components did not change in 1.6.5, so only the IDE was
rebuilt.
### What 1.6.6 adds

D6 Studio now carries **d7studio 1.6.6.1**'s IDE changes as well: `d6build.exe` builds a project or
project group from the command line as the IDE does - build configurations, sources in UTF-8, manifests,
resource scripts and exception reports -, runs the DUnit tests with their coverage and writes JUnit and
Cobertura reports, its messages in Delphi's, MSBuild's or GitHub Actions' format
([source/D6BUILD.md](source/D6BUILD.md)); the Components view's category list is a drop-down that
scrolls with the wheel; a dialog's Help button shows the help of the place the keyboard was in, and every
dialog has a white body (the *Dialog background* option is gone); *Help | About* no longer carries the
lines of Windows' version, Delphi's folder and the code pages. The AI Assistant opens the files its
conversation names.

The IDE, the two experts and the Windows 11 components were rebuilt; the modernized RTL/VCL patch is
that of 1.6.5.1 in this build. The optional experts remain in the shared sources
but are not installed by this setup.

### What 1.6.6.2 adds

D6 Studio now carries **d7studio 1.6.6.2**'s IDE changes as well: a project's desktop file also keeps
the arrangement of the views, which opening the project or project group brings back; indentation
guides in Pascal code follow the blocks (from each `begin`, `try`, `case` or `repeat` to its `end`);
names coloured by kind and parameter names cover the whole unit when it opens and after an edit; a
view docked at the top of the editor area lies above the file tabs.

The IDE was rebuilt; the modernized RTL/VCL patch now carries the combo boxes' `DropDownCount` fix for
visual styles. The optional experts remain in the shared sources but are not installed by this setup.

### What 1.7 adds

D6 Studio now carries **d7studio 1.7.0.0**'s IDE changes as well: build events (*Project | Options |
Build Events* runs pre-build and post-build commands with macros such as `$(OUTPUTPATH)` and
`$(PROJECTDIR)`, their output in Messages, and a command that fails fails the compile; `d6build` runs them
too); heap snapshots (*View | Analysis Windows | Heap Snapshots* takes a snapshot of what the program has
allocated - by class, strings and other memory, and in FullDebugMode by the line that allocated it -,
compares each one with the one before, and saves, opens and compares again); the file pages' Design tab
comes before Code; compiling an installed package takes the forms that use it out of the designer and
brings them back with the new build, unsaved changes kept, and uninstalling or switching off such a
package offers to close those forms instead of refusing. `d6build` applies the environment variables of
*Environment Options* as the IDE does; animations jump to their end when Windows' animation effects are off.

The IDE, `d6build`, the two experts and the Windows 11 components were rebuilt. The modernized RTL/VCL now
carries `System.HeapSnapshotProc`, which the memory manager - and `FastMM4` in FullDebugMode - uses to list
its allocated blocks for the debugger. The optional experts remain in the shared sources but are not
installed by this setup.

### What 1.9 adds

D6 Studio now carries **d7studio 1.9.0.0**'s IDE changes as well, with 1.8.1.0, 1.8.1.1 and 1.8.1.2:
**Edit and Continue** (*Run | Apply Code Changes* changes the routines whose code changed while the
program stands, *Run | Restart Routine* begins the current routine again, and *Project | Options |
Linker | Reserve room for Edit and Continue* keeps the room they are written into); the **Windows 11
components** at 1.9 (Windows' own notifications, the icons' shapes before Windows 10, the Win64
run-time package); the palette bar's **categories as tabs**; the title bar's *Save Current Desktop*
button; **project options rewritten like the project's files** (*Save* / *Save All*, the `.res`
rebuilt, asked about on close - a compile uses the unsaved values); *Default Project Options*'
Application page; **file associations** that keep the icon Explorer showed for a type; an unloaded
expert's hooks taken off the IDE's windows; `ShowMessage` and `MessageDlg` **centered on the active
form** (the RTL/VCL patch).

The IDE, `d6build`, the experts and the Windows 11 components were rebuilt; the modernized RTL/VCL
carries the new `Dialogs.pas` (the load gate reports no regressions).

### What 1.8.0 adds

**Win64 programs, end to end.** With *Project | Options | Application | Target platform* on Win64, D6 Studio
builds, runs, debugs, profiles and tests 64-bit programs with an installed RAD Studio's 64-bit compiler: the
Win64 library page and unit scope names follow RAD Studio's, the modernized RTL/VCL units compile for 64 bits,
code insight sees a Win64 build's defines, and a Win64 program's DUnit tests run in a 64-bit test host. Run
debugs through `D6RemoteDebugger64.exe` - breakpoints, stepping, the call stack, exceptions, watches, locals,
Evaluate/Modify, the CPU view with x64's registers and instructions, heap snapshots - and *Run | Profile*
samples a Win64 program too. `d6build -platform Win64` builds one from a build server. The Win64 inspections
warn of pointers cast to 32-bit integers, `SetWindowLong` with a pointer's index, x86 inline assembly and the
rest. *Project | Options* without a project opens *Default Project Options*; the Object Inspector's right
click selects the row and offers the *Spelling* fixes; *Tools | Editor Options | Inspections* has its tabs;
the Event Log names an exception that is no Delphi exception; the CPU view shows SSE and SSE2 instructions by
name. Text entered through an IME (Chinese, Japanese, Korean) arrives as typed, emoji included.

## Documents

| Document | For |
|---|---|
| [source/README.md](source/README.md) | Installing D6 Studio, what Setup changes, the modernized RTL/VCL in your programs, Win64 programs, the IDE |
| [source/FEATURES.md](source/FEATURES.md) | What D6 Studio's IDE has that Delphi 6's IDE does not, area by area |
| [source/D6BUILD.md](source/D6BUILD.md) | d6build, the command-line build for build servers: its options, tests and reports, with pipeline examples |
| [source/ANDROID.md](source/ANDROID.md) | Android programs: the first program, the project's options, forms and controls, the language, debugging, releasing |
| [source/experts/aiharness/README.md](source/experts/aiharness/README.md) | The AI assistant: installing it, its providers and models, using it, its tools, adding a provider, and Delphi 6's own IDE |
| [source/experts/git/README.md](source/experts/git/README.md) | Git: installing it, its views - changes, history, diffs and blame -, the code editor's menu, and Delphi 6's own IDE |
| [RELEASE-NOTES.md](RELEASE-NOTES.md) | The release notes: what changed in each version - the IDE, its experts, the modernized RTL/VCL and Setup |
| [patch/MODERNIZATION.md](patch/MODERNIZATION.md) | The modernized RTL/VCL: its features and what a developer should know |
| [source/components/W11/README.md](source/components/W11/README.md) | The Windows 11 components: building and installing them, using them, each component, themes, and writing controls of your own |
| [patch/README.md](patch/README.md) | How the patch is made: compiled from source, no decompilation, none of Borland's files in it |
| [source/THIRD-PARTY-NOTICES.md](source/THIRD-PARTY-NOTICES.md) | The icons: made from JetBrains' IntelliJ Platform icons (Apache License 2.0) - the licence, the notice and what was changed |
| [LICENSE.txt](LICENSE.txt) | D6 Studio's license (MIT), the licenses of the parts made by others, and Delphi 6 |

Setup installs the first five, the notices and the license into Delphi 6's `Bin`, where they link to each other.

## This repository

- `source\` - D6 Studio's sources: the IDE (`ide`, `editor`, `designer`, `codeinsight`,
  `debugger`), `import`, which takes Delphi 6's settings into D6 Studio's (*Tools | Import Delphi 6
  Settings*), `bugreport`, which makes a bug
  report of D6 Studio's crash log (*Help | Create Bug Report*), `d6build`, the command-line build, `remote`, D7
  Studio Remote Debugger - the program
  that debugging on another computer runs there -, and the two
  experts (`experts\aiharness`, `experts\git`, with the code they share in `experts\kit`), and `help`, the
  topics of D6 Studio's WinHelp file;
  `README.md` and `FEATURES.md` with a copy of `patch\MODERNIZATION.md` beside them, as Setup
  installs them into Delphi 6's `Bin` with the release notes, `RELEASE-NOTES.md` at the root.
- `patch\` - the modernized RTL/VCL as Setup installs it, in one variant, `Update2\`, made from
  Borland's Delphi 6 with Update 2 (the only 6.0 the modernisation is for): for each of its files
  that the patch replaces, the difference from it (`Delta\`); the new units whole (`New\`);
  `manifest.txt` with every file's SHA-256. Beside it `patch.ps1`, which applies the patch to an
  installed Delphi 6 and takes it back.
- `demos\` - the demos: `modern` (ModernDemo), a tour of the modernized RTL/VCL - per-monitor DPI, Unicode,
  the current dialogs and look, the Windows API -, `ota`, which exercises the Open Tools API in D6 Studio and in
  Delphi 6's IDE, and `android`, a project group of fifteen Android programs and an Android library, one feature of the Android runtime each -
  the controls, the common controls, canvas, touch and keys, threads, forms and dialogs, a form that scrolls between
  its bars, more controls (buttons, trees, grids, pickers), sockets and the web, the device's sensors, location and camera, a database, actions, notes, media, a web browser, the Material controls - in
  Material 3's look. Each has its README.
- `source\components\W11\` - Windows 11 components for Delphi 6: VCL controls drawn as WinUI 3 draws them,
  with the window's Mica backdrop and title bar and light and dark themes that follow Windows, in a
  run-time and a design-time package, and `demo\`, their gallery. Setup installs them; to build them
  yourself, a patched Delphi 6 compiles the two packages
  ([source/components/W11/README.md](source/components/W11/README.md)).
- `screenshots\` - the pictures at the top of this page, full size.
- `installer\` - Setup's sources: `D6Studio.iss` (Inno Setup 6), the scripts it runs (`inuse.ps1`, `winhelp.ps1`), Microsoft's WinHelp viewer it installs (`redist\winhelp`), and `tools\release\Make-Installer.ps1`, which assembles the payload from a build and compiles the Setup. `installer\README.md` tells how.
- `scintilla\` - the code editor's component as Setup installs it beside `D6Studio.exe`: `Scintilla.dll`, built from
  Scintilla's source with D6 Studio's changes (texts shown inside a line: the parameter names), `Lexilla.dll`, and
  Scintilla's `License.txt`.

The patch holds none of Borland's RTL/VCL files: the ones it changes exist here only as
differences, which need the copy of Delphi 6 that you own.

> [!IMPORTANT]
> **To build D6 Studio, patch your Delphi 6 first.** D6 Studio's sources use the modernized
> RTL/VCL (`ModernMan`, `Utf8Mode`, `WindowsEx` ...), which a stock Delphi 6 does not have, so they
> do not compile against it. Patch the Delphi 6 you build with by installing D6 Studio's setup, or
> with `patch\patch.ps1` from an elevated PowerShell (see
> [patch/MODERNIZATION.md](patch/MODERNIZATION.md)). Then open `source\D6Studio.dpr` in Delphi 6's IDE
> and build it: its `D6Studio.dof` builds it with runtime packages, `designide` among them -
> `DesignIntf` and the other design-time units exist only in `designide.dcp`, so without them the
> compiler stops at "File not found: 'DesignIntf.dcu'". **Then copy `Scintilla.dll` and `Lexilla.dll`
> from `scintilla\` into the folder of the `D6Studio.exe` you built**: the build does not copy them, and
> without them D6 Studio says at its start that `Scintilla.dll` could not be loaded and has no code
> editor. Use these, not a stock `Scintilla.dll`: it lacks D6 Studio's changes, and *Show parameter
> names* then stays greyed.

## License

D6 Studio's own work - the IDE, its experts and this project's changes to Delphi 6's RTL and
VCL - is released under the MIT License: [LICENSE.txt](LICENSE.txt). Parts made by others keep
their own licenses, which it lists. Delphi 6 is not part of D6 Studio: it needs your own licensed
copy.
