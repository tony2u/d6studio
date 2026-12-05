# The experts' kit

Code that the IDE experts share: the AI harness (`..\aiharness`) and Git (`..\git`). Each expert is
a package of its own, and packages that are loaded together cannot hold units of the same name. So
the shared code is kept once, in include files, and each expert compiles them under its own unit
names.

| File | What it holds | AI harness | Git |
|---|---|---|---|
| `KitText.inc` | UTF-8 and code pages (`DropLastChar`: an IDE string without its last character, whole), files with their encodings and UTF-16 names (`ReadFileW`, `WriteFileW`, `FileExistsW`, `DirExistsW`; the encoding a byte order mark gives, `KitBomEncoding`; a file's time and size as one text, `KitFileStamp`), paths (`KitIsAbsolutePath`, `KitPathAgainst`: a path against a folder, from the root on its drive too; `KitFolderChain`: a file's folder and every folder above it, the outermost first), `;` lists (`KitSplitList`), the fields of a line between separators, empty ones too (`KitSplitFields`), lines (`KitStartsWith`), the middle dot of status lines (`KitMiddleDot`, `KitDot`), Base64, DPAPI; `TKitStringBuilder`; the experts' settings under `HKEY_CURRENT_USER` (`KitReadRegString`, `KitWriteRegString`: the unit uses `Registry` in its implementation), a code address as module + offset (`KitAddrInfo`, the self-tests' reports) | `AiText` | `GitText` |
| `KitProcess.inc` | A console program run with its output captured: `RunProcess` (UTF-16 command line, stdout and stderr apart, extra environment variables, cancellable; in a job object, so a cancel or a timeout ends every program it started; `RunProcessEx` also tells how it ended - by itself, after the time allowed or cancelled -, as `RunConsole` does); git.exe found (`KitFindGitExe`: a setting, the PATH, Git for Windows' folder) and run as the experts read its output (`KitRunGit`: no pager, prompt or colours, paths unquoted), arguments quoted as Windows reads them back (`KitQuoteArg`) | `AiProcess` | `GitProcess` |
| `KitUI.inc` | The look of D6 Studio's views: flat tool bars and frames, a tool bar's row inside the view's frame (`KitFrameBar`: 2 px above and below the buttons, as D6 Studio's bars) and the gap between two sections inside that frame (`KitSplitGap`: a splitter or a paint box in the face colour between two flat lines, the sections without frames of their own) - a view's whole look at once by `KitFrameView` (its bar, the row, the frame round its body, the gaps), flat edits, a list box's horizontal range kept when the list gets a new window (`KitListRange`: a view docked or floated), the IDE's fonts and icons, the icon font's glyphs and Visual Studio's images from a bitmap resource (`KitBitmapIcons`; with alpha on comctl32 6, masked on comctl32 5 - Delphi 7's IDE; disabled ones greyed as Visual Studio greys them), a label in a tool bar's row, the view's status line, the keyboard passed on when a view shows one control in place of another (`KitPassKeyboard`), diff lines, dialogs prepared, `TKitRichView` (`Framed` False: no frame of its own, a section inside a view's frame; text appended while the reader is scrolled away from the bottom is inserted with the drawing off; then only its lines, if they are in view, and the scroll bar are drawn again: no flash of the end of the text; the padding around Rich Edit's rectangle is the view's own and stays empty; `Behind` and, with a `NewTextCaption`, a `TKitNewTextBox` over its foot while text came below the reader's place - a click goes to the end and the view follows again; the reader's place - the bottom, else the line at the top - is kept when the window is made again or the size changes; its code text in the editor's font, `SetCodeFont` changing the text there too; links - `AddLink` makes text that is
there a link to a target, underlined in the accent colour, the hand over it, a click that selects nothing gives the
target to `OnLinkClick`, `Links` / `LinkTarget` read them back), D6 Studio's notice of changed options (`KitEditorOptionsMessage`: `TKitRichView` and the controls of a form prepared with `KitUseIdeFont` take the editor's new font at once), a menu's item by its name in any submenu (`KitFindMenuItem`: the experts' places in the IDE's main menu), an expert's action in the IDE's action list (`KitNewAction`), an expert's items in the IDE's local menus of a name (`TKitLocalMenu`: the code editor's `EditorLocalMenu` of every edit window, the Messages view's `MsgViewPopupMenu` / D6 Studio's `MsgPopup`; a submenu or items of their own, put in again when a file is opened - an IDE notifier - or a window comes, taken away with the object), an expert's buttons at the end of the IDE's standard tool bar after a separator of their own (`TKitToolButtons`: owned by it, so one the IDE frees takes itself out; in D6 Studio only - Delphi 7's IDE streams its bars' buttons into its registry key and makes them again, blank, at its next start) | `AiUI` | `GitUI` |
| `KitIde.inc` | The Open Tools API: the IDE's registry key and a key under it (`KitIdeRegKey`; `KitGitSubKey`, the Git expert's settings, whose git.exe the AI harness's git tools use too), projects, open modules, editor buffers, the cursor and the selection; a file opened as its text (`KitOpenFile`: a project, package or project group file through a module creator of the existing file - a module of its text in Delphi 7's IDE too -, as `IOTAActionServices.OpenFile` opens those as projects, in a group of their own; the creator gives the file's text, `TKitFileCreator.NewImplSource`: without it Delphi 7 opens such a file empty, and D6 Studio does the same); a project file (`KitIsProjectFile`: `.dpr`, `.dpk`, `.bpg`); the files with unsaved changes (`ModifiedFiles`); a module's file by its editor (`KitEditorFile`: '' where Delphi 7's IDE gives no editor - `GetModuleFileEditor` may return nil there); an expert's self-test in the IDE (`TKitSelfTest`: run from a timer after its menu command, PASS / FAIL lines and the closing DONE line in the log its environment variables name - `<Prefix>_LOG`, `<Prefix>_DIR` -, an exception reported with its code address; with `<Prefix>_DIALOGS` set, every dialog of the expert shown in turn for pictures - `ShowDialogs`, which each expert's self-test implements for all its dialogs, `PrepareForPictures` -, the test scripts' `-Shots`; with `<Prefix>_START` set - a script runs it in Delphi 7's IDE, where nobody answers - the IDE's message boxes are answered while it runs: those the self-test expects (`Expect`) with their answer and a line `BOX`, any other with Yes, OK or Cancel and a FAIL line; the unit uses `ExtCtrls` for the timers and `Controls` for the box's label) | `AiIde` | `GitIde` |

`KitStudio.inc` is a declaration alone, of no expert's unit names: the interface of D6 Studio's own services for
its experts (`IKitStudioServices`: code insight, Error Insight, Rename into the Refactorings view, the Test
Explorer). D6 Studio's `SdOtaStudio` implements it, the AI harness's `AiStudioTools` includes it and finds it with
`Supports(BorlandIDEServices, ...)`, leaving those features out in Delphi 6's IDE. Its GUID names it; it may only
grow at its end.

## How a unit takes a file

The unit names its own `uses` and includes the file twice: once in its interface, with
`KIT_INTERFACE` defined (the declarations), and once in its implementation (the code). An include
file says in its first comment which units its unit must use. A unit that needs another part of the
kit (`KitUI` uses `KitText`) names the expert's unit of that part:

```pascal
unit GitUI;

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, StdCtrls, ComCtrls, ImgList, CommCtrl,
  RichEdit, Menus, ActnList;

{$DEFINE KIT_INTERFACE}
{$I ..\kit\KitUI.inc}
{$UNDEF KIT_INTERFACE}

implementation

uses
  ToolsAPI, GitText;

{$I ..\kit\KitUI.inc}

end.
```

dcc32 finds `..\kit\...` from the folder of the unit that includes it, so a program in another
folder compiles the units too. A unit may add
declarations of its own around the include file. `AiIde` keeps the paths of the AI harness's tools
there.

## Rules

- The shared names begin with `Kit` (`KitFlatToolBar`, `TKitRichView`, `TKitStringBuilder` ...).
  Names without a prefix (`Utf8ToIde`, `EditorText`) stay as they were. Plain names would clash with
  the VCL's (`Forms.TWindowHook`).
- A change to a file here changes every expert: build and test them all.
- An include file may end its implementation with `initialization` / `finalization` (`KitUI.inc`
  frees Msftedit.dll). A unit that adds code of its own puts it before that include.
- Code that would appear in two experts goes here, not into a copy.
- Read an editor buffer with `EditorText` only. Delphi 6's edit reader takes its count as 16 bits: a
  read of 65536 characters returns nothing, one of 32768 returns 32768 whatever the text's length.
  `EditorText` reads 16384 at a time. D6 Studio's reader has no such limit, so only a test in Delphi
  7's own IDE shows a mistake there.
- A window that shows a font or setting of the IDE takes a change at once when D6 Studio's notice
  comes (`KitIsEditorOptionsMessage`, sent to every window of the IDE when options are applied), and
  when it is made: the notice misses windows that do not exist (a hidden tab's). The kit gives its
  own controls the new font (`TKitRichView` also in `CreateWnd`, `KitUseIdeFont`'s forms also on
  `WM_CREATE`); a view that measures with that font measures again in its own `WndProc`, which runs
  after the kit's hook, and when it is shown (the Git Diff view: its rows and columns; not in
  `CreateWnd`, where the list's window may be the one being made). Delphi 6's IDE sends no notice.
