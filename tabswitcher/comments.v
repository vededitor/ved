module tabswitcher

/// Toggles the tab switcher interface.
/// Closes the selected item in the tab switcher.
/// Toggles between showing all tabs or just the current pane's tabs.
/// Toggles the tab switcher showing all tabs across all panes, deduplicated by path.
/// Opens selected items in the active pane.
// When the Tab Switcher is being used and an item is
// removed, there's a chance that the new selected index
// will not match the actual tab that is now being displayed
// by the pane, as such, the selected index needs to be
// updated to match the pane's state.
// needed because we need to borrow the workspace, but that may be borrowed when the picker
// calls update_matches.
// If the previously selected item is still in the list, select its new position.
// Otherwise, try to preserve the previously selected index.
// This only runs when initially opening the picker
// Index 0 is already active, so don't preselect it for switching.
/// Updates the selected index to ensure it matches the pane's active item,
/// as the pane's active item can be indirectly updated and this method
/// ensures that the picker can react to those changes.
// We need this on_mouse_up here because on macOS you may have ctrl held
// down to open the menu, and a ctrl-click comes through as a right click.
