# GPUI executor (#582)

The translation retains background/foreground/sendable executor handles,
realtime routing, zero-duration timer optimization, test clocks and CPU
configuration, app-nap ownership, idle scheduling, task error logging and
scoped cancellation/join behavior. Arc handles share the underlying scheduler
and dispatcher. Foreground access checks thread affinity at runtime; V does not
have Rust's Rc-based Send auto-trait exclusion.

The source's callbacks are explicit V owners. Test foreground scheduling retains
a Weak scheduler and the test session id, upgrades for each dispatch and drops
work when the scheduler is gone. Idle callbacks retain the dispatcher and timeout,
increment the profiler before each poll dispatch, and omit that increment for
deterministic test schedulers. SendForegroundExecutor carries the same weak
scheduling callback and submits through the native send handle from worker threads.

SchedulerBackend, DispatcherBackend, ExecutorFactory, TaskBackend and
ScopeBackend are typed missing sibling/platform operations. NativeHandle is the
existing reference-counted owner from platformscheduler. Future and Output keep
native scheduler payloads opaque and owned across this boundary; their Rust
result type is represented by the host payload, never replaced with a fabricated
value. These bindings compile independently and require the real scheduler for
native editor integration.

Scope['a, W] owns concrete ScopedJob['a, W] payloads. W retains the actual
borrowed capture types in the compiler's ownership analysis; it is never erased
behind ScopeWork in the owning representation. A typed sum W can hold different
kinds of task. Interface payloads are rejected at scope construction because they
would erase captured borrows. Each ScopedJob and returned Scope also borrow an
explicit ScopeAnchor, the supplementary equivalent of Rust's PhantomData bound.

`scoped` / `scoped_priority` return the pending owner. `start` schedules all tasks,
`wait_scope` consumes and joins the owner, and dropping it before or after start
cancels and joins before destroying its payloads. Repeated start is harmless.
Scope creates native ScopeWork wrappers that borrow its concrete payloads; both
the payload array and wrapper array are frozen after scheduling. The host may
retain these borrowed wrapper addresses only until cancel_and_join returns.
Cleanup joins first, destroys wrappers second, then destroys captured work. A
propagated wait error follows the same cancellation path. No captured lifetime
is extended to static.

**Current upstream V construction requirement:** bind a borrowed captured-work
value and its ScopedJob to named locals before further ownership transfers, and
declare each
captured owner before/outside the scope that collects its tasks. Captured owners
must remain alive through construction, start, wait, cancellation and drop. For
example:

```v
captured := 'caller-owned capture'.clone()
payload := BorrowedWork{value: &captured}
job := gpuiexecutor.ScopedJob{work: payload, anchor: &anchor}
future := executor.scoped(&anchor, [job])
gpuiexecutor.wait_scope(future)!
```

The compiler then rejects both returning this future beyond `captured` and moving
`captured` while the scope owns its borrow, even when the independent anchor lives
longer. Upstream currently loses captured-borrow provenance for nested inline
borrowed struct literals and for iteration-local captured owners moved into an
outer scope across a loop boundary. Such owners must be declared before/outside
the scope; this translation does not claim to repair those compiler limitations. A compile-only loop reproducer is retained under `gpuiexecutor/known_limitations`;
it must never be run. These checks do not establish full equivalence to Rust's
borrow checker. The positive and negative fixtures use a real owned-string capture,
not a heap-promoted integer or only an anchor marker.

Scope.spawn becomes the consuming free function `scope_spawn(scope, job)`, which
returns a new owned node directly containing the new job and the whole prior
scope. This persistent representation preserves the loans of both newly added
and older captures; upstream loses them when an owning member array is mutated
or when prior batches are moved through array-pop temporaries. Each node shares
one private Arc of execution state. Native cancellation/join runs once, then all
nodes destroy their work and release that state. This retains dynamic task
addition and source order while replacing mutation with explicit ownership moves.
wait_scope is also free, avoiding duplicate evaluation of array arguments in
chained consuming methods. It defers the idempotent destructor for
every propagated error. The optional Weak upgrade is consumed by an owning
dispatch helper so its temporary Arc is released immediately.

BlockResult preserves completion versus timeout with owned output/pending
slots. The pending Future remains available on timeout. This representation
avoids current-V optional-owned-aggregate cleanup problems while preserving the
source's Result<Output, Future> behavior. Error logging takes an explicit caller
location from the host in place of Rust's track_caller metadata.

Tests cover route/priority selection, timer and test configuration, test-session
weak dispatch, submission from a worker, idle profiler ordering, preserved pending
futures, owned scoped work, cancel/join ordering on completion, abandonment and propagated
errors, exact release of captured Arc owners, and task detach/error routing.
Negative fixtures reject moved futures, escaped job/scope anchors, an actual
owned-string capture escaping despite a longer-lived anchor, and moving the
captured string while its scope still holds the borrow. The positive suite also
executes concrete scoped work that reads two caller-owned strings through native
wrappers retained across start, movement of the scope, and deferred polling.
