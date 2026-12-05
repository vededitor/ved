// SPDX-License-Identifier: GPL-3.0-or-later
// All production comment tokens, preserved with their original source locations.
module divinspector

// Rust line 30
/// Path used for unsaved buffer that contains style json. To support the json language server, this

// Rust line 31
/// matches the name used in the generated schemas.

// Rust line 43
/// Value of `DivInspectorState.base_style` when initially picked.

// Rust line 45
/// Portion of `initial_style` that can't be converted to rust code.

// Rust line 47
/// Edits the user has made to the json buffer: `json_editor - (unconvertible_style + rust_editor)`.

// Rust line 49
/// Error to display from parsing the json, or if serialization errors somehow occur.

// Rust line 51
/// Currently selected completion.

// Rust line 53
/// Range that will be replaced by the completion if selected.

// Rust line 82
// Open the buffers once, so they can then be used for each editor.

// Rust line 87
// Open the JSON style buffer in the inspector-specific project, so that it runs the

// Rust line 88
// JSON language server.

// Rust line 92
// Create Rust style buffer without adding it to the project / buffer_store, so that

// Rust line 93
// Rust Analyzer doesn't get started for it.

// Rust line 110
// Initialize editors immediately instead of waiting for

// Rust line 111
// `update_inspected_element`. This avoids continuing to show

// Rust line 112
// "Loading..." until the user moves the mouse to a different element.

// Rust line 226
// The serialization of `DefiniteLength::Fraction` does not perfectly

// Rust line 227
// roundtrip because with f32, `(x / 100.0 * 100.0) == x` is not always

// Rust line 228
// true (such as for `p_1_3`). This can cause these values to

// Rust line 229
// erroneously appear in `json_style_overrides` since they are not

// Rust line 230
// perfectly equal. Roundtripping before `subtract` fixes this.

// Rust line 366
// Preserve parts of the json style which do not come from the unconvertible style or rust

// Rust line 367
// style. This way user edits to the json style are preserved when they are not overridden

// Rust line 368
// by the rust style.

// Rust line 369
//

// Rust line 370
// This results in a behavior where user changes to the json style that do overlap with the

// Rust line 371
// rust style will get set to the rust style when the user edits the rust style. It would be

// Rust line 372
// possible to update the rust style when the json style changes, but this is undesirable

// Rust line 373
// as the user may be working on the actual code in the rust style.

// Rust line 611
// Include StyledExt methods first so that those methods take precedence.
