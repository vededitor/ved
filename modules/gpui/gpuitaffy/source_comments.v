// SPDX-License-Identifier: GPL-3.0-or-later
module gpuitaffy

// Original source documentation and implementation comments, indexed by the
// pinned Rust lines in docs/gpuitaffy_translation.json.

// Rust line 28
/// Lets a node hold any [`KeyedMeasure`] in a single allocation.

// Rust line 30
/// `final_layout` is false when Taffy is only probing the node's size.

// Rust line 41
/// Replaces `previous` in place when it already holds a `KeyedMeasure<K, F>`, returning

// Rust line 42
/// whether `reuse` said its cached sizes still apply. Returns `Err((key, measure))` when

// Rust line 43
/// the node held a measure of a different type and needs a fresh allocation.

// Rust line 44
///

// Rust line 45
/// Unlike the rest of a layout request, this reads the node's context, which with the

// Rust line 46
/// `stacker` feature may only be done from a stack-safe function.

// Rust line 96
/// A measure function and the key describing what its measured size depends on.

// Rust line 136
/// Kept outside of Taffy, whose context map hashes every access and marks a node dirty

// Rust line 137
/// whenever its context is replaced.

// Rust line 139
/// Keeps layout nodes alive from one frame to the next, so Taffy's layout cache can

// Rust line 140
/// skip subtrees whose styles and children didn't change.

// Rust line 143
/// Unrounded absolute border-box top-left per-node coordinate in device pixels.

// Rust line 149
/// Layout nodes requested by elements under one element ID path, in request order.

// Rust line 150
///

// Rust line 151
/// Elements without IDs are distinguished only by their order within the nearest ancestor

// Rust line 152
/// with one. Which node a request reuses only affects how much of Taffy's cache survives:

// Rust line 153
/// a reused node's style, children and measure function are always brought up to date.

// Rust line 156
/// How many of `nodes` were requested this frame.

// Rust line 162
/// What the node's Taffy style was converted from, compared before converting again.

// Rust line 164
/// The last frame the node was requested in.

// Rust line 166
/// Whether `stretch_auto_size_to_fill` changed the Taffy style since it was converted.

// Rust line 174
/// Nodes no element requested last frame, detached from the tree. A request that

// Rust line 175
/// misses reuses one before allocating, and those still unused at the end of this

// Rust line 176
/// frame are removed.

// Rust line 179
/// Scale factor Taffy's cached device-pixel styles and measurements were computed at.

// Rust line 204
/// Drops every layout node kept from earlier frames, so the next frame builds its

// Rust line 205
/// tree from scratch.

// Rust line 215
/// Clears the layout cache when the window's scale factor changes. Taffy stores styles

// Rust line 216
/// and measured leaf sizes in device pixels, so none of the cached layouts apply at a

// Rust line 217
/// different scale factor.

// Rust line 234
/// Ends the frame: nodes that weren't requested during it are evicted.

// Rust line 258
/// See [`Window::request_keyed_measure`].

// Rust line 283
// A measure that measures the same as the node's previous one keeps the sizes

// Rust line 284
// Taffy cached from it; any other must invalidate them. Updating a same-type

// Rust line 285
// context in place avoids allocating and freeing a Box on steady-state frames.

// Rust line 312
// This is safe because LayoutId is repr(transparent) to taffy::tree::NodeId.

// Rust line 359
// Unlike `new_with_children`, this detaches children from their previous parents.

// Rust line 370
/// Treats any `auto` dimension of the given node's style as filling `size`.

// Rust line 371
///

// Rust line 372
/// This is applied to window roots before layout so they behave like the

// Rust line 373
/// root element on the web, which stretches to fill the initial containing

// Rust line 374
/// block (the viewport) unless given an explicit size. Explicitly styled

// Rust line 375
/// dimensions are preserved.

// Rust line 388
// The next request for this node must restore its style, unless it is stretched

// Rust line 389
// again; it may not be a root by then.

