// SPDX-License-Identifier: GPL-3.0-or-later
module pathcomponents

// Original production comments retain the upstream state-machine rationale.

// Rust source line 1
//! Path component parsing adapted from the Rust standard library

// Rust source line 2
//! (`std::path::Components` in rust-lang/rust's `library/std/src/path.rs`,

// Rust source line 3
//! revision 315ecf4a9).

// Rust source line 4
//!

// Rust source line 5
//! The code is largely a copy of upstream; the only notable changes are

// Rust source line 6
//! `PathStyle`-related: the `cfg(windows)`/`cfg(unix)` branches are replaced

// Rust source line 7
//! with runtime checks on [`PathStyle`], and helpers that `std` defines as

// Rust source line 8
//! private inherent methods on `Prefix` live in the local [`PrefixExt`] trait.

// Rust source line 62
// Iterate through `iter` while it matches `prefix`; return `None` if `prefix`

// Rust source line 63
// is not a prefix of `iter`, otherwise return `Some(iter_after_prefix)` giving

// Rust source line 64
// `iter` after having exhausted `prefix`.

// Rust source line 85
// c:

// Rust source line 86
// / or . or nothing

// Rust source line 87
// foo/bar/baz

// Rust source line 92
/// The prefix as an unparsed `OsStr` slice.

// Rust source line 95
/// The parsed prefix data.

// Rust source line 108
/// A Windows path prefix, e.g., `C:` or `\\server\share`.

// Rust source line 109
///

// Rust source line 110
/// There is a large variety of prefix types, see [`Prefix`]'s documentation

// Rust source line 111
/// for more.

// Rust source line 112
///

// Rust source line 113
/// Does not occur on Unix.

// Rust source line 116
/// The root directory component, appears after any prefix and before anything else.

// Rust source line 117
///

// Rust source line 118
/// It represents a separator that designates that a path starts from root.

// Rust source line 121
/// A reference to the current directory, i.e., `.`.

// Rust source line 124
/// A reference to the parent directory, i.e., `..`.

// Rust source line 127
/// A normal component, e.g., `a` and `b` in `a/b`.

// Rust source line 128
///

// Rust source line 129
/// This variant is the most common one, it represents references to files

// Rust source line 130
/// or directories.

// Rust source line 150
// The path left to parse components from

// Rust source line 153
// The prefix as it was originally parsed, if any

// Rust source line 156
// true if path *physically* has a root separator; for most Windows

// Rust source line 157
// prefixes, it may have a "logical" root separator for the purposes of

// Rust source line 158
// normalization, e.g., \\server\share == \\server\share\.

// Rust source line 161
// The iterator is double-ended, and these two states keep track of what has

// Rust source line 162
// been produced from either end

// Rust source line 176
// use a platform-specific initial state to avoid one turn of

// Rust source line 177
// the state-machine when the platform doesn't have a Prefix.

// Rust source line 295
// . components are normalized away, except at

// Rust source line 296
// the beginning of a path, which is treated

// Rust source line 297
// separately via `include_cur_dir`

// Rust source line 312
// SAFETY: `comp` is a valid substring, since it is split on a separator.

// Rust source line 328
// SAFETY: `comp` is a valid substring, since it is split on a separator.

// Rust source line 363
// most likely case first

// Rust source line 466
// basic workhorse for splitting stem and extension

// Rust source line 472
// The unsafety here stems from converting between &OsStr and &[u8]

// Rust source line 473
// and back. This is safe to do because (1) we only look at ASCII

// Rust source line 474
// contents of the encoding and (2) new &OsStr values are produced

// Rust source line 475
// only from ASCII-bounded slices of existing &OsStr values.

// Rust source line 498
// in general, a separator is needed if the rightmost byte is not a separator

// Rust source line 505
// in the special case of `C:` on Windows, do *not* add a separator

// Rust source line 517
// absolute `path` replaces `self`

// Rust source line 521
// verbatim paths need . and .. removed

// Rust source line 561
// `path` has a root but no prefix, e.g., `\windows` (Windows only)

// Rust source line 569
// `path` is a pure relative path
