// SPDX-License-Identifier: GPL-3.0-or-later
module zedapp

// Complete indexed production comment ledger for crates/zed/src/zed.rs.
// Ownership, native-boundary and continuation adaptations also accompany V logic.

// zed.rs:124
// /// Hides the application window.

// zed.rs:126
// /// Hides all other application windows.

// zed.rs:128
// /// Minimizes the current window.

// zed.rs:130
// /// Opens the default settings file.

// zed.rs:132
// /// Opens project-specific settings file.

// zed.rs:134
// /// Opens the tasks panel.

// zed.rs:136
// /// Opens debug tasks configuration.

// zed.rs:138
// /// Shows the default semantic token rules (read-only).

// zed.rs:140
// /// Shows all hidden windows.

// zed.rs:142
// /// Toggles fullscreen mode.

// zed.rs:144
// /// Zooms the window.

// zed.rs:146
// /// Triggers a test panic for debugging.

// zed.rs:148
// /// Triggers a hard crash for debugging.

// zed.rs:156
// /// Opens a prompt to enter a URL to open.

// zed.rs:158
// /// Dumps the current accessibility tree (the last update sent to the

// zed.rs:159
// /// platform adapter) to a new buffer as JSON, for debugging what is

// zed.rs:160
// /// exposed to assistive technology.

// zed.rs:162
// /// Copies the current accessibility tree to the clipboard as JSON,

// zed.rs:163
// /// without opening a buffer. See [`DumpAccessibilityTree`].

// zed.rs:168
// /// Serializes the window's most recent accessibility tree to JSON for the

// zed.rs:169
// /// `dev: dump/copy accessibility tree` actions, falling back to a friendly

// zed.rs:170
// /// placeholder when no tree has been built yet.

// zed.rs:184
// /// Show an error on the workspace level.

// zed.rs:220
// // When Zed logs to stdout rather than the log file, avoid registering

// zed.rs:221
// // handlers for both `OpenLog` and `RevealLogInFileManager`, as the log file

// zed.rs:222
// // does not exist in that scenario and these actions would error.

// zed.rs:377
// // this shouldn't fail since decode is checked in build.rs

// zed.rs:400
// // Zed draws its own titlebar and moves the window via [`Window::start_window_move`],

// zed.rs:401
// // so on macOS AppKit should not own titlebar dragging. This avoids the titlebar

// zed.rs:402
// // click delay from AppKit's drag disambiguation (first observed on macOS 27) while

// zed.rs:403
// // keeping the window movable and the Window-menu tiling items enabled. No-op on

// zed.rs:404
// // other platforms.

// zed.rs:429
// // A 1.92 regression causes unused-assignment to trigger on this variable.

// zed.rs:493
// // We'll handle closing asynchronously

// zed.rs:646
// // Keep these last so they stay leftmost and can change without moving the other items.

// zed.rs:893
// // Register the actions that are shared between `assistant` and `assistant2`.

// zed.rs:894
// //

// zed.rs:895
// // We need to do this here instead of within the individual `init`

// zed.rs:896
// // functions so that we only register the actions once.

// zed.rs:897
// //

// zed.rs:898
// // Once we ship `assistant2` we can push this back down into `agent::agent_panel::init`.

// zed.rs:927
// // In a collab session the report buffer is visible to other

// zed.rs:928
// // participants, so attribute the data to this user's machine.

// zed.rs:1059
// // Parse and validate the URL to ensure it's properly formatted

// zed.rs:1062
// // Use the parsed URL's string representation which is properly escaped

// zed.rs:1126
// // You need existing remote connection to open it this way

// zed.rs:1707
// // Don't open about window twice

// zed.rs:1779
// // If multiple windows have unsaved changes, and need a save prompt,

// zed.rs:1780
// // prompt in the active window before switching to a different window.

// zed.rs:1947
// // Local settings errors are displayed by the projects

// zed.rs:2061
// // Force the native window chrome (border + titlebar) to match the selected theme.

// zed.rs:2062
// // `System` follows the OS (no override); any other theme forces its appearance, so a

// zed.rs:2063
// // dark theme doesn't render a light window border when the system is in light mode.

// zed.rs:2096
// /// Starts watching `~/.config/zed/AGENTS.md` (or the platform equivalent) and

// zed.rs:2097
// /// surfaces any read errors using the same notification UI as settings errors.

// zed.rs:2098
// ///

// zed.rs:2099
// /// The file itself is loaded into [`agent_settings::UserAgentsMd`] for inclusion

// zed.rs:2100
// /// in prompts.

// zed.rs:2349
// // On Windows, this is set in the `update_jump_list` method of the `HistoryManager`.

// zed.rs:2355
// // todo: nicer api here?

// zed.rs:2394
// /// Namespaces of actions that are part of an AI feature. When the user opts out

// zed.rs:2395
// /// of AI via the `disable_ai` setting, bindings to these actions are dropped so

// zed.rs:2396
// /// that lower-precedence editor defaults (e.g. `editor::NewlineBelow` for

// zed.rs:2397
// /// `ctrl-enter`) can fire instead of being shadowed by an action whose handler

// zed.rs:2398
// /// silently no-ops.

// zed.rs:2425
// /// Populates a freshly opened window according to the `on_new_window` setting.

// zed.rs:2426
// ///

// zed.rs:2427
// /// For `EmptyTab` this opens an empty buffer. For `Launchpad` the window is left

// zed.rs:2428
// /// without any items so the pane falls back to displaying the Launchpad.

// zed.rs:2437
// // Create buffer synchronously to avoid flicker

// zed.rs:2523
// // Kept harmless on purpose: tasks with the `create_worktree` hook run automatically

// zed.rs:2524
// // when a worktree is created, so the example must be safe to save unedited.

// zed.rs:2548
// // Skip insertion if the file already mentions the hook (even in a comment,

// zed.rs:2549
// // like the seeded template's example — uncommenting it beats duplicating it).

// zed.rs:2550
// // `create_git_worktree` is a serde alias for the same hook.

// zed.rs:2598
// // Check if the file actually exists on disk (even if it's excluded from worktree)

// zed.rs:2753
// // Set up a dedicated worktree for settings, since

// zed.rs:2754
// // otherwise we're dropping and re-starting LSP servers

// zed.rs:2755
// // for each file inside on every settings file

// zed.rs:2756
// // close/open

// zed.rs:2758
// // TODO: Do note that all other external files (e.g.

// zed.rs:2759
// // drag and drop from OS) still have their worktrees

// zed.rs:2760
// // released on file close, causing LSP servers'

// zed.rs:2761
// // restarts.

// zed.rs:2784
// /// Eagerly loads the active theme and icon theme based on the selections in the

// zed.rs:2785
// /// theme settings.

// zed.rs:2786
// ///

// zed.rs:2787
// /// This fast path exists to load these themes as soon as possible so the user

// zed.rs:2788
// /// doesn't see the default themes while waiting on extensions to load.
