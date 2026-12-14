module profileractions

// Source comments: crates/gpui/src/profiler/actions.rs @ 1ee5d079e0c70319134f3579db345be210b808bb
// L59: This keeps more calls on the fast path by only tracking
// L60: problematic polls
// L89: Actions are ran only on the foreground executor and therefore
// L90: sequentially _except_ in tests where they can run concurrently.
// L91:
// L92: When ran sequentially self.running will always be Some. When ran
// L93: concurrently that is no longer true. But that is fine, we do not
// L94: need to track action timings in tests.
// L148: UNSTABLE only for use in the profiler and zed-reliability
// L178: The profiler is careful to never block when the lock is held, therefore a
// L179: spinlock is optimal.
