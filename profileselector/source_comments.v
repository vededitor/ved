// SPDX-License-Identifier: GPL-3.0-or-later
// All production comments from the pinned profile_selector.rs, in source order.
module profileselector

/// Trait for types that can provide and manage agent profiles
/// Get the current profile ID
/// Set the profile ID
/// Check if profiles are supported in the current context (e.g. if the model that is selected has tool support)
/// Check if there is a model selected in the current context.
/// Set the profile the user picked and save it as the default for new
/// threads. A thread-only pick makes the thread thread-only, which saves
/// nothing.
/// Whether the current workspace is restricted (has untrusted worktrees).
///
/// In a restricted workspace, profiles that enable tools forbidden in
/// restricted mode are flagged, and the active built-in `write`/`ask`
/// profiles are downgraded to `minimal`.
/// Whether the active profile has been downgraded to `minimal` because the
/// workspace is restricted (i.e. the user selected `write`/`ask`, but those
/// profiles aren't honored while restricted).
// The thread's profile can change without a pick, and the highlighted
// row is what Enter picks when the picker opens, so it has to be in view.
// Warn when the active profile is affected by a restricted workspace:
// either it was downgraded to `minimal`, or it still enables tools that
// are forbidden while restricted.
/// Tools enabled by a profile that are forbidden while the workspace is
/// restricted. Returns an empty list for profiles that are safe to use.
// The warning details are merged into the documentation aside,
// so hovering either the row or the icon shows a single popup.
// Nothing to show: no description and no restricted-tool warning.
