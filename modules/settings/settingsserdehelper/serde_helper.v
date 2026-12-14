// SPDX-License-Identifier: GPL-3.0-or-later
module settingsserdehelper

import math

// Serializes an f32 value with 2 decimal places of precision.
//
// This function rounds the value to 2 decimal places and formats it as a string,
// then represents it as a clean JSON number, without IEEE 754 floating-point
// artifacts.
//
// Arguments:
// value - the borrowed f32 value to serialize.
// The Rust serde serializer is replaced by a returned JSON number string.
//
// Returns the serialized JSON number (null for non-finite values).
//
// Usage: call serialize_f32_with_two_decimal_places(&value) when implementing
// a V JSON serializer for a settings field.
pub fn serialize_f32_with_two_decimal_places(value &f32) string {
	rounded := f32(math.round(f64(*value * f32(100.0)))) / f32(100.0)
	if math.is_nan(f64(rounded)) || math.is_inf(f64(rounded), 0) {
		return 'null'
	}
	formatted := '${rounded:.2f}'
	// Retain one fractional digit for integral floating-point values.
	if formatted.ends_with('0') {
		return formatted[..formatted.len - 1].clone()
	}
	return formatted
}

// Serializes an optional f32 value with 2 decimal places of precision.
//
// This function handles optional f32 types, serializing present values with 2
// decimal places of precision and none values as null. For present values,
// it rounds to 2 decimal places and formats as a string, ensuring clean JSON
// output without IEEE 754 floating-point artifacts.
//
// Arguments:
// value - the optional f32 value to serialize.
// The Rust serde serializer is replaced by a returned JSON number string.
//
// Returns the result of serialization.
//
// Behavior:
// Some(v) - serializes the value rounded to 2 decimal places.
// None - serializes as JSON null.
//
// Usage: call serialize_optional_f32_with_two_decimal_places(value) when
// implementing a V JSON serializer for an optional settings field.
pub fn serialize_optional_f32_with_two_decimal_places(value ?f32) string {
	if present := value {
		return serialize_f32_with_two_decimal_places(&present)
	}
	return 'null'
}
