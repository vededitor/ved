// SPDX-License-Identifier: Apache-2.0
module gpuistyle

// Exact original comment tokens, keyed by pinned source line.
// Rust source line 19
/// Use this struct for interfacing with the 'debug_below' styling from your own elements.

// Rust source line 20
/// If a parent element has this style set on it, then this struct will be set as a global in

// Rust source line 21
/// GPUI.

// Rust source line 28
/// How to fit the image into the bounds of the element.

// Rust source line 30
/// The image will be stretched to fill the bounds of the element.

// Rust source line 32
/// The image will be scaled to fit within the bounds of the element.

// Rust source line 34
/// The image will be scaled to cover the bounds of the element.

// Rust source line 36
/// The image will be scaled down to fit within the bounds of the element.

// Rust source line 38
/// The image will maintain its original size.

// Rust source line 43
/// Get the bounds of the image within the given bounds.

// Rust source line 77
// Check if the image is larger than the bounds in either dimension.

// Rust source line 79
// If the image is larger, use the same logic as Contain to scale it down.

// Rust source line 100
// If the image is smaller than or equal to the container, display it at its original size,

// Rust source line 101
// centered within the container.

// Rust source line 141
/// The minimum size of a column or row in a grid layout

// Rust source line 146
/// The column or row size may be 0

// Rust source line 149
/// The column or row size can be determined by the min content

// Rust source line 151
/// The column or row size can be determined by the max content

// Rust source line 155
/// A simplified representation of the grid-template-* value

// Rust source line 171
/// How this template directive should be repeated

// Rust source line 173
/// The minimum size in the repeat(<>, minmax(_, 1fr)) equation

// Rust source line 177
/// The CSS styling that can be applied to an element via the `Styled` trait

// Rust source line 181
/// What layout strategy should be used?

// Rust source line 184
/// Should the element be painted on screen?

// Rust source line 187
// Overflow properties

// Rust source line 188
/// How children overflowing their container should affect layout

// Rust source line 191
/// How much space (in points) should be reserved for the scrollbars of `Overflow::Scroll` and `Overflow::Auto` nodes.

// Rust source line 193
/// Whether both x and y axis should be scrollable at the same time.

// Rust source line 195
/// Whether scrolling should be restricted to the input gesture's axis.

// Rust source line 196
///

// Rust source line 197
/// Pixel-based scroll gestures are locked to their initially dominant axis. The lock may be

// Rust source line 198
/// released when the gesture changes direction strongly. Touch phases delimit gestures when

// Rust source line 199
/// available, with a timeout fallback for platforms that only emit moved events.

// Rust source line 200
///

// Rust source line 201
/// This also prevents input from being remapped to another axis. For example, horizontal input

// Rust source line 202
/// will not scroll a container that only has vertical overflow enabled. Mouse wheel platforms

// Rust source line 203
/// typically report ordinary wheel input on the Y axis and Shift-modified input on the X axis.

// Rust source line 204
///

// Rust source line 205
/// ## Motivation

// Rust source line 206
///

// Rust source line 207
/// On the web when scrolling with the mouse wheel, scrolling up and down will always scroll the Y axis, even when

// Rust source line 208
/// the mouse is over a horizontally-scrollable element.

// Rust source line 209
///

// Rust source line 210
/// The only way to scroll horizontally is to hold down `Shift` while scrolling, which then changes the scroll axis

// Rust source line 211
/// to the X axis.

// Rust source line 212
///

// Rust source line 213
/// Currently, GPUI operates differently from the web in that it will scroll an element in either the X or Y axis

// Rust source line 214
/// when scrolling with just the mouse wheel. This causes problems when scrolling in a vertical list that contains

// Rust source line 215
/// horizontally-scrollable elements, as when you get to the horizontally-scrollable elements the scroll will be

// Rust source line 216
/// hijacked.

// Rust source line 217
///

// Rust source line 218
/// Ideally we would match the web's behavior and not have a need for this, but right now we're adding this opt-in

