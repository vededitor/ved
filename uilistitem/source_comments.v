// SPDX-License-Identifier: GPL-3.0-or-later
module uilistitem

// Original production commentary; executable translations live beside this file.
// Rust source line 40
// /// A slot for content that appears before the children, like an icon or avatar.
// Rust source line 42
// /// A slot for content that appears after the children, usually on the other side of the header.
// Rust source line 43
// /// This might be a button, a disclosure arrow, a face pile, etc.
// Rust source line 106
// /// Sets the accessible role reported to assistive technology (e.g.
// Rust source line 107
// /// [`Role::MenuItem`] when this item is part of a menu). When unset, the
// Rust source line 108
// /// item is not reported as a distinct node, matching list defaults.
// Rust source line 114
// /// Sets the label announced by assistive technology. List items render
// Rust source line 115
// /// arbitrary children, so this should be set when a meaningful textual
// Rust source line 116
// /// label exists.
// Rust source line 122
// /// Sets the keyboard shortcut announced by assistive technology for this
// Rust source line 123
// /// item, e.g. a menu item's accelerator. Requires [`Self::aria_role`] to be
// Rust source line 124
// /// set. Use a human-friendly display string (the accelerator shown to
// Rust source line 125
// /// sighted users), e.g. `"Ctrl-S"`.
// Rust source line 131
// /// Sets the checked state reported to assistive technology, independent of
// Rust source line 132
// /// the visual disclosure [`Self::toggle`]. Use this for checkable items
// Rust source line 133
// /// such as a [`Role::MenuItemCheckBox`] entry so screen readers announce
// Rust source line 134
// /// "checked"/"not checked" accurately.
// Rust source line 140
// /// Reports this item as the accessibility focus, overriding the element
// Rust source line 141
// /// that holds real keyboard focus. Requires [`Self::aria_role`] to be set.
// Rust source line 142
// ///
// Rust source line 143
// /// Use this on the selected item of a composite widget (e.g. a menu) that
// Rust source line 144
// /// keeps keyboard focus on its container. It is honored only while the
// Rust source line 145
// /// container actually holds focus, so it is safe to set unconditionally on
// Rust source line 146
// /// the selected item. See [`StatefulInteractiveElement::aria_active_descendant`].
// Rust source line 306
// // When an item is inset draw the indent spacing outside of the item
// Rust source line 336
// // The accessible role/label live here, alongside the click
// Rust source line 337
// // handler, so assistive technology reports one actionable
// Rust source line 338
// // node (e.g. a menu item) rather than an inert container.
// Rust source line 407
// // When an item is not inset draw the indent spacing inside of the item
