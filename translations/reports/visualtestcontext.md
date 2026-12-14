# Visual test application context

`visualtestcontext` translates rank 744,
`crates/gpui/src/app/visual_test_context.rs`, from Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`, verified Git blob
`23fedc4ec5b8e04dc077aeaa9ca6799a90a9dc36`. The source map covers all 42
production declarations and all 75 comments. The feature-gated
`capture_screenshot` declaration is implemented and tested as additional test
support, bringing the total implemented source declarations to 43.

## Source behavior

Construction reads `SEED`, parses the same unsigned 64-bit decimal range, and
falls back to zero for a missing or invalid value. It creates a visual platform,
retains its deterministic dispatcher and executors, constructs a shared text
system, supplies a fake HTTP client with 404 responses, and sets the application
to test mode. The no-asset constructor requests the no-op asset source.

Off-screen windows use origin `(-10000, -10000)`, the supplied size, no initial
focus, and `show = true`; the default size is 1280 by 800. App, window, entity,
and global operations enter scoped read or write borrows. Global updates acquire
a mutable lease, run the callback, and restore that lease before returning its
result. Window errors propagate from explicit update/read/capture methods and
are deliberately ignored by the source's simulated input helpers.

Keystroke sequences split on Unicode whitespace and use the platform OS when
calling the sibling keystroke parser. Text input iterates Unicode scalar values,
with equal key/key-character strings and no modifiers. Mouse event kinds,
buttons, modifiers, click count, first-mouse flag, event order, and dispatcher
parking match the source. Actions are cloned for dispatch. Clipboard operations
delegate through retained platform handles.

The two async methods use explicit polling states for integration with the
missing native Future/executor adapter. `WaitFor.poll()` checks the entity
predicate before checking a strictly-greater-than timeout, parks pending tasks,
then suspends on a 10 ms background timer. A pending timer prevents the next
predicate/timeout check until it becomes ready. Animation waiting suspends on
32 ms and parks once after completion. No wall-clock sleep replaces native
scheduling. Poll states retain the same context and entity, and dropping a
pending state releases its timer and owned captures.

## Ownership and borrowing

Cloned contexts retain the same `AppCell` allocation through `sync.arc`; they do
not clone mutable application state. The App is owned directly inside the Arc
allocation. An atomic dynamic borrow count admits concurrent read borrows and
rejects overlapping mutable access. A private interior-mutable reference is
created only after the exclusive borrow succeeds; that reference never escapes
the scoped operation. `defer` releases each borrow on both success and error
paths. Text-system and payload accessors return named borrows tied to their
owners. This representation also releases the enclosing state allocation when
the final strong and weak owners are dropped.

Builders, predicates, and executor futures own an explicit `Resource` capture.
Once-only execution consumes the builder/future and releases its capture. Native
task handles must cancel and release pending captures on final drop. Resources
retain one allocation and release its native or typed payload exactly once.
Custom Drop implementations release nested owned fields explicitly.
Schedulers holding a future in a queue entry use its mutable `execute_once()`
method, which clears the stored capture before the containing entry is dropped.
This avoids the current compiler's incorrect cleanup of partially moved Drop
fields while still enforcing once-only completion.

Scoped generic callbacks return a closed set of owned results: integer/float
scalars, booleans, strings, `Resource`, `Entity`, `WindowHandle`, `Image`, and
string arrays. This follows the existing GPUI app port's defensive boundary:
the current compiler cannot prove lifetime provenance for arbitrary callback
result aggregates. Other sibling result types can be retained in a Resource.
This is a documented representation restriction, not a claim that unrestricted
Rust generic/lifetime behavior has been implemented by the V compiler.

## Native and sibling adapters

`NativeApi` supplies VisualTestPlatform, TestDispatcher, executors, timers,
monotonic time, TextSystem, assets, fake HTTP, clipboard, and capability queries.
`AppApi` supplies the sibling GPUI application's window/entity/global primitives,
keystroke parsing, event dispatch, and texture rendering. Default adapters fail
explicitly. Concrete native objects and leased values are retained through
Resources, so adapters must preserve identity and mutable state rather than
returning detached copies. Pair each successful window/entity/global lease with
its completion operation; completion consumes the leased owner. A native
background scheduler must honor its thread-affinity/transfer contract.

Raw function fields are private. The `native_api`, `app_api`, static-release,
and static-dispatch factories are explicit unsafe native boundaries: every
function pointer must be named or noncapturing, with retained state stored in
owned Resources. `resource(Payload)` is also unsafe; its concrete value must own
everything it retains and must not contain borrowed local references. The
upstream compiler currently accepts an interface-erased reference to local
storage. The compile-only reproducer is preserved under
`visualtestcontext/compiler_limitations/interface_lifetime.v.txt`; it is never
executed. Safe callers must acknowledge and satisfy that obligation before
constructing a custom native payload. The remaining private unsafe operations
implement checked interior mutation and release uniquely owned temporary
strings after their final use; they do not admit borrowed native captures.

These adapters make the translated module compile and execute deterministic
behavior tests on Linux. They do not claim to provide macOS compositor or Metal
rendering on that host.

## Validation

Seven behavior groups exercise seed parsing, shared state and release counts,
off-screen options and root callbacks, screenshot success and failure, entity
reservation/insertion, mutable lease restoration, Unicode input and mouse order,
error-path parking, clipboard transfer, owned future completion/cancellation,
timeout boundary and predicate ordering, retained contexts, and the 32 ms
animation wait. Native resource counters verify cleanup and cancellation.

Imported negative fixtures reject moved-future reuse, a borrowed text-system
reference escaping its context, and custom payload construction without an
explicit unsafe block. The positive fixture demonstrates shared AppCell updates,
released dynamic borrows, owned future execution, borrowed payload access, and
weak expiration. The full batch gate builds every production declaration, runs
behavior and positive fixtures with AddressSanitizer/UndefinedBehaviorSanitizer,
and matches each negative fixture's actual source diagnostic.

The compiler is unmodified upstream V 0.5.3 at
`e34fe25f53d38cdd1174b562bc70da33b4e2824b`, through `v3_ownership`, with
`-ownership -nocache -cc gcc -gc none -no-skip-unused`. The validator records
fresh results and hashes all inputs. LeakSanitizer is disabled for runtime-level
allocations; explicit native release assertions cover the retained owners.
A separate `cleanup_test.v` gate uses `-d track_heap` to measure AppCell
construction, shared updates, strong-owner release, and final weak-owner release.
Every measured scope must allocate and return to zero tracked allocations, and
the native payload must release exactly once. The same checks run under
ASan/UBSan. This is focused evidence for the translated AppCell owner, not a
claim that the surrounding native runtime has no allocations or leaks.
