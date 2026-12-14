// SPDX-License-Identifier: Apache-2.0
// Copyright Zed Industries, Inc.
module geometry

import json2

pub const expected_absolute_length = "number with 'px' or 'rem' suffix"
pub const expected_definite_length = "expected number with 'px', 'rem', or '%' suffix"
pub const expected_length = "expected 'auto' or number with 'px', 'rem', or '%' suffix"

pub fn absolute_pixels(pixels Pixels) AbsoluteLength {
	return AbsoluteLength{ unit: .pixels, value: pixels.value }
}

pub fn absolute_rems(value Rems) AbsoluteLength {
	return AbsoluteLength{ unit: .rems, value: value.value }
}

pub fn (length &AbsoluteLength) clone() AbsoluteLength {
	return AbsoluteLength{length.unit, length.value}
}

// BEGIN GENERATED GEOMETRY DOCS 3402
// Represents an absolute length in pixels or rems.
//
// `AbsoluteLength` can be either a fixed number of pixels, which is an absolute measurement not
// affected by the current font size, or a number of rems, which is relative to the font size of
// the root element. It is used for specifying dimensions that are either independent of or
// related to the typographic scale.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 3410
// A length in pixels.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 3412
// A length in rems.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 3417
// Checks if the absolute length is zero.
// END GENERATED GEOMETRY DOCS
pub fn (length &AbsoluteLength) is_zero() bool { return length.value == 0 }

// BEGIN GENERATED GEOMETRY DOCS 3439
// Converts an `AbsoluteLength` to `Pixels` based on a given `rem_size`.
//
// # Arguments
//
// * `rem_size` - The size of one rem in pixels.
//
// # Returns
//
// Returns the `AbsoluteLength` as `Pixels`.
//
// # Examples
//
// ```v
// length_in_pixels := absolute_pixels(px(42.0))
// length_in_rems := absolute_rems(rems(2.0))
// rem_size := px(16.0)
//
// assert length_in_pixels.to_pixels(rem_size) == px(42.0)
// assert length_in_rems.to_pixels(rem_size) == px(32.0)
// ```
// END GENERATED GEOMETRY DOCS
pub fn (length AbsoluteLength) to_pixels(rem_size Pixels) Pixels {
	return match length.unit {
		.pixels { px(length.value) }
		.rems { rems(length.value).to_pixels(rem_size) }
	}
}

// BEGIN GENERATED GEOMETRY DOCS 3467
// Converts an `AbsoluteLength` to `Rems` based on a given `rem_size`.
//
// # Arguments
//
// * `rem_size` - The size of one rem in pixels.
//
// # Returns
//
// Returns the `AbsoluteLength` as `Pixels`.
// END GENERATED GEOMETRY DOCS
pub fn (length AbsoluteLength) to_rems(rem_size Pixels) Rems {
	return match length.unit {
		.pixels { rems(length.value / rem_size.value) }
		.rems { rems(length.value) }
	}
}

pub fn absolute_default() AbsoluteLength { return absolute_pixels(px(0)) }

pub fn (length &AbsoluteLength) str() string {
	return if length.unit == .pixels { px(length.value).str() } else { rems(length.value).str() }
}

pub fn (length &AbsoluteLength) debug() string { return length.str() }

pub fn (length AbsoluteLength) neg() AbsoluteLength {
	return AbsoluteLength{length.unit, -length.value}
}

pub fn parse_absolute_length(value &string) !AbsoluteLength {
	if pixels := parse_pixels(value) { return absolute_pixels(pixels) }
	if rem_value := parse_rems(value) { return absolute_rems(rem_value) }
	return error("invalid AbsoluteLength '${*value}', expected ${expected_absolute_length}")
}

pub fn absolute_schema_name() string { return 'AbsoluteLength'.to_owned() }

pub fn absolute_json_schema() string {
	return '{"type":"string","pattern":"^-?\\d+(\\.\\d+)?(px|rem)$"}'.to_owned()
}

pub fn absolute_expecting() string { return expected_absolute_length.to_owned() }

pub fn absolute_visit_str(value &string) !AbsoluteLength { return parse_absolute_length(value) }

pub fn absolute_deserialize(value &string) !AbsoluteLength {
	text := json2.decode[string](*value) or { return error('expected ${expected_absolute_length}') }
	return absolute_visit_str(&text)
}

