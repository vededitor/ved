// SPDX-License-Identifier: GPL-3.0-or-later
// Complete production-comment ledger for pinned editor/src/element.rs.
module editorelement

// element.rs:L100:C001
// /// Determines what kinds of highlights should be applied to a lines background.

// element.rs:L291:C002
// // Keep the cursor attached to the highlight boundary; the

// element.rs:L292:C003
// // anchor-bias display position may sit on the far side of a

// element.rs:L293:C004
// // boundary inlay the highlight excludes.

// element.rs:L304:C005
// // vim visual line mode

// element.rs:L310:C006
// // any vim visual mode (including line mode)

// element.rs:L322:C007
// // updating range.end is a no-op unless you're cursor is

// element.rs:L323:C008
// // on the newline containing a multi-buffer divider

// element.rs:L324:C009
// // in which case the clip_point may have moved the head up

// element.rs:L325:C010
// // an additional row.

// element.rs:L346:C011
// // We store spacer blocks separately because they paint in a different order

// element.rs:L347:C012
// // (spacers -> indent guides -> non-spacers)

// element.rs:L1001:C013
// // When following someone, render the local selections in their color.

// element.rs:L1032:C014
// // Don't re-render the leader's selections, since the local selections

// element.rs:L1033:C015
// // match theirs.

// element.rs:L1148:C016
// // No markers are drawn past the limit, so resolving a position per cursor would be

// element.rs:L1149:C017
// // wasted. Resolve only until one turns out to be out of sight.

// element.rs:L1279:C018
// // Invert the text color for the block cursor. Ensure that the text

// element.rs:L1280:C019
// // color is opaque enough to be visible against the background color.

// element.rs:L1281:C020
// //

// element.rs:L1282:C021
// // 0.75 is an arbitrary threshold to determine if the background color is

// element.rs:L1283:C022
// // opaque enough to use as a text color.

// element.rs:L1284:C023
// //

// element.rs:L1285:C024
// // TODO: In the future we should ensure themes have a `text_inverse` color.

// element.rs:L1533:C025
// // If a drag took place after we started dragging the scrollbar,

// element.rs:L1534:C026
// // cancel the scrollbar drag.

// element.rs:L1543:C027
// // Collected lazily and shared by the visibility check and the markers, since finding

// element.rs:L1544:C028
// // remote cursors walks every excerpt.

// element.rs:L1553:C029
// // Git

// element.rs:L1556:C030
// // Buffer Search Results

// element.rs:L1559:C031
// // Selected Text Occurrences

// element.rs:L1562:C032
// // Selected Symbol Occurrences

// element.rs:L1565:C033
// // Diagnostics

// element.rs:L1568:C034
// // Scrollmanager

// element.rs:L1571:C035
// // Cursors out of sight. Kept last, as it is the only check that resolves cursor positions.

// element.rs:L1579:C036
// // The horizontal scrollbar is usually slightly offset to align nicely with

// element.rs:L1580:C037
// // indent guides. However, this offset is not needed if indent guides are

// element.rs:L1581:C038
// // disabled for the current editor.

// element.rs:L1724:C039
// // Required for the drop shadow to be visible

// element.rs:L1896:C040
// // Folds contained in a hunk are ignored apart from shrinking visual size

// element.rs:L1897:C041
// // If a fold contains any hunks then that fold line is marked as modified

// element.rs:L1978:C042
// // Active diagnostics are all shown in the editor already, no need to display them inline

// element.rs:L2106:C043
// // Don't show code actions in split diff view

// element.rs:L2559:C044
// // If we are at the end of the buffer, ensure that the indent guide extends to the end of the line.

// element.rs:L2564:C045
// // If there is a block (e.g. diagnostic) in between the start of the indent guide and the line above,

// element.rs:L2565:C046
// // we want to extend the indent guide to the start of the block.

// element.rs:L2586:C047
// // If there is a block (e.g. diagnostic) at the end of an multibuffer excerpt,

// element.rs:L2587:C048
// // we want to ensure that the indent guide stops before the excerpt header.

// element.rs:L2747:C049
// // TODO: add edit button on the right side of each row in the context menu

// element.rs:L3071:C050
// // We don't actually know what color is behind this editor.

// element.rs:L3121:C051
// /// Merge overlapping ranges by splitting at all range boundaries and blending colors where

// element.rs:L3122:C052
// /// multiple ranges overlap. The result contains non-overlapping ranges ordered from left to right.

