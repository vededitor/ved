# Runnable basic text editor

`cmd/editor` is a macOS, Linux, and Windows desktop application over the translated
`textbuffer` engine. The repository's root `main.v` is the combined module
demonstration. Both targets use the latest unmodified production build of V
with `-ownership` enabled.

## Build and run

On macOS, install the Apple Command Line Tools. On Linux, install X11 or
XWayland, OpenGL/EGL, Cairo, Pango, fonts, and the X11 and GL development
headers that V UI's window backend compiles against.

```sh
make
./build/zed-editor .
```

On Windows x86-64, use Git Bash with MSYS2's UCRT64 `bin` directory first
on `PATH`. Install `mingw-w64-ucrt-x86_64-gcc` and
`mingw-w64-ucrt-x86_64-pango` through MSYS2. Package the editor before
launching it so the Cairo and Pango DLLs are beside the executable.

```sh
bash scripts/update_v.sh
V_COMPILER="$PWD/build/toolchain/v/v" bash scripts/build_editor.sh
bash scripts/package_editor.sh windows-x86_64
```

Extract `build/dist/zed-editor-windows-x86_64.zip` and run `zed-editor.exe`.
Windows uses V UI for the window and Pango for text. The standalone X11 and
AppKit test windows are specific to Linux and macOS.

Pass a directory to open the project sidebar. Pass file paths to open tabs.
The last file tab opened becomes active, and the last directory becomes the
project root. A missing path starts a new document at that location. Launching
without file arguments starts with an untitled tab.

On Debian or Ubuntu, runtime packages include `libx11-6`, `libcairo2`,
`libpango-1.0-0`, `libpangocairo-1.0-0`, and `fonts-dejavu-core`. Building also
needs `libx11-dev`, `libxi-dev`, `libxcursor-dev`, `libxrandr-dev`, `libgl-dev`
and `libegl-dev`.

`make` and `scripts/build_editor.sh` prefer `v` on `PATH`. If V is missing or
its standard library lacks `unicode`, the build refreshes the managed upstream
compiler under `build/toolchain/v`. Update an installed compiler with `v up`
and `v -prod -d ownership self` before building. Set `V_COMPILER` to select a
specific installation:

```sh
make V_COMPILER="$PWD/build/toolchain/v/v"
```

