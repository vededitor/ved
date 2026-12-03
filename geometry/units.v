// SPDX-License-Identifier: Apache-2.0
// Copyright Zed Industries, Inc.
module geometry

import math
import strconv

// BEGIN GENERATED GEOMETRY DOCS 3838
// Constructs a `Pixels` value representing a length in pixels.
//
// # Arguments
//
// * `pixels` - The number of pixels for the length.
//
// # Returns
//
// A `Pixels` representing the specified number of pixels.
// END GENERATED GEOMETRY DOCS
pub fn px(value f32) Pixels { return Pixels{value} }

// BEGIN GENERATED GEOMETRY DOCS 3825
// Constructs a `Rems` value representing a length in rems.
//
// # Arguments
//
// * `rems` - The number of rems for the length.
//
// # Returns
//
// A `Rems` representing the specified number of rems.
// END GENERATED GEOMETRY DOCS
pub fn rems(value f32) Rems { return Rems{value} }

// BEGIN GENERATED GEOMETRY DOCS 2669
// Represents an angle in Radians
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 2689
// Create a `Radian` from a raw value
// END GENERATED GEOMETRY DOCS
pub fn radians(value f32) Radians { return Radians{value} }

// BEGIN GENERATED GEOMETRY DOCS 2694
// A type representing a percentage value.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 2714
// Generate a `Radian` from a percentage of a full circle.
// END GENERATED GEOMETRY DOCS
pub fn percentage(value f32) Percentage {
	$if !prod {
		assert value >= 0 && value <= 1, 'Percentage must be between 0 and 1'
	}
	return Percentage{value}
}

pub fn radians_from_percentage(value Percentage) Radians {
	return radians(value.value * f32(math.pi) * f32(2))
}

// Rust's float-to-integer casts saturate, truncate toward zero, and map NaN to zero.
pub fn saturating_i32(value f32) i32 {
	if math.is_nan(f64(value)) { return 0 }
	if f64(value) >= 2147483647.0 { return 2147483647 }
	if f64(value) <= -2147483648.0 { return i32(-2147483648) }
	return i32(value)
}

pub fn saturating_u32(value f32) u32 {
	if math.is_nan(f64(value)) || value <= 0 { return 0 }
	if f64(value) >= 4294967295.0 { return u32(0xffffffff) }
	return u32(value)
}

pub fn saturating_usize(value f32) uint {
	if math.is_nan(f64(value)) || value <= 0 { return 0 }
	$if x64 || arm64 {
		if f64(value) >= 18446744073709551616.0 { return ~uint(0) }
	} $else {
		if f64(value) >= 4294967295.0 { return ~uint(0) }
	}
	return uint(value)
}

// total_cmp follows Rust's IEEE-754 bit ordering, including NaN payloads and -0.
fn total_cmp_f32(a f32, b f32) int {
	mut lhs := i32(math.f32_bits(a))
	mut rhs := i32(math.f32_bits(b))
	lhs ^= i32(u32(lhs >> 31) >> 1)
	rhs ^= i32(u32(rhs >> 31) >> 1)
	return if lhs < rhs {
		-1
	} else if lhs > rhs {
		1
	} else {
		0
	}
}

// f32_to_str_l produces the shortest decimal representation without an exponent.
fn float_display(value f32) string {
	if math.is_nan(f64(value)) { return 'NaN' }
	if math.is_inf(f64(value), 1) { return 'inf' }
	if math.is_inf(f64(value), -1) { return '-inf' }
	if value == 0 { return if math.f32_bits(value) >> 31 != 0 { '-0' } else { '0' } }
	text := strconv.f32_to_str_l(value)
	return if text.ends_with('.0') { text[..text.len - 2] } else { text.clone() }
}

// Reject whitespace, underscores and partial parses just as Rust f32::from_str.
fn parse_float(value &string) !f32 {
	if value.len == 0 { return error('cannot parse float from empty string') }
	mut at := 0
	if (*value)[at] == `+` || (*value)[at] == `-` { at++ }
	if at == value.len { return error('invalid float literal') }
	tail := (*value)[at..].to_lower()
	if tail == 'nan' || tail == 'inf' || tail == 'infinity' { return parse_float_native(value) }
	mut digits := 0
	for at < value.len && (*value)[at] >= `0` && (*value)[at] <= `9` {
		at++
		digits++
	}
	if at < value.len && (*value)[at] == `.` {
		at++
		for at < value.len && (*value)[at] >= `0` && (*value)[at] <= `9` {
			at++
			digits++
		}
	}
	if digits == 0 { return error('invalid float literal') }
	if at < value.len && ((*value)[at] == `e` || (*value)[at] == `E`) {
		at++
		if at < value.len && ((*value)[at] == `+` || (*value)[at] == `-`) { at++ }
		start := at
		for at < value.len && (*value)[at] >= `0` && (*value)[at] <= `9` { at++ }
		if at == start { return error('invalid float literal') }
	}
	if at != value.len { return error('invalid float literal') }
	return parse_float_native(value)
}

