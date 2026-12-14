// SPDX-License-Identifier: Apache-2.0
// Exact production comments from the pinned source; Rust doc-comment notation is preserved as V comments.
module gpuilist

// list.rs:L1:C0001
// //! A list element that can be used to render a large number of differently sized elements

// list.rs:L2:C0002
// //! efficiently. Clients of this API need to ensure that elements outside of the scrolled

// list.rs:L3:C0003
// //! area do not change their height for this element to function correctly. If your elements

// list.rs:L4:C0004
// //! do change height, notify the list element via [`ListState::splice`] or [`ListState::reset`].

// list.rs:L5:C0005
// //! In order to minimize re-renders, this element's state is stored intrusively

// list.rs:L6:C0006
// //! on your own views, so that your code can coordinate directly with the list element's cached state.

// list.rs:L7:C0007
// //!

// list.rs:L8:C0008
// //! If all of your elements are the same height, see [`crate::UniformList`] for a simpler API

// list.rs:L23:C0009
// /// Construct a new list element

// list.rs:L36:C0010
// /// A list element

// list.rs:L45:C0011
// /// Set the sizing behavior for the list.

// list.rs:L52:C0012
// /// The list state that views must hold on behalf of the list element.

// list.rs:L96:C0013
// /// Controls whether the list automatically follows new content at the end.

// list.rs:L99:C0014
// /// Normal scrolling — no automatic following.

// list.rs:L102:C0015
// /// The list should auto-scroll along with the tail, when scrolled to bottom.

// list.rs:L147:C0016
// /// Whether the list is scrolling from top to bottom or bottom to top.

// list.rs:L150:C0017
// /// The list is scrolling from top to bottom, like most lists.

// list.rs:L152:C0018
// /// The list is scrolling from bottom to top, like a chat log.

// list.rs:L156:C0019
// /// A scroll event that has been converted to be in terms of the list's items.

// list.rs:L158:C0020
// /// The range of items currently visible in the list, after applying the scroll event.

// list.rs:L161:C0021
// /// The number of items that are currently visible in the list, after applying the scroll event.

// list.rs:L164:C0022
// /// Whether the list has been scrolled.

// list.rs:L167:C0023
// /// Whether the list is currently in follow-tail mode (auto-scrolling to end).

// list.rs:L171:C0024
// /// The sizing behavior to apply during layout.

// list.rs:L174:C0025
// /// The list should calculate its size based on the size of its items.

// list.rs:L176:C0026
// /// The list should not calculate a fixed size.

// list.rs:L181:C0027
// /// The measuring behavior to apply during layout.

// list.rs:L184:C0028
// /// Measure all items in the list.

// list.rs:L185:C0029
// /// Note: This can be expensive for the first frame in a large list.

// list.rs:L187:C0030
// /// Only measure visible items

// list.rs:L201:C0031
// /// The horizontal sizing behavior to apply during layout.

// list.rs:L204:C0032
// /// List items' width can never exceed the width of the list.

// list.rs:L207:C0033
// /// List items' width may go over the width of the list, if any item is wider.

// list.rs:L223:C0034
// /// Frame state used by the [List] element after layout.

// list.rs:L307:C0035
// /// Construct a new list state, for storage on a view.

// list.rs:L308:C0036
// ///

// list.rs:L309:C0037
// /// The overdraw parameter controls how much extra space is rendered

// list.rs:L310:C0038
// /// above and below the visible area. Elements within this area will

// list.rs:L311:C0039
// /// be measured even though they are not visible. This can help ensure

// list.rs:L312:C0040
// /// that the list doesn't flicker or pop in when scrolling.

// list.rs:L332:C0041
// /// Set the list to measure all items in the list in the first layout phase.

// list.rs:L333:C0042
// ///

// list.rs:L334:C0043
// /// This is useful for ensuring that the scrollbar size is correct instead of based on only rendered elements.

// list.rs:L340:C0044
// /// Pre-populate every unmeasured item with a uniform height hint so the scrollbar thumb

