# X11 window translation

This module translates rank 175, `crates/gpui_linux/src/linux/x11/window.rs`,
from Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`, blob
`fc280b8057d8fff05d43f72daa82f0d549096f89`. The production scope is the entire
2,098-line source. Its 105 functions and 68 real comment tokens are mapped in
`x11window_translation.json`; `source_comments.v` preserves the original
comments, including inline comments and the X11 specification references.
The atom macro inventory, local callback bodies and constructor closures are
also executable local V code.

## Local behavior

Construction preserves visual discovery, transparent-visual fallback, colormap
creation, device-pixel rounding, the 800-by-600 zero-size fallback, the X11
position workaround, window kinds and transient/modal relationships. Anchored
popups return the typed `PopupNotSupportedError` before issuing native requests,
so a caller can choose its in-window fallback. The local constructor writes the
PID, title, class, protocol, window-type, synchronization, gesture and input
properties in source order, creates the renderer, applies GPU size hints and
converts the RGBA icon to the source's ARGB property representation. A failure
after creating the X window invokes the source cleanup path; a failure in that
cleanup can replace the original error, as in Rust.

Window-manager property handling decodes native-endian atom data, preserves the
focus/urgency distinction, tracks horizontal and vertical maximization, handles
hidden windows and invokes the source move/resize callbacks. Edge constraints
preserve all eight tiled/resizable flags. Urgency updates retain every existing
WM hint; clearing an already clear urgency flag performs no write or flush.

Geometry separates logical content size from the renderer's physical extent.
The source's resize, geometry-query and synchronization-counter ordering remains
local. Inner bounds apply the stored insets unless the window is maximized.
Decorations preserve compositor fallback, native write errors, cached inset
behavior and fullscreen inset suppression. Move, resize, minimize, maximize,
fullscreen and show operations construct the complete typed X11 messages locally.

Input handling preserves the child-window blocking rule, callback propagation,
modifier filtering and key-character fallback. IME commit, preedit, unmark,
marked-text deletion and candidate-area updates execute locally through the
borrowed native input handler. State and callback locks are released before
calling native handlers. The callback is taken, invoked and restored; restoration
replaces any reentrant replacement, matching the source's `take`/restore logic.
Close callbacks are consumed once. Active/hovered callbacks do not themselves
change the corresponding state flags; visibility changes do and suppress
identical notifications, as in Rust.

Rendering retains GPU-loss recovery, retry logging, forced refresh after
recovery, redraw requests, transparency updates, atlas sharing and GPU-spec
queries. Accessibility activation, action and deactivation handlers own their
callbacks. Tree updates, focus notifications and outer/inner window bounds are
passed to the native adapter with source ordering. Platform methods that are
empty or unsupported in the source remain so, while consuming any supplied
owned callback values.

## Ownership and native lifetime

`Resource` uniquely owns a native token and releases it through an idempotent
`Drop`. Connections, executor/client handles, GPU contexts, display objects,
renderers and accessibility adapters use genuine `sync.arc.Arc`; weak client
captures use `sync.arc.Weak`. Arc and Weak type arguments are module-qualified.
A host must create one `Resource` per independently owned native token and use
Arc clones for shared ownership of that token.

`X11Window` is the unique native-window owner. Its `Drop` removes the child from
its parent's set, releases the renderer before destroying the X window, removes
the window from the client and schedules the source's detached close callback.
`WindowPtr.clone` clones its real state, callback and connection Arcs. A queued
`CloseJob` retains that pointer until execution or cancellation; the scheduler
consumes the job or drops it when canceled. The local `run_close_job` consumes
the complete job and never partially moves its owning pointer field.

`WindowState` owns its parent pointer, weak client, executor, display, renderer,
input handler and accessibility adapter. Its ordinary payload resides inside an
Arc-owned `StateCell`; there are no owning V `shared` fields. Private mutexes are
initialized only after their cells reach their final Arc allocation. Lifetime
parameterized guards borrow their cells, and explicit guard-drop boundaries
release locks before callbacks or native operations that may reenter. Callback
slots use the same pattern. `WindowView` and raw window/display handle accessors
carry explicit apostrophe lifetimes, so they expose borrows of the real owner.

The renderer retains its X connection and GPU inputs while it owns the native
renderer, and releases the native renderer before those dependencies. Native X
window, colormap, atom and counter identifiers are protocol integers, separate
from the actual owning connection and renderer handles. The port preserves the
source's protocol destruction behavior rather than inventing extra X requests.

`DisplayOwner` provides an explicit `Drop` boundary for the real display Arc.
On the recorded compiler, relying only on inferred nested Arc cleanup omitted
its destructor specialization in the focused executable. The wrapper directly
releases that Arc; the display payload directly releases its native token. This
is a real ownership operation, with exact-count tests covering both stored and
returned display references, and requires no compiler changes.

Optional imported owners and taken callbacks use zero-or-one owning arrays;
popping moves the owner out and leaves no stale field owner. Owning arrays are
traversed through indexed borrows when reading. Explicit cleanup covers
heap-promoted temporaries and fallible callback/native results. The fixtures
also use whole-owner moves for pending requests and queued tasks.

## Imported adapter contract

`Host` is a typed table for the services imported by the Rust file. The V module
contains the control flow and request construction. A real host supplies:

- X11 connection setup, screen/visual snapshots, ID allocation, native request
  encoding, cookie checking/replies, flushing and process ID lookup.
- Wgpu renderer creation, device recovery, draw calls, extent updates, texture
  limits, atlas access and GPU specifications.
- Native display creation, X11 client snapshots/window lookup/removal, input
  handler calls and IME cursor positioning.
- Foreground execution of owned close jobs, detached task retention and
  accessibility adapter installation/updates.

`XRequest` contains the complete source-read fields for each `RequestKind`,
including event masks, property format/type/data, configure values, protocol
versions, counter values, WM/size hints and five-word client messages. An adapter
must encode the selected request and preserve request versus reply/check errors.
`RequestOutcome` owns either one cookie token or a connection failure. The local
helpers consume and release cookie tokens, attach source error context and map
connection failures, including the source's fatal cases. The unchecked activate
and bell requests retain their intentionally different error handling.

`Host.enqueue_close` consumes a `CloseJob` and returns a unique task handle.
`Host.detach` consumes that handle and retains the task until it completes or is
canceled. The native scheduler must invoke `run_close_job` on its foreground
execution context. Accessibility installation likewise consumes the supplied
handler group and releases it with the native adapter. Tree updates and action
requests transfer unique ownership; native reads return owned values or scalar
snapshots rather than allowing a native guard to escape.

Missing adapters return named errors, absent optional lookups, or panic at a
required infallible native boundary. They do not fabricate a live X server,
renderer or accessibility implementation. The focused fixtures validate the
local logic and native ownership contract; they are not a live X11/Wayland,
compositor, GPU-driver or complete GPUI integration test.

## Verification

The translation manifest records the exact compiler revision, runnable commands,
source audit, production build, focused behavior/sanitizer results and hashes of
all validated module files. The 13 behavior groups cover visual selection and
borrowed handles; setup/protocols and constructor failures; parent/child close;
WM focus/maximize/urgency; geometry and synchronization; input/IME reentry;
GPU recovery and atlas/display sharing; decorations/insets; platform commands;
accessibility; and canceled close jobs with native destruction errors. Every
group checks exact creation and release counts for each native token.

## Native handle borrow API

Native connection references in `RawWindow`, `WindowHandle` and `DisplayHandle` are private. External adapters construct a raw view with `borrow_raw_window` and read its borrowed resource through `connection_resource`; each operation carries an explicit apostrophe lifetime. The constructor stores the caller-bound reference in a narrow unsafe aggregate initialization, without erasing its lifetime or extending the native resource lifetime. This avoids exposing nested reference fields directly to callers. The ownership harness separately checks the actual mutex guard boundary through `WindowView.state` and runs valid native-handle controls with exact release counts.
