module gitstatus

// Exact production comments retained from crates/git/src/status.rs.
// Rust line 107
// /// Generate a FileStatus Code from a byte pair, as described in
// Rust line 108
// /// https://git-scm.com/docs/git-status#_output
// Rust line 109
// ///
// Rust line 110
// /// NOTE: That instead of '', we use ' ' to denote no change
// Rust line 447
// // The git status output includes untracked directories as well as untracked files.
// Rust line 448
// // We do our own processing to compute the "summary" status of each directory,
// Rust line 449
// // so just skip any directories in the output, since they'll otherwise interfere
// Rust line 450
// // with our handling of nested repositories.
// Rust line 456
// // git-status outputs `/`-delimited repo paths, even on Windows.
// Rust line 462
// // When a file exists in HEAD, is deleted in the index, and exists again in the working copy,
// Rust line 463
// // git produces two lines for it, one reading `D ` (deleted in index, unmodified in working copy)
// Rust line 464
// // and the other reading `??` (untracked). Merge these two into the equivalent of `DA`.
// Rust line 581
// /// Parses the output of `git diff --numstat` where output looks like:
// Rust line 582
// ///
// Rust line 583
// /// ```text
// Rust line 584
// /// 24   12   dir/file.txt
// Rust line 585
// /// ```