// list.rs:L341:C0045
// /// is correctly sized from the first frame, without measuring all items up front.

// list.rs:L342:C0046
// ///

// list.rs:L343:C0047
// /// As items are actually rendered their real heights replace the hint, so the scrollbar

// list.rs:L344:C0048
// /// converges to the exact size over time. This is a cheaper alternative to [`Self::measure_all`]

// list.rs:L345:C0049
// /// for lists where items have roughly uniform heights (e.g. table rows).

// list.rs:L351:C0050
// /// Reset this instantiation of the list state.

// list.rs:L352:C0051
// ///

// list.rs:L353:C0052
// /// Note that this will cause scroll events to be dropped until the next paint.

// list.rs:L367:C0053
// /// Reset the list to `element_count` items, pre-populating every item with a

// list.rs:L368:C0054
// /// uniform height hint so the scrollbar thumb is correctly sized from the first

// list.rs:L369:C0055
// /// frame even for off-screen items.

// list.rs:L394:C0056
// /// Remeasure all items while preserving proportional scroll position.

// list.rs:L395:C0057
// ///

// list.rs:L396:C0058
// /// Use this when item heights may have changed (e.g., font size changes)

// list.rs:L397:C0059
// /// but the number and identity of items remains the same.

// list.rs:L403:C0060
// /// Mark items in `range` as needing remeasurement while preserving

// list.rs:L404:C0061
// /// the current scroll position. Unlike [`Self::splice`], this does

// list.rs:L405:C0062
// /// not change the number of items or blow away `logical_scroll_top`.

// list.rs:L406:C0063
// ///

// list.rs:L407:C0064
// /// Use this when an item's content has changed and its rendered

// list.rs:L408:C0065
// /// height may be different (e.g., streaming text, tool results

// list.rs:L409:C0066
// /// loading), but the item itself still exists at the same index.

// list.rs:L443:C0067
// // Rebuild the tree, replacing items in the range with

// list.rs:L444:C0068
// // Unmeasured copies that keep their focus handles.

// list.rs:L463:C0069
// /// The number of items in this list.

// list.rs:L468:C0070
// /// Whether the list is scrolled to the end, or `None` if the list is

// list.rs:L469:C0071
// /// not scrollable or the total content height is not yet known.

// list.rs:L487:C0072
// /// Inform the list state that the items in `old_range` have been replaced

// list.rs:L488:C0073
// /// by `count` new items that must be recalculated.

// list.rs:L493:C0074
// /// Register with the list state that the items in `old_range` have been replaced

// list.rs:L494:C0075
// /// by new items. As opposed to [`Self::splice`], this method allows an iterator of optional focus handles

// list.rs:L495:C0076
// /// to be supplied to properly integrate with items in the list that can be focused. If a focused item

// list.rs:L496:C0077
// /// is scrolled out of view, the list will continue to render it to allow keyboard interaction.

// list.rs:L540:C0078
// /// Set a handler that will be called when the list is scrolled.

// list.rs:L548:C0079
// /// Get the current scroll offset, in terms of the list's items.

// list.rs:L553:C0080
// /// Scroll the list by the given offset

// list.rs:L585:C0081
// /// Scroll the list to the very end (past the last item).

// list.rs:L586:C0082
// ///

// list.rs:L587:C0083
// /// Unlike [`scroll_to_reveal_item`], this uses the total item count as the

// list.rs:L588:C0084
// /// anchor, so the list's layout pass will walk backwards from the end and

// list.rs:L589:C0085
// /// always show the bottom of the last item — even when that item is still

// list.rs:L590:C0086
// /// growing (e.g. during streaming).

// list.rs:L600:C0087
// /// Set the follow mode for the list. In `Tail` mode, the list

// list.rs:L601:C0088
// /// will auto-scroll to the end and re-engage after the user

// list.rs:L602:C0089
// /// scrolls back to the bottom. In `Normal` mode, no automatic

// list.rs:L603:C0090
// /// following occurs.

