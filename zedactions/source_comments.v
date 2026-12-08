// SPDX-License-Identifier: GPL-3.0-or-later
// Pinned zed_actions derive expansion; see action_metadata.json.
module zedactions

// zed_actions/src/lib.rs:6
// If the zed binary doesn't use anything in this crate, it will be optimized away
// zed_actions/src/lib.rs:7
// and the actions won't initialize. So we just provide an empty initialization function
// zed_actions/src/lib.rs:8
// to be called from main.
// zed_actions/src/lib.rs:9
//
// zed_actions/src/lib.rs:10
// These may provide relevant context:
// zed_actions/src/lib.rs:11
// https://github.com/rust-lang/rust/issues/47384
// zed_actions/src/lib.rs:12
// https://github.com/mmastrac/rust-ctor/issues/280
// zed_actions/src/lib.rs:15
/// Opens a URL in the system's default web browser.
// zed_actions/src/lib.rs:23
/// Opens a zed:// URL within the application.
// zed_actions/src/lib.rs:31
/// Opens the keymap to either add a keybinding or change an existing one
// zed_actions/src/lib.rs:41
/// Opens the settings editor.
// zed_actions/src/lib.rs:44
/// Opens the settings JSON file.
// zed_actions/src/lib.rs:47
/// Opens project-specific settings.
// zed_actions/src/lib.rs:50
/// Opens the project tasks configuration.
// zed_actions/src/lib.rs:52
/// Opens the project tasks configuration with worktree setup guidance.
// zed_actions/src/lib.rs:54
/// Opens the default keymap file.
// zed_actions/src/lib.rs:56
/// Opens the user keymap file.
// zed_actions/src/lib.rs:59
/// Opens the keymap editor.
// zed_actions/src/lib.rs:62
/// Opens account settings.
// zed_actions/src/lib.rs:64
/// Opens server settings.
// zed_actions/src/lib.rs:66
/// Quits the application.
// zed_actions/src/lib.rs:68
/// Shows information about Zed.
// zed_actions/src/lib.rs:70
/// Opens the documentation website.
// zed_actions/src/lib.rs:72
/// Views open source licenses.
// zed_actions/src/lib.rs:74
/// Opens the Zed status page.
// zed_actions/src/lib.rs:76
/// Opens the Zed merch store.
// zed_actions/src/lib.rs:78
/// Opens the telemetry log.
// zed_actions/src/lib.rs:80
/// Opens the performance profiler.
// zed_actions/src/lib.rs:82
/// Opens the onboarding view.
// zed_actions/src/lib.rs:84
/// Shows the auto-update notification for testing.
// zed_actions/src/lib.rs:102
/// Opens the extensions management interface.
// zed_actions/src/lib.rs:107
/// Filters the extensions page down to extensions that are in the specified category.
// zed_actions/src/lib.rs:110
/// Focuses just the extension with the specified ID.
// zed_actions/src/lib.rs:115
/// Opens the ACP registry.
// zed_actions/src/lib.rs:121
/// Show call diagnostics and connection quality statistics.
// zed_actions/src/lib.rs:127
/// Decreases the font size in the editor buffer.
// zed_actions/src/lib.rs:136
/// Increases the font size in the editor buffer.
// zed_actions/src/lib.rs:145
/// Opens the settings editor at a specific path.
// zed_actions/src/lib.rs:150
/// A path to a specific setting (e.g. `theme.mode`)
// zed_actions/src/lib.rs:152
/// The settings file to select before opening `path`. When omitted, the
// zed_actions/src/lib.rs:153
/// existing settings file selection is preserved.
// zed_actions/src/lib.rs:162
/// A settings page title (e.g. `AI`).
// zed_actions/src/lib.rs:164
/// The settings file to select before opening `page`. When omitted, the
// zed_actions/src/lib.rs:165
/// existing settings file selection is preserved.
// zed_actions/src/lib.rs:170
/// `OpenSettingsAt` path of the agent skills page in the settings UI.
// zed_actions/src/lib.rs:173
/// `OpenSettingsAt` path of the agent sandbox permissions page in the settings
// zed_actions/src/lib.rs:174
/// UI.
// zed_actions/src/lib.rs:184
/// Resets the buffer font size to the default value.
// zed_actions/src/lib.rs:193
/// Decreases the font size of the user interface.
// zed_actions/src/lib.rs:202
/// Increases the font size of the user interface.
// zed_actions/src/lib.rs:211
/// Resets the UI font size to the default value.
// zed_actions/src/lib.rs:220
/// Resets all zoom levels (UI and buffer font sizes, including in the agent panel) to their default values.
// zed_actions/src/lib.rs:234
/// Moves cursor up.
// zed_actions/src/lib.rs:236
/// Moves cursor down.
// zed_actions/src/lib.rs:238
/// Reveals the current file in the system file manager.
// zed_actions/src/lib.rs:250
/// Toggles the developer inspector for debugging UI elements.
// zed_actions/src/lib.rs:252
/// Cycles the debug frame-time overlay between hidden, current
// zed_actions/src/lib.rs:253
/// frame-time, and detailed frame-time statistics.
// zed_actions/src/lib.rs:255
/// Resets the debug frame-time overlay's statistics, except for the
// zed_actions/src/lib.rs:256
/// total frame count.
// zed_actions/src/lib.rs:258
/// Opens the key context view for debugging keybindings.
// zed_actions/src/lib.rs:270
/// Simulates a disconnection from the remote server for testing purposes.
// zed_actions/src/lib.rs:271
/// This will trigger the reconnection logic.
// zed_actions/src/lib.rs:273
/// Simulates a timeout/slow connection to the remote server for testing purposes.
// zed_actions/src/lib.rs:274
/// This will cause heartbeat failures and trigger reconnection.
// zed_actions/src/lib.rs:276
/// Simulates a timeout/slow connection to the remote server for testing purposes.
// zed_actions/src/lib.rs:277
/// This will cause heartbeat failures and attempting a reconnection while having exhausted all attempts.
// zed_actions/src/lib.rs:293
/// Opens the selected file with the system's default application.
// zed_actions/src/lib.rs:300
/// Describes which ref to base a new git worktree on. The worktree is
// zed_actions/src/lib.rs:301
/// always created in a detached HEAD state; users can opt into creating
// zed_actions/src/lib.rs:302
/// a branch afterwards from the worktree itself.
// zed_actions/src/lib.rs:306
/// Create a detached worktree from the current HEAD.
// zed_actions/src/lib.rs:309
/// Create a detached worktree at the tip of an existing branch.
// zed_actions/src/lib.rs:311
/// Create a detached worktree at the tip of a remote-tracking branch.
// zed_actions/src/lib.rs:318
/// Creates a new git worktree and switches the workspace to it.
// zed_actions/src/lib.rs:319
/// Dispatched by the unified worktree picker when the user selects a "Create new worktree" entry.
// zed_actions/src/lib.rs:324
/// When this is None, Zed will randomly generate a worktree name.
// zed_actions/src/lib.rs:329
/// Switches the workspace to an existing linked worktree.
// zed_actions/src/lib.rs:330
/// Dispatched by the unified worktree picker when the user selects an existing worktree.
// zed_actions/src/lib.rs:339
/// Opens an existing worktree in a new window.
// zed_actions/src/lib.rs:340
/// Dispatched by the worktree picker's "Open in New Window" button.
// zed_actions/src/lib.rs:354
/// Checks out a different git branch.
// zed_actions/src/lib.rs:356
/// Switches to a different git branch.
// zed_actions/src/lib.rs:358
/// Selects a different repository.
// zed_actions/src/lib.rs:360
/// Create a git remote.
// zed_actions/src/lib.rs:362
/// Opens the git branch selector.
// zed_actions/src/lib.rs:365
/// Shows uncommitted changes across the project.
// zed_actions/src/lib.rs:367
/// Shows unstaged changes across the project.
// zed_actions/src/lib.rs:369
/// Shows staged changes across the project.
// zed_actions/src/lib.rs:371
/// Opens the git stash selector.
// zed_actions/src/lib.rs:373
/// Opens the git worktree selector.
// zed_actions/src/lib.rs:375
/// Creates a pull request for the current branch.
// zed_actions/src/lib.rs:387
/// Runs the action associated with a toast notification.
// zed_actions/src/lib.rs:399
/// Toggles the command palette.
// zed_actions/src/lib.rs:411
/// Opens the Project Search Picker.
// zed_actions/src/lib.rs:423
/// Toggles the project panel.
// zed_actions/src/lib.rs:425
/// Toggles focus on the project panel.
// zed_actions/src/lib.rs:436
/// Opens email client to send feedback to Zed support.
// zed_actions/src/lib.rs:438
/// Opens the bug report form.
// zed_actions/src/lib.rs:440
/// Opens the feature request form.
// zed_actions/src/lib.rs:457
/// Toggles the theme selector interface.
// zed_actions/src/lib.rs:462
/// A list of theme names to filter the theme selector down to.
// zed_actions/src/lib.rs:472
/// Toggles the icon theme selector interface.
// zed_actions/src/lib.rs:477
/// A list of icon theme names to filter the theme selector down to.
// zed_actions/src/lib.rs:485
/// Opens a new project search filtered down to the given directory.
// zed_actions/src/lib.rs:486
///
// zed_actions/src/lib.rs:487
/// An internal forwarding action: the user-facing, keybindable entry
// zed_actions/src/lib.rs:488
/// point is `project_panel::NewSearchInDirectory`, which resolves the
// zed_actions/src/lib.rs:489
/// selected directory and dispatches this action with it.
// zed_actions/src/lib.rs:499
/// Focuses on the search input field.
// zed_actions/src/lib.rs:501
/// Selects the next search match.
// zed_actions/src/lib.rs:503
/// Selects the previous search match.
// zed_actions/src/lib.rs:505
/// Toggles case-sensitive search.
// zed_actions/src/lib.rs:507
/// Toggles searching in ignored files.
// zed_actions/src/lib.rs:517
/// Opens the buffer search interface with the specified configuration.
// zed_actions/src/lib.rs:551
/// Deploys the search and replace interface.
// zed_actions/src/lib.rs:553
/// Dismisses the search bar.
// zed_actions/src/lib.rs:555
/// Focuses back on the editor.
// zed_actions/src/lib.rs:557
/// Sets the search query from the selection or word under cursor.
// zed_actions/src/lib.rs:580
/// Opens the agent settings UI.
// zed_actions/src/lib.rs:583
/// Opens the agent onboarding modal.
// zed_actions/src/lib.rs:585
/// Resets the agent onboarding state.
// zed_actions/src/lib.rs:587
/// Starts a chat conversation with the agent.
// zed_actions/src/lib.rs:589
/// Toggles the language model selector dropdown.
// zed_actions/src/lib.rs:592
/// Cycles through favorited models in the ACP model selector.
// zed_actions/src/lib.rs:594
/// Triggers re-authentication on Gemini
// zed_actions/src/lib.rs:596
/// Logs out of the current external agent
// zed_actions/src/lib.rs:598
/// Add the current selection as context for threads in the agent panel.
// zed_actions/src/lib.rs:601
/// Resets the agent panel zoom levels (agent UI and buffer font sizes).
// zed_actions/src/lib.rs:603
/// Pastes clipboard content without any formatting.
// zed_actions/src/lib.rs:608
/// Selects the agent used for new threads in the agent panel, without
// zed_actions/src/lib.rs:609
/// opening the panel. The selected agent is launched the next time the
// zed_actions/src/lib.rs:610
/// panel is opened.
// zed_actions/src/lib.rs:615
/// The id of the agent to select.
// zed_actions/src/lib.rs:619
/// Opens a new agent thread with the provided branch diff for review.
// zed_actions/src/lib.rs:624
/// The full text of the diff to review.
// zed_actions/src/lib.rs:626
/// The base ref that the diff was computed against (e.g. "main").
// zed_actions/src/lib.rs:630
/// A single merge conflict region extracted from a file.
// zed_actions/src/lib.rs:639
/// Opens a new agent thread to resolve specific merge conflicts.
// zed_actions/src/lib.rs:644
/// Individual conflicts with their full text.
// zed_actions/src/lib.rs:648
/// Opens a new agent thread to resolve merge conflicts in the given file paths.
// zed_actions/src/lib.rs:653
/// File paths with unresolved conflicts (for project-wide resolution).
// zed_actions/src/lib.rs:666
/// Toggles the agent panel.
// zed_actions/src/lib.rs:671
/// Opens the skill creator window for creating a new skill.
// zed_actions/src/lib.rs:673
/// Opens the skill creator window to import a skill from a GitHub URL.
// zed_actions/src/lib.rs:675
/// Opens the user-global AGENTS.md rules file.
// zed_actions/src/lib.rs:678
/// Opens the project AGENTS.md rules file.
// zed_actions/src/lib.rs:681
/// Opens the skills manager in the settings window.
// zed_actions/src/lib.rs:687
/// Deploys the assistant interface with the specified configuration.
// zed_actions/src/lib.rs:696
/// Opens the recent projects interface.
// zed_actions/src/lib.rs:705
/// Creates a project from a selected template.
// zed_actions/src/lib.rs:716
/// Opens the dev container connection modal.
// zed_actions/src/lib.rs:722
/// Where to spawn the task in the UI.
// zed_actions/src/lib.rs:726
/// In the central pane group, "main" editor area.
// zed_actions/src/lib.rs:728
/// In the terminal dock, "regular" terminal items' place.
// zed_actions/src/lib.rs:733
/// Spawns a task with name or opens tasks modal.
// zed_actions/src/lib.rs:738
/// Spawns a task by the name given.
// zed_actions/src/lib.rs:744
/// Spawns a task by the tag given.
// zed_actions/src/lib.rs:750
/// Spawns a task via modal's selection.
// zed_actions/src/lib.rs:752
/// Selected task's `reveal_target` property override.
// zed_actions/src/lib.rs:766
/// Reruns the last task.
// zed_actions/src/lib.rs:771
/// Controls whether the task context is reevaluated prior to execution of a task.
// zed_actions/src/lib.rs:772
/// If it is not, environment variables such as ZED_COLUMN, ZED_FILE are gonna be the same as in the last execution of a task
// zed_actions/src/lib.rs:773
/// If it is, these variables will be updated to reflect current state of editor at the time task::Rerun is executed.
// zed_actions/src/lib.rs:774
/// default: false
// zed_actions/src/lib.rs:777
/// Overrides `allow_concurrent_runs` property of the task being reran.
// zed_actions/src/lib.rs:778
/// Default: null
// zed_actions/src/lib.rs:781
/// Overrides `use_new_terminal` property of the task being reran.
// zed_actions/src/lib.rs:782
/// Default: null
// zed_actions/src/lib.rs:786
/// If present, rerun the task with this ID, otherwise rerun the last task.
// zed_actions/src/lib.rs:803
/// A pointer to outline::toggle function, exposed here to sewer the breadcrumbs <-> outline dependency.
// zed_actions/src/lib.rs:810
/// Opens the Zed Predict onboarding modal.
// zed_actions/src/lib.rs:824
/// Toggles the debug panel.
// zed_actions/src/lib.rs:826
/// Toggles focus on the debug panel.
// zed_actions/src/lib.rs:835
/// Toggles the enabled state of a breakpoint.
// zed_actions/src/lib.rs:837
/// Removes a breakpoint.
// zed_actions/src/lib.rs:839
/// Opens the project debug tasks configuration.
// zed_actions/src/lib.rs:850
/// Opens the default keymap file.
// zed_actions/src/lib.rs:862
// `debug_assertions` makes the actions visible for the docs preprocessor
// zed_actions/src/lib.rs:869
/// Opens a folder inside Wsl.
// zed_actions/src/lib.rs:878
/// Open a wsl distro.
// zed_actions/src/lib.rs:895
/// Opens a markdown preview for the current file.
// zed_actions/src/lib.rs:897
/// Opens a markdown preview in a split pane.
// zed_actions/src/lib.rs:909
/// Opens an SVG preview for the current file.
// zed_actions/src/lib.rs:911
/// Opens an SVG preview in a split pane.
// zed_actions/src/lib.rs:923
/// Toggles the thread switcher popup when the sidebar is focused.
// zed_actions/src/lib.rs:935
/// Moves focus to the sidebar's search/filter editor.
// zed_actions/src/lib.rs:947
/// Opens a Jupyter notebook file.
// zed_actions/src/lib.rs:949
/// Runs all cells in the notebook.
// zed_actions/src/lib.rs:951
/// Runs the current cell and stays on it.
// zed_actions/src/lib.rs:953
/// Runs the current cell and advances to the next cell.
// zed_actions/src/lib.rs:955
/// Clears all cell outputs.
// zed_actions/src/lib.rs:957
/// Moves the current cell up.
// zed_actions/src/lib.rs:959
/// Moves the current cell down.
// zed_actions/src/lib.rs:961
/// Adds a new markdown cell.
// zed_actions/src/lib.rs:963
/// Adds a new code cell.
// zed_actions/src/lib.rs:965
/// Deletes the current cell.
// zed_actions/src/lib.rs:967
/// Restarts the kernel.
// zed_actions/src/lib.rs:969
/// Interrupts the current execution.
// zed_actions/src/lib.rs:971
/// Move down in cells.
// zed_actions/src/lib.rs:973
/// Move up in cells.
// zed_actions/src/lib.rs:975
/// Enters the current cell's editor (edit mode).
// zed_actions/src/lib.rs:977
/// Exits the cell editor and returns to cell command mode.
// zed_actions/src/lib.rs:989
/// Toggles focus on the git panel.
