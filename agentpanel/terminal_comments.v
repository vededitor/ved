// SPDX-License-Identifier: GPL-3.0-or-later
module agentpanel

// Exact source comments for the terminal translation.

// agent_panel.rs:2180
// // The spawn is async, so the panel keeps its current base view until

// agent_panel.rs:2181
// // the terminal lands. Marking the spawn as pending stops

// agent_panel.rs:2182
// // `ensure_thread_initialized` from treating a still-uninitialized panel

// agent_panel.rs:2183
// // as empty and spawning a second, "initial" terminal on activation.

// agent_panel.rs:2243
// // A real shell ties the spawn's timing to the host, so a test that needs

// agent_panel.rs:2244
// // to observe the panel mid-spawn installs a gate and gets a display-only

// agent_panel.rs:2245
// // terminal when it releases it.

// agent_panel.rs:2288
// // Fall back to the timeout so the init command is still delivered if

// agent_panel.rs:2289
// // the shell never echoes the marker.

// agent_panel.rs:2315
// // CR, not "\r\n": "\r\n" puts PowerShell into continuation

// agent_panel.rs:2316
// // mode (same convention as the activation-script writes in

// agent_panel.rs:2317
// // `TerminalBuilder::new`).

// agent_panel.rs:2351
// // Listen on the underlying `Terminal` entity for shell-driven metadata

// agent_panel.rs:2352
// // changes and bell.

// agent_panel.rs:3073
// // Reuse the workspace-based helper so behavior matches the regular

// agent_panel.rs:3074
// // terminal panel (e.g. `WorkingDirectory::FirstProjectDirectory` falling

// agent_panel.rs:3075
// // back to a file's parent directory when the worktree root is a file).