pub fn (v &Pixels) clone() Pixels { return Pixels{v.value} }

pub fn (v Pixels) + (rhs Pixels) Pixels {
	return Pixels{v.value + rhs.value}
}

pub fn (v Pixels) - (rhs Pixels) Pixels {
	return Pixels{v.value - rhs.value}
}

pub fn (v Pixels) add(rhs Pixels) Pixels { return Pixels{v.value + rhs.value} }

pub fn (v Pixels) sub(rhs Pixels) Pixels { return Pixels{v.value - rhs.value} }

pub fn (mut v Pixels) add_assign(rhs Pixels) { v.value += rhs.value }

pub fn (mut v Pixels) sub_assign(rhs Pixels) { v.value -= rhs.value }

pub fn (v Pixels) neg() Pixels { return Pixels{-v.value} }

pub fn (v Pixels) div_scalar[S](rhs S) Pixels { return Pixels{v.value / f32(rhs)} }

// BEGIN GENERATED GEOMETRY DOCS 2729
// Represents a length in pixels, the base unit of measurement in the UI framework.
//
// `Pixels` is a value type that represents an absolute length in pixels, which is used
// for specifying sizes, positions, and distances in the UI. It is the fundamental unit
// of measurement for all visual elements and layout calculations.
//
// The inner value is an `f32`, allowing for sub-pixel precision which can be useful for
// anti-aliasing and animations. However, when applied to actual pixel grids, the value
// is typically rounded to the nearest integer.
//
// # Examples
//
// ```v
// // Define a length of 10 pixels
// length := px(10.0)
//
// // Define a length and scale it by a factor of 2
// scaled_length := length.scale(2.0)
// assert scaled_length == scaled_pixels_from_f32(20.0)
// ```
// END GENERATED GEOMETRY DOCS
pub fn (v Pixels) ratio(rhs Pixels) f32 { return v.value / rhs.value }

pub fn (mut v Pixels) div_assign(rhs Pixels) { v.value /= rhs.value }

pub fn (v Pixels) rem(rhs Pixels) Pixels {
	return Pixels{f32(math.fmod(f64(v.value), f64(rhs.value)))}
}

pub fn (mut v Pixels) rem_assign(rhs Pixels) {
	v.value = f32(math.fmod(f64(v.value), f64(rhs.value)))
}

pub fn (v Pixels) mul_scalar[S](rhs S) Pixels { return Pixels{v.value * f32(rhs)} }

pub fn (mut v Pixels) mul_assign(rhs f32) { v.value *= rhs }

// BEGIN GENERATED GEOMETRY DOCS 2873
// Represents zero pixels.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 2875
// The maximum value that can be represented by `Pixels`.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 2877
// The minimum value that can be represented by `Pixels`.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 2880
// Returns the raw `f32` value of this `Pixels`.
// END GENERATED GEOMETRY DOCS
pub fn (v Pixels) as_f32() f32 { return v.value }

// BEGIN GENERATED GEOMETRY DOCS 2891
// Floors the `Pixels` value to the nearest whole number.
//
// # Returns
//
// Returns a new `Pixels` instance with the floored value.
// END GENERATED GEOMETRY DOCS
pub fn (v &Pixels) floor() Pixels { return Pixels{f32(math.floor(f64(v.value)))} }

// BEGIN GENERATED GEOMETRY DOCS 2900
// Rounds the `Pixels` value to the nearest whole number.
//
// # Returns
//
// Returns a new `Pixels` instance with the rounded value.
// END GENERATED GEOMETRY DOCS
pub fn (v &Pixels) round() Pixels { return Pixels{f32(math.round(f64(v.value)))} }

