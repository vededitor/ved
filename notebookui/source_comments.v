// SPDX-License-Identifier: GPL-3.0-or-later
module notebookui

// Indexed production source comment ledger. Rust comments retain their meaning in V.
// source-comment:51
/// Whether the notebook is in command mode (navigating cells) or edit mode (editing a cell).

// source-comment:81
// todo: there is no way to unregister a project item, so if the feature flag

// source-comment:82
// gets turned off they need to restart Zed.

// source-comment:132
// Vec<CellId>

// source-comment:133
// HashMap<CellId, Cell>

// source-comment:177
// run is handled separately by move_to_next_cell

// source-comment:178
// Just reparse here

// source-comment:374
// The buffer now lives at the new path, so the notebook has

// source-comment:375
// to follow it or the next save writes to the old file.

// source-comment:525
// Note: Python environments are only detected as kernels if ipykernel is installed.

// source-comment:526
// Users need to run `pip install ipykernel` (or `uv pip install ipykernel`) in their

// source-comment:527
// virtual environment for it to appear in the kernel selector.

// source-comment:528
// This happens because we have an ipykernel check inside the function python_env_kernel_specification in mod.rs L:121

// source-comment:669
// for markdown, finish editing and move to next cell

// source-comment:749
/// Advances to the next cell while staying in command mode (used by RunAndAdvance and shift-enter).

// source-comment:765
// Discussion can be done on this default implementation

// source-comment:766
/// Moves focus to the next cell editor (used when already in edit mode).

// source-comment:770
// focus the new cell's editor

// source-comment:779
// Don't auto-enter edit mode for next markdown cell

// source-comment:780
// Just select it

// source-comment:788
// in the end, could optionally create a new cell

// source-comment:789
// For now, just stay on the current cell

// source-comment:970
// let previous_index = self.selected_cell_index;

// source-comment:974
// in the future we may have some `on_cell_change` event that we want to fire here

// source-comment:1633
// Intended to be a NotebookBuffer

// source-comment:1637
// Raw notebook data

// source-comment:1639
// Store our version of the notebook in memory (cell_order, cell_map)

// source-comment:1653
// For single-file worktrees the relative path is empty, so fall back

// source-comment:1654
// to the absolute path to detect notebooks opened directly.

// source-comment:1664
// todo: watch for changes to the file

// source-comment:1681
// Pre-process to ensure IDs exist

// source-comment:1728
// TODO: Track if notebook metadata or structure has changed

// source-comment:1766
// pub struct NotebookControls {

// source-comment:1767
//     pane_focused: bool,

// source-comment:1768
//     active_item: Option<Box<dyn ItemHandle>>,

// source-comment:1769
//     // subscription: Option<Subscription>,

// source-comment:1770
// }

// source-comment:1772
// impl NotebookControls {

// source-comment:1773
//     pub fn new() -> Self {

// source-comment:1774
//         Self {

// source-comment:1775
//             pane_focused: false,

// source-comment:1776
//             active_item: Default::default(),

// source-comment:1777
//             // subscription: Default::default(),

// source-comment:1778
//         }

// source-comment:1779
//     }

// source-comment:1780
// }

// source-comment:1782
// impl EventEmitter<ToolbarItemEvent> for NotebookControls {}

// source-comment:1784
// impl Render for NotebookControls {

// source-comment:1785
//     fn render(&mut self, window: &mut Window, cx: &mut Context<Self>) -> impl IntoElement {

// source-comment:1786
//         div().child("notebook controls")

// source-comment:1787
//     }

// source-comment:1788
// }

// source-comment:1790
// impl ToolbarItemView for NotebookControls {

// source-comment:1791
//     fn set_active_pane_item(

// source-comment:1792
//         &mut self,

// source-comment:1793
//         active_pane_item: Option<&dyn workspace::ItemHandle>,

// source-comment:1794
//         window: &mut Window, cx: &mut Context<Self>,

// source-comment:1795
//     ) -> workspace::ToolbarItemLocation {

// source-comment:1796
//         cx.notify();

// source-comment:1797
//         self.active_item = None;

// source-comment:1799
//         let Some(item) = active_pane_item else {

// source-comment:1800
//             return ToolbarItemLocation::Hidden;

// source-comment:1801
//         };

// source-comment:1803
//         ToolbarItemLocation::PrimaryLeft

// source-comment:1804
//     }

// source-comment:1806
//     fn pane_focus_update(&mut self, pane_focused: bool, _window: &mut Window, _cx: &mut Context<Self>) {

// source-comment:1807
//         self.pane_focused = pane_focused;

// source-comment:1808
//     }

// source-comment:1809
// }

// source-comment:1871
// TODO

// source-comment:1876
// TODO

// source-comment:1887
// TODO

// source-comment:1993
// Handle kernel status updates (these are broadcast to all)

// source-comment:2013
// Handle cell-specific messages