pub fn (length &AbsoluteLength) serialize() string { return json2.encode(length.str()) }

pub fn definite_pixels(value Pixels) DefiniteLength {
	return definite_absolute(absolute_pixels(value))
}

pub fn definite_rems(value Rems) DefiniteLength { return definite_absolute(absolute_rems(value)) }

pub fn definite_absolute(value AbsoluteLength) DefiniteLength {
	return DefiniteLength{ unit: .absolute, absolute: value }
}

// BEGIN GENERATED GEOMETRY DOCS 3804
// Constructs a `DefiniteLength` representing a relative fraction of a parent size.
//
// This function creates a `DefiniteLength` that is a specified fraction of a parent's dimension.
// The fraction should be a floating-point number between 0.0 and 1.0, where 1.0 represents 100% of the parent's size.
//
// # Arguments
//
// * `fraction` - The fraction of the parent's size, between 0.0 and 1.0.
//
// # Returns
//
// A `DefiniteLength` representing the relative length as a fraction of the parent's size.
// END GENERATED GEOMETRY DOCS
pub fn relative(fraction f32) DefiniteLength {
	return DefiniteLength{ unit: .fraction, fraction: fraction }
}

// BEGIN GENERATED GEOMETRY DOCS 3820
// Returns the Golden Ratio, i.e. `~(1.0 + sqrt(5.0)) / 2.0`.
// END GENERATED GEOMETRY DOCS
pub fn phi() DefiniteLength { return relative(f32(1.6180339887498948482)) }

pub fn definite_default() DefiniteLength { return definite_absolute(absolute_default()) }

pub fn (length &DefiniteLength) clone() DefiniteLength {
	return DefiniteLength{length.unit, length.absolute, length.fraction}
}

// BEGIN GENERATED GEOMETRY DOCS 3565
// A non-auto length that can be defined in pixels, rems, or percent of parent.
//
// This enum represents lengths that have a specific value, as opposed to lengths that are automatically
// determined by the context. It includes absolute lengths in pixels or rems, and relative lengths as a
// fraction of the parent's size.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 3572
// An absolute length specified in pixels or rems.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 3574
// A relative length specified as a fraction of the parent's size, between 0 and 1.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 3579
// Converts the `DefiniteLength` to `Pixels` based on a given `base_size` and `rem_size`.
//
// If the `DefiniteLength` is an absolute length, it will be directly converted to `Pixels`.
// If it is a fraction, the fraction will be multiplied by the `base_size` to get the length in pixels.
//
// # Arguments
//
// * `base_size` - The base size in `AbsoluteLength` to which the fraction will be applied.
// * `rem_size` - The size of one rem in pixels, used to convert rems to pixels.
//
// # Returns
//
// Returns the `DefiniteLength` as `Pixels`.
//
// # Examples
//
// ```v
// length_in_pixels := definite_absolute(absolute_pixels(px(42.0)))
// length_in_rems := definite_absolute(absolute_rems(rems(2.0)))
// length_as_fraction := relative(0.5)
// base_size := absolute_pixels(px(100.0))
// rem_size := px(16.0)
//
// assert length_in_pixels.to_pixels(base_size, rem_size) == px(42.0)
// assert length_in_rems.to_pixels(base_size, rem_size) == px(32.0)
// assert length_as_fraction.to_pixels(base_size, rem_size) == px(50.0)
// ```
// END GENERATED GEOMETRY DOCS
pub fn (length DefiniteLength) to_pixels(base_size AbsoluteLength, rem_size Pixels) Pixels {
	if length.unit == .absolute { return length.absolute.to_pixels(rem_size) }
	return match base_size.unit {
		.pixels { px(base_size.value).mul_scalar(length.fraction) }
		.rems { rems(base_size.value).mul_pixels(rem_size).mul_scalar(length.fraction) }
	}
}

pub fn (length &DefiniteLength) str() string {
	if length.unit == .absolute { return length.absolute.str() }
	return '${saturating_i32(length.fraction * f32(100))}%'
}

pub fn (length &DefiniteLength) debug() string { return length.str() }

