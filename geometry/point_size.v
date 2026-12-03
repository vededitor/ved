// SPDX-License-Identifier: Apache-2.0
// Copyright Zed Industries, Inc.
module geometry

import math

// BEGIN GENERATED GEOMETRY DOCS 1
// The GPUI geometry module is a collection of types and traits that
// can be used to describe common units, concepts, and the relationships
// between them.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 24
// Axis in a 2D cartesian space.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 27
// The y axis, or up and down
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 29
// The x axis, or left and right
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 34
// Swap this axis to the opposite axis.
// END GENERATED GEOMETRY DOCS
pub fn (axis Axis) invert() Axis {
	return if axis == .vertical { Axis.horizontal } else { Axis.vertical }
}

// BEGIN GENERATED GEOMETRY DOCS 55
// Describes a location in a 2D cartesian space.
//
// It holds two public fields, `x` and `y`, which represent the coordinates in the space.
// The type `T` for the coordinates can be any V type with default initialization, an independent `clone()` operation, and a string/debug representation.
//
// # Examples
//
// ```v
// point_value := point[int](10, 20)
// println(point_value.debug()) // Outputs: Point { x: 10, y: 20 }
// ```
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 87
// The x coordinate of the point.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 89
// The y coordinate of the point.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 93
// Constructs a new `Point[T]` with the given x and y coordinates.
//
// # Arguments
//
// * `x` - The x coordinate of the point.
// * `y` - The y coordinate of the point.
//
// # Returns
//
// Returns a `Point[T]` with the specified coordinates.
//
// # Examples
//
// ```v
// p := point(10, 20)
// assert p.x == 10
// assert p.y == 20
// ```
// END GENERATED GEOMETRY DOCS
pub fn point[T](x T, y T) Point[T] {
	return Point[T]{ x: x, y: y }
}

// BEGIN GENERATED GEOMETRY DOCS 117
// Creates a new `Point` with the specified `x` and `y` coordinates.
//
// # Arguments
//
// * `x` - The horizontal coordinate of the point.
// * `y` - The vertical coordinate of the point.
//
// # Examples
//
// ```v
// p := point_new(10, 20)
// assert p.x == 10
// assert p.y == 20
// ```
// END GENERATED GEOMETRY DOCS
pub fn point_new[T](x T, y T) Point[T] {
	return point(x, y)
}

pub fn (p &Point[T]) clone() Point[T] {
	return point(clone_value(&p.x), clone_value(&p.y))
}

// BEGIN GENERATED GEOMETRY DOCS 136
// Transforms the point to a `Point[U]` by applying the given function to both coordinates.
//
// This method allows for converting a `Point[T]` to a `Point[U]` by specifying a closure
// that defines how to convert between the two types. The closure is applied to both the `x`
// and `y` coordinates, resulting in a new point of the desired type.
//
// # Arguments
//
// * `f` - A closure that takes a value of type `T` and returns a value of type `U`.
//
// # Examples
//
// ```v
// p := point[int](3, 4)
// p_float := p.map[f32](fn (coord int) f32 { return f32(coord) })
// assert p_float == point[f32](3.0, 4.0)
// ```
// END GENERATED GEOMETRY DOCS
pub fn (p &Point[T]) map[U](f fn (T) U) Point[U] {
	return point(f(clone_value(&p.x)), f(clone_value(&p.y)))
}

pub fn (p &Point[T]) along(axis Axis) T {
	return if axis == .horizontal { clone_value(&p.x) } else { clone_value(&p.y) }
}

pub fn (p &Point[T]) apply_along(axis Axis, f fn (T) T) Point[T] {
	return if axis == .horizontal {
		point(f(clone_value(&p.x)), clone_value(&p.y))
	} else {
		point(clone_value(&p.x), f(clone_value(&p.y)))
	}
}

