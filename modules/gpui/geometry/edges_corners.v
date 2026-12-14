// SPDX-License-Identifier: Apache-2.0
// Copyright Zed Industries, Inc.
module geometry

// BEGIN GENERATED GEOMETRY DOCS 1844
// Constructs `Edges` where all sides are set to the same specified value.
//
// This function creates an `Edges` instance with the `top`, `right`, `bottom`, and `left` fields all initialized
// to the same value provided as an argument. This is useful when you want to have uniform edges around a box,
// such as padding or margin with the same size on all sides.
//
// # Arguments
//
// * `value` - The value to set for all four sides of the edges.
//
// # Returns
//
// An `Edges` instance with all sides set to the given value.
//
// # Examples
//
// ```v
// uniform_edges := edges_all(10.0)
// assert uniform_edges.top == 10.0
// assert uniform_edges.right == 10.0
// assert uniform_edges.bottom == 10.0
// assert uniform_edges.left == 10.0
// ```
// END GENERATED GEOMETRY DOCS
pub fn edges_all[T](value T) Edges[T] {
	return Edges[T]{ top: clone_value(&value), right: clone_value(&value), bottom: clone_value(&value), left: value }
}

pub fn (e &Edges[T]) clone() Edges[T] {
	return Edges[T]{ top: clone_value(&e.top), right: clone_value(&e.right), bottom: clone_value(&e.bottom), left: clone_value(&e.left) }
}

pub fn (e Edges[T]) + (other Edges[T]) Edges[T] {
	return Edges[T]{ top: e.top + other.top, right: e.right + other.right, bottom: e.bottom + other.bottom, left: e.left + other.left }
}

pub fn (e Edges[T]) * (other Edges[T]) Edges[T] {
	return Edges[T]{ top: e.top * other.top, right: e.right * other.right, bottom: e.bottom * other.bottom, left: e.left * other.left }
}

pub fn (mut e Edges[T]) mul_assign[S](rhs S) {
	e.top = multiply(clone_value(&e.top), clone_value(&rhs))
	e.right = multiply(clone_value(&e.right), clone_value(&rhs))
	e.bottom = multiply(clone_value(&e.bottom), clone_value(&rhs))
	e.left = multiply(clone_value(&e.left), rhs)
}

// BEGIN GENERATED GEOMETRY DOCS 1877
// Applies a function to each field of the `Edges`, producing a new `Edges[U]`.
//
// This method allows for converting an `Edges[T]` to an `Edges[U]` by specifying a closure
// that defines how to convert between the two types. The closure is applied to each field
// (`top`, `right`, `bottom`, `left`), resulting in new edges of the desired type.
//
// # Arguments
//
// * `f` - A closure that takes a reference to a value of type `T` and returns a value of type `U`.
//
// # Returns
//
// Returns a new `Edges[U]` with each field mapped by the provided function.
//
// # Examples
//
// ```v
// edges := Edges[int]{top: 10, right: 20, bottom: 30, left: 40}
// edges_float := edges.map[f32](fn (value &int) f32 { return f32(*value) * f32(1.1) })
// assert edges_float == Edges[f32]{top: 11.0, right: 22.0, bottom: 33.0, left: 44.0}
// ```
// END GENERATED GEOMETRY DOCS
pub fn (e &Edges[T]) map[U](f fn (&T) U) Edges[U] {
	return Edges[U]{ top: f(&e.top), right: f(&e.right), bottom: f(&e.bottom), left: f(&e.left) }
}

// BEGIN GENERATED GEOMETRY DOCS 1911
// Checks if any of the edges satisfy a given predicate.
//
// This method applies a predicate function to each field of the `Edges` and returns `true` if any field satisfies the predicate.
//
// # Arguments
//
// * `predicate` - A closure that takes a reference to a value of type `T` and returns a `bool`.
//
// # Returns
//
// Returns `true` if the predicate returns `true` for any of the edge values, `false` otherwise.
//
// # Examples
//
// ```v
// edges := Edges[int]{top: 10, right: 0, bottom: 5, left: 0}
//
// assert edges.any(fn (value &int) bool { return *value == 0 })
// assert edges.any(fn (value &int) bool { return *value > 0 })
// assert !edges.any(fn (value &int) bool { return *value > 10 })
// ```
// END GENERATED GEOMETRY DOCS
pub fn (e &Edges[T]) any(predicate fn (&T) bool) bool {
	return predicate(&e.top) || predicate(&e.right) || predicate(&e.bottom) || predicate(&e.left)
}

