// SPDX-License-Identifier: Apache-2.0
// Copyright Zed Industries, Inc.
module geometry

import math

// BEGIN GENERATED GEOMETRY DOCS 704
// Represents a rectangular area in a 2D space with an origin point and a size.
//
// The `Bounds` struct is generic over a type `T` which represents the type of the coordinate system.
// The origin is represented as a `Point[T]` which defines the top left corner of the rectangle,
// and the size is represented as a `Size[T]` which defines the width and height of the rectangle.
//
// # Examples
//
// ```v
// origin := point[int](0, 0)
// size_value := size[int](10, 20)
// bounds_value := bounds_new(origin, size_value)
//
// assert bounds_value.origin == origin
// assert bounds_value.size == size_value
// ```
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 725
// The origin point of this area.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 727
// The size of the rectangle.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 731
// Create a bounds with the given origin and size
// END GENERATED GEOMETRY DOCS
pub fn bounds[T](origin Point[T], dimensions Size[T]) Bounds[T] {
	return Bounds[T]{ origin: origin, size: dimensions }
}

// BEGIN GENERATED GEOMETRY DOCS 776
// Creates a new `Bounds` with the specified origin and size.
//
// # Arguments
//
// * `origin` - A `Point[T]` representing the origin of the bounds.
// * `size` - A `Size[T]` representing the size of the bounds.
//
// # Returns
//
// Returns a `Bounds[T]` that has the given origin and size.
// END GENERATED GEOMETRY DOCS
pub fn bounds_new[T](origin Point[T], dimensions Size[T]) Bounds[T] {
	return bounds(origin, dimensions)
}

pub fn (b &Bounds[T]) clone() Bounds[T] {
	return bounds(b.origin.clone(), b.size.clone())
}

// BEGIN GENERATED GEOMETRY DOCS 795
// Constructs a `Bounds` from two corner points: the top left and bottom right corners.
//
// This function calculates the origin and size of the `Bounds` based on the provided corner points.
// The origin is set to the top left corner, and the size is determined by the difference between
// the x and y coordinates of the bottom right and top left points.
//
// # Arguments
//
// * `top_left` - A `Point[T]` representing the top left corner of the rectangle.
// * `bottom_right` - A `Point[T]` representing the bottom right corner of the rectangle.
//
// # Returns
//
// Returns a `Bounds[T]` that encompasses the area defined by the two corner points.
//
// # Examples
//
// ```v
// top_left := point[int](0, 0)
// bottom_right := point[int](10, 10)
// bounds_value := bounds_from_corners(top_left, bottom_right)
//
// assert bounds_value.origin == top_left
// assert bounds_value.size.width == 10
// assert bounds_value.size.height == 10
// ```
// END GENERATED GEOMETRY DOCS
pub fn bounds_from_corners[T](top_left Point[T], bottom_right Point[T]) Bounds[T] {
	origin := top_left.clone()
	dimensions := size(bottom_right.x - top_left.x, bottom_right.y - top_left.y)
	return bounds(origin, dimensions)
}

// BEGIN GENERATED GEOMETRY DOCS 839
// Constructs a `Bounds` from a corner point and size. The specified corner will be placed at
// the specified origin.
// END GENERATED GEOMETRY DOCS
pub fn bounds_from_anchor_and_size[T](anchor Anchor, origin Point[T], dimensions Size[T]) Bounds[T] {
	position := match anchor {
		.top_left { origin }
		.top_right { point(origin.x - clone_value(&dimensions.width), origin.y) }
		.bottom_left { point(origin.x, origin.y - clone_value(&dimensions.height)) }
		.bottom_right {
			point(origin.x - clone_value(&dimensions.width), origin.y - clone_value(&dimensions.height))
		}
		.top_center { point(origin.x - half(&dimensions.width), origin.y) }
		.bottom_center {
			point(origin.x - half(&dimensions.width), origin.y - clone_value(&dimensions.height))
		}
		.left_center { point(origin.x, origin.y - half(&dimensions.height)) }
		.right_center {
			point(origin.x - clone_value(&dimensions.width), origin.y - half(&dimensions.height))
		}
	}
	return bounds(position, dimensions)
}

