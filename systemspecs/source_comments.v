// SPDX-License-Identifier: GPL-3.0-or-later
module systemspecs

// Original production comment tokens retained for source auditing.
// Rust source line 13
/// Copies system specifications to the clipboard for bug reports.
// Rust source line 286
/// Returns value of `ZED_BUNDLE_TYPE` set at compiletime or else at runtime.
// Rust source line 287
///
// Rust source line 288
/// The compiletime value is used by flatpak since it doesn't seem to have a way to provide a
// Rust source line 289
/// runtime environment variable.
// Rust source line 290
///
// Rust source line 291
/// The runtime value is used by snap since the Zed snaps use release binaries directly, and so
// Rust source line 292
/// cannot have this baked in.
