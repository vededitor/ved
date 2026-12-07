// SPDX-License-Identifier: GPL-3.0-or-later
module pickerpreview

// Exact comment inventory from the pinned Rust production source.
//! The editor-backed implementation of [`picker::PreviewBackend`].
/// When set show a text message instead of a preview
// An empty-EOF match should keep highlighting one row even after it gains text.
/// Store the load preview task so we have only one at the time
// Later narrowed per buffer
// We want editing to happen in the multibuffer not in the modal. The editor acts
// as one big <send to multibuffer> button.
// needed for line numbers
// picker starts with no results.
// show the preview editor
// scrolling can offset things;
// A zero-column endpoint excludes its row unless it is Max.
/// Keep the scroll as far left as possible while showing the match.
/// Vertically center the match as much as possible
// There is at most one highlighted match in the preview, so take the
// first background highlight range as the match to focus.
// `with_highlights` inherits the container's text style (set below),
// while keeping the message's own highlights (e.g. the file path in
// the file finder's "Create new file" entry).