pub fn (length DefiniteLength) neg() DefiniteLength {
	return if length.unit == .absolute {
		definite_absolute(length.absolute.neg())
	} else {
		relative(-length.fraction)
	}
}

pub fn (length &DefiniteLength) is_zero() bool {
	return if length.unit == .absolute { length.absolute.is_zero() } else { length.fraction == 0 }
}

pub fn parse_definite_length(value &string) !DefiniteLength {
	if value.ends_with('%') { return parse_fraction_length(value) }
	if absolute := parse_absolute_length(value) { return definite_absolute(absolute) }
	return error("invalid DefiniteLength '${*value}', expected ${expected_definite_length}")
}

pub fn definite_schema_name() string { return 'DefiniteLength'.to_owned() }

pub fn definite_json_schema() string {
	return '{"type":"string","pattern":"^-?\\d+(\\.\\d+)?(px|rem|%)$"}'.to_owned()
}

pub fn definite_expecting() string { return expected_definite_length.to_owned() }

pub fn definite_visit_str(value &string) !DefiniteLength { return parse_definite_length(value) }

pub fn definite_deserialize(value &string) !DefiniteLength {
	text := json2.decode[string](*value) or { return error('expected ${expected_definite_length}') }
	return definite_visit_str(&text)
}

pub fn (length &DefiniteLength) serialize() string { return json2.encode(length.str()) }

// BEGIN GENERATED GEOMETRY DOCS 3851
// Returns a `Length` representing an automatic length.
//
// The `auto` length is often used in layout calculations where the length should be determined
// by the layout context itself rather than being explicitly set. This is commonly used in CSS
// for properties like `width`, `height`, `margin`, `padding`, etc., where `auto` can be used
// to instruct the layout engine to calculate the size based on other factors like the size of the
// container or the intrinsic size of the content.
//
// # Returns
//
// A `Length` variant set to `Auto`.
// END GENERATED GEOMETRY DOCS
pub fn auto() Length { return Length{ is_auto: true } }

pub fn length_pixels(value Pixels) Length { return length_definite(definite_pixels(value)) }

pub fn length_rems(value Rems) Length { return length_definite(definite_rems(value)) }

pub fn length_absolute(value AbsoluteLength) Length {
	return length_definite(definite_absolute(value))
}

pub fn length_definite(value DefiniteLength) Length { return Length{ definite: value } }

pub fn length_default() Length { return length_definite(definite_default()) }

pub fn length_from_unit() Length { return length_default() }

pub fn (length &Length) clone() Length { return Length{length.is_auto, length.definite} }

pub fn (length &Length) str() string {
	return if length.is_auto { 'auto'.to_owned() } else { length.definite.str() }
}

// BEGIN GENERATED GEOMETRY DOCS 3720
// A length that can be defined in pixels, rems, percent of parent, or auto.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 3723
// A definite length specified either in pixels, rems, or as a fraction of the parent's size.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 3725
// An automatic length that is determined by the context in which it is used.
// END GENERATED GEOMETRY DOCS
pub fn (length &Length) debug() string { return length.str() }

pub fn (length &Length) is_zero() bool { return !length.is_auto && length.definite.is_zero() }

pub fn parse_length(value &string) !Length {
	if *value == 'auto' { return auto() }
	if definite := parse_definite_length(value) { return length_definite(definite) }
	return error("invalid Length '${*value}', expected ${expected_length}")
}

pub fn length_schema_name() string { return 'Length'.to_owned() }

pub fn length_json_schema() string {
	return '{"type":"string","pattern":"^(auto|-?\\d+(\\.\\d+)?(px|rem|%))$"}'.to_owned()
}

pub fn length_expecting() string { return expected_length.to_owned() }

pub fn length_visit_str(value &string) !Length { return parse_length(value) }

pub fn length_deserialize(value &string) !Length {
	text := json2.decode[string](*value) or { return error('expected ${expected_length}') }
	return length_visit_str(&text)
}

pub fn (length &Length) serialize() string { return json2.encode(length.str()) }

fn parse_fraction_length(value &string) !DefiniteLength {
	number := (*value)[..value.len - 1]
	fraction := parse_float(&number) or {
		return error("invalid DefiniteLength '${*value}', expected ${expected_definite_length}: ${err.msg()}")
	}
	return relative(fraction / f32(100))
}