// BEGIN GENERATED GEOMETRY DOCS 2909
// Returns the ceiling of the `Pixels` value to the nearest whole number.
//
// # Returns
//
// Returns a new `Pixels` instance with the ceiling value.
// END GENERATED GEOMETRY DOCS
pub fn (v &Pixels) ceil() Pixels { return Pixels{f32(math.ceil(f64(v.value)))} }

pub fn (v &Pixels) partial_cmp(other &Pixels) ?int { return v.cmp(other) }

pub fn (v Pixels) < (rhs Pixels) bool {
	return v.cmp(&rhs) < 0
}

pub fn (v Pixels) == (rhs Pixels) bool {
	return v.value == rhs.value
}

pub fn (v Pixels) min(other Pixels) Pixels { return if v.cmp(&other) <= 0 { v } else { other } }

pub fn (v Pixels) max(other Pixels) Pixels { return if v.cmp(&other) > 0 { v } else { other } }

pub fn (v Pixels) to_u32() u32 { return saturating_u32(v.value) }

// BEGIN GENERATED GEOMETRY DOCS 2964
// Returns the f64 value of `Pixels`.
//
// # Returns
//
// A f64 value of the `Pixels`.
// END GENERATED GEOMETRY DOCS
pub fn (v Pixels) to_f64() f64 { return f64(v.value) }

pub fn (v &Pixels) half() Pixels { return Pixels{v.value / f32(2)} }

pub fn (v &Pixels) is_zero() bool { return v.value == 0 }

pub fn (v &ScaledPixels) clone() ScaledPixels { return ScaledPixels{v.value} }

pub fn (v ScaledPixels) + (rhs ScaledPixels) ScaledPixels {
	return ScaledPixels{v.value + rhs.value}
}

pub fn (v ScaledPixels) - (rhs ScaledPixels) ScaledPixels {
	return ScaledPixels{v.value - rhs.value}
}

pub fn (v ScaledPixels) add(rhs ScaledPixels) ScaledPixels {
	return ScaledPixels{v.value + rhs.value}
}

pub fn (v ScaledPixels) sub(rhs ScaledPixels) ScaledPixels {
	return ScaledPixels{v.value - rhs.value}
}

pub fn (mut v ScaledPixels) add_assign(rhs ScaledPixels) { v.value += rhs.value }

pub fn (mut v ScaledPixels) sub_assign(rhs ScaledPixels) { v.value -= rhs.value }

pub fn (v ScaledPixels) neg() ScaledPixels { return ScaledPixels{-v.value} }

pub fn (v ScaledPixels) div_scalar[S](rhs S) ScaledPixels {
	return ScaledPixels{v.value / f32(rhs)}
}

pub fn (v ScaledPixels) ratio(rhs ScaledPixels) f32 { return v.value / rhs.value }

pub fn (mut v ScaledPixels) div_assign(rhs ScaledPixels) { v.value /= rhs.value }

pub fn (v ScaledPixels) rem(rhs ScaledPixels) ScaledPixels {
	return ScaledPixels{f32(math.fmod(f64(v.value), f64(rhs.value)))}
}

pub fn (mut v ScaledPixels) rem_assign(rhs ScaledPixels) {
	v.value = f32(math.fmod(f64(v.value), f64(rhs.value)))
}

pub fn (v ScaledPixels) mul_scalar[S](rhs S) ScaledPixels {
	return ScaledPixels{v.value * f32(rhs)}
}

pub fn (mut v ScaledPixels) mul_assign(rhs f32) { v.value *= rhs }

// BEGIN GENERATED GEOMETRY DOCS 3165
// Represents scaled pixels that take into account the device's scale factor.
//
// `ScaledPixels` are used to ensure that UI elements appear at the correct size on devices
// with different pixel densities. When a device has a higher scale factor (such as Retina displays),
// a single logical pixel may correspond to multiple physical pixels. By using `ScaledPixels`,
// dimensions and positions can be specified in a way that scales appropriately across different
// display resolutions.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 3177
// Returns the raw `f32` value of this `ScaledPixels`.
// END GENERATED GEOMETRY DOCS
pub fn (v ScaledPixels) as_f32() f32 { return v.value }

// BEGIN GENERATED GEOMETRY DOCS 3182
// Floors the `ScaledPixels` value to the nearest whole number.
//
// # Returns
//
// Returns a new `ScaledPixels` instance with the floored value.
// END GENERATED GEOMETRY DOCS
pub fn (v &ScaledPixels) floor() ScaledPixels { return ScaledPixels{f32(math.floor(f64(v.value)))} }