// Rust line 405
// Used to understand performance

// Rust line 411
// Count this child.

// Rust line 414
// Count all of this child's children.

// Rust line 421
// Used to understand performance

// Rust line 438
// Used to understand performance

// Rust line 460
// Leaving this here until we have a better instrumentation approach.

// Rust line 461
// println!("Laying out {} children", self.count_all_children(id)?);

// Rust line 462
// println!("Max layout depth: {}", self.max_depth(0, id)?);

// Rust line 464
// Output the edges (branches) of the tree in Mermaid format for visualization.

// Rust line 465
// println!("Edges:");

// Rust line 466
// for (a, b) in self.get_edges(id)? {

// Rust line 467
//     println!("N{} --> N{}", u64::from(a), u64::from(b));

// Rust line 468
// }

// Rust line 469
//

// Rust line 471
// A node computed as a root may still be attached to a parent from an earlier

// Rust line 472
// frame that no element requested in this one. Its layout must not be relative to

// Rust line 473
// that parent.

// Rust line 564
// Pixel snapping

// Rust line 565
//

// Rust line 566
// Painting primitives at non-integer pixel coordinates produces blurry

// Rust line 567
// output. Pixel snapping converts layout coordinates into integer

// Rust line 568
// device-pixel coordinates so painted edges land exactly on physical

// Rust line 569
// pixel boundaries.

// Rust line 570
//

// Rust line 571
// Non-integer coordinates can arise for several reasons, including:

// Rust line 572
//   - flex distribution, percentages, centering, and text measurement

// Rust line 573
//     can produce fractional element sizes and positions;

// Rust line 574
//   - at fractional scale factors (for example 125% or 150%), integer

// Rust line 575
//     logical-pixel values can map to non-integer device-pixel values.

// Rust line 576
//

// Rust line 577
// We pixel-snap by rounding in device-pixel space, after multiplying

// Rust line 578
// by `scale_factor`, so that snapping targets physical pixels. Bounds

// Rust line 579
// are divided by `scale_factor` before being returned to GPUI.

// Rust line 580
//

// Rust line 581
// Midpoints are rounded toward zero. This is a stylistic choice: a

// Rust line 582
// 1-logical-pixel line at 150% scale should render as 1 dp rather than

// Rust line 583
// 2 dp.

// Rust line 584
//

// Rust line 585
// Pixel snapping is done in two phases:

// Rust line 586
//

// Rust line 587
//  1. Pre-layout metric snapping. Before Taffy computes layout, all

// Rust line 588
//     authored absolute lengths are rounded in `to_taffy`. This

// Rust line 589
//     includes borders, padding, gaps, and explicit sizes.

// Rust line 590
//     Custom-measured leaf nodes have their measured sizes rounded up

// Rust line 591
//     to integer device-pixel lengths.

// Rust line 592
//

// Rust line 593
//  2. Post-layout edge snapping. After Taffy resolves the tree, layout

// Rust line 594
//     relationships such as flex shares, grid tracks, percentages, and

// Rust line 595
//     centering can produce new fractional edge positions. Boxes now

// Rust line 596
//     have edges in absolute coordinates, and snapping must decide

// Rust line 597
//     where those edges land on the device-pixel grid.

// Rust line 598
//

// Rust line 599
// Ideally, post-layout snapping would satisfy:

// Rust line 600
//

// Rust line 601
//  - Edge closure. Two raw layout edges at the same absolute position

// Rust line 602
//    should snap to the same pixel column.

// Rust line 603
//  - Translation stability. A component's internal geometry should not

// Rust line 604
//    change when it moves to a new absolute position.

// Rust line 605
//

// Rust line 606
// These goals are in tension because rounding is not associative.

// Rust line 607
// The simple local schemes make different tradeoffs:

// Rust line 608
//

// Rust line 609
//  - Absolute edge rounding gives each window coordinate one answer,

// Rust line 610
//    so coincident edges always close globally. But a span's snapped

