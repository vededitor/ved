# Pixel parity with Zed

The desktop editor aims to draw the same pixels as the latest stable Zed
(1.31.0) with default settings, the One Light theme, and the same project and
window size.

## Capturing both editors

```sh
bash scripts/capture_zed_parity.sh build/macos-reference/Zed.app build/zed-editor
```

The script opens `build/macos-reference/fixture` in both editors at 1000×700
points and writes `build/zed-parity/zed.png` and `zed-v.png` at the display's
backing scale. Each process loads [`metalgrab.m`](../scripts/parity/metalgrab.m)
with `DYLD_INSERT_LIBRARIES` and copies its own Metal drawable, so no
screen-recording permission is needed. The official app is copied and signed ad
hoc without the hardened runtime, which otherwise rejects the injected library.

Zed runs with a separate user data directory. Its settings are the defaults,
except for disabled updates and telemetry, a steady cursor, trusted worktrees,
and no automatic HTML extension. The fixture is copied outside any Git
repository, so Zed's title bar shows no branch.

zed.v's captured drawable matches `zed-editor --render out.png --render-scale 2`
exactly, apart from the caret's blink phase. The comparison therefore measures
layout and drawing, not presentation.

Other files and caret positions use `ZED_PARITY_FIXTURE` and
`ZED_PARITY_FILE`, which accepts `path:line:column`:

```sh
ZED_PARITY_FIXTURE=build/macos-reference/fixture-rust \
ZED_PARITY_FILE=src/main.rs:12:9 ZED_PARITY_OUT=build/zed-parity-rust \
    bash scripts/capture_zed_parity.sh
```

`ZED_PARITY_APPEARANCE=dark` captures both editors in One Dark.

Zed sometimes scrolls while its window is resized at startup or ignores the
requested location when it opens a folder and a file together. Its
scrollbar then hides or the view starts at the first line, so a scenario
can need a second capture.

`ZED_PARITY_KEYS` types keys before the capture, for example
`"down shift+down*2 shift+end"`. Besides characters and arrows, it knows
`enter`, `tab`, `backspace`, `escape` and `space`, and `wait` pauses half a
second, for example after opening a modal: `"cmd+shift+p wait o p e n space
c o n t e x t space m e n u wait enter"` opens the editor's context menu
through the command palette. `ZED_PARITY_MOUSE=x,y` moves the pointer to a
point in window points, `ZED_PARITY_CLICK=1` also clicks there,
`ZED_PARITY_CLICK=right` right-clicks and `ZED_PARITY_MOUSE_THEN=x,y` then
moves the pointer on, for example off a tab whose tooltip would cover the
menu it opened. Both apps follow them. GPUI reads the button from
`buttonNumber`, which a synthesized right click leaves at the left
button's 0, so the grabber sets it. Zed's editor menu opens from the
keyboard as well, at the caret.

The grabber never activates the app, which would send whatever someone
types on the Mac into it, and turns the app's own activation requests
into no-ops; it reports the window as key and the app as active instead.
It also reports the window as unoccluded, since macOS pauses GPUI's
drawing for a covered window, and records the drawables GPUI's
`CAMetalDisplayLink` hands out as well as those from `nextDrawable`.
Without both, a busy machine left captures with Zed's first frame, drawn
before the resize. Zed draws only while its display link runs, which macOS
pauses for a window in the background, so the grabber displays the views
after posting input; without that, Zed's handled input never reached the
capture. Characters carry their US layout key codes, because both apps
read shortcuts by key code: with code 0, `cmd+f` was Select All. Each run
starts from a fresh Zed profile, since Zed restores unsaved buffers from
the last one, and each app gets a private find pasteboard, which Zed reads
to seed its search query.

The Rust fixture's `src/main.rs` has a comment, a `use`, a constant, and a
`main` function with nested blocks, a macro, method calls and generics.

## Measured differences

These measurements in points come from the first capture with Zed 1.31.0:

| Area | Zed 1.31.0 | zed.v |
| --- | --- | --- |
| Title bar | Drawn by Zed: 0–34, `#dcdcdd`, 1pt border, project name, Sign In | Matches. Glyph edges differ slightly |
| Tab bar | 35–66, `#ebebec`, navigation buttons, close button on hover | Matches on macOS. Glyph edges differ slightly |
| Toolbar | 67–111 with breadcrumbs and editor buttons | Matches on macOS |
| First buffer line | 112, 24pt rows | Matches |
| Gutter | Line numbers end near 58, text at 91 | Matches on macOS. Linux keeps a 64-point gutter |
| Vertical scrollbar | 15 points with a track border, always-visible thumb and caret marker | Matches on macOS |
| Horizontal scrollbar | 15-point overlay for lines wider than the view | Matches on macOS |
| Status bar | 669 border, 670–700, icon buttons, `1:1`, language | Matches on macOS. Glyph edges differ slightly |
| Project panel | From 35, root folder row, 26pt rows, indent guides | Matches on macOS. Glyph edges differ slightly |
| Opening a folder and a file | One tab | Matches |
| Markdown | Markdown and Markdown-inline captures, fenced code | Matches for the fixture; Rust and JSON fences are highlighted, other fenced languages are plain |
| Rust | Tree-sitter captures, indent guides, run markers | Matches for the fixture; captures are recognized lexically |
| JSON | Keys, literals, punctuation, escapes; two-column guides; fold chevron | Matches for the fixture |
| JavaScript, TypeScript, JSX, TSX | Tree-sitter captures, injected regex | Matches for the fixtures. Zed also suggests its Emmet extension for JavaScript, JSX, TSX and CSS files in a toast; zed.v has no extensions and shows none |
| Go | Tree-sitter captures, run markers | Matches for the fixture; run markers follow the line-level rules of Zed's runnables (package clause, main, Test, Example, Benchmark and Fuzz functions, testify suites, go:generate), not subtests or table tests |
| YAML, CSS, Diff, Shell | Tree-sitter captures | Match for the fixtures; shell scripts show the run marker |
| C, C++ | Tree-sitter captures | Match for the fixtures |
| JSONC, go.mod, Env, JSDoc | Tree-sitter captures | Match for the fixtures |
| Python | Tree-sitter captures | Matches for the fixture; Zed's status bar also shows the active Python toolchain |
| V | Zed's V extension (not built in) | zed.v highlights V itself and names `.v`, `.vsh` and `.vv` files V with the extension's icon, in the status bar and the language selector, as Zed does with the extension installed |
| Glyph rasterization | GPUI glyph atlas | Matches: glyphs drawn through GPUI-style masks |
| Icon rasterization | GPUI SVG sprites | Matches: icons drawn through GPUI-style masks |

Title-bar labels are 12 points. The project name starts at x 82, after the
macOS window controls; Sign In and its chevron end 11.5 points from the right
edge. Their placement matches Zed to the pixel.

The gutter follows Zed's `Editor::gutter_dimensions`. With default settings,
runnables, breakpoints and bookmarks reserve three widths of the digit 0
before the line numbers, which take at least four digit advances. Folds
reserve four widths after them, and the text starts one font descent later.
For 15-point Lilex, the line numbers end at 57.96 and the text starts at
91.37. Rows are `round(1.618 × size)` points tall, and the baseline centers
the font's ascent and descent and is rounded down to a device pixel, as in
GPUI.