// Rust source line 219
/// style property to limit the potential blast radius.

// Rust source line 222
// Position properties

// Rust source line 223
/// What should the `position` value of this struct use as a base offset?

// Rust source line 225
/// How should the position of this element be tweaked relative to the layout defined?

// Rust source line 229
// Size properties

// Rust source line 230
/// Sets the initial size of the item

// Rust source line 233
/// Controls the minimum size of the item

// Rust source line 236
/// Controls the maximum size of the item

// Rust source line 239
/// Sets the preferred aspect ratio for the item. The ratio is calculated as width divided by height.

// Rust source line 242
// Spacing Properties

// Rust source line 243
/// How large should the margin be on each side?

// Rust source line 246
/// How large should the padding be on each side?

// Rust source line 249
/// How large should the border be on each side?

// Rust source line 253
// Alignment properties

// Rust source line 254
/// How this node's children aligned in the cross/block axis?

// Rust source line 256
/// How this node should be aligned in the cross/block axis. Falls back to the parents [`AlignItems`] if not set

// Rust source line 258
/// How should content contained within this item be aligned in the cross/block axis

// Rust source line 260
/// How should contained within this item be aligned in the main/inline axis

// Rust source line 262
/// How large should the gaps between items in a flex container be?

// Rust source line 266
// Flexbox properties

// Rust source line 267
/// Which direction does the main axis flow in?

// Rust source line 269
/// Should elements wrap, or stay in a single line?

// Rust source line 271
/// Sets the initial main axis size of the item

// Rust source line 273
/// The relative rate at which this item grows when it is expanding to fill space, 0.0 is the default value, and this value must be positive.

// Rust source line 275
/// The relative rate at which this item shrinks when it is contracting to fit into space, 1.0 is the default value, and this value must be positive.

// Rust source line 278
/// The fill color of this element

// Rust source line 281
/// The border color of this element

// Rust source line 284
/// The border style of this element

// Rust source line 287
/// The radius of the corners of this element

// Rust source line 291
/// Box shadow of the element

// Rust source line 294
/// The text style of this element

// Rust source line 298
/// The mouse cursor style shown when the mouse pointer is over an element.

// Rust source line 301
/// The opacity of this element

// Rust source line 304
/// The grid columns of this element

// Rust source line 305
/// Roughly equivalent to the Tailwind `grid-cols-<number>`

// Rust source line 308
/// The row span of this element

// Rust source line 309
/// Equivalent to the Tailwind `grid-rows-<number>`

// Rust source line 312
/// The grid location of this element

// Rust source line 315
/// Whether to draw a red debugging outline around this element

// Rust source line 319
/// Whether to draw a red debugging outline around this element and all of its conforming children

// Rust source line 331
/// The grid location of this element

// Rust source line 337
/// The value of the visibility property, similar to the CSS property `visibility`

// Rust source line 340
/// The element should be drawn as normal.

// Rust source line 343
/// The element should not be drawn, but should still take up space in the layout.

// Rust source line 347
/// The possible values of the box-shadow property

// Rust source line 350
/// What color should the shadow have?

// Rust source line 352
/// How should it be offset from its element?

// Rust source line 354
/// How much should the shadow be blurred?

// Rust source line 356
/// How much should the shadow spread?

// Rust source line 358
/// Whether this is an inset shadow (drawn inside the element's bounds).

// Rust source line 363
/// Creates a new [`BoxShadow`] with the given offset and color, matching the order

// Rust source line 364
/// of the CSS `box-shadow` property. Use the builder methods to set blur radius,

// Rust source line 365
/// spread radius, and inset.

// Rust source line 376
/// Sets the shadow blur radius.

// Rust source line 382
/// Sets the shadow spread radius.

// Rust source line 388
/// Marks the shadow as inset (drawn inside the element's bounds).

// Rust source line 395
/// How to handle whitespace in text

// Rust source line 398
/// Normal line wrapping when text overflows the width of the element