// element.rs:L3123:C053
// ///

// element.rs:L3124:C054
// /// Expects `start.row() == end.row()` for each range.

// element.rs:L3227:C055
// // Show the placeholder when the editor is empty

// element.rs:L3535:C056
// // Discover the element's content height, then round up to the nearest multiple of line height.

// element.rs:L3568:C057
// // Render inline at end of line (for diagnostic blocks that fit)

// element.rs:L3594:C058
// /// The spacer pattern period must be an even factor of the line height, so

// element.rs:L3595:C059
// /// that two consecutive spacer blocks can render contiguously without an

// element.rs:L3596:C060
// /// obvious break in the pattern.

// element.rs:L3597:C061
// ///

// element.rs:L3598:C062
// /// Two consecutive spacers can appear when the other side has a diff hunk

// element.rs:L3599:C063
// /// and a custom block next to each other (e.g. merge conflict buttons).

// element.rs:L3912:C064
// // Position the block outside the visible area

// element.rs:L4039:C065
// // First layout the menu to get its size - others can be at least this wide.

// element.rs:L4094:C066
// // Bounds to layout the aside around. When y_flipped, the aside goes either above or to the

// element.rs:L4095:C067
// // right, and otherwise it goes below or to the right.

// element.rs:L4102:C068
// // Like `target_bounds`, but with the max height it could occupy. Choosing an aside position

// element.rs:L4103:C069
// // based on this is preferred for layout stability.

// element.rs:L4110:C070
// // Add spacing around `target_bounds` and `max_target_bounds`.

// element.rs:L4180:C071
// // Context menu was spawned via a click on a gutter. Ensure it's a bit closer to the

// element.rs:L4181:C072
// // indicator than just a plain first column of the text field.

// element.rs:L4254:C073
// // If the max height won't fit below and there is more space above, put it above the line.

// element.rs:L4273:C074
// // If the min height doesn't fit within text bounds, instead fit within the window.

// element.rs:L4302:C075
// // TODO: Use viewport_bounds.width as a max width so that it doesn't get clipped on the left

// element.rs:L4303:C076
// // for very narrow windows.

// element.rs:L4317:C077
// // Snap the right edge of the list to the right edge of the window if its horizontal bounds

// element.rs:L4318:C078
// // overflow. Include space for the scrollbar.

// element.rs:L4385:C079
// // TODO(mgsloan): Once the menu is bounded by viewport width the bound on viewport

// element.rs:L4386:C080
// // won't be needed here.

// element.rs:L4409:C081
// // Prefer to fit on the same side of the line as the menu, then on the other side of

// element.rs:L4410:C082
// // the line.

// element.rs:L4424:C083
// // Prefer choosing a direction using max sizes rather than actual size for stability.

// element.rs:L4428:C084
// // Fallback: fit max size in window.

// element.rs:L4430:C085
// // Fallback: fit actual size in window.

// element.rs:L4436:C086
// // Skip drawing if it doesn't fit anywhere.

// element.rs:L4495:C087
// // Default size

// element.rs:L4496:C088
// // Shrink to half of the editor width

// element.rs:L4497:C089
// // Apply minimum width of 20 characters

// element.rs:L4498:C090
// // Default size

// element.rs:L4499:C091
// // Shrink to half of the editor height

// element.rs:L4500:C092
// // Apply minimum height of 4 lines

// element.rs:L4513:C093
// // Prefer scrolling below the existing origin to moving a row under the mouse.

// element.rs:L4514:C094
// // After a resize, leave enough room for at least one row and its padding.

// element.rs:L4519:C095
// // The content container's limits exclude the popover's one-pixel border.

// element.rs:L4528:C096
// // Don't show hover popovers when context menu is open to avoid overlap

// element.rs:L4548:C097
// // This is safe because we check on layout whether the required row is available

// element.rs:L4554:C098
// // Compute Hovered Point

// element.rs:L4698:C099
// // Preserve the origin while it fits, but keep expanded or resized hovers reachable.

// element.rs:L4716:C100
// // try placing above hovered point

// element.rs:L4719:C101
// // try placing below hovered point

// element.rs:L4728:C102
// // try to place popovers around the context menu

// element.rs:L4741:C103
// // left of context menu

// element.rs:L4746:C104
// // right of context menu

// element.rs:L4751:C105
// // top of context menu

// element.rs:L4756:C106
// // bottom of context menu

