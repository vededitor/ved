// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed markdown; see docs/markdown_upstream.json.
module markdownview

// Exact original comments, including documentation and logic comments.
// Adapted comments also accompany the corresponding executable V logic.

// markdown.rs:L60:C001
// /// Zoom levels within this distance of 1.0 snap back to exactly 1.0 so users

// markdown.rs:L61:C002
// /// can easily return to the default size.

// markdown.rs:L65:C003
// /// A callback function that can be used to customize the style of links based on the destination URL.

// markdown.rs:L66:C004
// /// If the callback returns `None`, the default link style will be used.

// markdown.rs:L72:C005
// /// Invoked when a mermaid diagram's zoom level changes (via scroll gesture or

// markdown.rs:L73:C006
// /// the reset button), so a scroll container can keep the diagram anchored.

// markdown.rs:L128:C007
// /// Bottom margin of top-level lists only

// markdown.rs:L130:C008
// /// Horizontal (`x`) and vertical (`y`) padding of table cells

// markdown.rs:L134:C009
// /// Show link destinations and image alt text in labels rather than interactive content.

// markdown.rs:L188:C010
// /// Like [`Self::themed`], but takes explicit [`ThemeColors`] and

// markdown.rs:L189:C011
// /// [`SyntaxTheme`] so callers (e.g. the markdown preview) can render the

// markdown.rs:L190:C012
// /// markdown using a theme other than the active editor theme.

// markdown.rs:L417:C013
// // The preview should match how GitHub and browsers render images, which

// markdown.rs:L418:C014
// // keep their own corners (e.g. shields.io badges).

// markdown.rs:L449:C015
// /// Per-diagram view state, keyed by source offset in [`Markdown::mermaid_views`].

// markdown.rs:L451:C016
// /// Whether the source code is shown instead of the rendered diagram.

// markdown.rs:L453:C017
// /// The display scale relative to the diagram's natural size; 1.0 is 1:1.

// markdown.rs:L455:C018
// /// Whether the user zoomed out to the fit-to-width floor. While set, the

// markdown.rs:L456:C019
// /// zoom tracks the container width so the diagram stays fully visible

// markdown.rs:L457:C020
// /// when the container is resized, instead of keeping a stale absolute

// markdown.rs:L458:C021
// /// zoom computed against the old width.

// markdown.rs:L460:C022
// /// Horizontal scroll position, used when the diagram overflows.

// markdown.rs:L462:C023
// /// The pending debounced re-raster scheduled by the last zoom change.

// markdown.rs:L464:C024
// /// Overrides the scroll container width, which tests can't obtain from

// markdown.rs:L465:C025
// /// the scroll handle since its bounds are only set during layout.

// markdown.rs:L471:C026
// /// The width of the diagram's scroll container as of the last layout,

// markdown.rs:L472:C027
// /// if it has been laid out.

// markdown.rs:L515:C028
// /// Per-diagram view state (current tab, zoom, scroll position, and pending

// markdown.rs:L516:C029
// /// debounced re-raster) keyed by source offset. Distinct from

// markdown.rs:L517:C030
// /// [`MermaidState`], which caches the rendered diagrams themselves keyed by

// markdown.rs:L518:C031
// /// contents. All entries are retained against the parsed diagrams on each

// markdown.rs:L519:C032
// /// reparse, so a single map keeps that bookkeeping in one place.

// markdown.rs:L538:C033
// /// Defers parsing until the first [`MarkdownElement`] layout or [`Markdown::ensure_parsed`].

// markdown.rs:L539:C034
// /// After parsing starts, source updates parse eagerly even when off-screen.

// markdown.rs:L565:C035
// /// A function that can modify the parent container after the code block

// markdown.rs:L566:C036
// /// content has been appended as a child element.

// markdown.rs:L588:C037
// /// Copies the selected text to the clipboard.

// markdown.rs:L590:C038
// /// Copies the selected text as markdown to the clipboard.

// markdown.rs:L625:C039
// // '\\' is a single backslash in Rust, e.g. '|' -> '\|'

// markdown.rs:L681:C040
// /// Creates Markdown with [`MarkdownOptions::defer_parsing`] enabled.

// markdown.rs:L824:C041
// /// The smallest zoom level for a diagram: the scale that makes it span