// Rust source line 401
/// No line wrapping, text will overflow the width of the element

// Rust source line 405
/// How to truncate text that overflows the width of the element

// Rust source line 408
/// Truncate the text at the end when it doesn't fit, and represent this truncation by

// Rust source line 409
/// displaying the provided string (e.g., "very long te…").

// Rust source line 411
/// Truncate the text at the start when it doesn't fit, and represent this truncation by

// Rust source line 412
/// displaying the provided string at the beginning (e.g., "…ong text here").

// Rust source line 413
/// Typically more adequate for file paths where the end is more important than the beginning.

// Rust source line 415
/// Truncate the text in the middle when it doesn't fit, preserving both the start and end

// Rust source line 416
/// of the string (e.g., "long fi…name.rs"). Useful for filenames where both the prefix

// Rust source line 417
/// and the extension are important context.

// Rust source line 421
/// How to align text within the element

// Rust source line 424
/// Align the text to the left of the element

// Rust source line 428
/// Center the text within the element

// Rust source line 431
/// Align the text to the right of the element

// Rust source line 435
/// The properties that can be used to style text in GPUI

// Rust source line 439
/// The color of the text

// Rust source line 442
/// The font family to use

// Rust source line 445
/// The font features to use

// Rust source line 448
/// The fallback fonts to use

// Rust source line 451
/// The font size to use, in pixels or rems.

// Rust source line 454
/// The line height to use, in pixels or fractions

// Rust source line 457
/// The font weight, e.g. bold

// Rust source line 460
/// The font style, e.g. italic

// Rust source line 463
/// The background color of the text

// Rust source line 466
/// The underline style of the text

// Rust source line 469
/// The strikethrough style of the text

// Rust source line 472
/// How to handle whitespace in the text

// Rust source line 475
/// The text should be truncated if it overflows the width of the element

// Rust source line 478
/// How the text should be aligned within the element

// Rust source line 481
/// The number of lines to display before truncating the text

// Rust source line 489
// todo(linux) make this configurable or choose better default

// Rust source line 509
/// Create a new text style with the given highlighting applied.

// Rust source line 542
/// Get the font configured for this text style.

// Rust source line 553
/// Returns the rounded line height in pixels.

// Rust source line 558
/// Convert this text style into a [`TextRun`], for the given length of the text.

// Rust source line 577
/// A highlight style to apply, similar to a `TextStyle` except

// Rust source line 578
/// for a single font, uniformly sized and spaced text.

// Rust source line 581
/// The color of the text

// Rust source line 584
/// The font weight, e.g. bold

// Rust source line 587
/// The font style, e.g. italic

// Rust source line 590
/// The background color of the text

// Rust source line 593
/// The underline style of the text

// Rust source line 596
/// The underline style of the text

// Rust source line 599
/// Similar to the CSS `opacity` property, this will cause the text to be less vibrant.

// Rust source line 620
/// Returns true if the style is visible and the background is opaque.

// Rust source line 627
/// Get the text style in this element style.

// Rust source line 636
/// Get the content mask for this element style, based on the given bounds.

// Rust source line 637
/// If the element does not hide its overflow, this will return `None`.

// Rust source line 666
// x and y both visible

// Rust source line 668
// x visible, y hidden

// Rust source line 673
// x hidden, y visible

// Rust source line 678
// both hidden

// Rust source line 687
/// Paints the background of an element styled with this style.

// Rust source line 793
// Alignment

// Rust source line 798
// Flexbox

// Rust source line 824
/// The properties that can be applied to an underline.

// Rust source line 829
/// The thickness of the underline.

// Rust source line 832
/// The color of the underline.

// Rust source line 835
/// Whether the underline should be wavy, like in a spell checker.

// Rust source line 839
/// The properties that can be applied to a strikethrough.

// Rust source line 844
/// The thickness of the strikethrough.

// Rust source line 847
/// The color of the strikethrough.

// Rust source line 851
/// The kinds of fill that can be applied to a shape.

