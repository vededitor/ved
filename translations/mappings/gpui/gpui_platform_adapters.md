# GPUI platform translation: rank 61

`gpuiplatform` translates `crates/gpui/src/platform.rs` at Zed commit
`1ee5d079e0c70319134f3579db345be210b808bb`. The source SHA-256 is
`b5b96bdf1a6a8d9b0180de52ce2a495e7a5cf0beb9a8147321e3582a70e3f736`.
The crate license is Apache-2.0. Source and supporting dependency provenance is
recorded in `gpui_platform_upstream.json` and `gpui_platform_hash_vectors.json`.

## Scope and review records

The translation maps all 261 production function bodies and 136 native interface
declarations. Four test-only helpers are excluded, including the nested
`format_side` helper under `WindowButtonLayout::format`. The inline Rust test
modules are excluded from the production inventory. The complete comment ledger
retains 897 source comments; adjacent V comments explain the representations that
change with the language. The feature inventory includes 21 production macros,
32 closure sites, 57 derive attributes, and no async blocks. The two test-only
macro sites are recorded separately.

The exact source ranges, function names, V symbols and V files are in
`gpui_platform_translation_map.json`; `gpui_platform_source_inventory.json`
retains the independently reproducible Rust inventory. Compiler-provided derive
behavior is represented by V types and field defaults, with explicit functions
for cloning shared or owning resources, cursor wire serialization, image hashing,
and custom conversions. `scripts/record_gpui_platform_translation.py` recreates
these records from the pinned source and checks that each mapped symbol exists.

## Ownership representation

The module requires `v -ownership`. Owned strings, byte buffers, arrays, sums,
interfaces, tasks and clipboard values move by value. Inspection uses `&` and
exclusive state changes use `mut`. Explicit clone functions are present where
Rust permits `Clone`; shared resources clone an atomic reference-counted owner
instead of copying their payload. No ownership check is disabled for a resource
move, and no garbage-collector-only substitute is used for native resource
release.

| Rust contract | V representation |
| --- | --- |
| `Arc<T>` / `Rc<T>` native service | `SharedService[T]`, `NativeLease`, and the specialized shared image owners use `sync.arc.Arc` and explicit final release. |
| `AsyncWindowContext` weak application capture | `AsyncWindowContext` retains `arc.Weak[InputContextCore]`. A host owns `InputContextOwner`. A successful update temporarily acquires a strong owner and releases it before returning. |
| `Box<FnMut(A) -> R>` | `OwnedCallback[A,R]` moves a closed `CallbackCapture` payload into a one-owner slot; invocation exclusively borrows the callback and cancellation destroys that slot. |
| `Box<FnOnce()>` | `OnceCallback` consumes the same owning callback representation; `run_once` invokes at most once and `cancel_once` releases without invoking. |
| `Arc<Fn()>` frame waker | `SharedCallback[Unit,Unit]` shares immutable capture data through a real Arc. Cloning retains the same data; final release destroys it. |
| RAII activity/timer guard | `ActivityGuard` owns a `OnceCallback`, runs it during destruction and then releases its captures. |
| Borrowed clipboard strings, metadata and image bytes | Callers directly borrow the owning value for scoped inspection. Named `copy_*` helpers return explicit independent snapshots; scoped shared readers return no escaping value. |
| Mutable atlas iteration | `for_each_texture_mut` and the reverse variant provide scoped exclusive visitation; `drain_textures` transfers the remaining owners in order. |

### Callback dispatch boundary

The pinned V compiler accepts raw closures whose captures can escape their
original lifetime and does not reliably release captured owning V values when a
raw function value is discarded. A generic interface-based capture box also
compiled but failed native dispatch at runtime. Those representations are not
used by the translated registrations.

`CallbackCapture` has only owned strings, buffers, integers, native leases, known
shared image owners, and weak input contexts. It cannot contain arbitrary
borrowed references or interfaces. A sibling adapter can retain arbitrary
application or native callback state using a `NativeLease`: the lease carries an
opaque integer handle and releases that handle exactly once after the last Arc
owner. Native adapters are responsible for allocating and retaining the state
identified by the handle.

The function-pointer entrypoints for retained callback and native-release ownership are `static_dispatch`,
`static_shared_dispatch`, and `static_native_release`. They are explicitly marked
`@[unsafe]`. Their precondition is narrow: the supplied function must be a named
or static function with **no closure captures**. Their returned wrapper has a
private function field. The safe owning constructors take those wrappers and
move all captured values outside the unsafe block:

```v
fn release_state(id u64) {
    // Release the native state identified by id.
}

fn dispatch(mut capture gpuiplatform.CallbackCapture, _ gpuiplatform.Unit) gpuiplatform.Unit {
    // Synchronously inspect or update the owned capture.
    return gpuiplatform.Unit{}
}

release := unsafe { gpuiplatform.static_native_release(release_state) }
call := unsafe { gpuiplatform.static_dispatch[gpuiplatform.Unit, gpuiplatform.Unit](dispatch) }
lease := gpuiplatform.native_lease(native_state_id, release)
callback := gpuiplatform.once_callback(gpuiplatform.capture_native(lease), call)
gpuiplatform.run_once(callback)
```

Do not put `native_lease`, `capture_native`, `once_callback`, `owned_callback`, or
any resource move inside an unsafe block. Raw-function and borrowed-payload API
rejection tests are reported separately from ownership diagnostics. Native
release, ignored default registration, repeated invocation, replacement,
explicit cancellation, scope cancellation, and final shared release have native
runtime counter tests.

Optional callback results use the typed `WindowControlHit`, `NativeViewHit`, and
`AccessibilityActivation` wrappers. Their option fields preserve `None` versus
`Some`; the wrappers avoid the pinned compiler's restriction on Option expressions
as concrete generic call arguments. Resize callbacks receive `ResizeRequest`,
which preserves both original arguments.

### Borrowed read boundaries

The pinned compiler rejected some escaping interior views but accepted moving an
owner while a returned view was still used. Explicit named lifetimes did not
repair the observed live-loan gap. Raw interior getter APIs and the intermediate
metadata root-view representation have therefore been removed. A caller borrows
`&item` or `&image` directly and reads the public fields while that root loan is
live. The negative tests verify conflicting moves while those direct owner borrows
remain live. They do not establish arbitrary interior-reference escape safety:
`return &image.bytes` in caller code was also accepted by this compiler. The
translation exposes no getter returning that projection. Use scoped readers or
independent copies when data must cross an API boundary.

`copy_clipboard_entries`, `copy_clipboard_string_text`, `copy_clipboard_metadata`,
`copy_image_bytes`, `copy_shared_image`, and `copy_render_image` return independent
owners. `PromptButton.label()` also returns an independent string. These are
explicit read adaptations to preserve safety with this compiler; snapshots may
allocate where the Rust getter returned a reference. `read_shared_image`,
`read_render_image`, `read_service`, and `texture_at` accept a scoped typed reader
whose `read` method returns nothing. Shared handles also support explicit retained
clones. `for_each_texture_mut` similarly accepts a scoped visitor. No raw pointer
or lifetime cast repairs a failed ownership check.

### Compiler-specific owner transfers

`platform_input_with_focus` moves the complete input handler into a local owner,
changes only its scalar focus identifier, and returns that owner. Rebuilding a
new aggregate from its owning fields caused the pinned compiler to destroy the
transferred weak handle and boxed handler before returning; the whole-owner
transfer avoids that defect without changing ownership semantics.

Weak upgrades use a one-element `InputContextAccess` owner slot. This makes
cleanup explicit when the compiler does not emit cleanup for a bare Arc obtained
by unwrapping a standard-library Option. The slot is empty when upgrade fails. Each update explicitly defers releasing
and clearing its temporary slot: the compiler also omitted automatic cleanup
when the returned slot was inferred to borrow from the weak input. `Arc.drop`
clears its pointer and is idempotent, so explicit release remains safe if the
compiler later adds automatic cleanup. All early-return branches run this
cleanup.
The input regression verifies focused versus legacy fallback behavior, pending
chords, composition geometry, expiration after prior successful queries, and
exact handler release counts.

## External module and operating-system adapters

The source file defines the native platform contracts; most concrete operating
system implementations and several supporting crates live in other files.
`native_contracts.v` retains their typed inputs, outputs, ownership and callbacks.
An adapter must implement the required interface methods. Source-provided
optional methods are available as `default_*` functions, including their exact
unsupported errors, absent values, false/default values, or no-op effects.
Ignored owning arguments are still destroyed.