// BEGIN GENERATED GEOMETRY DOCS 882
// Creates a new bounds centered at the given point.
// END GENERATED GEOMETRY DOCS
pub fn bounds_centered_at[T](center Point[T], dimensions Size[T]) Bounds[T] {
	origin := point(center.x - half(&dimensions.width), center.y - half(&dimensions.height))
	return bounds(origin, dimensions)
}

// BEGIN GENERATED GEOMETRY DOCS 896
// Returns the top center point of the bounds.
// END GENERATED GEOMETRY DOCS
pub fn (b &Bounds[T]) top_center() Point[T] {
	return point(clone_value(&b.origin.x) + half(&b.size.width), clone_value(&b.origin.y))
}

// BEGIN GENERATED GEOMETRY DOCS 904
// Returns the bottom center point of the bounds.
// END GENERATED GEOMETRY DOCS
pub fn (b &Bounds[T]) bottom_center() Point[T] {
	return point(clone_value(&b.origin.x) + half(&b.size.width), clone_value(&b.origin.y) + clone_value(&b.size.height))
}

// BEGIN GENERATED GEOMETRY DOCS 912
// Returns the left center point of the bounds.
// END GENERATED GEOMETRY DOCS
pub fn (b &Bounds[T]) left_center() Point[T] {
	return point(clone_value(&b.origin.x), clone_value(&b.origin.y) + half(&b.size.height))
}

// BEGIN GENERATED GEOMETRY DOCS 920
// Returns the right center point of the bounds.
// END GENERATED GEOMETRY DOCS
pub fn (b &Bounds[T]) right_center() Point[T] {
	return point(clone_value(&b.origin.x) + clone_value(&b.size.width), clone_value(&b.origin.y) + half(&b.size.height))
}

// BEGIN GENERATED GEOMETRY DOCS 933
// Checks if this `Bounds` intersects with another `Bounds`.
//
// Two `Bounds` instances intersect if they overlap in the 2D space they occupy.
// This method checks if there is any overlapping area between the two bounds.
//
// # Arguments
//
// * `other` - A reference to another `Bounds` to check for intersection with.
//
// # Returns
//
// Returns `true` if there is any intersection between the two bounds, `false` otherwise.
//
// # Examples
//
// ```v
// bounds1 := bounds(point[int](0, 0), size[int](10, 10))
// bounds2 := bounds(point[int](5, 5), size[int](10, 10))
// bounds3 := bounds(point[int](20, 20), size[int](10, 10))
//
// assert bounds1.intersects(&bounds2) == true // Overlapping bounds
// assert bounds1.intersects(&bounds3) == false // Non-overlapping bounds
// ```
// END GENERATED GEOMETRY DOCS
pub fn (b &Bounds[T]) intersects(other &Bounds[T]) bool {
	my_lower_right := b.bottom_right()
	their_lower_right := other.bottom_right()
	return less(&b.origin.x, &their_lower_right.x) && less(&other.origin.x, &my_lower_right.x)
		&& less(&b.origin.y, &their_lower_right.y) && less(&other.origin.y, &my_lower_right.y)
}

// BEGIN GENERATED GEOMETRY DOCS 981
// Returns the center point of the bounds.
//
// Calculates the center by taking the origin's x and y coordinates and adding half the width and height
// of the bounds, respectively. The center is represented as a `Point[T]` where `T` is the type of the
// coordinate system.
//
// # Returns
//
// A `Point[T]` representing the center of the bounds.
//
// # Examples
//
// ```v
// bounds_value := bounds(point[int](0, 0), size[int](10, 20))
// center := bounds_value.center()
// assert center == point[int](5, 10)
// ```
// END GENERATED GEOMETRY DOCS
pub fn (b &Bounds[T]) center() Point[T] {
	return point(clone_value(&b.origin.x) + half(&b.size.width), clone_value(&b.origin.y) + half(&b.size.height))
}

