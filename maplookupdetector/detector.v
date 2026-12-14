// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of tooling/lints/src/map_lookup_then_insert.rs.
module maplookupdetector

pub enum ExprKind {
	atom
	method_call
	call
	address_of
	deref
	let_expr
	if_expr
	match_expr
	closure
	block
	path
	field
	index
	other
}

pub enum StandardCollection {
	other
	hash_map
	btree_map
	hash_set
	btree_set
}

pub enum ValueType {
	other
	string_type
	str_type
	slice_type
}

pub enum DiagnosticTrait {
	other
	clone_trait
	to_owned
	to_string
	from_trait
}

pub struct TypeInfo {
pub:
	definition int = -1
	value_type ValueType
}

pub struct Definition {
pub:
	collection          StandardCollection
	inherent_impl_items [][]string
	trait_item          int = -1
	diagnostic_trait    DiagnosticTrait
	impl_is_slice       bool
	is_string_lang_item bool
}

pub struct Expr {
pub:
	kind                ExprKind
	symbol              string
	resolved_binding    int = -1
	method_definition   int = -1
	function_definition int = -1
	type_info           TypeInfo
	receiver            int = -1
	callee              int = -1
	arguments           []int
	children            []int
	condition           int = -1
	then_expr           int = -1
	else_expr           int = -1
	scrutinee           int = -1
	arms                []int
	match_is_normal     bool = true
	initializer         int  = -1
	immutable_alias     int  = -1
	side_effects        bool
	from_expansion      bool
	span_start          int
	span_end            int
}

pub struct Context {
pub:
	expressions []Expr
	definitions []Definition
}

// Indices are copyable handles into a borrowed immutable HIR arena. They never
// retain a pointer to the arena and are used with that same arena by this pass.
pub struct Conversion {
pub mut:
	value bool
}

pub struct Lookup {
pub:
	map int
	key int
}

pub struct LetStatement {
pub:
	init           ?int
	else_block     ?int
	from_expansion bool
	span_start     int
	span_end       int
}

pub struct Diagnostic {
pub:
	span_start int
	span_end   int
	message    string
	help       string
	note       ?string
}

pub struct MapLookupThenInsert {}

pub fn (_ MapLookupThenInsert) check_expr(cx &Context, id int) ?Diagnostic {
	expr := &cx.expressions[id]
	if expr.from_expansion { return none }
	match expr.kind {
		.if_expr {
			lookup := lookup_from_condition(cx, expr.condition)?
			if converted := find_matching_insert(cx, lookup, expr.then_expr) {
				return emit_lint(cx, expr.span_start, expr.span_end, lookup, converted)
			}
			if expr.else_expr >= 0 {
				if converted := find_matching_insert(cx, lookup, expr.else_expr) {
					return emit_lint(cx, expr.span_start, expr.span_end, lookup, converted)
				}
			}
		}
		.match_expr {
			if !expr.match_is_normal { return none }
			lookup := parse_lookup(cx, expr.scrutinee)?
			for arm in expr.arms {
				if converted := find_matching_insert(cx, lookup, arm) {
					return emit_lint(cx, expr.span_start, expr.span_end, lookup, converted)
				}
			}
		}
		else {}
	}
	return none
}

pub fn (_ MapLookupThenInsert) check_local(cx &Context, local &LetStatement) ?Diagnostic {
	if local.from_expansion { return none }
	init := local.init?
	else_block := local.else_block?
	lookup := parse_lookup(cx, init)?
	converted := find_matching_insert(cx, lookup, else_block)?
	return emit_lint(cx, local.span_start, local.span_end, lookup, converted)
}

pub fn lookup_from_condition(cx &Context, id int) ?Lookup {
	expr := &cx.expressions[id]
	if expr.kind == .let_expr { return parse_lookup(cx, expr.initializer) }
	if expr.kind == .method_call && expr.arguments.len == 0 && expr.symbol in [
		'is_some',
		'is_none',
	] && !clippy_covers_get_then_check(cx, expr.receiver) {
		return parse_lookup(cx, expr.receiver)
	}
	return none
}

pub fn parse_lookup(cx &Context, id int) ?Lookup {
	mut expression_id := id
	outer := &cx.expressions[id]
	if outer.kind == .method_call && outer.arguments.len == 0 && outer.symbol in [
		'copied',
		'cloned',
	] {
		expression_id = outer.receiver
	}
	expr := &cx.expressions[expression_id]
	if expr.kind != .method_call || expr.arguments.len != 1 || expr.symbol !in ['get', 'get_mut',
		'get_key_value'] {
		return none
	}
	map_expr := &cx.expressions[expr.receiver]
	definition := map_expr.type_info.definition
	if definition < 0 || (!is_std_set(cx, definition) && !has_inherent_entry_method(cx, definition)) {
		return none
	}
	// The purity check runs on the peeled key so that borrows and
	// value-preserving conversions do not count as side effects.
	mut converted := Conversion{}
	key := peel_key_expr(cx, expr.arguments[0], mut converted)
	if map_expr.side_effects || cx.expressions[key].side_effects { return none }
	return Lookup{ map: expr.receiver, key: expr.arguments[0] }
}

