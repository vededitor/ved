# Runnable basic text editor

`cmd/editor` is a macOS and Linux desktop application over the translated
`textbuffer` engine. The repository's root `main.v` is the combined module
demonstration. Both targets use the latest unmodified production build of V
with `-ownership` enabled.

## Build and run

On macOS, install the Apple Command Line Tools. On Linux, install X11 or
XWayland, Cairo, Pango, and fonts.

```sh
bash scripts/build_editor.sh
./build/zed-editor path/to/file.txt
```

Omit the path to start an untitled document. A path which does not exist starts a
new document at that location. The editor accepts one document per process.
On Debian or Ubuntu, runtime packages include `libx11-6`, `libcairo2`,
`libpango-1.0-0`, `libpangocairo-1.0-0`, and `fonts-dejavu-core`.

`build_editor.sh` refreshes the managed V checkout with `scripts/update_v.sh`
unless `V_COMPILER` explicitly names an already refreshed compiler:

```sh
V_COMPILER="$PWD/build/toolchain/v/v" bash scripts/build_editor.sh
```

No compiler patches, historical pins, or disabled ownership checks are used.
Build scripts retain a usable `TMPDIR`; a missing or inaccessible temporary
directory falls back to `build/tmp` inside the repository.
The independent [combined demonstration build](native_demo_build.md) runs the
complete root executable with separate V and C compilation stages.

## Basic editing

The shortcuts below use Ctrl on Linux and Command on macOS.

| Action | Input |
| --- | --- |
| Open / new document | Ctrl+O / Ctrl+N |
| Save / Save As | Ctrl+S / Ctrl+Shift+S |
| Undo / redo | Ctrl+Z / Ctrl+Shift+Z or Ctrl+Y |
| Select all / copy / cut / paste | Ctrl+A / Ctrl+C / Ctrl+X / Ctrl+V |
| Find / next / previous | Ctrl+F / Ctrl+G / Ctrl+Shift+G; F3 / Shift+F3 also navigate |
| Replace | Ctrl+H; enter the query, then the replacement |
| Replace next / all | Enter / Ctrl+Enter in the replacement field |
| Move or extend a selection | Arrows, Home/End, Page Up/Down; hold Shift to extend |
| Start / end of document | Ctrl+Home / Ctrl+End |
| Mouse selection | Click, drag, or Shift+click |
| Scroll / font size | Wheel or horizontal wheel / Ctrl+plus or Ctrl+minus |
| Quit | Ctrl+Q, Ctrl+W, or the window close button |

File and search prompts are keyboard-operated single-line fields. Enter submits
and Escape cancels. Ctrl+A selects the field; clipboard shortcuts work there.
Opening another document, creating a new one, or closing a dirty document asks
for **S**ave, **D**iscard, or **C**ancel. Save As asks before replacing a different
existing file. A failed save remains visible as an error and does not mark the
document clean.

The document supports insertion, selection replacement, newline, tab,
backspace/delete, grouped undo/redo, literal case-sensitive search, replace-next,
and replace-all. Cursor and deletion commands use native grapheme boundaries
for combining sequences and ZWJ emoji. Byte offsets refer to the UTF-8 buffer.
Vertical movement and mouse hit testing use the same shaped text geometry as
drawing.

The renderer paints text, selection and search highlights, a caret, line numbers,
file/dirty state, and a status bar. The viewport scrolls vertically and
horizontally and follows the caret after editing or navigation. macOS uses
Quartz and Core Text. Linux uses Cairo and Pango. Both use native font fallback.

Clipboard operations use the platform clipboard. Failed, unsupported or timed-out
transfers are recoverable input events. Only one paste request can be pending;
editing, navigation or changing document/prompt cancels its destination. The
response is drained before another request can start, so delayed text cannot
silently arrive in a different document or field.

## File behavior

Opening validates UTF-8 and rejects NUL-containing binary input. Existing UTF-8
BOM and CRLF line endings are preserved. Opening a symbolic link records its
resolved target; Save As rejects replacing a symbolic link.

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
| Application | `Editor implements Owned` receives document and window by value |
| File descriptor | `SaveDescriptor implements Owned, Drop`, with explicit close and idempotent cleanup |
| Drawing / event handling / edits | Exclusive `mut` borrows; no native callback retains an `Editor` borrow |
| Text crossing the native event boundary | Owned copy made before releasing native event storage |
| Snapshots / clipboard / prompt strings | Owned strings; borrowed `&string` arguments are temporary call views |

The [platform notes](../editorplatform/README.md) describe native resource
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
Unicode grapheme deletion, overwrite and dirty-close decisions, recoverable
input errors, mouse selection and actual raster output. The platform probe also
checks text geometry, hit testing, clipping, resize and native-resource release.
`build/editor-integration.png` records the rendered application.

The suite first verifies a positive ownership control and two strict compile-only
rejections through the real `new_editor` constructor. Using either the document
or window after moving it into the editor must fail at the marked source line
with the intended moved-value diagnostic. No rejection fixture is executed.

From a logged-in macOS desktop session, pass `--macos` to
`scripts/test_editor_app.sh` to exercise window creation, native key delivery,
saving, undo, and the dirty-close prompt.

For Linux OS-window and clipboard coverage, install `xvfb`, `xdotool`, and
`xclip`, then run:

```sh
xvfb-run -a bash scripts/test_editor_app.sh --x11
```

The live probe opens two native windows and checks small and incremental Unicode
clipboard transfers, a transfer timeout, and successful clipboard recovery. The
application smoke test drives a real window through keyboard editing, external
clipboard paste, copy, save, undo, resize and close.
`.github/workflows/editor.yml` runs this path on Linux using freshly built V.

Use `--render` to generate a PNG headlessly.

```sh
./build/zed-editor --render build/editor.png path/to/file.txt
```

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

This target supplies single-document local editing on macOS and Linux
X11/XWayland. Project trees, tabs, split panes, syntax highlighting, language
servers, terminals, Git UI, extensions, and collaboration are outside this
target. Remaining desktop work includes native Wayland and Windows hosts,
complex bidirectional selection geometry, soft wrapping, OS-native file dialogs,
and full IME composition display and positioning. Linux clipboard persistence
after process exit depends on a clipboard manager.

The repository's unrelated strict ownership-rejection checks remain unchanged;
a passing application build does not establish that every translated module or
every current compiler ownership diagnostic passes.