// BEGIN GENERATED GEOMETRY DOCS 1014
// Calculates the half perimeter of a rectangle defined by the bounds.
//
// The half perimeter is calculated as the sum of the width and the height of the rectangle.
// This method is generic over the type `T` which must implement the `Sub` trait to allow
// calculation of the width and height from the bounds' origin and size, as well as the `Add` trait
// to sum the width and height for the half perimeter.
//
// # Examples
//
// ```v
// bounds_value := bounds(point[int](0, 0), size[int](10, 20))
// half_perimeter := bounds_value.half_perimeter()
// assert half_perimeter == 30
// ```
// END GENERATED GEOMETRY DOCS
pub fn (b &Bounds[T]) half_perimeter() T {
	return clone_value(&b.size.width) + clone_value(&b.size.height)
}

// BEGIN GENERATED GEOMETRY DOCS 1041
// Dilates the bounds by a specified amount in all directions.
//
// This method expands the bounds by the given `amount`, increasing the size
// and adjusting the origin so that the bounds grow outwards equally in all directions.
// The resulting bounds will have its width and height increased by twice the `amount`
// (since it grows in both directions), and the origin will be moved by `-amount`
// in both the x and y directions.
//
// # Arguments
//
// * `amount` - The amount by which to dilate the bounds.
//
// # Examples
//
// ```v
// bounds_value := bounds(point[int](10, 10), size[int](10, 10))
// expanded_bounds := bounds_value.dilate(5)
// assert expanded_bounds == bounds(point[int](5, 5), size[int](20, 20))
// ```
// END GENERATED GEOMETRY DOCS
pub fn (b &Bounds[T]) dilate(amount T) Bounds[T] {
	doubled := clone_value(&amount) + clone_value(&amount)
	origin := b.origin.clone() - point(clone_value(&amount), amount)
	dimensions := b.size.clone() + size(clone_value(&doubled), doubled)
	return bounds(origin, dimensions)
}

// BEGIN GENERATED GEOMETRY DOCS 1076
// Extends the bounds different amounts in each direction.
// END GENERATED GEOMETRY DOCS
pub fn (b &Bounds[T]) extend(amount Edges[T]) Bounds[T] {
	origin := b.origin.clone() - point(clone_value(&amount.left), clone_value(&amount.top))
	dimensions := b.size.clone() + size(clone_value(&amount.left) + clone_value(&amount.right),
		clone_value(&amount.top) + amount.bottom)
	return bounds(origin, dimensions)
}

// BEGIN GENERATED GEOMETRY DOCS 1100
// Inset the bounds by a specified amount. Equivalent to `dilate` with the amount negated.
//
// Note that this may panic if T does not support negative values.
// END GENERATED GEOMETRY DOCS
pub fn (b &Bounds[T]) inset(amount T) Bounds[T] {
	return b.dilate(negate(amount))
}

// BEGIN GENERATED GEOMETRY DOCS 1111
// Calculates the intersection of two `Bounds` objects.
//
// This method computes the overlapping region of two `Bounds`. If the bounds do not intersect,
// the resulting `Bounds` will have a size with width and height of zero.
//
// # Arguments
//
// * `other` - A reference to another `Bounds` to intersect with.
//
// # Returns
//
// Returns a `Bounds` representing the intersection area. If there is no intersection,
// the returned `Bounds` will have a size with width and height of zero.
//
// # Examples
//
// ```v
// bounds1 := bounds(point[int](0, 0), size[int](10, 10))
// bounds2 := bounds(point[int](5, 5), size[int](10, 10))
// intersection := bounds1.intersect(&bounds2)
//
// assert intersection == bounds(point[int](5, 5), size[int](5, 5))
// ```
// END GENERATED GEOMETRY DOCS
pub fn (b &Bounds[T]) intersect(other &Bounds[T]) Bounds[T] {
	upper_left := b.origin.max(&other.origin)
	my_bottom := b.bottom_right()
	their_bottom := other.bottom_right()
	minimum := my_bottom.min(&their_bottom)
	bottom_right := minimum.max(&upper_left)
	return bounds_from_corners(upper_left, bottom_right)
}

