// SPDX-License-Identifier: Apache-2.0
// Copyright Zed Industries, Inc. V translation of crates/gpui/src/geometry.rs.
module geometry

// Axis in a 2D cartesian space. Vertical is y; horizontal is x.
pub enum Axis {
	vertical
	horizontal
}

// All aggregates remain generic. The ownership checker infers ownership from T;
// numeric coordinates copy, while an owning coordinate moves unless cloned.
pub struct Point[T] {
pub mut:
	x T @[required]
	y T @[required]
}

pub struct Size[T] {
pub mut:
	width  T @[required]
	height T @[required]
}

pub struct Bounds[T] {
pub mut:
	origin Point[T] @[required]
	size   Size[T]  @[required]
}

pub struct Edges[T] {
pub mut:
	top    T
	right  T
	bottom T
	left   T
}

pub struct Corners[T] {
pub mut:
	top_left     T
	top_right    T
	bottom_right T
	bottom_left  T
}

pub enum Anchor {
	top_left
	top_right
	bottom_left
	bottom_right
	top_center
	bottom_center
	left_center
	right_center
}

// The wrappers keep distinct logical, physical, scaled and typographic units.
pub struct Pixels {
pub mut:
	value f32
}

pub struct DevicePixels {
pub mut:
	value i32
}

pub struct ScaledPixels {
pub mut:
	value f32
}

pub struct Rems {
pub mut:
	value f32
}

pub struct Radians {
pub mut:
	value f32
}

pub struct Percentage {
pub mut:
	value f32
}

pub const pixels_zero = Pixels{0}
pub const pixels_max = Pixels{3.4028234663852886e+38}
pub const pixels_min = Pixels{-3.4028234663852886e+38}
pub const rems_zero = Rems{0}

// Tagged scalar values retain Rust's Copy behavior without heap boxes for sums.
pub enum AbsoluteUnit {
	pixels
	rems
}

pub struct AbsoluteLength {
pub:
	unit  AbsoluteUnit
	value f32
}

pub enum DefiniteUnit {
	absolute
	fraction
}

pub struct DefiniteLength {
pub:
	unit     DefiniteUnit
	absolute AbsoluteLength
	fraction f32
}

pub struct Length {
pub:
	is_auto  bool
	definite DefiniteLength
}

pub enum GridPlacementKind {
	auto
	line
	span
}

pub struct GridPlacement {
pub:
	kind GridPlacementKind
	line i16
	span u16
}

pub struct GridRange {
pub:
	start GridPlacement @[required]
	end   GridPlacement @[required]
}

pub struct GridLocation {
pub:
	row    GridRange @[required]
	column GridRange @[required]
}

// Refineable derives become explicit typed optional-field refinements.
pub struct PointRefinement[T] {
pub mut:
	x ?T
	y ?T
}

pub struct SizeRefinement[T] {
pub mut:
	width  ?T
	height ?T
}

pub struct BoundsRefinement[T] {
pub mut:
	origin ?Point[T]
	size   ?Size[T]
}

pub struct EdgesRefinement[T] {
pub mut:
	top    ?T
	right  ?T
	bottom ?T
	left   ?T
}

pub struct CornersRefinement[T] {
pub mut:
	top_left     ?T
	top_right    ?T
	bottom_right ?T
	bottom_left  ?T
}

// Along and Half use generic free functions because V interfaces cannot expose
// Rust's associated Unit/Self types. They delegate to each concrete receiver.
// BEGIN GENERATED GEOMETRY DOCS 43
// A generic contract for accessing the given unit along a certain axis.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 45
// The unit associated with this type
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 48
// Returns the unit along the given axis.
// END GENERATED GEOMETRY DOCS
pub fn along[T, U](value &T, axis Axis) U {
	return value.along(axis)
}

// BEGIN GENERATED GEOMETRY DOCS 51
// Applies the given function to the unit along the given axis and returns a new value.
// END GENERATED GEOMETRY DOCS
pub fn apply_along[T, U](value &T, axis Axis, f fn (U) U) T {
	return value.apply_along(axis, f)
}

// BEGIN GENERATED GEOMETRY DOCS 3933
// Provides a generic adapter for types that can calculate half of their value.
//
// The `half[T]` adapter is used for types that can be evenly divided, returning a new instance of the same type
// representing half of the original value. This is commonly used for types that represent measurements or sizes,
// such as lengths or pixels, where halving is a frequent operation during layout calculations or animations.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 3939
// Returns half of the current value.
//
// # Returns
//
// A new instance of the implementing type, representing half of the original value.
// END GENERATED GEOMETRY DOCS
pub fn half[T](value &T) T {
	$if T is $int || T is $float {
		return *value / T(2)
	} $else {
		return value.half()
	}
}

// BEGIN GENERATED GEOMETRY DOCS 3983
// A generic contract for checking if a value is zero.
//
// The `is_zero[T]` adapter provides a method to determine if a value is considered to be zero.
// It is implemented for various numeric and length-related types where the concept
// of zero is applicable. This can be useful for comparisons, optimizations, or
// determining if an operation has a neutral effect.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 3990
// Determines if the value is zero.
//
// # Returns
//
// Returns `true` if the value is zero, `false` otherwise.
// END GENERATED GEOMETRY DOCS
pub fn is_zero[T](value &T) bool {
	$if T is $int || T is $float {
		return *value == T(0)
	} $else {
		return value.is_zero()
	}
}

// Cloning a borrowed owning coordinate is intentional: Rust's Clone bound
// allows a Point/Size to hold strings and other non-Copy values as well.
fn clone_value[T](value &T) T {
	$if T is $int || T is $float || T is $enum || T is bool {
		return *value
	} $else {
		return value.clone()
	}
}

fn less[T](a &T, b &T) bool {
	$if T is Pixels || T is ScaledPixels {
		return a.cmp(b) < 0
	} $else {
		return *a < *b
	}
}

fn less_equal[T](a &T, b &T) bool {
	$if T is Pixels || T is ScaledPixels {
		return a.cmp(b) <= 0
	} $else {
		return *a <= *b
	}
}

fn multiply[T, S](a T, b S) T {
	$if T is $int || T is $float {
		return a * T(b)
	} $else {
		return a.mul_scalar(b)
	}
}

fn multiply_as_rhs[T, S](a T, b S) S {
	$if S is $int || S is $float {
		return S(a) * b
	} $else {
		return b.mul_scalar(a)
	}
}

fn divide[T, S](a T, b S) T {
	$if T is $int || T is $float {
		return a / T(b)
	} $else {
		return a.div_scalar(b)
	}
}

fn negate[T](a T) T {
	$if T is $int || T is $float {
		return -a
	} $else {
		return a.neg()
	}
}