// BEGIN GENERATED GEOMETRY DOCS 188
// Scales the point by a given factor, which is typically derived from the resolution
// of a target display to ensure proper sizing of UI elements.
//
// # Arguments
//
// * `factor` - The scaling factor to apply to both the x and y coordinates.
//
// # Examples
//
// ```v
// p := point[Pixels](px(10.0), px(20.0))
// scaled_p := p.scale(1.5)
// assert scaled_p == point[ScaledPixels](scaled_pixels_from_f32(15.0), scaled_pixels_from_f32(30.0))
// ```
// END GENERATED GEOMETRY DOCS
pub fn (p &Point[Pixels]) scale(factor f32) Point[ScaledPixels] {
	return point(p.x.scale(factor), p.y.scale(factor))
}

// BEGIN GENERATED GEOMETRY DOCS 210
// Calculates the Euclidean distance from the origin (0, 0) to this point.
//
// # Examples
//
// ```v
// p := point[Pixels](px(3.0), px(4.0))
// assert p.magnitude() == 5.0
// ```
// END GENERATED GEOMETRY DOCS
pub fn (p &Point[Pixels]) magnitude() f64 {
	// Keep the square and addition in f32 before the f64 square root.
	return math.sqrt(f64(p.x.value * p.x.value + p.y.value * p.y.value))
}

// BEGIN GENERATED GEOMETRY DOCS 228
// Get the position of this point, relative to the given origin
// END GENERATED GEOMETRY DOCS
pub fn (p &Point[T]) relative_to(origin &Point[T]) Point[T] {
	return point(clone_value(&p.x) - clone_value(&origin.x),
		clone_value(&p.y) - clone_value(&origin.y))
}

// V requires both operands of an overloaded operator to have the same type;
// scalar Rust Mul/Div implementations retain their signatures as named methods.
pub fn (p Point[T]) mul[S](rhs S) Point[T] {
	return point(multiply(p.x, clone_value(&rhs)), multiply(p.y, rhs))
}

pub fn (mut p Point[T]) mul_assign[S](rhs S) {
	p.x = multiply(clone_value(&p.x), clone_value(&rhs))
	p.y = multiply(clone_value(&p.y), rhs)
}

pub fn (p Point[T]) div[S](rhs S) Point[T] {
	return point(divide(p.x, clone_value(&rhs)), divide(p.y, rhs))
}

// BEGIN GENERATED GEOMETRY DOCS 282
// Returns a new point with the maximum values of each dimension from the receiver and `other`.
//
// # Arguments
//
// * `other` - A reference to another `Point` to compare with the receiver.
//
// # Examples
//
// ```v
// p1 := point[int](3, 7)
// p2 := point[int](5, 2)
// max_point := p1.max(&p2)
// assert max_point == point[int](5, 7)
// ```
// END GENERATED GEOMETRY DOCS
pub fn (p &Point[T]) max(other &Point[T]) Point[T] {
	return point(if less(&other.x, &p.x) { clone_value(&p.x) } else { clone_value(&other.x) },
		if less(&other.y, &p.y) { clone_value(&p.y) } else { clone_value(&other.y) })
}

// BEGIN GENERATED GEOMETRY DOCS 312
// Returns a new point with the minimum values of each dimension from the receiver and `other`.
//
// # Arguments
//
// * `other` - A reference to another `Point` to compare with the receiver.
//
// # Examples
//
// ```v
// p1 := point[int](3, 7)
// p2 := point[int](5, 2)
// min_point := p1.min(&p2)
// assert min_point == point[int](3, 2)
// ```
// END GENERATED GEOMETRY DOCS
pub fn (p &Point[T]) min(other &Point[T]) Point[T] {
	return point(if less_equal(&p.x, &other.x) { clone_value(&p.x) } else { clone_value(&other.x) },
		if less_equal(&p.y, &other.y) { clone_value(&p.y) } else { clone_value(&other.y) })
}

