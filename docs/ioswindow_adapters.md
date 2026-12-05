# iOS window translation boundary

The port covers all 92 production functions and 93 production comment tokens in
`crates/gpui_ios/src/ios/window.rs`, lines 1–1050, at
`1ee5d079e0c70319134f3579db345be210b808bb`. The source function map is
`docs/ioswindow_translation.json`. Original comments, including the source's
platform limitations, are retained in `ioswindow/source_comments.v`.

## Native services and state

`NativeApi` is a required typed adapter for UIKit and Objective-C allocation and
messages, GPUI iOS display/event/text-input services, Metal rendering, and the
application's registration hooks. Its operations have no success-only default
implementation. `NativeObjectKind`, `NativeCommand`, geometry, display, touch,
scroll and back-gesture types preserve the arguments supplied by the local Rust
code. The adapter performs native calls; all construction branches, callback
policy, keyboard/gesture logic, layout comparison, state updates and cleanup
ordering execute in this V module.

`IosEnvironment` is the explicit owner of the UIKit dispatch/runtime services and
the process status-bar setting. The application selects its current platform
with `set_current_platform`, matching the imported application's current-platform
lookup. `IosPlatform` owns its native platform and a weak window registry.
`WindowState` holds a weak platform reference, so a window does not retain the
application platform. Native calls must run on the UIKit main thread; construction
checks the adapter's main-thread marker. The native adapter must also enforce
UIKit's main-thread requirement for subsequent UI messages.

The factory adapter must allocate the corresponding UIKit class and initialize
its default weak `WindowReference` storage. Scene windows use
`initWithWindowScene` followed by `setFrame`; the fallback uses `initWithFrame`.
The Metal view's class reports `CAMetalLayer`. The renderer adapter represents
`MetalRenderer::from_layer(MetalContext::default(), layer, false)` and owns all
native objects that it needs. `set_corner_configuration` means the source's
container-concentric radius configuration; it does not enable masks-to-bounds.
Scroll recognizers target `handleScroll:` and back recognizers target
`handleBackGesture:`. Delegates and targets must preserve UIKit's native
ownership relationships and must not turn weak window references into strong
cycles. `set_window_reference` takes ownership of the supplied weak reference;
`clear_window_reference` releases it.

`main_display` supplies the initial GPUI bounds and scale. Scene or main-screen
UIKit geometry independently chooses the native window frame and first drawable
size, preserving the source's distinction. `window_display` supplies the current
screen identity and scale for layout updates. Native UIKit geometry and scale
remain f64 until the source's explicit pixel/GPUI conversions. Optional touch
force, scroll delta units and source, the Progressed back-gesture phase, and all
RequestFrameOptions default fields are represented without collapsing variants. `touch_id`, `touch`, `scroll_event`
and `back_event` represent the imported events helpers; this module controls
which samples and callbacks are delivered. It never replays coalesced touch
history.

## Ownership and callbacks

`NativeHandle` is an explicit `sync.arc` owner with a required native destructor.
Clones retain the same native lease; `NativeWeak` does not retain it. A
`lease['a]` borrow cannot outlive the handle. `NativeObjects` owns argument or
result collections and drains them explicitly on Drop. This also makes temporary
retains used by UIKit calls reviewable and deterministic under `-gc none`.
The custom destructors reset drained arrays after releasing their elements,
including callback, renderer, observer and weak-reference storage. This frees
the owned container capacity as well as releasing the native owners.

`IosWindow` owns a strong `WindowPin`; native objects hold `WindowReference`,
which contains a real weak state allocation. An additional reference-counted
identity allocation preserves equality between weak snapshots after the state
expires, without relying on reusable native pointer numbers. `with_window`
upgrades to an owned pin for the complete synchronous callback and explicitly
releases that upgrade. Native callback entry points do the same, so synchronous
closure of `IosWindow` cannot free callback storage or native views midway
through an invocation.

A registered `Callback` owns a native callback-environment lease and invokes a
typed function with a borrowed owner, pinned window and typed event. Captured
native/application resources belong to that lease. Each slot has a generation;
invocation removes its callback before calling application code and restores it
only when the generation is unchanged. Replacement drops the old owner. Input
handlers use the same rule, including incrementing the generation for an empty
`take_input_handler`, so reentrant withdrawal cannot resurrect a handler.
`InputHandlers` is a zero-or-one owning return collection for Rust's
`Option<PlatformInputHandler>`; its `len` and `pop` expose the optional result and
its Drop releases an untaken result.

`add_keyboard_observer` takes an owned `KeyboardObserver` continuation that
contains a weak window reference. The native center must retain it with the
returned observer token until removal or token destruction; an in-flight native
callback must retain its invocation context until it returns. The frame callback
locally validates user info, the frame key and NSValue type before updating
height. The hide callback sets height to zero. Closing the window unregisters it,
removes all observers, clears the three native weak window references, and
removes the text-input view from its parent. Native window/view/controller,
renderer and callback leases survive until the final strong state pin drops.

`WindowHandle['a]` borrows the native Metal view lease and validates the native
view pointer. `DisplayHandle['a]` carries the UIKit display-handle lifetime tied
to the window. Renderer drawable-size updates, draws and atlas acquisition occur
under the renderer lock; returned atlas handles own their native references.

## Preserved local behavior and limitations

The keyboard dismiss gesture uses the first touch, matching identifiers, a
24-point downward threshold and the source's 1.25 vertical-versus-horizontal
ratio. Back gestures start only when input handling prevents the default; their
start point survives until commit/cancel. Insets always report safe area,
nonnegative keyboard height and supported corner radii. Height changes of at most
0.5 point are ignored. Layout notifies display changes and insets before its
size/scale early return; a scale difference below 0.01 with unchanged size skips
renderer resize. The forced-frame flag is consumed only when a frame callback
actually exists. Visibility callbacks fire only for changes.

Source-local no-op or unavailable branches remain explicit: programmatic resize,
titles, background changes, minimizing, zooming, fullscreen toggling and IME
position updates do no additional work; windows are fullscreen/maximized;
hover and capslock are false; prompts and GPU specs return none; background is
opaque and subpixel rendering is unsupported. Close/hover/move/should-close/hit-
test callbacks are stored with ownership exactly as in this file; this port does
not invent new invocation sites.

## Validation

The deterministic native adapter models retained view hierarchies, renderer
children, weak view references, observer continuations and callback owners with
real Arc/Weak leases. Tests cover both construction branches, UIKit arguments,
renderer errors, callback-driven synchronous closure, callback replacement,
reentrant input withdrawal, keyboard notifications and dismissal, scrolling and
back gestures, status/appearance/visibility, layout ordering and thresholds,
borrowed handles, atlas lifetime, weak identity allocation expiry, and exact
native release counts. Ownership fixtures reject moved native handles, callbacks
and input handlers, plus escaping native borrows; an imported positive control
checks valid retain/release and borrowing. Normal and ASAN/UBSAN gates use
unmodified upstream V with `-ownership -gc none`. Actual UIKit/Metal execution
remains an integration boundary for the native adapter.