// Rust source line 854
/// A solid color fill.

// Rust source line 859
/// Unwrap this fill into a solid color, if it is one.

// Rust source line 860
///

// Rust source line 861
/// If the fill is not a solid color, this method returns `None`.

// Rust source line 914
/// Create a highlight style with just a color

// Rust source line 921
/// Blend this highlight style with another.

// Rust source line 922
/// Non-continuous properties, like font_weight and font_style, are overwritten.

// Rust source line 989
/// Combine and merge the highlights and ranges in the two iterators.

// Rust source line 1032
/// Used to control how child nodes are aligned.

// Rust source line 1033
/// For Flexbox it controls alignment in the cross axis

// Rust source line 1034
/// For Grid it controls alignment in the block axis

// Rust source line 1035
///

// Rust source line 1036
/// [MDN](https://developer.mozilla.org/en-US/docs/Web/CSS/align-items)

// Rust source line 1038
// Copy of taffy::style type of the same name, to derive JsonSchema.

// Rust source line 1040
/// Items are packed toward the start of the axis

// Rust source line 1042
/// Items are packed toward the end of the axis

// Rust source line 1044
/// Items are packed towards the flex-relative start of the axis.

// Rust source line 1045
///

// Rust source line 1046
/// For flex containers with flex_direction RowReverse or ColumnReverse this is equivalent

// Rust source line 1047
/// to End. In all other cases it is equivalent to Start.

// Rust source line 1049
/// Items are packed towards the flex-relative end of the axis.

// Rust source line 1050
///

// Rust source line 1051
/// For flex containers with flex_direction RowReverse or ColumnReverse this is equivalent

// Rust source line 1052
/// to Start. In all other cases it is equivalent to End.

// Rust source line 1054
/// Items are packed along the center of the cross axis

// Rust source line 1056
/// Items are aligned such as their baselines align

// Rust source line 1058
/// Stretch to fill the container

// Rust source line 1061
/// Used to control how child nodes are aligned.

// Rust source line 1062
/// Does not apply to Flexbox, and will be ignored if specified on a flex container

// Rust source line 1063
/// For Grid it controls alignment in the inline axis

// Rust source line 1064
///

// Rust source line 1065
/// [MDN](https://developer.mozilla.org/en-US/docs/Web/CSS/justify-items)

// Rust source line 1067
/// Used to control how the specified nodes is aligned.

// Rust source line 1068
/// Overrides the parent Node's `AlignItems` property.

// Rust source line 1069
/// For Flexbox it controls alignment in the cross axis

// Rust source line 1070
/// For Grid it controls alignment in the block axis

// Rust source line 1071
///

// Rust source line 1072
/// [MDN](https://developer.mozilla.org/en-US/docs/Web/CSS/align-self)

// Rust source line 1074
/// Used to control how the specified nodes is aligned.

// Rust source line 1075
/// Overrides the parent Node's `JustifyItems` property.

// Rust source line 1076
/// Does not apply to Flexbox, and will be ignored if specified on a flex child

// Rust source line 1077
/// For Grid it controls alignment in the inline axis

// Rust source line 1078
///

// Rust source line 1079
/// [MDN](https://developer.mozilla.org/en-US/docs/Web/CSS/justify-self)

// Rust source line 1082
/// Sets the distribution of space between and around content items

// Rust source line 1083
/// For Flexbox it controls alignment in the cross axis

// Rust source line 1084
/// For Grid it controls alignment in the block axis

// Rust source line 1085
///

// Rust source line 1086
/// [MDN](https://developer.mozilla.org/en-US/docs/Web/CSS/align-content)

// Rust source line 1088
// Copy of taffy::style type of the same name, to derive JsonSchema.

// Rust source line 1090
/// Items are packed toward the start of the axis

// Rust source line 1092
/// Items are packed toward the end of the axis

// Rust source line 1094
/// Items are packed towards the flex-relative start of the axis.

// Rust source line 1095
///