The project panel starts with the root folder's row. Rows are 26 points tall,
and labels are 14 points (Zed's default label size, 0.875 rem) and muted,
except for the selected row. A row's icon starts 8 points into the panel plus
20 points per level, and its label 22 points after that. Indent guides run
below the middle of their folder's icon, from 4 points into the first child
row to 4 points before the end of the last.

On macOS, the tab bar follows Zed's pane. Go Back and Go Forward take the
first 60 points and New, Split and Zoom the last 86, each section bordered
toward the tabs. Each button is 22 points wide around a 14-point icon, 4 points
apart, with 6 points of padding. A tab is its 14-point label plus 44 points:
a 1-point inset or border on each side, 4 points of padding, a 12-point
indicator slot for the unsaved or conflict dot, 4-point gaps and a 14-point
close slot. The close button appears while the pointer is over the tab. The
active tab is bordered on both sides, earlier tabs on the left, and later
tabs on the right; the first tab has no left border. zed.v has no split
panes, so Split only reports that. Zoom hides the project panel.

The toolbar shows the file's path in the project as a breadcrumb, in
14-point Lilex at x 12, with the muted text color. Zed's quick action icons
are 14 points, 23 points apart, the last ending 12 points before the pane's
right edge: Markdown preview (Markdown files only), Search, Inline Assist,
Selections and Editor Settings. Search opens Find. Selections opens Zed's
Selection Controls menu, its top right corner 10 points right of the
button's bottom right, with the icon in the accent color while it is open:
Select All, Select Next Occurrence, Add Cursor Above and Below, Go to
Symbol, Go to Line/Column, Move Line Up and Down and Duplicate Selection
run as their shortcuts do, with Zed's keybindings beside them (arrows as
icons). zed.v has no syntax-tree selection, diagnostics, Git hunks or
agent yet, so Expand and Shrink Selection and Next and Previous Problem
report that, Add to Agent Thread is disabled without a selection, and the
hunk entries are disabled, as Zed's are without hunks. Editor Settings
opens Zed's Editor Controls menu the same way, as it shows without
language servers, each entry after a 14-point accent check column: Line
Numbers toggles the tab's line numbers, as Zed's does for its editor,
and Selection Menu toggles the Selections button, whose place the buttons
to its left then take. Minimap, Edit Predictions, Diagnostics, Inline
Diagnostics, Auto Signature Help, the Git blame and diff entries, Vim and
Helix Mode show Zed's default checks and report that they are not
available yet. Inline Assist reports that it is not available.

On macOS, Find opens Zed's buffer search bar as a second toolbar row, 6
points below the breadcrumbs and 32 points tall, which moves the text down
38 points. Its query input is a rounded box with a 1-point border in the
border color, 480 points wide in a 760-point pane because the column of
buttons to its right keeps its 256-point minimum. The query uses the
buffer font at 14 points, the error color when nothing matches, and
`Search…` as its placeholder. Inside the input are Match Case, Whole Word
and Regex; then come Toggle Replace, Toggle Search Selection and Select All
Matches, a divider in the variant border color, the previous and next
match buttons, the active match's count (`1/6`, or `0/0`) at 12 points, and
Close at the right edge. The buttons are 20-point squares, 4 points apart,
around 16-point icons; Match Case, Whole Word, Regex and Toggle Replace
take the accent color while on, without a background, and the navigation is
disabled without a match. The toolbar's Search button uses the accent
color while the bar is open.

Replace (Cmd+H, or Cmd+Shift+H as in Zed) adds a second row 8 points below:
the replacement input, as wide as the query's, with `Replace with…` as its
placeholder, and Replace Next and Replace All. Like Zed's Deploy, a seeded
query sends the keyboard to the replacement; with the bar open, Replace
toggles the row and moves the keyboard. Tab and Shift+Tab move between the
fields, and clicks on a field or a button work. In the replacement, Enter
replaces the active match and selects the next, and Cmd+Enter replaces
every match. Find in the open bar returns the keyboard to the query and
selects it. Alt+Cmd+C and Alt+Cmd+W toggle Match Case and Whole Word, as in
Zed. Zed's Tab moves on from the last field to the editor with the bar
still open; zed.v closes the bar there, keeping both texts. Select All
Matches (Alt+Enter, or its button) selects every match, the last one
newest, and gives the editor the keyboard; zed.v closes the bar for that
too. Toggle Search Selection (Alt+Cmd+L, or its button, which Zed fills
with `element.background` behind the accent icon while it is on) limits
the search to the selections at that moment, or to the ranges it searched
last when nothing is selected. Those ranges take
`editor.document_highlight.read_background` under the matches. Replace and
Replace All then change only the matches inside, and the ranges grow over
the replacements. Closing the bar turns it off, as Zed's Dismiss does.
As Zed's auto-height query editor does, the query takes a selection over
several lines and grows a row of 18 points at a time, up to 4 rows (then
it scrolls to the caret), from its 32-point minimum to 10 points around
its rows; the buttons stay centered on it and the text moves down. Lines
soft-wrap at the input's width after whitespace, indented like their
line, a selection fills a wrapped row's indent, Up and Down move between
rows, Ctrl+Enter starts a line, and a pasted newline stays. Like Zed's
query editor, it draws an indent guide per 4 columns of a line's
indentation under the selection, and a blank line takes the fewer guides
of the lines around it. Other platforms' Find prompt keeps to one line.

The bar keeps Zed's search history: up to 50 queries it searched for,
where a query that extends the newest replaces it, so typing a word keeps
one entry, and a regex that doesn't parse isn't kept. Up and Down recall
the queries before and after the one reached, keeping the typed query as a
draft that Down past the newest brings back, and an empty query recalls
the one reached. In a query of several lines they step through the
history only from its start or its end, and move between rows otherwise.
The history outlives the bar. The project search tab keeps the project's
histories of the query, the include and the exclude filters, 500 entries
each that always add, as Zed's do: a search joins them when it is
confirmed, with Enter from the query (each time) or as the results first
take the keyboard, and the filters join while their row shows. Up and
Down in the query or a filter recall that field's history and search
again; in the results they move between matches. The histories outlive
the tab.

As in Zed, the bar selects the match at or after the cursor as the query
changes, Enter and Shift+Enter move to the next and previous match with
wrapping, and Escape closes it, keeping the selection and the query for
Find Next. The editor's other shortcuts close it and run as usual. The
active match uses `search.active_match_background`, the others
`search.match_background`, under the selection as Zed paints its
highlights before its selections, and the matches are cleared when the bar
closes. Each match also marks the scrollbar's middle third in the info
color, at least 5 points tall, merged with the next marker when they touch.
Search is case-insensitive until Match Case is on, as in Zed, on every
platform. Other platforms keep zed.v's Find and Replace prompts.

Find and Replace seed the query from the cursor, as Zed's default
`seed_search_query_from_cursor: "always"` does: a one-line selection, or
else the word at the caret, selected in the query (and escaped while Regex
is on); otherwise the last query comes back.