// markdown.rs:L825:C042
// /// the content width, capped at 1.0 so diagrams that already fit are

// markdown.rs:L826:C043
// /// never zoomed out below their natural size. Falls back to 1.0 when the

// markdown.rs:L827:C044
// /// diagram has no raster yet or the container hasn't been laid out.

// markdown.rs:L860:C045
// // The user zoomed out to (or past) the fit-to-width floor. From here

// markdown.rs:L861:C046
// // on the zoom tracks the container width (see

// markdown.rs:L862:C047
// // `effective_mermaid_zoom_level`), until the user zooms back in. A

// markdown.rs:L863:C048
// // zoom landing exactly at 1.0 only sticks when it was clamped, so

// markdown.rs:L864:C049
// // resetting to the natural size never turns tracking on.

// markdown.rs:L875:C050
// /// The zoom level to display a diagram at, syncing a fit-to-width zoom

// markdown.rs:L876:C051
// /// with the current container width. Called at render time so that a

// markdown.rs:L877:C052
// /// fully zoomed-out diagram stays stuck to the container width when the

// markdown.rs:L878:C053
// /// container is resized, rather than keeping a stale absolute zoom.

// markdown.rs:L904:C054
// /// Schedules a debounced re-raster of a diagram at its current zoom.

// markdown.rs:L905:C055
// /// Storing the returned task in `MermaidViewState::debounce_task`

// markdown.rs:L906:C056
// /// replaces (and thereby cancels) the previous timer, debouncing the

// markdown.rs:L907:C057
// /// expensive re-raster until zoom changes settle. Until then, the

// markdown.rs:L908:C058
// /// existing raster is displayed scaled to the new zoom.

// markdown.rs:L934:C059
// /// Re-rasterizes a single mermaid diagram at exactly the scale it is

// markdown.rs:L935:C060
// /// displayed at, reusing the cached parsed SVG so that neither mermaid

// markdown.rs:L936:C061
// /// layout nor SVG parsing is re-run. While the new raster is pending, the

// markdown.rs:L937:C062
// /// previous image keeps being displayed.

// markdown.rs:L1091:C063
// // Don't clear parsed_markdown here - keep existing content visible until new parse completes

// markdown.rs:L1214:C064
// /// Returns the URL of the link that was most recently right-clicked, if any.

// markdown.rs:L1215:C065
// /// This is set during a right-click mouse-down event and can be read by parent

// markdown.rs:L1216:C066
// /// views to include a "Copy Link" item in their context menus.

// markdown.rs:L1221:C067
// /// Returns the rendered (plain) text that was selected when the most recent

// markdown.rs:L1222:C068
// /// context menu invocation happened.

// markdown.rs:L1227:C069
// /// Returns the markdown that was selected when the most recent context

// markdown.rs:L1228:C070
// /// menu invocation happened, rebalanced via

// markdown.rs:L1229:C071
// /// [`ParsedMarkdown::rebalanced_markdown_for_selection`].

// markdown.rs:L1234:C072
// /// Starts parsing if still deferred; does not wait for completion.

// markdown.rs:L1235:C073
// /// Called automatically by [`MarkdownElement`] during layout.

// markdown.rs:L1243:C074
// /// Returns whether Markdown parsing or Mermaid rendering is in progress.

// markdown.rs:L1244:C075
// /// Unstarted deferred parsing does not count as pending.

// markdown.rs:L1456:C076
// // Notifying doesn't reach consumers that hide the element while parsing, or that only

// markdown.rs:L1457:C077
// // measure it without painting it.

// markdown.rs:L1579:C078
// /// The source offset of the first block that renders anything. Leading blank lines and

// markdown.rs:L1580:C079
// /// HTML blocks that render nothing (such as a comment) come before it, so this is the

// markdown.rs:L1581:C080
// /// block that sits at the top of the rendered markdown.

// markdown.rs:L1615:C081
// // An image renders as an image, so nothing between its start and end is text on

// markdown.rs:L1616:C082
// // screen - not the alt text, and not the destination. Skipping these events also

// markdown.rs:L1617:C083
// // keeps the alt text from advancing the enclosing link's cursor, which would

// markdown.rs:L1618:C084
// // otherwise carve it out of the link's non-rendered span.