// Rust source line 1096
/// For flex containers with flex_direction RowReverse or ColumnReverse this is equivalent

// Rust source line 1097
/// to End. In all other cases it is equivalent to Start.

// Rust source line 1099
/// Items are packed towards the flex-relative end of the axis.

// Rust source line 1100
///

// Rust source line 1101
/// For flex containers with flex_direction RowReverse or ColumnReverse this is equivalent

// Rust source line 1102
/// to Start. In all other cases it is equivalent to End.

// Rust source line 1104
/// Items are centered around the middle of the axis

// Rust source line 1106
/// Items are stretched to fill the container

// Rust source line 1108
/// The first and last items are aligned flush with the edges of the container (no gap)

// Rust source line 1109
/// The gap between items is distributed evenly.

// Rust source line 1111
/// The gap between the first and last items is exactly THE SAME as the gap between items.

// Rust source line 1112
/// The gaps are distributed evenly

// Rust source line 1114
/// The gap between the first and last items is exactly HALF the gap between items.

// Rust source line 1115
/// The gaps are distributed evenly in proportion to these ratios.

// Rust source line 1119
/// Sets the distribution of space between and around content items

// Rust source line 1120
/// For Flexbox it controls alignment in the main axis

// Rust source line 1121
/// For Grid it controls alignment in the inline axis

// Rust source line 1122
///

// Rust source line 1123
/// [MDN](https://developer.mozilla.org/en-US/docs/Web/CSS/justify-content)

// Rust source line 1126
/// Sets the layout used for the children of this node

// Rust source line 1127
///

// Rust source line 1128
/// The default values depends on on which feature flags are enabled. The order of precedence is: Flex, Grid, Block, None.

// Rust source line 1130
// Copy of taffy::style type of the same name, to derive JsonSchema.

// Rust source line 1132
/// The children will follow the block layout algorithm

// Rust source line 1134
/// The children will follow the flexbox layout algorithm

// Rust source line 1137
/// The children will follow the CSS Grid layout algorithm

// Rust source line 1139
/// The children will not be laid out, and will follow absolute positioning

// Rust source line 1143
/// Controls whether flex items are forced onto one line or can wrap onto multiple lines.

// Rust source line 1144
///

// Rust source line 1145
/// Defaults to [`FlexWrap::NoWrap`]

// Rust source line 1146
///

// Rust source line 1147
/// [Specification](https://www.w3.org/TR/css-flexbox-1/#flex-wrap-property)

// Rust source line 1149
// Copy of taffy::style type of the same name, to derive JsonSchema.

// Rust source line 1151
/// Items will not wrap and stay on a single line

// Rust source line 1154
/// Items will wrap according to this item's [`FlexDirection`]

// Rust source line 1156
/// Items will wrap in the opposite direction to this item's [`FlexDirection`]

// Rust source line 1160
/// The direction of the flexbox layout main axis.

// Rust source line 1161
///

// Rust source line 1162
/// There are always two perpendicular layout axes: main (or primary) and cross (or secondary).

// Rust source line 1163
/// Adding items will cause them to be positioned adjacent to each other along the main axis.

// Rust source line 1164
/// By varying this value throughout your tree, you can create complex axis-aligned layouts.

// Rust source line 1165
///

// Rust source line 1166
/// Items are always aligned relative to the cross axis, and justified relative to the main axis.

// Rust source line 1167
///

// Rust source line 1168
/// The default behavior is [`FlexDirection::Row`].

// Rust source line 1169
///

// Rust source line 1170
/// [Specification](https://www.w3.org/TR/css-flexbox-1/#flex-direction-property)

// Rust source line 1172
// Copy of taffy::style type of the same name, to derive JsonSchema.

// Rust source line 1174
/// Defines +x as the main axis

// Rust source line 1175
///

// Rust source line 1176
/// Items will be added from left to right in a row.

// Rust source line 1179
/// Defines +y as the main axis

// Rust source line 1180
///

// Rust source line 1181
/// Items will be added from top to bottom in a column.