// BEGIN GENERATED GEOMETRY DOCS 1947
// Sets the edges of the `Edges` struct to `auto`, which is a special value that allows the layout engine to automatically determine the size of the edges.
//
// This is typically used in layout contexts where the exact size of the edges is not important, or when the size should be calculated based on the content or container.
//
// # Returns
//
// Returns an `Edges[Length]` with all edges set to `auto()`.
//
// # Examples
//
// ```v
// auto_edges := edges_auto()
// assert auto_edges.top == auto()
// assert auto_edges.right == auto()
// assert auto_edges.bottom == auto()
// assert auto_edges.left == auto()
// ```
// END GENERATED GEOMETRY DOCS
pub fn edges_auto() Edges[Length] { return edges_all(auto()) }

// BEGIN GENERATED GEOMETRY DOCS 1974
// Sets the edges of the `Edges` struct to zero, which means no size or thickness.
//
// This is typically used when you want to specify that a box (like a padding or margin area)
// should have no edges, effectively making it non-existent or invisible in layout calculations.
//
// # Returns
//
// Returns an `Edges[Length]` with all edges set to zero length.
//
// # Examples
//
// ```v
// no_edges := edges_zero_length()
// assert no_edges.top == length_definite(definite_pixels(pixels_zero))
// assert no_edges.right == length_definite(definite_pixels(pixels_zero))
// assert no_edges.bottom == length_definite(definite_pixels(pixels_zero))
// assert no_edges.left == length_definite(definite_pixels(pixels_zero))
// ```
// END GENERATED GEOMETRY DOCS
pub fn edges_zero_length() Edges[Length] { return edges_all(length_pixels(px(0))) }

// BEGIN GENERATED GEOMETRY DOCS 2004
// Sets the edges of the `Edges` struct to zero, which means no size or thickness.
//
// This is typically used when you want to specify that a box (like a padding or margin area)
// should have no edges, effectively making it non-existent or invisible in layout calculations.
//
// # Returns
//
// Returns an `Edges[DefiniteLength]` with all edges set to zero length.
//
// # Examples
//
// ```v
// no_edges := edges_zero_definite()
// assert no_edges.top == definite_pixels(px(0.0))
// assert no_edges.right == definite_pixels(px(0.0))
// assert no_edges.bottom == definite_pixels(px(0.0))
// assert no_edges.left == definite_pixels(px(0.0))
// ```
// END GENERATED GEOMETRY DOCS
pub fn edges_zero_definite() Edges[DefiniteLength] { return edges_all(definite_pixels(px(0))) }

// BEGIN GENERATED GEOMETRY DOCS 2079
// Sets the edges of the `Edges` struct to zero, which means no size or thickness.
//
// This is typically used when you want to specify that a box (like a padding or margin area)
// should have no edges, effectively making it non-existent or invisible in layout calculations.
//
// # Returns
//
// Returns an `Edges[AbsoluteLength]` with all edges set to zero length.
//
// # Examples
//
// ```v
// no_edges := edges_zero_absolute()
// assert no_edges.top == absolute_pixels(pixels_zero)
// assert no_edges.right == absolute_pixels(pixels_zero)
// assert no_edges.bottom == absolute_pixels(pixels_zero)
// assert no_edges.left == absolute_pixels(pixels_zero)
// ```
// END GENERATED GEOMETRY DOCS
pub fn edges_zero_absolute() Edges[AbsoluteLength] { return edges_all(absolute_pixels(px(0))) }

