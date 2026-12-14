// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

// The tab switcher lists the tabs by recent use. Only macOS opens it, from
// Ctrl+Tab, as Zed does.
struct TabSwitcher implements Owned {
mut:
	// Tab indices, the most recently used first.
	order    []int
	selected int
	// The modifiers that opened it; releasing one confirms the selection.
	held u32
	// The tab that was active, shown again when the switcher is dismissed.
	original int
}
