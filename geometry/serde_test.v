// SPDX-License-Identifier: Apache-2.0
// vtest vflags: -ownership
module geometry

import json2
import math

fn test_serde_grid_and_axis_variants() {
	eprintln('geometry serde: test_serde_grid_and_axis_variants')
	for input in [' "Auto" ', '"\\u0041uto"', '{"Auto":null}'] {
		assert grid_placement_deserialize(&input)! == grid_auto()
	}
	line := '{"Line":-32768}'
	span := '{"Span":65535}'
	assert grid_placement_deserialize(&line)! == grid_line(-32768)
	assert grid_placement_deserialize(&span)! == grid_span(65535)
	for input in ['{"Line":1.5}', '{"Span":1e2}', '{"Line":"2"}', '{"Span":null}', '{"Line":32768}',
		'{"Span":-1}', '{"Span":65536}', '{"Line":1,"Line":2}', '{"Line":1,"Span":2}', '{"Auto":0}',
		'"Line"'] {
		if _ := grid_placement_deserialize(&input) {
			assert false, input
		}
	}
	for input in [' "Vertical" ', '{"Vertical":null}'] {
		assert axis_deserialize(&input)! == .vertical
	}
	invalid := '{"Vertical":0}'
	if _ := axis_deserialize(&invalid) {
		assert false
	}
}

fn test_serde_strict_coordinate_types_and_duplicates() {
	eprintln('geometry serde: test_serde_strict_coordinate_types_and_duplicates')
	for input in ['{"x":1.5,"y":2}', '{"x":"1","y":2}', '{"x":null,"y":2}', '{"x":2147483648,"y":2}',
		'{"x":1,"x":2,"y":3}', '{"x":1,"\\u0078":2,"y":3}', '{"x":1}', '[1]', '[1,2,3]'] {
		if _ := point_deserialize[int](&input) {
			assert false, input
		}
	}
	valid := '{"x":1,"y":2,"ignored":0,"ignored":{"nested":[3,"}"]}}'
	assert point_deserialize[int](&valid)! == point(1, 2)
	for input in ['{"x":{"value":1},"y":2}', '{"x":null,"y":2}', '{"x":"1","y":2}'] {
		if _ := point_deserialize[Pixels](&input) {
			assert false, input
		}
	}
	for input in ['{"x":{"is_auto":true},"y":"auto"}', '{"x":null,"y":"auto"}'] {
		if _ := point_deserialize[Length](&input) {
			assert false, input
		}
	}
	invalid_string := '{"x":{},"y":"text"}'
	if _ := point_deserialize[string](&invalid_string) {
		assert false
	}
}

fn test_serde_struct_sequences_and_nested_enum_encoding() {
	eprintln('geometry serde: test_serde_struct_sequences_and_nested_enum_encoding')
	point_sequence := '[1,2]'
	bounds_sequence := '[[1,2],[3,4]]'
	assert point_deserialize[int](&point_sequence)! == point(1, 2)
	assert bounds_deserialize[int](&bounds_sequence)! == bounds(point(1, 2), size(3, 4))
	grid_sequence := '[[{"Line":-1},{"Span":2}],["Auto",{"Line":3}]]'
	grid := grid_location_deserialize(&grid_sequence)!
	assert grid.row.start == grid_line(-1) && grid.column.start == grid_auto()
	point_with_grid := point(grid_auto(), grid_line(-2))
	wire := point_with_grid.serialize()
	assert wire == '{"x":"Auto","y":{"Line":-2}}'
	assert point_deserialize[GridPlacement](&wire)! == point_with_grid
}

struct SerdeSchemaProvider {}

fn (provider &SerdeSchemaProvider) schema_for(name &string) !string {
	_ = name
	return '{"type":"integer"}'.to_owned()
}

fn test_serde_refinement_omission_null_and_schema() {
	eprintln('geometry serde: test_serde_refinement_omission_null_and_schema')
	partial_wire := '{"x":7,"y":null}'
	value := point_refinement_deserialize[int](&partial_wire)!
	assert value.x? == 7 && value.y == none
	assert value.serialize() == '{"x":7}'
	empty := '{}'
	assert point_refinement_deserialize[int](&empty)!.is_empty()
	sequence := '[null,9]'
	assert point_refinement_deserialize[int](&sequence)!.y? == 9
	for input in ['{"x":1.5}', '{"x":null,"x":2}', '[1]'] {
		if _ := point_refinement_deserialize[int](&input) {
			assert false, input
		}
	}
	edges_input := '{"left":"auto"}'
	edges := edges_refinement_deserialize[Length](&edges_input)!
	assert edges.serialize() == '{"left":"auto"}'
	size_input := '{"height":3}'
	assert size_refinement_deserialize[int](&size_input)!.height? == 3
	corners_input := '{"top_left":4}'
	assert corners_refinement_deserialize[int](&corners_input)!.top_left? == 4
	provider := SerdeSchemaProvider{}
	for schema in [point_refinement_json_schema[int](&provider)!,
		size_refinement_json_schema[int](&provider)!, edges_refinement_json_schema[int](&provider)!,
		corners_refinement_json_schema[int](&provider)!] {
		assert schema.contains('"anyOf":[{"type":"integer"},{"type":"null"}]')
		assert !schema.contains('"required"')
		_ = json2.decode_standard[json2.Any](schema)!
	}
}

struct SerdeOwnedCoordinate {
	text string
}

fn (value &SerdeOwnedCoordinate) clone() SerdeOwnedCoordinate {
	return SerdeOwnedCoordinate{value.text.clone()}
}

fn serde_owned_coordinate(text &string) !SerdeOwnedCoordinate {
	value := json2.decode_standard[string](*text, strict: true)!
	return SerdeOwnedCoordinate{value}
}

fn test_serde_external_coordinate_callback_keeps_input_borrowed() {
	eprintln('geometry serde: test_serde_external_coordinate_callback_keeps_input_borrowed')
	input := '{"x":"left","y":"right"}'.to_owned()
	value := point_deserialize_with[SerdeOwnedCoordinate](&input, serde_owned_coordinate)!
	copy := value.clone()
	assert value.x.text == 'left' && copy.y.text == 'right'
	assert input == '{"x":"left","y":"right"}'
	if _ := point_deserialize[SerdeOwnedCoordinate](&input) {
		assert false
	}
	partial_input := '{"y":"partial"}'.to_owned()
	partial := point_refinement_deserialize_with[SerdeOwnedCoordinate](&partial_input, serde_owned_coordinate)!
	assert partial.y?.text == 'partial' && partial_input == '{"y":"partial"}'
}

fn test_serde_transparent_scalar_units() {
	eprintln('geometry serde: test_serde_transparent_scalar_units')
	decimal := '1.0000000596046448'
	assert math.f32_bits(pixels_deserialize(&decimal)!.value) == 0x3f800001
	for input in ['"1"', 'null', '{}', '{"value":1}', '1.', 'NaN', '1 2', '1e999'] {
		if _ := pixels_deserialize(&input) {
			assert false, input
		}
	}
	for input in ['1.5', '1e0', '2147483648', '"2"', 'null'] {
		if _ := device_pixels_deserialize(&input) {
			assert false, input
		}
	}
	// Derived Deserialize does not call percentage(), whose debug assertion is
	// a constructor invariant rather than part of the transparent wire format.
	two := '2'
	assert percentage_deserialize(&two)!.value == 2
	assert radians_deserialize(&two)!.value == 2
}