Regex (Alt+Cmd+X, or the `.*` button) searches with a regular expression,
in the bar and in the project search tab. Like Zed's, a match stays within
its line, Match Case and Whole Word still apply, and the query is edited
with Zed's regex grammar: its operators, escapes, brackets and counts take
their syntax colors, the bracket pair around the caret gets the bracket
highlight (an unclosed one alone), and typing `(`, `[` or `{` with the
query selected wraps the selection, keeping it selected, as Zed's
autosurround does; Zed's query editors don't autoclose. A pattern that
doesn't parse gets an error-colored border and, under the query, Zed's
fancy-regex message, such as `Parsing error at position 2: Opening
parenthesis without closing parenthesis`, as a 12-point label 8 points
into the bar; the row adds 23.5 points to the toolbar. zed.v follows
fancy-regex's parser for its own errors (unclosed and unmatched
parentheses, repeating nothing, a trailing backslash, unknown escapes and
group flags, unclosed classes, bad hex and Unicode escapes); the errors
fancy-regex leaves to the regex crate, such as a reversed class range, are
not reported, and such a pattern just finds nothing. Matching uses V's
regex module, which lacks lookaround, back references and named classes,
so patterns using them find nothing. A regex replacement follows Zed's:
`\n`, `\t` and `\\` become a newline, a tab and a backslash, then
fancy-regex expands `$1` and `${1}` (by number, `$0` the whole match),
`$name` and `${name}` (V's named groups are `(?P<name>...)`), and `$$`; a
missing group expands to nothing, and an undelimited reference ends
before its first non-ASCII character, as Zed's
delimit_capture_references arranges. In captures, Zed's asynchronous search and grammar loading skip
some states that fast automated typing passes through.

After the path, the breadcrumbs list the outline items around the cursor,
as Zed's `symbols_containing` finds them, from the outermost inward, where
each must be nested in the one before. Tree-sitter's query range starts a
match only where the pattern's root intersects the bytes before and after
the cursor, and Zed then keeps the items that touch those bytes. Mostly the
root is the item, so an item that ends just before the cursor does not
count and a blank line after an item shows none. Some roots are larger:
the program or block around a `let` or `const` declarator, the class body
around a method, the declaration around a Go spec, and the file around a
Go variable or a CSS import. So the cursor right before `total` in
`let total = 0` shows `let total`. An item's text joins the context and name
captures of the language's `outline.scm` with spaces, keeping the first line
of each, as in `impl fmt::Display for Point<T> › fn fmt`. The text uses the
muted buffer font with the names' syntax colors; names that no other
highlight covers are Zed's `variable`, the editor foreground. Segments are
4 points apart around a 14-point `›` in the placeholder color, and each
segment's width is rounded up to whole points. The breadcrumbs are clipped 8 points
before the quick action bar, whose buttons are 22 points wide. Zed refreshes the symbols only
when the selection changes, and a file it has just opened is not parsed by
then, so they appear once the cursor first moves. zed.v finds the items
without a parse tree, following each language's outline query:

- Rust: structs, enums and their variants, impls, traits, functions and
  signatures, `macro_rules!` definitions, modules, type aliases, associated
  types, constants, statics and named fields.
- Go: type specs, functions, methods with their receivers
  (`func (p *Point) Scale`), constant specs, package-level variables,
  interface methods (`Area( )` when it has parameters) and struct fields;
  a variable or field is only its name.
- Python: classes and functions (`async def`), each to the end of its block.
- Markdown: ATX headings (`## List`), each section running to the next
  heading of the same or a higher level.
- JSON and JSONC: each pair, named by its key.
- YAML: block pairs with plain string keys, followed by a plain string value
  (`run make build`); a value that is only an anchor or tag opens a block.
- CSS: rule sets named by their selectors with the commas between them,
  `@media` statements with their query, and `@import` of a string.

- C: `#define` macros (`#define SQUARE( )`), structs, unions, enums and
  their enumerators, typedefs named by their declarator
  (`typedef (*callback)(int)`), function definitions and declarations with
  their type qualifiers but not storage classes (`int helper( )` for
  `static int helper(int)`), and plain fields, each name its own item, so
  `int a, b;` shows `int a › int b`. Pointer fields and variables are not
  items.
- C++: the same, plus namespaces (`inline namespace v1`), classes,
  `enum class`, storage classes (`static int other`), variables with an
  initializer or a plain name, pointer fields, and methods
  (`const std::string &label()`).
- JavaScript and TypeScript: functions and generators (`function sum( )`),
  classes with their methods (`get area()`) and fields, interfaces, enums,
  type aliases and namespaces, `let` and `const` declarators at the top
  level and in blocks, including each destructured name, object pairs and
  methods, and test calls such as `describe adds`.

Names that no other highlight covers are `variable` in Rust, Go, Python,
JavaScript, TypeScript, C and C++.

The editor's vertical scrollbar is 15 points wide and runs from the toolbar
to the status bar. Its track has a `#eeeeee` left border, and the thumb is
`#383a414c` with a `#dfdfe0` left border. The thumb covers the visible rows
out of the lines plus one page, Zed's default overscroll, and its top is in
proportion to the top row. A 2-point accent marker for the caret's line lies
under the thumb, and the current-line highlight continues under the
scrollbar. Scrolling stops at the last page, so there the thumb stops where
Zed's would on the same rows. Go to Line and opening at a location center
the target like Zed's Center autoscroll, which may scroll past the last page
because Zed's default `one_page` setting bounds the top only by the last
row. Zed itself sometimes fits rather than centers a location given at
startup. Soft-wrapped documents that scroll keep
line-weighted thumb travel, because Zed's wrapped row count is not laid out.

On macOS, Go to Line is Zed's GoToLine modal. Zed's modal layer places it
80 points below the window's top, centered in the window, so it covers part
of the toolbar. It is 384 points wide with an elevation_2 surface: the
panel background, a border_variant border, 8-point corners and two
shadows. A 31-point section holds the line editor, which uses the 14-point
UI font in the editor foreground with a 2-point caret as tall as the 22.65-
point line, and the current position as its placeholder. Below a divider
in the border variant color, a 30.5-point section holds the muted help,
which calls a column a character (`Go to line 10, character 5`). The
preview shows no caret, since the editor has no keyboard, and its autoscroll
counts as a scroll, which shows the scrollbar for a second. While a modal
has the keyboard, the pane is unfocused and hides its tab bar buttons, as
it does for the project panel. Elsewhere the dialog keeps zed.v's placement,
which moves it off the preview caret.

On macOS, the command palette is Zed's Picker in the same modal layer:
610 points wide with its border, or 8 points inside a narrower window,
with Zed's ModalSurface elevation, whose four shadows are given in points
and scaled to device pixels as GPUI draws them. The query uses the 14-point
UI font in a 1.2 line height with a 17-point caret and `Execute a
command...` as its placeholder. Below a divider, sparse inset rows are 32.5
points tall from 4 points below it, the selected one filled with
ghost_element.selected; names show the matched characters in the accent
color, and keybindings end 11 points from the right edge, drawn
like Zed's KeyBinding with command, option, control, shift and return
icons and keys in 14-point squares. The list shows at most 384 points,
with a 6-point thumb when it overflows. The footer, below another divider,
has Run and Change (or Add) Keybinding with their 12-point keybindings.
Commands use Zed's `namespace: action` names: Zed's own names where zed.v
shares the action (`workspace: save as`), otherwise zed.v's words with a
namespace (`pane: close tab`, `project panel: …`, `editor: …`), and an
empty query lists them alphabetically, as Zed does. zed.v's command set
differs from Zed's, so the rows themselves differ.

As with Zed's auto-indent, Enter at the end of a line that ends with an
opening bracket in code, and Newline Below (Cmd+Enter) on such a line,
start the new line a level further in; splitting a line keeps its
indentation. Opening a file at a location records the jump, so Go Back
returns to the file's start, as in Zed.

Folding follows Zed's: Alt+Cmd+[ folds the innermost block around the
caret and Alt+Cmd+] unfolds it, and Ctrl+- and Ctrl+_ go back and
forward. When a block's first line ends with an opening bracket and the
line after it starts with the closing one, the fold covers the bracket's
contents, so that line joins the first after the placeholder, as in
`fn main() {⋯}`. A caret on the first line stays; a caret the fold hides
becomes a selection of the folded text up to the closing bracket, drawn
over the placeholder with the caret after it. The chevron of a folded
line takes the accent color, and the bracket highlight below marks the
pair around that caret.

