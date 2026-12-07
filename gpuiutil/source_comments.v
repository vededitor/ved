module gpuiutil

// Original logic/API comments with source locations.

// Source line 1
// FluentBuilder

// Source line 2
// pub use gpui_util::{FutureExt, Timeout, arc_cow::ArcCow};

// Source line 98
// Scoop can be installed to a custom location; $SCOOP points at the

// Source line 99
// scoop root in that case and defaults to %USERPROFILE%\scoop otherwise.

// Source line 159
// This is bit magic equivalent to: b < 128 || b >= 192

// Source line 169
/// The bits of `value` with the sign of zero normalised away.

// Source line 170
///

// Source line 171
/// `PartialEq` for `f32` treats `0.0` and `-0.0` as equal, so a hash built on

// Source line 172
/// `to_bits` has to collapse them as well or equal keys land in different buckets.

// Source line 221
/// Expands to an immediately-invoked function expression. Good for using the ? operator

// Source line 222
/// in functions which do not return an Option or Result.

// Source line 223
///

// Source line 224
/// Accepts a normal block, an async block, or an async move block.

// Source line 241
/// Like [`ResultExt::log_err`], but uses `{:?}` formatting so `anyhow::Error` values emit their

// Source line 242
/// full backtrace. Reach for this only when a backtrace is genuinely wanted — most call sites

// Source line 243
/// should stick with `log_err` / `warn_on_err`, whose output is a single chained error message.

// Source line 247
/// Assert that this result should never be an error in development or tests.

// Source line 327
// In this codebase all crates reside in a `crates` directory,

// Source line 328
// so discard the prefix up to that segment to find the crate name

// Source line 361
// Forces `{:?}` formatting through a `Display`-bounded logging helper so `anyhow::Error` emits a

// Source line 362
// backtrace instead of the single-line chained message produced by its `Display`/`{:#}` forms.

// Source line 388
/// `{:?}`-formatting companion to [`TryFutureExt`]; emits a backtrace for `anyhow::Error`. Prefer

// Source line 389
/// [`TryFutureExt`] unless a backtrace is genuinely wanted.

// Source line 545
/// Drop without running the deferred function.

// Source line 559
/// Run the given function when the returned value is dropped (unless it's cancelled).

// Source line 584
// TypeId should only hash its first 8 bytes

// Source line 631
// When limit is near to items.len() it may be more efficient to sort the whole list and

// Source line 632
// truncate, rather than always doing selection first as is done below. It's hard to analyze

// Source line 633
// where the threshold for this should be since the quickselect style algorithm used by

// Source line 634
// `select_nth_unstable_by` makes the prefix partially sorted, and so its work is not wasted -

// Source line 635
// the expected number of comparisons needed by `sort_by` is less than it is for some arbitrary

// Source line 636
// unsorted input.