// BEGIN GENERATED GEOMETRY DOCS 3191
// Rounds the `ScaledPixels` value to the nearest whole number.
//
// # Returns
//
// Returns a new `ScaledPixels` instance with the rounded value.
// END GENERATED GEOMETRY DOCS
pub fn (v &ScaledPixels) round() ScaledPixels { return ScaledPixels{f32(math.round(f64(v.value)))} }

// BEGIN GENERATED GEOMETRY DOCS 3200
// Ceils the `ScaledPixels` value to the nearest whole number.
//
// # Returns
//
// Returns a new `ScaledPixels` instance with the ceiled value.
// END GENERATED GEOMETRY DOCS
pub fn (v &ScaledPixels) ceil() ScaledPixels { return ScaledPixels{f32(math.ceil(f64(v.value)))} }

pub fn (v &ScaledPixels) partial_cmp(other &ScaledPixels) ?int { return v.cmp(other) }

pub fn (v ScaledPixels) < (rhs ScaledPixels) bool {
	return v.cmp(&rhs) < 0
}

pub fn (v ScaledPixels) == (rhs ScaledPixels) bool {
	return v.value == rhs.value
}

pub fn (v ScaledPixels) min(other ScaledPixels) ScaledPixels {
	return if v.cmp(&other) <= 0 { v } else { other }
}

pub fn (v ScaledPixels) max(other ScaledPixels) ScaledPixels {
	return if v.cmp(&other) > 0 { v } else { other }
}

pub fn (v ScaledPixels) to_u32() u32 { return saturating_u32(v.value) }

pub fn (v ScaledPixels) to_f64() f64 { return f64(v.value) }

pub fn (v &ScaledPixels) half() ScaledPixels { return ScaledPixels{v.value / f32(2)} }

pub fn (v &ScaledPixels) is_zero() bool { return v.value == 0 }

pub fn (v &Rems) clone() Rems { return Rems{v.value} }

pub fn (v Rems) + (rhs Rems) Rems {
	return Rems{v.value + rhs.value}
}

pub fn (v Rems) - (rhs Rems) Rems {
	return Rems{v.value - rhs.value}
}

pub fn (v Rems) add(rhs Rems) Rems { return Rems{v.value + rhs.value} }

pub fn (v Rems) sub(rhs Rems) Rems { return Rems{v.value - rhs.value} }

pub fn (mut v Rems) add_assign(rhs Rems) { v.value += rhs.value }

pub fn (mut v Rems) sub_assign(rhs Rems) { v.value -= rhs.value }

pub fn (v Rems) neg() Rems { return Rems{-v.value} }

pub fn (v Rems) div_scalar[S](rhs S) Rems { return Rems{v.value / f32(rhs)} }

pub fn (v Rems) / (rhs Rems) Rems {
	return Rems{v.value / rhs.value}
}

pub fn (v Rems) div(rhs Rems) Rems { return Rems{v.value / rhs.value} }

pub fn (mut v Rems) div_assign(rhs Rems) { v.value /= rhs.value }

pub fn (v Rems) * (rhs Rems) Rems {
	return Rems{v.value * rhs.value}
}

pub fn (v Rems) mul_scalar[S](rhs S) Rems { return Rems{v.value * f32(rhs)} }

pub fn (v &Rems) half() Rems { return Rems{v.value / f32(2)} }

pub fn (v &Rems) is_zero() bool { return v.value == 0 }

pub fn (v &Radians) clone() Radians { return Radians{v.value} }

pub fn (v Radians) + (rhs Radians) Radians {
	return Radians{v.value + rhs.value}
}

pub fn (v Radians) - (rhs Radians) Radians {
	return Radians{v.value - rhs.value}
}

pub fn (v Radians) add(rhs Radians) Radians { return Radians{v.value + rhs.value} }

pub fn (v Radians) sub(rhs Radians) Radians { return Radians{v.value - rhs.value} }

pub fn (mut v Radians) add_assign(rhs Radians) { v.value += rhs.value }

pub fn (mut v Radians) sub_assign(rhs Radians) { v.value -= rhs.value }

pub fn (v Radians) neg() Radians { return Radians{-v.value} }

pub fn (v Radians) div_scalar[S](rhs S) Radians { return Radians{v.value / f32(rhs)} }

pub fn (v Radians) / (rhs Radians) Radians {
	return Radians{v.value / rhs.value}
}

