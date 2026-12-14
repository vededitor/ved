// SPDX-License-Identifier: Apache-2.0
module gpuitext

// Exact original comment tokens, keyed by pinned source line.
// Rust source line 21
/// An [`Element`] that renders text.

// Rust source line 22
///

// Rust source line 23
/// In general, [`Text`] objects should be created via the [`text`] macro:

// Rust source line 24
/// ```rust

// Rust source line 25
/// # use gpui::*;

// Rust source line 26
/// # fn render() -> impl IntoElement {

// Rust source line 27
/// div().child(text!("hello"))

// Rust source line 28
/// # }

// Rust source line 29
/// ```

// Rust source line 30
/// ## IDs and Accessibility

// Rust source line 31
///

// Rust source line 32
/// [`Text`] elements have an ID. This ID is primarily used to produce nodes in

// Rust source line 33
/// the accessibility tree, which allows the text to be visible to screen

// Rust source line 34
/// readers and other assistive technologies.

// Rust source line 35
///

// Rust source line 36
/// This ID is stable across frames. If the same text, with the same ID, is

// Rust source line 37
/// present in two consecutive frames, no updates are reported to the screen

// Rust source line 38
/// reader. If the text changes, but the ID stays the same, then the screen

// Rust source line 39
/// reader will be notified that a text node's content has changed. **However**,

// Rust source line 40
/// if the ID changes, then the screen reader will be notified that a node has

// Rust source line 41
/// been removed, and a new node has been added.

// Rust source line 42
///

// Rust source line 43
/// When using the [`text`] macro, each invocation of the macro will get a

// Rust source line 44
/// unique ID, derived from its position in the source code (filename, line, and

// Rust source line 45
/// column). For example:

// Rust source line 46
/// ```rust

// Rust source line 47
/// # use gpui::*;

// Rust source line 48
/// let x = text!("hello");

// Rust source line 49
/// let y = text!("hello");

// Rust source line 50
/// // not equal, because different `text!` invocations produced them

// Rust source line 51
/// assert_ne!(x.id(), y.id());

// Rust source line 52
///

// Rust source line 53
/// fn make_text(s: &str) -> Text { text!(s) }

// Rust source line 54
/// let x = make_text("hello");

// Rust source line 55
/// let y = make_text("hello");

// Rust source line 56
/// // equal, because the same `text!` invocation produced them

// Rust source line 57
/// assert_eq!(x.id(), y.id());

// Rust source line 58
/// ```

// Rust source line 59
/// When the contents of an invocation of [`text`] do not change, this

// Rust source line 60
/// distinction is less relevant (with the caveat that you still need to take

// Rust source line 61
/// care to ensure that duplicate IDs do not appear).

// Rust source line 62
///

// Rust source line 63
/// However, when a [`text`] invocation's argument *does* change, you should

// Rust source line 64
/// consider whether this change should be reported as a node "updating its

// Rust source line 65
/// contents", or an old node being destroyed and a new node being created.

// Rust source line 73
/// Create a new [`Text`] element with a specific ID.

// Rust source line 74
///

// Rust source line 75
/// If you want a unique ID to be assigned automatically, use the [`text`]

// Rust source line 76
/// macro. The docs for [`Text`] have more detail about choosing IDs.

// Rust source line 82
/// Create a new [`Text`] element that is inaccessible to screen readers.

// Rust source line 83
///

// Rust source line 84
/// In order for text to be accessible to screen readers, it must have an ID

// Rust source line 85
/// provided. If you want text to be accessible, either use [`text`] to have

// Rust source line 86
/// an ID automatically assigned, or use [`Text::new`] to manually assign an

// Rust source line 87
/// ID.

// Rust source line 88
///

// Rust source line 89
/// This function is intended for use inside custom UI components, where

// Rust source line 90
/// accessible properties may be set on parent containers.

// Rust source line 96
/// The ID of this [`Text`] element.

// Rust source line 102
/// Produce a new [`Text`] with the given `id`.

// Rust source line 108
/// The text that this [`Text`] element will display.

// Rust source line 128
/// Trivial hash function for the location information produced by the [`text`]

// Rust source line 129
/// macro. Not covered by semver guarantees. Performance is not particularly

// Rust source line 130
/// significant because it's only used on small strings in const contexts.

// Rust source line 147
/// Create a new [`Text`] element.

// Rust source line 148
///

// Rust source line 149
/// ```rust

// Rust source line 150
/// # use gpui::*;

// Rust source line 151
/// let a = text!("hello");

// Rust source line 152
/// let b = text!(id = "farewell-message", "hello");

// Rust source line 153
///

// Rust source line 154
/// ```

// Rust source line 155
///

// Rust source line 156
/// Text created with this macro is *accessible*. The macro generates an ID

// Rust source line 157
/// based on the source location. See the docs for [`Text`] for a more in-depth

// Rust source line 158
/// explanation of the significance of the ID of a [`Text`] element.

