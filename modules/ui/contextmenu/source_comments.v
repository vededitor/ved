// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Original production comments retained verbatim.
module contextmenu

// Indexed source comments. V-specific explanations accompany the translated logic.

// context_menu.rs:L137:C001
// // Clear other icon sources if custom path is set

// context_menu.rs:L144:C002
// // Clear other icon sources if custom path is set

// context_menu.rs:L237:C003
// /// Preserves the submenu across parent rebuilds; must be unique within the parent.

// context_menu.rs:L258:C004
// /// Replaces the trigger's visual content, including its icon and chevron.

// context_menu.rs:L259:C005
// /// The label passed to [`Self::new`] remains the accessible name, and the

// context_menu.rs:L260:C006
// /// menu retains responsibility for interaction and disabled behavior.

// context_menu.rs:L261:C007
// /// Custom content controls its own styling, including disabled colors.

// context_menu.rs:L295:C008
// // The parent owns the open submenu. A strong back-reference would keep both alive

// context_menu.rs:L296:C009
// // when the parent is dismissed without first closing its submenu.

// context_menu.rs:L299:C010
// // Docs aide-related fields

// context_menu.rs:L302:C011
// // Submenu-related fields

// context_menu.rs:L311:C012
// /// When set to true, the next on_focus_in callback will not automatically

// context_menu.rs:L312:C013
// /// select an item. This prevents a visual flash where a submenu close in

// context_menu.rs:L313:C014
// /// on_hover(false) returns focus to the main menu and on_focus_in

// context_menu.rs:L314:C015
// /// re-selects the first item before the next on_hover(true) clears it.

// context_menu.rs:L315:C016
// /// Always true when accessibility support is disabled.

// context_menu.rs:L366:C017
// /// Builds a [`ContextMenu`] that will stay open when making changes instead of closing after each confirmation.

// context_menu.rs:L367:C018
// ///

// context_menu.rs:L368:C019
// /// The main difference from [`ContextMenu::build`] is the type of the `builder`, as we need to be able to hold onto

// context_menu.rs:L369:C020
// /// it to call it again.

// context_menu.rs:L406:C021
// // See the note in `ContextMenu::new_inner`: select an item when the menu

// context_menu.rs:L407:C022
// // opens so screen readers announce it instead of just "menu".

// context_menu.rs:L453:C023
// /// Rebuilds persistent menus and submenus, preserving open submenus by ID.

// context_menu.rs:L454:C024
// /// No-op without a retained builder.

// context_menu.rs:L569:C025
// // The parent may still be inside rebuild.

// context_menu.rs:L710:C026
// /// Like [`Self::toggleable_entry`], but the entry is rendered disabled (and its handler is not

// context_menu.rs:L711:C027
// /// invoked) when `disabled` is `true`.

// context_menu.rs:L936:C028
// /// Submenus must opt in separately.

// context_menu.rs:L942:C029
// /// Requires keep-open confirmation, a rebuildable parent, and a [`ContextMenuSubmenu::id`].

// context_menu.rs:L953:C030
// /// Focuses this handle instead of the menu when it opens as a submenu.

// context_menu.rs:L954:C031
// /// The handle must be tracked by an element inside the menu.

// context_menu.rs:L1107:C032
// // Avoid re-entering this submenu through the parent's rebuild.

// context_menu.rs:L1128:C033
// // Restore keyboard focus to the parent menu so arrow keys / Escape / Enter work again.

// context_menu.rs:L1171:C034
// /// Selects the currently-checked entry if one exists (e.g. the active value

// context_menu.rs:L1172:C035
// /// in a single-select dropdown), otherwise the first selectable item.

// context_menu.rs:L1173:C036
// ///

// context_menu.rs:L1174:C037
// /// This is intended to be called when the menu opens. Per the ARIA menu

// context_menu.rs:L1175:C038
// /// button pattern, opening a menu should place focus on a menu item rather

// context_menu.rs:L1176:C039
// /// than the menu container, so that assistive technology immediately

// context_menu.rs:L1177:C040
// /// announces a meaningful item (ideally the current selection) instead of

// context_menu.rs:L1178:C041
// /// just "menu".

// context_menu.rs:L1446:C042
// // If the submenu is already open for this item, don't recreate it.

// context_menu.rs:L1460:C043
// // When opening a submenu via keyboard, there is a brief moment where focus/hover can

// context_menu.rs:L1461:C044
// // transition in a way that triggers the parent menu's `on_blur` dismissal.

// context_menu.rs:L1531:C045
// // The menu keeps real focus on its container, so for assistive

// context_menu.rs:L1532:C046
// // technology to track the selected item we report it as the active

// context_menu.rs:L1533:C047
// // descendant. GPUI only honors this while the menu actually holds

// context_menu.rs:L1534:C048
// // focus, so we mark the selected item unconditionally here.

// context_menu.rs:L1668:C049
// // This prevents on_hover(false) from closing the submenu during a click.

// context_menu.rs:L1678:C050
// // Hovering opens and focuses the submenu, so the pointer usually still rests here

// context_menu.rs:L1679:C051
// // while the user types. A keypress must not count as the pointer leaving.

// context_menu.rs:L1851:C052
// // Anchored uses its own layout origin; this zero-sized child pins that

// context_menu.rs:L1852:C053
// // origin to the trigger's top-left instead of below the row's contents.

// context_menu.rs:L1909:C054
// // Report the item's keyboard shortcut to assistive technology, resolving

// context_menu.rs:L1910:C055
// // the action's binding the same way the visible accelerator (rendered

// context_menu.rs:L1911:C056
// // below) is.

// context_menu.rs:L2261:C057
// // When the menu first receives focus (i.e. when it opens), move the

// context_menu.rs:L2262:C058
// // selection onto a menu item so assistive technology announces a real

// context_menu.rs:L2263:C059
// // item rather than the bare menu container. Per the ARIA menu button

// context_menu.rs:L2264:C060
// // pattern, opening a menu places focus on a menu item; for select-style

// context_menu.rs:L2265:C061
// // menus we prefer the currently-checked item. We only do this when

// context_menu.rs:L2266:C062
// // nothing is selected yet so we don't override an existing selection.

// context_menu.rs:L2327:C063
// // Menus can be deferred from inside elements that override the text

// context_menu.rs:L2328:C064
// // style (e.g. the editor with a custom `buffer_line_height`), so always

// context_menu.rs:L2329:C065
// // apply the default line height to render the same everywhere.

// context_menu.rs:L2492:C066
// // Clicking content that can't take focus leaves focus on the submenu itself.

// context_menu.rs:L2519:C067
// // Only render the aside once we have trigger bounds to avoid flicker.
