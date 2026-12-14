// SPDX-License-Identifier: GPL-3.0-or-later
// Original production comments from pinned Zed cursor_animation.rs.
module cursoranimation

// Rust source line 1
// Cursor animation physics adapted from vscode-neovide-cursor:

// Rust source line 2
// https://github.com/LengineerC/vscode-neovide-cursor

// Rust source line 3
//

// Rust source line 4
// Copyright (c) 2025 LengineerC

// Rust source line 5
// Licensed under the MIT License:

// Rust source line 6
// https://github.com/LengineerC/vscode-neovide-cursor/blob/main/LICENSE

// Rust source line 352
// Mouse selection begins with a fresh pending selection id. Seed that id from an

// Rust source line 353
// independent snapshot of the previous newest cursor's geometry and velocity. The

// Rust source line 354
// snapshot survives selection replacement and visibility filtering, so click animation

// Rust source line 355
// does not depend on whether a render-time SelectionLayout happens to compare equal to

// Rust source line 356
// the pending selection.