Fold All and Fold at Level 1 to 9 work as Zed's do, from the command
palette or, on macOS, Cmd+K Cmd+0 to Cmd+9. Fold All folds every block,
nested ones too, so unfolding an outer block leaves its inner blocks
folded. Fold at Level N folds the blocks nested N deep, skipping a block
that holds a selection, and then nothing inside it. A caret that a new fold
hides moves to the end of that fold's first line. Fold Recursive (Cmd+K
Cmd+[) folds every block around each caret, out to the first one that ends
above it, or, for a selection over several lines, the blocks starting on
them. Unfold Recursive (Cmd+K Cmd+]) removes every fold on a selection's
lines, nested ones too.

On macOS, Cmd+Left goes to the line's indentation and then its start, as
Zed's Move to Beginning of Line with `stop_at_indent` does, Cmd+Right to
its end, and Cmd+Up and Down to the buffer's start and end; Shift selects.
Cmd+Backspace deletes to the line's start and Cmd+Delete to its end.

On macOS, zed.v has Zed's multiple selections. The newest selection is
the one scrolling, the breadcrumbs and single-selection commands use; the
others are kept beside it, and overlapping ones merge. Cmd+D is Zed's
Select Next: from carets it selects the word at each, and then adds the
next match after the newest selection, wrapping before the oldest, as a
whole word when it started at a caret and ignoring ASCII case as Zed's
default search settings do. Cmd+Shift+L selects every match and keeps the
newest selection. Alt+Cmd+Up and Down add a caret, or the same columns,
on the row past the topmost or bottommost selection, skipping rows too
short for a selection, and Alt+click adds a caret. Typing, Backspace (with
its indentation stops), Delete, Enter (keeping each line's indentation),
the arrows, Home, End, Page Up and Down with their Shift, Alt and Cmd
forms, and Alt and Cmd with Backspace and Delete act at every selection; typing groups for undo,
and Undo and Redo restore every selection. Copy puts one selection, or a
caret's line, per line on the clipboard, Cut removes the selections, and
Paste puts one clipboard line at each selection when the counts match and
the whole text at each otherwise. Escape keeps the oldest selection, as
Zed's Cancel does. Every selection is drawn with its caret, every caret's
row gets the active line background unless a selection covers part of it,
and the status bar sums them as Zed's does, as in `2:5 (2 selections, 2
lines, 8 characters)`. The vertical scrollbar marks every caret and shows
while one is out of sight. Toggle Comment, Indent and Outdent (and Tab
and Shift+Tab over selections), the case and Base64 conversions, Delete to
Beginning and End of Line, Transpose, Delete Line, Join Lines, and Move
and Duplicate Line Up and Down run at every selection, from the bottom up,
as one undo step that restores every selection. Line commands run once for
selections sharing rows; moved and deleted lines take touching rows
together, while each caret's line is duplicated on its own. Tab at carets
inserts a soft tab at each. Other commands act on the newest selection and
drop the others, where Zed would apply most of them at every selection.

Cmd+D from a caret selects Zed's surrounding word: the run of the
stronger kind of character on either side of the caret, words over
punctuation over whitespace, so a caret after `{}` selects `{}`. Alt+Cmd+Up
and Down keep the first selection's columns as their goal across short
rows, as Zed's stacked selections do.

Tab with an empty selection inserts Zed's soft tab, spaces up to the next
tab stop, in a file indented with spaces, and a tab character in a file
indented with tabs or not yet indented. Zed's `hard_tabs` setting is off
except for Go, so a new file gets spaces there; zed.v infers it from the
file instead.

As in Zed, a single selection on one row that isn't only whitespace marks
the other occurrences of its text in the buffer, ignoring case, in
`editor.document_highlight.read_background` behind the text; the buffer
search turns this off for the matches it selects. The occurrences get
scrollbar markers in the search results' column and color, and Zed's
automatic scrollbar shows while there are any.

On macOS, Ctrl+Tab opens Zed's tab switcher: a Picker 28 rems wide in
the modal layer without a query field, listing the tabs by recent use in
sparse 30.5-point rows inset 5 points on the left and 3 on the right,
each named in the UI font, italic for a preview tab. Ctrl+Tab selects
the previous tab and Ctrl+Shift+Tab the least recent; while Control is
held, Tab and Shift+Tab move through the list. The pane and the project
panel show the selected tab, releasing Control activates it, and Escape
or a click outside returns to the tab that was active. The selected row
has a close button. As in Zed, Cmd+} and Cmd+{ and Alt+Cmd+Right and Left
activate the next and previous tabs, which the palette shows. The host
forwards modifier key releases for this.

On macOS, Find in Project (⌘⇧F) opens Zed's project search tab after the
active tab, titled with the query of its results after a muted magnifying
glass, cut at 24 characters, or Project Search; a second ⌘⇧F returns to it
with the query selected. As Zed's QuerySeed does, the buffer search query
(when ⌘⇧F comes from the bar's query), a one-line selection or the word at
the caret becomes the query, escaped while Regex is on. Its toolbar is Zed's
ProjectSearchBar: Collapse All, the query input from 38 points (the toolbar
padding and the 20-point button), its case, whole word and regex options,
then Toggle Filters and Toggle Replace in the mode column's 256 points, and
after a divider the previous and next arrows and the `1/6` count in the
disabled color, or `0/0` in the text color without a match. The body is a multibuffer of the results, searched as the
query changes. Files come in path order, compared by component, each under
a buffer header: 4 points inside two rows, a rounded box in the subheader
color with the fold chevron, the file name and its directory in the buffer
font at 0.875 of the editor's 16.875-point rem, which is 14.77 points. The
selected match's header adds a divider, the breadcrumbs at the match and an
outlined Open File ⌥↵ button. The header of the file at the top sticks
there with GPUI's `shadow_md` until the next one pushes it up. Excerpts show
two context lines around each match, merge when they touch, and are
separated by a boundary row; Expand Excerpt icons (1.2 times the buffer
font, in the line number color) mark their first and last rows. The
multibuffer gutter reserves four zero widths before the line numbers and
three after, so the text starts where a file's does. Run markers and indent
guides follow the files. Matches use Zed's match background; the selected
one is the active match under the selection, which Zed draws at half
opacity while the query has the keyboard, and other occurrences of its
text get `editor.document_highlight.read_background`, ignoring case, as
Zed's selection highlights do. The status bar shows the selection as
`line:column (n characters)` with its head at the match's end, and no
language. The project panel reveals the selected match's file. Zed fills in
a header's breadcrumbs when the selection changes. In one capture it showed
none for a Markdown file the search had just loaded, probably because the
language was still loading; zed.v always shows them.
Enter gives the results the keyboard, with a caret at the match's end, and
Escape returns it to the query, as Zed's ToggleFocus does. The results are
read-only in zed.v: Up and Down, ⌘G and ⌘⇧G move between matches, and Enter,
Alt+Enter or Open File opens the selected one, where Zed's results editor
would move its cursor and edit the files. Clicking a line selects its
match. The editor's other shortcuts work from the tab. Cmd+Shift+J or the
filter button shows Zed's filter row 40 points below the query: Include and
Exclude inputs splitting the query's width with an 8-point gap, with Zed's
placeholders in the buffer font, then Only Search Open Files and Include
Ignored. Tab and Shift+Tab move between the query and the filters. The
filters take comma-separated globs with globset's defaults, which Zed's
PathMatcher uses (`*` and `**` cross folders, `**/` matches none, and a
folder matches the files in it), and Only Search Open Files keeps to the
open tabs. Before a query the tab shows Zed's landing page, `Search All
Files` with its hint and the five option buttons and their bindings, and a
search without matches shows `No Results`, both centered in the body; the
project panel marks no file then. The landing page's buttons fill its
width: hovering one fills its 22-point row with the hover color, and a
click toggles the filter row, the replace row or the search option, as in
Zed. Clicking a header, away from Open File,
folds its file to the header alone, with a right chevron and no sticky
shadow; Collapse All, or Cmd+Shift+Enter, folds every file and becomes
Expand All while any is folded. As in Zed, folding the selected match's
file selects all of it, which the status bar shows. A regex query that
doesn't parse shows the bar's error row under the query and, as in Zed,
starts no search, so the last results, title and landing page stay; the
landing page's labels can then sit up to a point off Zed's, which rounds
each one to device pixels.

Cmd+Shift+H, the replace button or the landing page's Find and replace
shows Zed's replace row 40 points below the query (after its error, before
the filters): the replacement's input, as wide as the query's, with
`Replace in project…`, then Replace Next, disabled while the search runs,
and Replace All in the mode column. The keyboard moves to the replacement,
and Tab cycles the query, the replacement and the filters, as Zed's
cycle_field does. Editing the replacement doesn't search again. Enter
there replaces the selected match and selects the next; Cmd+Enter replaces
every match. As in Zed, the matches stay on their replacements. A file
with a tab changes in the tab, keeping its selection on its text; the
others change in the search tab, which holds them unsaved. The search tab
counts as unsaved while those files or a file it shows with a tab are, as
Zed's multibuffer does: it shows the dirty dot, Cmd+S on it saves them,
and closing it or quitting asks to save. A new search keeps them, and
opening such a file in a tab moves the change there. A regex replacement
expands each match's groups, as in the buffer search bar.
As in Zed, the search leaves the files Git ignores, open or not, until
the filter row's Include Ignored is on; it takes the accent color then,
and the option holds with the row hidden. zed.v knows a file is ignored
from the project's Git status, so a search before that scan finishes
can still list them. Cmd+Shift+F on an open search tab
returns the keyboard to the query from any field. Linux keeps
zed.v's project search modal.

On macOS, Go to Symbol in File (⌘⇧O) is Zed's outline view: the same
34-rem Picker with `Search buffer symbols...` and the palette's 32.5-point
rows, listing every outline item of the buffer in source order, each a rem
further in per level of nesting, in the buffer font with its syntax colors
on a 1.618 line whose baseline rounds to a device pixel. Matched characters
get the accent color at 30% behind them, and the footer offers Preview
⌥⌘P. An empty query selects the deepest item around the cursor. Once the
query or the selection changes, the editor previews the selected item:
its rows take the highlighted-line background and center in the view,
and Escape returns to the view as it was. Enter moves the cursor to the
item's start. Go to Symbol Under Caret keeps zed.v's own picker. Like the
file finder, the outline is a picker with a preview, so its list may grow
to 95% of the window less 10 rems rather than the palette's 24 rems, and
neither reserves room for its overlay scrollbar. A Markdown outline also
lists the items of its Rust and JSON fences under their heading, as Zed's
outline includes injected languages.

On macOS, Find File is Zed's file finder, the same Picker 34 rems wide (546
points with its border). Beside the `Search project files...` query are
Include Ignored Files and Toggle Multi Select, 23 points apart. Its sparse
rows are 30.5 points tall, inset 5.5 points, each with the file's icon, its
name and, 6 points later, the muted 12-point directory: the worktree's name
and the file's folders ending in a slash, as in `main.rs fixture/src/`.
Recently opened files end with the history icon, and without a query only
they are listed, most recent first. The query's matched characters use
the accent color in the name and the directory. As in Zed 1.31.0, which ranks
the file finder, the command palette, the tab switcher and the outline
with nucleo through its `fuzzy_nucleo` crate, zed.v ranks them with a V
translation of nucleo-matcher 0.3.1 (`nucleomatcher/`, MPL-2.0) and of
`fuzzy_nucleo`'s scoring (`fuzzynucleo/`). Every query word must match,
ignoring case. A string's score is nucleo's, times 0.9 for each matched
character whose case differs from a query with capitals, less a hundredth
per byte, best first and later candidates first at equal scores. A path
uses nucleo's path bonuses and adds a bonus for the words matching its
file name, relative to the name's length, and one for matches near its
end. The file finder ignores case. The language selector and the
bookmark picker keep Zed's older fuzzy matcher, as Zed's language
selector does. After a finished scan, a
query that names no file or folder, ignoring a `:line:column` suffix and
not ending in a separator, adds Zed's last row, a 14-point plus and
`Create File: <query>`, which opens the new path as an unsaved file. As
with Zed's `skip_focus_for_active_in_search`, a query without a position
selects the second row when the first is the open file. zed.v's marks
show a check before the icon and leave out the Create File row, which has
no checkbox in Zed. The footer has Preview ⌥⌘P at the start and
Actions… ⌘⇧A at the end.

On macOS, the editor's context menu is Zed's: the entries of Zed's
`mouse_context_menu.rs` without the debugger's, grouped by separators, with
Zed's keybindings. Add to Agent Thread appears with a selection and Open
Markdown Preview in Markdown files. Reveal in Finder and Open in Terminal
need the buffer's file, and zed.v keeps Copy Permalink to Line and View File
History disabled, having no Git integration. Cut, Copy, Copy and Trim,
Paste and Reveal in Finder work; the others report that they are not
available yet. Copy and Trim removes the first line's indentation from
each line as Zed's does. The menu is GPUI's `ContextMenu`: an elevated
surface with an 8-point radius, at least 200 points wide inside its
border, 4 points of padding, 22.5-point rows with 14-point labels and
keybindings 11 points in from the edges and at least 16 points apart, and
13-point separators. It opens without a selection, a gutter margin right of the
pointer, as Zed measures the offset it pins to the text from the gutter's
edge but lays it out from the text's, or an em right of and a line below
the caret, kept 8 points inside the window, at
most three quarters of the window tall and scrolling beyond that. Its
edges snap to device pixels as GPUI's quads do, halves rounding toward
zero. Up without a selection selects the last enabled entry. An enabled
row under the pointer takes One's `ghost_element.hover` fill, and the
pointer moving over one clears the keyboard's selection, as in Zed. Like Zed,
opening it from the keyboard refreshes the breadcrumbs' outline symbols,
and the tab bar keeps its buttons while it is open. Keybinding keys longer
than one character start 2 points in, and one-character keys center
their rounded-up width.

The tab's menu is Zed's too, from `pane.rs`: Close; Close Others, disabled
with one tab; Close Left and Close Right, disabled at the ends; Close
Clean, disabled when every tab has unsaved changes, and Close All; Make
Tab Read-Only or Make Tab Editable; then, for a file, Copy Path, Copy
Relative Path inside the project, Reveal in Finder, Pin Tab, Reveal In
Project Panel inside the project and Open in Terminal. Close shows no
keybinding, as in Zed, whose entry also closes pinned tabs. Close Clean
closes the tabs without unsaved changes, or all of them when none has
any. zed.v has no pinned tabs or terminal yet, so those entries report
that they are not available. Keep Preview Tab, Move Tab Left and Right
and Reopen Closed Tab, which Zed's menu lacks, stay in the command palette.
The project panel's menu is Zed's, from `project_panel.rs`, for a
writable local project: New File and New Folder; Reveal in Finder, Open in
Default App and Open in Terminal; Open Markdown Preview for Markdown files;
for folders, Find in Folder… with Unfold Directory or Fold Directory for
compact folders; Cut, Copy, Duplicate, Paste, Undo and Redo, enabled when
there is something to paste, undo or redo; Copy Path and Copy Relative
Path; Rename, with Trash and Delete for entries other than the root; Add
Folders to Project… and Remove from Project for the root; and Expand All
and Collapse All for folders, with keybindings on the root. A right click
below the last entry targets the root, as in Zed. Keybindings draw Zed's
Backspace, Delete and arrow key icons. Zed anchors this menu without a
margin: it opens on the pointer's other side when it doesn't fit and that
side does, and is otherwise pushed back into the window. Right-clicking an
entry that isn't marked unmarks every entry, and the root's menu outlines
the root row, as Zed selects it. zed.v has no terminal, permanent
deletion or multiple roots yet, so those entries report that they are
not available, and the root can't be cut, copied, duplicated or renamed.
Move… and Find File in Folder…, which Zed's menu lacks, stay in the
command palette. A root menu opened at the pointer sits half a point below
Zed's for a reason not found yet.

On macOS, sokol puts the pointer one framebuffer pixel above AppKit's
location, and the host adds it back, so menus and tooltips open exactly
where GPUI's do. Tooltip boxes snap to device pixels like GPUI's quads.

Rewrap works as Zed's does, through the translated `editorrewrap` module.
It refills the paragraph at each caret, or the selected lines, to 80
columns. Each line keeps its indentation and its comment prefix, or a
Markdown list or quote marker on the first line, with the later lines
indented under it. It works in comments, and anywhere in Markdown and
Plain Text. The comment prefixes and block comment delimiters come from
each language's `config.toml` in Zed 1.31.0, and the highlights' comment
spans stand in for Zed's `comment` override scope. Its word diff keeps the
caret on its word, and one undo restores the text.

On macOS, Cmd+K starts Zed's two-keystroke bindings, as GPUI holds a
pending keystroke for up to a second. In the editor, a second keystroke
runs Zed's binding for the commands zed.v has: E, T, U and W close the
tabs to the left, to the right, the clean ones and all of them; Z toggles
soft wrap; R reveals the file in Finder; P copies its path; M opens the
language selector; Cmd+L toggles the fold at the caret; Cmd+0 folds
everything and Cmd+1 to Cmd+9 fold at that level; Cmd+[ and Cmd+] fold
and unfold recursively; Cmd+J unfolds everything; Cmd+/ toggles a block
comment; Q and Cmd+Q rewrap; and Cmd+D replaces the newest selection
with the next match, which Cmd+D alone would add beside it. Any other keystroke, or one after
the second, acts on its own, and Cmd+K alone does nothing. Zed's other
Cmd+K bindings (splits and panes, pinning, the theme and encoding
selectors, Save Without Formatting) wait on features zed.v doesn't
have yet.

The macOS status bar follows Zed's default items. On the left are the
threads sidebar, the Agent panel, project search and diagnostics; on the
right the cursor position as `line:column`, which Zed's `CursorPosition`
follows with the selection's line count (when above one, not counting a
last row the selection ends at the start of) and character count, as in
`4:25 (3 lines, 39 characters)`, then the language name, edit
predictions with a muted dot, Terminal and Debug, then Outline,
Collaboration, Git and Project, whose icon uses the accent color while the
panel is open. Icons are 14 points, 9 points below the border, and labels
are 12 points. The edit prediction icon is 16 points on the same center,
and its dot has a two-point ring in the bar color that cuts into the icon,
as GPUI's `IconWithIndicator` draws it. Like Zed, the bar hides the encoding for UTF-8 files and the
line ending button, which Change Line Endings (Ctrl+Shift+L) replaces.
The cursor position and language labels start on whole points, as
Zed's layout rounds them. Messages appear after the left buttons in the
muted color. The cursor
position opens Go to Line, Search opens project search and Project toggles
the panel. The other buttons report that they are not available yet.
Languages use Zed's built-in names, and V files are V, as with Zed's V
extension; other files are Plain Text.

The language opens Zed's language selector, as the palette's `language
selector: toggle` and Zed's Cmd+K M do: a
34-rem picker with `Select a language…` over Zed's 20 languages that
aren't hidden and V, sorted by name ignoring case, each in a 30.5-point row
after its file icon in the muted color (from its first path suffix, as
Zed's FileIcons finds it). The buffer's language reads `(current)` and is
selected while the query is empty, and the list, at most 24 rems tall,
scrolls by points to keep the selection inside its padding. A query
matches names as the command palette's does. Confirming sets the buffer's
language, which its highlighting and the status bar then follow; Git
Commit, which zed.v can't highlight, shows as plain text, and Go Work
highlights as Go Mod.

A Python file adds Zed's active toolchain between the position and the
language, 12 points from the language, as `Python 3.15.2 (Homebrew)`.
Zed asks pet for the interpreters and takes the first after ranking the
project's virtual environments first, then by kind (uv, Poetry, Pipenv,
virtualenvwrapper, venv, virtualenv, pyenv virtualenvs, pixi, Conda,
pyenv, global paths, Homebrew, then the rest) and executable path, and
names it `Python {version} ({name}; {kind})`. zed.v reads the project's
virtual environments from their `pyvenv.cfg` (uv and virtualenv mark
theirs), pyenv's versions, Homebrew's interpreters from their Cellar
paths and the Command Line Tools' Python, without running any of them;
Conda, Poetry, Pipenv and pixi environments aren't detected. Clicking it
reports that toolchain selection isn't available yet.

Markdown follows Zed's Markdown and Markdown-inline highlight queries.
Headings, setext headings and thematic breaks use `title`; list and quote
markers `punctuation.markup`; emphasis `emphasis`; strong text
`emphasis.strong` in Lilex Bold; code spans `text.literal`; links, images
and reference definitions `link_text` in Lilex Italic, with their
destinations, parentheses and autolinks in `link_uri`. As in Zed, the
innermost capture styles each character, emphasis follows CommonMark's
delimiter rules, task list boxes stay plain, and Rust and JSON code fences
are highlighted in their language, with run markers for fenced Rust. zed.v
recognizes these line by line, so emphasis that spans lines stays plain.
Core Text would otherwise shape Lilex's `***` ligature across a change of
face, so, like GPUI's `layout_line`, every other font run is set a hair
larger.

YAML follows Zed's query: keys use the property color, plain scalars the
string, number, boolean or null color by their value, anchors, aliases
and tags the type color with `&` and `*` in `punctuation.special`, and a
doubled quote in a single-quoted scalar is an escape. Block scalars after
`|` or `>` stay strings while their lines are indented.

CSS follows Zed's query: tags, `*`, `&` and pseudo selectors use the tag
color, classes and ids One's `selector` color, properties the property
color, plain values and `@media` queries the constant color, numbers the
number color with units in the type color, colors `string.special`, and
at-rules, `from`, `to` and `!important` the keyword color. As in Zed, a
shorthand such as `14px/1.5` continues as a plain value after its number.

Diffs use `punctuation.special` for `---`, `+++`, `+`, `-` and `..`, One's
`diff.minus` and `diff.plus` for removed and added text, the label color
for hunk locations and extended headers, and the constant color for
commits. Shell scripts follow Zed's Bash query: command names use the
function color and their arguments the string color, options starting
with `-` the constant color, expansions `$`, `${...}` and `$(...)` the
special punctuation, test operators and the shebang the keyword color, and
case patterns `string.regex`. Like Zed, a script shows a run marker on its
first line.

C and C++ follow Zed's queries. Directives use the keyword color, the
argument of `#pragma` and other unknown directives too, while `#define`
bodies are highlighted as C. A name is a type after `struct`, `union`,
`enum` or `class`, where another name follows it in a declaration, in a
cast, in a `typedef`, in template arguments and before `::` when
capitalized; other qualifiers use the `namespace` color. Record fields and
constructor initializers use the property color. ALL_CAPS names are
constants, except that C colors a call such as `SQUARE(x)` as a function,
and C++ colors member access and template brackets as operators. As in
Zed, `sizeof(Name)` leaves `Name` plain. A function pointer typedef's name,
as in `typedef int (*callback)(int)`, is a type. In C++, a qualified
declarator is a function only one scope deep (`Box::area`, not
`outer::Box::area`), a qualified type such as `std::string` stays a type
before a declarator, nothing after `return` is a declaration, and
`enum class Mode : int` leaves `int` and its enumerators plain, because
tree-sitter-cpp accepts no primitive type as an enum's base.