// BEGIN GENERATED GEOMETRY DOCS 2032
// Converts the `DefiniteLength` to `Pixels` based on the parent size and the REM size.
//
// This method allows for a `DefiniteLength` value to be converted into pixels, taking into account
// the size of the parent element (for percentage-based lengths) and the size of a rem unit (for rem-based lengths).
//
// # Arguments
//
// * `parent_size` - `Size[AbsoluteLength]` representing the size of the parent element.
// * `rem_size` - `Pixels` representing the size of one REM unit.
//
// # Returns
//
// Returns an `Edges[Pixels]` representing the edges with lengths converted to pixels.
//
// # Examples
//
// ```v
// edges := Edges[DefiniteLength]{top: definite_absolute(absolute_pixels(px(10.0))), right: relative(0.5), bottom: definite_absolute(absolute_rems(rems(2.0))), left: relative(0.25)}
// parent_size := size[AbsoluteLength](absolute_pixels(px(200.0)), absolute_pixels(px(100.0)))
// rem_size := px(16.0)
// edges_in_pixels := edges_definite_to_pixels(edges, parent_size, rem_size)
//
// assert edges_in_pixels.top == px(10.0) // Absolute length in pixels
// assert edges_in_pixels.right == px(100.0) // 50% of parent width
// assert edges_in_pixels.bottom == px(32.0) // 2 rems
// assert edges_in_pixels.left == px(50.0) // 25% of parent width
// ```
// END GENERATED GEOMETRY DOCS
pub fn edges_definite_to_pixels(e Edges[DefiniteLength], parent Size[AbsoluteLength], rem_size Pixels) Edges[Pixels] {
	return Edges[Pixels]{
		top:    e.top.to_pixels(parent.height, rem_size)
		right:  e.right.to_pixels(parent.width, rem_size)
		bottom: e.bottom.to_pixels(parent.height, rem_size)
		left:   e.left.to_pixels(parent.width, rem_size)
	}
}

// BEGIN GENERATED GEOMETRY DOCS 2107
// Converts the `AbsoluteLength` to `Pixels` based on the `rem_size`.
//
// If the `AbsoluteLength` is already in pixels, it simply returns the corresponding `Pixels` value.
// If the `AbsoluteLength` is in rems, it multiplies the number of rems by the `rem_size` to convert it to pixels.
//
// # Arguments
//
// * `rem_size` - The size of one rem unit in pixels.
//
// # Returns
//
// Returns an `Edges[Pixels]` representing the edges with lengths converted to pixels.
//
// # Examples
//
// ```v
// edges := Edges[AbsoluteLength]{top: absolute_pixels(px(10.0)), right: absolute_rems(rems(1.0)), bottom: absolute_pixels(px(20.0)), left: absolute_rems(rems(2.0))}
// rem_size := px(16.0)
// edges_in_pixels := edges_absolute_to_pixels(edges, rem_size)
//
// assert edges_in_pixels.top == px(10.0) // Already in pixels
// assert edges_in_pixels.right == px(16.0) // 1 rem converted to pixels
// assert edges_in_pixels.bottom == px(20.0) // Already in pixels
// assert edges_in_pixels.left == px(32.0) // 2 rems converted to pixels
// ```
// END GENERATED GEOMETRY DOCS
pub fn edges_absolute_to_pixels(e Edges[AbsoluteLength], rem_size Pixels) Edges[Pixels] {
	return Edges[Pixels]{
		top:    e.top.to_pixels(rem_size)
		right:  e.right.to_pixels(rem_size)
		bottom: e.bottom.to_pixels(rem_size)
		left:   e.left.to_pixels(rem_size)
	}
}

// BEGIN GENERATED GEOMETRY DOCS 2149
// Scales the `Edges[Pixels]` by a given factor, returning `Edges[ScaledPixels]`.
//
// This method is typically used for adjusting the edge sizes for different display densities or scaling factors.
//
// # Arguments
//
// * `factor` - The scaling factor to apply to each edge.
//
// # Returns
//
// Returns a new `Edges[ScaledPixels]` where each edge is the result of scaling the original edge by the given factor.
//
// # Examples
//
// ```v
// edges := Edges[Pixels]{top: px(10.0), right: px(20.0), bottom: px(30.0), left: px(40.0)}
// scaled_edges := edges.scale(2.0)
// assert scaled_edges.top == scaled_pixels_from_f32(20.0)
// assert scaled_edges.right == scaled_pixels_from_f32(40.0)
// assert scaled_edges.bottom == scaled_pixels_from_f32(60.0)
// assert scaled_edges.left == scaled_pixels_from_f32(80.0)
// ```
// END GENERATED GEOMETRY DOCS
pub fn (e &Edges[Pixels]) scale(factor f32) Edges[ScaledPixels] {
	return Edges[ScaledPixels]{ top: e.top.scale(factor), right: e.right.scale(factor), bottom: e.bottom.scale(factor), left: e.left.scale(factor) }
}