// BEGIN GENERATED GEOMETRY DOCS 342
// Clamps the point to a specified range.
//
// Given a minimum point and a maximum point, this method constrains the current point
// such that its coordinates do not exceed the range defined by the minimum and maximum points.
// If the current point's coordinates are less than the minimum, they are set to the minimum.
// If they are greater than the maximum, they are set to the maximum.
//
// # Arguments
//
// * `min` - A reference to a `Point` representing the minimum allowable coordinates.
// * `max` - A reference to a `Point` representing the maximum allowable coordinates.
//
// # Examples
//
// ```v
// p := point[int](10, 20)
// min := point[int](0, 5)
// max := point[int](15, 25)
// clamped_p := p.clamp(&min, &max)
// assert clamped_p == point[int](10, 20)
//
// p_out_of_bounds := point[int](-5, 30)
// clamped_p_out_of_bounds := p_out_of_bounds.clamp(&min, &max)
// assert clamped_p_out_of_bounds == point[int](0, 25)
// ```
// END GENERATED GEOMETRY DOCS
pub fn (p &Point[T]) clamp(minimum &Point[T], maximum &Point[T]) Point[T] {
	lower := p.max(minimum)
	return lower.min(maximum)
}

pub fn (p &Point[T]) str() string {
	return '(${p.x}, ${p.y})'
}

pub fn (p Point[T]) + (other Point[T]) Point[T] {
	return Point[T]{ x: p.x + other.x, y: p.y + other.y }
}

pub fn (p Point[T]) - (other Point[T]) Point[T] {
	return Point[T]{ x: p.x - other.x, y: p.y - other.y }
}

pub fn (p Point[T]) neg() Point[T] {
	return point(negate(p.x), negate(p.y))
}

pub fn (p &Point[T]) is_zero() bool {
	return is_zero(&p.x) && is_zero(&p.y)
}

// BEGIN GENERATED GEOMETRY DOCS 411
// Constructs a new `Size[T]` with the provided width and height.
//
// # Arguments
//
// * `width` - The width component of the `Size`.
// * `height` - The height component of the `Size`.
//
// # Examples
//
// ```v
// my_size := size(10, 20)
// assert my_size.width == 10
// assert my_size.height == 20
// ```
// END GENERATED GEOMETRY DOCS
pub fn size[T](width T, height T) Size[T] {
	return Size[T]{ width: width, height: height }
}

// BEGIN GENERATED GEOMETRY DOCS 388
// A structure representing a two-dimensional size with width and height in a given unit.
//
// This struct is generic over the type `T`, which can be any V type with an independent `clone()` operation, default initialization, and a string/debug representation.
// It is commonly used to specify dimensions for elements in a UI, such as a window or element.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 398
// The width component of the size.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 400
// The height component of the size.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 405
// Create a new Size, a synonym for [`size`]
// END GENERATED GEOMETRY DOCS
pub fn size_new[T](width T, height T) Size[T] {
	return size(width, height)
}

pub fn (s &Size[T]) clone() Size[T] {
	return size(clone_value(&s.width), clone_value(&s.height))
}

// BEGIN GENERATED GEOMETRY DOCS 437
// Applies a function to the width and height of the size, producing a new `Size[U]`.
//
// This method allows for converting a `Size[T]` to a `Size[U]` by specifying a closure
// that defines how to convert between the two types. The closure is applied to both the `width`
// and `height`, resulting in a new size of the desired type.
//
// # Arguments
//
// * `f` - A closure that takes a value of type `T` and returns a value of type `U`.
//
// # Examples
//
// ```v
// my_size := size[int](10, 20)
// my_new_size := my_size.map[f32](fn (dimension int) f32 { return f32(dimension) * f32(1.5) })
// assert my_new_size == size[f32](15.0, 30.0)
// ```
// END GENERATED GEOMETRY DOCS
pub fn (s &Size[T]) map[U](f fn (T) U) Size[U] {
	return size(f(clone_value(&s.width)), f(clone_value(&s.height)))
}

