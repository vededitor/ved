# GPUI animation translation

Rank 326 covers all 31 production functions and 66 production comment tokens of `crates/gpui/src/elements/animation.rs` at Zed commit `1ee5d079e0c70319134f3579db345be210b808bb`, under Apache-2.0. The inline Rust test module is excluded. Exact comments remain in `source_comments.v` and V-specific comments accompany the implementation.

The port implements consuming builders, shared easing, all seven easing helpers, chained/repeating/synchronized playback, exact integer steps, frame caps, reduced motion, shortened chains and handoffs, spring retarget sequencing and playback modes, single-use element/animator consumption, layout/paint forwarding, and owned timer cancellation. The spawned wake loop retries early timers before notifying the view.

An `Animation` clone shares its immutable typed easing callable via `Arc[Easing]`. Single-slot owned arrays implement `Option.take` through `pop`, avoiding hidden element/callback clones. A `WakeTask` destructor cancels the native task when replaced or dropped. The caller borrows state mutably and retains it by element ID as native `window.with_element_state` does.

`Element` and `SpringValue` are owning typed carriers at the missing native boundary. Native callbacks supply construction/conversion, extension, layout/paint, scheduler and SpringConfig services. Target resolution context is retained until the consuming spring animator runs. Missing callbacks fail explicitly; core timing, playback and transition logic is implemented in this module.

Nanoseconds use 128-bit unsigned arithmetic for synchronized modulo, stepped phase and ceil-to-next-step deadlines, retaining the source's u64 conversion when constructing a scheduled duration. Easing outputs can overshoot; they are checked for finiteness without clamping.

Thirteen regression groups cover easing, chain boundaries, exact stepped wakes, task reuse/cancellation, large synchronized clocks, reduced motion, spring retargeting/playback, forwarding and early timers. Exact Weak-expiry checks verify spring/ordinary callback captures, last-owner shared easing cleanup and unused mapping callback cleanup. Scope-exit and chain-handoff checks verify wake cancellation. Two negative ownership fixtures reject moved owners; a positive fixture exercises borrowing and shared clones.

All source/function/comment checks, production compilation with `-ownership -enable-globals -no-parallel -cc gcc -gc none -nocache -no-skip-unused -shared`, thirteen runtime groups, and all ownership controls passed with unmodified V 0.5.2 revision `d2f35cf92381fa807eb2fb89546d975ba4397d34`.


## Callable ownership

The recorded compiler does not ordinarily destroy captured environments of raw function values. Source-generated easing, animator, spring resolver and mapping closures therefore use typed owning callable implementations whose captured fields receive normal destruction. A complete `SpringCallback` passes through a consuming helper, and an element mapper is consumed even if the element was already taken. This avoids partial-field lifetime errors without modifying the compiler.

The remaining native service function hooks on `HostAdapters`, `WakeRuntime` and timer cancellation are noncapturing entry points. The native bridge owns its task/view state separately.
