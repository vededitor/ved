# GPUI benchmark context: required bindings and ownership

This document describes the implemented port and the contracts required of its missing sibling-module bindings. Build, behavioral, ownership and sanitizer results are recorded separately in [`gpuibenchcontext_validation.json`](gpuibenchcontext_validation.json), including the compiler revision and exact validated file hashes.

The source is rank **231** in `top400.txt`: [`crates/gpui/src/app/bench_context.rs` at `1ee5d079e0c70319134f3579db345be210b808bb`](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/gpui/src/app/bench_context.rs). The map covers **78 production functions and 226 comment tokens**. The inline test module and the separately annotated `run_task_to_completion` test helper are excluded by the shared production inventory.

## Where the implementation lives

| File | Local responsibility |
|---|---|
| `gpuibenchcontext/report.v` | Frame budgets, event filtering, histogram aggregation, weighted budget overruns, foreground summaries, and report formatting. |
| `gpuibenchcontext/tracing.v` | Trace scope lifetime, collected-event filtering, measured input/output ownership, and the task-completion cell and continuation. |
| `gpuibenchcontext/context.v` | Platform construction policy, context ownership, dispatcher pumping, settling, readiness, frame batches, window activation and resizing, bencher availability, and teardown. |
| `gpuibenchcontext/measure.v` | Generic, task, batched-task, renderer, and finite-session measurement orchestration. |
| `gpuibenchcontext/app_context.v` | The source `AppContext` and `VisualContext` forwarding methods and their operation-specific captures. |
| `gpuibenchcontext/native.v` | Required typed bindings for native owners, sibling GPUI services, Criterion, HDR histograms, secondary metrics, and profiler collectors. |
| `gpuibenchcontext/source_comments.v` | Exact source comments with pinned source-line locations. |

The required bindings provide individual services that the Rust file imports. The V code decides which work to poll, when to deliver frames, when a renderer session ends, where timing starts and stops, and which events contribute to a report. A binding must not replace those local loops with an unrelated benchmark implementation.

## Native allocations and generic values

`Handle` owns an `arc.Arc[Resource]`. A `Resource` contains an identifier and a required native release callback. Each handle denotes a complete allocation or retained native object. Cloning a handle adds a strong owner of the same object; it does not copy a GPUI app, executor, entity, histogram, or closure environment. The release callback must perform the object's real destruction when the final owner drops.

`Handle.native()` returns a borrow tied to the handle's explicit apostrophe lifetime. A copied numeric identifier, a borrowed `Resource`, or an `Invocation` is not an owner. Native bindings must not retain such a borrow beyond the call. Anything retained by a task or callback needs a moved owner or an explicit clone.

Rust's generic `Entity<T>`, `Reservation<T>`, `AnyView`, global `G`, callback result `R`, and task output are transported through `Handle` and `Value`. `Value.owners` must retain the full native payload. The `number` and `text` fields serve explicitly scalar results, such as a window identifier; they do not replace an entity or generic output with a partial description. The native integration remains responsible for the payload's type identity and for validating an operation against that type.

| Rust relationship | V representation and binding obligation |
|---|---|
| Shared app/executor/report ownership | Explicit `Handle.clone()`, `RuntimeOwner.clone()`, and `BenchReport.clone()` retain shared objects. |
| `Rc<RefCell<WindowFrameSnapshot>>` | `Arc<SnapshotCell>` shares a locked snapshot. Its atomic read/write borrow guard rejects conflicting access before entering the lock. |
| `&'a mut criterion::Bencher<'measurement, ...>` | `BenchAppContext['a]` borrows `&'a Bencher`; the native measurement allocation remains inside the bencher owner. Constructor and measurement guards enforce the exclusive-use rules described below. |
| `FnOnce` capture | `Once` owns its private capture and is consumed by `invoke`. Native dispatch must invoke it at most once or drop it without invocation. |
| Repeated workload callback | The workload wrapper owns its capture for the measured call. Its native callback may run for multiple iterations, with the required exclusive input/context borrow for each call. |
| `Future<Output>` | `Future` owns its private capture while borrowed `poll()` calls return pending. `Runtime.background_spawn` consumes the future; its executor stops after the first ready result and drops the future on completion or cancellation. |
| `Task<Output>` and completion result | A task `Handle` and `CompletionWork` retain the task, runtime, and output cell. The completed `Value` moves out once. |
| `Arc<AtomicBool>` stop flag | `StopFlag` clones share one atomic boolean. Storing stop and observing it must provide at least the source's release/acquire visibility. |
| Borrowed report, executor, metric, or app context | Returned references remain bounded by their owner. They must not be widened to a static lifetime. |