// Rust source line 362
/// Renders text with runs of different styles.

// Rust source line 363
///

// Rust source line 364
/// Callers are responsible for setting the correct style for each run.

// Rust source line 365
/// For text with a uniform style, you can usually avoid calling this constructor

// Rust source line 366
/// and just pass text directly.

// Rust source line 376
/// Construct a new styled text element from the given string.

// Rust source line 387
/// Get the layout for this element. This can be used to map indices to pixels and vice versa.

// Rust source line 392
/// Set the styling attributes for the given text, as well as

// Rust source line 393
/// as any ranges of text that have had their style customized.

// Rust source line 407
/// Set the styling attributes for the given text, as well as

// Rust source line 408
/// as any ranges of text that have had their style customized.

// Rust source line 456
/// Override the font family for specific byte ranges of the text.

// Rust source line 457
///

// Rust source line 458
/// This is resolved lazily at layout time, so the overrides are applied

// Rust source line 459
/// on top of the inherited text style from the parent element.

// Rust source line 460
/// Can be combined with [`with_highlights`](Self::with_highlights).

// Rust source line 461
///

// Rust source line 462
/// The overrides must be sorted by range start and non-overlapping.

// Rust source line 463
/// Each override range must fall on character boundaries.

// Rust source line 501
/// Set the text runs for this piece of text.

// Rust source line 580
/// The Layout for TextElement. This can be used to map indices to pixels and vice versa.

// Rust source line 601
/// What a text element's size depends on, and where its measurement is stored for

// Rust source line 602
/// painting.

// Rust source line 615
/// Takes over the lines `previous` measured, so a text element that hasn't changed

// Rust source line 616
/// since the last frame can paint without being measured again.

// Rust source line 628
// Whoever holds the previous frame's layout, such as an element reading it in an

// Rust source line 629
// event handler, keeps it; otherwise it is moved rather than copied.

// Rust source line 648
/// Measures the text. The size only depends on the measure's inputs and the space

// Rust source line 649
/// given, never on what was measured before.

// Rust source line 650
///

// Rust source line 651
/// The final measurement's lines (`final_layout`, made after any sizing probes) are

// Rust source line 652
/// kept for painting, since Taffy may serve that measurement from its cache instead

// Rust source line 653
/// of measuring again, and a probe's lines would be painted in bounds that weren't

// Rust source line 654
/// computed from them.

// Rust source line 711
// Taking a wrapper from the pool locks it twice and moves its

// Rust source line 712
// character width cache around, so only do it when truncating.

// Rust source line 733
// The truncation decision below sums per-character advances,

// Rust source line 734
// which overestimates the shaped width (no kerning), truncating

// Rust source line 735
// text that fits exactly in its measured width. Skip truncation

// Rust source line 736
// whenever the honestly-shaped text fits; the shaping result

// Rust source line 737
// comes from the line layout cache when the same text was

// Rust source line 738
// already measured untruncated this frame.

// Rust source line 754
// Text that fails to shape is measured as empty.

// Rust source line 761
// Wrap if we know the width.

// Rust source line 762
// Limit the number of lines if line_clamp is set.

// Rust source line 873
/// Paints the backgrounds of the text runs without the glyphs, so that callers can paint

// Rust source line 874
/// content, such as highlights, between the backgrounds and the text. Follow it with

// Rust source line 875
/// [`Self::paint_foreground`] to paint the glyphs.

// Rust source line 880
/// Paints the glyphs and decorations of the text without the run backgrounds.

// Rust source line 930
/// Get the byte index into the input of the pixel position.

// Rust source line 964
/// Get the pixel position for the given byte index.

// Rust source line 995
/// Retrieve the layout for the line containing the given byte index.

// Rust source line 1018
/// Retrieve all line layouts in source order.

// Rust source line 1030
/// The bounds of this layout.

// Rust source line 1035
/// The line height for this layout.

// Rust source line 1040
/// The UTF-8 length of the underlying text.

// Rust source line 1045
/// The text for this layout.

// Rust source line 1057
/// The text for this layout (with soft-wraps as newlines)

// Rust source line 1075
// Remove trailing newline

// Rust source line 1081
/// A text element that can be interacted with.

// Rust source line 1107
/// InteractiveTest is a wrapper around StyledText that adds mouse interactions.

// Rust source line 1109
/// Creates a new InteractiveText from the given text.

// Rust source line 1122
/// on_click is called when the user clicks on one of the given ranges, passing the index of

// Rust source line 1123
/// the clicked range.

// Rust source line 1141
/// on_hover is called when the mouse moves over a character within the text, passing the

// Rust source line 1142
/// index of the hovered character, or None if the mouse leaves the text.

// Rust source line 1151
/// tooltip lets you specify a tooltip for a given character index in the string.

// Rust source line 1211
// If there is no longer a tooltip builder, remove the active tooltip.

// Rust source line 1328
// Use bounds instead of testing hitbox since this is called during prepaint.
