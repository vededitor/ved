// SPDX-License-Identifier: Apache-2.0
// Copyright Zed Industries, Inc.
module geometry

import json2
import strconv

// Serde's generated visitors preserve numeric types, reject duplicate known
// fields, and accept either map or sequence representations of named structs.
// json2 deliberately permits additional coercions. Keep the raw field tokens
// here so those coercions cannot change the Rust wire contract.
struct SerdeIgnoredObject {}

fn serde_space(ch u8) bool {
	return ch == ` ` || ch == `\t` || ch == `\r` || ch == `\n`
}

fn serde_skip_space(text &string, start int) int {
	mut at := start
	for at < text.len && serde_space((*text)[at]) { at++ }
	return at
}

fn serde_value_end(text &string, start int) int {
	mut at := start
	mut depth := 0
	mut quoted := false
	mut escaped := false
	for at < text.len {
		ch := (*text)[at]
		if quoted {
			if escaped {
				escaped = false
			} else if ch == `\\` {
				escaped = true
			} else if ch == `"` {
				quoted = false
				if depth == 0 { return at + 1 }
			}
		} else if ch == `"` {
			quoted = true
		} else if ch == `{` || ch == `[` {
			depth++
		} else if ch == `}` || ch == `]` {
			if depth == 0 { return at }
			depth--
			if depth == 0 { return at + 1 }
		} else if depth == 0 && (ch == `,` || serde_space(ch)) {
			return at
		}
		at++
	}
	return at
}

fn serde_token(text &string) !string {
	start := serde_skip_space(text, 0)
	if start == text.len { return error('expected a JSON value') }
	end := serde_value_end(text, start)
	if serde_skip_space(text, end) != text.len { return error('trailing JSON tokens') }
	// An ignored field asks the JSON library to validate grammar without first
	// converting a number to f64 or discarding repeated keys in a dynamic map.
	wrapped := '{"value":${*text}}'
	_ = json2.decode_standard[SerdeIgnoredObject](wrapped, strict: true)!
	return (*text)[start..end].clone()
}

// Empty names means an enum map: retain every key and reject duplicates.
// Named structs ignore unknown keys, including repeated unknown keys, as Serde
// does when deny_unknown_fields is absent. A sequence must have every field.
fn serde_fields(text &string, names []string, required bool) !map[string]string {
	token := serde_token(text)!
	mut fields := map[string]string{}
	if token[0] == `[` {
		if names.len == 0 { return error('expected an enum string or object') }
		mut at := serde_skip_space(&token, 1)
		mut count := 0
		for at < token.len && token[at] != `]` {
			if count >= names.len { return error('too many sequence fields') }
			end := serde_value_end(&token, at)
			fields[names[count]] = token[at..end].clone()
			count++
			at = serde_skip_space(&token, end)
			if token[at] == `,` { at = serde_skip_space(&token, at + 1) }
		}
		if count != names.len { return error('missing sequence field') }
		return fields
	}
	if token[0] != `{` { return error('expected a JSON object or sequence') }
	mut at := serde_skip_space(&token, 1)
	for at < token.len && token[at] != `}` {
		key_end := serde_value_end(&token, at)
		key_raw := token[at..key_end].clone()
		key := json2.decode_standard[string](key_raw, strict: true)!
		at = serde_skip_space(&token, key_end)
		at = serde_skip_space(&token, at + 1) // colon, checked by json2
		end := serde_value_end(&token, at)
		if names.len == 0 || key in names {
			if key in fields { return error('duplicate field `${key}`') }
			fields[key] = token[at..end].clone()
		}
		at = serde_skip_space(&token, end)
		if token[at] == `,` { at = serde_skip_space(&token, at + 1) }
	}
	if required {
		for name in names {
			if name !in fields { return error('missing field `${name}`') }
		}
	}
	return fields
}

fn serde_integer[T](text &string) !T {
	token := serde_token(text)!
	mut at := 0
	if token[0] == `-` { at++ }
	if at == token.len { return error('expected an integer') }
	for at < token.len {
		if token[at] < `0` || token[at] > `9` { return error('expected an integer token') }
		at++
	}
	// json2's int decoder narrows from i64; use the checked i32 conversion for
	// V's ordinary int so Rust i32 out-of-range values are not truncated.
	$if T.unaliased_typ is int {
		return T(strconv.atoi32(token)!)
	} $else {
		return json2.decode_standard[T](token, strict: true)
	}
}

fn serde_float32(text &string) !f32 {
	token := serde_token(text)!
	// This check accepts only JSON numbers and rejects numbers outside f64's
	// JSON range. Parse the original decimal directly to f32 after validation.
	_ = json2.decode_standard[f64](token, strict: true)!
	return parse_float(&token)
}