// BEGIN GENERATED GEOMETRY DOCS 470
// Compute the center point of the size.g
// END GENERATED GEOMETRY DOCS
pub fn (s &Size[T]) center() Point[T] {
	return point(half(&s.width), half(&s.height))
}

// BEGIN GENERATED GEOMETRY DOCS 480
// Scales the size by a given factor.
//
// This method multiplies both the width and height by the provided scaling factor,
// resulting in a new `Size[ScaledPixels]` that is proportionally larger or smaller
// depending on the factor.
//
// # Arguments
//
// * `factor` - The scaling factor to apply to the width and height.
//
// # Examples
//
// ```v
// size_value := size[Pixels](px(100.0), px(50.0))
// scaled_size := size_value.scale(2.0)
// assert scaled_size == size[ScaledPixels](scaled_pixels_from_f32(200.0), scaled_pixels_from_f32(100.0))
// ```
// END GENERATED GEOMETRY DOCS
pub fn (s &Size[Pixels]) scale(factor f32) Size[ScaledPixels] {
	return size(s.width.scale(factor), s.height.scale(factor))
}

pub fn (s &Size[T]) along(axis Axis) T {
	return if axis == .horizontal { clone_value(&s.width) } else { clone_value(&s.height) }
}

// BEGIN GENERATED GEOMETRY DOCS 519
// Returns the value of this size along the given axis.
// END GENERATED GEOMETRY DOCS
pub fn (s &Size[T]) apply_along(axis Axis, f fn (T) T) Size[T] {
	return if axis == .horizontal {
		size(f(clone_value(&s.width)), clone_value(&s.height))
	} else {
		size(clone_value(&s.width), f(clone_value(&s.height)))
	}
}

// BEGIN GENERATED GEOMETRY DOCS 538
// Returns a new `Size` with the maximum width and height from the receiver and `other`.
//
// # Arguments
//
// * `other` - A reference to another `Size` to compare with the receiver.
//
// # Examples
//
// ```v
// size1 := size[int](30, 40)
// size2 := size[int](50, 20)
// max_size := size1.max(&size2)
// assert max_size == size[int](50, 40)
// ```
// END GENERATED GEOMETRY DOCS
pub fn (s &Size[T]) max(other &Size[T]) Size[T] {
	return size(if less_equal(&other.width, &s.width) {
		clone_value(&s.width)
	} else {
		clone_value(&other.width)
	},
		if less_equal(&other.height, &s.height) {
			clone_value(&s.height)
		} else {
			clone_value(&other.height)
		})
}

// BEGIN GENERATED GEOMETRY DOCS 568
// Returns a new `Size` with the minimum width and height from the receiver and `other`.
//
// # Arguments
//
// * `other` - A reference to another `Size` to compare with the receiver.
//
// # Examples
//
// ```v
// size1 := size[int](30, 40)
// size2 := size[int](50, 20)
// min_size := size1.min(&size2)
// assert min_size == size[int](30, 20)
// ```
// END GENERATED GEOMETRY DOCS
pub fn (s &Size[T]) min(other &Size[T]) Size[T] {
	return size(if less_equal(&other.width, &s.width) {
		clone_value(&other.width)
	} else {
		clone_value(&s.width)
	},
		if less_equal(&other.height, &s.height) {
			clone_value(&other.height)
		} else {
			clone_value(&s.height)
		})
}

pub fn (s Size[T]) mul[S](rhs S) Size[S] {
	return size(multiply_as_rhs(s.width, clone_value(&rhs)), multiply_as_rhs(s.height, rhs))
}

pub fn (mut s Size[T]) mul_assign[S](rhs S) {
	s.width = multiply(clone_value(&s.width), clone_value(&rhs))
	s.height = multiply(clone_value(&s.height), rhs)
}

pub fn (s Size[T]) div[S](rhs S) Size[T] {
	return size(divide(s.width, clone_value(&rhs)), divide(s.height, rhs))
}

pub fn (s &Size[T]) debug() string {
	return 'Size { ${s.width} × ${s.height} }'
}

