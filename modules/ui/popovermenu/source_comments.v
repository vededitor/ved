// SPDX-License-Identifier: GPL-3.0-or-later
module popovermenu

// Original production comments retained with their pinned Rust source lines.

// Rust line 149
/// Returns a new [`PopoverMenu`].

// Rust line 197
/// This method prevents the trigger button tooltip from being seen when the menu is open.

// Rust line 220
/// Defines which corner of the menu to anchor to the attachment point.

// Rust line 221
/// By default, it uses the cursor position. Also see the `attach` method.

// Rust line 227
/// Defines which corner of the handle to attach the menu's anchor to. If the menu doesn't

// Rust line 228
/// fit on that side of the handle, it opens on the other side.

// Rust line 234
/// Offsets the position of the content by that many pixels.

// Rust line 240
/// Attaches something upon opening the menu.

// Rust line 262
// Default offset = 4px padding + 1px border

// Rust line 300
// Since menus are rendered in a deferred fashion, their focus handles are

// Rust line 301
// not linked in the dispatch tree until after the deferred draw callback

// Rust line 302
// runs. We need to wait for that to happen before focusing it, so that

// Rust line 303
// calling `contains_focused` on the parent's focus handle returns `true`

// Rust line 304
// when the menu is focused. This prevents the pane's tab bar buttons from

// Rust line 305
// flickering when opening popover menus.

// Rust line 381
// The offset is doubled on purpose. This used to add it twice, and

// Rust line 382
// callers picked their offsets with that in mind.

// Rust line 489
// Mouse-downing outside the menu dismisses it, so we don't

// Rust line 490
// want a click on the toggle to re-open it.