The background executor additionally needs the source's `Send + 'static` guarantees. An Arc-backed token does not make a foreground-only GPUI object safe to access from a worker thread. The native future payload and its callback must satisfy the appropriate thread restrictions.

## Preserved upstream ownership limitation

The following original imported negative fixture was accepted by unmodified V `15f12da14dbebd8a671df02ed246bd3d67c2e2ba`, despite its expected-error header. It is preserved here as evidence of a compiler limitation, not counted as a successful compile-time rejection. The active fixture is now `gpuibenchcontext/runtime_fixtures/bencher_reassign.v.txt`; it constructs a real public context with minimal required native bindings and requires the active-loan assertion at runtime. Its leased bencher release callback fails with a different message, so releasing the native owner before the assertion cannot satisfy the test.

```v
// expect-error: because it is borrowed
module main
import gpuibenchcontext as g
fn release(_ u64) {}
fn work['a](_ &g.Resource, mut _ g.BenchAppContext['a]) ! {}
fn replace(platform g.Handle, runtime g.RuntimeOwner, profiler &g.ProfilerApi, report g.BenchReport, api g.BencherBindings) {
    mut bencher := g.new_bencher(g.handle(1,release),api)
    mut context := g.new_bench_context_with_report(platform,none,&bencher,runtime,profiler,report)
    bencher = g.new_bencher(g.handle(2,release),api)
    context.bench_iter(g.Workload{capture:g.handle(3,release),call:work}) or {panic(err)}
}
fn main() {}
```

Scratch reproductions include direct borrowed struct literals, constructor functions with one or multiple reference arguments, helper forwarding, immutable and mutable receiver constructors, pointer-to-aggregate returns, and direct pointer-return controls. Only the direct borrowed literals and named direct pointer-return controls establish an active reassignment loan in these probes. The compiler's `ownership_mark_borrow_from_call_return` currently handles direct pointer returns; the equivalent borrowed-descendant loan is absent for constructor-returned aggregates.

## Criterion ownership and measurement contract

`Bencher` is constructed from an owning native handle and required `BencherBindings`. Its operational fields are private. Two guards have different jobs:

1. `borrow_bencher` acquires a constructor loan. All clones of one `BenchAppContext` share the same `Arc<BencherLoan>`. A separately constructed context cannot borrow the same bencher until the final clone releases that loan.
2. `take_bencher` and `replace_bencher` use the shared availability flag to implement the source `RefCell<Option<&mut Bencher>>` invariant. Nested measurements fail while the bencher is taken. Replacement verifies identity and that a measurement was actually in progress.

The explicit V lifetime lets the compiler reject returning a context that borrows a local bencher. Current upstream V at `15f12da14dbebd8a671df02ed246bd3d67c2e2ba` nevertheless accepts reassignment of that bencher while a constructor-returned context is still live. Imported minimal probes reproduce the gap for a struct containing an explicit lifetime borrow, including immutable and mutable receiver constructors. Direct caller-side borrowed struct literals and named pointer-returned borrows do reject the same reassignment. The port therefore also asserts in `Bencher.drop` that its shared constructor loan has ended, before releasing any native measurement storage. This is a runtime rejection for the reassignment case, not a claim of static enforcement.

The native handle must keep the original Criterion measurement state alive for the entire context lifetime. The constructor loan supplements the lifetime check; it does not authorize the binding to retain a stack pointer after the native measurement ends. Final validation must retain both the static local-escape negative fixture and an executed early-destruction/reassignment rejection case.

The `begin`, `next`, `start_timing`, `stop_timing`, and `finish` callbacks must represent an actual Criterion measurement. The integration must preserve Criterion's iteration count, warmup/calibration behavior, aggregation, and `PerIteration` batching. A fixed-count test fixture is useful for validation but is not a production substitute for those semantics.

| Measurement | Untimed preparation | Timed work | After timing |
|---|---|---|---|
| `bench_iter` | Deliver the preexisting frame batch, start tracing, discard pending secondary metrics. | Invoke the workload once per iteration, then deliver that iteration's scheduled frame batch. This path does not drain foreground tasks itself. | Finish tracing, record the observed iteration count, and aggregate report events. |
| `bench_task` | Settle the prior iteration and create the per-iteration trace scope; setup input is unit-equivalent. | Start the task, deliver scheduled frames, and pump until its output is available. | Finish and aggregate the trace; destroy the output and input outside timing. |
| `bench_batched_task` | Settle, run user setup, deliver setup frames, then create tracing collectors. | Borrow the setup input mutably, create the task, and drive it to completion. | Destroy input/output after timing, before the next iteration's settle. |
| `bench_renderer` | Deliver pending frames, begin tracing, discard pending metrics. | Poll at most the ready count captured for that turn, deliver frames after each successful poll, update the entity in its current window, and deliver frames again. | Finish tracing and report aggregation. |
| `bench_renderer_session` | Settle, create fresh session state/window/stop flag, deliver setup frames, then begin tracing. | Execute the finite session policy described below. | Stop timing before trace aggregation and session-state destruction. |

`MeasuredTaskOutput.drop` consumes its retained trace scope, collects and records events, and only then releases its output owner. The trace guard must restore the prior tracing state even when a workload exits early. Secondary metric samples receive the actual number of observed iterations, including native Criterion warmup/calibration passes that invoke these paths.

## Dispatcher and platform primitives

`Runtime.cached_dispatcher()` must implement the source thread-local `OnceCell`: reuse the same multithreaded `ThreadedDispatcher` on that thread so worker and timer threads survive between Criterion invocations. It must not create an unrelated dispatcher per iteration or replace the real-time dispatcher with a simulated clock.

`new_platform` consumes owners for the cached dispatcher, platform text system, and optional renderer factory. Both foreground and background executors must use that dispatcher. Text shaping and rasterization use the supplied production text system. When a renderer factory is present, it must preserve native sprite-atlas rendering and present submission. When absent, presentation discards the scene as in the source.

`new_app(platform, empty_assets, blocked_http)` must honor both construction flags. The local builder requests an empty asset source and the production blocked HTTP client. It validates that the background executor is backed by a `ThreadedDispatcher` before exposing the context.

The pumping callbacks have narrow meanings:

- `ready_main_count` snapshots the current number of ready foreground tasks. The local loops use that count as a bound; it is not a list of fixed task identities.
- `poll_main` polls one ready foreground task and reports whether it ran.
- `has_background_work`, `wait_for_work`, and `is_idle` must use the real dispatcher's in-flight work and wake semantics. Waiting for ordinary idle must not wait for timers whose deadlines are still in the future.
- `windows` returns owned snapshots of live windows, including retained platform-window owners and current frame flags. `window` rechecks whether a particular native window is still open.
- `simulate_frame` runs the scheduled platform frame callback and reports whether one was delivered. It must not unconditionally generate a new frame when none is scheduled.
- `now` supplies monotonic elapsed-time values as `Nanos`; it must not use wall-clock adjustments for renderer deadlines.
- `cancel_pending_timers` cancels armed timers and reports their count. `dispatcher_debug` returns the native state used in the bounded teardown failure.

`run_until_idle` delivers frames after task polls and once when no task ran, then waits only for ready or in-flight executor work. Animation requests alone do not keep it running. `settle` alternates that pumping with an app update/effect flush so entity releases and their cascades can complete. `run_until` checks readiness before frame delivery, so task completion does not wait for a final presentation.

Frame dispatch snapshots the pending batch before invoking callbacks. It checks the continuation predicate before each member and rechecks that the window is still open, because an earlier callback may close a later window. `WindowState` owns its retained platform handle and has explicit clone/drop operations. `dispatch_pending_frames` defers cleanup of both owning snapshot arrays and the per-window recheck snapshot; `simulate_resize` also defers its individual snapshot cleanup. These named owning temporaries release platform-window snapshots on normal and early exits without relying on an omitted generic-context cleanup.

## App, entity, and window dispatch

`Runtime.dispatch` consumes an `AppCall` for one sibling operation. It is not an interpreter for the complete benchmark. The required native behavior is specific to the operation:

| Operation | Required behavior |
|---|---|
| `update` / `read` | Acquire the corresponding exclusive/shared app borrow, invoke the consumed callback in that scope, and flush synchronous effects after an update. |
| `new_entity` / `reserve_entity` / `insert_entity` | Preserve the complete typed entity or reservation; insertion consumes the reservation. When a window is supplied, perform the creation inside that window update context. |
| `update_entity` / `read_entity` | Retain the cloned entity owner and provide the correct entity/context or entity/app borrow to the callback. |
| `update_window` / `read_window` | Validate the window handle, preserve the typed root/view payload, and invoke the callback with the matching native window/app context. |
| `with_window` | Resolve the entity's current window. Report absence using `EntityWindowMissingError`, separately from a callback or native error. |
| `read_global` | Supply the complete typed native global and shared app state for the callback's lifetime. |
| `replace_root` / `focus` | Perform the source root replacement or obtain the entity's focus handle and focus it in the target window. |
| `open_window` | For the supplied `maximized` and `empty_root` flags, derive maximized bounds and use them as **windowed bounds**, retain other default options, and create an empty root view. |
| `activate_window` / `quit` | Perform the corresponding native app/window operation, including its synchronous effects. |

The public `as_mut` path deliberately panics, as the Rust benchmark context does; callers must use update operations instead of retaining an unrestricted entity borrow.

`begin_window_update` returns an owning `WindowUpdate.guard`. With `locate_entity = true`, it finds the entity's current window; otherwise it uses the supplied window. The guard keeps the app/window/entity borrow valid during the renderer callback. Releasing it must finish nested actions and synchronous effects before the next frame is dispatched. Effects must not trigger eager drawing inside the renderer callback: drawing belongs to the platform frame callback in this harness.

`simulate_resize` runs the native platform resize callback. The preceding window lookup must release its app borrow while retaining the platform-window owner; the callback itself reenters window update logic. Calling it from an already active window update remains invalid, as documented in the source.

## Finite renderer sessions

The local session loop captures a zero-based turn number and a monotonic start time. It checks the deadline between task polls, input callbacks, and delivered frames. A deadline check cannot preempt a blocking poll, callback, draw, or present.

Before stopping, each turn polls at most the initially ready foreground count, delivers pending frames after polls, and invokes the input callback only if the shared stop flag is still false. Rendering a frame does not inject another input callback. There is no pacing, vsync wait, or explicit operating-system yield.

After stopping, the loop stops polling ordinary foreground tasks and stops injecting input. It delivers scheduled platform frames until the session window is neither dirty nor awaiting presentation. Scheduled animation callbacks alone do not delay that completion. A missing window and a timeout remain failures; setting the stop flag does not by itself validate the workload.

Outstanding session tasks belong in the owned session `Value`, so state destruction cancels them before another iteration starts. Detached session work would violate the source's isolation requirement.

## Profiler, histogram, and metric bindings

`ProfilerApi.trace_scope` must return a guard that remembers and restores the prior profiler state on final release. Frame and foreground-journal collectors start at their creation point and collect unseen entries. Journal metadata and interval boundaries must remain distinguishable from completed work events. Small-poll flushes carry their actual summed polling time, because the local report uses that total instead of the flush's wall-clock span.

`HistogramApi.create` is requested with three significant digits and must provide HDR auto-resizing semantics. Its recorded iterator returns each bucket's iterated upper value and count. The V report uses those values for weighted overrun totals; an adapter returning arbitrary exact samples would change the source's bucket approximation. The duration histogram separately tracks the exact source-width `u64` running sum.

`Nanos` uses `math.unsigned.Uint128` for frame budgets and elapsed arithmetic. Conversions into source `Histogram<u64>` samples use the low 64 bits, matching the explicit Rust casts. A budget must be nonzero; FPS must be positive. The default is 120 FPS, and exceeding one frame budget is computed by rounding up the excess duration divided by that budget. This report metric does not pace execution.

`MetricsApi` supplies the sibling `bench_metrics::MetricReport` state, pending-observation discard, iteration-count sampling, emptiness check, and formatted secondary metric lines. Native measurement integration must preserve the relationship between timing and counters such as retired instructions or context switches.

## Teardown and validation boundary

The consuming teardown drains work, quits the app, drains again, releases app and foreground-executor owners, then repeatedly cancels timers and drains cancellation-unblocked dispatcher work. It stops when no timers remain and fails after 100 unsuccessful cancellation rounds. As in Rust, this assumes no other benchmark app context is live on the same thread during teardown; the thread-local dispatcher itself may remain cached.

The function/comment map has a separate source audit. That audit only establishes coverage and target-symbol presence. Final acceptance also requires every production declaration to compile with ownership enabled, behavior tests to execute, imported positive and negative ownership fixtures, and sanitizer runs with native release assertions. The separate validation receipt records each outcome against exact source fingerprints and the unmodified upstream compiler revision.