// list.rs:L627:C0091
// /// Pause tail-following, freezing the list at its current scroll

// list.rs:L628:C0092
// /// position. Unlike [`Self::set_follow_mode`] with [`FollowMode::Normal`],

// list.rs:L629:C0093
// /// this keeps the list in `Tail` mode, so it will resume following

// list.rs:L630:C0094
// /// automatically once the view returns to the bottom. No-op when the list

// list.rs:L631:C0095
// /// isn't currently following.

// list.rs:L632:C0096
// ///

// list.rs:L633:C0097
// /// Useful when something other than the user grows an item (e.g. zooming a

// list.rs:L634:C0098
// /// diagram) and the current position should stay put rather than snapping

// list.rs:L635:C0099
// /// to the end.

// list.rs:L646:C0100
// /// Sets a predicate queried after item layout to determine whether the measured height is stable.

// list.rs:L647:C0101
// /// Measurements reported as `false` remain provisional and are retried on later layouts.

// list.rs:L648:C0102
// /// The consumer must request a new frame when measurement becomes ready.

// list.rs:L653:C0103
// /// Returns whether the list is currently actively following the

// list.rs:L654:C0104
// /// tail (snapping to the end on each layout).

// list.rs:L662:C0105
// /// Scroll the list to the given offset

// list.rs:L678:C0106
// /// Scroll the list to the given item, such that the item is fully visible.

// list.rs:L710:C0107
// /// Get the bounds for the given item in window coordinates, if it's

// list.rs:L711:C0108
// /// been rendered.

// list.rs:L741:C0109
// /// Call this method when the user starts dragging the scrollbar.

// list.rs:L742:C0110
// ///

// list.rs:L743:C0111
// /// This will prevent the height reported to the scrollbar from changing during the drag

// list.rs:L744:C0112
// /// as items in the overdraw get measured, and help offset scroll position changes accordingly.

// list.rs:L750:C0113
// /// Called when the user stops dragging the scrollbar.

// list.rs:L751:C0114
// ///

// list.rs:L752:C0115
// /// See `scrollbar_drag_started`.

// list.rs:L757:C0116
// /// Returns `true` if the scrollbar is currently being dragged.

// list.rs:L758:C0117
// ///

// list.rs:L759:C0118
// /// This is set between [`scrollbar_drag_started`](Self::scrollbar_drag_started)

// list.rs:L760:C0119
// /// and [`scrollbar_drag_ended`](Self::scrollbar_drag_ended) calls. Useful for

// list.rs:L761:C0120
// /// consumers that need to distinguish scrollbar drags from wheel/trackpad scrolls,

// list.rs:L762:C0121
// /// e.g. to suppress auto-scroll behavior during manual positioning.

// list.rs:L767:C0122
// /// Set the offset from the scrollbar

// list.rs:L772:C0123
// /// Returns the maximum scroll offset according to the items we have measured.

// list.rs:L773:C0124
// /// This value remains constant while dragging to prevent the scrollbar from moving away unexpectedly.

// list.rs:L779:C0125
// /// Returns the current scroll offset adjusted for the scrollbar.

// list.rs:L780:C0126
// ///

// list.rs:L781:C0127
// /// The returned offset has a negative `y` component representing

// list.rs:L782:C0128
// /// how far the content has scrolled.

// list.rs:L800:C0129
// /// Return the bounds of the viewport in pixels.

// list.rs:L805:C0130
// /// Returns whether the item is entirely above the viewport, or `None` if

// list.rs:L806:C0131
// /// the list has not measured enough layout to know.

// list.rs:L807:C0132
// ///

// list.rs:L808:C0133
// /// A zero-height viewport still yields a definitive answer: callers may

// list.rs:L809:C0134
// /// size sibling UI based on this query (potentially squeezing the list

// list.rs:L810:C0135
// /// itself to zero height), so returning `None` in that case would make

// list.rs:L811:C0136
// /// the answer oscillate from frame to frame.

