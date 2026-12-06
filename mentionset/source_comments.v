module mentionset

// Complete production-source comments, including the comments attached to translated async and render paths.
/// Creates the appropriate confirmation task for a mention based on its URI type.
/// This is used when pasting mention links to properly load their content.
/// Returns the resolved mention for a crease, if any.
// Notify the user if we failed to load the mentioned context
// Remove mention
// Built-in skills have synthetic paths that don't exist on disk;
// serve their content directly from the compiled-in data.
// Project skills may be on a remote machine, so read them through the project.
// So are global skills in remote projects. Otherwise global skills are local,
// even if a worktree contains their path.
// Take this explanation with a grain of salt but, with creases being
// inserted, GPUI's recomputes the editor layout in the next frames, so
// directly calling `editor.request_autoscroll` wouldn't work as
// expected. We're leveraging `cx.on_next_frame` to wait 2 frames and
// ensure that the layout has been recalculated so that the autoscroll
// request actually shows the cursor's new position.
/// A project skill's source is its worktree's root name.
/// Computes disambiguated labels for a set of mentions, so that mentions sharing
/// a base name get extra context (parent path components, skill source) to tell
/// them apart. Same approach as buffer tab titles and the sidebar.
/// Labels for each URI, in input order. Duplicate URIs are collapsed first, so a
/// mention added twice keeps its base name instead of being escalated to its
/// full path by the collision-resolution loop.
/// Inserts a list of images into the editor as context mentions.
/// This is the shared implementation used by both paste and file picker operations.
// Case-insensitive so that e.g. `foo.PNG` is recognized the same as `foo.png`.
// SVG is excluded because it is handled separately.
// Only handle paste if the first clipboard entry is an image or file path.
// If text comes first, return None so the caller falls through to text paste.
// This respects the priority order set by the source application.
// When this handles the paste, the caller stops the editor's own text paste, so fall
// back to pasting the clipboard's text (e.g. non-image file paths) if no images load.
// A bitmap and image files in the clipboard are usually the same image (e.g. a
// screenshot saved to a temporary file), so only load files when there's no bitmap.