// BEGIN GENERATED GEOMETRY DOCS 2186
// Returns the maximum value of any edge.
//
// # Returns
//
// The maximum `Pixels` value among all four edges.
// END GENERATED GEOMETRY DOCS
pub fn (e &Edges[Pixels]) max() Pixels {
	return e.top.max(e.right).max(e.bottom).max(e.left)
}

pub fn (e &Edges[T]) along(axis Axis) T {
	return if axis == .horizontal {
		clone_value(&e.left) + clone_value(&e.right)
	} else {
		clone_value(&e.top) + clone_value(&e.bottom)
	}
}

pub fn (e &Edges[T]) apply_along(axis Axis, f fn (T) T) Edges[T] {
	// Evaluation order follows the source's field initializer order.
	if axis == .horizontal {
		top := clone_value(&e.top)
		bottom := clone_value(&e.bottom)
		right := f(clone_value(&e.right))
		left := f(clone_value(&e.left))
		return Edges[T]{ top: top, bottom: bottom, right: right, left: left }
	}
	top := f(clone_value(&e.top))
	bottom := f(clone_value(&e.bottom))
	right := clone_value(&e.right)
	left := clone_value(&e.left)
	return Edges[T]{ top: top, bottom: bottom, right: right, left: left }
}

pub fn edges_from_f32(value f32) Edges[Pixels] { return edges_from_pixels(px(value)) }

pub fn edges_from_pixels(value Pixels) Edges[Pixels] {
	return Edges[Pixels]{value, value, value, value}
}

// BEGIN GENERATED GEOMETRY DOCS 2245
// Identifies a reference point on a 2D box, used to anchor positioned elements.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 2248
// The top left corner
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 2250
// The top right corner
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 2252
// The bottom left corner
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 2254
// The bottom right corner
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 2256
// The top center position
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 2258
// The bottom center position
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 2260
// The left center position
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 2262
// The right center position
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 2267
// Returns the directly opposite corner.
//
// # Examples
//
// ```v
// assert Anchor.top_left.opposite() == Anchor.bottom_right
// ```
// END GENERATED GEOMETRY DOCS
pub fn (anchor Anchor) opposite() Anchor {
	return match anchor {
		.top_left { Anchor.bottom_right }
		.top_right { Anchor.bottom_left }
		.bottom_left { Anchor.top_right }
		.bottom_right { Anchor.top_left }
		.top_center { Anchor.bottom_center }
		.bottom_center { Anchor.top_center }
		.left_center { Anchor.right_center }
		.right_center { Anchor.left_center }
	}
}

// BEGIN GENERATED GEOMETRY DOCS 2289
// Returns the corner across from this corner, moving along the specified axis.
//
// # Examples
//
// ```v
// result := Anchor.top_left.other_side_along(Axis.horizontal)
// assert result == Anchor.top_right
// ```
// END GENERATED GEOMETRY DOCS
pub fn (anchor Anchor) other_side_along(axis Axis) Anchor {
	if axis == .vertical {
		return match anchor {
			.top_left { Anchor.bottom_left }
			.top_right { Anchor.bottom_right }
			.bottom_left { Anchor.top_left }
			.bottom_right { Anchor.top_right }
			.top_center { Anchor.bottom_center }
			.bottom_center { Anchor.top_center }
			.left_center { Anchor.left_center }
			.right_center { Anchor.right_center }
		}
	}
	return match anchor {
		.top_left { Anchor.top_right }
		.top_right { Anchor.top_left }
		.bottom_left { Anchor.bottom_right }
		.bottom_right { Anchor.bottom_left }
		.top_center { Anchor.top_center }
		.bottom_center { Anchor.bottom_center }
		.left_center { Anchor.right_center }
		.right_center { Anchor.left_center }
	}
}