// element.rs:L4779:C107
// // fallback to existing above/below cursor logic

// element.rs:L4780:C108
// // this might overlap menu or overflow in rare case

// element.rs:L4811:C109
// // Gather the word diffs that intersect the viewport. A hunk stores the

// element.rs:L4812:C110
// // word diffs for its entire range, so without this filter a large hunk

// element.rs:L4813:C111
// // that is only partially scrolled into view would cost work

// element.rs:L4814:C112
// // proportional to its whole size every frame.

// element.rs:L4827:C113
// // The converter walks each display-map layer with a forward-only cursor,

// element.rs:L4828:C114
// // so it must receive ranges in non-decreasing order. Word diffs are

// element.rs:L4829:C115
// // disjoint, so sorting by offset yields a monotonic sequence.

// element.rs:L4893:C116
// // hunk is fully below the viewport

// element.rs:L4897:C117
// // hunk is fully above the viewport

// element.rs:L5001:C118
// // Default size

// element.rs:L5002:C119
// // Shrink to half of the editor width

// element.rs:L5003:C120
// // Apply minimum width of 20 characters

// element.rs:L5004:C121
// // Default size

// element.rs:L5005:C122
// // Shrink to half of the editor height

// element.rs:L5006:C123
// // Apply minimum height of 4 lines

// element.rs:L5065:C124
// // try placing above cursor

// element.rs:L5070:C125
// // try placing below cursor

// element.rs:L5073:C126
// // try surrounding context menu if exists

// element.rs:L5081:C127
// // left of context menu

// element.rs:L5086:C128
// // right of context menu

// element.rs:L5091:C129
// // top of context menu

// element.rs:L5096:C130
// // bottom of context menu

// element.rs:L5104:C131
// // fallback to existing above/below cursor logic

// element.rs:L5105:C132
// // this might overlap menu or overflow in rare case

// element.rs:L5310:C133
// // TODO fixed for now, expose them through themes later

// element.rs:L5418:C134
// // In singleton buffers, we select corresponding lines on the line number click, so use | -like cursor.

// element.rs:L5419:C135
// // In multi buffers, we open file at the line number clicked, so use a pointing hand cursor.

// element.rs:L5499:C136
// // Flatten the background color with the editor color to prevent

// element.rs:L5500:C137
// // elements below transparent hunks from showing through

// element.rs:L5612:C138
// // If we're in a multibuffer, row range span might include an

// element.rs:L5613:C139
// // excerpt header, so if we were to draw the marker straight away,

// element.rs:L5614:C140
// // the hunk might include the rows of that header.

// element.rs:L5615:C141
// // Making the range inclusive doesn't quite cut it, as we rely on the exclusivity for the soft wrap.

// element.rs:L5616:C142
// // Instead, we simply check whether the range we're dealing with includes

// element.rs:L5617:C143
// // any excerpt headers and if so, we stop painting the diff hunk on the first row of that header.

// element.rs:L6100:C144
// // A softer than perfect black

// element.rs:L6184:C145
// // The mouse listeners below keep copies of the layout and never read the markers.

// element.rs:L6219:C146
// // Refresh slow scrollbar markers in the background. Below, we

// element.rs:L6220:C147
// // paint whatever markers have already been computed.

// element.rs:L6541:C148
// // Don't show diagnostics the user doesn't care about

// element.rs:L6566:C149
// // We want to sort by severity, in order to paint the most severe diagnostics last.

// element.rs:L6830:C150
// // Stop hover events from propagating to the

// element.rs:L6831:C151
// // underlying editor if the minimap hitbox is hovered

// element.rs:L7295:C152
// // Match the height and padding of the `ButtonLike` in the other arm.

// element.rs:L7402:C153
// // If the last color we used is the same as the one we get for this line, but

// element.rs:L7403:C154
// // the commit SHAs are different, then we try again to get a different color.

// element.rs:L7482:C155
// // Byte offset into the logical line used to position invisible markers.

// element.rs:L7483:C156
// // Unlike `line`, this is not cleared when we flush `shape_line` for

// element.rs:L7484:C157
// // mid-line inlays/replacements, so marker offsets stay correct in that case.

// element.rs:L7692:C158
// // Line wrap pads its contents with fake whitespaces,

// element.rs:L7693:C159
// // avoid printing them

// element.rs:L7748:C160
// /// Takes text runs and non-overlapping left-to-right background ranges with color.

