// SPDX-License-Identifier: Apache-2.0
module zlogfilter

// Original production comment inventory; corresponding logic is in filter.v.

// Rust line 16
/// The maximum log level of verbosity that is enabled by default.

// Rust line 17
/// All messages more verbose than this level will be discarded

// Rust line 18
/// by default unless specially configured.

// Rust line 19
///

// Rust line 20
/// This is used instead of the `log::max_level` as we need to tell the `log`

// Rust line 21
/// crate that the max level is everything, so that we can dynamically enable

// Rust line 22
/// logs that are more verbose than this level without the `log` crate throwing

// Rust line 23
/// them away before we see them

// Rust line 26
/// A cache of the true maximum log level that _could_ be printed. This is based

// Rust line 27
/// on the maximally verbose level that is configured by the user, and is used

// Rust line 28
/// to filter out logs more verbose than any configured level.

// Rust line 29
///

// Rust line 30
/// E.g. if `LEVEL_ENABLED_MAX_STATIC `is 'info' but a user has configured some

// Rust line 31
/// scope to print at a `debug` level, then this will be `debug`, and all

// Rust line 32
/// `trace` logs will be discarded.

// Rust line 33
/// Therefore, it should always be `>= LEVEL_ENABLED_MAX_STATIC`

// Rust line 34
// PERF: this doesn't need to be an atomic, we don't actually care about race conditions here

// Rust line 42
// usvg and its CSS parser print a lot of warnings on rendering an SVG with

// Rust line 43
// partial errors, which can happen a lot with the SVG preview.

// Rust line 67
// TODO: is_always_allowed_level that checks against LEVEL_ENABLED_MIN_CONFIG

// Rust line 69
// [FAST PATH]

// Rust line 70
// if the message is above the maximum enabled log level

// Rust line 71
// (where error < warn < info etc) then disable without checking

// Rust line 72
// scope map

// Rust line 82
// if no scopes are enabled, return false because it's not <= LEVEL_ENABLED_MAX_STATIC