pub fn find_matching_insert(cx &Context, lookup Lookup, id int) ?bool {
	mut pending := [id]
	for pending.len > 0 {
		current := pending.pop()
		expr := &cx.expressions[current]
		if expr.kind == .closure { continue }
		if insert := parse_insert(cx, current) {
			if spanless_equal(cx, lookup.map, insert.map) {
				if converted := keys_match(cx, lookup.key, insert.key) { return converted }
			}
		}
		// Push in reverse so the first matching expression determines the note.
		if expr.children.len > 0 {
			push_reversed(mut pending, &expr.children)
			continue
		}
		// Compact snapshots may only have the kind-specific HIR operands.
		match expr.kind {
			.if_expr {
				if expr.else_expr >= 0 { pending << expr.else_expr }
				if expr.then_expr >= 0 { pending << expr.then_expr }
				if expr.condition >= 0 { pending << expr.condition }
			}
			.match_expr {
				push_reversed(mut pending, &expr.arms)
				if expr.scrutinee >= 0 { pending << expr.scrutinee }
			}
			.let_expr {
				if expr.initializer >= 0 { pending << expr.initializer }
			}
			else {
				push_reversed(mut pending, &expr.arguments)
				if expr.callee >= 0 { pending << expr.callee }
				if expr.receiver >= 0 { pending << expr.receiver }
			}
		}
	}
	return none
}

fn push_reversed(mut pending []int, operands &[]int) {
	for i := operands.len - 1; i >= 0; i-- {
		pending << operands[i]
	}
}

pub fn parse_insert(cx &Context, id int) ?Lookup {
	expr := &cx.expressions[id]
	// Maps insert `(key, value)`; sets insert only the value.
	if expr.kind != .method_call || expr.symbol != 'insert' || expr.arguments.len !in [
		1,
		2,
	] {
		return none
	}
	return Lookup{ map: expr.receiver, key: expr.arguments[0] }
}

pub fn keys_match(cx &Context, first int, second int) ?bool {
	mut converted := Conversion{}
	left := peel_key_expr(cx, first, mut converted)
	right := peel_key_expr(cx, second, mut converted)
	if spanless_equal(cx, left, right) { return converted.value }
	resolved_left := resolve_local_aliases(cx, left, mut converted)
	resolved_right := resolve_local_aliases(cx, right, mut converted)
	if !cx.expressions[resolved_left].side_effects && !cx.expressions[resolved_right].side_effects && spanless_equal(cx, resolved_left, resolved_right) {
		return converted.value
	}
	return none
}

pub fn resolve_local_aliases(cx &Context, id int, mut converted Conversion) int {
	mut current := id
	for {
		resolved := cx.expressions[current].immutable_alias
		if resolved < 0 || resolved == current { return current }
		current = peel_key_expr(cx, resolved, mut converted)
	}
	return current
}

pub fn peel_key_expr(cx &Context, id int, mut converted Conversion) int {
	mut current := id
	for {
		expr := &cx.expressions[current]
		if expr.kind in [.address_of, .deref] {
			current = expr.receiver
			continue
		}
		if inner := peel_value_preserving_conversion(cx, current) {
			converted.value = true
			current = inner
		} else {
			return current
		}
	}
	return current
}

pub fn peel_value_preserving_conversion(cx &Context, id int) ?int {
	expr := &cx.expressions[id]
	if expr.kind == .method_call && expr.arguments.len == 0 && expr.method_definition >= 0 {
		method := expr.method_definition
		preserves := match expr.symbol {
			'clone' { is_assoc_of_diag_trait(cx, method, .clone_trait) }
			'to_owned' { is_assoc_of_diag_trait(cx, method, .to_owned) }
			'to_string' {
				is_assoc_of_diag_trait(cx, method, .to_string) && (cx.expressions[expr.receiver].type_info.value_type == .str_type || is_string(cx, cx.expressions[expr.receiver].type_info))
			}
			'to_vec' { cx.definitions[method].impl_is_slice }
			else { false }
		}
		if preserves { return expr.receiver }
	} else if expr.kind == .call && expr.arguments.len == 1 {
		callee := &cx.expressions[expr.callee]
		if callee.kind != .path || callee.function_definition < 0 { return none }
		function := callee.function_definition
		argument := expr.arguments[0]
		preserves := is_assoc_of_diag_trait(cx, function, .clone_trait) || is_assoc_of_diag_trait(cx, function, .to_owned) || (is_assoc_of_diag_trait(cx, function, .from_trait) && is_string(cx, expr.type_info) && cx.expressions[argument].type_info.value_type == .str_type)
		if preserves { return argument }
	}
	return none
}