fn serde_coordinate[T](text &string) !T {
	$if T is Pixels {
		return Pixels{serde_float32(text)!}
	} $else $if T is DevicePixels {
		return DevicePixels{serde_integer[i32](text)!}
	} $else $if T is Radians {
		return Radians{serde_float32(text)!}
	} $else $if T is Percentage {
		return Percentage{serde_float32(text)!}
	} $else $if T is AbsoluteLength {
		return absolute_deserialize(text)
	} $else $if T is DefiniteLength {
		return definite_deserialize(text)
	} $else $if T is Length {
		return length_deserialize(text)
	} $else $if T is GridPlacement {
		return grid_placement_deserialize(text)
	} $else $if T is GridLocation {
		return grid_location_deserialize(text)
	} $else $if T is Axis {
		return axis_deserialize(text)
	} $else $if T.unaliased_typ is rune {
		text_value := json2.decode_standard[string](*text, strict: true)!
		runes := text_value.runes()
		if runes.len != 1 { return error('expected one Unicode scalar') }
		return T(runes[0])
	} $else $if T is $int {
		return serde_integer[T](text)
	} $else $if T.unaliased_typ is f32 {
		return T(serde_float32(text)!)
	} $else $if T.unaliased_typ is f64 || T.unaliased_typ is string || T.unaliased_typ is bool {
		return json2.decode_standard[T](*text, strict: true)
	} $else {
		// The source's T: Deserialize implementation belongs to the coordinate's
		// module. Its typed callback receives a borrow and must return an owner.
		return error('missing serde coordinate decoder for ${T.name}; use the deserialize_with entry point')
	}
}

pub fn point_deserialize_with[T](text &string, coordinate fn (&string) !T) !Point[T] {
	fields := serde_fields(text, ['x', 'y'], true)!
	x := fields['x'].clone()
	y := fields['y'].clone()
	return Point[T]{coordinate(&x)!, coordinate(&y)!}
}

pub fn size_deserialize_with[T](text &string, coordinate fn (&string) !T) !Size[T] {
	fields := serde_fields(text, ['width', 'height'], true)!
	width := fields['width'].clone()
	height := fields['height'].clone()
	return Size[T]{coordinate(&width)!, coordinate(&height)!}
}

pub fn bounds_deserialize_with[T](text &string, coordinate fn (&string) !T) !Bounds[T] {
	fields := serde_fields(text, ['origin', 'size'], true)!
	origin := fields['origin'].clone()
	dimensions := fields['size'].clone()
	return Bounds[T]{point_deserialize_with[T](&origin, coordinate)!, size_deserialize_with[T](&dimensions, coordinate)!}
}

// These entry points also let a host decode individual transparent newtypes.
pub fn pixels_deserialize(text &string) !Pixels { return serde_coordinate[Pixels](text) }

pub fn device_pixels_deserialize(text &string) !DevicePixels {
	return serde_coordinate[DevicePixels](text)
}

pub fn radians_deserialize(text &string) !Radians { return serde_coordinate[Radians](text) }

pub fn percentage_deserialize(text &string) !Percentage {
	return serde_coordinate[Percentage](text)
}

// JsonEncoder hooks preserve Serde's externally tagged enum representation when
// the enum occurs inside Point, Size, Bounds, or a refinement.
pub fn (value &GridPlacement) to_json() string { return value.serialize() }

pub fn (value &GridLocation) to_json() string { return value.serialize() }

fn serde_axis(text &string) !Axis {
	token := serde_token(text)!
	mut variant := ''.to_owned()
	if token[0] == `"` {
		variant = json2.decode_standard[string](token, strict: true)!
	} else {
		fields := serde_fields(&token, []string{}, true)!
		if fields.len != 1 { return error('expected one Axis variant') }
		for key, value in fields {
			if value != 'null' { return error('expected a unit Axis variant') }
			variant = key.clone()
		}
	}
	return match variant {
		'Vertical' { Axis.vertical }
		'Horizontal' { Axis.horizontal }
		else { return error('unknown Axis variant') }
	}
}

fn serde_grid_placement(text &string) !GridPlacement {
	token := serde_token(text)!
	if token[0] == `"` {
		variant := json2.decode_standard[string](token, strict: true)!
		if variant == 'Auto' { return grid_auto() }
		return error('unknown GridPlacement variant')
	}
	fields := serde_fields(&token, []string{}, true)!
	if fields.len != 1 { return error('expected one GridPlacement variant') }
	if 'Line' in fields { return serde_grid_line(&fields) }
	if 'Span' in fields { return serde_grid_span(&fields) }
	if 'Auto' in fields && fields['Auto'] == 'null' { return grid_auto() }
	return error('unknown or invalid GridPlacement variant')
}

// Keep each borrowed raw token in a function scope. The pinned ownership
// backend duplicates cleanup for a heap-lifted string declared inside a branch
// that propagates an error while returning. This scope retains normal Drop.
fn serde_grid_line(fields &map[string]string) !GridPlacement {
	raw := (*fields)['Line'].clone()
	return grid_line(serde_integer[i16](&raw)!)
}

fn serde_grid_span(fields &map[string]string) !GridPlacement {
	raw := (*fields)['Span'].clone()
	return grid_span(serde_integer[u16](&raw)!)
}

fn serde_grid_range(text &string) !GridRange {
	fields := serde_fields(text, ['start', 'end'], true)!
	start := fields['start'].clone()
	end := fields['end'].clone()
	return GridRange{grid_placement_deserialize(&start)!, grid_placement_deserialize(&end)!}
}

