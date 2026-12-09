# Watch channel (rank 920)

The port retains a single shared allocation with `sync.arc.Arc`, a reader/writer
lock, one consuming sender, independently versioned receiver clones, and owning
wakers. Sends replace the owned value, wrap the version, detach and wake pending
waiters; sending without receivers still replaces the value and returns the
source error. Sender destruction closes the channel and wakes waiters. A final
unseen publication wins over closed status. Constant receivers remain open.

`Changed` owns its pending registration and retains its receiver cursor/state. Repeated
polls replace the prior registration; cancellation unregisters it. A write lock
implements Rust's upgradable-read critical section atomically. `ReadGuard`
retains state, marks the current version as seen and holds a read lock until
its destructor; its returned reference is tied to the guard. Scoped unsafe
mutability only occurs under the corresponding lock.

V has no Rust Future/Pin executor ABI. `poll` is the complete translated state
machine. `recv` uses a typed `Executor` wait/waker boundary: an application
implementation must park/reschedule its task and retain early wakeups. Wakers
must schedule work, not synchronously block waiting for the same channel.
The snapshot sibling implementation is intentionally not claimed or stubbed.

Current-compiler lifetime adaptation: returned generic guard/future loans were
not enforced even with explicit named lifetimes, and a cleanup was omitted for
a guard reached after explicit destruction of another receiver. The port therefore
retains Arc state and a shared per-receiver cursor in each guard/future. Receiver
clones still get independent cursor values. An atomic lease rejects overlapping
mutable operations at runtime. Moving/dropping the original receiver or returning
a guard/future is now safe; these are positive retention controls, not alleged
compile-time rejections. A reference from `ReadGuard.get` cannot escape its guard.

Use `Receiver.read` for scoped callbacks, or explicitly `defer { guard.drop() }`
for returned guards on this compiler. Internal `recv` explicitly releases both
future and read guard; destructors are idempotent. The port's lifetime extension
is safe shared ownership, not a claim of Rust's exact static borrowing rules.

The final-payload regression also found omitted automatic destruction for
channel tuple owners declared in a nested block. `scoped_channel` provides an
explicitly released callback form; callers keeping the tuple should defer both
Sender.drop and Receiver.drop as well as guard/future drops. A non-generic shared
StateOwner dispatches the matching typed state destructor and frees its stable
allocation. The resource-count test verifies replacement and final release.
These workarounds are part of the public adapter contract for this compiler.

Wakers take captures as an explicit owned context:
`new_waker(context, callback fn (&T))`. The callback must be a non-capturing
function; all captured resources belong in the context. Every Waker clone and
pending registration retains the same context, and its matching typed
destructor runs once after the final owner releases it. This avoids the current
compiler's missing destruction of implicit function-closure captures. Explicitly
defer Waker.drop when retaining a Waker; `recv` does so internally.

Send and sender destruction explicitly destroy their temporary wake snapshots
and sorted ID arrays after invoking the detached waiters. A final-capture
counter checks release after publication, sender closure, cancellation and
replacement of a pending registration, including when the original Waker has
already been released. Sanitizer checks accompany these deterministic resource
counts; leak detection remains disabled in the compiler gate.
