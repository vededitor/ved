// SPDX-License-Identifier: GPL-3.0-or-later
// Exact comment ledger for pinned Rust eslint.rs; executable V comments are adapted inline.
module eslintadapter

// Rust source line 268
// We enable this, but without also configuring code_actions_on_format

// Rust source line 269
// in the Zed configuration, it doesn't have an effect.

// Rust source line 390
// vscode-eslint 3.x already discovers config files and chooses a working

// Rust source line 391
// directory from the active file on its own. Zed only overrides settings

// Rust source line 392
// for the two cases where leaving everything unset is known to be wrong:

// Rust source line 393
//

// Rust source line 394
// - ESLint 8.21-8.56 flat config still needs experimental.useFlatConfig.

// Rust source line 395
// - ESLint 9.x legacy config needs useFlatConfig = false.

// Rust source line 396
//

// Rust source line 397
// All other cases should defer to the server's own defaults and discovery.

// Rust source line 436
/// On Windows, converts Unix-style separators (/) to Windows-style (\).

// Rust source line 437
/// On Unix, returns the path unchanged

