// SPDX-License-Identifier: Apache-2.0
module pathcore

// Original production commentary, retained verbatim.
//! Relative path types for deltadb.
//!
//! Provides [`RelPath`] and [`RelPathBuf`] — path types that are guaranteed to be
//! relative, normalized, and valid unicode. Internally stored in POSIX (`/`-delimited)
//! format regardless of host platform.
//!
//! Adapted from Zed's `util::rel_path` module.
// Safety: bytes are valid WTF-8 sequence.
// There is no parent above a root, so discard the attempt.
// This part contains the methods adopted from the std lib
// to make the pub api of `PathStyle` compatible with `Path`
/// Collects `components` into a `PathBuf`, replacing std's
/// `impl<P: AsRef<Path>> FromIterator<P> for PathBuf` (which is implemented
/// in terms of `PathBuf::push`) with a [`PathStyle`]-aware version.
///
/// Unlike std's implementation, this appends each component's raw `OsStr`
/// rather than pushing it as a standalone path. That distinction matters for
/// Windows verbatim paths: `\\?\C:\a/b` has a single `Normal("a/b")`
/// component, std lib is buggy here (rust-lang/rust#164467)