// element.rs:L7749:C161
// /// Returns new text runs with adjusted contrast as per background ranges.

// element.rs:L7879:C162
// // Center the element vertically within the line.

// element.rs:L8199:C163
// // Center the marker inside the actual glyph's width so it lines up with

// element.rs:L8200:C164
// // proportional fonts instead of assuming a monospace `em_width` cell.

// element.rs:L8242:C165
// // For a whitespace to be on a boundary, any of the following conditions need to be met:

// element.rs:L8243:C166
// // - It is a tab

// element.rs:L8244:C167
// // - It is adjacent to an edge (start or end)

// element.rs:L8245:C168
// // - It is adjacent to a whitespace (left or right)

// element.rs:L8247:C169
// // We'll need to keep track of the last invisible we've seen and then check if we are adjacent to it for some of

// element.rs:L8248:C170
// // the above cases.

// element.rs:L8249:C171
// // Note: We zip in the original `invisibles` to check for tab equality

// element.rs:L8263:C172
// // Since we are scanning from the left, we will skip over the first available whitespace that is part

// element.rs:L8264:C173
// // of a boundary between non-whitespace segments, so we correct by manually redrawing it if needed.

// element.rs:L8266:C174
// // Note that we need to make sure that the last one is actually adjacent

// element.rs:L8273:C175
// // Manually render anything within a selection

// element.rs:L8383:C176
// /// A tab character

// element.rs:L8384:C177
// ///

// element.rs:L8385:C178
// /// A tab character is internally represented by spaces (configured by the user's tab width)

// element.rs:L8386:C179
// /// aligned to the nearest column, so it's necessary to store the start and end offset for

// element.rs:L8387:C180
// /// adjacency checks.

// element.rs:L8392:C181
// /// A whitespace character (ASCII space or any other Unicode whitespace).

// element.rs:L8393:C182
// ///

// element.rs:L8394:C183
// /// Storing both offsets correctly accounts for multi-byte whitespace characters

// element.rs:L8395:C184
// /// such as U+00A0 NO-BREAK SPACE, keeping adjacency checks correct.

// element.rs:L8403:C185
// /// Returns the rem size to use when rendering the [`EditorElement`].

// element.rs:L8404:C186
// ///

// element.rs:L8405:C187
// /// This allows UI elements to scale based on the `buffer_font_size`.

// element.rs:L8417:C188
// // Our default UI font size is 14px on a 16px base scale.

// element.rs:L8418:C189
// // This means the default UI font size is 0.875rems.

// element.rs:L8421:C190
// // We then determine the delta between a single rem and the default font

// element.rs:L8422:C191
// // size scale.

// element.rs:L8425:C192
// // Finally, we add this delta to 1rem to get the scale factor that

// element.rs:L8426:C193
// // should be used to scale up the UI.

// element.rs:L8437:C194
// // We currently use single-line and auto-height editors in UI contexts,

// element.rs:L8438:C195
// // so we don't want to scale everything with the buffer font size, as it

// element.rs:L8439:C196
// // ends up looking off.

// element.rs:L8455:C197
// // We use prepaint depth to limit the number of times prepaint is

// element.rs:L8456:C198
// // called recursively. We need this so that we can update stale

// element.rs:L8457:C199
// // data for e.g. block heights in block map.

// element.rs:L8462:C200
// // In ideal conditions we only need one more subsequent prepaint call for resize to take effect.

// element.rs:L8463:C201
// // i.e. MAX_PREPAINT_DEPTH = 2, but placing near blocks can expose more lines from below, and

// element.rs:L8464:C202
// // we end up querying blocks for those lines too in subsequent renders.

// element.rs:L8465:C203
// // Setting MAX_PREPAINT_DEPTH = 3, passes all tests. Just to be on the safe side we set it to 5, so

// element.rs:L8466:C204
// // that subsequent shrinking does not lead to incorrect block placing.

// element.rs:L8703:C205
// // Offset the content_bounds from the text_bounds by the gutter margin (which

// element.rs:L8704:C206
// // is roughly half a character wide) to make hit testing work more like how we want.

// element.rs:L8711:C207
// // Calculate how much of the editor is clipped by parent containers (e.g., List).

// element.rs:L8712:C208
// // This allows us to only render lines that are actually visible, which is

// element.rs:L8713:C209
// // critical for performance when large content-sized editors are inside Lists.

// element.rs:L8722:C210
// // The max scroll position for the top of the window