pub fn (s &Size[T]) str() string {
	return '${s.width} × ${s.height}'
}

pub fn size_from_point[T](p Point[T]) Size[T] {
	return size(p.x, p.y)
}

pub fn point_from_size[T](s Size[T]) Point[T] {
	return point(s.width, s.height)
}

pub fn size_to_definite(s Size[Pixels]) Size[DefiniteLength] {
	return size(definite_pixels(s.width), definite_pixels(s.height))
}

pub fn size_to_absolute(s Size[Pixels]) Size[AbsoluteLength] {
	return size(absolute_pixels(s.width), absolute_pixels(s.height))
}

// BEGIN GENERATED GEOMETRY DOCS 670
// Returns a `Size` with both width and height set to fill the available space.
//
// This function creates a `Size` instance where both the width and height are set to `length_definite(relative(1.0))`,
// which represents 100% of the available space in both dimensions.
//
// # Returns
//
// A `Size[Length]` that will fill the available space when used in a layout.
// END GENERATED GEOMETRY DOCS
pub fn size_full() Size[Length] {
	return size(length_definite(relative(1)), length_definite(relative(1)))
}

// BEGIN GENERATED GEOMETRY DOCS 687
// Returns a `Size` with both width and height set to `auto`, which allows the layout engine to determine the size.
//
// This function creates a `Size` instance where both the width and height are set to `auto()`,
// indicating that their size should be computed based on the layout context, such as the content size or
// available space.
//
// # Returns
//
// A `Size[Length]` with width and height set to `auto()`.
// END GENERATED GEOMETRY DOCS
pub fn size_auto() Size[Length] {
	return size(auto(), auto())
}

pub fn (s Size[T]) + (other Size[T]) Size[T] {
	return Size[T]{ width: s.width + other.width, height: s.height + other.height }
}

pub fn (s Size[T]) - (other Size[T]) Size[T] {
	return Size[T]{ width: s.width - other.width, height: s.height - other.height }
}

pub fn (s Size[T]) neg() Size[T] {
	return size(negate(s.width), negate(s.height))
}

pub fn (s &Size[T]) is_zero() bool {
	// A rectangle has zero area when either dimension is zero.
	return is_zero(&s.width) || is_zero(&s.height)
}

// BEGIN GENERATED GEOMETRY DOCS 1674
// Converts the size from physical to logical pixels.
// END GENERATED GEOMETRY DOCS
pub fn (s Size[DevicePixels]) to_pixels(factor f32) Size[Pixels] {
	return size(px(f32(s.width.value) / factor), px(f32(s.height.value) / factor))
}

// BEGIN GENERATED GEOMETRY DOCS 1684
// Converts the size from logical to physical pixels.
// END GENERATED GEOMETRY DOCS
pub fn (s Size[Pixels]) to_device_pixels(factor f32) Size[DevicePixels] {
	return size(DevicePixels{saturating_i32(f32(math.round(f64(s.width.value * factor))))},
		DevicePixels{saturating_i32(f32(math.round(f64(s.height.value * factor))))})
}

// derive_more AddAssign/SubAssign call the coordinate's assignment operation.
// Named mutating methods retain that distinction for custom owning coordinates.
pub fn (mut p Point[T]) add_assign(other Point[T]) {
	add_assign_coordinate(mut p.x, other.x)
	add_assign_coordinate(mut p.y, other.y)
}

pub fn (mut p Point[T]) sub_assign(other Point[T]) {
	sub_assign_coordinate(mut p.x, other.x)
	sub_assign_coordinate(mut p.y, other.y)
}

fn add_assign_coordinate[T](mut value T, rhs T) {
	$if T is $int || T is $float {
		value += rhs
	} $else {
		value.add_assign(rhs)
	}
}

fn sub_assign_coordinate[T](mut value T, rhs T) {
	$if T is $int || T is $float {
		value -= rhs
	} $else {
		value.sub_assign(rhs)
	}
}
