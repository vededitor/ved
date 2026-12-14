// SPDX-License-Identifier: GPL-3.0-or-later
module agentpanel

// Indexed source comments retained from the UI/panel integration translation.
// The executable V counterparts and callback locations are recorded in
// docs/agent_panel_ui_map.json. The test-only branch is excluded.

// agent_panel.rs:3689
// /// Refresh the native agent's view of available skills

// agent_panel.rs:3797
// // The agent panel does not own this font size (e.g. when a

// agent_panel.rs:3798
// // terminal is the visible surface). Let the action bubble up

// agent_panel.rs:3799
// // to the workspace handler so the global buffer font size is

// agent_panel.rs:3800
// // adjusted instead.

// agent_panel.rs:3825
// // Let the workspace handler reset the global buffer font size

// agent_panel.rs:3826
// // that the terminal uses.

// agent_panel.rs:5678
// // The fade gradient renders as a visible patch on transparent windows

// agent_panel.rs:5679
// // (the title already truncates).

// agent_panel.rs:5752
// // Resolve menu shortcuts at the thread root; the active editor can

// agent_panel.rs:5753
// // shadow panel-level commands such as ManageSkills.

// agent_panel.rs:6546
// // Terminal drops should match normal terminal views by pasting raw OS paths.

// agent_panel.rs:6547
// // The agent-thread path below converts paths to project paths, which can add

// agent_panel.rs:6548
// // worktrees and is only needed when attaching files to a conversation.

// agent_panel.rs:6722
// // WARNING: Changes to this element hierarchy can have

// agent_panel.rs:6723
// // non-obvious implications to the layout of children.

// agent_panel.rs:6724
// //

// agent_panel.rs:6725
// // If you need to change it, please confirm:

// agent_panel.rs:6726
// // - The message editor expands (cmd-option-esc) correctly

// agent_panel.rs:6727
// // - When expanded, the buttons at the bottom of the panel are displayed correctly

// agent_panel.rs:6728
// // - Font size works as expected and can be changed with cmd-+/cmd-

// agent_panel.rs:6729
// // - Scrolling in all views works as expected

// agent_panel.rs:6730
// // - Files can be dropped into the panel

// agent_panel.rs:6843
// /// Test-only helper methods
