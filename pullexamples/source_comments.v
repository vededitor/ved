// SPDX-License-Identifier: GPL-3.0-or-later
// Original production comments with pinned Rust source line numbers.
module pullexamples

// Rust line 26
// /// Minimum Zed version for filtering captured examples.
// Rust line 27
// /// For example, `MinCaptureVersion { major: 0, minor: 224, patch: 1 }` means only pull
// Rust line 28
// /// examples where `zed_version >= 0.224.1`. The `major` component is required because Zed
// Rust line 29
// /// moved from the `0.<minor>.<patch>` scheme to `1.<minor>.<patch>`; comparing on `minor`
// Rust line 30
// /// alone would exclude all `1.*` versions (whose `minor` resets to small values).
// Rust line 46
// /// Parse an input token of the form `captured-after:{timestamp}`.
// Rust line 51
// /// Parse an input token of the form `accepted-after:{timestamp}`.
// Rust line 56
// /// Parse an input token of the form `rejected-after:{timestamp}`.
// Rust line 67
// /// Parse an input token of the form `requested-after:{timestamp}`.
// Rust line 72
// /// Parse an input token of the form `settled-after:{timestamp}`.
// Rust line 77
// /// Parse an input token of the form `rated-after:{timestamp}`, `rated-positive-after:{timestamp}`,
// Rust line 78
// /// or `rated-negative-after:{timestamp}`.
// Rust line 79
// /// Returns `(timestamp, Option<EditPredictionRating>)` where `None` means all ratings.
// Rust line 1954
// // todo: why no cursor?