pub fn (v Radians) div(rhs Radians) Radians { return Radians{v.value / rhs.value} }

pub fn (mut v Radians) div_assign(rhs Radians) { v.value /= rhs.value }

pub fn (v &Percentage) clone() Percentage { return Percentage{v.value} }

pub fn (v Percentage) + (rhs Percentage) Percentage {
	return Percentage{v.value + rhs.value}
}

pub fn (v Percentage) - (rhs Percentage) Percentage {
	return Percentage{v.value - rhs.value}
}

pub fn (v Percentage) add(rhs Percentage) Percentage { return Percentage{v.value + rhs.value} }

pub fn (v Percentage) sub(rhs Percentage) Percentage { return Percentage{v.value - rhs.value} }

pub fn (mut v Percentage) add_assign(rhs Percentage) { v.value += rhs.value }

pub fn (mut v Percentage) sub_assign(rhs Percentage) { v.value -= rhs.value }

pub fn (v Percentage) neg() Percentage { return Percentage{-v.value} }

pub fn (v Percentage) div_scalar[S](rhs S) Percentage { return Percentage{v.value / f32(rhs)} }

pub fn (v Percentage) / (rhs Percentage) Percentage {
	return Percentage{v.value / rhs.value}
}

pub fn (v Percentage) div(rhs Percentage) Percentage { return Percentage{v.value / rhs.value} }

pub fn (mut v Percentage) div_assign(rhs Percentage) { v.value /= rhs.value }

// Widen before arithmetic so debug overflow traps like Rust, while -prod uses
// defined two's-complement wrapping instead of C signed-overflow undefined behavior.
fn device_add(a i32, b i32) i32 {
	result := i64(a) + i64(b)
	$if !prod {
		if result < -2147483648 || result > 2147483647 { panic('attempt to add with overflow') }
	}
	return i32(u32(result))
}

fn device_sub(a i32, b i32) i32 {
	result := i64(a) - i64(b)
	$if !prod {
		if result < -2147483648 || result > 2147483647 {
			panic('attempt to subtract with overflow')
		}
	}
	return i32(u32(result))
}

fn device_div(a i32, b i32) i32 {
	if b == 0 { panic('attempt to divide by zero') }
	if a == i32(-2147483648) && b == -1 { panic('attempt to divide with overflow') }
	return a / b
}

pub fn (v &DevicePixels) clone() DevicePixels { return DevicePixels{v.value} }

pub fn (v DevicePixels) + (rhs DevicePixels) DevicePixels {
	return DevicePixels{device_add(v.value, rhs.value)}
}

pub fn (v DevicePixels) - (rhs DevicePixels) DevicePixels {
	return DevicePixels{device_sub(v.value, rhs.value)}
}

pub fn (v DevicePixels) add(rhs DevicePixels) DevicePixels {
	return DevicePixels{device_add(v.value, rhs.value)}
}

pub fn (v DevicePixels) sub(rhs DevicePixels) DevicePixels {
	return DevicePixels{device_sub(v.value, rhs.value)}
}

pub fn (mut v DevicePixels) add_assign(rhs DevicePixels) {
	v.value = device_add(v.value, rhs.value)
}

pub fn (mut v DevicePixels) sub_assign(rhs DevicePixels) {
	v.value = device_sub(v.value, rhs.value)
}

pub fn (v DevicePixels) div_scalar[S](rhs S) DevicePixels {
	return DevicePixels{device_div(v.value, i32(rhs))}
}

pub fn (v &DevicePixels) half() DevicePixels { return DevicePixels{v.value / i32(2)} }

pub fn (v &DevicePixels) is_zero() bool { return v.value == 0 }

pub fn (v &Pixels) cmp(other &Pixels) int {
	if !math.is_nan(f64(v.value)) && !math.is_nan(f64(other.value)) {
		return if v.value < other.value {
			-1
		} else if v.value > other.value {
			1
		} else {
			0
		}
	}
	return total_cmp_f32(v.value, other.value)
}

pub fn (v &ScaledPixels) cmp(other &ScaledPixels) int { return total_cmp_f32(v.value, other.value) }

// BEGIN GENERATED GEOMETRY DOCS 2885
// Converts to `i32`, truncating toward zero.
// Out-of-range values saturate, and NaN becomes zero.
// END GENERATED GEOMETRY DOCS
pub fn (v Pixels) to_i32() i32 { return saturating_i32(v.value) }

pub fn (v Pixels) to_usize() uint { return saturating_usize(v.value) }

