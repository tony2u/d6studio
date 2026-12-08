# W11Demo - the Windows 11 components

A gallery of the Windows 11 components (`..`, the folder above, beside their sources; D6 Studio's
Setup installs it into Delphi 6's `Demos\W11Demo`): one window with the Mica backdrop and a title bar
of its own, a navigation pane at the left and a page for each group of controls.

## Building

The modernized RTL/VCL must be installed in Delphi 6 (D6 Studio's Setup, or the patch's
`patch.ps1`).

```powershell
.\build.ps1          # bin\W11Demo.exe
.\build.ps1 -Run     # and start it
```

`build.ps1` compiles the components from their sources in `..` when they are there, else from the
units Setup installed in Delphi 6's `Components\W11`.

In D6 Studio or Delphi 6, open `W11Demo.dpr`. Installed by Setup, it builds as it is: the
components' units are on Delphi 6's library path. Beside the sources, add `..` to
**Project | Options | Directories/Conditionals | Search path** first. With the components' packages
installed (Setup's, or yours: `..\README.md`, section 2), the form opens in the designer with every
control.

## What to try

| Page | Shows |
|---|---|
| Home | text blocks in the type ramp, an info bar, cards |
| Overview | some twenty kinds of control on one page: buttons, toggles, checks, radios, text, combo and number boxes, a slider, a rating, progress, badges, an info bar, a selector bar, chips, a person picture, a gauge, a chart, a stepper, a pager (the README's picture) |
| Basic input | the four kinds of buttons, check boxes (one with three states), radio buttons, toggle switches, a slider with ticks |
| More input | a drop-down button, a split button, toggle buttons (right-click the card for a Windows 11 menu), ratings, an auto-suggest box, a breadcrumb bar, a selector bar, a segmented control, info badges and person pictures |
| Text and input | a text box, a password box, a number box, combo boxes - each with a header -, every text style |
| Date and time | a calendar view, a calendar date picker, time pickers (the locale's clock; 24 hours in five-minute steps) |
| Progress | progress bars (a value set by the slider, indeterminate, paused, error) and rings |
| Collections | a list view (the switch turns on multiple selection), a tree view |
| Navigation and commands | a command bar (Copy and Print in its **...** menu), a tab view whose **+** adds tabs at run time |
| Layout | expanders that open and close, the four info bars (Success has an action) |
| Settings and panes | settings cards, a settings expander with rows, a split view whose pane opens over the content, all in a scroll viewer |
| Dialogs and tips | a content dialog holding a card designed on the form, a message dialog, a teaching tip pointing at a button |
| Ranges, pages and charts | a menu bar from a `TMainMenu`, a range selector, a vertical slider, a pips pager, radio buttons in two columns, a shimmering skeleton, line, area and bar charts, sparklines |
| Grids | a grid view of tiles, a flip view, a data grid of 40 rows (click a header to sort, drag its edge to size a column, F2 or a double click edits a cell) |
| Colours and tokens | the colour picker (spectrum, hue slider, RGB fields, hex), the colour picker button with alpha, a tokenizing text box with suggestions |
| Flyouts and notifications | a flyout holding a card designed on the form, notifications of the four severities, Windows' own notifications (**System**: a message with a reply box and two buttons; **With progress**: a download whose bar moves in the notification, with a Cancel button - what is clicked or typed there shows on the page), the task bar button's progress, a tray icon, a jump list (**Apply the jump list**, then right-click the program on the task bar: its tasks open the gallery at a page) and thumbnail buttons (point at the program's task bar button) |
| Panels | a stack panel, a wrap panel, a uniform grid, a grid of Auto, star and double-star columns, headered content, a viewbox, an image, a card with a shadow |
| More text input | text areas (wrapping, the overlay scroll bar), shortcut boxes (press keys), a date range picker, an editable combo box |
| Commands | a tabbed command bar (Home, Insert, View), the command palette (Ctrl+Shift+P or the button) over the menu and its own commands |
| Pages, chips and steps | pagers (numbers, a number box), filter chips (one or several), a stepper with Back / Next, a status bar at the foot |
| Docking and splitting | a dock panel with a splitter, a drop area for files from Explorer, a list / details view (make the window narrow: one pane at a time) |
| Gauges and pie charts | a pie and a donut chart, an interactive radial gauge (drag or the arrow keys) driving a second one |
| Fonts, masks and durations | font pickers (every font in its own face; typing filters) and a line in the chosen font, masked text boxes (a phone number, a date, a postal code), duration pickers |
| Tree list and timeline | a tree list of files in four columns (click a header, drag its edge), an activity timeline grouped by day |
| Properties and accordion | a property grid in three categories (text, colour, choice, boolean, number, date; Enter or F2 edits), an accordion of three expanders (opening one closes the others) |
| Busy, empty and metrics | a busy overlay over a card (with Cancel) or the whole window for three seconds, an empty state, metric tiles with sparklines, a year's heat map (click a day) |
| Swatches, glyphs and layouts | colour swatches that set the accent colour (the **+** picks one of your own), a standard `TToolBar` drawn from a glyph image list, an adaptive layout (narrower than 1100 pixels, the second card goes) |
| Standard VCL controls | the VCL's own controls on the backdrop - a tool bar, a button, check boxes, radio buttons, a label, an edit, a combo box, a group box, a panel, and on a card a list box, a memo, a list view, a tree view, a track bar, a progress bar, a date picker, a static text -, composed by TW11Window; the switch at the top shows them without |
| Your own control | TW11SampleChip, the worked example of `..\README.md`'s "Writing controls of your own": chips a click chooses (the line under them lists the chosen ones), whose close button or Delete hides them, one without a close button, one disabled; **Bring the chips back** shows them again |
| Settings | the theme (system, light, dark), the backdrop (none, Mica, Mica Alt, Acrylic), the accent colour, the drawing engine (Automatic - Direct2D and DirectWrite where Windows has them -, GDI+, Direct2D) |

The search box in the title bar finds a page: Ctrl+E reaches it from anywhere, typing lists the pages
that match, and Enter opens the first of them. The menu button at the top of the pane compacts it to icons; hints then name the items. The pages scroll in the pane (the wheel) when the window is too low for them all. Change
Windows' own mode or accent colour while the demo runs: it follows.

## Reading the code

Everything is laid out in `W11DemoMain.dfm`: the pages are cards that the navigation view's items
name as their `Page`, and the tabs' pages the same way. `W11DemoMain.pas` reacts to events and fills what a form file cannot hold (the image's picture, the data grid's rows, the heat map's days, the list view's and the tree view's items) -
the Settings page sets `W11Theme1.Mode`, `W11Theme1.AccentColor` and `W11Window1.Backdrop`, and
`TabView1AddTab` shows how to make a page and a tab at run time.