JSX in JavaScript and TSX files uses the tag color for element names,
components such as `UI.Button` and attributes, because Zed's later
`tag.component.jsx` capture replaces `type`. Element text stays plain,
character references such as `&amp;` use `string.special`, and braces hold
ordinary expressions.

JSONC is JSON with comments, for `.jsonc` files and the names Zed gives
JSONC such as `tsconfig.json` and `.eslintrc`. `go.mod` and `go.work`
color their directives as keywords, versions as strings and `=>` as an
operator. Env files highlight as shell assignments. In JSDoc comments,
tags such as `@param` use the keyword color, their `{type}` the type color
and the documented name plain text, as Zed's injected JSDoc grammar does.
For files that Zed's default `edit_predictions.disabled_globs` cover, such
as `.env` files and keys, the status bar shows the crossed-out edit
prediction icon.

Uncaptured text inside Zed's embedded injections, such as an f-string's
`!r` or the `:-` of `${name:-default}`, uses One's `embedded` color, which
equals plain text in One Light and is brighter in One Dark. Folded folder
names in the project panel are padded by two points on each side of their
separator, with GPUI's text widths rounded up to whole points.

Go follows Zed's query. Package names use `namespace`, which matches
plain text in One Light but is brighter in One Dark. Types are found where
Go's grammar expects them: type declarations and their parameters, struct
fields and interface elements, parameter and result lists, `var` and
`const` specs, composite literals, conversions such as `[]int{...}`, and
the first argument of `make` and `new`. Field names and keys of composite
literals use the property color, `const` names the constant color, labels
the attribute color, and `//go:` directives the keyword color.