// BEGIN GENERATED GEOMETRY DOCS 2324
// Returns whether the anchor is center-positioned.
// END GENERATED GEOMETRY DOCS
pub fn (anchor &Anchor) is_center() bool {
	return *anchor in [.top_center, .bottom_center, .left_center, .right_center]
}

// BEGIN GENERATED GEOMETRY DOCS 2333
// Returns whether the anchor is bottom-positioned.
// END GENERATED GEOMETRY DOCS
pub fn (anchor &Anchor) is_bottom() bool {
	return *anchor in [.bottom_center, .bottom_left, .bottom_right]
}

// BEGIN GENERATED GEOMETRY DOCS 2343
// Represents the corners of a box in a 2D space, such as border radius.
//
// Each field represents the size of the corner on one side of the box: `top_left`, `top_right`, `bottom_right`, and `bottom_left`.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 2350
// The value associated with the top left corner.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 2352
// The value associated with the top right corner.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 2354
// The value associated with the bottom right corner.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 2356
// The value associated with the bottom left corner.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 2364
// Constructs `Corners` where all sides are set to the same specified value.
//
// This function creates a `Corners` instance with the `top_left`, `top_right`, `bottom_right`, and `bottom_left` fields all initialized
// to the same value provided as an argument. This is useful when you want to have uniform corners around a box,
// such as a uniform border radius on a rectangle.
//
// # Arguments
//
// * `value` - The value to set for all four corners.
//
// # Returns
//
// An `Corners` instance with all corners set to the given value.
//
// # Examples
//
// ```v
// uniform_corners := corners_all(5.0)
// assert uniform_corners.top_left == 5.0
// assert uniform_corners.top_right == 5.0
// assert uniform_corners.bottom_right == 5.0
// assert uniform_corners.bottom_left == 5.0
// ```
// END GENERATED GEOMETRY DOCS
pub fn corners_all[T](value T) Corners[T] {
	return Corners[T]{ top_left: clone_value(&value), top_right: clone_value(&value), bottom_right: clone_value(&value), bottom_left: value }
}

pub fn (c &Corners[T]) clone() Corners[T] {
	return Corners[T]{ top_left: clone_value(&c.top_left), top_right: clone_value(&c.top_right), bottom_right: clone_value(&c.bottom_right), bottom_left: clone_value(&c.bottom_left) }
}

// BEGIN GENERATED GEOMETRY DOCS 2397
// Returns the requested corner value, supporting all eight corner positions.
//
// For the four basic corners (TopLeft, TopRight, BottomLeft, BottomRight),
// this returns the corresponding field value directly.
//
// For the center positions (TopCenter, BottomCenter, LeftCenter, RightCenter),
// this calculates the average of the two adjacent corners.
//
// # Returns
//
// A value of type `T` representing the corner requested by the parameter.
//
// # Examples
//
// Basic corner positions:
//
// ```v
// corners := Corners[int]{top_left: 10, top_right: 20, bottom_left: 30, bottom_right: 40}
// assert corners.corner(Anchor.top_left) == 10
// assert corners.corner(Anchor.bottom_right) == 40
// ```
//
// Center positions (calculated as average of adjacent corners):
//
// ```v
// corners := Corners[int]{top_left: 10, top_right: 20, bottom_left: 30, bottom_right: 40}
// assert corners.corner(Anchor.top_center) == 15
// assert corners.corner(Anchor.bottom_center) == 35
// assert corners.corner(Anchor.left_center) == 20
// assert corners.corner(Anchor.right_center) == 30
// ```
// END GENERATED GEOMETRY DOCS
pub fn (c &Corners[T]) corner(anchor Anchor) T {
	return match anchor {
		.top_left { clone_value(&c.top_left) }
		.top_right { clone_value(&c.top_right) }
		.bottom_left { clone_value(&c.bottom_left) }
		.bottom_right { clone_value(&c.bottom_right) }
		.top_center {
			sum := clone_value(&c.top_left) + clone_value(&c.top_right)
			half(&sum)
		}
		.bottom_center {
			sum := clone_value(&c.bottom_left) + clone_value(&c.bottom_right)
			half(&sum)
		}
		.left_center {
			sum := clone_value(&c.top_left) + clone_value(&c.bottom_left)
			half(&sum)
		}
		.right_center {
			sum := clone_value(&c.top_right) + clone_value(&c.bottom_right)
			half(&sum)
		}
	}
}

