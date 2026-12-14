// SPDX-License-Identifier: GPL-3.0-or-later
module linuxdispatcher

// Source comment ledger (exact Rust wording).
// Rust source line 66: // The dispatcher owning the sender is gone; timers already
// Rust source line 67: // scheduled would run tasks nothing can observe.
// Rust source line 123: // NOTE: Runnable may wrap a Future that is !Send.
// Rust source line 124: //
// Rust source line 125: // This is usually safe because we only poll it on the main thread.
// Rust source line 126: // However if the send fails, we know that:
// Rust source line 127: // 1. main_receiver has been dropped (which implies the app is shutting down)
// Rust source line 128: // 2. we are on a background thread.
// Rust source line 129: // It is not safe to drop something !Send on the wrong thread, and
// Rust source line 130: // the app will exit soon anyway, so we must forget the runnable.
// Rust source line 137: // The timer thread has shut down. Dropping a scheduled runnable cancels its task
// Rust source line 138: // and makes the next poll of any awaiter panic. Leaking leaves the task pending,
// Rust source line 139: // which is acceptable during shutdown.
// Rust source line 146: // SAFETY: always safe to call
// Rust source line 152: // SAFETY: all sched_param members are valid when initialized to zero.
// Rust source line 156: // SAFETY: sched_param is a valid initialized structure
// Rust source line 283: // Re-notify the ping source so we can try again.
