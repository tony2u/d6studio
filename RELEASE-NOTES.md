# D6 Studio release notes

What changed in each version of D6 Studio: the IDE and its experts, the modernized RTL/VCL that
Setup patches into Delphi 6, and Setup itself. The newest version comes first. The version is the
one *Help ▸ About* shows and the setup's file name carries.

Each version lists its changes under *Added*, *Changed*, *Fixed* and *Removed*; every item begins
with the part it concerns. What D6 Studio's IDE has that Delphi 6's does not is in
[FEATURES.md](source/FEATURES.md), the modernized RTL/VCL in [MODERNIZATION.md](source/MODERNIZATION.md), and
installing in [README.md](source/README.md).

## [Unreleased]

### Added

- **Setup**: D6 Studio's Setup (`installer\D6Studio.iss`, Inno Setup 6) installs it into an
  installed Delphi 6 with Update 2 and patches that Delphi 6's RTL and VCL in place, with the
  patch's own `patch.ps1`. It adds the AI assistant and Git experts and the Windows 11 components
  to Delphi 6's installed packages, their units to its library path, the demos to its `Demos`, and
  `dcc32u8.exe`; its Components page leaves any of them out. It puts Microsoft's WinHelp viewer in
  Windows' stub's place. Uninstalling gives Delphi 6 its own files back, and keeps files that were
  there before. `tools\release\Make-Installer.ps1` builds it, `Make-Release.ps1` packs a release.

## [1.1.0.2] - 2026-11-30

### Added

- **IDE**: The main window's title bar can have a desktops box left of its minimize button, in the title bar's
  colours: turn on *Environment Options ▸ Preferences ▸ Show desktops on the title bar* (off by default). It shows
  the name of the desktop shown - the debug desktop while debugging -; a click opens a list of the saved desktops to
  switch to, followed by *Desktops...*, *Save Desktop...*, *Delete...* and *Set Debug Desktop...*. While it is
  shown, the tool bar row has no Desktops button.
- **Components**: The Windows 11 components draw with Direct2D and DirectWrite where Windows has them (Windows 7 and
  later), GDI+ elsewhere. The new `RenderEngine` property of `TW11Theme` (and of `W11ThemeManager`) chooses the
  engine - *Automatic*, *GDI+* or *Direct2D* -, also while the program runs: every control measures its text again and
  repaints. For controls of one's own the painter has `FillPath` / `StrokePath` with `TW11Path` (lines and elliptic
  arcs) and `CreateFor` (a painter with a given engine), and `TW11PaintEngine` is the base of an engine of one's own.
  W11Demo switches the engine from its title bar, on every page, and from its Settings page.

### Changed