// BEGIN GENERATED GEOMETRY DOCS 1153
// Computes the union of two `Bounds`.
//
// This method calculates the smallest `Bounds` that contains both the current `Bounds` and the `other` `Bounds`.
// The resulting `Bounds` will have an origin that is the minimum of the origins of the two `Bounds`,
// and a size that encompasses the furthest extents of both `Bounds`.
//
// # Arguments
//
// * `other` - A reference to another `Bounds` to create a union with.
//
// # Returns
//
// Returns a `Bounds` representing the union of the two `Bounds`.
//
// # Examples
//
// ```v
// bounds1 := bounds(point[int](0, 0), size[int](10, 10))
// bounds2 := bounds(point[int](5, 5), size[int](15, 15))
// union_bounds := bounds1.union(&bounds2)
//
// assert union_bounds == bounds(point[int](0, 0), size[int](20, 20))
// ```
// END GENERATED GEOMETRY DOCS
pub fn (b &Bounds[T]) union(other &Bounds[T]) Bounds[T] {
	top_left := b.origin.min(&other.origin)
	my_bottom := b.bottom_right()
	their_bottom := other.bottom_right()
	bottom_right := my_bottom.max(&their_bottom)
	return bounds_from_corners(top_left, bottom_right)
}

// BEGIN GENERATED GEOMETRY DOCS 1192
// Computes the smallest `Bounds` that covers the area of both `Bounds`.
//
// Unlike `Bounds.union`, an empty `Bounds` covers nothing, so joining with it returns
// the other `Bounds` unchanged.
//
// # Examples
//
// ```v
// bounds_value := bounds(point[int](5, 5), size[int](10, 10))
// empty := bounds(point[int](0, 0), size[int](0, 10))
//
// assert bounds_value.join(&empty) == bounds_value
// assert empty.join(&bounds_value) == bounds_value
// ```
// END GENERATED GEOMETRY DOCS
pub fn (b &Bounds[T]) join(other &Bounds[T]) Bounds[T] {
	if b.is_empty() { return other.clone() }
	if other.is_empty() { return b.clone() }
	return b.union(other)
}

// BEGIN GENERATED GEOMETRY DOCS 1228
// Computes the space available within outer bounds.
// END GENERATED GEOMETRY DOCS
pub fn (b &Bounds[T]) space_within(outer &Bounds[T]) Edges[T] {
	return Edges[T]{
		top:    b.top() - outer.top()
		right:  outer.right() - b.right()
		bottom: outer.bottom() - b.bottom()
		left:   b.left() - outer.left()
	}
}

pub fn (b Bounds[T]) mul[S](rhs S) Bounds[S] {
	// Rust permits this overload only when both coordinate and size outputs are S.
	origin := point(multiply_as_rhs(b.origin.x, clone_value(&rhs)),
		multiply_as_rhs(b.origin.y, clone_value(&rhs)))
	dimensions := b.size.mul(rhs)
	return bounds(origin, dimensions)
}

pub fn (mut b Bounds[T]) mul_assign[S](rhs S) {
	b.origin.mul_assign(clone_value(&rhs))
	b.size.mul_assign(rhs)
}

pub fn (b Bounds[T]) div[S](rhs S) Bounds[T] {
	return bounds(b.origin.div(clone_value(&rhs)), b.size.div(rhs))
}

pub fn (b Bounds[T]) add(offset Point[T]) Bounds[T] {
	return bounds(b.origin + offset, b.size)
}

pub fn (b Bounds[T]) sub(offset Point[T]) Bounds[T] {
	return bounds(b.origin - offset, b.size)
}

// BEGIN GENERATED GEOMETRY DOCS 1323
// Returns the top edge of the bounds.
//
// # Returns
//
// A value of type `T` representing the y-coordinate of the top edge of the bounds.
// END GENERATED GEOMETRY DOCS
pub fn (b &Bounds[T]) top() T { return clone_value(&b.origin.y) }

// BEGIN GENERATED GEOMETRY DOCS 1332
// Returns the bottom edge of the bounds.
//
// # Returns
//
// A value of type `T` representing the y-coordinate of the bottom edge of the bounds.
// END GENERATED GEOMETRY DOCS
pub fn (b &Bounds[T]) bottom() T { return clone_value(&b.origin.y) + clone_value(&b.size.height) }

