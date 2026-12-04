// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainerclient

// Exact production comment tokens from the pinned Rust source.

// Rust dev_container/src/lib.rs:67
/// Converts a string to a safe environment variable name.

// Rust dev_container/src/lib.rs:68
///

// Rust dev_container/src/lib.rs:69
/// Mirrors the CLI's `getSafeId` in `containerFeatures.ts`:

// Rust dev_container/src/lib.rs:70
/// replaces non-alphanumeric/underscore characters with `_`, replaces a

// Rust dev_container/src/lib.rs:71
/// leading sequence of digits/underscores with a single `_`, and uppercases.

// Rust dev_container/src/lib.rs:137
// `localEnv` is resolved from this map alone. Layer the project environment over

// Rust dev_container/src/lib.rs:138
//  Zed's process environment, so variables stay available when the project

// Rust dev_container/src/lib.rs:139
//  environment is partial or missing.

// Rust dev_container/src/lib.rs:1431
// Different repositories surface "default: 'true'" or "default: true",

// Rust dev_container/src/lib.rs:1432
// so we need to be flexible in deserializing

// Rust dev_container/src/lib.rs:1464
// If not string, must be boolean