- **IDE**: The Desktops dialog is redesigned: one list of the saved desktops - the one on screen in bold and marked
  *(shown)*, the debug desktop *(debug)* -, with *Apply*, *Save As...*, *Update*, *Rename...*, *Delete...* and *Reset
  Layout* (D6 Studio's default layout) beside it and *Use while debugging* under it. Saving under a name that is
  taken asks first, as do *Update*, *Delete...* and *Reset Layout*. *Set Debug Desktop...* says *(none)* for no debug
  desktop, as the title bar's desktops box does when no desktop is chosen.
- **IDE**: The Desktops button has its own place at the right end of the tool bar row, where it stays unless the
  title bar shows the desktops box. It opens the Desktops dialog, and its arrow drops the list of the saved desktops and *View ▸ Desktops*' commands, the
  same menu as the title bar's desktops box. *View ▸ Toolbars ▸ Customize* no longer offers it, and a customized
  tool bar that had it loses it.
- **Code editor**: The *Clean Uses* refactoring leaves Delphi 6's own units (its RTL, VCL and packages) as they are:
  it no longer offers to remove them or move them to the implementation section. The faded unused-unit hints already
  skip them.
- **Components**: With Direct2D, text is laid out as Windows 11's own controls lay it out - semibold weights, the
  optical sizes of Segoe UI Variable, colour emoji on Windows 8.1 and later -, sharp on the pixel grid, a single line
  centred in its box by its capitals (a button's caption), and rounded clips (a card's corners, a chart's frame) have
  smooth edges. Pie and donut slices and gauge bands are drawn as true arcs with both engines.

### Fixed

- **Components**: Resizing a window no longer leaves stripes of the Windows 11 controls' old edges behind - a card's
  or a pane's right edge and rounded corner at every step of the drag, also in the controls lying on it: a control
  repaints whole when its size changes, with the controls in it (`RedrawOnResize`, on by default).
- **Components**: The standard VCL controls on a backdrop paint up to ten times faster: a Windows 11 control paints
  only the part Windows asks for - a strip of its update region, the ground a child control asks for - instead of its
  whole client area each time. Pages without standard controls repaint faster too.
- **Components**: W11Demo's `build.ps1` gives the compiler the components' folder as the unit path again; it built only
  where a project configuration file of the IDE named that folder.

## [1.1.0.1] - 2026-11-29

### Fixed

- **IDE**: With Borland's CLX components installed, a component editor that looks up a VCL class by its name could
  get CLX's class of the same name: UniDAC's connection editor failed with an access violation. D6 Studio keeps the
  VCL's classes first, as Delphi 6 does for a VCL form, and the Components view no longer offers CLX's components
  for the VCL forms it designs.
- **IDE**: *Component | Install Packages* refuses a run-time only package such as `vclx70.bpl`, which only programs
  use. A package that could not be loaded because another loaded package contains one of its units no longer makes
  every later *Add...* fail until D6 Studio restarts.

## [1.1.0.0] - 2026-11-29

### Added

- **Components**: 100 Windows 11 components for Delphi 6: VCL controls drawn as WinUI 3 draws them - buttons, text, masked
  and font fields, date, time, duration and colour pickers, lists, trees and tree lists, data and property grids, a
  timeline, a navigation pane, menus, command bars, dialogs, cards, an accordion, charts and more - with the window's
  Mica backdrop and title bar and light and dark themes that follow Windows; the task bar's progress, thumbnail buttons
  and jump list, Windows 11's icons as an image list for the VCL's own controls and a layout that follows the window's
  width; on four palette pages (W11 Input, W11 Collections, W11 Status, W11 Layout), and the W11Demo gallery. On a
  form with a Windows 11 backdrop the VCL's own controls are composed with it and keep their text. Setup installs
  them: their packages into `Projects\Bpl`, the design-time one added to Delphi 6's installed packages, their units
  into `Components\W11` on Delphi 6's library path, the gallery into `Demos\W11Demo`. Their sources are in the
  repository's `components\W11` folder.

### Changed

- **Setup**: A new Components page lists the AI assistant, Git and the Windows 11 components, each on by default; what
  is left out is not installed, and an update without a part that was installed takes it out again.
- **IDE**: D6 Studio turns Windows' Data Execution Prevention off for itself where Windows lets a program do so, as
  older design packages and experts may run code they make in memory. *Help ▸ Create Bug Report* names Windows' DEP
  policy.
- **IDE**: The crash log, `error.log`, notes D6 Studio's version with every error, and *Help ▸ Create Bug Report*
  shows which versions logged each error. An error logged before an update is no longer read against the new version's
  map, and its source lines carry a note that they may have moved.

### Fixed

- **Setup**: An update or an uninstallation while a program outside Delphi 6's `Bin` had Delphi 6's run-time packages
  loaded - a program built with run-time packages - stopped half-way, as the packages could not be replaced. Setup and
  the uninstaller now name such programs too and wait until they are closed, before anything changes.
- **IDE**: A file opened in the background while no file was shown - by an expert that opens a project's units, or by
  a change to a project's source with no tab open - left its tab chosen with an empty page; the page now shows.
- **Form designer**: Zooming a form whose panels or pages lie on each other at design time - the W11Demo gallery's
  form among them - was slow, and the IDE stayed sluggish while the form was zoomed: every covered control was painted
  for each picture. The zoomed view now paints only what shows, as the screen does.

## [1.0.9.3] - 2026-11-29

### Added

- **Debugger**: Debugger visualizers. Wherever the debugger shows a value - the value tip, Local Variables, the Watch
  List, the inline values, the Debug Inspector, Evaluate/Modify - a `TDateTime`, `TDate` or `TTime` shows as a date
  and time in Windows' formats with its number after it, a `TColor` by its name (`clBtnFace`, else `$00FF8000`) with a
  swatch of the colour, a `TStringList` its number of lines and its first lines (opened, its lines come before its
  fields; another `TStrings` where function calls are allowed), a Variant its type after its value (a `varDate` as a
  date, a variant array its element type and bounds), and a set opens into its members - an enumeration's every value
  with True or False. The new *Tools ▸ Debugger Options ▸ Visualizers* page turns each on or off; Watch Properties'
  *Use visualizer* shows one watch as before.
- **IDE**: Unit dependency graph. The Diagram tab has a *Units* mode beside *Classes*, and *Project ▸ Unit
  Dependencies* opens it for the active project: every unit the project uses, a line from each unit to the units it
  uses (dashed through its implementation's uses clause), the units of a circular reference and the lines between
  them in red. On a unit it shows that unit, the units it uses and the units that use it. Delphi's and other
  libraries' units are grey boxes of their names, which *Delphi's Units* hides; a unit's box opens to list its two
  uses clauses, and a double click goes to the unit or to the name in the clause. The lines of the chosen unit are
  highlighted. *Why Does A Use B?* in the diagram's menu lists in Search Results every place where A names something
  of B, or the shortest chain of units through which A uses B.
- **IDE**: Bookmarks view. *View ▸ Bookmarks* lists the bookmarks of every open file in the order of the file tabs:
  each bookmark's number, a name you can give it (F2), the file, the line and the line's text. A double click or
  Enter goes to the bookmark. Its tool bar and menu set a bookmark on the caret's line (the first free number) or
  take away the line's bookmarks, go to the previous or next bookmark across all open files, and rename, delete or
  delete all bookmarks. The list follows the bookmarks as the text changes.

### Fixed

- **Setup**: Users can write to Delphi 6's `Lib` and `Projects` folders, as to its `Bin`, so that *Component ▸
  Install Component* and package builds work without administrator rights: Delphi 6's default user package
  (`Lib\dclusr.dpk`) and the packages' output folder (`Projects\Bpl`) are there. Uninstalling puts the folders'
  permissions back.
- **IDE**: *Component ▸ Install Component* and the package editor's *Add* say which folder they cannot write to,
  before they change anything, instead of failing with an error.
- **IDE**: With Borland's Integrated Translation Environment (`dclite70`) installed, the design packages loaded after
  it - Devart's UniDAC among them - put their components on the palette again, and D6 Studio's AI and Git experts load.
  Loading it brought Delphi 6's own IDE core into play, which took over the calls packages make to register their
  components and desktop windows.

## [1.0.9.2] - 2026-11-29

### Added

- **Code editor**: Code inspections: Error Insight also warns about code that compiles but is likely wrong or unclear
  - an object freed outside try ... finally, `raise` of a typecast, `Format` arguments that do not match the format,
  an empty except block, a function that never sets its Result, an override without `inherited`, `Destroy` called
  instead of `Free`, `Exit` in a finally block, a Boolean compared with True or False, a name assigned to itself, an
  empty statement, `with`. Warnings get an amber wavy line and *[Warning]* rows in the Error List, several a quick fix
  (Alt+Enter). The new *Editor Options ▸ Inspections* page turns them on or off, each one too; the colour is the
  themes' new *Warnings* element.
- **Code editor**: *Search ▸ Type Hierarchy* (Ctrl+H, also in the editor's menu) shows the class or interface at the
  caret in the new *Type Hierarchy* view: its ancestors and the classes derived from it, its supertypes (with the
  interfaces it implements) or its subtypes (an interface's implementing classes too), and beside the tree the chosen
  type's members, marked where a method overrides or is overridden. Methods that override an ancestor's or are
  overridden get an icon in the gutter; its tip names the methods and a click goes to them. *Editor Options ▸ Code
  Insight ▸ Show override markers in the gutter* (on).
- **Debugger**: While the program is stopped, the values of the variables each line names stand at the line's end -
  from the routine's `begin` to the line it stopped on, for the frame the Call Stack shows: `I = 3, Limit = 5`, also
  members, elements and dereferences such as `R.X`, `Items[I]` or `P^.Next`. A line where a value changed since the
  last stop is drawn in another colour. *Tools ▸ Debugger Options ▸ General ▸ Show values inline* (on) and *Value
  length*; the colours are the editor themes' *Inline values* and *Changed inline values*.

### Fixed

- **Code editor**: The text on the execution point's line, a breakpoint's line and the error line is drawn in the
  foreground colour its element has in *Editor Options ▸ Color* again, in the editor and in the page's sample. It was
  always black.
- **Code editor**: The tip over an error that Error Insight underlines shows that error's message, and the tip over
  faded unused code shows that code's hint. Before, they showed the file's first error or hint.
- **IDE**: Design packages in Delphi 6's `Bin` folder that add to the IDE's menus - Borland's Integrated Translation
  Environment, or a vendor's package its installer put there - load once the main window is there, as in Delphi 6.
  Before, they loaded earlier and could fail; such a failure could also keep other packages' components off the
  palette and stop D6 Studio's AI and Git experts from loading.
- **Experts**: An expert's menu icons are drawn with their transparent colour left out also when the expert names that
  colour the way Windows' palette functions do (Devart's UniDAC menu showed its icons on a pink square).
- **RTL/VCL**: A page control whose tabs are buttons (`Style` `tsButtons` or `tsFlatButtons`) draws the background of
  its pages again while the visual styles are on. Wizards that hide their tabs that way - Delphi 6's XML Data Binding
  wizard, Devart's UniDAC Migration Wizard - showed their check boxes and radio buttons on black, with older content
  showing through.

## [1.0.9.1] - 2026-11-29

### Added

- **Code editor**: *Search ▸ Call Hierarchy* (Shift+Ctrl+Alt+H, also in the editor's menu and first in a routine's
  Code Lens list) shows the routine at the caret in the new *Call Hierarchy* view: a tree of the routines that call
  it and those that call them, or of the routines it calls and those they call, opened level by level. A virtual
  method's callers include the calls through its ancestor or an override, marked as such. The other side lists the
  chosen routine's calls; a double click goes to the routine or the call.
- **Code editor**: *Search ▸ Peek Definition* (Alt+F12, also in the editor's menu) shows the declaration of the name at
  the caret in a window under its line, without leaving the file: the code below moves down, and the declaration can
  be edited there. A file that is not open opens in the background and closes again if you did not change it. Esc
  or the close box closes the window; its file name opens the file. On a form, Alt+F12 is still *View as Text* /
  *View as Form*.
- **Code editor**: The completion list also offers the types, routines and constants of the units the file does not
  use - the project's, Delphi's and those on the library path -, each marked with its unit, once two characters of
  the name are typed; choosing one adds its unit to the uses clause. *Editor Options ▸ Code Insight ▸ Complete names
  from all units* turns it off.
- **Code editor**: *Search ▸ Go to Symbol* (Ctrl+T) finds any type, routine, method, field, property, constant or
  variable of the project group, the packages beside it and the open files by a part of its name and goes to its
  declaration. It matches the way names are written: `TMF` or `TMaFo` find `TMainForm`, `MF` finds `MainForm`; the best
  matches come first, those in the case you typed before the others. Each row shows the kind's icon, the class a
  member belongs to, and the file and line. With an empty search box it lists the symbols you went to before.

### Changed

- **IDE**: *IDE Insight* finds more: the commands of the code editor's right-click menu (*Complete Class at Cursor*,
  *Add To-Do Item*, *Open File at Cursor* ...), of the buttons and drop-downs at the top of the code editor, the form
  designer, the *Diagram* and the *History* tab (the minimap's switches, the designer's alignments ...), the
  *Diagram* and *History* tabs themselves, and, in a new *Settings* group, every setting of the Options dialogs -
  choosing one opens its page with the keyboard on it. A command found in several places is listed once. With an
  empty search box it lists what you chose before under one heading, *Recently Used*, newest first, each entry with
  its kind (command, file, option ...) at the right. Delete removes the selected entry, and *Clear Recently Used* at
  the end of the list empties it. Its window is only as high as its list needs, up to its full height.
- **IDE**: The *Diagram* tab lays its boxes out again at each zoom: the rows wrap at the window's width, so zooming
  out puts more boxes on a row and zooming in fewer, while the box under the pointer (or in the middle) stays where it
  is. *Zoom to Fit* finds the largest zoom at which the whole diagram fits.
- **Code editor**: In the *Default* key mapping Ctrl+T is *Go to Symbol*; Ctrl+Del deletes the word at the right of
  the caret, as before.
- **Demos**: The OTA demo's self-test checks an expert's binding that leaves its key unhandled on Ctrl+N, and the IDE's
  own binding it looks up on Ctrl+Backspace, as Ctrl+T is now a menu shortcut.

## [1.0.9.0] - 2026-11-29

### Added

- **Code editor**: comments as documentation in the code tips - the tip of a name, a new tip beside the completion
  list's chosen item and the parameter hint show the comment that describes the declaration: the comment above it
  (Delphi 6's own units included), one after it on its line, or a `///` XML doc comment with its summary, result and
  parameters. *Editor Options ▸ Code Insight ▸ Show comments in tips* turns it off.
- **IDE**: *Search ▸ Replace in Files* (Shift+Ctrl+H) replaces a text or a regular expression in the project's files,
  the open files or a folder; the changes show first in the *Refactorings* view and nothing changes before *Apply*.
  *Find in Files* takes regular expressions too.
- **IDE**: the *Refactorings* view has a check box on each file and each change: what is unchecked is left out when
  the changes are applied. Its *Side by Side* button shows the file before and after side by side instead of inline,
  and the view remembers the choice.
- **Code editor**: unused code is faded - units of the uses clauses nothing needs (Delphi's own units are left alone), local variables never used or only
  assigned, private fields, methods and properties, and routines of the implementation nothing calls. Resting the
  pointer on it says why, the *Error List* lists it as hints (not counted as errors), and a quick fix (Alt+Enter, the
  light bulb) removes it - or every unused unit at once. Its colour is the theme's *Unused code*; *Editor Options ▸
  Code Insight ▸ Fade unused code* turns it off.
- **Code editor**: Code Lens - how many places in the project name each declaration: a line above each routine's and
  method's implementation and above each class, record and interface, and a note at the end of the line of each other
  type, field, property, constant and variable; *Code Lens position* puts every count above its declaration or at its
  line's end instead. A click on it lists the places, and choosing one goes there. Its colour is the theme's *Code
  lens*; *Editor Options ▸ Code Insight ▸ Show references (Code Lens)* turns it off.
- **Code editor**: parameter names inside the line - before each argument of a call the name of the parameter it is
  given, as in `Copy(S, Index: 1, Count: 5)`; an argument that already says the name (`Count`, `FCount`, `ACount` for
  `Count`) gets none. *Editor Options ▸ Code Insight ▸ Show parameter names* turns them on.

### Changed

- **IDE**: *Editor Options ▸ Display* has the editor font in a group of its own, its sample beside the font and size.
- **IDE**: the search path boxes - the library and browsing paths of *Environment Options*, the search and debug
  source paths of *Project Options*, the two paths of *Debugger Options*, and the search path of *Install
  Component*, *New Component*, *Import Type Library* and the package editor's *Add* - complete the folder typed after
  the last `;` as you type, and folders dropped on them from Explorer are added to the list. *Find in Files*'
  directory, the package editor's *Add ▸ Requires* package name and both pages' unit file name of *Install
  Component* complete the name too and take a dropped file or folder.
- **IDE**: the submenu of the places to put a view, in every view's menu, is named *Docking*.

### Fixed

- **IDE**: the *Refactorings* view's preview of the changes has the flat frame of the other views' contents.
- **Code editor**: the pointer over a name that Ctrl makes a link stays the hand while the mouse moves on it; it went
  back to the text cursor at once.

## [1.0.8.0] - 2026-11-28

### Added

- **IDE**: *View ▸ IDE Insight* (Ctrl+.) finds what you type among the menu commands, the open, project and recent
  files, the pages of the Options dialogs, the palette's components and your desktops, and runs, opens, places or
  loads the one you choose; what you chose before comes first. The status bar shows its key while it has no other
  message.
- **Code editor**: quick fixes for Error Insight's errors - *Edit ▸ Quick Fix* (Alt+Enter), a light bulb in the gutter
  of the error's line and the right-click menus of the code editor and the Error List offer what can be done, made at once: a misspelled name corrected,
  the unit that declares a name added to the uses clause, a variable or field declared, a missing body written, a
  heading made as its declaration, a missing `;`, `then`, `do`, `of`, `)` or `end` inserted, `=` and `:=` exchanged,
  a `;` before `else` removed.
- **IDE**: *Undo* and *Redo* buttons on the bar at the top of the code editor and the form designer, after the zoom
  buttons.
- **Code editor**: sticky scroll - the first lines of the section, class, routine and blocks around the code in view
  stay at the top of the editor while you scroll through them, in the editor's colours; a click on one goes to it. In
  other languages their folds' first lines stay. *Editor Options ▸ Display ▸ Sticky scroll* (on) with *Max lines* (5),
  and *View ▸ Sticky Scroll*.

### Changed

- **IDE**: *View ▸ Component List* opens the same list dialog as the IDE's other lists: its filter box finds a name
  anywhere in it (or by a mask with `*` and `?`), and each component shows its palette icon at full size; its buttons are *Add to form* and *Close*.

### Fixed

- **IDE**: *Project ▸ Options ▸ Packages ▸ Components* lists the package's components with their palette icons, and has
  one button, *Close*, as the list is only shown.

## [1.0.7.0] - 2026-11-28

### Added

- **IDE**: *Tools ▸ Import Delphi 6 Settings...* takes what D6 Studio keeps apart from Delphi 6 - Environment, Editor
  and Debugger Options, the editor's colours and key mapping, the file types, the To-Do List's filters, the default
  project options, the Tools menu, the history lists and recent files - from Delphi 6, one way, chosen in a tree of
  groups, parts and tools; D6 Studio then offers to restart. A new installation offers it once at its first start.
- **IDE**: *Tools ▸ Environment Options ▸ Experts* manages the DLL experts, which D6 Studio and Delphi 6 share: a check
  box loads or keeps each one, a column tells whether it is loaded, failed to load, loads at the next start or has lost
  its file; *Add...* (or DLLs dropped on the list) takes only real experts, *Remove* takes one off the list and leaves
  its file, *Move Up* / *Move Down* set the order they load in. A change takes effect at the next start.
- **IDE**: the Project Manager's menu on a package has *Package Editor*: it shows that package's editor again after it
  was closed, without making the package the active project (a closed package of the group is opened for it).

### Changed

- **IDE**: D6 Studio shares Delphi 6's list of installed design packages and DLL experts, its library paths (search,
  browsing, package output), its environment variables, its palette arrangement (the pages' order, components moved
  or taken off), its Object Repository, its code templates, its menu templates and its component templates (Delphi 6's
  own files: a template made in either IDE is in both), and the experts' own settings (an expert set up in one IDE is
  set up in the other; what D6 Studio kept of them before is carried over once). A component package, expert or
  library folder installed in Delphi 6 - by its installer or in Delphi 6's IDE - is there at D6 Studio's next start,
  with no migration, and a change made in D6 Studio is made in Delphi 6 too.
- **IDE**: in every view's menu the places to put the view - *Dock Left* ... *Dock in Editor Area*, *Floating* - are
  in a *Dock* submenu.
- **Setup**: the AI assistant and Git experts are registered in Delphi 6's installed packages, so Delphi 6's own IDE
  loads them as well; uninstalling takes them out again.
- **Demos**: the OTA demo's self-test of Delphi 1-3's expert API expects the experts' registry key to be Delphi 6's,
  which D6 Studio now shares.

### Removed

- **Setup**: `migrate.exe`, its *Migrate from Delphi 6* entry in the Tools menu and the migration on Setup's last page:
  *Tools ▸ Import Delphi 6 Settings...* takes their place, and an update deletes an earlier version's `migrate.exe`.

## [1.0.6.4] - 2026-11-28

### Fixed

- **IDE**: a design package that cannot be loaded, or whose registration fails, is recorded in `error.log`, so *Help ▸
  Create Bug Report* shows why its components are missing. Before, such a package stayed listed and checked with no
  trace of the error. Design packages that Delphi 6 lists as *(Untitled)* show their own description.

## [1.0.6.3] - 2026-11-28

### Changed

- **IDE**: the Object Inspector's status line (*Show status bar*) lies inside the property list's frame, under a line,
  as the Components view's does.

### Fixed

- **Sources**: `source\D6Studio.dpr` builds in Delphi 6's IDE: the sources now carry its project options
  (`D6Studio.dof`), which build it with runtime packages - without them the compiler stopped at "File not found:
  'DesignIntf.dcu'".

## [1.0.6.2] - 2026-11-28

### Changed

- **IDE**: the tool bars of the views - Project Manager, File Explorer, package editor, Resources, Refactorings,
  Macro Library, Metrics - have small buttons with their icons only; a button's command is in its hint. The
  Project Manager's *Activate* and the File Explorer's *Show* have a separator before them.
- **IDE**: the places in the Browser's *References* and the changes in the Refactorings view carry the *Go to Line*
  icon, where an empty space was.

### Fixed

- **IDE**: *View ▸ Browser* opens at once: on a large project it kept the IDE busy for about a minute while it
  filled its Classes view.

## [1.0.6.1] - 2026-11-28

### Added

- **IDE**: a *File Explorer* view (*View ▸ File Explorer*, a tab beside the Project Manager): the files and folders
  of the active project's folder and of folders you pin, with a filter box and *Show* switches for Delphi's files
  only, the build output and hidden files. The project group's files are in bold, open files with unsaved changes
  carry the file tabs' green dot, and files made, renamed or deleted on the disk show at once. A double click opens a
  file - a project as a project, a program, image or archive with its program in Windows. Its menu adds a unit or
  resource script to the active project, makes files and folders, renames (a unit through *Rename Unit*), deletes to
  the Recycle Bin, copies the path, shows the file in Explorer, opens a command prompt in the folder and searches it
  with *Find in Files*; *Locate Active File* and *Follow the Editor* choose the file the editor shows. A file dragged
  out of it goes where one from Explorer would.
- **IDE**: files dropped on the Project Manager go into the active project (units and resource scripts; other files
  open).
- **IDE**: a *Preview* tab on Markdown files (`.md`, `.markdown`) beside *Code*: the file rendered as it is in the
  editor, unsaved changes included - headings, emphasis, lists and task lists, quotes, tables, rules, pictures beside
  the file, and code blocks coloured as the code editor colours them. A link to a heading scrolls there, one to another
  Markdown file opens its preview, one to another file opens it in the IDE, a web address opens in the browser. Text
  can be selected and copied (*Edit ▸ Copy*, *Select All*), the zoom bar and Ctrl + wheel zoom it, F12 switches
  between the code and the preview. Its menu opens or copies the link under the pointer and *Show Code* goes to the
  line of the Markdown it shows.
- **Code editor**: Markdown files are highlighted - headings, emphasis, code, links and the marks of lists and quotes.

### Changed

- **IDE**: *Help ▸ Check for Updates* shows a release's notes with their links as their text, a numbered list's items one a
  line and a table's cells a tab apart.

### Removed

- **IDE**: *View ▸ Diagram* and *View ▸ History*: the *Diagram* and *History* tabs under a file's page show them.

## [1.0.6.0] - 2026-11-28

### Added

- **IDE**: a filter box above the list of *View ▸ Units*, *View ▸ Forms*, *Remove From Project* and the other dialogs
  that list names to choose from: only the names that hold the typed text (or match a mask with `*` and `?`) remain,
  those that start with it first; the arrow keys move in the list while typing.
- **IDE**: code metrics, as in RAD Studio: *Project ▸ Metrics* measures every routine, class and unit of the
  project - size, cyclomatic complexity, nesting, inheritance, coupling and cohesion, Halstead's measures and a
  maintainability index - and the new *Metrics* view shows them as a tree with a column per metric, the values
  outside their limits in colour, sortable by any column, exported as HTML or CSV. Their limits and aggregations
  are set in *Environment Options ▸ Metrics*.

### Changed

- **IDE**: dragging a view shows dock guides, as in Visual Studio: at the window's edges and in the middle of the
  group, floating window or editor under the pointer. A view docks only when dropped on a guide; dropped anywhere
  else - over the main window too - it floats, and a floating window can be moved over the IDE without docking.
- **IDE**: the Components view has no filter box any more: type in its list to filter it (Backspace takes a letter
  back, Esc clears the filter). A status line below the list shows the filter and how many components it leaves.
  The components you have added from it before are in bold in the current look too, not only in the classic one.
- **Code editor**: the line numbers between line 1 and the caret's line show on every 5th line instead of every 10th
  (*Editor Options ▸ Display ▸ Line numbers ▸ Every 5th line*).

## [1.0.5.1] - 2026-11-28

### Added

- **Code editor**: a macro recorder. *Edit ▸ Macros* and a *Macros* drop-down on the code view's tool bar record a
  keystroke macro (Shift+Ctrl+R; the command becomes *Stop Recording Macro* meanwhile), play it (Shift+Ctrl+P) and
  play it repeatedly - a number of times, or until the end of the file -, all of it one undo step. Every recording is
  kept in the new *Macro Library* view (*View ▸ Macro Library*) and from one start to the next: choose a macro there
  to make it the one Shift+Ctrl+P plays; rename, delete and reorder macros, and export them to or import them from
  `.d6macros` files (also by dropping such files on the list).

### Changed

- **Code editor**: the line numbers show the number of line 1, of every 10th line and of the caret's line, and a dot
  on the other lines; *Editor Options ▸ Display ▸ Line numbers* is now a drop-down - *Every 10th line* (the default),
  *Every line* or *Hidden* - in the place of the check box.

## [1.0.5.0] - 2026-11-27

### Added

- **Code editor**: refactorings, in *Edit ▸ Refactor*, the *Refactor* button on the code editor's bar and under
  *Refactoring* in the code editor's menu: *Rename*
  (F2) a variable, routine, method, field, property, type or parameter everywhere the project uses it - forms
  included: a component, an event handler or a form's class is renamed in the form files too; *Declare Variable*
  (Shift+Ctrl+V) and *Declare Field* for a name not declared yet, with its type guessed; *Find Unit* (Shift+Ctrl+A)
  adds the unit that declares a name to the uses clause; *Extract Method* (Shift+Ctrl+M) makes the selected
  statements a method or routine of their own, with the parameters they need; *Introduce Variable* and *Inline
  Variable*; *Change Parameters* (Shift+Ctrl+X) adds, removes, reorders and edits a routine's parameters and changes
  every call; *Extract Resource String* (Shift+Ctrl+L); *Extract Constant* names a number, a string or a constant
  expression; *Convert to Format* turns a string concatenation into a call of `Format`; *Implement Methods* adds the
  methods of a class's interfaces and overrides of its ancestors' virtual methods; *Encapsulate Field* puts a field
  behind a property; *Complete Case* adds a branch for every value of an enumeration a case statement lacks; *Remove
  With* names what a with statement gave through its expression; *Clean Uses* removes the units a unit does not need
  and moves those only its implementation needs; *Safe Delete* deletes a declaration nothing uses; *Const Parameters*
  makes the parameters a routine never changes `const`; *Rename Unit* renames a unit, its file and its form's file;
  *Move to Unit* moves a type, routine, constant or variable - with the declarations only it used - into another
  unit and updates the uses clauses; *Pull Members Up* and *Push Members Down* move members of a class into its
  ancestor or its descendants. Each shows its changes first in the new *Refactorings* view - every file and line,
  and the file before and after compared as in the *History* tab - and makes them when you click *Apply*; an open
  file's changes are undone in one step.
- **Code editor**: *Sync Edit* (*Edit ▸ Refactor*, the selection button): the names that occur more than once in the
  selected text are linked, and typing over one changes them all; Tab goes to the next name, Esc ends it.
- **Code editor**: the minimap can show the entire file, squeezed to its height, instead of the strip that scrolls
  with the code in view (still the default): *Editor Options ▸ Display ▸ Scroll bars ▸ Layout*. *Large minimap*
  beside it draws the minimap twice as large and wide, its characters in the shapes of the editor's font, for big
  screens. A drop-down button at the right end of the
  code editor's bar has all four switches: show or hide the minimap, its preview, the entire file and the large size.
- **IDE**: a hidden view that has slid out from the window's edge can be resized: drag its inner edge, marked by a
  thin line. When you pin it again, it docks at that size.
- **IDE**: *Help ▸ Create Bug Report...* writes `bugreport.txt` and opens it, ready to attach to an issue on GitHub:
  the errors in `error.log`, grouped, each with its call stack (procedures and lines from D6 Studio's map, and the
  source lines around them when the sources are at hand), your Windows, monitors and code page, Delphi 6 and its
  patch, and the design packages and experts in use. **Setup** installs `bugreport.exe`, which does the same from the
  command line (`bugreport -?`).

### Changed

- **IDE**: a file tab shows its close box only while the pointer is on the tab, as a grey square with a white cross
  like the close box of the docked views; it turns red under the pointer. In its place a modified file's tab shows a
  green dot, the others a light grey one; the title no longer ends in `*`.
- **IDE**: the line that marks the chosen tab - of the file tabs, the docked views, *Code* / *Design* and the
  Object Inspector - is 1 px thick instead of 2.
- **IDE**: the close box and the pin on a docked view's caption are 1 px smaller, with their cross and pin exactly in
  the middle, and the caption is 1 px taller so that they sit in its middle. The close box shows only its cross, in
  the caption's text colour, and turns red under the pointer; the pin is smaller.
- **Code editor**: a 1 px line separates the scroll bars from the code and the minimap - along the vertical bar's
  left edge and the horizontal bar's top -, and the minimap from the code.
- **Code editor**: a file whose text is back to what was last saved - by undo or by typing or deleting it back - no
  longer counts as modified: its tab loses the modified dot, and closing it does not ask to save.
- **IDE**: when *Help ▸ Check for Updates* finds nothing newer, it says whether you have the latest version or a
  build newer than the latest release. The command has an icon in the Help menu now, and a line separates *About*
  from it.

### Fixed

- **Form designer**: closing a form while one of its editor windows was open (the action list, collection or menu
  editor ...) could end in an access violation.
- **IDE**: in the trees with check boxes - the Watch List and *Migrate from Delphi 6* - the frame of the chosen item
  is whole: the check box's cell hid its left edge.
- **Code editor**: with *Cursor beyond EOF* on, the minimap's box of the lines in view no longer shrinks or
  disappears when the code is scrolled past its last line.
- **Code editor**: the tip of the code a folded line hides has the editor theme's background, so its text stays
  readable in a dark theme.

## [1.0.4.1] - 2026-11-27

### Added

- **IDE**: views dock inside the editor area too, under the file tabs, beside the code editor or the designer: drop
  a view over the editor and it docks at the side of the page it is nearest to - left, top, right or bottom -, or
  choose *Dock in Editor Area* in the view's menu. These areas have tabbed groups, splitters and auto hide like the
  others, and desktops keep them.
- **Form designer**: snap lines by text: a control you move snaps its caption's or text's baseline onto another
  control's - a label beside an edit, a combo box, a check box or a button - and the start of its text onto where
  another control's text begins, shown by a dashed line (*Environment Options ▸ Designer ▸ Snap lines ▸ Snap to
  captions and text*, on).

### Changed

- **IDE**: a view dropped over the editor docks inside the editor area instead of floating: to float it, drop it
  outside the main window or choose *Floating* in its menu.
- **IDE**: the *Window* menu is now *Tabs*: *Next Tab* (Ctrl+Tab) and *Previous Tab* (Ctrl+Shift+Tab) go through
  the file tabs in their order, then come the open files, then the windows outside the main window - floating
  views and the components' design windows -, one of which comes to the front when you choose it.

## [1.0.4.0] - 2026-11-27

### Added

- **Code editor**: flow-control words - `Exit`, `Break`, `Continue`, `Halt`, `Abort`, `raise` and `goto` - stand
  out in a colour of their own (red and bold in Light), and identifiers you list in *Editor Options ▸
  Highlighting ▸ Custom identifiers* in another (purple in Light). Both are elements of the colour themes (*Flow
  control*, *Custom identifier*); themes made earlier get Light's or Dark's colours for them.
- **Code editor**: *Edit ▸ Line* has *Upper Case*, *Lower Case* and *Toggle Case* (the selection, else the word at
  the caret), *Sort Lines* (again: in reverse order) and *Surround With* ▸ *begin ... end*, *try ... finally*, *try
  ... except*.
- **Code editor**: a small button after the selected text opens a menu of what applies to a selection: cut and copy,
  comment, indent, duplicate and move the lines, change their case, sort them, surround them, format them (*Editor
  Options ▸ Display ▸ Selection button*, on).
- **IDE**: the file tabs can go into several rows instead of one row with a list button (*Editor Options ▸ Display ▸
  Multi-line file tabs*).
- **Debugger**: the CPU view has a menu: *Copy* (Ctrl+C) the selected lines - several can be selected now -,
  *Copy Lines...* a number of lines from the selected one (also code and memory beyond what the pane shows), *Copy
  All*, *Open in Editor*, and *Go to Address...* (Ctrl+G).
- **Form designer**: *Hide Non-Visual Components* on the designer's tool bar and in the *Edit* menu hides or shows
  the non-visual components' tiles on every form; it is Delphi 6's *Environment Options ▸ Designer ▸ Show
  non-visual components* the other way round, which now works.
- **IDE**: boxes that take a file or folder name - in Tool Properties, Run Parameters, Install Component, New
  Component, Import Type Library and the directories of Project and Environment Options - complete the name as you
  type and take a file or folder dropped on them from Explorer.
- **IDE**: the search path editor (the *...* of a search path) has *Edit as text*, takes folders dropped on it from
  Explorer, and has *Make Relative* (to `$(DELPHI)` or the project's folder) and *Make Absolute* for the selected
  folder.
- **IDE**: *Component ▸ Install Packages* has *Show in Folder*, which opens Explorer with the package selected.
- **IDE**: *Tools ▸ Configure Tools* has *Export...* and *Import...*: the tools saved to a file, and the tools of
  such a file added to the list - those it has already left out.

### Fixed

- **IDE**: the drop-down arrows of *Back* and *Forward*, before the file tabs, open the list of places again; they
  opened nothing.
- **IDE**: a file tab scrolled under the file tabs' scroll arrows no longer shows around them.
- **Code editor**: its menu no longer ends in an empty *Git* submenu, before the Git expert's own.
- **IDE**: with GExperts' dialog enhancements turned on, *Tools ▸ Configure Tools ▸ Add / Edit* no longer raises an
  access violation.

## [1.0.3.4] - 2026-11-27

### Added

- **Code editor**: a minimap between the code and the vertical scroll bar shows the file in miniature in its
  colours, with the lines in view in a box, the caret's line, the selection, search matches and errors. Click to
  jump there, drag the box to scroll; the pointer over it shows the code around that line in a tip. *Editor
  Options ▸ Display ▸ Scroll bars ▸ Minimap* chooses *Enabled + preview* (the default), *Enabled* (no tip) or
  *Disabled*.
- **Code editor**: Pascal code folds as in RAD Studio: the unit's `interface`, `implementation`,
  `initialization` and `finalization` sections, each routine from its heading (its `var` section and nested
  routines inside), and a `uses` clause over several lines - besides types, statement blocks, `{$REGION}`s,
  `{$IFDEF}` blocks and comments as before. A folded line ends in a box with `...`; the pointer resting on the
  box shows the code it hides in a tip, in the editor's colours (*Editor Options ▸ Display ▸ Fold preview*
  turns it off). RAD Studio's other folding keys come with it: Shift+Ctrl+K C folds the classes, G the
  sections, N the unit, P the nested routines, R the regions, and O turns code folding on or off; *Edit ▸
  Folding* and the editor's menu have them too, *Code Folding* checked while it is on.

### Changed

- **Code editor**: *Fold Methods* (Shift+Ctrl+K M) folds each routine from its heading, and *Fold All*
  (Shift+Ctrl+K F) folds every level, so a block unfolded shows the blocks inside it folded.

### Fixed

- **Code editor**: turning code folding off shows the lines that were folded; they stayed hidden before.

## [1.0.3.3] - 2026-11-27

### Changed

- **Code editor**: code folding and the modified line indicators (the change bars) are on by default
  (*Editor Options ▸ Display ▸ Margin and gutter*). Settings that already turn them off keep them off.
- **Form designer**: a tool bar at the top of the design view holds the designer's commands: *Scale...*,
  *Tab Order...*, *Creation Order...*, *Flip Children* (its arrow offers *All* and *Selected*), *Lock
  Controls*, *Bring to Front*, *Send to Back*, *Align...*, *Size...*, *Align to Grid* and the ten
  alignments, each enabled when it applies to the selection.
- **Form designer**: *Align to Grid*, *Flip Children ▸ All* and *Selected* have icons, and *Align...*
  and *Scale...* new ones, in the menus too.
- **IDE**: tool bar separators are drawn in the lighter grey of the menus' separators.

### Fixed

- **Form designer**: *Align to Grid*, *Bring to Front*, *Send to Back* and *Flip Children ▸ Selected* are
  disabled while no control is selected (they never act on the form itself), and *Flip Children ▸ All*
  while the form has no control.

### Removed

- **IDE**: the floating Alignment Palette, with *View ▸ Alignment Palette* and its tool bar button; its
  buttons are on the design view's bar. *Edit ▸ Align...* stays.

## [1.0.3.2] - 2026-11-27

### Added

- **Setup**: installs two demos into Delphi 6's `Demos` folder: `ModernDemo`, a tour of the
  modernized RTL/VCL - per-monitor DPI, Unicode, the current dialogs and look, the Windows API -, and
  `OtaDemo`, the Open Tools API demo. Uninstalling removes them.
- **Demos**: ModernDemo, in the style of Windows 11's Settings: a sidebar of five areas, each a page of
  cards, Windows' stock icons drawn at each size, a layout that follows the window. The OTA demo, which
  exercises the Open Tools API in D6 Studio and in Delphi 6's IDE - Delphi 6's experts in a package
  and in a DLL, Delphi 1-3's expert API and a version control manager -, is part of the demos too.
- **RTL/VCL**: an image list can hold its images drawn at more than one size - 20, 24 and 32 pixels
  for 16-pixel images - and show the ones drawn for the display scale instead of enlarging the
  16-pixel images: `AddImageListResolution`, `LoadImageListResolutions` (from resources named
  `NAME_20`, `NAME_24` ...) and `ClearImageListResolutions` in `ImgList`. At a scale without its own
  size the list makes its images from the next larger size. Forms are unchanged: the images come
  from code.
- **RTL/VCL**: `ShellAPI` declares `SHGetStockIconInfo`, Windows' stock icons with their `SIID_`
  numbers, and `SHDefExtractIcon`, which gives an icon at any size.

### Fixed

- **IDE**: in a package's *Project ▸ Options ▸ Directories/Conditionals*, Tab now goes from top to
  bottom; it skipped the BPL output directory, which is the first row for a package.
- **RTL/VCL**: inserting or moving an image in an image list that follows the display scale no
  longer makes its other images again from their scaled copies, which softened them a little and
  dropped their alpha.

## [1.0.3.1] - 2026-11-26

### Changed

- **IDE**: *Tools ▸ Environment Options ▸ Preferences ▸ User interface* is wider: its font boxes
  show long font names whole, and *Dialogs* its whole entry. The font and *Dialogs* boxes open a
  list as wide as their longest entry.

## [1.0.3.0] - 2026-11-26

### Added

- **IDE**: *Project ▸ Options ▸ Application ▸ DPI awareness* chooses what a program's manifest says
  about the display scale: unaware, system aware, per monitor, or per monitor V2.
- **IDE**: *Project ▸ Options ▸ Application ▸ Execution level* chooses the rights a program asks
  for when it starts: as invoker (the default), highest available, or require administrator - for
  an installer or an updater that must run as administrator.

### Changed

- **IDE**: *File ▸ New ▸ Console Application* links the project's resource file (`{$R *.res}`), so a
  console program gets its icon and D6 Studio's manifest like any other program.

### Fixed

- **IDE**: programs built by D6 Studio are per-monitor V2 DPI aware by default, so their text stays
  sharp on a monitor scaled above 100 %. Before, their manifest had no DPI awareness and Windows
  stretched their windows there, blurring them. The next compile of a project updates its manifest.
- **IDE**: the manifest D6 Studio gives a program now also declares Windows Vista to 11
  compatibility, `asInvoker` and long paths, as `ModernMan`'s does. Windows no longer reports
  version 6.2 to such programs, no longer redirects their writes into Program Files and HKLM to
  the VirtualStore, and no longer asks for elevation because of a program's name.
- **IDE**: when a program uses `ModernMan`, `ModernManUtf8` or `XPMan`, or has a manifest of its
  own, the warning in *Messages* names only what the project's options ask for and that manifest
  does not declare. Before, it named the UTF-8 code page even when the manifest declared it.
- **IDE**: a program whose project source does not link its resource file (`{$R *.res}`) gets no
  manifest from D6 Studio, and *Messages* now says so at every build, with what the options ask for
  that it therefore does not get and how to give it a manifest. Before, nothing was said.
- **IDE**: a program's sources are compiled in the code page the program runs in, which its
  manifest decides: in the system code page when it has no manifest, or one of its own without
  UTF-8. Before, the default *Target Windows* compiled them for UTF-8 anyway, and their text beyond
  ASCII showed garbled.
- **IDE**: a program that links a manifest of its own in another resource file no longer also gets
  D6 Studio's, which Windows used in its place.
- **RTL/VCL**: the manifests of `ModernMan` and `ModernManUtf8` are language-neutral. A program
  that links another manifest as well - one D6 Studio wrote into the project's `.res`, compiled in
  Delphi 6's IDE - now gets the compiler's "Duplicate resource(s)" message, where Windows silently
  used the other manifest.
- **Code editor**: Pascal code no longer turns all into the reserved words' colour from a line
  ending in a reserved word (`finally`, `begin`, `try` ...) to the end of the file. It could happen
  while scrolling after an edit far above, such as the empty event handlers that saving removes.

## [1.0.2.2] - 2026-11-26

### Fixed

- **RTL/VCL**: pressing Alt no longer erases buttons, check boxes and radio buttons, leaving only
  the underlines of their access keys - in D6 Studio's dialogs and in programs built with the
  modernized VCL. It was a bug of Delphi 6's VCL with the visual styles.

## [1.0.2.1] - 2026-11-26

### Changed

- **IDE**: the update dialog shows the release notes of every version since the one you have, newest
  first, not only those of the latest release, in the fixed-size font.
- **IDE**: the font of the debugger's views is now the *Fixed-size font* of *Tools ▸ Environment
  Options ▸ Preferences ▸ User interface*, next to the UI font; it is no longer on *Debugger Options ▸
  General*. A font chosen there before is kept. The UI font's name and size share one row.

## [1.0.2.0] - 2026-11-26

### Added

- **IDE**: *Help ▸ Check for Updates...* looks for a newer release of D6 Studio on GitHub, and D6
  Studio also looks once a day when it starts (*Tools ▸ Environment Options ▸ Preferences ▸ Check
  for updates at start-up*, on by default). When there is one, a dialog shows its release notes;
  *Update* downloads its setup, checks it against the release's SHA-256, closes D6 Studio - asking
  about unsaved files as usual - and starts the setup, which updates D6 Studio in place and keeps
  its settings.

## [1.0.1.1] - 2026-11-26

### Fixed

- **IDE**: a click on another tab of the dock group you are working in no longer makes the group's
  title bar flash grey.

## [1.0.1.0] - 2026-11-26

### Changed

- **Code editor**: on the Color page, the names by kind (Type, Routine, Property, Field, Variable,
  Local variable, Parameter, Constant, Unit) and the completion list's kinds can now be bold,
  italic or underlined, and the editor keeps those styles while you type.

## [1.0.0.0] - 2026-11-25

The first release.

### Added

- **IDE**: an IDE for Delphi 6 projects in one main window. The code editor and the form designer
  are its pages, and every tool view docks in tabbed groups, with auto hide, floating groups and
  desktops. It keeps Delphi 6's menus, default keys and key mappings, option pages and dialogs; it
  compiles with Delphi 6's compiler and loads Delphi 6's design packages and experts, Delphi 1-3's
  experts and version control managers included.
- **IDE**: the look of the running Windows - visual styles, flat menus and tool bars, modern icons,
  light and dark themes - and UTF-8 as its code page, so captions, property values and file names
  can hold any character.
- **Code editor**: files in any encoding (UTF-8, UTF-16 or any code page), colour themes, names
  coloured by kind, code folding, a navigation bar, multiple carets, highlighting of brackets,
  blocks and names, markers on the scroll bar, typing aids and zoom. Every unit has a class
  diagram, and every file a history of its versions, compared with the current text.
- **Code insight**: Error Insight in Delphi 6's compiler's words, completion while you type, tips
  coloured as code, and value tips as trees while the program is stopped.
- **Formatter**: *Format Source* and *Format Project Sources* with RAD Studio's formatter options
  and presets; a result that would not keep every token changes nothing.
- **Form designer**: forms designed in the main window in the frame they have at run time, with
  live moves and sizes, zoom, snap lines, undo and redo, and the form positioner. Captions and
  strings take any character.
- **Object Inspector**: check boxes for Boolean values, pictures of the *Align* and *Alignment*
  values, and Unicode string and WideString values.
- **Projects**: sources in UTF-8 or UTF-16 compile; resource scripts are compiled when they change;
  *View ▸ Resources* edits the project's `.res`. Built programs get a manifest for the visual
  styles, a modern program header and, by default, UTF-8 as their code page (*Project ▸ Options ▸
  Application ▸ Target Windows*); new projects get a modern icon; a Win64 target builds with the
  newest RAD Studio's compiler.
- **Debugger**: Local Variables and the Watch List open objects and records as trees, and the debug
  views keep what you opened from one stop to the next.
- **Experts**: experts' windows dock like D6 Studio's own views, and unloading an expert package is
  safe. Two experts of D6 Studio's own: the AI assistant (*View ▸ AI Assistant*), a chat that
  reads, edits and compiles the code and changes forms, asking before every change; and Git
  (*View ▸ Git*, *View ▸ Git History*): the changes, history, diffs and blame of the project's
  repository.
- **migrate**: carries an existing Delphi 6 configuration - options, packages, experts, tools and
  environment variables - into D6 Studio's settings, from Setup's last page or the *Tools* menu.
- **RTL/VCL**: Delphi 6 Update 2's RTL and VCL, modernized and binary compatible: existing DCUs and
  packages still link and load. UTF-8 as a program's code page (`ModernManUtf8`); per-monitor DPI
  awareness V2 (`ModernMan`); the Common Item Dialog, task dialogs, the modern folder picker and
  Explorer's list and tree views; placement on every monitor; the Windows API up to Windows 11;
  FastMM4 as the memory manager; fixes of Delphi 6 bugs.
- **Setup**: installs into an installed Delphi 6 with Update 2 and patches its RTL/VCL in place
  from differences only, after checking every file it patches; it backs up what it replaces, and
  uninstalling gives Delphi 6 its own files back. A newer setup updates D6 Studio in place and keeps
  its settings. It also installs Microsoft's WinHelp viewer, which shows Delphi 6's help on
  Windows 10 and 11.

[Unreleased]: https://github.com/iznoguuud/d6studio/compare/v1.1.0.2...HEAD
[1.1.0.2]: https://github.com/iznoguuud/d6studio/compare/v1.1.0.1...v1.1.0.2
[1.1.0.1]: https://github.com/iznoguuud/d6studio/compare/v1.1.0.0...v1.1.0.1
[1.1.0.0]: https://github.com/iznoguuud/d6studio/compare/v1.0.9.3...v1.1.0.0
[1.0.9.3]: https://github.com/iznoguuud/d6studio/compare/v1.0.9.2...v1.0.9.3
[1.0.9.2]: https://github.com/iznoguuud/d6studio/compare/v1.0.9.1...v1.0.9.2
[1.0.9.1]: https://github.com/iznoguuud/d6studio/compare/v1.0.9.0...v1.0.9.1
[1.0.9.0]: https://github.com/iznoguuud/d6studio/compare/v1.0.8.0...v1.0.9.0
[1.0.8.0]: https://github.com/iznoguuud/d6studio/compare/v1.0.7.0...v1.0.8.0
[1.0.7.0]: https://github.com/iznoguuud/d6studio/compare/v1.0.6.4...v1.0.7.0
[1.0.6.4]: https://github.com/iznoguuud/d6studio/compare/v1.0.6.3...v1.0.6.4
[1.0.6.3]: https://github.com/iznoguuud/d6studio/compare/v1.0.6.2...v1.0.6.3
[1.0.6.2]: https://github.com/iznoguuud/d6studio/compare/v1.0.6.1...v1.0.6.2
[1.0.6.1]: https://github.com/iznoguuud/d6studio/compare/v1.0.6.0...v1.0.6.1
[1.0.6.0]: https://github.com/iznoguuud/d6studio/compare/v1.0.5.1...v1.0.6.0
[1.0.5.1]: https://github.com/iznoguuud/d6studio/compare/v1.0.5.0...v1.0.5.1
[1.0.5.0]: https://github.com/iznoguuud/d6studio/compare/v1.0.4.1...v1.0.5.0
[1.0.4.1]: https://github.com/iznoguuud/d6studio/compare/v1.0.4.0...v1.0.4.1
[1.0.4.0]: https://github.com/iznoguuud/d6studio/compare/v1.0.3.4...v1.0.4.0
[1.0.3.4]: https://github.com/iznoguuud/d6studio/compare/v1.0.3.3...v1.0.3.4
[1.0.3.3]: https://github.com/iznoguuud/d6studio/compare/v1.0.3.2...v1.0.3.3
[1.0.3.2]: https://github.com/iznoguuud/d6studio/compare/v1.0.3.1...v1.0.3.2
[1.0.3.1]: https://github.com/iznoguuud/d6studio/compare/v1.0.3.0...v1.0.3.1
[1.0.3.0]: https://github.com/iznoguuud/d6studio/compare/v1.0.2.2...v1.0.3.0
[1.0.2.2]: https://github.com/iznoguuud/d6studio/compare/v1.0.2.1...v1.0.2.2
[1.0.2.1]: https://github.com/iznoguuud/d6studio/compare/v1.0.2.0...v1.0.2.1
[1.0.2.0]: https://github.com/iznoguuud/d6studio/compare/v1.0.1.1...v1.0.2.0
[1.0.1.1]: https://github.com/iznoguuud/d6studio/compare/v1.0.1.0...v1.0.1.1
[1.0.1.0]: https://github.com/iznoguuud/d6studio/compare/v1.0.0.0...v1.0.1.0
[1.0.0.0]: https://github.com/iznoguuud/d6studio/releases/tag/v1.0.0.0