// BEGIN GENERATED GEOMETRY DOCS 1341
// Returns the left edge of the bounds.
//
// # Returns
//
// A value of type `T` representing the x-coordinate of the left edge of the bounds.
// END GENERATED GEOMETRY DOCS
pub fn (b &Bounds[T]) left() T { return clone_value(&b.origin.x) }

// BEGIN GENERATED GEOMETRY DOCS 1350
// Returns the right edge of the bounds.
//
// # Returns
//
// A value of type `T` representing the x-coordinate of the right edge of the bounds.
// END GENERATED GEOMETRY DOCS
pub fn (b &Bounds[T]) right() T { return clone_value(&b.origin.x) + clone_value(&b.size.width) }

// BEGIN GENERATED GEOMETRY DOCS 1359
// Returns the top right corner point of the bounds.
//
// # Returns
//
// A `Point[T]` representing the top right corner of the bounds.
//
// # Examples
//
// ```v
// bounds_value := bounds(point[int](0, 0), size[int](10, 20))
// top_right := bounds_value.top_right()
// assert top_right == point[int](10, 0)
// ```
// END GENERATED GEOMETRY DOCS
pub fn (b &Bounds[T]) top_right() Point[T] { return point(b.right(), b.top()) }

// BEGIN GENERATED GEOMETRY DOCS 1383
// Returns the bottom right corner point of the bounds.
//
// # Returns
//
// A `Point[T]` representing the bottom right corner of the bounds.
//
// # Examples
//
// ```v
// bounds_value := bounds(point[int](0, 0), size[int](10, 20))
// bottom_right := bounds_value.bottom_right()
// assert bottom_right == point[int](10, 20)
// ```
// END GENERATED GEOMETRY DOCS
pub fn (b &Bounds[T]) bottom_right() Point[T] { return point(b.right(), b.bottom()) }

// BEGIN GENERATED GEOMETRY DOCS 1407
// Returns the bottom left corner point of the bounds.
//
// # Returns
//
// A `Point[T]` representing the bottom left corner of the bounds.
//
// # Examples
//
// ```v
// bounds_value := bounds(point[int](0, 0), size[int](10, 20))
// bottom_left := bounds_value.bottom_left()
// assert bottom_left == point[int](0, 20)
// ```
// END GENERATED GEOMETRY DOCS
pub fn (b &Bounds[T]) bottom_left() Point[T] { return point(b.left(), b.bottom()) }

// BEGIN GENERATED GEOMETRY DOCS 1436
// Returns the requested corner point of the bounds.
//
// # Returns
//
// A `Point[T]` representing the corner of the bounds requested by the parameter.
//
// # Examples
//
// ```v
// bounds_value := bounds(point[int](0, 0), size[int](10, 20))
// bottom_left := bounds_value.corner(Anchor.bottom_left)
// assert bottom_left == point[int](0, 20)
// ```
// END GENERATED GEOMETRY DOCS
pub fn (b &Bounds[T]) corner(anchor Anchor) Point[T] {
	return match anchor {
		.top_left { b.origin.clone() }
		.top_right { b.top_right() }
		.bottom_left { b.bottom_left() }
		.bottom_right { b.bottom_right() }
		.top_center { b.top_center() }
		.bottom_center { b.bottom_center() }
		.left_center { b.left_center() }
		.right_center { b.right_center() }
	}
}

