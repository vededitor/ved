# macOS display-link registry translation

Port of `crates/gpui_macos/src/display_link.rs`, including its CoreVideo wrapper declarations, timestamp structures and constants. The translation map inventories all 26 production functions and every production comment.

## Lifetime and concurrency

`Registry`, per-window dispatch sources and frame signals use explicit `sync.arc` ownership. An installed display link is deliberately permanent, matching Rust's static registry: stopping CoreVideo does not join its callback thread. Each window removes its subscriber while holding the registry lock, then cancels its dispatch source before releasing the final owner. A late callback sees no subscribers. A native link that fails construction or loses an insertion race was never started and is released normally.

The native adapter must retain the owned registry passed to `Host.pin_registry` for the process lifetime. It receives the display id as callback context and passes the retained registry to the V callback shim; it must never use a window pointer as that context. The default pinning adapter returns an explicit error, preventing accidental construction without this contract. Native Host operations are process-lifetime function entry points.

V `shared` lock scopes implement Rust's `lock_registry` guard at each use. V's mutexes have no poisoning state, so there is no poison error to propagate through the native callback. Native creation, start and stop happen after unlocking. The registry shares an `Arc[DisplayLink]` while unlocked, avoiding a CoreVideo retain call under the registry lock; the public foreign-handle clone still maps retain/release explicitly. A display-id-indexed array replaces the BTreeMap; lookups are linear in the number of connected displays, and observable subscription order and state transitions are preserved.

## Clock conversion

The scheduler boundary expresses receipt instants as signed monotonic nanoseconds relative to a consistent native epoch. Host timestamps are checked for version, validity, finite positive frequency, backwards ticks and subtraction overflow. Float-to-duration conversion operates on the exact binary mantissa, uses a two-limb integer product and rounds nanoseconds to nearest with ties to even. Invalid conversions fall back to receipt time.

## Missing platform functions

Typed `Host` callbacks stand in for main-thread detection, CoreVideo creation/configuration/start/stop/retain/release, the process registry pin, main-queue DATA_ADD dispatch sources, scheduler clock sampling and GPUI `PlatformFrameSignal`. Missing native operations return descriptive errors or panic when their source signature cannot return an error. Native `CVTimeStamp` and `CVSMPTETime` conversion belongs to the CoreVideo shim. These adapters do not emulate an available macOS platform on Linux.

## Validation

Tests exercise the source's two clock rates, malformed/absent timestamps, exact duration rounding and overflow, two windows sharing one link, display changes, stopped-link reuse, disabled signal capture, failed-start rollback, logged stop failures, foreign-handle retain/release and constructor cleanup. Native start/stop callbacks synchronously re-enter the registry to check that calls occur outside its lock. Independent C counters verify resume-before-release, unsubscribe-before-cancel, zero remaining dispatch/signal owners, and intentional preservation of installed native links. The strict gate adds moved-owner rejection, a positive clone/borrow control and ASan/UBSan execution; leak detection is disabled because installed links are intentionally permanent.
