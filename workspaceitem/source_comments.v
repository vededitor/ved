// SPDX-License-Identifier: GPL-3.0-or-later
module workspaceitem

// Complete original production comment archive; executable mappings are in docs.

/// Tab content should be deemphasized when active pane does not have focus.

/// Maximum character length for the title. None = use the item's own default (typically MAX_TAB_TITLE_LEN).

/// Returns the text color to be used for the tab content.

/// Returns the tab contents.

///

/// By default this returns a [`Label`] that displays that text from

/// `tab_content_text`.

/// Returns the textual contents of the tab.

/// Returns the suggested filename for saving this item.

/// By default, returns the tab content text.

/// Returns the tab tooltip text.

///

/// Use this if you don't need to customize the tab tooltip content.

/// Returns the tab tooltip content.

///

/// By default this returns a Tooltip text from

/// `tab_tooltip_text`.

/// (model id, Item)

/// Returns the project path that should be treated as active for this item.

///

/// Singleton items use their only project item by default. Items backed by

/// multiple buffers should override this to return the path for the buffer

/// under the primary cursor or otherwise selected sub-item.

/// Returns optional elements to render to the left of the breadcrumb.

/// Called when the containing pane receives a drop on the item or the item's tab.

/// Returns `true` to consume it and suppress the pane's default drop behavior.

/// Returns additional actions to add to the tab's context menu.

/// Each entry is a label and an action to dispatch.

/// Returns the project path of the single file this item stands for.

///

/// Returns `None` for items like multibuffers, whose project path is just

/// the file under the cursor.

// Only trigger autosave if focus has truly left the item.

// If focus is still within the item's hierarchy (e.g., moved to a context menu),

// don't trigger autosave to avoid unwanted formatting and cursor jumps.

// Add the item to a deferred save list. The actual save will happen when

// focus lands on a pane or panel (via handle_pane_focused or

// handle_panel_focused), or when the window deactivates.

// This avoids saving when opening modals and skips saving if focus

// returns to the same item.

// Defer the flush to ensure all focus events are processed first.

// This is needed because on_focus_out fires before handle_pane_focused

// when switching items.

// Don't flush if a modal is active - the user might return

// to the original item when the modal is dismissed.

/// Called when the containing pane receives a drop on the item or the item's tab.

/// Returns `true` if the item handled it and the pane should skip its default drop behavior.

/// A fallback handler, which will be called after [`project::ProjectItem::try_open`] fails,

/// with the error from that failure as an argument.

/// Allows to open an item that can gracefully display and handle errors.