// list.rs:L817:C0137
// // Rows before the logical scroll top have no item bounds, but

// list.rs:L818:C0138
// // their position relative to the viewport is known from scroll state.

// list.rs:L826:C0139
// /// Returns whether the item is entirely below the viewport, or `None` if

// list.rs:L827:C0140
// /// the list has not measured enough layout to know.

// list.rs:L828:C0141
// ///

// list.rs:L829:C0142
// /// See [`Self::item_is_above_viewport`] for why a zero-height viewport

// list.rs:L830:C0143
// /// still yields a definitive answer.

// list.rs:L836:C0144
// // Rows before the logical scroll top have no item bounds, but

// list.rs:L837:C0145
// // their position relative to the viewport is known from scroll state.

// list.rs:L876:C0146
// // Drop scroll events after a reset, since we can't calculate

// list.rs:L877:C0147
// // the new logical scroll top without the item heights

// list.rs:L1078:C0148
// // Render items after the scroll top, including those in the trailing overdraw

// list.rs:L1130:C0149
// // Prepare to start walking upward from the item at the scroll top.

// list.rs:L1133:C0150
// // If the rendered items do not fill the visible region, then adjust

// list.rs:L1134:C0151
// // the scroll top upward.

// list.rs:L1194:C0152
// // Measure items in the leading overdraw

// list.rs:L1227:C0153
// // If follow_tail mode is on but the user scrolled away

// list.rs:L1228:C0154
// // (is_following is false), check whether the current scroll

// list.rs:L1229:C0155
// // position has returned to the bottom.

// list.rs:L1239:C0156
// // If none of the visible items are focused, check if an off-screen item is focused

// list.rs:L1240:C0157
// // and include it to be rendered after the visible items so keyboard interaction continues

// list.rs:L1241:C0158
// // to work for it.

// list.rs:L1297:C0159
// // Avoid honoring autoscroll requests from elements other than our children.

// list.rs:L1300:C0160
// // Only paint the visible items, if there is actually any space for them (taking padding into account)

// list.rs:L1316:C0161
// // The requested top can sit above this item's own

// list.rs:L1317:C0162
// // top. Walk into earlier items so the offset stays

// list.rs:L1318:C0163
// // non-negative and no blank space appears above the

// list.rs:L1319:C0164
// // list.

// list.rs:L1349:C0165
// // Account for the height of the element down until the autoscroll bottom.

// list.rs:L1352:C0166
// // Keep decreasing the scroll top until we fill all the available space.

// list.rs:L1387:C0167
// // Scrollbar support

// list.rs:L1396:C0168
// // Scrollbar drag positions are computed from the content height

// list.rs:L1397:C0169
// // captured at drag start, so map them back using the same height.

// list.rs:L1404:C0170
// // If content grew during the drag, the frozen bottom is below the

// list.rs:L1405:C0171
// // live bottom. Treat dragging to the frozen end as resuming tail follow.

// list.rs:L1445:C0172
// /// An offset into the list's items, in terms of the item index and the number

// list.rs:L1446:C0173
// /// of pixels off the top left of the item.

// list.rs:L1449:C0174
// /// The index of an item in the list

// list.rs:L1451:C0175
// /// The number of pixels to offset from the item index.

// list.rs:L1485:C0176
// // If we don't have the last layout bounds (first render),

// list.rs:L1486:C0177
// // we might just use the overdraw value as the available height to layout enough items.

// list.rs:L1562:C0178
// // If the width of the list or the list content insets have changed,

// list.rs:L1563:C0179
// // invalidate all cached item heights

// list.rs:L1621:C0180
// // Register the scroll listener before painting children so that, in

// list.rs:L1622:C0181
// // the bubble phase (which runs in reverse registration order),

// list.rs:L1623:C0182
// // children's scroll-wheel handlers run first and can stop propagation

// list.rs:L1624:C0183
// // to prevent the list from scrolling. This matches the ordering of

// list.rs:L1625:C0184
// // div-based scroll containers.
