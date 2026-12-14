module editorscroll

// Complete production comment archive from the pinned Rust source.

// Rust source line 64
/// In the split diff view, the two sides share a ScrollAnchor using this struct.

// Rust source line 65
/// Either side can set a ScrollAnchor that points to its own multibuffer, and we store the ID of the display map

// Rust source line 66
/// that the last-written anchor came from so that we know how to resolve it to a DisplayPoint.

// Rust source line 67
///

// Rust source line 68
/// For normal editors, this just acts as a wrapper around a ScrollAnchor.

// Rust source line 142
/// Value to be used for clamping the x component of the SharedScrollAnchor's offset.

// Rust source line 143
///

// Rust source line 144
/// We store this outside the SharedScrollAnchor so that the two sides of a split diff can share

// Rust source line 145
/// a horizontal scroll offset that may be out of range for one of the editors (when one side is wider than the other).

// Rust source line 146
/// Each side separately clamps the x component using its own scroll_max_x when reading from the SharedScrollAnchor.

// Rust source line 149
/// The second element indicates whether the autoscroll request is local

// Rust source line 150
/// (true) or remote (false). Local requests are initiated by user actions,

// Rust source line 151
/// while remote requests come from external sources.

// Rust source line 216
/// Get a ScrollAnchor whose `anchor` field is guaranteed to point into the multibuffer for the provided snapshot.

// Rust source line 217
///

// Rust source line 218
/// For normal editors, this just retrieves the internal ScrollAnchor and is lossless. When the editor is part of a split diff,

// Rust source line 219
/// we may need to translate the anchor to point to the "native" multibuffer first. That translation is lossy,

// Rust source line 220
/// so this method should be used sparingly---if you just need a scroll position or display point, call the appropriate helper method instead,

// Rust source line 221
/// since they can losslessly handle the case where the ScrollAnchor was last set from the other side.

// Rust source line 662
/// Scrolls so that `row` is at the top of the editor view.

// Rust source line 819
// If the user has a preferred line length, and has the editor

// Rust source line 820
// configured to wrap at the preferred line length, or bounded to it,

// Rust source line 821
// use that value over the visible column count. This was mostly done so

// Rust source line 822
// that tests could actually be written for vim's `z l`, `z h`, `z

// Rust source line 823
// shift-l` and `z shift-h` commands, as there wasn't a good way to

// Rust source line 824
// configure the editor to only display a certain number of columns. If

// Rust source line 825
// that ever happens, this could probably be removed.

// Rust source line 833
// If the scroll position is currently at the left edge of the document

// Rust source line 834
// (x == 0.0) and the intent is to scroll right, the gutter's margin

// Rust source line 835
// should first be added to the current position, otherwise the cursor

// Rust source line 836
// will end at the column position minus the margin, which looks off.

// Rust source line 909
/// Returns an ordering. The newest selection is:

// Rust source line 910
///     Ordering::Equal => on screen

// Rust source line 911
///     Ordering::Less => above or to the left of the screen

// Rust source line 912
///     Ordering::Greater => below or to the right of the screen