// BEGIN GENERATED GEOMETRY DOCS 2456
// Converts the `AbsoluteLength` to `Pixels` based on the provided rem size.
//
// # Arguments
//
// * `rem_size` - The size of one REM unit in pixels, used for conversion if the `AbsoluteLength` is in REMs.
//
// # Returns
//
// Returns a `Corners[Pixels]` instance with each corner's length converted to pixels.
//
// # Examples
//
// ```v
// corners := Corners[AbsoluteLength]{top_left: absolute_pixels(px(15.0)), top_right: absolute_rems(rems(1.0)), bottom_right: absolute_pixels(px(30.0)), bottom_left: absolute_rems(rems(2.0))}
// rem_size := px(16.0)
// corners_in_pixels := corners.to_pixels(rem_size)
//
// assert corners_in_pixels.top_left == px(15.0)
// assert corners_in_pixels.top_right == px(16.0) // 1 rem converted to pixels
// assert corners_in_pixels.bottom_right == px(30.0)
// assert corners_in_pixels.bottom_left == px(32.0) // 2 rems converted to pixels
// ```
// END GENERATED GEOMETRY DOCS
pub fn (c Corners[AbsoluteLength]) to_pixels(rem_size Pixels) Corners[Pixels] {
	return Corners[Pixels]{
		top_left:     c.top_left.to_pixels(rem_size)
		top_right:    c.top_right.to_pixels(rem_size)
		bottom_right: c.bottom_right.to_pixels(rem_size)
		bottom_left:  c.bottom_left.to_pixels(rem_size)
	}
}

// BEGIN GENERATED GEOMETRY DOCS 2495
// Scales the `Corners[Pixels]` by a given factor, returning `Corners[ScaledPixels]`.
//
// This method is typically used for adjusting the corner sizes for different display densities or scaling factors.
//
// # Arguments
//
// * `factor` - The scaling factor to apply to each corner.
//
// # Returns
//
// Returns a new `Corners[ScaledPixels]` where each corner is the result of scaling the original corner by the given factor.
//
// # Examples
//
// ```v
// corners := Corners[Pixels]{top_left: px(10.0), top_right: px(20.0), bottom_right: px(30.0), bottom_left: px(40.0)}
// scaled_corners := corners.scale(2.0)
// assert scaled_corners.top_left == scaled_pixels_from_f32(20.0)
// assert scaled_corners.top_right == scaled_pixels_from_f32(40.0)
// assert scaled_corners.bottom_right == scaled_pixels_from_f32(60.0)
// assert scaled_corners.bottom_left == scaled_pixels_from_f32(80.0)
// ```
// END GENERATED GEOMETRY DOCS
pub fn (c &Corners[Pixels]) scale(factor f32) Corners[ScaledPixels] {
	return Corners[ScaledPixels]{
		top_left:     c.top_left.scale(factor)
		top_right:    c.top_right.scale(factor)
		bottom_right: c.bottom_right.scale(factor)
		bottom_left:  c.bottom_left.scale(factor)
	}
}

// BEGIN GENERATED GEOMETRY DOCS 2533
// Returns the maximum value of any corner.
//
// # Returns
//
// The maximum `Pixels` value among all four corners.
// END GENERATED GEOMETRY DOCS
pub fn (c &Corners[Pixels]) max() Pixels {
	return c.top_left.max(c.top_right).max(c.bottom_right).max(c.bottom_left)
}

// BEGIN GENERATED GEOMETRY DOCS 2548
// Clamps corner radii to be less than or equal to half the shortest side of a quad.
//
// # Arguments
//
// * `size` - The size of the quad which limits the size of the corner radii.
//
// # Returns
//
// Anchor radii values clamped to fit.
// END GENERATED GEOMETRY DOCS
pub fn (c Corners[T]) clamp_radii_for_quad_size(dimensions Size[T]) Corners[T] {
	smallest := if less_equal(&dimensions.width, &dimensions.height) {
		clone_value(&dimensions.width)
	} else {
		clone_value(&dimensions.height)
	}
	limit := divide(smallest, f32(2))
	return Corners[T]{
		top_left:     if less_equal(&c.top_left, &limit) { c.top_left } else { clone_value(&limit) }
		top_right:    if less_equal(&c.top_right, &limit) {
			c.top_right
		} else {
			clone_value(&limit)
		}
		bottom_right: if less_equal(&c.bottom_right, &limit) {
			c.bottom_right
		} else {
			clone_value(&limit)
		}
		bottom_left:  if less_equal(&c.bottom_left, &limit) { c.bottom_left } else { limit }
	}
}