fn serde_grid_location(text &string) !GridLocation {
	fields := serde_fields(text, ['row', 'column'], true)!
	row := fields['row'].clone()
	column := fields['column'].clone()
	return GridLocation{serde_grid_range(&row)!, serde_grid_range(&column)!}
}

// The Refineable derive wraps unannotated fields in Option<T>, skips None when
// serializing, and accepts null or absent object fields when deserializing.
struct SerdeOptionalCoordinate[T] {
	value ?T
}

fn serde_optional_coordinate[T](fields &map[string]string, name string, coordinate fn (&string) !T) !SerdeOptionalCoordinate[T] {
	if name !in fields { return SerdeOptionalCoordinate[T]{} }
	raw := (*fields)[name].clone()
	if raw == 'null' { return SerdeOptionalCoordinate[T]{} }
	return SerdeOptionalCoordinate[T]{ value: coordinate(&raw)! }
}

pub fn (value &PointRefinement[T]) serialize() string { return json2.encode(value) }

pub fn (value &SizeRefinement[T]) serialize() string { return json2.encode(value) }

pub fn (value &EdgesRefinement[T]) serialize() string { return json2.encode(value) }

pub fn (value &CornersRefinement[T]) serialize() string { return json2.encode(value) }

pub fn point_refinement_deserialize_with[T](text &string, coordinate fn (&string) !T) !PointRefinement[T] {
	fields := serde_fields(text, ['x', 'y'], false)!
	return PointRefinement[T]{ x: serde_optional_coordinate[T](&fields, 'x', coordinate)!.value, y: serde_optional_coordinate[T](&fields, 'y', coordinate)!.value }
}

pub fn size_refinement_deserialize_with[T](text &string, coordinate fn (&string) !T) !SizeRefinement[T] {
	fields := serde_fields(text, ['width', 'height'], false)!
	return SizeRefinement[T]{ width: serde_optional_coordinate[T](&fields, 'width', coordinate)!.value, height: serde_optional_coordinate[T](&fields, 'height', coordinate)!.value }
}

pub fn edges_refinement_deserialize_with[T](text &string, coordinate fn (&string) !T) !EdgesRefinement[T] {
	fields := serde_fields(text, ['top', 'right', 'bottom', 'left'], false)!
	return EdgesRefinement[T]{ top: serde_optional_coordinate[T](&fields, 'top', coordinate)!.value, right: serde_optional_coordinate[T](&fields, 'right', coordinate)!.value, bottom: serde_optional_coordinate[T](&fields, 'bottom', coordinate)!.value, left: serde_optional_coordinate[T](&fields, 'left', coordinate)!.value }
}

pub fn corners_refinement_deserialize_with[T](text &string, coordinate fn (&string) !T) !CornersRefinement[T] {
	fields := serde_fields(text, ['top_left', 'top_right', 'bottom_right', 'bottom_left'], false)!
	return CornersRefinement[T]{ top_left: serde_optional_coordinate[T](&fields, 'top_left', coordinate)!.value, top_right: serde_optional_coordinate[T](&fields, 'top_right', coordinate)!.value, bottom_right: serde_optional_coordinate[T](&fields, 'bottom_right', coordinate)!.value, bottom_left: serde_optional_coordinate[T](&fields, 'bottom_left', coordinate)!.value }
}

pub fn point_refinement_deserialize[T](text &string) !PointRefinement[T] {
	return point_refinement_deserialize_with[T](text, serde_coordinate[T])
}

pub fn size_refinement_deserialize[T](text &string) !SizeRefinement[T] {
	return size_refinement_deserialize_with[T](text, serde_coordinate[T])
}

pub fn edges_refinement_deserialize[T](text &string) !EdgesRefinement[T] {
	return edges_refinement_deserialize_with[T](text, serde_coordinate[T])
}

pub fn corners_refinement_deserialize[T](text &string) !CornersRefinement[T] {
	return corners_refinement_deserialize_with[T](text, serde_coordinate[T])
}

fn serde_refinement_schema[T](provider &SchemaProvider, names []string) !string {
	name := T.name
	unit_schema := provider.schema_for(&name)!
	_ = serde_token(&unit_schema)!
	mut properties := []string{}
	for field in names {
		properties << '${json2.encode(field)}:{"anyOf":[${unit_schema},{"type":"null"}]}'
	}
	return '{"type":"object","properties":{${properties.join(',')}}}'
}

pub fn point_refinement_json_schema[T](provider &SchemaProvider) !string {
	return serde_refinement_schema[T](provider, ['x', 'y'])
}

pub fn size_refinement_json_schema[T](provider &SchemaProvider) !string {
	return serde_refinement_schema[T](provider, ['width', 'height'])
}

pub fn edges_refinement_json_schema[T](provider &SchemaProvider) !string {
	return serde_refinement_schema[T](provider, ['top', 'right', 'bottom', 'left'])
}

pub fn corners_refinement_json_schema[T](provider &SchemaProvider) !string {
	return serde_refinement_schema[T](provider, ['top_left', 'top_right', 'bottom_right', 'bottom_left'])
}