// element.rs:L8769:C211
// // The scroll position is a fractional point, the whole number of which represents

// element.rs:L8770:C212
// // the top of the window in terms of display rows.

// element.rs:L8771:C213
// // We add clipped_top_in_lines to skip rows that are clipped by parent containers,

// element.rs:L8772:C214
// // but we don't modify scroll_position itself since the parent handles positioning.

// element.rs:L8785:C215
// // note we only get the visual range

// element.rs:L8919:C216
// // Add diff review drag selection highlight to text area

// element.rs:L8967:C217
// // Singleton buffers only need the newest selection anchor here.

// element.rs:L9054:C218
// // relative rows are based on newest selection, even outside the visible area

// element.rs:L9219:C219
// // Blame is only painted inline for the Inline location, so

// element.rs:L9220:C220
// // reserving scroll room for it in other locations would let

// element.rs:L9221:C221
// // the editor scroll into blank space.

// element.rs:L9555:C222
// // Blame overrides inline diagnostics

// element.rs:L10138:C223
// // Mask the editor behind sticky scroll headers. Important

// element.rs:L10139:C224
// // for transparent backgrounds.

// element.rs:L10223:C225
// /// Holds information required for layouting the editor scrollbars.

// element.rs:L10226:C226
// /// The bounds of the editor area (excluding the content offset).

// element.rs:L10228:C227
// /// The available range to scroll within the document.

// element.rs:L10230:C228
// /// The space available for one glyph in the editor.

// element.rs:L10395:C229
// // The horizontal viewport size differs from the space available for the

// element.rs:L10396:C230
// // horizontal scrollbar, so we have to manually stitch it together here.

// element.rs:L10412:C231
// // We always want a vertical scrollbar track for scrollbar diagnostic visibility.

// element.rs:L10449:C232
// /// Returns the currently hovered scrollbar axis, if any.

// element.rs:L10482:C233
// // The length of the track available to the scrollbar thumb. We deliberately

// element.rs:L10483:C234
// // exclude the content size here so that the thumb aligns with the content.

// element.rs:L10508:C235
// // The scrollbar thumb size is calculated as

// element.rs:L10509:C236
// // (visible_content/total_content) × scrollbar_track_length.

// element.rs:L10510:C237
// //

// element.rs:L10511:C238
// // For the minimap's thumb layout, we leverage this by setting the

// element.rs:L10512:C239
// // scrollbar track length to the entire document size (using minimap line

// element.rs:L10513:C240
// // height). This creates a thumb that exactly represents the editor

// element.rs:L10514:C241
// // viewport scaled to minimap proportions.

// element.rs:L10515:C242
// //

// element.rs:L10516:C243
// // We adjust the thumb position relative to `minimap_scroll_top` to

// element.rs:L10517:C244
// // accommodate for the deliberately oversized track.

// element.rs:L10518:C245
// //

// element.rs:L10519:C246
// // This approach ensures that the minimap thumb accurately reflects the

// element.rs:L10520:C247
// // editor's current scroll position whilst nicely synchronizing the minimap

// element.rs:L10521:C248
// // thumb and scrollbar thumb.

// element.rs:L10719:C249
// /// The minimum width of the minimap in columns. If the minimap is smaller than this, it will be hidden.

// element.rs:L10721:C250
// /// The minimap width as a percentage of the editor width.

// element.rs:L10723:C251
// /// Calculates the scroll top offset the minimap editor has to have based on the

// element.rs:L10724:C252
// /// current scroll progress.

// element.rs:L10740:C253
// /// How far the thumb moves on screen per scrolled editor line.

// element.rs:L10741:C254
// ///

// element.rs:L10742:C255
// /// The thumb moves along its oversized track, but the minimap content scrolls underneath

// element.rs:L10743:C256
// /// it at the same time (see [`Self::calculate_minimap_top_offset`]), so what we actually

// element.rs:L10744:C257
// /// see is the difference of the two. Returns `None` if the thumb can't move at all, e.g.

// element.rs:L10745:C258
// /// because the whole document fits into the editor or the thumb covers the entire minimap

// element.rs:L10746:C259
// /// (extremely unlikely, but may happen for very small editors that we currently allow)

// element.rs:L11151:C260
// //Draw background or border quad

// element.rs:L11369:C261
// /// Shared between `prepaint` and `compute_auto_height_layout` to ensure

// element.rs:L11370:C262
// /// both full and auto-height editors compute wrap widths consistently.