// Rust line 611
//    length is `round(far) - round(near)`, which may change by 1 dp

// Rust line 612
//    as its absolute origin moves.

// Rust line 613
//

// Rust line 614
//  - Parent-relative edge rounding rounds each child inside its

// Rust line 615
//    parent's coordinate space. This guarantees translation stability,

// Rust line 616
//    but a shared edge reached through different parents can

// Rust line 617
//    accumulate different rounding, causing non-closure between

// Rust line 618
//    cousins.

// Rust line 619
//

// Rust line 620
//  - Length rounding rounds each width, height, and thickness

// Rust line 621
//    independently and then places boxes from those rounded lengths.

// Rust line 622
//    Sizes stay stable under translation, but neighboring boxes derive

// Rust line 623
//    their shared boundary from different sources, so closure is not

// Rust line 624
//    guaranteed.

// Rust line 625
//

// Rust line 626
// We apply absolute edge rounding for each element's outer box in

// Rust line 627
// post-layout rounding to preserve closure. Border and padding widths

// Rust line 628
// are not touched by post-layout rounding; they keep their pre-layout

// Rust line 629
// rounded value so that they remain stable under translation.

// Rust line 630
//

// Rust line 631
// This gives both closure and translation stability in the case that

// Rust line 632
// all local metrics are integer device-pixel lengths. Pre-layout

// Rust line 633
// rounding covers that in most cases. The exception is metrics

// Rust line 634
// resolved by layout relationships, such as percentages. Outer box

// Rust line 635
// edges will still close globally, and painted border widths are still

// Rust line 636
// snapped independently, but the raw content-box origin can carry a

// Rust line 637
// 1dp residual into descendants.

// Rust line 694
// Every node an element requested this frame had its children set to nodes also

// Rust line 695
// requested this frame, so an unrequested node's parent is unrequested too (or it

// Rust line 696
// has none). Clearing their children therefore detaches all of them without

// Rust line 697
// touching the live tree. Measure functions can hold on to anything, so they're

// Rust line 698
// dropped now rather than when the node is reused or removed.

// Rust line 710
/// A unique identifier for a layout node, generated when requesting a layout from Taffy

// Rust line 717
// SAFETY: LayoutId is repr(transparent) to taffy::tree::NodeId.

// Rust line 767
// Conversion reads the copied fields, not `Style`, so a field can't affect layout

// Rust line 768
// without also being compared to decide whether to convert again.

// Rust line 771
/// The fields of a [`Style`] that affect layout, and what their lengths are

// Rust line 772
/// resolved against.

// Rust line 847
// grid-template-*: repeat(<number>, minmax(0, 1fr));

// Rust line 854
// grid-template-*: repeat(<number>, minmax(min-content, 1fr));

// Rust line 861
// grid-template-*: repeat(<number>, minmax(0, max-content))

// Rust line 1066
/// The space available for an element to be laid out in

// Rust line 1069
/// The amount of space available is the specified number of pixels

// Rust line 1071
/// The amount of space available is indefinite and the node should be laid out under a min-content constraint

// Rust line 1074
/// The amount of space available is indefinite and the node should be laid out under a max-content constraint

// Rust line 1079
/// Returns a `Size` with both width and height set to `AvailableSpace::MinContent`.

// Rust line 1080
///

// Rust line 1081
/// This function is useful when you want to create a `Size` with the minimum content constraints

// Rust line 1082
/// for both dimensions.

// Rust line 1083
///

// Rust line 1084
/// # Examples

// Rust line 1085
///

// Rust line 1086
/// ```

// Rust line 1087
/// use gpui::AvailableSpace;

// Rust line 1088
/// let min_content_size = AvailableSpace::min_size();

// Rust line 1089
/// assert_eq!(min_content_size.width, AvailableSpace::MinContent);

// Rust line 1090
/// assert_eq!(min_content_size.height, AvailableSpace::MinContent);

// Rust line 1091
/// ```