The build uses Clang on macOS and `cc` on Linux; `CC` selects another compiler.
TinyCC cannot compile V UI's Objective-C window backend. The ownership-checked
editor imports latest upstream V UI directly, so the build produces one
executable. V can build its ownership checker on first use if the selected
compiler was built without `-d ownership`. [V UI window host](#v-ui-window-host)

`zed-editor --render out.png` draws one frame offscreen without opening a
window. Add `--render-scale 2` to rasterize at a Retina backing scale, the
size V UI presents on such displays.

Build scripts retain a usable `TMPDIR`; a missing or inaccessible temporary
directory falls back to `build/tmp` inside the repository.
The [combined demonstration build](native_demo_build.md) separates the V and C
compilation stages by default.

## macOS appearance

The editor follows the window's light or dark appearance using the One Light
and One Dark colors from Zed 1.31.0. The buffer uses Lilex at 15 points with
1.618× line spacing. Interface labels use IBM Plex Sans. The Project sidebar
opens on the right, with a default width of 240 points.
[Zed 1.31.0 defaults](https://github.com/zed-industries/zed/blob/v1.31.0/assets/settings/default.json)
[One theme colors](https://github.com/zed-industries/zed/blob/v1.31.0/assets/themes/one/one.json)
[Font notices](../assets/fonts/README.md)

The macOS AppKit suite checks both appearances, text metrics, and window input.
The editor integration suite covers nested project browsing, search, and
multi-file editing. These suites, the AppKit AddressSanitizer and
UndefinedBehaviorSanitizer run, and the Linux arm64 X11 suite passed with
unmodified V 0.5.3 at revision
`e80356a3a7e669ab0cb70a6a72cd44650de5c3b3` and `-ownership` enabled.

## Basic editing

The shortcuts below use Ctrl and Alt on Linux and Command and Option on macOS.
Ctrl+Tab and Ctrl+Shift+Tab use the physical Ctrl key on both platforms.
On macOS, hold Ctrl to preview tabs and release it to activate the selected tab.
Pressing Escape or switching to another window cancels the preview and restores the original tab.

| Action | Input |
| --- | --- |
| Open file or folder / new document | Ctrl+O / Ctrl+N |
| Open a file path selected in the editor | **Open Selected File** in the Command Palette |
| Follow a file path at the caret | **Open File at Caret** in the Command Palette |
| Search and run editor commands | Ctrl+Shift+P |
| Find a file by name or path | Ctrl+P |
| Revisit a file from this session | **Recently Opened Files** in the Command Palette |
| Go to line, column, or range | Ctrl+L, physical Ctrl+G on macOS, or click Ln / Col in the status bar |
| Jump to a declaration in the current V or Rust file | Ctrl+Shift+O or **Go to Symbol in File** in the Command Palette |
| Look up the name at the caret in the current V or Rust file | **Go to Symbol Under Caret** in the Command Palette |
| Step through declarations in the current V or Rust file | **Go to Next Symbol** / **Go to Previous Symbol** in the Command Palette |
| Revisit edits in the active tab | **Go to Previous Change** / **Go to Next Change** in the Command Palette |
| Revisit earlier or later caret locations | `Ctrl+Alt+[` / `Ctrl+Alt+]` |
| Save the current caret position to history | **Save Location** in the Command Palette |
| Clear navigation history for this window | **Clear Navigation History** in the Command Palette |
| Mark a line or jump between marked lines | **Toggle Bookmark**, **Go to Next Bookmark**, or **Go to Previous Bookmark** in the Command Palette |
| Name a bookmarked line | **Toggle Bookmark With Label** or **Edit Bookmark Label** in the Command Palette |
| Search bookmarks across open tabs | **View Bookmarks** in the Command Palette |
| Scroll the viewport around the caret | **Scroll Caret to Top**, **Scroll Caret to Center**, or **Scroll Caret to Bottom** in the Command Palette |
| Copy the active file and line or selected line range | **Copy File Location** in the Command Palette |
| Copy the active file, line and column | **Copy Caret Location** in the Command Palette |
| Copy a local file URL for the active line or selected lines | **Copy Local File Link** in the Command Palette |
| Copy a local file URL for the exact caret position | **Copy Local Link to Caret** in the Command Palette |
| Copy the active file name | **Copy File Name** / **Copy File Name Without Extension** in the Command Palette |
| Focus or hide project tree | Ctrl+Shift+E |
| Switch tabs | Click a tab, Ctrl+Tab, or Ctrl+Shift+Tab |
| Switch to a tab by position | Ctrl+1 through Ctrl+8, or Ctrl+9 for the last tab |
| Switch to the last active tab | Ctrl+Alt+P or **Switch to Last Active Tab** in the Command Palette |
| Close tab | Click ×, middle-click a tab, or press Ctrl+W. Closing the last tab closes the window. |
| Reopen a closed file tab | Ctrl+Shift+T |
| Save / Save As | Ctrl+S / Ctrl+Shift+S |
| Save All | Ctrl+Alt+S |
| Change line endings | Click LF or CRLF in the status bar, or press Ctrl+Shift+L |
| Reload the active file from disk | Ctrl+Shift+R |
| Undo / redo | Ctrl+Z / Ctrl+Shift+Z or Ctrl+Y |
| Restore an earlier or later caret or selection | **Undo Selection** / **Redo Selection** in the Command Palette |
| Protect the active tab from edits | **Toggle Read-Only Mode** in the Command Palette |
| Select all / copy / cut / paste | Ctrl+A / Ctrl+C / Ctrl+X / Ctrl+V |
| Open the editor text menu | Ctrl+Shift+F10, **Open Editor Context Menu** in the Command Palette, or right-click the text area |
| Cut text through the end of the line | **Cut to End of Line** in the Command Palette |
| Paste above the current or first selected line | Ctrl+Alt+V |
| Paste with the current line’s indentation | **Paste with Matching Indentation** in the Command Palette |
| Find / next / previous | Ctrl+F / Ctrl+G / Ctrl+Shift+G; F3 / Shift+F3 also navigate |
| Use the selection or current word for Find | Ctrl+E |
| Find the next / previous occurrence of selected text | Ctrl+Alt+G / Ctrl+Alt+Shift+G |
| Find text across the project | Ctrl+Shift+F |
| Replace | Ctrl+H; enter the query, then the replacement |
| Replace next / all | Enter / Ctrl+Enter in the replacement field |
| Toggle Whole Word in a search prompt | Ctrl+Shift+W |
| Toggle Match Case in a search prompt | Ctrl+Shift+C |
| Move or extend a selection | Arrows, Home/End, Page Up/Down; hold Shift to extend |
| Move between the first non-whitespace character and column zero | Home |
| Toggle soft wrap in the active tab | Ctrl+Alt+Z |
| Show or hide line numbers in the active tab | **Toggle Line Numbers** in the Command Palette |
| Toggle relative line numbers in the active tab | **Toggle Relative Line Numbers** in the Command Palette |
| Move or extend a selection by word | Ctrl+Left/Right on Linux, Option+Left/Right on macOS. Hold Shift to extend. |
| Move or extend a selection by subword | Ctrl+Alt+Left/Right. Hold Shift to extend. |
| Move or extend a selection by paragraph | Ctrl+Up/Down. Hold Shift to extend. |
| Delete leading indentation to the previous tab stop | Backspace |
| Delete by word | Ctrl+Backspace/Delete on Linux, Option+Backspace/Delete on macOS |
| Start / end of document | Ctrl+Home / Ctrl+End |
| Jump to the matching bracket | `Ctrl+Shift+\` |
| Jump to the opening bracket around the caret | **Jump to Enclosing Bracket** in the Command Palette |
| Select the enclosing bracket pair | **Select Enclosing Brackets** in the Command Palette |
| Select the contents within a bracket or quote pair | **Select Inside Delimiters** in the Command Palette |
| Select a bracket or quote pair with its delimiters | **Select Around Delimiters** in the Command Palette |
| Remove the enclosing bracket pair | **Remove Enclosing Brackets** in the Command Palette |
| Remove the nearest enclosing quotes or brackets | **Remove Enclosing Delimiters** in the Command Palette |
| New line or expand an empty bracket pair | Enter |
| Insert a line above / below the caret's line | Ctrl+Shift+Enter / Ctrl+Enter |
| Insert a UUID at the caret or replace the selection | **Insert UUID v4** / **Insert UUID v7** in the Command Palette |
| Indent selected lines / outdent current or selected lines | Tab / Shift+Tab |
| Indent / outdent the current or selected lines | `Ctrl+]` / `Ctrl+[` or **Indent Lines** / **Outdent Lines** in the Command Palette |
| Convert leading indentation | **Convert Indentation to Spaces** / **Convert Indentation to Tabs** in the Command Palette |
| Convert the selection or current word to uppercase or lowercase | **Convert to Uppercase** / **Convert to Lowercase** in the Command Palette |
| Capitalize words or the start of each selected line | **Convert to Title Case** / **Convert to Sentence Case** in the Command Palette |
| Toggle case for the whole selection or for each letter | **Toggle Case** / **Convert to Opposite Case** in the Command Palette |
| Encode or decode Base64 text | **Convert to Base64** / **Convert from Base64** in the Command Palette |
| Move the current line or selected lines | Alt+Up / Alt+Down |
| Duplicate lines above or below | Alt+Shift+Up / Alt+Shift+Down |
| Duplicate the selected text or current line | **Duplicate Selection** in the Command Palette |
| Delete the current line or selected lines | Ctrl+Shift+K |
| Delete to a line boundary | **Delete to Beginning of Line** / **Delete to End of Line** in the Command Palette |
| Swap neighboring characters | **Transpose Characters** in the Command Palette |
| Join the current line with the next line, or join selected lines | Ctrl+J |
| Join lines without inserting a space | Ctrl+Shift+J or **Join Lines Without Spaces** in the Command Palette |
| Sort lines | **Sort Lines** in the Command Palette |
| Sort lines ignoring case | **Sort Lines (Ignore Case)** in the Command Palette |
| Sort lines from shortest to longest | **Sort Lines by Length** in the Command Palette |
| Reverse line order | **Reverse Lines** in the Command Palette |
| Remove duplicate lines | **Remove Duplicate Lines** in the Command Palette |
| Remove duplicate lines ignoring case | **Remove Duplicate Lines (Ignore Case)** in the Command Palette |
| Remove empty lines and lines containing only whitespace | **Remove Blank Lines** in the Command Palette |
| Trim trailing spaces and tabs | **Trim Trailing Whitespace** in the Command Palette |
| End a nonempty file with one newline | **Ensure Final Newline** in the Command Palette |
| Toggle line comments | Ctrl+/ |
| Toggle block comments in V and Rust | **Toggle Block Comment** in the Command Palette |
| Mouse selection | Click, drag, Shift+click, double-click for a word, or triple-click for a line |
| Move selected text | Drag it to a new position in the same document |
| Copy selected text by dragging | Hold Ctrl on Linux or Option on macOS when dropping |
| Select whole lines | Ctrl+I, or click or drag in the line-number gutter |
| Select the word at the caret | **Select Word** in the Command Palette |
| Scroll | Wheel, horizontal wheel, or scrollbars |
| Increase / decrease / reset editor font size | Ctrl+plus / Ctrl+minus / Ctrl+0 |
| Quit | Ctrl+Q or the window close button |

File and search prompts are keyboard-operated single-line fields. Enter submits
and Escape cancels. Ctrl+A selects the field; clipboard shortcuts work there.

The editor text menu offers **Cut**, **Copy**, **Paste**, and **Select All**.
Keyboard access opens the menu at the caret and keeps the current selection.
On Linux you can also use the Menu key, which opens the sidebar menu when
the sidebar has focus. On macOS you can also Control-click the text area.
A click inside the selection keeps it. Elsewhere it moves the caret to the
clicked position. Use the mouse or the arrow keys and Enter to choose an
item. Read-only tabs disable Cut and Paste.

**Use Selection for Find** sets the current tab’s Find query from a single-line
selection or the word at the caret. It keeps the caret and selection in place
and uses the tab’s current Whole Word and Match Case settings.

**Find Next Occurrence of Selection** and **Find Previous Occurrence of Selection**
move the selection to another match, wrapping at the ends of the document. With
no selection, the first invocation selects the word at the caret. Both commands
accept multiline selections, honor the tab’s Whole Word and Match Case settings,
and preserve the saved Find query.

**Convert to Uppercase** and **Convert to Lowercase** leave changed text
selected. One Undo restores the original text and caret or selection.

**Convert to Title Case** capitalizes each word. **Convert to Sentence Case**
capitalizes the first letter with case on each logical line and lowercases
the remaining letters. Both work on the selection or the word at the caret
and turn identifier separators such as `_` into spaces. One Undo restores
the original text and selection.

**Toggle Case** lowercases the selection or current word when it contains an
uppercase letter and uppercases it otherwise. **Convert to Opposite Case**
changes each letter independently, so `Hello` becomes `hELLO`. Both commands
leave the changed text selected and undo in one step.

**Convert to Snake Case**, **Convert to Kebab Case**, **Convert to Camel Case**,
and **Convert to Pascal Case** use the same selection and Undo behavior.
For example, `HTTPServer2Name` becomes `http_server_2_name` in snake case.
Multiline selections keep each line's leading and trailing whitespace.

**Convert to Base64** encodes selected text or the word at the caret. Multiline
text is encoded with LF line breaks. **Convert from Base64** decodes selected
text or the Base64 token at the caret. It accepts standard Base64 without
whitespace and requires UTF-8 text without NUL bytes. Both commands select the
result and undo in one step.

**Insert UUID v4** generates a random identifier. **Insert UUID v7** includes
the creation time in milliseconds. Both use operating system randomness and
insert a hyphenated identifier. One Undo restores the original text and selection.
[UUID standard](https://www.rfc-editor.org/rfc/rfc9562.html)

In V and Rust files, **Join Lines** combines line comments that use the same
`//`, `///`, or `//!` marker. For example, two `///` lines become a single
documentation comment line. One Undo restores the original lines and selection.

**Remove Enclosing Brackets** removes the innermost matching bracket pair around
the caret or selection. **Remove Enclosing Delimiters** can also remove quotes,
including string literal prefixes and raw-string hashes. Both commands accept a
pair you've already selected and keep its contents as written. One Undo restores
the delimiters and selection.

**Toggle Block Comment** removes the markers around an existing comment or
wraps selected text in `/* … */`. With a caret outside a comment, it inserts
an empty comment and places the caret inside. One Undo restores the original
text and selection.

The **Command Palette** lists editor actions and their shortcuts. Type part of
a command name to filter the list, then use the arrow keys and Enter or click a
result. Escape returns to the editor or project sidebar.

**Undo Selection** and **Redo Selection** restore the active tab's caret or
selection without changing text. A mouse drag counts as one step. Earlier
selections follow their text as edits shift it. A new selection or text edit
clears selection redo.

Open and New keep the current tabs available. Each tab retains its selection,
scroll position, search query, and undo history. Closing a dirty tab or quitting
asks whether to save, discard, or cancel. On macOS a sheet attached to the
editor window offers **Save**, **Don't Save**, and **Cancel**. Quit checks
each dirty tab, and canceling keeps the unsaved buffers open. Save As rejects
a destination that is already open in another tab.

**Close Other Tabs** in the Command Palette closes every tab except the active
one. It asks about unsaved changes in the tabs being closed. Cancel keeps all
tabs open, including any unsaved edits you had chosen to discard earlier in
the sequence. Any saves made before canceling stay on disk.

Right-click a tab for **Close Tab**, **Close Other Tabs**, **Close Tabs to the
Right**, **Close Tabs to the Left**, **Close All Tabs**, and **Reopen Closed
Tab**. A macOS Control-click also opens the menu. Press Shift+F10 from the
editor to open the active tab's menu with the keyboard.

**Close Tabs to the Right** and **Close Tabs to the Left** close tabs on the
chosen side of the clicked tab. In the Command Palette they use the active tab
as the reference. The active tab keeps focus if it stays open. If it closes,
the clicked tab takes focus. Cancel from an unsaved-change prompt keeps all
tabs open.

Run **Close All Tabs** from the tab menu or Command Palette to close every open
tab and start with a fresh untitled buffer in the same window. The command
prompts for unsaved edits before closing any tab. Cancel keeps every tab open
and preserves edits marked for discard. Any completed saves stay on disk. Use
**Reopen Closed Tab** to bring saved files back.

**Move Tab Left** and **Move Tab Right** exchange a tab with its neighbor. The
tab menu moves the clicked tab, and the Command Palette moves the active tab.
The same document stays active and keeps its unsaved edits. Tab switching
follows the new order.

Drag a tab by its title and release at the insertion marker to reorder it
within the strip. Hold the pointer over an overflow arrow during the drag to
reveal hidden tabs, then move back into the strip to drop. Escape cancels a
drag in progress.

Run **Switch Tab** from the Command Palette, or click ▾ beside the overflow
arrows when tabs are hidden. The picker lists all open tabs in strip order.
Type part of a filename or path to filter the list, then press Enter or click a
result to switch. The picker shows each file's directory for disambiguation,
marks tabs with unsaved edits, and shows preview filenames in italics.
Press **Shift+Enter** to switch to a preview and keep it open as a regular tab.

Ctrl+1 through Ctrl+8 select tabs from left to right, including tabs hidden by
overflow. If the requested position is past the end, the editor selects the
last tab. Ctrl+9 always selects the last tab. The Command Palette also offers
**Switch to First Tab** and **Switch to Last Tab**.

**Switch to Last Active Tab** toggles between the two most recently active
tabs. It uses activation order across the window, including when tabs move or
close.

**Save All** saves modified tabs in tab order. It asks for a path for each
untitled tab and returns to the original tab when all saves succeed. A canceled
prompt or failed save leaves any earlier saves in place and keeps the remaining
edits available. A failed save focuses the tab that needs attention.

The editor keeps up to 20 recently closed file tabs in the current window.
Use **Reopen Closed Tab** to reopen the latest one, or run **Recently Closed
Tabs** from the Command Palette to search the list by filename or path. Press
Enter or click a result to reopen it. The editor reads the current file from
disk and restores the tab's place, all carets and selections, scroll position,
soft wrap, line number settings, and Read-Only Mode. If the file changed,
the editor clamps each selection to the available lines and columns and
merges overlapping selections. If the file is already open,
the editor focuses its existing buffer. Use **Go Back** to return to your
previous location after reopening a tab. If opening a result fails, the
picker stays open so you can choose another tab.

**Recently Opened Files** lists up to 64 files opened or newly saved in the
current window, newest first. Filter by filename or path, then press Enter or
click a result. The picker switches to an existing tab or reads a closed
file's current contents from disk. Opening a recently closed file as a
regular tab restores its saved state, including from this picker, the
project sidebar, or Open File. If a file link includes a line or range,
the editor goes directly to that location. Project renames and moves
update the paths in the list.

Find and Replace show the current query's matches and count as you type. Each
tab remembers its query, replacement text, and Whole Word and Match Case
settings, including when you reopen a recently closed tab. With Whole Word
enabled, a match must have no adjacent letter, number, underscore, or
combining mark. Match Case is on by default. Turn it off to match Unicode case
variants such as `Straße` and `STRASSE` and replace the original text.

In macOS Find and Replace and Project Search, click to place the caret in
the query or replacement. Drag to select text across one or more lines.
Hold the pointer at the top or bottom edge while dragging to scroll through
hidden rows. Scroll the wheel over a field to view hidden rows without moving
the caret or changing the selection. Clicking and typing keep the visible rows
in place while the caret stays in view.
Double-click to select a word or triple-click to select a logical line,
including its trailing newline. Drag after either gesture
to extend the selection by whole words or lines.
**Shift+click** extends the selection within that field. Hold **Shift** while pressing the arrow
keys to extend the selection from the keyboard. Repeated **Up** or **Down**
moves return to the original horizontal position after crossing shorter rows.
Wrapping keeps combining marks and joined emoji together.
When a query wraps, **Up** recalls history only at the start of the query
and **Down** only at the end.
**Page Up** and **Page Down** move by up to four displayed rows in multiline
fields. **Option+Left/Right** moves by word and **Command+Left/Right** moves
to the start or end of the line.
**Command+Up/Down** moves to the start or end of the entire field.
Add **Shift** to any of these shortcuts to select the text you move across.
With **Backspace** or **Delete**, hold **Option** to delete by word or
**Command** to delete to the start or end of the current line. If text is
selected, these shortcuts delete only the selection.

In the macOS single-file Find and Replace bar, both fields accept multiline
pastes and grow to four visible rows. Insert a line break with **Control+Enter**
in the query or **Shift+Enter** in the replacement. In the replacement field,
**Enter** replaces the current match and **Command+Enter** or **Control+Enter**
replaces all matches.

The document supports insertion, selection replacement, newline, tab,
backspace/delete, and grouped undo/redo. Cursor and deletion commands use
native grapheme boundaries for combining sequences and ZWJ emoji. Byte offsets
refer to the UTF-8 buffer.
Word shortcuts skip whitespace in the direction of travel, then stop after
one run of letters, digits, and underscores or one run of punctuation and
symbols. Line breaks form their own stops. Each word deletion is undoable.
Vertical movement and mouse hit testing use the same shaped text geometry as
drawing. Double-click and drag selects whole words, punctuation runs, or
whitespace runs. Triple-click and drag selects whole lines and their line breaks.
Click or drag in the gutter to select whole lines, including their line breaks.
Clicking beside a wrapped row selects the full document line.

Drag selected text to move it within the document. Hold Ctrl on Linux or
Option on macOS when dropping to copy it. An insertion bar previews the
destination, and the dropped text stays selected. One Undo restores the
original text and selection. Press Escape to cancel the drag.

Hold the pointer near the top or bottom of the editor while selecting,
moving, or copying text to scroll through the document. With soft wrap off,
the left and right edges also scroll along the line under the pointer. The
selection or insertion bar follows the text that comes into view.

Press Ctrl+I or run **Select Line** from the Command Palette to select the
current line or expand a selection to whole lines. Press it again to extend
the selection by one line in its current direction.

Soft wrap fits long lines to the viewport without editing the file. Up, Down,
Page Up/Down, Home, and End use the displayed rows. The gutter and Go to Line
still use document line numbers. Each tab starts with wrapping off and remembers
its setting while open.

With **Toggle Relative Line Numbers** enabled, the gutter shows how many
document lines separate each line from the caret. The caret line keeps its
absolute number. Soft-wrapped continuations have no separate number, and
Go to Line still uses absolute numbers.

**Toggle Line Numbers** hides the gutter for the active tab and makes more
room for text. Ctrl+I still selects whole lines. Showing the gutter again
restores the tab's absolute or relative numbering mode.

Typing `(`, `[` or `{` at the end of a line or before whitespace or a separator
inserts both brackets and places the caret between them. Type the closing
bracket to move past the matching auto-inserted character. Backspace between
two empty auto-inserted brackets removes the pair. If text is selected, typing
an opening bracket, single quote, double quote, or backtick wraps the text and
keeps it selected. Quotes typed at a caret insert one character. Paste and
input method commits insert their text literally.

The editor highlights matching `()`, `[]`, and `{}` alongside the caret.
`Ctrl+Shift+\` moves the caret to the other bracket, including across lines.
In V, Rust, and JSON files, the lexer skips brackets inside recognized strings
and comments.

Click **Ln / Col** in the status bar or press Ctrl+L to open **Go to Line**.
On macOS, the physical Ctrl+G shortcut also opens it. Tab fills in the
current caret position. After `12:`, `+5:`, or `:`, Tab fills in just the
newest caret's column. Enter a line number, a `line:column` pair, `:column`
to stay on the current line, or a range like `12-15` to select whole lines.
You can also type or paste a link fragment such as `#L12`, `#L12C3`, or
`#L12-L15` to jump within the current document. The leading `#` is optional.
Tab fills in the newest caret's line after `#L` or its column after `#L12C`.
After `#L12-` or `#L12-L`, Tab completes the range through the caret's
line if it is on line 12 or later.
After `12-`, press Tab to end the range at the newest caret's line if it
is on line 12 or later. Press Enter to select the range.
In an empty field, Shift+Tab fills in the newest selection's line range,
or the current line as a range like `12-12` if the caret has no selection.
A selection ending at the start of a line excludes that line.
Offsets like `+5` and `-3` are relative to the current line. Use `+5:3` to jump
five lines down to column 3. Relative offsets stop at the first or last line
if they reach beyond the document.
Lines and Unicode scalar columns start at 1. A preview caret marks the exact
destination as you type. The dialog moves aside when space allows and shows
the actual line and column if the address exceeds the document. The preview
highlights every visible row in a range and pans horizontally when the
requested column is outside the view. A range that fits stays fully visible,
including wrapped rows. Longer ranges start at the top of the view. Near the
end of the file, the preview and jump keep the last page filled
where possible, including with soft wrap. Press Enter to jump. For a single
destination, press Shift+Enter to select from the caret or extend an existing
selection from its anchor. Press Escape or click outside the dialog to restore
the original view. Use **Go Back** to return to the earlier caret and selection
after a jump. If you submit an invalid address, the dialog stays open and
shows examples below the input. Editing the address clears the error.

Use Shift+Left or Shift+Right to select part of the address, or Shift+Home
or Shift+End to select to either end. You can also drag across the address
or Shift+click to extend the selection. Double-click a number to select
its digits without the sign or separators. Triple-click to select the
whole address. Typing replaces the selection.
When you paste, Go to Line removes ANSI color and style codes from terminal
output and trims surrounding spaces, tabs, and line breaks. For terminal
hyperlinks (OSC 8), Go to Line reads the visible text and ignores the
hidden URL.
Blank text or multiple lines of content leave the field and selection intact.
Paste a copied file location, caret location, or local link for the active
file into an empty field or over the entire address to extract its position.
For example, `src/main.v:12:3` and `src/main.v#L12C3` both become `12:3`
when that file is active. Project-relative paths can also start with `./`,
as in `./src/main.v:12:3`. An explicit `#L12C1` becomes `12:1`, while
`#L12` alone in a file link becomes `12`.
Single quotes, double quotes, or backticks can surround the path or the
whole location. For example, `"src/my file.v":12:3` and `"src/my file.v:12:3"`
both become `12:3` when that file is active.
You can also paste a single compiler diagnostic for the active file.
For example, `src/main.v:12:3: error: unknown name` becomes `12:3`.
The diagnostic can start with a timestamp like `[12:34:56]`, an MSBuild
project number like `1>`, or both. For example,
`[12:34:56] 1>src/main.v(12,3): error: missing` becomes `12:3`.
For a GCC or Clang include trace, paste one line at a time.
`In file included from src/main.c:12:3,` becomes `12:3`, and a continuation
such as `from src/main.c:42:` becomes `42` when `src/main.c` is active.
For Maven output, `[ERROR] src/Main.java:[12,3] cannot find symbol` becomes
`12:3`. The `[WARNING]` prefix and bare `src/Main.java:[12,3]` also work.
For Rust diagnostics, you can paste the location line including its
`-->` or `:::` marker, as in `--> src/main.rs:12:3`.
For a Ruby backtrace, paste a frame such as `from lib/task.rb:42:in 'run'`
to jump to line 42. The leading `from` is optional.
For a Go stack trace, paste the source line including its hexadecimal
offset. For example, `src/main.go:42 +0x1af` becomes `42`.
For a Python traceback, paste a single frame such as
`File "src/main.py", line 12, in run` to jump to line 12.
For a JavaScript stack trace, paste a frame such as
`at run (src/main.js:12:3)` or `at src/main.js:12:3`. Go to Line also
recognizes `run@src/main.js:12:3` and anonymous frames like
`@src/main.js:12:3`. Local `file://` URLs work in these frames too.
The column is optional in these frames. For example, `run@src/main.js:12`
becomes `12`. You can also paste `at Main.run(Main.java:12)` when
`Main.java` is the active file’s project-relative path.
For a GDB or LLDB backtrace, paste a numbered frame such as
`#0  main () at src/main.c:42` or `* frame #0: app main at src/main.c:12:3`.
Go to Line uses the source location after `at` when it matches the active file.
GDB breakpoint stops also work, including temporary breakpoints and
thread names. For example, `Thread 2 "worker" hit Breakpoint 1, run () at src/main.c:42`
becomes `42` when `src/main.c` is active.
You can also paste GDB’s `Breakpoint 1 at 0x768: file src/main.c, line 42.`
or a row from `info breakpoints` ending in `in main at src/main.c:42`.
For a breakpoint with multiple locations, paste an individual location row
such as `1.2  y  0x788 in run at src/main.c:42`. The `<MULTIPLE>` summary
has no source location and stays as text.
GDB’s `info line` output also works. For example,
`Line 3 of "example.c" starts at address 0x768 <main> and ends at 0x76c <main+4>.`
becomes `3` when `example.c` is active. Lines marked `but contains no code` work too.
For LLDB, paste the `Breakpoint 1: where = …` line from `breakpoint set`
or a location such as `1.1: where = …` from `breakpoint list`. Go to Line
uses the source coordinates before the machine address.
For PHP, paste a numbered frame such as `#0 src/main.php(42): run()`
or the final line `thrown in src/main.php on line 42`. You can also paste
a diagnostic such as `PHP Warning: Undefined variable in src/main.php on line 42`.
The leading `PHP` is optional.
For a .NET stack trace, paste a frame such as
`at App.Run() in src/Program.cs:line 42` to jump to line 42.
Go to Line also accepts parenthesized locations such as `src/main.v(12)`,
`src/main.v(12,3)`, and `src/main.v(12:3)`.
References to other files stay as text. Go to Line never switches files.
Hold Option on macOS or Ctrl on Linux with Left or Right to move by word.
Add Shift to select, or use the same modifier with Backspace or Delete
to remove a word. For example, from the end of `12:345`, Option+Backspace
on macOS or Ctrl+Backspace on Linux leaves `12:`. In link fragments,
each number is a separate word. The same shortcut turns `#L12C345`
into `#L12C`.
While Go to Line is open, Cmd+Z on macOS or Ctrl+Z on Linux undoes an
address edit. Add Shift to redo it. Consecutive digits form one undo step,
so undoing the last number typed in `12:345` leaves `12:`. Repeated Backspace
or Delete presses within a number also undo together. Changing direction,
deleting a separator, moving the caret, pasting, or using Tab ends the group.
Closing the dialog clears this edit history and leaves the document's
undo history intact.
Press Up or Down to browse the last 50 confirmed addresses in this window.
Consecutive repeats count once. Down past the newest entry restores your
draft, including the insertion point and any selected text in the field.
Recalled offsets apply to the current carets. Browsing
previews the jump without moving the carets until you confirm.

With multiple carets, the empty dialog shows the caret count and examples
of how to move each caret or merge them. These hints stay visible until
you enter a valid address. The preview and jump keep all destination rows in
view when they fit, counting soft wraps. With wrapping off, the view also
scrolls horizontally to show the destination columns together when possible.
Otherwise the view follows the newest caret. The preview highlights all
visible destinations. For a jump, the dialog shows the number of distinct
destinations, including those off screen, and the newest caret's target.
Carets that land at the same position count once. Tab fills in the newest
caret's absolute address, so pressing Enter then leaves one caret.
On Linux the dialog moves
above or below the preview carets when space permits. Relative
addresses such as `+2:3` and column-only addresses such as `:5` move each
caret from its own line. Shift+Enter extends each selection from its anchor.
Overlapping selections merge. Absolute addresses and line ranges produce
one destination. Escape keeps the original selections, and Go Back restores
them after a jump.

**Go to Symbol in File** searches the current V or Rust buffer, including
unsaved edits. The picker lists named functions, methods, types, and Rust
modules with their line numbers. It uses lexical highlighting to skip comments
and strings. Select a result to jump to its name, or use **Go Back** to return
after a jump.

**Go to Symbol Under Caret** looks up the identifier under the caret by its
exact name among declarations in the current V or Rust buffer. One match jumps
directly to the declaration. When several match, the picker lists them with
their line numbers.

**Go to Next Symbol** and **Go to Previous Symbol** jump through the same
declarations in file order. They skip the name under the caret and stop at the
first or last declaration. Use **Go Back** to retrace those jumps.

**Go to Previous Change** and **Go to Next Change** revisit edit locations in
the active tab in the order you made them. Grouped typing counts as one stop,
and the locations follow their text as later edits shift it. Undo removes the
undone change from these stops, and Redo restores it. Disk reloads and line
ending changes leave the list of edit locations in place.

**Go Back** and **Go Forward** restore all carets, selections, and the scroll position
after file opens, line jumps, bracket jumps, bookmark jumps, and project search
results. Both ends of a selection and the top visible row follow edits in open
tabs. The caret returns to its original side of a soft wrap when that boundary
still exists. For a closed file, the editor reads its current contents and
clamps the remembered coordinates to the available text. Recently closed tabs
also recover their soft wrap, line-number settings, and Read-Only Mode.
History skips unavailable files and closed untitled tabs. It records jumps
that change only the view. A new jump after going back clears the forward
history.

Use **Save Location** to record the caret, selection, and view before moving
through a file. **Go Back** returns to that state, including after scrolling
with the caret in the same place.

**Clear Navigation History** asks for confirmation before removing Back and
Forward locations, recently opened files, and recently closed tabs from the
current window. Press **Y** to clear the lists or **Esc** to cancel.

**Toggle Bookmark** marks the caret’s line in the gutter. Bookmarks follow
the text when lines are inserted above them in an open tab. Recently closed
tabs restore bookmarks and labels at their saved line numbers. If the file
has become shorter, marks beyond the last line are skipped.
**Go to Next Bookmark** and **Go to Previous Bookmark** jump to the start of
the marked line and wrap around the document.

**Toggle Bookmark With Label** prompts for a label when adding a bookmark and
removes an existing bookmark on the caret’s line. **Edit Bookmark Label**
opens the existing label for editing. Confirm an empty label to keep the
bookmark and clear its label.

**View Bookmarks** lists the marked lines in all open tabs. Filter by label,
path, line number, or preview text. Press Enter or click a result to switch to
its tab and jump to the marked line. Selecting a bookmark in a preview keeps
the file open as a regular tab.

Use **Scroll Caret to Top**, **Scroll Caret to Center**, or **Scroll Caret to
Bottom** to reposition the view without moving the caret or selection. Bottom
uses the last fully visible row. With soft wrap on, the commands use the
displayed row that holds the caret.

**Copy File Location** puts a location such as `src/main.v:12` or
`src/main.v:12-15` on the clipboard. It copies the active document even when
the sidebar has focus. Paths inside the open project are relative to its root.
Other paths are absolute. A selection ending at the start of a line excludes
that line.

**Copy Caret Location** uses the same path rules and includes the exact
line and column, such as `src/main.v:12:3`. With text selected, it copies
the position of the moving end of the selection. Both numbers start at one.
With multiple selections, **Copy File Location** and **Copy Local File Link**
copy each selection’s line or range. **Copy Caret Location** and **Copy Local
Link to Caret** copy each caret’s position. All four commands preserve the
selections and copy one entry per selection in document order, one per line,
even when several selections share a line.

On macOS, Command+O and **Open File or Folder** show the system Open panel.
Select files and folders to open. The last selected folder sets the project
root. The panel starts at the current project's root or the active file's
folder when available.
**Open or Create by Path** in the Command Palette accepts a typed path.
On Linux, Ctrl+O opens that same path field.
In the typed field, `./` starts from the active file's folder and `../` starts
one folder above it. With an untitled tab, they use the project root or the
editor's working directory as the starting point. Enter `.` or `..` to open
that folder in the sidebar.

To open an existing file at a position, pass `file:line` or `file:line:column`
on the command line or enter it in **Open or Create by Path**. Use
`file:first-last` to select whole lines through the last named line. The caret
stays at the start of the range. An existing path matching the entire input
takes precedence, including filenames that contain colons.

**Open Selected File** accepts the same location syntax from a selection.
Relative paths are resolved from the current file's folder, then the project
root. If neither is available, the editor uses its working directory. You can
include spaces or select a path enclosed in quotes or backticks. The command
reuses an open tab and records the jump for **Go Back**.

**Open File at Caret** follows a local path without requiring a selection.
It accepts a bare path such as `src/main.v:12:3`, a path between Markdown link
parentheses, or a path with spaces enclosed in quotes or backticks.

With multiple selections, **Open Selected File** follows one path per
selection. **Open File at Caret** follows the path at each caret. Both
commands resolve all paths from the source document before opening files
in document order. An unresolved reference stops the command before any
tab opens. The last file becomes active. Use **Go Back** to retrace the jumps.

Local `file://` URLs such as `file:///tmp/guide%20notes.txt` work from the
command line, **Open or Create by Path**, **Open Selected File**, and **Open
File at Caret**. The editor decodes the path and accepts `localhost`. Add
`#L12` to jump to line 12, `#L12C3` for column 3 on that line, or
`#L12-L15` to select lines 12 through 15. Other
valid fragments and queries are ignored. **Copy Local File Link** copies an absolute `file://` URL for the
active file with the current line or selected line range, including when the
sidebar has focus. A new file must be saved before you can copy its link.
**Copy Local Link to Caret** includes the caret’s column, even when text is
selected. Columns count Unicode scalars from one. The first column uses
the shorter line-only form.

Home toggles between the first non-whitespace character and column zero on an
indented line. On whitespace-only lines and wrapped continuations, it goes to
the start of the current display row. Shift+Home extends the selection to
the same stops, and Ctrl+Home jumps to the start of the document.

Ctrl+Up and Ctrl+Down move to the blank line before or after the current
paragraph. A paragraph is a run of nonblank logical lines. Blank lines can
contain whitespace, and soft wrapping stays within the same paragraph. Repeat
to cross another paragraph, or hold Shift to extend a selection.

Subword movement stops at lowercase-to-uppercase transitions and at either
side of a run of underscores. For example, the stops in `camelCase__tail`
separate `camel`, `Case`, `__`, and `tail`. The Command Palette also has
**Delete to Previous Subword Start** and **Delete to Next Subword End**.
Each deletes an existing selection or uses the corresponding movement boundary
as the deletion endpoint when there’s only a caret.

**Select Enclosing Brackets** selects the smallest enclosing pair of parentheses,
square brackets, or braces, including the delimiters. Repeat it to select the
next outer pair. In V, Rust, and JSON, it skips brackets inside strings and
comments using the same lexer as matching-bracket navigation.

**Select Inside Delimiters** selects the text between the nearest enclosing
brackets or quotes. **Select Around Delimiters** includes the delimiters and
any string literal prefix or raw-string hashes. Repeat either command to expand
to the next outer pair. Both commands follow the lexer in V, Rust, and JSON.
In plain text, quotes pair within a line.

**Jump to Enclosing Bracket** moves the caret to the opening delimiter of the
smallest enclosing pair. Repeat it to jump to the next outer opening
delimiter. Use **Go Back** to retrace these jumps.

Enter copies the leading whitespace before the cursor or selection. If the
cursor is between matching brackets with only spaces or tabs inside, Enter
moves the closer to its own line and adds a blank line indented one level
deeper. In V, Rust, and JSON, the lexer keeps brackets inside strings or
comments on the regular newline path. Undo restores the pair and caret in
one step.

**Newline Above** and **Newline Below** insert an indented blank line next to
the caret's line. They copy that line's leading spaces and tabs and place the
caret after the indentation. Selected text stays in the file, and one Undo
restores the original selection.

A plain Tab at the cursor inserts a tab character. With a selection, Tab
indents its lines and Shift+Tab removes one level. A selection ending at the
start of a line excludes that line from the edit. Block edits preserve the
selection direction and undo or redo as a single change.

**Indent Lines** and **Outdent Lines** also act on the caret's line when the
selection is empty. They preserve the caret's position within the line's text.

Backspace in leading whitespace deletes to the previous four-column tab stop.
The same stops apply to spaces, tabs, and mixed indentation. At the start of a
later line, Backspace joins it with the preceding line.

A level is one tab on tab-indented lines or four spaces on space-indented lines.
An unindented line follows the first indented nonblank line in the document and
defaults to a tab in a document with no indentation.

**Convert Indentation to Spaces** and **Convert Indentation to Tabs** normalize
the leading whitespace on selected lines, or throughout the file with no
selection. Tabs advance to the next four-column stop on macOS and Linux, and
tabs conversion leaves any remaining columns as spaces. Each conversion
undoes in one step and restores the original caret and selection.

Alt+Up and Alt+Down move the current line or selected block past its neighbor.
Hold Shift to duplicate the lines in that direction. The caret and selection
follow the moved lines or the new copy, and each edit undoes in one step.
Moving lines keeps a terminating newline at the end of the file.

**Duplicate Selection** inserts a copy directly after the selected text and
selects the copy in the same direction. With no selection it duplicates the
current line below and moves the caret to the same column on the copy. One
Undo restores the original text and selection.

Ctrl+Shift+K deletes full lines and moves the caret to the same column on the
next surviving line, or to the preceding line when deleting through EOF. The
column is clamped to the surviving line's length.

**Delete to Beginning of Line** and **Delete to End of Line** remove text
from the caret to the logical line boundary, across any soft wraps. With a
selection, they extend the corresponding end of the selection to that
boundary before deleting. A caret already at the requested boundary leaves
the line break intact. Undo restores the text and original selection in one step.

**Transpose Characters** swaps the characters on either side of the caret
within the same line and moves the caret past the swapped pair. At the end of
a line it swaps the final two characters. It keeps combining marks with their
base character and treats joined emoji as a single character. An active
selection leaves the text untouched. Undo restores the original order and
caret in one step.

Ctrl+J joins selected lines or joins the current line with the next one. It
removes leading indentation from the joined lines and inserts a space where
needed. **Join Lines Without Spaces** uses the same line boundaries and comment
handling, and keeps the trailing whitespace on lines that contain text. Both
commands preserve the final newline. Undo restores the previous text and
selection in one step.

Run **Sort Lines** from the Command Palette for a case-sensitive sort of the
selected lines. With an empty selection, it sorts the whole file and keeps the
caret on the same row and as close to its original column as possible. The
command keeps duplicate and blank lines and preserves the file's line-ending
style and final newline. Undo restores the previous order and selection.

**Sort Lines (Ignore Case)** uses the same Unicode case folding as
case-insensitive Find. It preserves the spelling and original order of lines
that compare equal.

**Sort Lines by Length** orders lines by Unicode scalar count from shortest
to longest and preserves the order of ties. **Reverse Lines** reverses the
line order. Both commands use the selected lines or the whole file with no
selection. They preserve CRLF and the final newline, keep an unselected caret
on the same row when possible, and undo in one step.

**Remove Duplicate Lines** keeps the first occurrence of each exact line in
the selected lines or the whole file when there’s no selection. It keeps the
original order. With no selection, the caret follows its line to the same
column in the retained copy. Undo restores the removed lines and selection.

**Remove Duplicate Lines (Ignore Case)** uses the same case folding, so
`Straße` and `STRASSE` count as the same line. It keeps the first spelling
and clamps the caret to the retained line if that spelling is shorter.

**Remove Blank Lines** removes empty and whitespace-only logical lines from
the selected lines or the whole file when there’s no selection. It uses the
same Unicode whitespace rules as paragraph navigation and preserves the file’s
LF or CRLF style. One Undo restores the removed lines and original selection.

**Trim Trailing Whitespace** removes spaces and tabs at the ends of selected
lines, or throughout the file when there’s no selection. It preserves line
breaks and the file's line-ending style. Undo restores the whitespace and
the original selection in one step.

**Ensure Final Newline** replaces whitespace at the end of a nonempty file
with one line break. It uses the document's LF or CRLF setting and leaves
earlier lines untouched. An empty file stays empty. One Undo restores the
original ending and selection.

Ctrl+/ toggles line comments for the current line or the selected lines. If
every applicable line is commented, it removes the markers. Otherwise, it
adds a marker at the shallowest indentation in the selection. Multi-line
selections apply comments to nonblank lines. The command preserves shebangs
and wraps documentation comments in a regular comment. Undo restores the
text and selection in one step.

Markers come from the file extension. V, Rust, C-family languages,
JavaScript, TypeScript, and JSONC use `//`. Shell scripts, Python, Ruby, TOML,
and YAML use `#`. Lua, SQL, and Haskell use `--`. The shortcut reports an error
when the file type has no supported marker.

Files ending in `.v`, `.vsh`, `.rs`, or `.json` get lexical highlighting for
keywords, strings, numbers, and comments where the language allows them.
Highlighting follows edits, undo and redo, and changes to the file extension.

## Browse a project

Open a local folder from the command line or with **Open File or Folder**.
Click a folder to expand or collapse it. Click a file to open it or switch to
its existing tab. With the sidebar focused, use the arrow keys to navigate
and Escape to return to the editor. On Linux, press Enter to open the selection.
On macOS, click a file or select it and press Space to open it in an italic
preview tab while keeping focus in the sidebar. Opening another preview
reuses that tab. Space on a folder expands or collapses it. Double-click the
file or its tab, edit the file, or use **Close Other Tabs** on the preview to
keep it open.
Choose **Keep Preview Tab** from its context menu, or run the command from
the Command Palette while the preview is active.
Back and Forward reuse the preview tab when they reopen a previewed file.
A preview of a recently closed file restores its saved tab state. Reopening
that file from the closed-tab history keeps the existing preview open.
On macOS, the sidebar uses the built-in Zed file and folder icons. Folder
icons show whether the folder is open, and each nesting level adds 20 points
of indentation.
Folders with a single child folder share one row, such as `src/tools/bin`.
Use Left and Right to select a path component within the row. Right-click a
component to act on that folder.
Indent guides connect nested rows on macOS and highlight the selected branch.
Option-click a guide to collapse its folder.
Parent folders pin to the top as you scroll through a branch. Click a pinned
folder to scroll back to it.
Option-click a folder to expand or collapse its descendants. **Expand All**
and **Collapse All** in the context menu apply to the clicked folder or the
project heading. With the sidebar focused, Cmd+Right and Cmd+Left on macOS
expand and collapse the entire tree. Linux uses Ctrl+Right and Ctrl+Left.
Drag the divider between the sidebar and editor to change the sidebar's width.
The window remembers the chosen width when you hide and reopen the sidebar.
Scroll sideways over the sidebar or drag its horizontal scrollbar to read
long filenames and compact paths.
Rest the pointer on a row for a moment to see its full path. On a compact
folder row the tooltip shows the path to the deepest folder.

On macOS, choose **Unfold Directory** from a compact folder row's menu to
show its folders on separate rows. Choose **Fold Directory** on an unfolded
folder to restore automatic compaction along its single-child folder chain.

With a project open, run **Reveal Active File in Project** from the Command
Palette to show the sidebar, expand the active file's parent folders, and
move the sidebar selection to the file. Other expanded folders stay open.
Opening or switching to a project file also selects it in the tree and
scrolls it into view without moving keyboard focus. A closed sidebar keeps
its selection ready for when you reopen it. When Git is available, ignored
files in collapsed folders can be revealed with the explicit command.

The browser reads each folder when it expands, with folders listed before
files. Names use natural order, so `file2.txt` comes before `file10.txt`.
In a Git worktree, labels show added, modified, deleted, conflicting, and
ignored paths. Collapsed folders show the most significant change beneath them.
The visible sidebar checks the root and expanded folders for changes,
keeping surviving expansions, the selection, and the scroll position as it
updates. Use the ↻ button or F5 while the sidebar has focus to refresh the root
and collapse its subfolders. The tree skips Git metadata, directory symlinks,
special files, and entries with invalid UTF-8 names. Open tabs stay available
when you change the project root.

Right-click a sidebar entry, or press Shift+F10 while the sidebar has focus, to
open its context menu. On macOS, Control-click also opens the menu. The sidebar
heading and empty space offer creation at the project root.

On macOS, **Reveal in Finder** selects the clicked item from the sidebar or
file tab menu. With the sidebar focused, press Option+Cmd+R to reveal the
selection. The Command Palette uses the sidebar selection when it has focus
and the active file otherwise.

On macOS, choose **Open in Default App** from a sidebar entry's menu or the
Command Palette while the sidebar has focus. Control+Shift+Return opens the
selected file or folder through macOS.

Use **Copy Path** or **Copy Relative Path** to copy a file or folder path as
plain text. The sidebar and tab menus use the item you clicked. The Command
Palette uses the selected sidebar entry while the sidebar has focus and the
active file tab otherwise. Relative paths start at the open project folder.
On macOS, press Command+Option+C in the sidebar to copy the selected path,
or Command+Option+Shift+C to copy its project-relative path.

**Copy File Name** and **Copy File Name Without Extension** use the active
tab, including while the sidebar has focus. The second command copies
`archive.tar.gz` as `archive.tar` and keeps names such as `.env` intact.

Choose **New File** or **New Folder** from the sidebar menu, or run **New File
in Project** or **New Folder in Project** from the Command Palette. With the
macOS sidebar focused, Cmd+N starts a file and Cmd+Option+N starts a folder.
Type the name in the new sidebar row and press Return. The row appears inside
the selected folder or beside the selected file. On Linux, the prompt shows
the path relative to the project root. Enter a path such as `notes/week1/day1.md`
to create the missing parent folders along with the file. In the macOS name
field, end the path with `/` to create a folder. New files open in a tab, and
new folders are selected in the sidebar. Existing files and folders are protected
from replacement. Creation paths cannot pass through directory symlinks.
The macOS name field marks invalid and duplicate names as you type and warns
when a name starts or ends with spaces. The same feedback applies to renaming.

Choose **Rename** from the sidebar menu, press F2 on a selected entry, or run
**Rename Project Entry** from the Command Palette. On macOS, Return also
starts a rename in the sidebar. For files, the field selects the name before
the final extension. Press Return to apply the change or Escape to cancel.
The entry stays in its current folder. An existing entry cannot be replaced.
Open tabs follow the renamed paths and keep their unsaved edits and undo history.
Recently closed tabs also follow the new paths.

Choose **Duplicate** from the sidebar menu or run **Duplicate Project Entry**
from the Command Palette. On macOS, Cmd+D also duplicates the selected entry.
Copies run in the background and appear beside their originals with ` copy`
appended to the name and a number if needed. You can start another copy while
one is running. If you stay on the latest request's original selection, a file
copy opens in a tab using the saved contents and the copy's name is selected
for editing. Escape keeps the generated name.

Choose **Copy** on a sidebar file or folder, then **Paste** on the destination.
Use Command+C and Command+V on macOS or Ctrl+C and Ctrl+V on Linux while the
sidebar has focus. Pasting on a file uses its parent folder. A paste keeps
the source name when it is available and offers a rename when it generates a
copy name. Copies use saved contents and run in the background.

**Cut** marks a sidebar entry for a move. Use Command+X on macOS or Ctrl+X
on Linux, then paste into its destination on the same filesystem. Open tabs
follow the move and keep unsaved edits. After the move, another paste copies
the entry from its new location.
The status bar tracks copies in progress, and a failed copy opens a
dismissible notification.

Choose **Move** from the sidebar menu or run **Move Project Entry** to move a
file or folder. Enter the destination path relative to the project root,
including the file or folder name. The destination parent must exist on the
same filesystem. The move protects existing entries and preserves open tabs,
recently closed tabs, and expanded folders in the sidebar.

On macOS, choose **Trash** from the sidebar menu or press Backspace or
Forward Delete with an entry selected. Confirm to move it to the system
Trash. Cmd+Backspace moves the selected item immediately. Open tabs retain
their contents and unsaved edits, which you can keep with Save As. With the
sidebar focused, Cmd+Z and Cmd+Shift+Z undo and redo renames, moves, cut-and-paste
moves, and Trash actions in order. Redo asks before moving an item back to Trash.
Undo and redo protect existing destinations and keep open edits. Finder can
also restore trashed items.

Ctrl+P opens **Find File**. Type part of a filename or a relative path, then
use the arrow keys and Enter to open a result. You can also click a result.
Search results include named tabs in the search folder before their first
save. These tabs stay out of recent-file history until saved.
**New** identifies a tab that has never been saved. **Missing** identifies
a previously saved tab whose file is no longer on disk. Press **F5** to
refresh these labels in search results and marked files.
Select a folder in the sidebar and choose **Find File in Folder** from the
Command Palette to search that folder and its descendants. From a selected
file, the command searches its parent folder. On Linux the command is also
available in the sidebar folder menu.
Press **Command+Option+C** on macOS or **Ctrl+Alt+C** on Linux to copy the
highlighted file or folder’s path. Add **Shift** for a path relative to the picker’s
search folder when the file is inside it. These shortcuts also work while
reviewing marked files.
Press **Tab** to mark or unmark the current search result and move down.
Change the query to find and mark more files. Each mark keeps its original
line, column, or range. Press **Enter** to open the marked files in order.
If any files fail to open, Find File reports the count and shows only the
remaining marks for review. Press **Enter** to retry them or **Escape** to
return to the original search with those marks intact.
Select a mark to see its last error in the status bar. **Failed** indicates
an open error for a file that still exists, such as unsupported binary text.
**F5** clears previous errors and checks the paths again.
Press **Shift+Tab** to review the marked files and their saved locations.
In review, **Command+Shift+C** on macOS or **Ctrl+Shift+C** on Linux copies
all marked absolute paths in opening order, one per line. The list uses
the paths saved when you marked the files and omits line and column numbers.
Use **Command+Shift+R** on macOS or **Ctrl+Shift+R** on Linux in review to
copy the list relative to the current search folder. If any marked file
is outside that folder, Find File identifies it and leaves the clipboard unchanged.
In review, **Command+Shift+L** on macOS or **Ctrl+Shift+L** on Linux copies
the list with saved locations such as `src/main.v:12:3` or `src/lib.v:5-9`.
Paths outside the search folder stay absolute. Marks without a location
contribute just their path.
In review, **Command+Shift+U** on macOS or **Ctrl+Shift+U** on Linux copies
one absolute `file://` link per mark. Links encode special characters and
keep positions such as `#L12C3` and ranges such as `#L5-L9`. Use this format
to paste the list into Find File from a different search folder.
In search or review, press **Command+Shift+V** on macOS or **Ctrl+Shift+V**
on Linux to append a list of paths or locations, one per line. Relative paths
start in the current search folder. Blank lines and duplicate files are
skipped, keeping the first location. If any line names a folder or cannot
be resolved, the batch stays unchanged. Otherwise review selects the first
new mark. Ordinary paste still edits the query.
In search or review, **Shift+Escape** clears all marks and returns to the
current search without opening any files.
In review, **Home** and **End** select the first and last marks. Hold **Alt**
(Option on macOS) with either key to move the selected mark to that end of
the list. **Alt+Up** and **Alt+Down** move it one row at a time.
**Page Up** and **Page Down** jump by the number of fully visible rows.
Hold **Alt** with either key to move the selected mark by a page, stopping
at the first or last row. **Enter** opens the files from top to bottom.
Review shows **Missing** if a marked path disappeared and **Folder** if a
directory replaced the file. **Redirected** means a symbolic link now sends
the marked path to a different file. Opening or previewing that mark from
search results or review leaves it marked for retry. To open the new
destination, unmark the old entry. If the current query is an explicit path
or local link to that entry, Find File resolves it again immediately.
This also happens when **Shift+Enter** opens the marked file or when
a batch opens it and leaves other marks for retry.
A failed open or preview refreshes these labels automatically. After restoring
a file, press **F5** to update its label or retry at the marked location.
Select an entry and press **Tab** to remove it from the batch, or **Shift+Enter**
to open it and remove it from the batch. **Shift+Tab** or **Escape** returns to
your search. You can also type to resume searching. Reopening review in
the same picker returns to the selected file, even after a batch retry.
Removing that mark selects the next file or, at the end, the previous one.
Press **Shift+Enter** to open the selected file as a regular tab and move to
the next result. The picker stays open with the same query, and Escape closes
it with the files still open.
With the query empty, recently opened files in the search folder appear first,
newest first. You can reopen them while the folder scan is still running.
Append `:line` or `:line:column` to jump to a location, or `:first-last` to
select whole lines. Filenames that match the query including the suffix appear
first and open at their current or restored caret position.
Paste an absolute path or a local `file://` link to open an existing file,
including one outside the project. Paths starting with `./` or `../` are
relative to the picker’s search folder. Use `~/` for a path in your home
folder. These explicit paths and local links also find named tabs before
their first save. **Tab** can mark these files alongside project matches.
Queries that resolve to the same path share a mark.
You can paste a path or local link with surrounding quotes. For paths, a
location suffix can follow the closing quote, as in `"path with spaces.txt":12:3`.
Path suffixes such as `:12:3` and URL fragments such as `#L12-L15` work here too.
Type `src/`, `./src`, or a local folder link and press **Enter** to search
that folder. A trailing slash selects an existing folder by its exact path.
If there’s no exact match, a partial path like `sr/` still searches filenames
in the current scope. Use `..` or `../` to move up one level. With files
marked, use **Shift+Enter** to switch folders and keep the marks.
With an empty query, press **Backspace** to move up one folder while
keeping marked files. Backspace stops at the default search folder.
To go above it, enter `../`. With an empty query, **Alt+Home** (Option+Home
on macOS) returns directly to the project root, or to the original file’s
folder if no project is open. Marked files stay selected.
With the query empty, **Alt+Left** and **Alt+Right** (Option on macOS)
move back and forward through folders visited in this picker. Find File
skips unavailable folders and remembers them in case they return. If no
folder in that direction opens, the current search stays in place. Opening
another folder after going back replaces the forward history. Closing
Find File clears this history.
Press **F5** to rescan the current search folder after files change on disk.
The picker keeps your query, marked files, and folder history. It restores
the highlighted file if it still appears in the results, unless you move
the selection while the scan runs. If a file is deleted outside the editor,
you can still search for its open tab by name. Opening that tab preserves
your edits without recreating the file. If a folder or symbolic link replaces
the file, search by name to find the original buffer labeled **Tab only**.
Use a trailing slash to search inside a replacement folder or an explicit
path such as `./notes.txt` to open a link’s destination separately.
If the selected result disappears or falls out of the top 50, the picker
leaves the results unselected.
Scrolling with the wheel or trackpad leaves the selection empty while the
picker looks for the file or if it cannot find it.
Press **F5** to retry, **Down** to select the first available result, or
click a result to open it. Enter still opens marked files. If the folder
cannot be read, the previous results remain available.
On macOS, F5 keeps **Create File** selected if the proposed path is still
available. If the file now exists, F5 selects that file instead.
Pressing Enter on **Create File** also honors a `:line:column` suffix if
the file appeared after the scan or the path already has an unsaved tab.
Press **Option+Enter** on macOS to open the selected file in the reusable
preview tab. Open the same result with Enter to keep it as a regular tab.
The picker uses Zed's translated fuzzy matcher and shows the 50 best matches
as it scans the folder tree. Relative paths distinguish files with the same
name. Opening an existing tab restores its unsaved buffer.

The picker searches the project root, or the active file's parent folder when
editing a loose file. An untitled window with no project opens the path prompt.
The picker follows the sidebar's file listing rules, including files visible
in the sidebar that Git ignores.

**Find in Project** searches for literal text. Press
Ctrl+Shift+F, type a query, then select a result with the arrow keys or mouse.
Enter opens the match and selects its text. If the file was in a preview
tab, it stays open as a regular tab. The list shows up to 100 matches with
their relative paths, line numbers, columns, and excerpts.

Opening a result checks the target tab for disk changes and preserves unsaved
edits. If the match has moved or disappeared, search stays open. Press **F5**
to update the results.

Project search uses the same Whole Word and Match Case shortcuts as Find and
Replace. These settings are remembered for project searches in the window.
Opening a result brings its query and settings into the tab for Find Next and
Find Previous.

Search uses the project root or the active file's parent folder. Open files
contribute their current buffers, including unsaved edits to named files.
Disk search reads regular UTF-8 files up to 4 MiB and stays within the root
when following file links.

Press **F5** in Find in Project or Find in Folder to rescan the current folder
and rerun the query. This picks up new, moved, and deleted files. Refresh
follows a match to a new line when its excerpt and column uniquely identify
it in the same file before and after the scan. If indentation changed, refresh
also checks the text and column relative to the first nonblank character.
When that comparison is ambiguous, it falls back to the original byte offset.
Selecting another match during the scan takes precedence.

F5 also checks open tabs in that folder for disk changes, preserving unsaved edits
and flagging conflicts. On macOS, the search tab keeps its filters,
replacement text, and folds for files that still match. Newly matching files
appear expanded.

On macOS, click a match or press **Enter** from the query to focus the results.
Click the up or down arrow beside an excerpt to reveal up to two more lines
in that direction. Click the two-way arrow on a divider to reveal up to two
lines from each side of the gap. Excerpts merge when they meet. Folding a file preserves
the extra lines until you refresh or run another search.

On macOS, Project Search accepts multiline selections, pasted text, and
queries carried over from Find. Both the query and replacement accept
multiline pastes and grow independently to four visible rows. Press
**Control+Enter** to insert a line break. **Up** and **Down** move between
lines and recall history at the start or end of the query. **Home** and **End**
move to the start and end of the current line. In the replacement field,
**Enter** replaces the selected match and **Command+Enter** replaces all.

In regex mode, use `\n` to match a line break, including in CRLF files.
For example, `cat\ndog` matches two consecutive lines, while `cat\\ndog`
matches a literal backslash and n between the words. On macOS, excerpts
show the entire multiline match or replacement. Click any of its lines to
select it.

On lines with several matches, a click selects the nearest one. Double-click
a result to open its file with that match selected. While scrolling, click the
pinned file header to collapse its results or **Open File** to open the selected
match. Use **Left**
to collapse the selected file and **Right** to expand it. **Up** and **Down**
visit each folded file once and each visible match individually. **Home** or
**Command+Up** jumps to the first match. **End** or **Command+Down** jumps
to the last match. **Page Up** and **Page Down** move by one page of results
without wrapping. These shortcuts preserve folds. **Command+G**
still visits every match, including hidden ones. **Command+Shift+Enter**
collapses all files, including incoming results during a scan. Press it again
to expand all results.

If a regular expression is invalid, the macOS search tab keeps the previous
results visible and disables Replace Next and Replace All until you fix the query.
Both commands wait for the scan to finish. If the count shows **100+**, narrow
the search before using Replace All. Replace Next still works on visible matches.

Choose **Find in Folder…** from a sidebar folder's menu to search that folder
and its descendants. On macOS, Command+Option+Shift+F uses the selected folder
or the selected file's parent. **Find in Folder** in the Command Palette
uses the same selection while the sidebar has focus.

## Rendering and clipboard

The renderer paints tabs with unsaved-change indicators, text, selection and
search highlights, a caret, line numbers, and a status bar. The viewport scrolls
vertically and horizontally and follows the caret after editing or navigation.
Drag the vertical scrollbar thumb to move through the document, or click its
track to scroll a page. The wheel, trackpad, and scrollbar all stop at the
final full page, including when a line wraps, and preserve the caret and
selection.
With soft wrap off, a horizontal scrollbar appears when a visible line extends
past the viewport. Drag its thumb or click its track to pan without moving the
caret or selection. Horizontal wheel and trackpad scrolling stop at the right
edge of the longest visible line. If you scroll down to shorter lines, you
can still pan back to the left.

macOS uses Quartz and Core Text. Linux uses Cairo and Pango. Both use native font
fallback. V UI presents the finished raster; see [V UI window host](#v-ui-window-host).

Clipboard operations use the platform clipboard through V UI. Failed, unsupported or timed-out
transfers are recoverable input events. Only one paste request can be pending.
Editing, navigating, changing documents or prompts, or switching away from the
window cancels the paste. The editor waits for the canceled request to finish
before accepting another paste and discards any late text or error message.

When the editor has no selection, **Copy** and **Cut** use the current line.
Clipboard text includes the line break when present. Cut removes the line
after the clipboard write succeeds, and Undo brings it back.

**Cut to End of Line** cuts from the caret to the end of the logical line,
including text past soft wraps. With a selection, it extends the later endpoint
to that line's end. At the end of a line with no selection, it cuts the line
break and joins the next line. The edit happens after the clipboard write
succeeds, and one Undo restores the text and original selection.

**Paste Above Line** inserts clipboard text before the current line or the
first line of a selection. It adds a line break when the text needs one and
keeps the caret and selection on the original text. Undo removes the
pasted lines in one step.

**Paste with Matching Indentation** aligns the shallowest nonblank clipboard
line to the destination line and preserves the relative indentation of the
other lines. It keeps blank lines and uses four-column tab stops. When pasting
after text on a line, the first pasted line starts at the caret. The command
pastes single-line text literally, and one Undo restores the original text and
selection.

## File behavior

On macOS, **Save As** and the first save of an untitled tab use the system
Save panel. **Save All** also opens it for each unsaved tab that needs a path.
Canceling stops the operation and keeps any remaining edits in their tabs.
Use **Save to a Path** in the Command Palette to type a destination. On
Linux, **Save As** opens that same path field. On macOS, replacing an existing
destination from that field or reloading a file with unsaved changes opens a
confirmation sheet. Press Escape to cancel or click **Replace** or **Reload** to
confirm.

Use **Toggle Read-Only Mode** to protect the active tab from editing, including
Undo and Redo. You can still navigate, search, copy, save existing changes,
and reload from disk. Run the command again to resume editing. The mode applies
to the open tab and leaves the file's permissions intact.

Opening and reloading validate UTF-8 and reject NUL-containing binary input.
UTF-8 BOM and CRLF line endings are preserved. Opening a symbolic link records
its resolved target. Save As rejects replacing a symbolic link.

The desktop editor checks open files about twice a second. Clean tabs reload
regular UTF-8 files up to 16 MiB when their contents change. Tabs with unsaved
changes keep their edits and show an exclamation mark if the disk contents
change. Missing files, failed reloads, and larger changed files also show a
warning in the tab and status bar.

Manual and automatic reloads adjust all carets and selections to the new
text. Selections that overlap after a deletion merge. If you have scrolled
down, the top visible text follows insertions and deletions above it, even in
background tabs. Undo restores the previous text and selections, and Redo
restores the reloaded state. Undoing or redoing a reload or line-ending
change keeps your current reading position when the text is still present.

Choose **LF (Unix)** or **CRLF (Windows)** from the line endings menu. Press L
or C to select the respective format, or Esc to cancel. The change applies to
the active tab and is undoable. When the document contains line breaks, it
marks the tab as modified. Save writes all line breaks in the selected format.
Changing line endings and saving preserve all carets and selections. Undo
and Redo restore the selections recorded when you changed the format.

Use Ctrl+Shift+R to reload disk changes in the active tab. If the tab has
unsaved changes, press R to reload or Escape to cancel. A successful reload
updates the saved baseline and file format. Undo restores previous text and any
unsaved line ending conversion discarded by the reload. If reloading fails,
the tab keeps its text and undo history.

Saving writes and syncs a temporary file on the destination filesystem,
preserves an existing file's owner/group/mode, then atomically renames it and
syncs its parent directory. The saved baseline and document path change only
after the operation succeeds. Comparing disk bytes with the opening/last-save
snapshot detects an externally modified file before a normal save. This is not
a cross-process lock: another writer can still race the check. A first Save also
rejects a destination that appeared after starting a new file; explicit Save As
obtains confirmation before replacing it. ACLs and extended attributes are not
copied. The Windows atomic-replacement attachment remains an explicit
error-returning placeholder.

## V UI window host

V UI owns the desktop window, its event loop, keyboard and pointer input, the
clipboard and the title, as it does for Witty and Vox. The editor still draws
every pixel with the existing Core Text or Pango renderer. That keeps text
shaping, metrics and colors identical to the `--render` output and the
reference captures. The editor does not draw any V UI widgets yet.

| Part | Role |
| --- | --- |
| Upstream V UI | Window, event loop, input, clipboard, title, surface image and timers |
| `editorhost/` | Ownership-checked: runs the V UI window, converts its input to editor events, schedules editor work and presents frames |
| `editorplatform` hosted raster | Draws at the window's backing scale and keeps the AppKit sheets, panels and Finder services |

V UI runs with its custom renderer (`-d ui_custom_rendering`) on every
platform. Each editor frame is copied as premultiplied RGBA into a Sokol stream
image and drawn as a full-window V UI surface, one texel per framebuffer pixel.
With gg's frame recorder on the OpenGL backend, a captured 2× frame matched
`zed-editor --render out.png --render-scale 2` exactly, except for the caret
when the blink phase differed. The Metal backend uses the same copy pipeline and
nearest sampling. Its drawable was not captured: the validation session lacked
screen-recording permission.

The Metal layer is left without a color space, so sRGB theme colors reach the
display unconverted. This matches Zed 1.31.0, which sets Display P3 only when
`use_display_p3` is enabled; the default is `false`. The previous AppKit host
drew a color-managed sRGB image.

Editor work runs from V UI's input filter and from a 30 ms tick (16 ms while a
button is held). On macOS the tick runs from the main run loop, never inside
V UI's frame build, so the Open and Save panels and the confirmation sheet can
run their nested event loops. Frames drawn while one is open show the last
raster. On Linux the tick runs before the next V UI frame.

Input keeps the previous hosts' key identities and text semantics. Shortcuts
and function keys arrive as keys without text. Typed text arrives as committed
UTF-8, including surrogate pairs. AppKit still supplies click counts and
unscaled trackpad deltas. On X11 the host counts clicks itself, within 400 ms and
five pixels. Window-close requests are cancelled first and handed to the
editor's save, discard and cancel flow.

Known gaps in V UI's Sokol backends:

- No input-method composition. Japanese, Chinese and Korean input methods, the
  macOS emoji picker and X11 XIM do not reach the editor. Dead keys still
  produce composed characters on macOS.
- The X11 backend reads the keyboard map only when it opens the display. A
  keysym bound later, as xdotool does when typing characters missing from the
  layout, is not seen. The X11 test binds its characters before it launches the
  editor.
- Without an X11 display, the editor reports the error and suggests `--render`
  before V UI starts, because Sokol cannot recover from it.

V UI is written for V's value semantics, and its `v.mod` declares
`value_semantics: true`. An `-ownership` program imports such a module like the
standard library: its bodies are not checked for moves, and its allocations are
left to the garbage collector. The editor's own modules keep every ownership
check. An owned value passed to V UI by value is moved, as with standard library
calls. This needs V at `e83d5a08` or later; earlier compilers cannot read the
field and checked V UI as project code.

`scripts/install_ui.sh` follows upstream V UI's default branch on every build,
like the managed V checkout, under `build/ui-modules`. The build prints the
revision it used. Set `ZED_UI_SOURCE` (or the older `ZED_UI2_SOURCE`)
to fetch from another repository; `~/.vmodules` is not used.

The direct import was validated with unmodified V 0.5.3 at
`1d070e41186f55caa11856ec8440d72eba47e2f5`, built with `-prod -d ownership`,
and UI2 at `721e33122faaf55525311bd44e968291303939c2`, which declares
`value_semantics: true`. On macOS, `test_editor_app.sh` and the host tests
passed. A 2× gg recorder capture matched the raster, and in-process AppKit
input checked typing, Return, the Command Palette, the dirty-close sheet,
Escape and Command-Q. On Linux arm64 with Xvfb and Mesa, the document,
integration and host tests passed, along with the complete `test_editor_x11.sh`
application suite.

## Ownership and source provenance

The existing `textbuffer/` implementation translates Zed's `crates/text/src/text.rs`
at upstream revision `1ee5d079e0c70319134f3579db345be210b808bb`. Its original
logic, source mappings and comment archive remain in place. This application
uses its real edits, transactions, history, UTF-8 positions and line-ending
conversion. It does not introduce a second mutable text model.

`editorapp`, `editorui`, and `editorplatform` are the concrete integration
attachments needed to run that translated engine. They are not counted as
additional complete Rust-file translations. The broader translated GPUI,
workspace, editor and project contracts remain available independently.

| Resource boundary | V ownership representation |
| --- | --- |
| Buffer and document state | `Document implements Owned` uniquely contains `textbuffer.Buffer` |
| Native window and rendering resources | `Window implements Owned, Drop`; moving transfers the one cleanup obligation |
| V UI-hosted raster | The hosted `Window` owns its queued events; `editorhost` owns the `Editor` for the window's lifetime |
| Application | `Editor implements Owned` owns its window, project tree, and the document in each tab |
| File descriptor | `FileDescriptor implements Owned, Drop`, with explicit close and idempotent cleanup |
| Drawing / event handling / edits | Exclusive `mut` borrows; no native callback retains an `Editor` borrow |
| Text crossing the native event boundary | Owned copy made before releasing native event storage |
| Snapshots / clipboard / prompt strings | Owned strings; borrowed `&string` arguments are temporary call views |

The [platform notes](../modules/platform/native/editorplatform/README.md) describe native resource
lifetimes, text input, clipboard protocols, ABI provenance and retained licenses.
The API supplies typed, explicit missing-adapter errors on other platforms.
Headless rendering has real pixels but no OS clipboard or title operation.

## Validation

Run the focused application suite after refreshing the compiler:

```sh
V_COMPILER="$PWD/build/toolchain/v/v" bash scripts/test_editor_app.sh
V_COMPILER="$PWD/build/toolchain/v/v" bash scripts/test_editor_app_asan.sh
```

This compiles and runs document regressions, dispatches edits through the actual
application event route, verifies save/reopen bytes, undo/redo, Find/Replace,
Unicode grapheme deletion, word shortcuts, overwrite and dirty-close decisions,
recoverable input errors, reload and undo, project navigation, fuzzy file search,
project text search, block indentation, line editing and comments, mouse
selection, and actual raster output. The platform probe checks text geometry,
hit testing, clipping, resize, and native-resource release.
Each run creates a fresh directory under `build/` and leaves files from
interrupted runs untouched. After checking its screenshot, the suite publishes
it as `build/editor-integration.png`.

The suite first verifies a positive ownership control and two strict compile-only
rejections through the real `new_editor` constructor. Using either the document
or window after moving it into the editor must fail at the marked source line
with the intended moved-value diagnostic. No rejection fixture is executed.

The editor test runner allows 60 seconds per command by default. The
sanitized integration suite uses `--timeout 180` to allow for instrumentation
overhead. The same deadline covers command exit and output from helpers
that inherit the log pipe. A timeout stops the test process group, returns status 124, and
saves the output and timeout message in `build/editor-ui/<executable>.log`.

The editor tests fail on duplicate frees and sanitizer errors even when the
process exits successfully. Run `bash scripts/test_editor_log.sh` to check
log handling alone. Concurrent test runs check their own output before
publishing the most recently completed log for each executable.
The X11 suite checks startup without a display, headless
rendering, and the live editor through shutdown. If the live editor fails,
its output is saved in `build/editor-ui/x11-failure.log`.

From a logged-in macOS desktop session, pass `--macos` to
`scripts/test_editor_app.sh` to exercise window creation, native keyboard and
pointer delivery, opening and closing tabs, saving, undo, and the dirty-close
prompt.

For Linux OS-window and clipboard coverage, install `xvfb`, `xdotool`, and
`xclip`, then run:

```sh
xvfb-run -a bash scripts/test_editor_app.sh --x11
```

The live probe opens two native windows and checks small and incremental Unicode
clipboard transfers, a transfer timeout, and successful clipboard recovery. The
application smoke test drives a real window through project browsing, fuzzy
file search, tab switching, editing, mouse selection, clipboard paste and copy,
save, undo, resize, and close.
`.github/workflows/editor.yml` runs this path on Linux using freshly built V.

Use `--render` to generate a PNG headlessly.

```sh
./build/zed-editor --render build/editor.png path/to/file.txt
```

Toggle Line Comment passed macOS AppKit, ownership, and ASan/UBSan checks with
**V 0.5.3 a5a7a8b** at source revision
`a5a7a8b847d75e86b2f581981d6a514d744a3a5e`. The translated input behavior
suite also passed. The same compiler exported ownership-checked Linux arm64 C,
which Ubuntu Clang linked for integration and live X11 shortcut tests.

Word movement, selection, and deletion passed the macOS AppKit, ownership, and
ASan/UBSan suites with **V 0.5.3 282ed10** at source revision
`282ed1064e8b3b9ca3d292cfa5b047a85cc734eb`. Linux arm64 integration and live
X11 shortcut tests passed using ownership-checked C from the same compiler.

Reload File passed document and application regressions, live AppKit and Linux
arm64 X11 tests, ownership checks, and ASan/UBSan with unmodified upstream
**V 0.5.3 ade6ea2** at source revision
`ade6ea2fb79923e29159dd122288e87907e6ec5a`.

Mouse word and line selection passed native macOS AppKit and Linux arm64 X11
tests, ownership checks, and ASan/UBSan with unmodified upstream
**V 0.5.3 be578f0** at source revision
`be578f0f731ca9c31d6e743ff42e5821f3310590`.

Delete Line and Join Lines passed document and application tests, live macOS
AppKit and Linux arm64 X11 shortcut tests, ownership checks, and ASan/UBSan with
unmodified upstream **V 0.5.3 304a4fd** at source revision
`304a4fdadeaf1fa6b1d1e9f3494fa036ad1b6a39`.

Bracket pairing passed application tests, live macOS AppKit and Linux arm64 X11
input checks, ownership checks, and ASan/UBSan with unmodified upstream
**V 0.5.3 fc6e64e** at source revision
`fc6e64e1f95e14a64312574159e81b9a4837ccea`.

Quote wrapping and Undo passed live macOS AppKit and Linux arm64 X11 input
tests. Integration tests covered backward multiline Unicode selections, CRLF,
and literal text input. Ownership checks and ASan/UBSan passed with unmodified
upstream **V 0.5.3 814557c** at source revision
`814557c5c93beb056809a893294a3cb7b1423727`.

Enter inside empty bracket pairs passed document and application regressions,
live macOS AppKit and Linux arm64 X11 tests, ownership checks, and ASan/UBSan
with unmodified upstream **V 0.5.3 4ef3a2f** at source revision
`4ef3a2f67a6a08c0f8f40b9eb4b455810d2e99f4`.

Whole Word Find and Replace and the live match preview passed document and
application regressions, live macOS AppKit and Linux arm64 X11 tests,
ownership checks, and ASan/UBSan with unmodified upstream **V 0.5.3 4d1cddb**
at source revision `4d1cddba298c306d03f34760343739badbc70a5a`.

Match Case passed Unicode Find and Replace tests, live macOS AppKit and Linux
arm64 X11 tests, ownership checks, and ASan/UBSan with unmodified upstream
**V 0.5.3 a5c9f43** at source revision
`a5c9f43ff178d453b0a53a45721584f917708a0c`.

Project search with Whole Word and Match Case passed document and application
tests, live macOS AppKit and Linux arm64 X11 tests, ownership checks, and
ASan/UBSan with unmodified upstream **V 0.5.3 65e48d9** at source revision
`65e48d9671a7aeaf64aa2a207c26038841e26e3d`.

Matching bracket highlighting and navigation passed document and application
tests, live macOS AppKit and Linux arm64 X11 tests, ownership checks, and
ASan/UBSan with unmodified upstream **V 0.5.3 0176876** at source revision
`0176876f9f27979395fa4d1fca6f11efdd82b211`.

Line ending conversion passed document and application tests, live macOS
AppKit and Linux arm64 X11 tests, ownership checks, and ASan/UBSan with unmodified
upstream **V 0.5.3 1fed6a7** at source revision
`1fed6a708d73bb0ea7613e90b7a426fcbfb8aff3`.

Ensure Final Newline passed live Linux arm64 X11 checks for saving exactly
one CRLF and restoring the original bytes with Undo. Application tests covered
empty files, repeated runs, and backward selections. The macOS AppKit suite,
ownership checks, and ASan/UBSan passed with unmodified upstream
**V 0.5.3 444e226** at source revision `444e2260603102adf1d5bb29e82ef2df1497ac04`.

Soft wrapping passed document and application tests, live macOS AppKit and
Linux arm64 X11 tests, ownership checks, and ASan/UBSan with unmodified upstream
**V 0.5.3 61e45c5** at source revision `61e45c5c9872fcb7a38da3c174da36a35698c373`.

Relative line numbers passed macOS and Linux arm64 rendering tests with soft
wrapping and reopened tabs. A live X11 check verified the gutter labels before
and after moving the caret. The AppKit suite, ownership checks, and ASan/UBSan
passed with unmodified upstream **V 0.5.3 b59eaa0** at source revision
`b59eaa0cd6a157a9931b6ccf15042e5ec9f4c96b`.

Toggle Line Numbers passed macOS and Linux arm64 integration tests for soft
wrap, mouse hit testing, and reopening tabs. A live X11 check edited text in
the space freed by the gutter. The macOS AppKit suite, ownership checks, and
ASan/UBSan passed with unmodified upstream **V 0.5.3 66ff4e3** at source revision
`66ff4e3d0c477bf75351971e905eca7f1eb45645`.

Open-file monitoring passed document and application tests, live macOS
AppKit and Linux arm64 X11 tests, ownership checks, and ASan/UBSan with
unmodified upstream **V 0.5.3 827b198** at source revision
`827b1985bd52e39aa51f3476d1332f676f2a84ff`.

Automatic project sidebar refresh passed document and application tests on
macOS and Linux arm64, live X11 input checks, ownership checks, and ASan/UBSan
with unmodified upstream **V 0.5.3 d74c97a** at source revision
`d74c97a872906aa0de1c6f8b4da66b270f23d27e`.

The Command Palette passed document and application tests, live macOS AppKit
and Linux arm64 X11 input checks, ownership checks, and ASan/UBSan with
unmodified upstream **V 0.5.3 3c09df7** at source revision
`3c09df7d4596f9183bdde22a4a6c3e66c2b43684`. The translated command palette and
fuzzy matcher tests passed with the same compiler.

Reopen Closed Tab passed document and application tests, live macOS AppKit
and Linux arm64 X11 input checks, ownership checks, and ASan/UBSan with
unmodified upstream **V 0.5.3 8bb29e4** at source revision
`8bb29e4a481832480d70a6a22ff5428d04ad81cc`.

Project file and folder creation passed document and application tests on
macOS and Linux arm64, live X11 file creation, ownership checks, and ASan/UBSan.
The macOS AppKit suite passed with the same unmodified upstream
**V 0.5.3 815cd29** at source revision `815cd29a7cb201276676096695bd0234b4246dd8`.

Project file and folder renames passed document and application tests on macOS
and Linux arm64, including the live X11 rename shortcut. The macOS AppKit suite,
ownership checks, and ASan/UBSan passed with unmodified upstream
**V 0.5.3 f6b4601** at source revision `f6b4601dc001e7c457757ae762630512e8d6ba59`.

Switch Tab shows preview filenames in italics and uses their measured widths
to place directory labels. Editor integration, live AppKit and Linux arm64
X11, ownership checks, and ASan/UBSan passed with upstream
**V 0.5.3 e05efe6** at source revision
`e05efe671cf1b949d0e6cf6769bb29a4013f4579`.

Shift+Enter in Switch Tab keeps the selected preview open on macOS. Editor
integration, live AppKit and Linux arm64 X11, ownership checks, and ASan/UBSan
passed with upstream **V 0.5.3 38ce41e** at source revision
`38ce41e7e8cb3e37993c379d6f6cfea49216c9bc`.

Option+Enter in Find File opens the selected result in the macOS preview tab.
Editor integration, live AppKit and Linux arm64 X11, ownership checks, and
ASan/UBSan passed with upstream **V 0.5.3 589e007** at source revision
`589e0077c88a54c048f079e31a08b42a17c32806`.

Find File accepts line, column, and inclusive line-range suffixes. Editor
integration, live AppKit and Linux arm64 X11, ownership checks, and ASan/UBSan
passed with upstream **V 0.5.3 9fe6d9d** at source revision
`9fe6d9dfcb3eeee223bf354eb22eaa1e28aa9886`.

Find File opens absolute paths and local file links, including paths outside
the project. Editor integration, live AppKit and Linux arm64 X11, ownership
checks, and ASan/UBSan passed with upstream **V 0.5.3 137f483** at source
revision `137f483b4fe019597468bc9315962998a5ff5e3c`.

Find File shows recently opened files in the search folder as soon as the
picker opens. Editor integration, live AppKit and Linux arm64 X11, ownership
checks, and ASan/UBSan passed with upstream **V 0.5.3 a7d80d8** at source
revision `a7d80d84890025b4bf8740968672cea533dc7539`.

Shift+Enter opens the selected file and keeps Find File open for the next
result. Editor integration, live AppKit and Linux arm64 X11, ownership checks,
and ASan/UBSan passed with upstream **V 0.5.3 88b43b0** at source revision
`88b43b03789d74e60874c38dffbffc19ea79e7b8`.

Tab marks Find File results and Enter opens them in order. Editor integration,
live AppKit and Linux arm64 X11, ownership checks, and ASan/UBSan passed with
upstream **V 0.5.3 5157ed0** at source revision
`5157ed02060048e10a27dc3d7171b901cc9096b3`.

Find File keeps marked files and their locations across query edits. Editor
integration, live AppKit and Linux arm64 X11, ownership checks, and ASan/UBSan
passed with upstream **V 0.5.3 23dd1e9** at source revision
`23dd1e9343edc468e501c1c52b4e0783172404f8`.

Find File marks absolute paths and local file links alongside project results.
Editor integration, live AppKit and Linux arm64 X11, ownership checks, and
ASan/UBSan passed with upstream **V 0.5.3 1a648b7** at source revision
`1a648b72a3fccfdee6c0bd1a2137d1089e3fd573`.

Shift+Tab in Find File reviews marked files and their saved locations. Editor
integration, live AppKit and Linux arm64 X11, ownership checks, and ASan/UBSan
passed with upstream **V 0.5.3 58850bf** at source revision
`58850bf2955b54c71152cce5cfcb336a6af25ba3`.

Find File opens exact `./`, `../`, and `~/` paths. Editor integration, live
AppKit and Linux arm64 X11, ownership checks, and ASan/UBSan passed with
upstream **V 0.5.3 edefcc9** at source revision
`edefcc9d452e7a20c5f7fbcfa39090988f2705a2`.

Find File accepts quoted paths and local file links. Editor integration, live
AppKit and Linux arm64 X11, ownership checks, and ASan/UBSan passed with
upstream **V 0.5.3 af07821** at source revision
`af0782109866e10d902d3948914a09885214531b`.

Find File copies the highlighted path in absolute or relative form. Editor
integration, live AppKit and Linux arm64 X11, ownership checks, and ASan/UBSan
passed with upstream **V 0.5.3 4250fef** at source revision
`4250fef987c073ad959ca14a194ee21139ba7562`.

Find File in Folder scopes filename results and relative paths to a sidebar
selection. Editor integration, live AppKit and Linux arm64 X11, ownership
checks, and ASan/UBSan passed with upstream **V 0.5.3 58a83ad** at source
revision `58a83ad60ec43d1b32a9beeec38b9c94239ca82d`.

Find File folder navigation passed editor integration, live AppKit and Linux
arm64 X11, ownership checks, and focused Find File ASan/UBSan tests with
upstream **V 0.5.3 d9c46ea** at source revision
`d9c46eaa57e8fd602c8b6d6c85e4c1c2ef6c4b6c`. The full sanitizer run stopped
in the project search filter tests. ASan also reported the same use after
free in `glob_matches` on the unchanged baseline `6b74e164`.

After fixes to glob matching, Replace All, and multi-cursor undo and redo,
the full editor ASan/UBSan suite passed. Editor integration, ownership
checks, live AppKit, and Linux arm64 X11 also passed with upstream
**V 0.5.3 e757bd7** at source revision
`e757bd78d3b4f5dd7b143580adbdad30c5114f9c`.

Find File navigation with `src/` and `..` passed editor integration, live
AppKit, ownership checks, and ASan/UBSan with upstream **V 0.5.3 d8099d1**
at source revision `d8099d135107f01b1621531dbe28badd095fedc3`. Linux arm64
X11 passed on rerun after the first run stopped at the drag-scrolling check.

Backspace navigation in Find File passed editor integration, live AppKit
and Linux arm64 X11, ownership checks, and ASan/UBSan with upstream
**V 0.5.3 d8099d1** at source revision
`d8099d135107f01b1621531dbe28badd095fedc3`.

Find File folder history passed editor integration, Linux arm64 X11,
ownership checks, and ASan/UBSan with upstream **V 0.5.3 d8099d1** at
source revision `d8099d135107f01b1621531dbe28badd095fedc3`. The full
macOS suite passed on rerun after an AppKit window activation failure.

Skipping unavailable folders in Find File history passed editor integration,
live AppKit and Linux arm64 X11, ownership checks, and ASan/UBSan with
upstream **V 0.5.3 f09cab2** at source revision
`f09cab266aaa8b5a3f807b8b60b057d48004b7db`.

Alt+Home in Find File passed integration, live AppKit, ownership checks,
and ASan/UBSan with upstream **V 0.5.3 f09cab2** at source revision
`f09cab266aaa8b5a3f807b8b60b057d48004b7db`. Linux arm64 X11 passed on
rerun after the first run stopped in Recently Closed Tabs.

F5 refresh and highlight restoration in Find File passed editor integration,
live AppKit and Linux arm64 X11, ownership checks, and ASan/UBSan with
upstream **V 0.5.3 f09cab2**
at source revision `f09cab266aaa8b5a3f807b8b60b057d48004b7db`.

Keep Preview Tab works from the Command Palette and the tab context menu.
Editor integration, live AppKit and Linux arm64 X11, ownership checks, and
ASan/UBSan passed with upstream **V 0.5.3 bbf9c8e** at source revision
`bbf9c8e3d119195e52475938a5d02ade4df08c94`.

Choosing a bookmark keeps an existing preview as a regular tab. Editor
integration, live AppKit and Linux arm64 X11, ownership checks, and ASan/UBSan
passed with upstream **V 0.5.3 fa144ba** at source revision
`fa144baed19c13ac3b69835447f8ed5ce4411a5a`.

Opening a project search result keeps an existing preview as a regular tab.
Editor integration, live AppKit and Linux arm64 X11, ownership checks, and
ASan/UBSan passed with upstream **V 0.5.3 4c62c99** at source revision
`4c62c9916b8578daebaff8682d5a3795d729cc33`.

Reopening a file already shown in a project preview keeps that tab open.
Editor integration, live AppKit and Linux arm64 X11, ownership checks, and
ASan/UBSan passed with upstream **V 0.5.3 ca61a44** at source revision
`ca61a441fee5bb61c6b9aa5525c34b1149a9d8e2`.

Opening a recently closed file restores its saved tab state while honoring
explicit line and range addresses. Editor integration, live AppKit and Linux
arm64 X11, ownership checks, and ASan/UBSan passed with upstream
**V 0.5.3 8353be0** at source revision
`8353be0115dace1600c1c9668f608cfd8e36e0d2`.

Reopened tabs restore bookmarks and labels at their saved line numbers.
Editor integration, live AppKit and Linux arm64 X11, ownership checks, and
ASan/UBSan passed with upstream **V 0.5.3 a6a4d70** at source revision
`a6a4d70c90d7c201bf0dd0720e4be12e0b2f49bf`.

Reopened tabs retain their Find query, replacement text, and search
options. Editor integration, live AppKit and Linux arm64 X11, ownership
checks, and ASan/UBSan passed with upstream **V 0.5.3 511db6e** at source
revision `511db6e75ddf4ff56c317864929054dd2e639318`.

Recently closed tabs retain Read-Only Mode when reopened from the picker,
shortcut, or navigation history. Editor integration, live AppKit and Linux
arm64 X11, ownership checks, and ASan/UBSan passed with upstream
**V 0.5.3 60c48b2** at source revision
`60c48b2a47aaf2fa5ac650a2c0b8121d0b59dc69`.

Reopened tabs restore their saved viewport, including when the caret was
offscreen. Editor integration, live AppKit and Linux arm64 X11, ownership
checks, and ASan/UBSan passed with upstream **V 0.5.3 22e5a5a** at source
revision `22e5a5a28d7cf558c30aca05e6057da260fb2af1`.

Reopen Closed Tab and the Recently Closed Tabs picker record the previous
location in navigation history. Editor integration, live AppKit and Linux
arm64 X11, ownership checks, and ASan/UBSan passed with upstream
**V 0.5.3 31797b3** at source revision
`31797b30efa18fc99a532e91a954c8689a93b061`.

Navigation history reopens recently closed tabs with their saved wrap and
line-number settings. Editor integration, live AppKit and Linux arm64 X11,
ownership checks, and ASan/UBSan passed with upstream **V 0.5.3 abb65d7**
at source revision `abb65d70d32129a6456f171714a7fcac3ea348e8`.

Navigation history records jumps that change only the view and preserves
Forward when the caret, selection, and view are unchanged. Editor integration,
live AppKit and Linux arm64 X11, ownership checks, and ASan/UBSan passed with
upstream **V 0.5.3 d0ddfe2** at source revision
`d0ddfe27e8a483fb0b87ed775e3a8965de4263bf`.

Navigation history restores the viewport across edits and reopened files.
Editor integration, live AppKit and Linux arm64 X11, ownership checks, and
ASan/UBSan passed with upstream **V 0.5.3 d0ddfe2** at source revision
`d0ddfe27e8a483fb0b87ed775e3a8965de4263bf`.

Go to Line's Shift+Enter works with Caps Lock and Num Lock enabled on X11.
Editor integration, live AppKit and Linux arm64 X11, ownership checks, and
ASan/UBSan passed with upstream **V 0.5.3 3aaf658** at source revision
`3aaf6580c3963254a9872d53493640ccad4130f7`.

Go Back and Go Forward preserve the caret's side of a soft wrap when the
boundary still exists. Editor integration, live AppKit and Linux arm64 X11,
ownership checks, and ASan/UBSan passed with upstream **V 0.5.3 c63b6a9** at
source revision `c63b6a94d6988372ab47f1345c4df90f58666e8d`.

Go Back and Go Forward restore both ends of a selection, including after
edits or reopening a file. Editor integration, live AppKit and Linux arm64
X11, ownership checks, and ASan/UBSan passed with upstream **V 0.5.3 c63b6a9**
at source revision `c63b6a94d6988372ab47f1345c4df90f58666e8d`.

Shift+Enter in Go to Line extends a selection to an address. Editor integration
covers forward and backward selections and preserves the anchor when the caret
crosses it. Live macOS AppKit and Linux arm64 X11, ownership checks, and
ASan/UBSan passed with upstream **V 0.5.3 0bf15bd** at source revision
`0bf15bd3937f648075d80b9e73451dacaafc046b`.

Go to Line accepts `:column` on the current logical line. The parser, editor
integration, live AppKit and Linux arm64 X11, ownership checks, and ASan/UBSan
passed with upstream **V 0.5.3 3cbe9bf** at source revision
`3cbe9bfe6a360de14762c34c516716442bcf82f8`.

Go to Line keeps fitting ranges in view, including wrapped ends, and starts
longer ranges at the top. Editor integration, live AppKit and Linux arm64 X11,
ownership checks, and ASan/UBSan passed with upstream **V 0.5.3 7021227** at
source revision `702122733e5015a43332f29c10617831a564b2f0`.

The Go to Line dialog moves aside when it would cover the preview caret.
Editor integration tests cover clicking the moved field and dismissing it
from outside. Live AppKit and Linux arm64 X11, ownership, and ASan/UBSan checks
passed with upstream **V 0.5.3 d5dc83d** at source revision
`d5dc83deda548a29fc408d2ed2c77bdaab88e3a1`.

Go to Line shows a preview caret at the destination column. Editor integration
on macOS and Linux arm64 covers visible columns, horizontal scrolling, and soft
wrap. Live AppKit, X11, ownership, and ASan/UBSan checks passed with upstream
**V 0.5.3 d72600a** at source revision `d72600ac4ee0b80c40956db7ae138fa0f047cb73`.

Relative Go to Line addresses accept Unicode columns and preview the clamped
destination. The parser, editor integration, live macOS AppKit and Linux arm64
X11, ownership, and ASan/UBSan checks passed with upstream **V 0.5.3 d72600a**
at source revision `d72600ac4ee0b80c40956db7ae138fa0f047cb73`.

Go to Line previews and jumps stop at the last full page with soft wrap.
Editor integration, live AppKit and Linux arm64 X11, ownership, and
ASan/UBSan checks passed with upstream **V 0.5.3 d8b6374** at source revision
`d8b63741ce84b242442250581e1a5cd0e6b4deac`.

Go to Line displays the actual destination for oversized line and Unicode
column addresses. The regression passed on macOS and Linux arm64, alongside
the live AppKit and X11 suites, ownership checks, and ASan/UBSan, with
upstream **V 0.5.3 d8b6374** at source revision
`d8b63741ce84b242442250581e1a5cd0e6b4deac`.

Large relative offsets in Go to Line passed the parser and editor integration
tests in both directions. Live macOS AppKit and Linux arm64 X11 tests,
ownership checks, and ASan/UBSan passed with upstream **V 0.5.3 d8b6374** at
source revision `d8b63741ce84b242442250581e1a5cd0e6b4deac`.

Go to Line range previews passed macOS and Linux arm64 integration checks for
wrapped rows and ranges extending past the end of a file. AppKit, X11,
ownership, and ASan/UBSan checks passed with unmodified upstream
**V 0.5.3 144d3f4** at source revision `144d3f41ac0c363bbc10410431baeabf3637f2cf`.

Go to Line's horizontal preview passed the macOS and Linux arm64 integration
checks for off-screen columns and restoring the viewport on Escape. Live
AppKit and X11 tests, ownership checks, and ASan/UBSan passed with unmodified
upstream **V 0.5.3 7c0235a** at source revision
`7c0235afe045e48934251fe4587f71e3ef6a5566`.

Project sidebar resizing passed live macOS AppKit and Linux arm64 X11 input
checks. Integration tests covered selection preservation, width restoration,
and mouse hit testing. Ownership checks and ASan/UBSan passed with unmodified
upstream **V 0.5.3 7c0235a** at source revision
`7c0235afe045e48934251fe4587f71e3ef6a5566`.

Vertical wheel scrolling passed live macOS AppKit and Linux arm64 X11 input
checks. Integration tests covered short files, selection preservation, the
last page of a wrapped line, and scrolling back from a caret placed near the
end. Ownership checks and ASan/UBSan passed with unmodified upstream
**V 0.5.3 e80356a** at source revision `e80356a3a7e669ab0cb70a6a72cd44650de5c3b3`.

Bounded horizontal scrolling passed live macOS AppKit and Linux arm64 X11
input checks. Integration tests covered short files, soft wrap, selection
preservation, and panning back after scrolling to shorter lines. Ownership
checks and ASan/UBSan passed with unmodified upstream **V 0.5.3 d22dc2b** at
source revision `d22dc2bc6a8d4893d3342625dc001a31c80103b8`.

Status bar navigation and inclusive line ranges passed live macOS AppKit and
Linux arm64 X11 input checks. Integration tests covered CRLF, Unicode, invalid
ranges, and navigation history. Ownership checks and ASan/UBSan passed with
unmodified upstream **V 0.5.3 c14e93e** at source revision
`c14e93ee0cdade3ba3dde2d89482a8ae28f99278`.

The horizontal scrollbar passed native AppKit and live Linux arm64 X11 thumb
drags. Integration tests covered page clicks, selection preservation, soft
wrap, and scrolling back from beyond the visible text. Ownership checks and
ASan/UBSan passed with unmodified upstream **V 0.5.3 c14e93e** at source
revision `c14e93ee0cdade3ba3dde2d89482a8ae28f99278`.

The document scrollbar passed native AppKit and live Linux arm64 X11 thumb
drags. Integration tests covered page clicks, selection preservation, and
the final display page of a single wrapped line. Ownership checks and
ASan/UBSan passed with unmodified upstream **V 0.5.3 105e61f** at source
revision `105e61fd05278725daedeb5d9471bca4322db918`.

Horizontal drag autoscroll passed native AppKit view and live Linux arm64 X11
input checks. Integration tests covered scrolling both ways, stopping at the
line end, soft wrap, and copying beyond the original viewport. Ownership
checks and ASan/UBSan passed with unmodified upstream **V 0.5.3 f0ec891** at
source revision `f0ec8911d9be07b289a060b6dbaa545c3466c466`.

Drag autoscroll passed native AppKit view and live Linux arm64 X11 input
checks with a stationary pointer at the edge. Integration tests covered both
directions, stopping on release, and copying to a newly revealed soft-wrap
row. Ownership checks and ASan/UBSan passed with unmodified upstream **V
0.5.3 a013dbb** at source revision `a013dbbd0953e2462640fce0508f65da0e9cc27b`.

Copying selected text by dragging passed the native AppKit Option-drag test
and live Linux arm64 X11 Ctrl-drag, Save, and Undo checks. Integration tests
covered adjacent copies and modifier changes during a drag. Ownership checks
and ASan/UBSan passed with unmodified upstream **V 0.5.3 a013dbb** at source
revision `a013dbbd0953e2462640fce0508f65da0e9cc27b`.

Dragging selected text passed the native AppKit view test and live Linux arm64
X11 Drag, Save, and Undo checks. Document and integration tests covered Unicode,
line-break selections, backward selections, cancellation, and read-only mode.
Ownership checks and ASan/UBSan passed with unmodified upstream **V 0.5.3
f49c872** at source revision `f49c872fa97f91c80af9aa9cd0a442b061ce7485`.

Keyboard access to the editor context menu passed live AppKit and Linux arm64
X11 checks. The Linux Menu key pasted into the document, and Ctrl+Shift+F10
copied selected text. Integration tests covered menu placement, soft-wrap
boundaries, and sidebar focus. Ownership checks and ASan/UBSan passed with
unmodified upstream **V 0.5.3 7c46e01** at source revision
`7c46e01540dafe5a10b35348e4b31497ffacb533`.

The editor text context menu passed live AppKit Cut and Undo and a Linux arm64
X11 Cut, Paste, and Save round trip. Application tests covered selection
preservation, dismissal, and read-only actions. Ownership checks and ASan/UBSan
passed with unmodified upstream **V 0.5.3 35deda3** at source revision
`35deda3b6838ba4d0a03e24a062b36017bdb2ed8`.

The project context menu passed application tests, live AppKit and Linux arm64
X11 pointer and keyboard checks, and the X11 rename clipboard test. Ownership
checks and ASan/UBSan passed with unmodified upstream **V 0.5.3 bfe80c4** at
source revision `bfe80c4a08c835b3c7cc09a741cc26126705b636`.

Project file and folder moves passed document and application tests on macOS
and Linux arm64, including a live X11 move from the sidebar menu. The macOS
AppKit suite, ownership checks, and ASan/UBSan passed with unmodified upstream
**V 0.5.3 54151f5** at source revision `54151f5004b8463e7a5338fd74db1d400c7a0c57`.

Reveal Active File in Project passed application tests on macOS and Linux
arm64, including live X11 navigation from the Command Palette. The macOS
AppKit suite, ownership checks, and ASan/UBSan passed with unmodified upstream
**V 0.5.3 a503860** at source revision `a5038602851ab76cdceb0c5bdbfe53662ac6c21e`.

Copy Path and Copy Relative Path passed application tests on macOS and Linux
arm64. Live X11 clipboard checks covered paths copied from the palette and
sidebar, including spaces and accented characters. The AppKit suite, ownership
checks, and ASan/UBSan passed with unmodified upstream **V 0.5.3 856676f** at
source revision `856676f2a797a201ecdf9ed5264ed2d941d4a5f1`.

Both file name commands passed live Linux arm64 X11 clipboard checks for
the active tab with sidebar focus, accented names, compound extensions, and
dotfiles. The macOS AppKit suite, ownership checks, and ASan/UBSan passed with
unmodified upstream **V 0.5.3 cea6db6** at source revision
`cea6db617478f4a8d8ba4ff027a28e6c719a2578`.

Copy File Location passed macOS and Linux arm64 application tests. Live X11
verified a project-relative line with sidebar focus and an absolute path with
a backward multiline selection. The macOS AppKit suite, ownership checks,
and ASan/UBSan passed with unmodified upstream **V 0.5.3 4880318** at source
revision `4880318f140624698fa1803fe7e0bcc3163e347b`.

Open Selected File passed live Linux arm64 X11 checks for quoted paths,
line and column positioning, and Go Back. Document and integration tests also
covered relative path precedence, tab reuse with unsaved edits, and missing
files. The macOS AppKit suite, ownership checks, and ASan/UBSan passed with
unmodified upstream **V 0.5.3 02638c1** at source revision
`02638c19efbf1b9664cb534f3788be5f62916b3a`.

Copy Local File Link passed a live Linux arm64 X11 clipboard round trip.
Headless CLI rendering on macOS and Linux arm64 matched the equivalent colon
range. Document and integration tests covered Unicode filenames, backward
CRLF selections, and unrecognized fragments. The macOS AppKit suite,
ownership checks, and ASan/UBSan passed with unmodified upstream **V 0.5.3
35deda3** at source revision `35deda3b6838ba4d0a03e24a062b36017bdb2ed8`.

Local file URLs passed live Linux arm64 X11 checks at the caret and headless
CLI rendering. Document and integration tests covered percent decoding,
localhost, literal colons, and invalid or nonlocal URLs. The macOS AppKit
suite, ownership checks, and ASan/UBSan passed with unmodified upstream
**V 0.5.3 f370d33** at source revision `f370d33d7385f8f17604a4f3161a21458e71cd6f`.

Open File at Caret passed live Linux arm64 X11 checks for quoted paths, caret
positioning, and Go Back. Document and integration tests covered Markdown
links, diagnostic punctuation, and exact filenames with trailing colons.
The macOS AppKit suite, ownership checks, and ASan/UBSan passed with unmodified
upstream **V 0.5.3 f370d33** at source revision `f370d33d7385f8f17604a4f3161a21458e71cd6f`.

Opening file line ranges passed live Linux arm64 X11 clipboard checks and
headless CLI rendering. Document and integration tests covered Unicode and
CRLF selections, the end of the file, and exact filenames that contain colons.
The macOS AppKit suite, ownership checks, and ASan/UBSan passed with unmodified
upstream **V 0.5.3 5403eab** at source revision `5403eab4e2614fe73f9b23cb5eb6f5f6e8a85782`.

Both UUID insertion commands passed live Linux arm64 X11 format and Undo
checks. Document and integration tests covered the v7 timestamp, CRLF,
backward selections, and read-only tabs. The macOS AppKit suite, ownership
checks, and ASan/UBSan passed with unmodified upstream **V 0.5.3 6a32341**
at source revision `6a3234115944f0446e9af6c1001c734bdec0bb54`.

Both Base64 commands passed live Linux arm64 X11 palette and Undo checks.
Document and integration tests covered padded tokens, Unicode, CRLF, and
rejection of malformed input and binary output. The macOS AppKit suite,
ownership checks, and ASan/UBSan passed with unmodified upstream
**V 0.5.3 bf9255b** at source revision `bf9255bd217f9ba7f6ca27bb5cf452b6e7aae91f`.

Save All passed application tests on macOS and Linux arm64, including canceled
Save As, disk conflicts, and live AppKit and X11 shortcuts. Ownership checks
and ASan/UBSan passed with unmodified upstream **V 0.5.3 1662acf** at source
revision `1662acf473ae1eaa9bd3e894cbb8e0d03cffaf7e`.

Close Other Tabs passed application tests on macOS and Linux arm64, including
canceling Save As, reopening files in tab order, and live X11 palette dispatch.
The AppKit suite, ownership checks, and ASan/UBSan passed with unmodified
upstream **V 0.5.3 dcfd8c2** at source revision `dcfd8c2c7745562060e329caecbf760da5232b49`.

The tab context menu passed application tests on macOS and Linux arm64,
including overflow and inactive-tab targeting. Live AppKit and X11 context
menu checks, ownership checks, and ASan/UBSan passed with unmodified upstream
**V 0.5.3 dcfd8c2** at source revision `dcfd8c2c7745562060e329caecbf760da5232b49`.

Close Tabs to the Right passed application tests on macOS and Linux arm64,
including Save As cancellation, reopen order, and live X11 dispatch from an
inactive tab. The AppKit suite, ownership checks, and ASan/UBSan passed with
unmodified upstream **V 0.5.3 f4c8ee3** at source revision
`f4c8ee38beec8d7aa53b43a621522fb5617a80c6`.

Move Tab Left and Move Tab Right passed application tests on macOS and Linux
arm64, including live X11 palette and tab menu actions. The AppKit suite,
ownership checks, and ASan/UBSan passed with unmodified upstream
**V 0.5.3 f4c8ee3** at source revision `f4c8ee38beec8d7aa53b43a621522fb5617a80c6`.

Tab dragging passed the macOS AppKit and Linux arm64 X11 suites. Headless
checks covered the insertion marker, cancellation, overflow, and preservation
of unsaved edits. Ownership checks and ASan/UBSan passed with unmodified upstream
**V 0.5.3 2b1aca9** at source revision `2b1aca99d930358627d73e75bb088d180fb47986`.

Switch Tab passed the macOS AppKit and Linux arm64 X11 suites. Integration
checks covered duplicate filenames, hidden and untitled tabs, cancellation,
and preservation of unsaved edits and tab order. Ownership and ASan/UBSan
checks passed with unmodified upstream **V 0.5.3 d298d1f** at source revision
`d298d1f01774cdf430d53b8d2bda8603b956db6b`.

Switch to Last Active Tab passed live macOS AppKit and Linux arm64 X11
shortcut checks. Integration covered activation order after moving or
closing tabs and preserving unsaved edits and selections. Ownership checks
and ASan/UBSan passed with unmodified upstream **V 0.5.3 fad41e8** at source
revision `fad41e87f4f6928a742afea777df12b099635941`.

Numbered tab selection passed live macOS AppKit and Linux arm64 X11 checks.
Integration covered hidden tabs, reordering, and preserving edits and
selections. Ownership checks and ASan/UBSan passed with unmodified upstream
**V 0.5.3 076d37f** at source revision `076d37f0e3a365a2edf523bf477f37d21844a12c`.

Close All Tabs passed the macOS AppKit and Linux arm64 X11 suites. Integration
checks covered canceling Save As, keeping the window open, and reopening saved
files. Ownership and ASan/UBSan checks passed with unmodified upstream
**V 0.5.3 f5607e9** at source revision `f5607e994982734daef5bd5aa3c24863cc3fc87c`.

Middle-click tab closing passed the macOS AppKit and Linux arm64 X11 suites.
Integration checks covered overflow, canceling a dirty close, and reopening a
closed tab. Ownership and ASan/UBSan checks passed with unmodified upstream
**V 0.5.3 dcb0299** at source revision `dcb029955f29495f183295068bef640c627244a0`.

Close Tabs to the Left passed the macOS AppKit and Linux arm64 X11 suites.
Integration checks covered canceling Save As, keeping focus on a surviving tab,
and reopening saved files. Ownership and ASan/UBSan checks passed with unmodified
upstream **V 0.5.3 a7c50b8** at source revision `a7c50b874c41ec6bb93032c9a63619e35b6051ce`.

Recently Closed Tabs passed the macOS AppKit and Linux arm64 X11 suites.
Integration checks covered choosing an older entry, restoring the selection,
and preserving history when an open fails. Ownership and ASan/UBSan checks
passed with unmodified upstream **V 0.5.3 a7c50b8** at source revision
`a7c50b874c41ec6bb93032c9a63619e35b6051ce`.

Recently Opened Files passed integration checks for recency order, duplicate
filenames, project moves, and preserving unsaved edits in an existing tab.
Live Linux arm64 X11 verified that reopening loads the file's current
contents. The macOS AppKit suite, ownership checks, and ASan/UBSan passed with
unmodified upstream **V 0.5.3 6011244** at source revision
`60112447136275bc14747cfc21191291da503eca`.

The tab overflow button passed the macOS AppKit and Linux arm64 X11 suites.
Integration checks covered opening hidden tabs, navigating with both arrows,
and resizing until every tab fits. Ownership and ASan/UBSan checks passed with
unmodified upstream **V 0.5.3 763264a** at source revision
`763264a8b765b06908148570ca00964c555d0819`.

Dragging across tab overflow passed the macOS AppKit and Linux arm64 X11
suites. Integration checks covered scrolling in both directions, preserving
unsaved edits, and canceling a drop over an arrow. Ownership and ASan/UBSan
checks passed with unmodified upstream **V 0.5.3 763264a** at source revision
`763264a8b765b06908148570ca00964c555d0819`.

Reset Font Size passed the macOS AppKit and Linux arm64 X11 suites.
Integration checks covered restoring the default wrapped layout and preserving
selection and undo history. Ownership and ASan/UBSan checks passed with
unmodified upstream **V 0.5.3 279f2a2** at source revision
`279f2a28309880d87f4c5ee79d2a61b623ed212c`.

Gutter selection passed the macOS AppKit and Linux arm64 X11 suites.
Integration checks covered dragging in both directions, blank lines, an
unterminated final line, and selection across wrapped rows. Ownership and
ASan/UBSan checks passed with unmodified upstream **V 0.5.3 eaebe0a** at source
revision `eaebe0a515fd10be08881635ecee4006bb768ca5`.

Select Line passed the macOS AppKit and Linux arm64 X11 suites. Integration
checks covered wrapped and blank lines, extending forward and backward, and
preserving undo history. Ownership and ASan/UBSan checks passed with
unmodified upstream **V 0.5.3 8c3ca26** at source revision
`8c3ca2693c4ec803e8c5e89494f81c56a9ed32be`.

Line copy and cut passed live Linux arm64 X11 clipboard checks for terminated
and unterminated lines and for undo. The macOS suite, ownership checks, and
ASan/UBSan checks passed with unmodified upstream **V 0.5.3 8c92520** at source
revision `8c92520b618a98f9d74f7020c78bace327242fa6`.

Paste with Matching Indentation passed the live Linux arm64 X11 clipboard and
command palette checks. The document tests covered mixed tab stops, blank lines,
inline insertion, CRLF, and undo. The macOS AppKit suite, ownership checks, and
ASan/UBSan passed with unmodified upstream **V 0.5.3 32a3e33** at source revision
`32a3e339e588a0ad626c4f5ab0c0442d182fb5c1`.

Paste Above Line passed the live Linux arm64 X11 shortcut and clipboard checks.
Document tests covered CRLF, selection preservation, and undo and redo. The
macOS suite, ownership checks, and ASan/UBSan checks passed with unmodified
upstream **V 0.5.3 8c92520** at source revision
`8c92520b618a98f9d74f7020c78bace327242fa6`.

Sort Lines passed the live Linux arm64 X11 Command Palette and undo checks.
Document tests covered CRLF, blank and duplicate lines, selection direction,
and caret placement. The macOS suite, ownership checks, and ASan/UBSan checks
passed with unmodified upstream **V 0.5.3 869afaf** at source revision
`869afafe360233e684a780cf8e688e4db5c2c686`.

Remove Duplicate Lines passed the live Linux arm64 X11 Command Palette and
undo checks. Document tests covered scope, CRLF, blank lines, case-sensitive
matching, and caret placement. The macOS suite, ownership checks, and
ASan/UBSan checks passed with unmodified upstream **V 0.5.3 abaff4d** at
source revision `abaff4d179538febcc006dd014c674ea6e57f951`.

Trim Trailing Whitespace passed the live Linux arm64 X11 Command Palette and
undo checks. Document tests covered CRLF, selection boundaries, and caret
placement. The macOS suite, ownership checks, and ASan/UBSan checks passed
with unmodified upstream **V 0.5.3 abaff4d** at source revision
`abaff4d179538febcc006dd014c674ea6e57f951`.

Remove Blank Lines passed document and application tests for Unicode
whitespace, selection boundaries, and files without a final newline. Live
Linux arm64 X11 verified saved CRLF bytes before and after Undo. The macOS
AppKit suite, ownership checks, and ASan/UBSan passed with unmodified upstream
**V 0.5.3 b142347** at source revision `b142347803b797c8d92120aebb765a741cdf693e`.

Newline Above and Newline Below passed live macOS AppKit shortcut tests and
Linux arm64 X11 shortcut and Command Palette tests. The document tests,
ownership checks, and ASan/UBSan checks passed with unmodified upstream
**V 0.5.3 9d14718** at source revision
`9d14718070bb004fa06679c485ad7ff9c2ca2adb`.

Delete to Beginning of Line and Delete to End of Line passed live Linux
arm64 X11 Command Palette and undo checks. The macOS and Linux integration
suites covered soft wraps, Unicode graphemes, CRLF, and selection restoration.
The macOS AppKit suite, ownership checks, and ASan/UBSan passed with unmodified
upstream **V 0.5.3 501b3e9** at source revision
`501b3e9cba524e9756b240a1df7fe574d1073267`.

Transpose Characters passed the live Linux arm64 X11 Command Palette and
undo checks. The macOS and Linux integration tests covered combining marks,
joined emoji, CRLF, line boundaries, and undo/redo. The macOS AppKit suite,
ownership checks, and ASan/UBSan passed with unmodified upstream
**V 0.5.3 426acbc** at source revision
`426acbccbc57094e11a7f9469f61c87ba26cf8c6`.

Duplicate Selection passed the live Linux arm64 X11 Command Palette and undo
checks. Document tests covered backward Unicode selections, CRLF, unterminated
lines, and read-only buffers. The macOS AppKit suite, ownership checks, and
ASan/UBSan passed with unmodified upstream **V 0.5.3 426acbc** at source revision
`426acbccbc57094e11a7f9469f61c87ba26cf8c6`.

Read-only mode passed live macOS AppKit and Linux arm64 X11 checks. Tests
covered tab isolation, blocked edits, clipboard preservation on Cut, and Undo
after unlocking. Ownership checks and ASan/UBSan passed with unmodified upstream
**V 0.5.3 f39b235** at source revision
`f39b2359ee2ca73986553831a681156b12cf28d6`.

Cut to End of Line passed live Linux arm64 X11 Command Palette, clipboard,
and undo checks, including cutting a single line break and restoring a backward
selection. The integration tests covered recovery from a failed clipboard write.
The macOS AppKit suite, ownership checks, and ASan/UBSan passed
with unmodified upstream **V 0.5.3 7a6ce4a** at source revision
`7a6ce4a886d9128d27c03186012af43812ef3c0a`.

Reverse Lines and Sort Lines by Length passed live Linux arm64 X11 Command
Palette and undo checks. Document tests covered CRLF, Unicode scalar counts,
equal-length lines, and caret placement. The macOS AppKit suite, ownership
checks, and ASan/UBSan passed with unmodified upstream **V 0.5.3 0f0d16a** at
source revision `0f0d16a8c9730bc2fea415a4a1e704725ee0a69d`.

The case-insensitive sort and duplicate removal commands passed live Linux
arm64 X11 Command Palette and undo checks. Document tests covered Unicode
case folding, CRLF, stable tie order, and caret placement. The macOS AppKit
suite, ownership checks, and ASan/UBSan passed with unmodified upstream
**V 0.5.3 b952d2c** at source revision `b952d2ce31638475bd171feacd5b6650b373e8be`.

The line indentation and outdent shortcuts passed live macOS AppKit and Linux
arm64 X11 checks. Document and integration tests covered the caret's line,
backward selections, mixed tabs and spaces, CRLF, and undo. Ownership checks
and ASan/UBSan passed with unmodified upstream **V 0.5.3 32a3e33** at source
revision `32a3e339e588a0ad626c4f5ab0c0442d182fb5c1`.

Indentation-aware Backspace passed live macOS AppKit and Linux arm64 X11 tests.
Document tests covered four-column stops, mixed indentation, exact selection
deletion, CRLF, and undo. Ownership checks and ASan/UBSan passed with unmodified
upstream **V 0.5.3 259c654** at source revision
`259c6545b93dcf777a71a74949ddd5695c37412a`.

Indentation conversion passed live Linux arm64 X11 Command Palette and undo
checks. The macOS and Linux integration suites measured matching tab and space
positions at two font sizes and after a resize. Document tests covered mixed
indentation, CRLF, and selection restoration. The macOS AppKit suite,
ownership checks, and ASan/UBSan passed with unmodified upstream
**V 0.5.3 b952d2c** at source revision `b952d2ce31638475bd171feacd5b6650b373e8be`.

Home and Shift+Home passed live macOS AppKit and Linux arm64 X11 input checks.
The integration suites covered mixed indentation, blank lines, soft wraps,
and document history. The macOS suite, ownership checks, and ASan/UBSan passed
with unmodified upstream **V 0.5.3 dab15f0** at source revision
`dab15f0c07ca55925335431014673d80680c4dd5`.

Paragraph movement and selection passed live macOS AppKit and Linux arm64
X11 shortcut checks. The integration suites covered consecutive blank lines,
Unicode whitespace, document boundaries, soft wraps, and palette dispatch.
The macOS suite, ownership checks, and ASan/UBSan passed with unmodified upstream
**V 0.5.3 dab15f0** at source revision `dab15f0c07ca55925335431014673d80680c4dd5`.

Subword movement and selection passed live macOS AppKit and Linux arm64 X11
shortcut checks. Tests covered Unicode grapheme boundaries, underscore runs,
Command Palette deletion, and undo. The macOS suite, ownership checks, and
ASan/UBSan passed with unmodified upstream **V 0.5.3 3f4b875** at source
revision `3f4b8756954189e7130f0cfe0482d4bdc3752915`.

Select Enclosing Brackets passed live Linux arm64 X11 Command Palette checks.
Document and integration tests covered nested pairs, malformed delimiters,
Unicode text, comments and strings, and backward selections. The macOS AppKit
suite, ownership checks, and ASan/UBSan passed with unmodified upstream
**V 0.5.3 f3c0a55** at source revision `f3c0a55630bccadc32c2660716630aa436de4177`.

Jump to Enclosing Bracket passed live Linux arm64 X11 checks for repeated
outward jumps. Integration covered syntax-aware matching and returning with
Go Back. The macOS AppKit suite, ownership checks, and ASan/UBSan passed with
unmodified upstream **V 0.5.3 076d37f** at source revision
`076d37f0e3a365a2edf523bf477f37d21844a12c`.

Select Inside Delimiters passed live Linux arm64 X11 checks for repeated
selection through the Command Palette. Document and integration tests covered
escaped quotes, multiline Rust raw strings, and backward selections. The macOS
AppKit suite, ownership checks, and ASan/UBSan passed with unmodified upstream
**V 0.5.3 a00ad8d** at source revision `a00ad8d85bae2603dac4efb7081d614bdf7ae6ac`.

Select Around Delimiters passed live Linux arm64 X11 checks for expansion from
quotes through nested brackets. Document and integration tests covered complete
multiline Rust raw literals, escaped quotes, and backward selections. The macOS
AppKit suite, ownership checks, and ASan/UBSan passed with unmodified upstream
**V 0.5.3 ff7a340** at source revision `ff7a340d832400b3b83bd3d4e34042b79f7e5b49`.

Undo Selection and Redo Selection passed live Linux arm64 X11 palette checks.
Document and integration tests covered selection direction after an insertion,
independent text undo, and single-step restoration after a mouse drag. The macOS
AppKit suite, ownership checks, and ASan/UBSan passed with unmodified upstream
**V 0.5.3 814557c** at source revision `814557c5c93beb056809a893294a3cb7b1423727`.

Remove Enclosing Brackets passed the macOS AppKit and live Linux arm64 X11
suites. The tests covered exact pair selections, nested and empty pairs,
Unicode, CRLF, malformed delimiters, and undo. Ownership checks and ASan/UBSan
passed with unmodified upstream **V 0.5.3 45d3a83** at source revision
`45d3a837844652f17c2aba708ce2d3a71d327570`.

Remove Enclosing Delimiters and Undo passed live macOS AppKit and Linux arm64
X11 checks. Document and integration tests covered multiline Rust raw strings,
empty quotes, and bracket-like characters inside quotes. Ownership checks and
ASan/UBSan passed with unmodified upstream **V 0.5.3 a6446a4** at source revision
`a6446a4408d367e70459549e9f69e113b34a7fbe`.

Select Word and Use Selection for Find passed live Linux arm64 X11 checks.
Command+E passed live AppKit input. The integration suites covered combining
marks, caret preservation, existing search options, and multiline selection
feedback. Ownership checks and ASan/UBSan passed with unmodified upstream
**V 0.5.3 653e648** at source revision `653e648dd8fcd7609508b23e633553c8df625cbd`.

Selection occurrence navigation passed live macOS AppKit and Linux arm64 X11
checks. Integration tests covered wraparound, backward multiline selections,
Unicode case folding, whole-word matching, and preservation of the saved Find
query. The editor build, ownership checks, and ASan/UBSan passed with unmodified
upstream **V 0.5.3 3c40bb1** at source revision
`3c40bb10b5a38ef4e5df446c3d54e23280ea953f`.

Uppercase and lowercase conversion passed Linux arm64 integration and live
X11 Command Palette tests. The tests covered Unicode case expansions, CRLF
documents, backward selections, and undo and redo. The macOS AppKit suite,
ownership checks, and ASan/UBSan passed with unmodified upstream
**V 0.5.3 68f8f76** at source revision
`68f8f76644cb88b36a0edb5e31317913df9feb48`.

Toggle Case and Convert to Opposite Case passed live Linux arm64 X11 palette
checks, the macOS AppKit suite, ownership checks, and ASan/UBSan. Tests covered
Unicode expansions, CRLF, backward selections, and Undo. The translated editor
core also passed ownership type checking. Validation used unmodified upstream
**V 0.5.3 4880318** at source revision
`4880318f140624698fa1803fe7e0bcc3163e347b`.

Title and sentence case passed live Linux arm64 X11 palette and Undo checks.
Regression tests covered accents, punctuation, leading digits, tabs, and
backward selections in CRLF documents. The macOS AppKit suite, ownership
checks, and ASan/UBSan passed with upstream **V 0.5.3 95e4da8** at source
revision `95e4da818636ed97a98ad129390aa0426598043f`.

Identifier case conversion passed live Linux arm64 X11 checks for all four
palette commands and Undo. Document and integration tests covered acronym and
digit boundaries, combining marks, CRLF documents, and backward selections.
The macOS AppKit suite, ownership checks, and ASan/UBSan passed with unmodified
upstream **V 0.5.3 7d02ab2** at source revision
`7d02ab2a96a062e34d64a5f0013309f479e7b9d2`.

Block commenting passed the macOS AppKit and live Linux arm64 X11 suites.
The document tests covered multiline comments, nested delimiters, V's
`//*/` idiom, Rust strings, backward selections, and CRLF. Ownership checks
and ASan/UBSan passed with unmodified upstream **V 0.5.3 fbd598e** at source
revision `fbd598e6a08cd5d7d568510f2495b5dd9aeee584`.

Joining line comments passed the macOS AppKit and live Linux arm64 X11 suites.
The tests covered matching documentation comments, inline comments, literal
slashes, CRLF, and undo. Ownership checks and ASan/UBSan passed with unmodified
upstream **V 0.5.3 26d1e45** at source revision
`26d1e4512bceb25be87813a85ca4639da76faaad`.

Join Lines Without Spaces passed the live macOS AppKit and Linux arm64 X11
suites, ownership checks, and ASan/UBSan with unmodified upstream
**V 0.5.3 f5d7cde** at source revision
`f5d7cde6873fb44bd954c45b8a2d59726f5df7c6`. Tests covered both command entry
points, CRLF, existing whitespace, and Undo of backward selections.

Line movement and duplication passed live macOS AppKit, ownership, and
ASan/UBSan checks with **V 0.5.3 c8ea997** at source revision
`c8ea997ed79c25b3be7807d6295aa52be384e2d0`. The same compiler exported
ownership-checked Linux arm64 C. Ubuntu Clang linked the binaries, which
passed the integration suite and live X11 shortcut checks under Xvfb.

Find in Project passed macOS AppKit, ownership, and ASan/UBSan checks with
**V 0.5.3 d962b8a** at source revision
`d962b8a61090e040325f8179d1f896b11db92a6c`. The same compiler exported
ownership-checked Linux arm64 C. Clang linked the binaries on Ubuntu, where
the integration and live X11 search checks passed under Xvfb.

Line navigation and positioned file opens passed macOS AppKit, ownership, and
ASan/UBSan tests with **V 0.5.3 52fdaa9** at source revision
`52fdaa957a73b4c07a894e4a0d6d2053fb6834fc`. The same compiler exported
ownership-checked Linux arm64 C, which Ubuntu Clang linked. The Linux integration
suite and live X11 tests under Xvfb passed.

The caret scrolling commands passed application checks for all three viewport
positions, selection preservation, and a caret on a soft-wrap boundary. Live
Linux arm64 X11 verified the new top row after invoking the palette command.
The macOS AppKit suite, ownership checks, and ASan/UBSan passed with unmodified
upstream **V 0.5.3 e994878** at source revision
`e99487857ae55fd1d5f3c79ed6d273fc9d32d797`.

Bookmarks passed document and application checks for gutter rendering,
navigation wraparound, and anchor tracking through edits and Undo. Live Linux
arm64 X11 verified navigation to marked lines after insertion. The macOS AppKit
suite, ownership checks, and ASan/UBSan passed with unmodified upstream
**V 0.5.3 23855db** at source revision `23855dbe59ad14368156f7bc9419b9ef7ee64b6b`.

View Bookmarks passed application tests for preview and path filtering,
keyboard and mouse selection, and empty results. Live Linux arm64 X11 verified
jumping to a bookmark in another tab by its preview. The macOS AppKit suite,
ownership checks, and ASan/UBSan passed with unmodified upstream
**V 0.5.3 dc22fff** at source revision `dc22fff7dc782a8b6d27d947703585626e320b4f`.

Bookmark label tests covered edits through Undo and Redo, cancellation, Unicode
filtering, and clearing a label while keeping the mark. Live Linux arm64 X11
verified pasting a label and jumping to its bookmark from another tab. The
macOS AppKit suite, ownership checks, and ASan/UBSan passed with unmodified
upstream **V 0.5.3 e849090** at source revision
`e849090e3dd40b4e71e425d7107c7c1b2a2f673f`.

Navigation history passed integration checks for caret anchors through edits,
tab reordering, closed-tab skipping, and starting a new path through history.
Live Linux arm64 X11 verified both palette commands after a line jump. The
macOS AppKit suite, ownership checks, and ASan/UBSan passed with unmodified
upstream **V 0.5.3 d103ebb** at source revision
`d103ebb7618c96422e5d5c75674c92987bb186ff`.

Save Location and the navigation history shortcuts passed live AppKit and
Linux arm64 X11 checks. Integration also verified that Back at the saved
caret keeps the location available and that an open prompt keeps its input.
Ownership checks and ASan/UBSan passed with unmodified upstream **V 0.5.3
fc46a3e** at source revision `fc46a3e30fab6a350704618b89d5287db973fc7c`.

Closed-file navigation passed integration checks for changed file contents,
clamping the caret, following edits after reopening, project moves, and
skipping unavailable files. Live Linux arm64 X11 verified reopening a file
with Back and returning with Forward. The macOS AppKit suite, ownership
checks, and ASan/UBSan passed with unmodified upstream **V 0.5.3 6011244**
at source revision `60112447136275bc14747cfc21191291da503eca`.

Clear Navigation History passed live AppKit and Linux arm64 X11 confirmation
checks. Integration verified cancellation, preservation of tabs, unsaved
edits, selections, and bookmarks, and recording new history after a clear.
Ownership checks and ASan/UBSan passed with unmodified upstream
**V 0.5.3 e14c063** at source revision `e14c063d67689295ea54e687229f42372f910650`.

Go to Symbol in File passed live Linux arm64 X11 checks for the shortcut,
filtering, and returning with Go Back. Document and integration tests covered
V receivers, Rust raw identifiers, comments, strings, and unsaved declarations.
The macOS AppKit suite, ownership checks, and ASan/UBSan passed with unmodified
upstream **V 0.5.3 fb51fa7** at source revision `fb51fa72595d78ddf8f3e033a91c012a0096a952`.

Go to Symbol Under Caret passed live Linux arm64 X11 checks for the declaration
jump and Go Back. Document and integration tests covered V qualifiers, Rust
raw identifiers, duplicate declarations, and ignoring comments and strings.
The macOS AppKit suite, ownership checks, and ASan/UBSan passed with unmodified
upstream **V 0.5.3 02638c1** at source revision `02638c19efbf1b9664cb534f3788be5f62916b3a`.

Go to Next Symbol and Go to Previous Symbol passed live Linux arm64 X11 checks.
Document and integration tests covered file boundaries, returning with Go Back,
and refreshing the shared symbol list after edits, Undo, and file type changes.
The macOS AppKit suite, ownership checks, and ASan/UBSan passed with unmodified
upstream **V 0.5.3 8a48e79** at source revision `8a48e79e3e52196743e87e62c50bf68abbf4d331`.

Go to Previous Change and Go to Next Change passed live Linux arm64 X11 checks.
Document and integration tests covered grouped typing, anchors after disk
reloads, Undo and Redo, history boundaries, and Go Back. The macOS AppKit suite,
ownership checks, and ASan/UBSan passed with unmodified upstream **V 0.5.3
6287709** at source revision `62877099d0f7bb08d02c7ef2c459c45b6082a851`.

Indentation passed the macOS AppKit and ASan/UBSan suites with **V 0.5.3 120b43f**
at source revision `120b43f157da5579202763e6b799a4b7e33d268b`. The same compiler
exported ownership-checked C for Linux arm64. Ubuntu Clang linked the editor
and integration binaries, which passed the live X11 and integration checks.
The Linux C exporter reported a moved-value diagnostic for named owners in the
initial test fixture. The fixture now passes newly created owners directly to
the editor constructor.

The file picker passed live macOS AppKit input and ASan/UBSan integration tests
with **V 0.5.3 1197fc0** at source revision
`1197fc0cea8abdc112339defa984b7006107b298`. The same compiler exported
ownership-checked Linux arm64 C, which Clang linked on Ubuntu. The Linux
integration and live X11 smoke tests passed under Xvfb.

The project sidebar passed macOS AppKit, ownership, and ASan/UBSan checks with
**V 0.5.3 51e032f** at source revision
`51e032f17334e7acb27e5f26c1791bc97886a903`. The same compiler generated
ownership-checked Linux arm64 C. Clang linked it on Ubuntu, where the editor
passed the integration suite, headless PNG rendering, and live X11 project
browsing under Xvfb.

Lexical highlighting passed document and native drawing tests with
**V 0.5.3 6b08848** at source revision
`6b088481bfd14c758579cd22f794e445ab6c52b3`. The macOS tests included a live
AppKit window and ASan/UBSan. The managed macOS compiler exported
ownership-checked Linux arm64 C, which Clang compiled and linked on Ubuntu.
The Linux binaries passed the editor and rendering checks under Xvfb.

The tabbed editor passed the macOS AppKit smoke test, ownership checks, and
ASan/UBSan with **V 0.5.3 557864d** at source revision
`557864dd700d17d6eb71d96e0fd6a743629ec48c`. The same compiler generated
ownership-checked Linux arm64 C, which Clang linked on Ubuntu. The resulting
editor passed the integration suite and live tab switching and closing
under Xvfb.

On 2026-12-07, **V 0.5.3 e9b5828** at source revision
`e9b582814cc01e9ffc07c80657e6fdb9ec2c1bd7` passed the macOS arm64 build, native
window smoke test, ownership controls, PNG rendering, and ASan/UBSan integration
checks. The Linux editor target and the combined demonstration passed
ownership type checking with the same compiler.

Earlier Linux validation on 2026-12-06 used **V 0.5.3 6b23024**, full source revision
`6b2302493e5c193ebaa5a6b1bf17cf04dd4f2447`, after refreshing upstream again.
All nine document tests, application regressions, ownership controls and
headless rendering passed. The full application integration also
passed AddressSanitizer and UndefinedBehaviorSanitizer with `-ownership -gc none`;
leak scanning was disabled for process-wide native library caches. These results
record the tested compiler and are not a version pin.

The Windows placeholder contract also passed ownership checking, and the built
CLI produced a real PNG from a file. The normal and sanitizer scripts passed
with an intentionally nonexistent `TMPDIR`, exercising the build-directory
fallback. Earlier validation on unmodified V `a35accb` passed as well.

On 2026-12-07, the Linux arm64 editor passed live X11 testing on Ubuntu under
Xvfb with **V 0.5.3 9b07bd5** at source revision
`9b07bd5ac09127ce586b16c2a7fdf702108d99b3`. The guest terminated the V compiler
bootstrap, so the managed macOS compiler generated Linux C with `-ownership`
and Clang linked the executables in the guest. Document editing, PNG rendering
with `DISPLAY` unset, keyboard input, save and undo, window resizing and close,
and UTF-8 clipboard transfers including INCR and timeout recovery passed.

## Scope

This target supplies local editing with a project sidebar, document tabs, and
lexical highlighting on macOS and Linux X11/XWayland. Remaining desktop work
includes split panes, a Tree-sitter host, language servers,
terminals, Git UI, extensions, collaboration, native Wayland and Windows hosts,
complex bidirectional selection geometry, system file dialogs on Linux,
and full IME composition display and positioning. Linux clipboard persistence
after process exit depends on a clipboard manager.

The repository's unrelated strict ownership-rejection checks remain unchanged;
a passing application build does not establish that every translated module or
every current compiler ownership diagnostic passes.