JavaScript and TypeScript follow Zed's queries, where a later pattern
overrides an earlier one. Calls, function declarations, methods, and names
or keys assigned a function or arrow use the function color; properties,
class fields, keys and destructured names use the property color, which
parameters share; class names, `new` targets, builtin objects called
through such as `Promise.all`, and in TypeScript every type position use
the type color. ALL_CAPS names are constants, and in JavaScript that rule
comes after the call rule, so `MAX()` stays a constant there. TypeScript's
annotation colons, optional `?` and union and intersection operators use
`punctuation.special`, like template substitutions and decorators. Regex
literals use `string.regex` with their flags as keywords, and inside them
the colors of Zed's injected regex grammar.

Python follows Zed's Python highlight query, where a later pattern
overrides an earlier one: CamelCase names are types and ALL_CAPS names
constants; definitions, calls and method calls use the function color,
except calls of CamelCase names and builtin types such as `int` and
`range`, which are types; parameters share the property color; `self` and
`cls` in parameters and attributes, `True` and `False` use the number color;
`None` and `...` are constants; annotations, their subscripts and forward
references are types; keyword arguments and decorators use the function
color, and `classmethod`, `staticmethod` and `property` decorators the
attribute color. f-string braces use `punctuation.special`, and strings,
including triple-quoted ones across lines, use `string` with
`string.escape` outside raw strings. The lexer keeps a stack of bracket
frames across lines for multi-line signatures and calls.