// Rust source line 1183
/// Defines -x as the main axis

// Rust source line 1184
///

// Rust source line 1185
/// Items will be added from right to left in a row.

// Rust source line 1187
/// Defines -y as the main axis

// Rust source line 1188
///

// Rust source line 1189
/// Items will be added from bottom to top in a column.

// Rust source line 1193
/// How children overflowing their container should affect layout

// Rust source line 1194
///

// Rust source line 1195
/// In CSS the primary effect of this property is to control whether contents of a parent container that overflow that container should

// Rust source line 1196
/// be displayed anyway, be clipped, or trigger the container to become a scroll container. However it also has secondary effects on layout,

// Rust source line 1197
/// the main ones being:

// Rust source line 1198
///

// Rust source line 1199
///   - The automatic minimum size Flexbox/CSS Grid items with non-`Visible` overflow is `0` rather than being content based

// Rust source line 1200
///   - `Overflow::Scroll` nodes have space in the layout reserved for a scrollbar (width controlled by the `scrollbar_width` property)

// Rust source line 1201
///

// Rust source line 1202
/// In Taffy, we only implement the layout related secondary effects as we are not concerned with drawing/painting. The amount of space reserved for

// Rust source line 1203
/// a scrollbar is controlled by the `scrollbar_width` property. If this is `0` then `Scroll` behaves identically to `Hidden`.

// Rust source line 1204
///

// Rust source line 1205
/// <https://developer.mozilla.org/en-US/docs/Web/CSS/overflow>

// Rust source line 1207
// Copy of taffy::style type of the same name, to derive JsonSchema.

// Rust source line 1209
/// The automatic minimum size of this node as a flexbox/grid item should be based on the size of its content.

// Rust source line 1210
/// Content that overflows this node *should* contribute to the scroll region of its parent.

// Rust source line 1213
/// The automatic minimum size of this node as a flexbox/grid item should be based on the size of its content.

// Rust source line 1214
/// Content that overflows this node should *not* contribute to the scroll region of its parent.

// Rust source line 1216
/// The automatic minimum size of this node as a flexbox/grid item should be `0`.

// Rust source line 1217
/// Content that overflows this node should *not* contribute to the scroll region of its parent.

// Rust source line 1219
/// The automatic minimum size of this node as a flexbox/grid item should be `0`. Additionally, space should be reserved

// Rust source line 1220
/// for a scrollbar. The amount of space reserved is controlled by the `scrollbar_width` property.

// Rust source line 1221
/// Content that overflows this node should *not* contribute to the scroll region of its parent.

// Rust source line 1225
/// The positioning strategy for this item.

// Rust source line 1226
///

// Rust source line 1227
/// This controls both how the origin is determined for the [`Style::position`] field,

// Rust source line 1228
/// and whether or not the item will be controlled by flexbox's layout algorithm.

// Rust source line 1229
///

// Rust source line 1230
/// WARNING: this enum follows the behavior of [CSS's `position` property](https://developer.mozilla.org/en-US/docs/Web/CSS/position),

// Rust source line 1231
/// which can be unintuitive.

// Rust source line 1232
///

// Rust source line 1233
/// [`Position::Relative`] is the default value, in contrast to the default behavior in CSS.

// Rust source line 1235
// Copy of taffy::style type of the same name, to derive JsonSchema.

// Rust source line 1237
/// The offset is computed relative to the final position given by the layout algorithm.

// Rust source line 1238
/// Offsets do not affect the position of any other items; they are effectively a correction factor applied at the end.

// Rust source line 1241
/// The offset is computed relative to this item's closest positioned ancestor, if any.

// Rust source line 1242
/// Otherwise, it is placed relative to the origin.

// Rust source line 1243
/// No space is created for the item in the page layout, and its size will not be altered.

// Rust source line 1244
///

// Rust source line 1245
/// WARNING: to opt-out of layouting entirely, you must use [`Display::None`] instead on your [`Style`] object.