// markdown.rs:L1664:C085
// // Callers binary search these ranges, which requires them to be sorted and disjoint.

// markdown.rs:L1689:C086
// /// Extracts the markdown source for a selection, rebalancing inline

// markdown.rs:L1690:C087
// /// delimiters (`**`, backticks, link syntax, etc.) so partial selections of

// markdown.rs:L1691:C088
// /// styled spans stay well-formed.

// markdown.rs:L1692:C089
// ///

// markdown.rs:L1693:C090
// /// With an exception of a single inline code span, which is returned as plain

// markdown.rs:L1694:C091
// /// text, since copying a command or identifier is the dominant use case there.

// markdown.rs:L1813:C092
// /// Propagate the request up the element tree for the nearest

// markdown.rs:L1814:C093
// /// scrollable ancestor (e.g. `List`) to handle.

// markdown.rs:L1816:C094
// /// Directly control a specific scroll handle.

// markdown.rs:L1820:C095
// /// A noninteractive Markdown label for tooltips, pickers, and other compact UI.

// markdown.rs:L1863:C096
// /// Test-only hook to observe the laid-out text when this element is

// markdown.rs:L1864:C097
// /// rendered beneath a view, where the layout state isn't otherwise

// markdown.rs:L1865:C098
// /// reachable.

// markdown.rs:L1926:C099
// /// Registers a test-only callback invoked with the laid-out text each

// markdown.rs:L1927:C100
// /// time this element runs layout.

// markdown.rs:L1974:C101
// /// Registers a callback invoked when a mermaid diagram's zoom level changes.

// markdown.rs:L1975:C102
// /// Consumers that scroll the markdown can use this to keep the diagram's

// markdown.rs:L1976:C103
// /// position anchored while it grows or shrinks.

// markdown.rs:L2775:C104
// // Skip alt text for images that rendered

// markdown.rs:L2953:C105
// // This is a parent container that we can position the copy button inside.

// markdown.rs:L2969:C106
// // Styles must be final before `custom_scrollbars`, which reads the

// markdown.rs:L2970:C107
// // corner radii and borders to round the scrollbar track.

// markdown.rs:L2987:C108
// // Keep the code block's padding over the space reserved for the scrollbar track.

// markdown.rs:L3063:C109
// // List items top-align their bullet, which suits text bullets

// markdown.rs:L3064:C110
// // but leaves the taller checkbox sitting above the text.

// markdown.rs:L3065:C111
// // Centering it in a slot one line tall aligns it with the

// markdown.rs:L3066:C112
// // first line, even when the item wraps.

// markdown.rs:L3357:C113
// // Pop the parent container.

// markdown.rs:L3500:C114
// // handled inside the `MarkdownTag::Item` case

// markdown.rs:L3881:C115
// // The contents of loose list items are wrapped in a paragraph, so their task

// markdown.rs:L3882:C116
// // marker follows `Start(Paragraph)` rather than `Start(Item)`.

// markdown.rs:L3913:C117
// /// The source offset of the first rendered block, whose top margin is removed.

// markdown.rs:L3928:C118
// /// Search highlights, sorted by range start.

// markdown.rs:L3934:C119
// /// Index of the first search highlight that may intersect the next line.

// markdown.rs:L3939:C120
// /// Returns the highlighted ranges intersecting the given source range,

// markdown.rs:L3940:C121
// /// clamped to it, in paint order.

// markdown.rs:L4006:C122
// /// Rendered (not source) indices, so chips hug the glyphs and ignore

// markdown.rs:L4007:C123
// /// unrendered characters like the surrounding backticks

// markdown.rs:L4088:C124
// // Remove the top margin on the first element.

// markdown.rs:L4132:C125
// // Table cells center their content vertically and apply column alignment via a

// markdown.rs:L4133:C126
// // column-direction container. Switching it to a row moves those axes, so the

// markdown.rs:L4134:C127
// // alignment has to be restated for the row.

// markdown.rs:L4167:C128
// // A soft break right after an item in flex wrap container would otherwise

// markdown.rs:L4168:C129
// // render as a stray leading space before the next wrapped item.

// markdown.rs:L4304:C130
// // Within a mapping, a rendered index and its source index advance together. Text

