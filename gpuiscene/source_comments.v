// SPDX-License-Identifier: Apache-2.0
module gpuiscene

// Exact original comment tokens, keyed by pinned source line.
// Rust source line 1
// todo("windows"): remove

// Rust source line 20
/// A boolean stored as a `u32` so that GPU-facing structs contain no

// Rust source line 21
/// compiler-inserted padding bytes, which would be undefined behavior to

// Rust source line 22
/// reinterpret as `&[u8]` when writing instance buffers. Guaranteed to be

// Rust source line 23
/// `0` or `1` by construction; shaders read it as a `u32`/`uint`.

// Rust source line 35
/// The wrapped boolean.

// Rust source line 46
/// Whether a native view was painted in the layer, which then can't be

// Rust source line 47
/// drawn as one: what was painted after the view has to cover it.

// Rust source line 89
/// Inserts a sprite that [`Self::advance_animations`] keeps moving. The

// Rust source line 90
/// sprite's color is taken as its color before the animation's alpha.

// Rust source line 103
/// How long the window may wait between presents of this scene while only

// Rust source line 104
/// its animations need a frame: `None` when nothing in it animates, and

// Rust source line 105
/// zero when an animation wants every frame.

// Rust source line 118
/// Moves every animated sprite to its pose at `elapsed` time on the app's

// Rust source line 119
/// synced animation clock, without the scene being rebuilt.

// Rust source line 176
/// Inserts a layer that a native view was painted in.

// Rust source line 177
///

// Rust source line 178
/// A layer's primitives share one place in the drawing order, where they

// Rust source line 179
/// are drawn by kind and not in the order they were painted. A native

// Rust source line 180
/// view erases what is drawn before it, so the layer is inserted in parts:

// Rust source line 181
/// what was painted before each view, the view, and what was painted after.

// Rust source line 224
/// Returns whether the primitive was kept, rather than clipped away.

// Rust source line 290
// Animation ids index the scene they were inserted into.

// Rust source line 327
// Sorting moved the sprites, so animations learn where theirs ended up.

// Rust source line 337
/// Drops every occurrence of a native view but the one painted first,

// Rust source line 338
/// because a platform view can only be in one place.

// Rust source line 339
///

// Rust source line 340
/// That is the occurrence whose hitbox takes the view's mouse input. It

// Rust source line 341
/// isn't always the first in the drawing order, which depends on what each

// Rust source line 342
/// occurrence overlaps.

// Rust source line 396
/// Sorts small `(key, index)` pairs instead of the primitives themselves, then moves each

// Rust source line 397
/// primitive into place once. Primitives are large, so a comparison sort that shuffles them

// Rust source line 398
/// directly spends most of its time copying. Ties keep insertion order, as `sort_by_key`

// Rust source line 399
/// does, because the index is part of what is sorted.

// Rust source line 415
// `keys[target].1` is the source index for `target`. Follow each cycle of that

// Rust source line 416
// permutation, marking visited slots by pointing them at themselves.

// Rust source line 436
/// The depth step between consecutive quads in a frame with `quad_count` quads.

// Rust source line 442
/// Maps a quad's index in [`Scene::quads`] to depth, with greater values closer.

// Rust source line 469
/// We guarantee that overlapping primitives are drawn in paint order.

// Rust source line 470
/// But, to improve GPU draw batching, the renderer sorts primitives that

// Rust source line 471
/// share a draw order by kind, then by atlas texture, and only then in

// Rust source line 472
/// paint order. So, a primitive can only share the draw order of the

// Rust source line 473
/// topmost primitive it overlaps if that primitive's kind is at most the

// Rust source line 474
/// one returned here. Otherwise, it needs a new draw order.

// Rust source line 888
// align to 8 bytes

// Rust source line 915
// align to 8 bytes

// Rust source line 924
/// The style of a border.

// Rust source line 928
/// A solid border.

// Rust source line 931
/// A dashed border.

// Rust source line 935
/// A data type representing a 2 dimensional transformation that can be applied to an element.

// Rust source line 939
/// 2x2 matrix containing rotation and scale,

// Rust source line 940
/// stored row-major

// Rust source line 942
/// translation vector

// Rust source line 949
/// The unit matrix, has no effect.

// Rust source line 957
/// Move the origin by a given point

// Rust source line 965
/// Clockwise rotation in radians around the origin

// Rust source line 976
/// Scale around the origin

// Rust source line 984
/// Perform matrix multiplication with another transformation

// Rust source line 985
/// to produce a new transformation that is the result of

// Rust source line 986
/// applying both transformations: first, `other`, then `self`.

// Rust source line 992
// Perform matrix multiplication

// Rust source line 1019
/// The smallest bounds that contain `bounds` once it is transformed.

// Rust source line 1044
/// Apply transformation to a point, mainly useful for debugging

// Rust source line 1076
/// Refers to an animation of the scene a sprite is inserted into.

// Rust source line 1077
///

// Rust source line 1078
/// A single `u32` so it fits the sprite's existing padding and leaves the

// Rust source line 1079
/// instance layout unchanged on every backend; renderers ignore it.

// Rust source line 1085
/// No animation.

// Rust source line 1095
/// A [`TimedTransformation`] the window applies to a sprite right before

// Rust source line 1096
/// every present, so the scene can be presented again without being redrawn.

// Rust source line 1133
// align to 8 bytes

// Rust source line 1183
/// Where a platform view shows through the scene.

// Rust source line 1184
///

// Rust source line 1185
/// The view sits beneath the window's rendered content, so the renderer

// Rust source line 1186
/// erases everything painted earlier within these bounds, and everything

// Rust source line 1187
/// painted later covers the view. The view is therefore treated as opaque.

// Rust source line 1190
/// The view's position among the scene's other primitives.

// Rust source line 1192
/// The view these bounds belong to.

// Rust source line 1194
/// The hitbox that decides whether a mouse position reaches the view.

// Rust source line 1196
/// Where the view is laid out, before clipping.

// Rust source line 1198
/// The clip applied to the view.

// Rust source line 1200
/// The color to show where the view has not caught up with these bounds,

// Rust source line 1201
/// or a transparent color for none.

// Rust source line 1220
// align to 8 bytes

// Rust source line 1227
/// The path's bounds, in device pixels.

// Rust source line 1232
// align to 8 bytes

// Rust source line 1261
/// Bins `path` into tiles, to be filled with `color` within `content_mask`.
