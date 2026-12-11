# Concrete desktop host

`editorplatform` supplies raster rendering and native services for the desktop
editor on macOS, Linux and Windows. The V controller consumes the same owned events and
manages the same document on both hosts.

## V UI-hosted raster

The desktop editor runs in a V UI window ([V UI window host](../docs/editor_app.md#v-ui-window-host)).
`hosted(width, height, services)` creates an offscreen raster with no OS window
of its own. V UI owns the window, input, clipboard and title:

- `push_event` queues owned events from the host; `poll` returns them in order.
- `set_title`, `set_clipboard` and `request_clipboard` use the host's
  `HostServices`. A clipboard read is synchronous but still arrives as a
  clipboard event, with the same 16 MiB and NUL checks as the native hosts.
- `set_scale` rasterizes at the window's backing scale. Layout stays in points.
- `present` marks a frame ready. `copy_rgba` copies premultiplied RGBA rows,
  converting Cairo's native-endian ARGB on Linux.
- On macOS, `attach_native_window` lends V UI's `NSWindow` to the Open and Save
  panels, confirmation sheets, appearance and title-bar color. The raster never
  closes that window.
- `ensure_window_system` checks for an X11 display before V UI opens a window.

`headless` rasters accept `set_scale` too, for `zed-editor --render-scale`.
The windowed AppKit and X11 hosts below remain for the platform probe and its
live clipboard check. The editor no longer opens them.

## macOS

AppKit owns the window, event queue, keyboard input, mouse events, and system
pasteboard. Core Text supplies drawing metrics, caret placement, and hit testing.
The host converts between native UTF-16 indices and the editor's UTF-8 offsets.
Quartz draws the same frame at the window's backing scale or into an offscreen
PNG. AppKit supplies committed text through the input context. Display and
positioning of marked IME text are limited.

Foreground overrides use Core Text attributes on the shaped line. The host
converts each UTF-8 span to a UTF-16 range before applying its color.
[Core Text attribute documentation](https://developer.apple.com/documentation/coretext/string-attribute-name-constants)

## Linux native dependencies

The Linux host loads these runtime libraries through `dlopen`:

- `libX11.so.6` for windows, events, XIM and the clipboard.
- `libcairo.so.2` for drawing surfaces and PNG output.
- `libpangocairo-1.0.so.0` and `libpango-1.0.so.0` for shaping, fonts and geometry.
- `libgobject-2.0.so.0` for releasing Pango objects.

A desktop run requires an X11 display or XWayland and installed fonts. Missing
libraries, symbols, displays and platform implementations return explicit errors.
They do not supply fake measurements or successful placeholder operations.
The API also compiles with typed error-returning placeholders on other targets;
those targets have no installed native backend yet.

No development headers are required. `x11_abi.h` contains the public event ABI
and comments copied from libX11's `include/X11/Xlib.h` (blob
`29ea571505963342c882dc428fd2b2ea1c29a737`). It retains The Open Group's permission
notice. No private `Display` layout is accessed: exported Xlib accessors supply
the screen, connection, root and visual.

`pango_abi.h` preserves the public `PangoLogAttr` declaration and comments from
Pango's `pango/pango-break.h` (blob
`797fefd1e22795528adfdc20d286b4d6b32a3db1`). Its LGPL notice and `PANGO_COPYING`
remain alongside it. Grapheme boundaries use its named `is_cursor_position`
field, not a guessed bit mask.

## Windows

Win32 owns the native window, clipboard and input; DirectWrite shapes and
measures text and Direct2D draws into a DIB that V UI presents. The editor runs
in a V UI-hosted window like it does on Linux. `native_windows.cpp` implements
the same `zp_*` ABI as the other hosts and is compiled as C++ because the
Windows SDK's DirectWrite headers are not C-compatible; `native_windows.h`
keeps the C interface V includes. Build with
`scripts/update_v_windows.ps1` and `scripts/build_editor_windows.ps1`.

## Ownership

Build with the latest unmodified V and `-ownership`. `Window implements Owned,
Drop` gives a scalar native pointer a unique owner. A by-value transfer moves
that owner; there is no shallow-clone API. Drawing, layout, event polling and
clipboard operations require an exclusive mutable borrow. This also serializes
the single cached Pango layout. Create, use and release native windows on the
same UI thread; this host does not initialize Xlib for cross-thread access.
`is_headless()` identifies image surfaces, whose title and clipboard operations
correctly return errors because they have no OS window.

The V event wrapper copies text before releasing the native event. Retained
clipboard text, incremental transfer buffers and IME commits are owned native
allocations. The native window owns those buffers, XIM context/connection,
Cairo surface/context and Pango layout/font. Final release frees all per-window
resources; explicit release is idempotent. Partial native initialization follows
the same cleanup path.

Each dynamic-library reference is balanced with `dlclose`. `RTLD_NODELETE` keeps
library code mapped for process-wide GObject type registrations: a registered
class must not point into an unloaded library. This process-wide code lifetime
is distinct from the per-window allocations and native objects.

## Drawing and input

Pointer-down events carry AppKit's native click count. On X11, left clicks
within 400 ms and five pixels are counted together up to triple-click.

Text events distinguish direct single-character keystrokes from committed text
without a matching key. The editor uses this information for bracket pairing.

Text drawing uses a top-left origin and Pango's actual font metrics and shaping.
`caret_x`, `hit_test` and `cluster_boundary` accept and return UTF-8 byte offsets.
Pango's hit-test trailing count is converted from Unicode characters to bytes.
Logical cursor attributes keep combining sequences and ZWJ emoji intact during
grapheme movement. The controller remains responsible for document versions,
selection state, viewport scrolling and command semantics.

Foreground overrides use Pango attributes with UTF-8 byte ranges. The layout
is cleared of overrides after drawing so other editor text uses its own color.
[Pango attribute documentation](https://docs.gtk.org/Pango/struct.Attribute.html)

The window delivers key events and owned UTF-8 commits, mouse events, scroll,
focus, expose, resize and WM close requests. XIM uses native filtering and
preedit/status handling supplied by the input method. Unavailable XIM falls back
to Xlib key lookup; this does not claim every input-method UI is implemented.

Clipboard transfers use the real X11 `CLIPBOARD` selection and UTF8_STRING.
Reads can fall back to legacy STRING with Latin-1 to UTF-8 conversion. Large
UTF-8 transfers use ICCCM INCR in both directions. Text is limited to 16 MiB,
reads have a five-second deadline, and abandoned outgoing transfers expire.
At most eight outgoing transfers are retained. A closed requestor's BadWindow
is treated as transfer cancellation. Images, PRIMARY selection, clipboard-manager
persistence after process exit and non-text metadata are outside this text host.
Unsupported, invalid, oversized or timed-out clipboard transfers and invalid
IME commits produce an owned `input_error` event. The controller can report the
message and keep the document open; connection failures still fail `poll`.
Cancelling an input transfer releases its partial buffers before another request.
The `clipboard_reply` flag marks successful clipboard results and clipboard
failures, so an unrelated IME error cannot cancel an outstanding paste request.

The existing upstream-style X11 client contracts remain documented in
`docs/x11_client_adapters.md`, based on Zed commit
`1ee5d079e0c70319134f3579db345be210b808bb`. This host's integration preserves the
relevant ownership/event/cache boundaries while supplying a smaller application
backend. It is not a second claim of a complete Rust source translation.

## Validation

After `bash scripts/update_v.sh`:

```sh
V_COMPILER="$PWD/build/toolchain/v/v" bash scripts/test_editor_platform.sh
```

The probe creates a real Cairo image surface and uses the same Pango layout and
drawing functions as the windowed path. It checks non-background pixels, PNG
output, Unicode metrics, byte hit testing, combining/ZWJ grapheme boundaries,
clipping, resize and release. Its headless mode explicitly rejects OS clipboard
operations, since an image surface is not an X11 selection owner.

For live X11 coverage:

```sh
xvfb-run -a bash scripts/test_editor_platform.sh --x11
```

That additionally creates two native windows and transfers both a small Unicode
clipboard payload and a large incremental payload between them. Window-manager
interaction and real human IME input still require desktop validation. A passing
headless raster test alone must not be reported as a tested desktop session.