// BEGIN GENERATED GEOMETRY DOCS 2918
// Scales the `Pixels` value by a given factor, producing `ScaledPixels`.
//
// This method is used when adjusting pixel values for display scaling factors,
// such as high DPI (dots per inch) or Retina displays, where the pixel density is higher and
// thus requires scaling to maintain visual consistency and readability.
//
// The resulting `ScaledPixels` represent the scaled value which can be used for rendering
// calculations where display scaling is considered.
// END GENERATED GEOMETRY DOCS
pub fn (v &Pixels) scale(factor f32) ScaledPixels { return ScaledPixels{v.value * factor} }

// BEGIN GENERATED GEOMETRY DOCS 2931
// Raises the `Pixels` value to a given power.
//
// # Arguments
//
// * `exponent` - The exponent to raise the `Pixels` value by.
//
// # Returns
//
// Returns a new `Pixels` instance with the value raised to the given exponent.
// END GENERATED GEOMETRY DOCS
pub fn (v &Pixels) pow(exponent f32) Pixels { return Pixels{math.powf(v.value, exponent)} }

// BEGIN GENERATED GEOMETRY DOCS 2944
// Returns the absolute value of the `Pixels`.
//
// # Returns
//
// A new `Pixels` instance with the absolute value of the original `Pixels`.
// END GENERATED GEOMETRY DOCS
pub fn (v &Pixels) abs() Pixels { return Pixels{f32(math.abs(v.value))} }

// BEGIN GENERATED GEOMETRY DOCS 2953
// Returns the sign of the `Pixels` value.
//
// # Returns
//
// Returns:
// * `1.0` if the value is positive
// * `-1.0` if the value is negative
// END GENERATED GEOMETRY DOCS
pub fn (v &Pixels) signum() f32 {
	if math.is_nan(f64(v.value)) { return f32(math.nan()) }
	return if math.f32_bits(v.value) >> 31 != 0 { f32(-1) } else { f32(1) }
}

pub fn (v &Pixels) hash_bits() u32 {
	return if v.value == 0 { u32(0) } else { math.f32_bits(v.value) }
}

pub fn pixels_from_f64(value f64) Pixels { return px(f32(value)) }

pub fn pixels_from_u32(value u32) Pixels { return px(f32(value)) }

pub fn pixels_from_usize(value uint) Pixels { return px(f32(value)) }

pub fn (v &Pixels) str() string { return '${float_display(v.value)}px' }

pub fn (v &Pixels) debug() string { return v.str() }

pub fn (v &ScaledPixels) str() string { return '${float_display(v.value)}px (scaled)' }

pub fn (v &ScaledPixels) debug() string { return v.str() }

pub fn (v &DevicePixels) str() string { return '${v.value} px (device)' }

pub fn (v &DevicePixels) debug() string { return v.str() }

pub fn (v &Rems) str() string { return '${float_display(v.value)}rem' }

pub fn (v &Rems) debug() string { return v.str() }

pub fn (v &Radians) str() string { return 'Radians(${float_display(v.value)})' }

pub fn (v &Percentage) str() string { return 'Percentage(${float_display(v.value)})' }

pub fn pixels_sum(values []Pixels) Pixels {
	mut result := pixels_zero
	for item in values { result += item }
	return result
}

pub fn pixels_sum_ref(values &[]Pixels) Pixels {
	mut result := pixels_zero
	for item in values { result += item }
	return result
}

pub fn scaled_pixels_sum(values []ScaledPixels) ScaledPixels {
	mut result := ScaledPixels{}
	for item in values { result += item }
	return result
}

pub fn scaled_pixels_sum_ref(values &[]ScaledPixels) ScaledPixels {
	mut result := ScaledPixels{}
	for item in values { result += item }
	return result
}

pub fn parse_pixels(value &string) !Pixels {
	if !value.ends_with('px') { return error("expected 'px' suffix") }
	number := (*value)[..value.len - 2]
	return px(parse_float(&number)!)
}

pub fn parse_rems(value &string) !Rems {
	if !value.ends_with('rem') { return error("expected 'rem' suffix") }
	number := (*value)[..value.len - 3]
	return rems(parse_float(&number)!)
}

