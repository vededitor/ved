// SPDX-License-Identifier: GPL-3.0-or-later
module sandboxsettingspage

// Original production commentary; executable translations live beside this file.
// Rust source line 23
// // Sandbox permissions are a user-level setting; they aren't configurable
// Rust source line 24
// // per-project, so always operate against the global value here.
// Rust source line 28
// // Read the list values from the raw user settings content rather than the
// Rust source line 29
// // compiled `AgentSettings`. The compiled `write_paths` are lexically
// Rust source line 30
// // normalized (see `compile_sandbox_permissions`), so editing or removing a
// Rust source line 31
// // row by the normalized value would fail to match the literal entry stored
// Rust source line 32
// // in settings.json and silently leave the permission in place.
// Rust source line 80
// // Wrap in a row so the button shrinks to its content width instead
// Rust source line 81
// // of stretching across the settings page.
// Rust source line 383
// /// The literal host and write-path lists as stored in user settings.json. These
// Rust source line 384
// /// are the exact strings/paths that edits and removals must match against.
// Rust source line 396
// // Display and match on the requested path of each entry (the literal a
// Rust source line 397
// // hand-edit types); Zed-written "allow always" grants also carry a resolved
// Rust source line 398
// // canonical, but the settings row still keys off the requested path.
// Rust source line 413
// /// Validate and canonicalize a user-provided domain, returning either the
// Rust source line 414
// /// canonical form to persist or a domain-friendly error to surface.
// Rust source line 451
// // The UI presents an "enabled" switch, but the stored setting is the
// Rust source line 452
// // inverse (`allow_unsandboxed`).
// Rust source line 505
// /// Insert a hand-authored write-path entry (no resolved canonical) into the
// Rust source line 506
// /// settings list as a minimal subtree, mirroring `util::paths::insert_subtree`
// Rust source line 507
// /// but over [`settings::GrantedWritePathContent`] keyed on the requested path.
// Rust source line 520
// // Normalize away `.`/`..` so the stored entry matches the form the runtime
// Rust source line 521
// // uses for coverage checks (see `compile_sandbox_permissions`) and the form
// Rust source line 522
// // persisted by the in-thread "Allow always" grant. A hand-authored entry
// Rust source line 523
// // records no resolved canonical, so enforcement resolves it fresh (see
// Rust source line 524
// // `granted_write_path_to_location`).
