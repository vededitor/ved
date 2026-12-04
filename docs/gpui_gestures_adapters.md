# GPUI gesture recognition: adapters and ownership

This is the complete production translation of rank 109, `crates/gpui/src/gestures.rs`, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. It covers 36 production function bodies, the spline's static initializer, its endpoint-estimate closure, all event/state declarations and constants, and all 221 production comment lines. Two internal test helpers and the trailing Rust test module are excluded. The source is Apache-2.0; the translated files retain that attribution.

## Executable source logic

`scroll.v` implements dominant-axis filtering, the 28 ms separation boundary, the 1.9 unlock ratio, the 6-pixel lower bound, zero-delta handling, and explicit phase resets.

`physics.v` implements both iOS exponential decay and Android's AOSP friction spline. The 101 position samples use the source's f32 bisection and interpolation. The immutable V constant is initialized once, replacing Rust's lazy immutable array. Closed-form distances and bounded durations preserve frame-rate independence. Boundary effects remain the container's responsibility.

`velocity.v` owns at most 20 samples. It excludes samples older than 100 ms or across a gap greater than 40 ms, solves the quadratic least-squares normal equations, and falls back to an endpoint estimate for insufficient or degenerate data. Reads borrow both the tracker and temporary coordinate arrays; no references to those temporaries escape.

`recognizer.v` implements the complete touch state machine: pending taps, panning, caught flings, claimed long presses, and claimed direct drags. Additional touch IDs cannot disturb the active state. A caught fling starts immediately, never becomes a tap, and chooses a new axis from its first movement. Predicted positions cannot reverse advancing or stationary input; release either reconciles the raw position or absorbs a valid overshoot into momentum. Release does not dilute the velocity sample history. Tap accumulation, offer-once semantics, claimed/unclaimed transitions, cancellation phases, bounded fling velocity, and final momentum termination follow the source.

## Ownership translation

| Rust value or operation | V representation |
| --- | --- |
| `VecDeque<(Instant, Point<Pixels>)>` | A private owned `[]VelocitySample`, capped at 20 |
| Owning `ActiveTouch`, state, recognizer | Nested owning structs; ownership is inferred recursively from the sample queue |
| `&self`, `&TouchEvent`, borrowed coordinate slices | `&TouchGestureRecognizer`, `&TouchEvent`, `&[]f64` |
| `&mut self` / `&mut Point` | V `mut` receiver / parameter |
| `mem::replace(state, Idle)` | Equivalent in-place tagged transitions; completion replaces state with an empty value and drops its old queue |
| Returned `SmallVec` batch | Owning `[]RecognizedTouchGesture`, transferred to the caller |
| Non-`Copy` gesture events with Rust `Clone` | `implements Owned, IClone`; explicit cloning preserves the original, conversion consumes its event |
| Copy-only geometry, tuning, timers, momentum payload | Scalar V values with no backing allocation |
| `Option<T>` | V `?T`, including momentum and last-tap absence |
| `LazyLock<[f32;101]>` | Immutable scalar-array constant initialized once |

V may promote a direct returned address to heap storage. The recognizer API itself returns only scalar values and owned event batches; its validation does not assume that a direct `return &local` is forbidden.

The tagged state has private fields and only reads a payload when its tag permits it. No shared reference counts or heap-pointer stand-ins are required: this Rust source has no `Arc` or `Rc` owners. Read-only methods keep the recognizer available; moving it transfers the sample queue. Five negative fixtures check moved events and recognizers, moves and replacement during live borrows, and moved trackers. The positive fixture compiles and executes explicit event cloning, borrowed reads, mutable event handling and transfer of a returned event batch.

## External modules and placeholders

`types.v` declares the native GPUI geometry and input values needed by this file: pixel points, touch identity and phases, modifiers, mouse press/release records, scroll records, and the three gesture platform-input alternatives. These are typed integration boundaries rather than implementations of a native window system. The recognizer computes every returned event locally. A host must deliver raw/predicted touch coordinates, dispatch the result to GPUI listeners, deliver the long-press timer, and call momentum ticks.

Native `PlatformInput` contains many variants not needed here. The local sum type includes `TouchDragEvent`, `BackGestureEvent` and `LongPressEvent`; its conversion methods preserve the payloads. Marker-only Rust `Sealed`, `GestureEvent` and `MouseEvent` impls do not add runtime behavior; the typed event records and `InputEvent` interface expose the corresponding conversion boundary. `NullPlatformGestures` returns the source's default tuning and empty native-recognizer set. Custom V platform providers implement the two interface methods.

The external monotonic clock is implemented with V `time.sys_mono_now()`. Explicit `*_at` entry points accept nanoseconds in the same clock domain. Durations use signed 64-bit nanoseconds, matching V's native duration range; invalid negative/nonfinite or overflowing physics durations are rejected. Coordinates, spline samples and velocity outputs use f32, with f64 accumulation only where the source does so.

## Validation

Run:

```sh
bash scripts/update_v.sh
export V_COMPILER="$PWD/build/toolchain/v/v"
bash scripts/validate_gpui_gestures.sh
python3 scripts/audit_ranks_107_109.py build/upstream --module gpuigestures
```

The focused script checks the module, produces a native shared library with every function enabled, executes 21 deterministic behavior groups with `-ownership -gc none`, verifies five expected ownership failures plus a positive native control, and runs the same behavior suite under AddressSanitizer/UndefinedBehaviorSanitizer. Leak detection is disabled because unrelated V standard-library allocation policy is outside this port; use-after-free, double-free and undefined-behavior checks remain enabled. The workflow fetches the exact pinned Rust source before validating its blob, size, inventory, function map and comment ledger. Actual compiler/run evidence belongs in `gpui_gestures_validation.json`.

This module provides recognition and typed input contracts. Full native GPUI delivery and GUI behavior require the host integration described above.