// BEGIN GENERATED GEOMETRY DOCS 1471
// Checks if the given point is within the bounds.
//
// This method determines whether a point lies inside the rectangle defined by the bounds,
// including the edges. The point is considered inside if its x-coordinate is greater than
// or equal to the left edge and less than or equal to the right edge, and its y-coordinate
// is greater than or equal to the top edge and less than or equal to the bottom edge of the bounds.
//
// # Arguments
//
// * `point` - A reference to a `Point[T]` that represents the point to check.
//
// # Returns
//
// Returns `true` if the point is within the bounds, `false` otherwise.
//
// # Examples
//
// ```v
// bounds_value := bounds(point[int](0, 0), size[int](10, 10))
// inside_point := point[int](5, 5)
// outside_point := point[int](15, 15)
//
// assert bounds_value.contains(&inside_point)
// assert !bounds_value.contains(&outside_point)
// ```
// Translation note: the source implementation excludes the right and bottom edges; the V predicate preserves this half-open behavior.
// END GENERATED GEOMETRY DOCS
pub fn (b &Bounds[T]) contains(p &Point[T]) bool {
	// The actual Rust predicate is half-open: right and bottom are excluded.
	// This intentionally follows the code over the upstream inclusive-edge prose.
	right := b.right()
	bottom := b.bottom()
	return less_equal(&b.origin.x, &p.x) && less(&p.x, &right)
		&& less_equal(&b.origin.y, &p.y) && less(&p.y, &bottom)
}

// BEGIN GENERATED GEOMETRY DOCS 1507
// Checks if this bounds is completely contained within another bounds.
//
// This method determines whether the current bounds is entirely enclosed by the given bounds.
// A bounds is considered to be contained within another if its origin (top-left corner) and
// its bottom-right corner are both contained within the other bounds.
//
// # Arguments
//
// * `other` - A reference to another `Bounds` that might contain this bounds.
//
// # Returns
//
// Returns `true` if this bounds is completely inside the other bounds, `false` otherwise.
//
// # Examples
//
// ```v
// outer_bounds := bounds(point[int](0, 0), size[int](20, 20))
// inner_bounds := bounds(point[int](5, 5), size[int](10, 10))
// overlapping_bounds := bounds(point[int](15, 15), size[int](10, 10))
//
// assert inner_bounds.is_contained_within(&outer_bounds)
// assert !overlapping_bounds.is_contained_within(&outer_bounds)
// ```
// END GENERATED GEOMETRY DOCS
pub fn (b &Bounds[T]) is_contained_within(other &Bounds[T]) bool {
	lower_right := b.bottom_right()
	return other.contains(&b.origin) && other.contains(&lower_right)
}

// BEGIN GENERATED GEOMETRY DOCS 1545
// Applies a function to the origin and size of the bounds, producing a new `Bounds[U]`.
//
// This method allows for converting a `Bounds[T]` to a `Bounds[U]` by specifying a closure
// that defines how to convert between the two types. The closure is applied to the `origin` and
// `size` fields, resulting in new bounds of the desired type.
//
// # Arguments
//
// * `f` - A closure that takes a value of type `T` and returns a value of type `U`.
//
// # Returns
//
// Returns a new `Bounds[U]` with the origin and size mapped by the provided function.
//
// # Examples
//
// ```v
// bounds_value := bounds(point[f64](10.0, 10.0), size[f64](10.0, 20.0))
// new_bounds := bounds_value.map[f64](fn (value f64) f64 { return value * 1.5 })
//
// assert new_bounds == bounds(point[f64](15.0, 15.0), size[f64](15.0, 30.0))
// ```
// END GENERATED GEOMETRY DOCS
pub fn (b &Bounds[T]) map[U](f fn (T) U) Bounds[U] {
	return bounds(b.origin.map(f), b.size.map(f))
}

// BEGIN GENERATED GEOMETRY DOCS 1584
// Applies a function to the origin  of the bounds, producing a new `Bounds` with the new origin
//
// # Examples
//
// ```v
// bounds_value := bounds(point[f64](10.0, 10.0), size[f64](10.0, 20.0))
// new_bounds := bounds_value.map_origin(fn (value f64) f64 { return value * 1.5 })
//
// assert new_bounds == bounds(point[f64](15.0, 15.0), size[f64](10.0, 20.0))
// ```
// END GENERATED GEOMETRY DOCS
pub fn (b Bounds[T]) map_origin(f fn (T) T) Bounds[T] {
	return bounds(b.origin.map(f), b.size)
}

