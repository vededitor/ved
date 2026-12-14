module workspace

// Production commentary from the translated core range of workspace.rs.
// Kept as a source-indexed ledger as well as the in-place explanations, so
// comments on Rust macros/type declarations are preserved in the V port.
// workspace.rs:179
// Which optional window-title variables are actually referenced by the active
// workspace.rs:180
// template. Used to skip expensive lookups when the template doesn't need them.
// workspace.rs:234
// Unknown placeholders collapse like missing values so imported and
// workspace.rs:235
// native templates follow the same rendering rules.
// workspace.rs:245
// Keep this placeholder scan in sync with the importer in
// workspace.rs:246
// settings/src/vscode_import.rs.
// workspace.rs:337
// `active_buffer` is used to resolve build task's name against language-specific tasks.
// workspace.rs:363
// Opens a file or directory.
// workspace.rs:367
// When true, opens in a new window. When false, adds to the current
// workspace.rs:368
// window as a new workspace (multi-workspace). When omitted, uses
// workspace.rs:369
// `default_open_behavior`.
// workspace.rs:389
// Activates the next pane in the workspace.
// workspace.rs:391
// Activates the previous pane in the workspace.
// workspace.rs:393
// Activates the last pane in the workspace.
// workspace.rs:395
// Moves focus to the next major region of the window (editor, open
// workspace.rs:396
// panels, status bar), cycling and wrapping around. Intended as a
// workspace.rs:397
// discoverable, screen-reader-friendly way to navigate the window.
// workspace.rs:399
// Moves focus to the previous major region of the window. See
// workspace.rs:400
// [`FocusNextPart`].
// workspace.rs:402
// Switches to the next window.
// workspace.rs:404
// Switches to the previous window.
// workspace.rs:406
// Adds a folder to the current project.
// workspace.rs:408
// Clears all bookmarks in the project.
// workspace.rs:410
// Clears all notifications.
// workspace.rs:412
// Clears all navigation history, including forward/backward navigation, recently opened files, and recently closed tabs. **This action is irreversible**.
// workspace.rs:414
// Closes the active dock.
// workspace.rs:416
// Closes all docks.
// workspace.rs:418
// Toggles all docks.
// workspace.rs:420
// Closes the current window.
// workspace.rs:422
// Closes the current project.
// workspace.rs:424
// Opens the feedback dialog.
// workspace.rs:426
// Follows the next collaborator in the session.
// workspace.rs:428
// Moves the focused panel to the next position.
// workspace.rs:430
// Creates a new file.
// workspace.rs:432
// Creates a new file in a vertical split.
// workspace.rs:434
// Creates a new file in a horizontal split.
// workspace.rs:436
// Opens a new search.
// workspace.rs:438
// Opens a new window.
// workspace.rs:440
// Opens multiple files.
// workspace.rs:442
// Opens the current location in terminal.
// workspace.rs:444
// Opens the component preview.
// workspace.rs:446
// Reopens the most recently dismissed picker in the current window.
// workspace.rs:448
// Resets the active dock to its default size.
// workspace.rs:450
// Resets all open docks to their default sizes.
// workspace.rs:452
// Resets all panes in the center group to equal sizes, preserving the split layout.
// workspace.rs:454
// Reloads the application
// workspace.rs:456
// Formats and saves the current file, regardless of the format_on_save setting.
// workspace.rs:458
// Saves the current file with a new name.
// workspace.rs:460
// Saves without formatting.
// workspace.rs:462
// Shuts down all debug adapters.
// workspace.rs:464
// Suppresses the current notification.
// workspace.rs:466
// Toggles the bottom dock.
// workspace.rs:468
// Toggles centered layout mode.
// workspace.rs:470
// Toggles edit prediction feature globally for all files.
// workspace.rs:472
// Toggles the left dock.
// workspace.rs:474
// Toggles the right dock.
// workspace.rs:476
// Toggles zoom on the active pane.
// workspace.rs:478
// Toggles maximizing the active editor pane within the center area,
// workspace.rs:479
// hiding other split panes but leaving docks/panels unaffected.
// workspace.rs:481
// Toggles read-only mode for the active item (if supported by that item).
// workspace.rs:483
// Zooms in on the active pane.
// workspace.rs:485
// Zooms out of the active pane.
// workspace.rs:487
// If any worktrees are in restricted mode, shows a modal with possible actions.
// workspace.rs:488
// If the modal is shown already, closes it without trusting any worktree.
// workspace.rs:490
// Clears all trusted worktrees, placing them in restricted mode on next open.
// workspace.rs:491
// Requires restart to take effect on already opened projects.
// workspace.rs:492
// Also forgets which worktrees were chosen to stay in restricted mode.
// workspace.rs:494
// Stops following a collaborator.
// workspace.rs:496
// Restores the banner.
// workspace.rs:498
// Toggles expansion of the selected item.
// workspace.rs:503
// Activates a specific pane by its index.
// workspace.rs:508
// Moves an item to a specific pane by index.
// workspace.rs:525
// Moves an item to a pane in the specified direction.
// workspace.rs:538
// Creates a new file in a split of the desired direction.
// workspace.rs:548
// Saves all open files in the workspace.
// workspace.rs:557
// Saves the current file with the specified options.
// workspace.rs:566
// Moves Focus to the central panes in the workspace.
// workspace.rs:571
//  Closes all items and panes in the workspace.
// workspace.rs:580
// Closes all inactive tabs and panes in the workspace.
// workspace.rs:589
// Closes the active item across all panes.
// workspace.rs:600
// Sends a sequence of keystrokes to the active element.
// workspace.rs:608
// Toggles the project symbols search.
// workspace.rs:614
// Toggles the file finder interface.
// workspace.rs:625
// Opens a new terminal in the center.
// workspace.rs:630
// If true, creates a local terminal even in remote projects.
// workspace.rs:635
// Opens a new terminal.
// workspace.rs:640
// If true, creates a local terminal even in remote projects.
// workspace.rs:645
// Increases size of a currently focused dock by a given amount of pixels.
// workspace.rs:650
// For 0px parameter, uses UI font size value.
// workspace.rs:655
// Decreases size of a currently focused dock by a given amount of pixels.
// workspace.rs:660
// For 0px parameter, uses UI font size value.
// workspace.rs:665
// Increases size of all currently visible docks uniformly, by a given amount of pixels.
// workspace.rs:670
// For 0px parameter, uses UI font size value.
// workspace.rs:675
// Decreases size of all currently visible docks uniformly, by a given amount of pixels.
// workspace.rs:680
// For 0px parameter, uses UI font size value.
// workspace.rs:688
// Activates the pane to the left.
// workspace.rs:690
// Activates the pane to the right.
// workspace.rs:692
// Activates the pane above.
// workspace.rs:694
// Activates the pane below.
// workspace.rs:696
// Swaps the current pane with the one to the left.
// workspace.rs:698
// Swaps the current pane with the one to the right.
// workspace.rs:700
// Swaps the current pane with the one above.
// workspace.rs:702
// Swaps the current pane with the one below.
// workspace.rs:704
// Swaps the current pane with the first available adjacent pane (searching in order: below, above, right, left) and activates that pane.
// workspace.rs:706
// Move the current pane to be at the far left.
// workspace.rs:708
// Move the current pane to be at the far right.
// workspace.rs:710
// Move the current pane to be at the very top.
// workspace.rs:712
// Move the current pane to be at the very bottom.
// workspace.rs:719
// Quit the program entirely.
// workspace.rs:721
// Close a window.
// workspace.rs:723
// Replace the workspace in an existing window.
// workspace.rs:760
// Opens a permalink for the selected file on its Git hosting provider.
// workspace.rs:771
// Copies a permalink for the selected file on its Git hosting provider.
// workspace.rs:837
// Opens a new terminal with the specified working directory.
// workspace.rs:843
// If true, creates a local terminal even in remote projects.
// workspace.rs:1230
// Registers a [ProjectItem] for the app. When opening a file, all the registered
// workspace.rs:1231
// items will get a chance to open the file, starting from the project item that
// workspace.rs:1232
// was added last.
// workspace.rs:1406
// Tracks worktree creation progress for the workspace.
// workspace.rs:1407
// Read by the title bar to show a loading indicator on the worktree button.
// workspace.rs:1414
// Captured workspace state used when switching between worktrees.
// workspace.rs:1415
// Stores the layout and open files so they can be restored in the new workspace.
// workspace.rs:1586
// Controls which types of items should be made visible in the project panel
// workspace.rs:1587
// when opened.
// workspace.rs:1590
// Make all opened items visible (both files and directories).
// workspace.rs:1592
// Don't make any opened items visible.
// workspace.rs:1594
// Only make opened files visible, not directories.
// workspace.rs:1596
// Only make opened directories visible, not files.
// workspace.rs:1614
// Valid local paths or SSH project to serialize
// workspace.rs:1616
// No valid location found to serialize
// workspace.rs:1647
// Collects everything project-related for a certain window opened.
// workspace.rs:1648
// In some way, is a counterpart of a window, as the [`WindowHandle`] could be downcast into `Workspace`.
// workspace.rs:1649
//
// workspace.rs:1650
// A `Workspace` usually consists of 1 or more projects, a central pane group, 3 docks and a status bar.
// workspace.rs:1651
// The `Workspace` owns everybody's state and serves as a default, "global context",
// workspace.rs:1652
// that can be used to register a global action to be triggered from any place in the window.
// workspace.rs:1684
// The `(window_title_format, window_title_separator)` pair last applied to
// workspace.rs:1685
// the window, used to skip title recomputation when unrelated settings
// workspace.rs:1686
// change.
// workspace.rs:1720
// Shared with the parent `MultiWorkspace` and any sibling workspaces: holds
// workspace.rs:1721
// the id of the single workspace currently presented in this OS window.
// workspace.rs:1722
// `MultiWorkspace` is the only writer; workspaces only read it to decide
// workspace.rs:1723
// whether they may write the shared window's title and edited indicator. We
// workspace.rs:1724
// use this instead of going through the `multi_workspace` field to avoid
// workspace.rs:1725
// reading it as we might end up in a double lease otherwise.
// workspace.rs:1771
// Open the workspace in a new window.
// workspace.rs:1773
// Add to the window's multi workspace without activating it (used during deserialization).
// workspace.rs:1775
// Add to the window's multi workspace and activate it.
// workspace.rs:1791
// Do not persist auto trusted worktrees
// workspace.rs:2014
// All leader updates are enqueued and then processed in a single task, so
// workspace.rs:2015
// that each asynchronous operation can be run in order.
// workspace.rs:2078
// Settings can only affect the title through these two values,
// workspace.rs:2079
// so skip the recomputation when they are unchanged.
// workspace.rs:2201
// This data will be incorrect, but it will be overwritten by the time it needs to be used.
// workspace.rs:2273
// Get project paths for all of the abs_paths
// workspace.rs:2311
// We did not find a worktree with a given path, but that's whatever.
// workspace.rs:2358
// Call init callback to add items before window renders
// workspace.rs:2388
// Reopening an existing workspace - restore its saved bounds
// workspace.rs:2393
// New or empty workspace - use the last known window bounds
// workspace.rs:2396
// New window - let GPUI's default_bounds() handle cascading
// workspace.rs:2400
// Use the serialized workspace to construct the new window
// workspace.rs:2421
// Call init callback to add items before window renders
// workspace.rs:2443
// Check if this is an empty workspace (no paths to open)
// workspace.rs:2444
// An empty workspace is one where project_paths is empty
// workspace.rs:2446
// Check if serialized workspace has paths before it's moved
// workspace.rs:2472
// Restore default dock state for empty workspaces
// workspace.rs:2473
// Only restore if:
// workspace.rs:2474
// 1. This is an empty workspace (no paths), AND
// workspace.rs:2475
// 2. The serialized workspace either doesn't exist or has no paths
// workspace.rs:2517
// Auto-show the security modal if the project has restricted worktrees
// workspace.rs:2564
// `zoomed_position` is kept in sync with individual panel zoom state
// workspace.rs:2565
// by the dock code in `Dock::new` and `Dock::add_panel`.
// workspace.rs:2626
// Returns which dock currently has focus, or `None` if focus is in the
// workspace.rs:2627
// center pane or elsewhere. Does NOT fall back to any global state.
// workspace.rs:2657
// Captures the current workspace state for restoring after a worktree switch.
// workspace.rs:2658
// This includes dock layout, open file paths, and the active file path.
