// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Indexed original production comments.
// Adapted explanations also accompany the translated executable logic.
module markdownpreview

// markdown_preview_view.rs:L85:C001
// /// Search results depend on the parsed markdown, which lags behind the source while a

// markdown_preview_view.rs:L86:C002
// /// background parse is in flight. Tracked so matches can be invalidated once it lands.

// markdown_preview_view.rs:L93:C003
// /// The preview will always show the contents of the provided editor.

// markdown_preview_view.rs:L95:C004
// /// The preview will "follow" the currently active editor.

// markdown_preview_view.rs:L219:C005
// // Check if there's already a following preview

// markdown_preview_view.rs:L307:C006
// // Only look for independent (Default mode) previews, not Follow previews.

// markdown_preview_view.rs:L308:C007
// // Match by buffer entity rather than editor entity so the lookup survives

// markdown_preview_view.rs:L309:C008
// // workspace restoration, where the preview's bound editor may differ from

// markdown_preview_view.rs:L310:C009
// // the editor the user is currently invoking the action on even though both

// markdown_preview_view.rs:L311:C010
// // wrap the same source buffer.

// markdown_preview_view.rs:L449:C011
// // After workspace restoration the bound editor may be an orphan that

// markdown_preview_view.rs:L450:C012
// // wraps the right buffer but isn't the canonical Editor instance in

// markdown_preview_view.rs:L451:C013
// // any pane. Re-binding to the workspace's editor for our buffer is

// markdown_preview_view.rs:L452:C014
// // what restores cursor-driven scroll sync — `SelectionsChanged` only

// markdown_preview_view.rs:L453:C015
// // fires from the editor the user actually interacts with.

// markdown_preview_view.rs:L454:C016
// //

// markdown_preview_view.rs:L455:C017
// // Subscribing to `workspace::Event` (rather than `observe`) keeps the

// markdown_preview_view.rs:L456:C018
// // rebind check off the cursor-move hot path; `observe` would fire on

// markdown_preview_view.rs:L457:C019
// // every workspace `cx.notify`.

// markdown_preview_view.rs:L656:C020
// // if there is already a task to update the ui and the current task is also debounced (not high priority), do nothing

// markdown_preview_view.rs:L680:C021
// // Wait for the user to stop typing

// markdown_preview_view.rs:L826:C022
// /// The absolute path of the file that is currently being previewed.

// markdown_preview_view.rs:L941:C023
// // Scroll no more than the rough equivalent of a large headline

// markdown_preview_view.rs:L960:C024
// // Scroll no more than the rough equivalent of a large headline

// markdown_preview_view.rs:L1043:C025
// // Re-adding the source emits `ItemAdded`; suppress its automatic preview for the editor's lifetime.

// markdown_preview_view.rs:L1074:C026
// /// Returns the theme chosen in `markdown_preview.theme`, or `None` if the

// markdown_preview_view.rs:L1075:C027
// /// user hasn't set one or it can't be resolved.

// markdown_preview_view.rs:L1310:C028
// // Only `://` URLs skip local handling (a scheme check would misclassify `main.rs:2`); ambiguous links like `tel:123` are tried as files first, then fall back to the URL handler.

// markdown_preview_view.rs:L1583:C029
// // A second leading separator leaves a rooted path, which would replace

// markdown_preview_view.rs:L1584:C030
// // the workspace root when joined.

// markdown_preview_view.rs:L1675:C031
// // Like editor tabs, the title is only the file name, since `tab_content_text` can be a

// markdown_preview_view.rs:L1676:C032
// // full path for files outside the project. The directories needed to tell apart files

// markdown_preview_view.rs:L1677:C033
// // with the same name are shown in the description.

// markdown_preview_view.rs:L1736:C034
// // Save As writes the source file, so suggest its name rather than the tab text, which can be a

// markdown_preview_view.rs:L1737:C035
// // full path for files outside the project.

// markdown_preview_view.rs:L1836:C036
// // The preview is not the owner of the source editor's buffer, so force-closing it should not discard editor changes.

// markdown_preview_view.rs:L2195:C037
// /// `non_rendered_ranges` must be sorted by start and disjoint, as returned by

// markdown_preview_view.rs:L2196:C038
// /// [`Markdown::non_rendered_source_ranges`]. Matches may arrive in any order.
