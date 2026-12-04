// SPDX-License-Identifier: GPL-3.0-or-later
// Complete production-comment ledger from the pinned wrap_map.rs.
module wrapmap

// Rust source line 42
/// Handles soft wrapping of text.

// Rust source line 43
///

// Rust source line 44
/// See the [`display_map` module documentation](crate::display_map) for more information.

// Rust source line 520
// Fast path: without existing wraps, interpolation is a passthrough over the new tab snapshot.

// Rust source line 1014
/// Try to find a TabRow start that is also a WrapRow start

// Rust source line 1015
/// Every TabRow start is a WrapRow start

// Rust source line 1033
//                          real newline     fake          fake

// Rust source line 1034
// text:      helloworldasldlfjasd\njdlasfalsk\naskdjfasdkfj\n

// Rust source line 1035
// dimensions v       v           v            v            v

// Rust source line 1036
// transforms |-------|-----NW----|-----W------|-----W------|

// Rust source line 1037
// cursor    ^        ^^^^^^^^^^^^^                          ^

// Rust source line 1038
//                               (^)           ^^^^^^^^^^^^^^

// Rust source line 1039
// point:                                            ^

// Rust source line 1040
// point(col_zero):                           (^)

// Rust source line 1044
// this transform only has real linefeeds

// Rust source line 1046
// is the wrap just before the end of the transform a tab row?

// Rust source line 1047
// thats only if this transform has at least one newline

// Rust source line 1048
//

// Rust source line 1049
// "this wrap row is a tab row" <=> self.to_tab_point(WrapPoint::new(wrap_row, 0)).column() == 0

// Rust source line 1051
// Note on comparison:

// Rust source line 1052
// We have code that relies on this to be row > 1

// Rust source line 1053
// It should work with row >= 1 but it does not :(

// Rust source line 1054
//

// Rust source line 1055
// That means that if every line is wrapped we walk back all the

// Rust source line 1056
// way to the start. Which invalidates the entire state triggering

// Rust source line 1057
// a full re-render.

// Rust source line 1163
/// Resets the cursor to the start so it can seek backward again.

// Rust source line 1217
// Exclude newline starting prior to the desired row.

// Rust source line 1221
// Exclude soft indentation ending after the desired row.

// Rust source line 1477
// This code relies on reusing allocations from the Vec<_> - at the time of writing .flatten() prevents them.

// Rust source line 1484
// Skip this edit, it's merged

// Rust source line 1487
// Yield the previous edit