// markdown.rs:L4305:C131
// // longer than its source, such as dashes substituted for a run of hyphens, would

// markdown.rs:L4306:C132
// // run out of source that way, so each of its characters gets a mapping of its own.

// markdown.rs:L4324:C133
// // Compute the base text style once

// markdown.rs:L4514:C134
// /// Wraps a rendered line so its code chips and highlights share the glyphs'

// markdown.rs:L4515:C135
// /// ancestor content masks, and records the clipped bounds for platform text hit testing.

// markdown.rs:L4584:C136
// /// Highlighted source ranges intersecting this line, in paint order

// markdown.rs:L4586:C137
// /// Inline code chip ranges intersecting this line, in rendered indices

// markdown.rs:L4591:C138
// /// Painted before the glyphs so the text renders on top of the chips

// markdown.rs:L4608:C139
// // Kept to a hair since the layout reserves no padding and

// markdown.rs:L4609:C140
// // anything wider eats the gap to neighboring words

// markdown.rs:L4611:C141
// // Inset vertically so the chip hugs the glyphs like a badge

// markdown.rs:L4612:C142
// // instead of filling the whole line box

// markdown.rs:L4637:C143
// /// Painted between the text run backgrounds and the glyphs, so opaque highlight

// markdown.rs:L4638:C144
// /// colors neither hide the text nor get hidden by run backgrounds

// markdown.rs:L4778:C145
// /// Returns the rendered index for a source index, which may lie in syntax this line hides.

// markdown.rs:L4779:C146
// ///

// markdown.rs:L4780:C147
// /// A source index in hidden syntax maps to the nearest rendered text: the end of the segment

// markdown.rs:L4781:C148
// /// before it, or the start of the line. The result is not necessarily a character boundary,

// markdown.rs:L4782:C149
// /// because rendered text can differ from its source.

// markdown.rs:L4805:C150
// /// Returns the source index for a rendered index.

// markdown.rs:L4806:C151
// ///

// markdown.rs:L4807:C152
// /// Rendered text can be longer than its source, so the result is kept within the source of

// markdown.rs:L4808:C153
// /// the segment containing the index.

// markdown.rs:L4829:C154
// /// Returns the source index for use as an exclusive range end at a word/selection boundary.

// markdown.rs:L4830:C155
// /// When the rendered index is exactly at the start of a segment with a gap from the previous

// markdown.rs:L4831:C156
// /// segment (e.g., after stripped markdown syntax like backticks), this returns the end of the

// markdown.rs:L4832:C157
// /// previous segment rather than the start of the current one.

// markdown.rs:L4846:C158
// // Exact match at the start of a segment. Check if there's a gap from the previous segment.

// markdown.rs:L4999:C159
// // Populated once the image's `canvas` overlay is painted; images aren't part of the

// markdown.rs:L5000:C160
// // text layout, so their hit-test region can't be derived from a source range.

// markdown.rs:L5113:C161
// // Exact match: position is within bounds (handles overlapping bounds like table columns)

// markdown.rs:L5118:C162
// // Track fallback for Y-coordinate based matching

// markdown.rs:L5123:C163
// // Handle gap between lines

// markdown.rs:L5129:C164
// // A later table cell may contain the position, so defer the gap fallback.

// markdown.rs:L5139:C165
// // Fall back to Y-coordinate matched line

// markdown.rs:L5226:C166
// // A `RenderedLine` is a whole block, so its text can span several

// markdown.rs:L5227:C167
// // lines, as in a code block or a paragraph with hard breaks. The

// markdown.rs:L5228:C168
// // clicked line is therefore bounded by the nearest newline on each

// markdown.rs:L5229:C169
// // side of the rendered index.

// markdown.rs:L5230:C170
// //

// markdown.rs:L5231:C171
// // A source index can map into the middle of a rendered character,

// markdown.rs:L5232:C172
// // because rendered text can differ from its source, hence the

// markdown.rs:L5233:C173
// // `floor_char_boundary`.

// markdown.rs:L5275:C174
// // A source index can map into the middle of a rendered character: rendered text

// markdown.rs:L5276:C175
// // can differ from its source, and a selection can outlive the source it was made in.

// markdown.rs:L5283:C176
// // Remove trailing newline
