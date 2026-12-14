// SPDX-License-Identifier: Apache-2.0
module gpuisvg

// Original production commentary; executable translations live beside this file.
// Rust source line 18
// /// An SVG element.
// Rust source line 28
// /// Create a new SVG element.
// Rust source line 42
// /// Set the path to the SVG file for this element.
// Rust source line 48
// /// Set the path to the SVG file for this element.
// Rust source line 54
// /// Set the raw SVG data for this element.
// Rust source line 55
// /// The SVG will be rendered directly from the provided bytes.
// Rust source line 57
// // Generate a unique deterministic path based on the data hash for caching
// Rust source line 67
// /// Transform the SVG element with the given transformation.
// Rust source line 68
// /// Note that this won't effect the hitbox or layout of the element, only the rendering.
// Rust source line 74
// /// Continuously animate the SVG between two transformations, phase-locked to the
// Rust source line 75
// /// app's shared animation clock like [`crate::Animation::repeat_synced`].
// Rust source line 76
// ///
// Rust source line 77
// /// The SVG is painted once. On later frames the window moves it in the scene it
// Rust source line 78
// /// already has and presents that again, instead of re-rendering this view.
// Rust source line 79
// ///
// Rust source line 80
// /// This replaces [`Self::with_transformation`], and like it doesn't affect layout
// Rust source line 81
// /// or hit testing. The SVG is still clipped and ordered by the bounds of its
// Rust source line 82
// /// starting transformation, so keep its motion close to them.
// Rust source line 164
// // Without an animation, such as with reduced motion, the SVG is
// Rust source line 165
// // drawn at its starting transformation.
// Rust source line 170
// // The scene applies an animated sprite's alpha before each present,
// Rust source line 171
// // on top of the color it is inserted with.
// Rust source line 242
// /// A transformation to apply to an SVG element.
// Rust source line 263
// /// Create a new Transformation with the specified scale along each axis.
// Rust source line 271
// /// Create a new Transformation with the specified translation.
// Rust source line 279
// /// Create a new Transformation with the specified rotation in radians.
// Rust source line 288
// /// Create a new Transformation that multiplies the SVG's alpha by `alpha`.
// Rust source line 296
// /// Update the alpha factor of this transformation. Unlike an element's
// Rust source line 297
// /// opacity, this only applies to the SVG itself.
// Rust source line 307
// /// Update the scaling factor of this transformation.
// Rust source line 313
// /// Update the translation value of this transformation.
// Rust source line 319
// /// Update the rotation angle of this transformation.
// Rust source line 330
// //Note: if you read this as a sequence of matrix multiplications, start from the bottom
// Rust source line 339
// /// How a value's rate of change varies over one pass of a [`TimedTransformation`].
// Rust source line 342
// /// A constant rate.
// Rust source line 345
// /// Starts slowly and accelerates.
// Rust source line 347
// /// Starts and ends slowly, and speeds up in the middle.
// Rust source line 349
// /// Starts quickly and decelerates to a stop.
// Rust source line 351
// /// Two quick beats, a strong one then a weaker one, followed by a rest.
// Rust source line 352
// /// Unlike the other easings it ends where it started, so the value
// Rust source line 353
// /// reaches `to` at the first beat and is back at `from` by the end.
// Rust source line 369
// /// A [`Transformation`] that repeatedly moves from one pose to another over a
// Rust source line 370
// /// period, for [`Svg::with_timed_transformation`].
// Rust source line 371
// ///
// Rust source line 372
// /// Each value of the transformation has its own [`Easing`], so for example an
// Rust source line 373
// /// SVG can grow quickly at first while fading at a constant rate.
// Rust source line 388
// /// Create a timed transformation that repeats every `period`. It animates
// Rust source line 389
// /// nothing until [`Self::from`] and [`Self::to`] differ.
// Rust source line 404
// /// Create a timed transformation that turns `from` clockwise, one full
// Rust source line 405
// /// turn per `period`.
// Rust source line 416
// /// Set the transformation at the start of each period.
// Rust source line 422
// /// Set the transformation reached at the end of each period.
// Rust source line 428
// /// Set the easing of every value.
// Rust source line 437
// /// Set the easing of the scale.
// Rust source line 443
// /// Set the easing of the translation.
// Rust source line 449
// /// Set the easing of the rotation.
// Rust source line 455
// /// Set the easing of the alpha.
// Rust source line 461
// /// Move from the start to the end and back again within each period,
// Rust source line 462
// /// instead of jumping back to the start.
// Rust source line 468
// /// Present at most `max_fps` frames per second while nothing but timed
// Rust source line 469
// /// transformations needs a frame. The least restrictive limit in a window
// Rust source line 470
// /// wins. Values that are not finite and positive are ignored.
// Rust source line 482
// /// The transformation `elapsed` time after the animation clock started.
// Rust source line 526
// /// A timed transformation that stays at `transformation`.