// BEGIN GENERATED GEOMETRY DOCS 2570
// Applies a function to each field of the `Corners`, producing a new `Corners[U]`.
//
// This method allows for converting a `Corners[T]` to a `Corners[U]` by specifying a closure
// that defines how to convert between the two types. The closure is applied to each field
// (`top_left`, `top_right`, `bottom_right`, `bottom_left`), resulting in new corners of the desired type.
//
// # Arguments
//
// * `f` - A closure that takes a reference to a value of type `T` and returns a value of type `U`.
//
// # Returns
//
// Returns a new `Corners[U]` with each field mapped by the provided function.
//
// # Examples
//
// ```v
// corners := Corners[Pixels]{top_left: px(10.0), top_right: px(20.0), bottom_right: px(30.0), bottom_left: px(40.0)}
// corners_in_rems := corners.map[Rems](fn (value &Pixels) Rems { return rems(value.value / f32(16)) })
// assert corners_in_rems == Corners[Rems]{top_left: rems(0.625), top_right: rems(1.25), bottom_right: rems(1.875), bottom_left: rems(2.5)}
// ```
// END GENERATED GEOMETRY DOCS
pub fn (c &Corners[T]) map[U](f fn (&T) U) Corners[U] {
	return Corners[U]{ top_left: f(&c.top_left), top_right: f(&c.top_right), bottom_right: f(&c.bottom_right), bottom_left: f(&c.bottom_left) }
}

pub fn (c Corners[T]) * (other Corners[T]) Corners[T] {
	return c.mul(other)
}

pub fn (mut c Corners[T]) mul_assign[S](rhs S) {
	c.top_left = multiply(clone_value(&c.top_left), clone_value(&rhs))
	c.top_right = multiply(clone_value(&c.top_right), clone_value(&rhs))
	c.bottom_right = multiply(clone_value(&c.bottom_right), clone_value(&rhs))
	c.bottom_left = multiply(clone_value(&c.bottom_left), rhs)
}

pub fn corners_from_f32(value f32) Corners[Pixels] { return corners_from_pixels(px(value)) }

pub fn corners_from_pixels(value Pixels) Corners[Pixels] {
	return Corners[Pixels]{value, value, value, value}
}

pub fn (c &Corners[T]) is_zero() bool {
	return is_zero(&c.top_left) && is_zero(&c.top_right) && is_zero(&c.bottom_right) && is_zero(&c.bottom_left)
}

// BEGIN GENERATED GEOMETRY DOCS 1762
// Represents the edges of a box in a 2D space, such as padding or margin.
//
// Each field represents the size of the edge on one side of the box: `top`, `right`, `bottom`, and `left`.
//
// # Examples
//
// ```v
// edges := Edges[f64]{top: 10.0, right: 20.0, bottom: 30.0, left: 40.0}
//
// assert edges.top == 10.0
// assert edges.right == 20.0
// assert edges.bottom == 30.0
// assert edges.left == 40.0
// ```
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 1786
// The size of the top edge.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 1788
// The size of the right edge.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 1790
// The size of the bottom edge.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 1792
// The size of the left edge.
// END GENERATED GEOMETRY DOCS
pub fn (e Edges[T]) add(other Edges[T]) Edges[T] { return e + other }

pub fn (e Edges[T]) mul(other Edges[T]) Edges[T] { return e * other }

pub fn (c Corners[T]) mul(other Corners[T]) Corners[T] {
	return Corners[T]{
		top_left:     clone_value(&c.top_left) * other.top_left
		top_right:    clone_value(&c.top_right) * other.top_right
		bottom_right: clone_value(&c.bottom_right) * other.bottom_right
		bottom_left:  c.bottom_left * other.bottom_left
	}
}