// BEGIN GENERATED GEOMETRY DOCS 1608
// Applies a function to the origin  of the bounds, producing a new `Bounds` with the new origin
//
// # Examples
//
// ```v
// bounds_value := bounds(point[f64](10.0, 10.0), size[f64](10.0, 20.0))
// new_bounds := bounds_value.map_size(fn (value f64) f64 { return value * 1.5 })
//
// assert new_bounds == bounds(point[f64](10.0, 10.0), size[f64](15.0, 30.0))
// ```
// Translation note: map_size transforms the size, as the implementation does.
// END GENERATED GEOMETRY DOCS
pub fn (b Bounds[T]) map_size(f fn (T) T) Bounds[T] {
	return bounds(b.origin, b.size.map(f))
}

// BEGIN GENERATED GEOMETRY DOCS 1637
// Convert a point to the coordinate space defined by this Bounds
// END GENERATED GEOMETRY DOCS
pub fn (b &Bounds[T]) localize(p &Point[T]) ?Point[T] {
	if b.contains(p) { return p.relative_to(&b.origin) }
	return none
}

// BEGIN GENERATED GEOMETRY DOCS 1644
// Checks if the bounds represent an empty area.
//
// # Returns
//
// Returns `true` if either the width or the height of the bounds is less than or equal to zero, indicating an empty area.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 1650
// Checks if the bounds represent an empty area.
//
// # Returns
//
// Returns `true` if either the width or the height of the bounds is less than or equal to zero, indicating an empty area.
// END GENERATED GEOMETRY DOCS
pub fn (b &Bounds[T]) is_empty() bool {
	zero := T{}
	return less_equal(&b.size.width, &zero) || less_equal(&b.size.height, &zero)
}

pub fn (b &Bounds[T]) str() string {
	return '${b.origin} - ${b.bottom_right()} (size ${b.size})'
}

// BEGIN GENERATED GEOMETRY DOCS 1694
// Scales the bounds by a given factor, typically used to adjust for display scaling.
//
// This method multiplies the origin and size of the bounds by the provided scaling factor,
// resulting in a new `Bounds[ScaledPixels]` that is proportionally larger or smaller
// depending on the scaling factor. This can be used to ensure that the bounds are properly
// scaled for different display densities.
//
// # Arguments
//
// * `factor` - The scaling factor to apply to the origin and size, typically the display's scaling factor.
//
// # Returns
//
// Returns a new `Bounds[ScaledPixels]` that represents the scaled bounds.
//
// # Examples
//
// ```v
// bounds_value := bounds(point[Pixels](px(10.0), px(20.0)), size[Pixels](px(30.0), px(40.0)))
// display_scale_factor := f32(2.0)
// scaled_bounds := bounds_value.scale(display_scale_factor)
// assert scaled_bounds == bounds(point[ScaledPixels](scaled_pixels_from_f32(20.0), scaled_pixels_from_f32(40.0)), size[ScaledPixels](scaled_pixels_from_f32(60.0), scaled_pixels_from_f32(80.0)))
// ```
// END GENERATED GEOMETRY DOCS
pub fn (b &Bounds[Pixels]) scale(factor f32) Bounds[ScaledPixels] {
	return bounds(b.origin.scale(factor), b.size.scale(factor))
}

// BEGIN GENERATED GEOMETRY DOCS 1737
// Convert the bounds from logical pixels to physical pixels
// END GENERATED GEOMETRY DOCS
pub fn (b Bounds[Pixels]) to_device_pixels(factor f32) Bounds[DevicePixels] {
	return bounds(point(DevicePixels{saturating_i32(f32(math.round(f64(b.origin.x.value * factor))))},
		DevicePixels{saturating_i32(f32(math.round(f64(b.origin.y.value * factor))))}), b.size.to_device_pixels(factor))
}

// BEGIN GENERATED GEOMETRY DOCS 1750
// Convert the bounds from physical pixels to logical pixels
// END GENERATED GEOMETRY DOCS
pub fn (b Bounds[DevicePixels]) to_pixels(factor f32) Bounds[Pixels] {
	return bounds(point(px(f32(b.origin.x.value) / factor), px(f32(b.origin.y.value) / factor)), b.size.to_pixels(factor))
}

pub fn (b &Bounds[T]) is_zero() bool { return b.size.is_zero() }
