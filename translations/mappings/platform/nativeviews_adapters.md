# macOS native views translation

Rank 194 translates `crates/gpui_macos/src/window/native_views.rs` at Zed
`1ee5d079e0c70319134f3579db345be210b808bb`, production lines 1–1434. The
manifest maps all 50 production functions, including the Objective-C method
implementations and the attachment destructor. All 285 actual Rust comment
tokens are preserved with their original source lines in
`nativeviews/source_comments.v`. The trailing inline Rust tests are outside
the ranked production scope.

## Implemented behavior

The V implementation computes clipped native-view frames, retains attached
views, creates clipping containers, manages hidden views, and detaches both
the view and its container when an attachment is dropped. Class initialization
is cached and preserves the source's existing-class and base-class fallbacks.
Window and view method registration passes the exact selectors and typed
implementation identifiers to the native backend.

Layout planning detects changed placements and stacking order. Applying that
plan retains the affected native objects while the state is unlocked, adjusts
container and view frames, hides absent views, and gives up a disappearing
view's first responder. Stacking preserves the order of unrelated native
siblings and places the translated native containers below the GPUI view.
Opaque-window background selection scans the scene from the end and preserves
the source's forced opaque color conversion.

Focus reconciliation permits at most two requests and guards against
reentrancy. It distinguishes the window, GPUI view, attached native views and
unrelated responders; preserves a native view that declined input; allows
click-driven and VoiceOver focus; restores the focused callback after
invocation; and performs native first-responder changes after releasing the
state lock.

Keyboard dispatch offers GPUI's interception callback before a native key
press, pairs intercepted key releases, forwards modifier changes without
duplicates, and handles native, window and GPUI key-equivalent fallback in
the original order. A retained event identifies an equivalent already passed
to GPUI. Mouse routing runs GPUI's press handler before AppKit's handler,
records the actual native recipient, forwards paired releases, converts the
vertical coordinate, and invalidates the cursor when pointer ownership
changes. Frame completion schedules the same pointer recheck as Rust.

Accessibility focus updates use the optional AccessKit adapter, raise its
returned events after unlocking the window state, and schedule an owning
deferred modifier update on the foreground executor. Resigning the GPUI view
clears marked text and the input context before updating accessibility focus.

## External dependency contracts

`Backend` owns a native context and exposes three typed operations: `call`,
`lookup_window`, and `schedule`. `NativeCall.op` enumerates the Objective-C and
GPUI dependency calls. `NativeReply` separates boolean, scalar object identity,
retained object ownership, arrays of object identities, native event metadata,
converted platform input, geometry, and modifier state. An integration adapter
must supply actual AppKit message sends, class registration, native event
conversion, AccessKit operations and foreground scheduling.

`NativeResource.release` releases one native ownership unit. A retained view,
container, event or AccessKit event set is represented by an
`Arc[nativeviews.NativeObject]`. The backend must return an owning Arc for
operations that return retained objects. Borrowed identities in other replies
remain valid for the synchronous call sequence prescribed by AppKit. The
backend's native context and callback resources have independent lifetimes.

`lookup_window` returns an owning window reference when an Objective-C object
has associated GPUI state. `schedule` consumes `DeferredModifiers`; the
executor must retain that task until execution or cancellation and call its
`run` method at most once. Callbacks own their resource context and receive
owned platform-input values where the Rust callback consumed its argument.
The host must run these methods on AppKit's main thread, as in the original
module. Arc retention does not authorize cross-thread use of Objective-C UI.

Every omitted backend operation returns a named dependency error. Missing
nonzero native-resource release callbacks panic instead of silently leaking.
These Result boundaries expose unavailable native dependencies; they do not
replace source-local dispatch, layout, focus or cleanup logic.

The existing translated window contract does not yet contain this source's
native-view state and callback fields. The module therefore supplies the
complete typed `WindowState`, event and scene contracts needed here. A future
window adapter can convert the surrounding module's values and attach the
same owning `WindowRef` without changing this implementation's decisions.

## Ownership and reentrancy

Rust's retained Objective-C references, reference-counted window state and
weak attachment link become owning `sync.arc` Arc/Weak values. `Attachment`
implements `Owned` and `Drop`; it upgrades its weak window, removes the entry,
unlocks the state, restores first responder when necessary, and removes the
native hierarchy. Native release methods are idempotent, and ordinary nested
fields retain automatic recursive destruction.

`WindowCell` stores an ordinary owned payload protected by an inline mutex
initialized at its final allocation address. The private guard carries an
explicit apostrophe lifetime, implements `Owned` and `Drop`, and is explicitly
dropped at each release point. A nonblocking acquisition preserves the Rust
try-lock fallbacks. There are no owned payloads inside V `shared` fields.
Arc/Weak type arguments are module qualified throughout.

Window lookups and native reply owners are read through borrowed clone
accessors, with the original wrapper released separately. This preserves a
distinct ownership unit at optional boundaries under the upstream ownership
compiler. Accessibility adapter identity extraction is a borrowed scalar
operation. Callback slots are taken before calling user code and restored on
both success and error; callbacks and native first-responder changes do not
run while their window mutation guard is held. Read-only native queries that
the Rust source performs under its lock retain that ordering.

The focused suite exercises placement and stacking policy, attachment Drop,
focus decline and reconciliation, native/GPUI mouse and keyboard ordering,
key-equivalent deduplication, deferred accessibility work, callback error
restoration, owned input strings, two-view stacking and hiding, and background
selection. Exact Arc counts cover attached views, callback slots, the optional
AccessKit adapter, returned accessibility events and queued window tasks. A
native release counter verifies final destruction occurs once after the last
strong owner, even while a weak owner remains.

The manifest records the actual unmodified upstream compiler revision,
production build, behavior and sanitizer commands, and source-audit result.