// BEGIN GENERATED GEOMETRY DOCS 3056
// Represents physical pixels on the display.
//
// `DevicePixels` is a unit of measurement that refers to the actual pixels on a device's screen.
// This type is used when precise pixel manipulation is required, such as rendering graphics or
// interfacing with hardware that operates on the pixel level. Unlike logical pixels that may be
// affected by the device's scale factor, `DevicePixels` always correspond to real pixels on the
// display.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 3084
// Converts the `DevicePixels` value to the number of bytes needed to represent it in memory.
//
// This function is useful when working with graphical data that needs to be stored in a buffer,
// such as images or framebuffers, where each pixel may be represented by a specific number of bytes.
//
// # Arguments
//
// * `bytes_per_pixel` - The number of bytes used to represent a single pixel.
//
// # Returns
//
// The number of bytes required to represent the `DevicePixels` value in memory.
//
// # Examples
//
// ```v
// pixels := DevicePixels{10} // 10 device pixels
// bytes_per_pixel := u8(4) // Assume each pixel is represented by 4 bytes (e.g., RGBA)
// total_bytes := pixels.to_bytes(bytes_per_pixel)
// assert total_bytes == 40 // 10 pixels * 4 bytes/pixel = 40 bytes
// ```
// END GENERATED GEOMETRY DOCS
pub fn (v DevicePixels) to_bytes(bytes_per_pixel u8) u32 {
	result := u64(u32(v.value)) * u64(bytes_per_pixel)
	$if !prod {
		if result > u64(0xffffffff) { panic('attempt to multiply with overflow') }
	}
	return u32(result)
}

pub fn (v DevicePixels) to_i32() i32 { return v.value }

pub fn (v DevicePixels) to_u32() u32 { return u32(v.value) }

pub fn (v DevicePixels) to_u64() u64 { return u64(i64(v.value)) }

pub fn (v DevicePixels) to_usize() uint { return uint(int(v.value)) }

pub fn device_pixels_from_i32(value i32) DevicePixels { return DevicePixels{value} }

pub fn device_pixels_from_u32(value u32) DevicePixels { return DevicePixels{i32(value)} }

pub fn device_pixels_from_u64(value u64) DevicePixels { return DevicePixels{i32(value)} }

pub fn device_pixels_from_usize(value uint) DevicePixels { return DevicePixels{i32(value)} }

pub fn (v DevicePixels) < (other DevicePixels) bool {
	return v.value < other.value
}

pub fn (v DevicePixels) div(rhs DevicePixels) DevicePixels {
	return DevicePixels{device_div(v.value, rhs.value)}
}

pub fn (v DevicePixels) / (rhs DevicePixels) DevicePixels {
	return DevicePixels{v.value / rhs.value}
}

pub fn scaled_pixels_from_f32(value f32) ScaledPixels { return ScaledPixels{value} }

pub fn scaled_pixels_from_device(value DevicePixels) ScaledPixels {
	return ScaledPixels{f32(value.value)}
}

pub fn device_pixels_from_scaled(value ScaledPixels) DevicePixels {
	return DevicePixels{saturating_i32(f32(math.ceil(f64(value.value))))}
}

// BEGIN GENERATED GEOMETRY DOCS 3338
// Represents a length in rems, a unit based on the font-size of the window, which can be assigned with the window adapter’s rem-size setting.
//
// Rems are used for defining lengths that are scalable and consistent across different UI elements.
// The value of `1rem` is typically equal to the font-size of the root element (often the `<html>` element in browsers),
// making it a flexible unit that adapts to the user's text size preferences. In this framework, `rems` serve a similar
// purpose, allowing for scalable and accessible design that can adjust to different display settings or user preferences.
//
// For example, if the root element's font-size is `16px`, then `1rem` equals `16px`. A length of `2rems` would then be `32px`.
//
// Window rem-size access is provided through RemSizeSource.rem_size.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 3352
// A length of zero.
// END GENERATED GEOMETRY DOCS
// BEGIN GENERATED GEOMETRY DOCS 3354
// Convert this Rem value to pixels.
// END GENERATED GEOMETRY DOCS
pub fn (v Rems) to_pixels(rem_size Pixels) Pixels { return Pixels{v.value * rem_size.value} }

pub fn (v Rems) mul_pixels(other Pixels) Pixels { return Pixels{v.value * other.value} }

// The scalar DivAssign derives coexist with the explicit same-unit impls.
pub fn (mut v Pixels) div_assign_scalar(rhs f32) { v.value /= rhs }

pub fn (mut v ScaledPixels) div_assign_scalar(rhs f32) { v.value /= rhs }