Text runs follow GPUI's `font_runs` and `ShapedLine::paint`: a run ends
wherever the color or the face changes, every other run is set a hair
larger so Core Text forms no ligature across runs, and each glyph takes the
color of the range holding its first character.

Rust follows Zed's highlight query in One Light and One Dark: function
definitions, calls, methods and macros; primitive and uppercase types;
all-caps constants; operators, including `:` and generic angle brackets;
brackets and delimiters in the punctuation color; fields and parameters;
and attributes. Field names in struct, union and variant bodies and in
struct expressions are properties, as are typed closure parameters. All-caps
names are constants except in type positions (after `:`, `->`, `as`, `impl`
or `dyn`, and inside generic arguments), where Zed parses them as
`type_identifier`s, so the `T` in `x: T` is a type while the `MAX` in
`Point { x: MAX }` stays a constant. `macro_rules!` is a keyword and the
name it defines a function. `///` and `//!` doc comments use One's
`comment.doc` color. zed.v recognizes these lexically, tracking the open
brackets and the previous token across rows.

Indent guides follow Zed's `indent_guides_in_range`: one point wide at
every four columns, with blank lines taking the next line's depth. The
active guide is the block around the caret, or the block that the caret's
line opens, as in Zed's `enclosing_indent`. Rust `main` functions, test
functions and `#[cfg(test)]` modules show Zed's run icon in the gutter.

With macOS overlay scrollers, Zed's scrollbar follows its scroll manager:
the first editor shows it until the first scroll, and later it shows for a
second after a scroll, a jump to a location, such as opening a file at a
line, or while the pointer moves over it. It also stays
while the caret is out of view or a search is open. The thumb edges and the
caret marker fall on device pixels.

