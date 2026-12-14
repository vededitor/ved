// vtest vflags: -ownership
module maplookupdetector

fn fixture(collection StandardCollection, method string, conversion_trait DiagnosticTrait) Context {
	return Context{
		definitions: [
			Definition{ collection: collection, inherent_impl_items: [['entry']] },
			Definition{ diagnostic_trait: conversion_trait },
		]
		expressions: [
			Expr{ kind: .path, symbol: 'map', resolved_binding: 1, type_info: TypeInfo{ definition: 0 } },
			Expr{ kind: .path, symbol: 'key', resolved_binding: 2 },
			Expr{ kind: .address_of, receiver: 1 },
			Expr{ kind: .method_call, symbol: method, receiver: 0, arguments: [2] },
			Expr{ kind: .method_call, symbol: 'clone', receiver: 1, method_definition: 1 },
			Expr{ kind: .method_call, symbol: 'insert', receiver: 0, arguments: [4, 1] },
			Expr{ kind: .let_expr, initializer: 3 },
			Expr{ kind: .if_expr, condition: 6, then_expr: 5, children: [6, 5] },
			Expr{ kind: .method_call, symbol: 'is_none', receiver: 3 },
			Expr{ kind: .if_expr, condition: 8, then_expr: 5 },
			Expr{ kind: .closure, children: [5] },
			Expr{ kind: .match_expr, scrutinee: 3, arms: [10] },
			Expr{ kind: .path, symbol: 'owned', resolved_binding: 3, immutable_alias: 4 },
			Expr{ kind: .method_call, symbol: 'insert', receiver: 0, arguments: [12] },
			Expr{ kind: .match_expr, scrutinee: 3, arms: [13] },
		]
	}
}

fn test_if_let_and_owned_key_note() {
	context := fixture(.hash_map, 'get', .clone_trait)
	diagnostic := MapLookupThenInsert{}.check_expr(&context, 7)?
	assert diagnostic.message.contains('map lookup')
	assert diagnostic.note?.contains('owned copy')
	assert context.expressions.len == 15
	assert MapLookupThenInsert{}.check_expr(&context, 9) == none
}

fn test_clippy_delegation_only_for_std_get() {
	context := fixture(.hash_map, 'get_mut', .clone_trait)
	assert MapLookupThenInsert{}.check_expr(&context, 9) != none
	custom := fixture(.other, 'get', .clone_trait)
	assert MapLookupThenInsert{}.check_expr(&custom, 9) != none
}

fn test_impostor_conversion_and_nested_closures_are_excluded() {
	impostor := fixture(.hash_map, 'get', .other)
	assert MapLookupThenInsert{}.check_expr(&impostor, 7) == none
	context := fixture(.hash_map, 'get', .clone_trait)
	assert MapLookupThenInsert{}.check_expr(&context, 11) == none
}

fn test_aliases_sets_and_let_else() {
	context := fixture(.hash_set, 'get', .clone_trait)
	diagnostic := MapLookupThenInsert{}.check_expr(&context, 14)?
	assert diagnostic.message.contains('set lookup')
	assert diagnostic.help.contains('skips duplicates')
	assert diagnostic.note != none
	local := LetStatement{ init: 3, else_block: 13, span_start: 10, span_end: 20 }
	result := MapLookupThenInsert{}.check_local(&context, &local)?
	assert result.span_start == 10 && result.span_end == 20
}

fn test_value_preserving_conversions_resolve_trait_and_string_identity() {
	context := Context{
		definitions: [Definition{ diagnostic_trait: .to_string },
			Definition{ is_string_lang_item: true }, Definition{ diagnostic_trait: .from_trait },
			Definition{ trait_item: 0 }]
		expressions: [
			Expr{ kind: .path, type_info: TypeInfo{ value_type: .str_type } },
			Expr{ kind: .method_call, symbol: 'to_string', receiver: 0, method_definition: 3 },
			Expr{ kind: .path, function_definition: 2 },
			Expr{ kind: .call, callee: 2, arguments: [0], type_info: TypeInfo{ definition: 1 } },
			Expr{ kind: .path, type_info: TypeInfo{ value_type: .other } },
			Expr{ kind: .method_call, symbol: 'to_string', receiver: 4, method_definition: 0 },
		]
	}
	assert peel_value_preserving_conversion(&context, 1)? == 0
	assert peel_value_preserving_conversion(&context, 3)? == 0
	assert peel_value_preserving_conversion(&context, 5) == none
}

