// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Indexed production comments; adapted ownership explanations accompany executable V logic.
module migrator

// migrator.rs:L1:C001
// //! ## When to create a migration and why?

// migrator.rs:L2:C002
// //! A migration is necessary when keymap actions or settings are renamed or transformed (e.g., from an array to a string, a string to an array, a boolean to an enum, etc.).

// migrator.rs:L3:C003
// //!

// migrator.rs:L4:C004
// //! This ensures that users with outdated settings are automatically updated to use the corresponding new settings internally.

// migrator.rs:L5:C005
// //! It also provides a quick way to migrate their existing settings to the latest state using button in UI.

// migrator.rs:L6:C006
// //!

// migrator.rs:L7:C007
// //! ## How to create a migration?

// migrator.rs:L8:C008
// //! Migrations use Tree-sitter to query commonly used patterns, such as actions with a string or actions with an array where the second argument is an object, etc.

// migrator.rs:L9:C009
// //! Once queried, *you can filter out the modified items* and write the replacement logic.

// migrator.rs:L10:C010
// //!

// migrator.rs:L11:C011
// //! You *must not* modify previous migrations; always create new ones instead.

// migrator.rs:L12:C012
// //! This is important because if a user is in an intermediate state, they can smoothly transition to the latest state.

// migrator.rs:L13:C013
// //! Modifying existing migrations means they will only work for users upgrading from version x-1 to x, but not from x-2 to x, and so on, where x is the latest version.

// migrator.rs:L14:C014
// //!

// migrator.rs:L15:C015
// //! You only need to write replacement logic for x-1 to x because you can be certain that, internally, every user will be at x-1, regardless of their on disk state.

// migrator.rs:L67:C016
// /// Runs the provided migrations on the given text.

// migrator.rs:L68:C017
// /// Will automatically return `Ok(None)` if there's no content to migrate.

// migrator.rs:L283:C018
// // keymap

// migrator.rs:L305:C019
// // settings