Lines wider than the view also get Zed's horizontal scrollbar, which shows
and hides with the vertical one. It overlays the bottom 15 points of the
text, from the text's left edge to the vertical scrollbar, so the text and
indent guides run on under its translucent thumb. As in Zed's
`ScrollbarLayout`, the range is the buffer's longest line, the viewport is
the text width less two of GPUI's em widths (the bounding-box width of
`m`), the thumb is at least 25 points long, and it has no border. Revealing
the caret keeps one em advance to its right, as Zed's horizontal autoscroll
does.

Filled rectangles snap each edge to a device pixel with halves toward zero,
as GPUI's `paint_quad` does, so the caret, thumbs and borders land on the
same pixels as Zed's.

The One Dark captures match as closely as One Light: every area has the
same colors, and only glyph edges differ.

JSON follows Zed's highlight query: keys use the property color, `true` and
`false` the boolean color, `null` the constant color, and commas, colons
and brackets the punctuation color. Escape sequences in JSON and Rust
strings use `string.escape`. Indent guides use Zed's default tab size: two
columns for JSON, JavaScript, TypeScript, YAML and Markdown, and four for
other files. Zed resolves the active guide only after the caret has left the
first row, so a file opened at its start has none. Bracket highlights
likewise refresh only when the selection changes: a file opened at its
start shows none until the caret moves, while opening at a line and
column shows them at once. On macOS the highlight follows Zed's
`refresh_matching_bracket_highlights`: with an empty newest selection, the
innermost pair from the language's brackets query whose opening starts at
or before the caret and whose closing ends at or after it, so a caret
anywhere inside a call, block or string marks its brackets or quotes, in
`editor.document_highlight.bracket_background`. zed.v pairs parentheses,
square brackets and braces that are code, the quotes of a string on the
caret's line (double quotes everywhere, single quotes and backticks where
the language's query has them), and type arguments' angle brackets on one
line in Rust and TypeScript. Plain Text has no brackets query and no
highlight. Linux keeps highlighting the bracket beside the caret and its
match.

A line whose next non-blank line is indented further shows a
chevron in the fold area on the caret's line, and on every such line while
the pointer is over the gutter. Clicking it folds the indented block; a
folded line keeps a right chevron and ends in Zed's `⋯` placeholder, in
the buffer font and `text.placeholder` color, which unfolds it when
clicked.

Like Zed, a file given on the command line takes the keyboard focus, even
when a folder opens with it, so the caret shows from the start.

Selections follow GPUI's `HighlightedRange`: one shape for the selected
rows, filled with the player's selection color, with quadratic corners of
0.15 line heights. A row that continues past its end extends twice that
far, and a first row that starts right of the second row's end is a
separate shape.

Zed's default `show_whitespaces` setting is `selection`: spaces and tabs
inside a selection show `•` and `→` at half the buffer font size in One's
`editor.invisible` color, centered on their character and laid out in the
row like GPUI's shaped lines. Text over a selection or search match keeps
Zed's default `minimum_contrast_for_highlights` of 45. As in the editor
element's `split_runs_by_bg_segments`, the backgrounds blend over the
editor background in order, and the color of the text over them is
adjusted with `ensure_minimum_contrast`, which searches its HSL lightness
for an APCA contrast of 45. One Light's constant `#c18401`, for example,
becomes `#a87914` over the selection.

Zed's active rows run from a selection's first row to its last, inclusive.
They use the active line number color and show fold chevrons, and a
non-empty selection hides the current line highlight. While the editor is
not focused, such as when the project panel or a prompt has the keyboard,
the selection is drawn at half opacity.

Editing indents by the same per-language tab size as the guides. A file
with no indentation yet still starts with tabs in zed.v, where Zed's
default is spaces.

Icon buttons follow Zed's `ButtonLike` at its default size: a hovered,
enabled button fills a 22-point square with 2-point corners in
`ghost_element.hover`. This came from Zed's source, before the
capture harness could move the pointer.

In the project panel, Zed marks the revealed or opened file: it keeps the
selected background and the full label color. Clicking a folder clears the
mark, and moving the selection with the keyboard keeps it. While the panel
has focus, its selected entry has a one-point border, two points on the
right, in `panel.focused_border`, which One leaves to Zed's default blue.
The row under the pointer has the hover background, also after a click.
Zed shows the tab bar's New, Split and Zoom buttons only while the pane has
focus, so focusing the project panel hides them.

Button tooltips use the titles from Zed's source, such as Go Back, Split
Pane, Buffer Search and Project Panel, after GPUI's 500 ms delay. They are
drawn like Zed's `tooltip_container` on an elevated surface, with the title
in the 14-point UI font on a 22.65-point line. GPUI anchors a tooltip at the
pointer plus a point, flips it to the left or above when it would leave the
window, and the container pads the box by 8 and 10 points, so a status bar
tooltip opens above the pointer. An action's key binding follows the title
16 points later in the muted color, with the bindings captures show: Buffer
Search ⌘F, Inline Assist ⌃↵, Go Back ⌃-, Go Forward ⌃⇧-, Zoom ⇧⎋, Open
Threads Sidebar ⌥⌘J, Agent Panel ⌘?, Project Search ⌘⇧F, Project
Diagnostics ⌘⇧M, Terminal Panel ⌃\`, Debug Panel ⌘⇧D, Outline Panel ⌘⇧B,
Collab Panel ⌘⇧C and Git Panel ⌃⇧G. While the project panel is open, its
button's tooltip is Close Right Dock ⌘R. Edit Predictions adds a muted
12-point `Configure a Provider` line. New, Split Pane, Selection Controls
and Editor Controls have no binding. A tab's tooltip and a project entry's
are the file's path, in the same tooltip, wrapped at Zed's 18-rem
`max_w_72` with each line 22.65 points further down, rounded down to a
device pixel.

The elevated and modal surfaces' shadows are given in points and scaled to
device pixels, as Core Graphics takes them, with their blur 1.5 times as
wide, which matches GPUI's within a few levels.

Text follows GPUI's glyph pipeline on macOS. Each glyph's device origin is
rounded to a quarter pixel horizontally and a whole pixel vertically, with
halves toward zero, as `Window::paint_glyph` does. The glyph is rasterized
by Core Graphics into an alpha mask with antialiasing, subpixel positioning
and no subpixel quantization. When font smoothing is allowed, the mask is
filled with a gray from the text color's luminance, which sets how much
Core Graphics thickens the strokes. The text color is then blended through
the mask.

Icons follow `Window::paint_svg`. The icon's bounds are snapped to device
pixels, the SVG is rendered at twice that size into an alpha mask, and the
mask is drawn at half size with its origin rounded to a device pixel, so
each pixel averages a 2x2 block as GPUI's sampler does.

Zed's editor gutter scales with the buffer font: its rem is the buffer font
size times 1.125, so 16.875 points at the default 15. The run icon is
`IconSize::XSmall`, 0.75 rem, in a square button with 2 points of padding
whose layout size is rounded to whole points and centered on the row. The
fold chevron is a `Disclosure` with `IconSize::Small`, 0.875 rem, centered
in the fold area. Both follow Cmd+Plus and Cmd+Minus.

With this, the README, Rust and JSON captures in One Light and One Dark
differ from Zed's only in the blinking caret and a few dozen
antialiased glyph-edge pixels.