fn test_purity_rejects_side_effecting_maps_and_resolved_aliases() {
	context := Context{
		definitions: [Definition{ inherent_impl_items: [['entry']] }]
		expressions: [
			Expr{ kind: .path, symbol: 'map', type_info: TypeInfo{ definition: 0 }, side_effects: true },
			Expr{ kind: .path, symbol: 'key' },
			Expr{ kind: .method_call, symbol: 'get', receiver: 0, arguments: [1] },
			Expr{ kind: .call, symbol: 'next_key', side_effects: true },
			Expr{ kind: .call, symbol: 'next_key', side_effects: true },
			Expr{ kind: .path, symbol: 'a', immutable_alias: 3 },
			Expr{ kind: .path, symbol: 'b', immutable_alias: 4 },
		]
	}
	assert parse_lookup(&context, 2) == none
	assert keys_match(&context, 5, 6) == none
}

fn test_nested_operands_preserve_visit_order_and_skip_closures() {
	cx := Context{
		expressions: [
			Expr{ kind: .path, resolved_binding: 1 },
			Expr{ kind: .path, resolved_binding: 2 },
			Expr{ kind: .method_call, symbol: 'insert', receiver: 0, arguments: [1] },
			Expr{ kind: .closure, children: [2] },
			Expr{ kind: .method_call, symbol: 'clone', receiver: 1, method_definition: 0 },
			Expr{ kind: .method_call, symbol: 'insert', receiver: 0, arguments: [4] },
			Expr{ kind: .match_expr, scrutinee: 1, arms: [3, 5, 2] },
			Expr{ kind: .if_expr, condition: 1, then_expr: 3, else_expr: 6 },
			Expr{ kind: .call, callee: 0, arguments: [7, 2] },
			Expr{ kind: .block, children: [2, 5] },
		]
		definitions: [Definition{ diagnostic_trait: .clone_trait }]
	}
	lookup := Lookup{ map: 0, key: 1 }
	assert find_matching_insert(&cx, lookup, 3) == none
	assert find_matching_insert(&cx, lookup, 8)? == true
	assert find_matching_insert(&cx, lookup, 9)? == false
}

fn test_structural_keys_compare_control_flow_operands_and_ignore_spans() {
	cx := Context{
		expressions: [
			Expr{ kind: .path, resolved_binding: 1 },
			Expr{ kind: .path, resolved_binding: 2 },
			Expr{ kind: .if_expr, condition: 0, then_expr: 1, else_expr: 0 },
			Expr{ kind: .if_expr, condition: 1, then_expr: 1, else_expr: 0 },
			Expr{ kind: .if_expr, condition: 0, then_expr: 1, else_expr: 0, span_start: 40 },
			Expr{ kind: .match_expr, scrutinee: 0, arms: [0, 1] },
			Expr{ kind: .match_expr, scrutinee: 0, arms: [1, 0] },
			Expr{ kind: .let_expr, initializer: 0 },
			Expr{ kind: .let_expr, initializer: 1 },
		]
	}
	assert keys_match(&cx, 2, 3) == none
	assert keys_match(&cx, 2, 4)? == false
	assert keys_match(&cx, 5, 6) == none
	assert keys_match(&cx, 7, 8) == none
}

fn test_deep_matching_operands_with_duplicate_traversal_edges() {
	mut expressions := [
		Expr{ kind: .path, resolved_binding: 1 },
		Expr{ kind: .path, resolved_binding: 1 },
	]
	for _ in 0 .. 4096 {
		for _ in 0 .. 2 {
			child := expressions.len - 2
			expressions << Expr{ kind: .field, symbol: 'inner', receiver: child, children: [child] }
		}
	}
	last := expressions.len - 1
	cx := Context{ expressions: expressions }
	assert spanless_equal(&cx, last - 1, last)
	assert find_matching_insert(&cx, Lookup{ map: 0, key: 1 }, last) == none
}
