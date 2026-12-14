// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Original production comments retained verbatim.
module branchpicker

// branch_picker.rs:L35:C001
// /// Deletes the selected git branch. For a remote-tracking branch, this only removes the local tracking ref.

// branch_picker.rs:L37:C002
// /// Force deletes the selected git branch. For a remote-tracking branch, this only removes the local tracking ref.

// branch_picker.rs:L39:C003
// /// Show all branches.

// branch_picker.rs:L41:C004
// /// Show only local branches.

// branch_picker.rs:L43:C005
// /// Show only remote branches.

// branch_picker.rs:L45:C006
// /// Cycle through branch filters.

// branch_picker.rs:L47:C007
// /// Toggles the branch filter menu.

// branch_picker.rs:L159:C008
// /// A branch selector for hosts that draw their own surface and handle

// branch_picker.rs:L160:C009
// /// dismissal, such as a context menu's submenu.

// branch_picker.rs:L180:C010
// // A popover opened from a submenu draws beneath it, so the filter gets no

// branch_picker.rs:L181:C011
// // menu here. Without one, a saved filter couldn't be seen or changed.

// branch_picker.rs:L568:C012
// // The filter menu is a deferred popover, so clicks within it are outside

// branch_picker.rs:L569:C013
// // the branch picker's bounds even though it is part of this interaction.

// branch_picker.rs:L630:C014
// /// Show both local and remote branches.

// branch_picker.rs:L632:C015
// /// Only show local branches.

// branch_picker.rs:L634:C016
// /// Only show remote branches.

// branch_picker.rs:L822:C017
// /// When we display list of branches/remotes

// branch_picker.rs:L824:C018
// /// When we set an url to create a new remote

// branch_picker.rs:L826:C019
// /// When we confirm the new remote url (after NewRemote)

// branch_picker.rs:L828:C020
// /// When we set a new branch to create

// branch_picker.rs:L862:C021
// // Git only reports these cases via localized stderr, so this best-effort check

// branch_picker.rs:L863:C022
// // may miss some locales and fall back to the raw error toast.

// branch_picker.rs:L904:C023
// // Git always force-deletes remote-tracking refs (`git branch -dr` skips the

// branch_picker.rs:L905:C024
// // merged check), so there is no separate force delete to offer for them.

// branch_picker.rs:L985:C025
// // Tracked remote branches are:

// branch_picker.rs:L986:C026
// // - collapsed when checking out to avoid detaching HEAD.

// branch_picker.rs:L987:C027
// // - kept when selecting a diff base because they may point to a different commit.

// branch_picker.rs:L1541:C028
// // Only transition to NewBranch/NewRemote states when we only show their list item

// branch_picker.rs:L1542:C029
// // Otherwise, stay in List state so footer buttons remain visible

// branch_picker.rs:L1639:C030
// // returning early to prevent dismissing the modal, so a user can enter

// branch_picker.rs:L1640:C031
// // a remote name first.
