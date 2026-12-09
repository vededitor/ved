// SPDX-License-Identifier: Apache-2.0
module platformappmenu

// Verbatim source commentary; native integration is documented separately.
/// A menu of the application, either a main menu or a submenu
/// The name of the menu
/// The items in the menu
/// Whether this menu is disabled
/// Create a new Menu with the given name
/// Set items to be in this menu
/// Set whether this menu is disabled
/// Create an OwnedMenu from this Menu
/// OS menus are menus that are recognized by the operating system
/// This allows the operating system to provide specialized items for
/// these menus
/// The name of the menu
/// The type of menu
/// Create an OwnedOsMenu from this OsMenu
/// The type of system menu
/// The 'Services' menu in the Application menu on macOS
/// The different kinds of items that can be in a menu
/// A separator between items
/// A submenu
/// A menu, managed by the system (for example, the Services menu on macOS)
/// An action that can be performed
/// The name of this menu item
/// The action to perform when this menu item is selected
/// The OS Action that corresponds to this action, if any
/// See [`OsAction`] for more information
/// Whether this action is checked
/// Whether this action is disabled
/// Creates a new menu item that is a separator
/// Creates a new menu item that is a submenu
/// Creates a new submenu that is populated by the OS
/// Creates a new menu item that invokes an action
/// Creates a new menu item that invokes an action and has an OS action
/// Create an OwnedMenuItem from this MenuItem
/// Set whether this menu item is checked
///
/// Only for [`MenuItem::Action`], otherwise, will be ignored
/// Returns whether this menu item is checked
///
/// Only for [`MenuItem::Action`], otherwise, returns false
/// Set whether this menu item is disabled
/// Returns whether this menu item is disabled
///
/// Only for [`MenuItem::Action`] and [`MenuItem::Submenu`], otherwise, returns false
/// OS menus are menus that are recognized by the operating system
/// This allows the operating system to provide specialized items for
/// these menus
/// The name of the menu
/// The type of menu
/// A menu of the application, either a main menu or a submenu
/// The name of the menu
/// The items in the menu
/// Whether this menu is disabled
/// The different kinds of items that can be in a menu
/// A separator between items
/// A submenu
/// A menu, managed by the system (for example, the Services menu on macOS)
/// An action that can be performed
/// The name of this menu item
/// The action to perform when this menu item is selected
/// The OS Action that corresponds to this action, if any
/// See [`OsAction`] for more information
/// Whether this action is checked
/// Whether this action is disabled
// TODO: As part of the global selections refactor, these should
// be moved to GPUI-provided actions that make this association
// without leaking the platform details to GPUI users
/// OS actions are actions that are recognized by the operating system
/// This allows the operating system to provide specialized behavior for
/// these actions
/// The 'cut' action
/// The 'copy' action
/// The 'paste' action
/// The 'select all' action
/// The 'undo' action
/// The 'redo' action