pub fn is_assoc_of_diag_trait(cx &Context, id int, trait_name DiagnosticTrait) bool {
	trait_item := cx.definitions[id].trait_item
	item := if trait_item >= 0 { trait_item } else { id }
	return cx.definitions[item].diagnostic_trait == trait_name
}

pub fn is_string(cx &Context, ty TypeInfo) bool {
	return ty.definition >= 0 && cx.definitions[ty.definition].is_string_lang_item
}

pub fn clippy_covers_get_then_check(cx &Context, id int) bool {
	expr := &cx.expressions[id]
	if expr.kind != .method_call || expr.arguments.len != 1 || expr.symbol != 'get' { return false }
	definition := cx.expressions[expr.receiver].type_info.definition
	return definition >= 0 && cx.definitions[definition].collection in [.hash_map, .btree_map,
		.hash_set, .btree_set]
}

pub fn is_std_set(cx &Context, definition int) bool {
	return cx.definitions[definition].collection in [.hash_set, .btree_set]
}

pub fn has_inherent_entry_method(cx &Context, definition int) bool {
	for items in cx.definitions[definition].inherent_impl_items {
		if 'entry' in items { return true }
	}
	return false
}

pub fn emit_lint(cx &Context, start int, end int, lookup Lookup, converted bool) Diagnostic {
	definition := cx.expressions[lookup.map].type_info.definition
	is_set := definition >= 0 && is_std_set(cx, definition)
	return Diagnostic{
		span_start: start
		span_end:   end
		message:    if is_set {
			'this set lookup and insertion search for the same value twice'.to_owned()
		} else {
			'this map lookup and insertion search for the same key twice'.to_owned()
		}
		help:       if is_set {
			'`insert` alone searches once, skips duplicates, and returns `false` when the value was already present'.to_owned()
		} else {
			'to search the map only once, use the entry API: https://doc.rust-lang.org/std/collections/hash_map/enum.Entry.html'.to_owned()
		}
		note:       if converted {
			?string('the inserted key is an owned copy of the looked-up key; a rewrite that passes the key by value up front would make that copy on hits as well as misses'.to_owned())
		} else {
			none
		}
	}
}

struct ExprPair {
	left  int
	right int
}

// Compare normalized operands by structure, ignoring spans. A host can include
// the same operand in both a named slot and children, so visit each pair once.
pub fn spanless_equal(cx &Context, left int, right int) bool {
	if left == right { return true }
	mut pending := [ExprPair{left, right}]
	mut seen := map[u64]bool{}
	for pending.len > 0 {
		pair := pending.pop()
		if pair.left == pair.right { continue }
		if pair.left < 0 || pair.right < 0 { return false }
		key := (u64(pair.left) << 32) | u64(pair.right)
		if key in seen { continue }
		seen[key] = true
		a := &cx.expressions[pair.left]
		b := &cx.expressions[pair.right]
		if a.kind != b.kind || a.symbol != b.symbol || a.resolved_binding != b.resolved_binding
			|| a.method_definition != b.method_definition || a.function_definition != b.function_definition
			|| a.arguments.len != b.arguments.len || a.children.len != b.children.len
			|| a.arms.len != b.arms.len || a.match_is_normal != b.match_is_normal {
			return false
		}
		if a.receiver != b.receiver { pending << ExprPair{a.receiver, b.receiver} }
		if a.callee != b.callee { pending << ExprPair{a.callee, b.callee} }
		if a.condition != b.condition { pending << ExprPair{a.condition, b.condition} }
		if a.then_expr != b.then_expr { pending << ExprPair{a.then_expr, b.then_expr} }
		if a.else_expr != b.else_expr { pending << ExprPair{a.else_expr, b.else_expr} }
		if a.scrutinee != b.scrutinee { pending << ExprPair{a.scrutinee, b.scrutinee} }
		if a.initializer != b.initializer { pending << ExprPair{a.initializer, b.initializer} }
		for i, arm in a.arms { pending << ExprPair{arm, b.arms[i]} }
		for i, argument in a.arguments { pending << ExprPair{argument, b.arguments[i]} }
		for i, child in a.children { pending << ExprPair{child, b.children[i]} }
	}
	return true
}
