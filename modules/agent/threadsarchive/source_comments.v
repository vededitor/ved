// SPDX-License-Identifier: GPL-3.0-or-later
module threadsarchive

// Original source comments retained verbatim with their pinned Rust locations.
// Rust line 274
// If we're filtering to archived threads but none remain (e.g. the
// Rust line 275
// user just deleted the last one), fall back to showing all threads
// Rust line 276
// so they aren't stranded with an empty list and a disabled toggle.
// Rust line 307
// If title didn't match, also try matching the project name
// Rust line 308
// (the basename of any of the thread's worktree paths), so
// Rust line 309
// typing a project name surfaces its threads here too.
// Rust line 1764
// The current workspace's group stays under "Recent Projects", as on `main`, so a newer member of it can still be chosen.