| Boundary | Required adapter behavior |
| --- | --- |
| `Platform` and `PlatformWindow` | Provide actual application/window, display, menu, clipboard, credential, accessibility, soft-keyboard, native-view and lifecycle operations. Retain consumed callback owners while registered; replacing or cancelling a registration releases its previous owner. |
| `PlatformDisplay` | Supply the display identifier, UUID, bounds and optional refresh period. Local default visible/centered bounds and clipping remain implemented in this module. |
| `PlatformDispatcher`, executors and `Task[T]` | Connect scheduling, timers, oneshot replies and ready/pending/error task states to the application's executor. A pending task must retain any native continuation lease until completion or cancellation. |
| `ImageDecoderFactory` / `ImageDecoder` | Decode the requested static image format to RGBA and expose orientation errors. The local code applies orientation, converts RGBA to BGRA and wraps errors in the same order as the source. |
| `AnimationDecoder` / `WebpDecoder` | Produce individual frames or per-frame failures. Local code skips and logs failed frames, preserves successful frame timing, rejects an all-failed stream and applies transparent WebP animation background before iteration. |
| `SvgRenderer` | Render SVG at scale 1.0 and return the same shared render-image owner expected by the source. |
| `ImageAssetHost` | Implement `use_data`, `get_data`, and `remove_asset` with the application's real asset cache. Consumed `SharedImage` values retain the required strong capture. Pending and failed assets remain distinguishable from loaded results. |
| `AtlasBackend` and `PlatformAtlas` | Allocate/release actual GPU atlas tiles. All cache lookup, vacancy behavior, failed insertion behavior, texture-kind selection, clear/remove rules, and headless allocation IDs are local V logic. |
| `PlatformTextSystem` and `MissingGlyphSink` | Supply real font access, shaping and rasterization. `NoopTextSystem` is the source's deliberate headless implementation with its exact metrics and Unicode accounting. |
| `DisplayBoundsContext` and input window/app state | Bridge to sibling App/Window services. The input adapter retains a weak host context and delegates the full typed input-handler protocol. |
| `profile_atlas_new_tile` | Connect the external profiling scope when a profiler is integrated; cache vacancy and insertion decisions remain implemented locally. |

`MissingImageDecoderFactory` returns explicit unsupported-adapter errors. The
translation does not claim that native window creation, GPU rendering, font
rasterization, screen capture or codec implementations are available merely
because these typed contracts compile.

On Linux and FreeBSD, environment detection uses the process display variables.
Applying an environment changes/removes only `WAYLAND_DISPLAY`, `DISPLAY`, and
`XDG_RUNTIME_DIR`, leaving activation and desktop variables alone as in Rust.
On Windows, the supplied native binding calls `ProcessIdToSessionId`; on other
targets the source's empty environment behavior is preserved. Native Windows
execution requires validation on Windows; Linux builds exercise the portable
logic; the Windows-query helper also exposes a synchronous typed injection
boundary for platform-specific adapter tests.

## Local decisions and compatibility

`Duration` retains a `u64` seconds field and a nanosecond fraction. Refresh-rate
conversion uses the exact binary fraction and nearest/ties-even nanosecond
rounding, so very low valid refresh rates do not overflow a total-nanoseconds
representation. Profiler timestamps are packed atomically with their source bit;
record keeps the minimum packed value and take swaps in the sentinel. Disabled
profiling destroys the capture without evaluating it.

The headless atlas is real shared state. The generic atlas cache uses a linear
array of key/tile entries because the heterogeneous source key has no native V
map key representation. Equality, insertion, failure, removal and clear behavior
are preserved; lookup complexity differs from the Rust hash map.

Image IDs use the pinned 64-bit `rustc-hash` Vec-of-bytes contract, including the
length prefix. Clipboard text hashes use SeaHash over UTF-8 plus Rust's string
terminator. `hash_contract_test.v` and the hash-vector record provide literal
known answers independent of the V helper implementations.

## Reproducing validation

Use the compiler revision recorded by the batch toolchain record; this
module targets V revision `bcc7f9b287e07a8f2dbaaeed4b01c659445840a4`.

```sh
V_COMPILER=/path/to/pinned/v scripts/test_gpuiplatform.sh
V_COMPILER=/path/to/pinned/v python3 scripts/check_gpuiplatform_ownership.py
/path/to/pinned/v -ownership -enable-globals -nocache -no-parallel \
  -no-skip-unused -shared -o /tmp/gpuiplatform.so gpuiplatform
/path/to/pinned/v -ownership -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" -o /tmp/gpuiplatform-example examples/gpuiplatform
/tmp/gpuiplatform-example
```

The regression runner compiles each `_test.v` file directly, then executes it;
it also rebuilds and runs the main regression file with `-d profiler`. This
avoids building the standard `vtest` runner itself under ownership mode. The
ownership runner first requires a clean imported positive control, then requires
every error diagnostic in a negative fixture to point to its exact expected
line and intended ownership boundary. API type-safety gates are separately
classified. The final validation record contains the actual outcomes.
