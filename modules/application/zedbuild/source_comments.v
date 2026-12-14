// SPDX-License-Identifier: GPL-3.0-or-later
// Original pinned Rust production comments; V details are beside translated logic.
module zedbuild

// Source line 7
// // Add rpaths for libraries that webrtc-sys dlopens at runtime.

// Source line 8
// // This is mostly required for hosts with non-standard SO installation

// Source line 9
// // locations such as NixOS.

// Source line 31
// // Seems to be required to enable Swift concurrency

// Source line 34
// // Register exported Objective-C selectors, protocols, etc

// Source line 40
// // Populate git sha environment variable if git is available

// Source line 49
// // In deterministic build environments such as Nix, we inject the commit sha into the build script.

// Source line 77
// // This is currently the best way to make `cargo build ...`'s build script

// Source line 78
// // to print something to stdout without extra verbosity.

// Source line 85
// // todo(windows): This is to avoid stack overflow. Remove it when solved.

// Source line 103
// // TODO: Switch back to the stable channel once Microsoft finally decides to publish v1.26

// Source line 254
// // name should match include_bytes! call in src/zed.rs
