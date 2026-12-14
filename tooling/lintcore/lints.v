// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of tooling/lints/src/lib.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module lintcore

import strings

pub const smol_str_inline_cap = 23

// The rustc adapter supplies resolved type and definition identities. Expression
// identifiers index this owned arena; analysis borrows it for its entire call.
pub enum ExprKind {
	other
	path
	call
	method_call
	address_of
	string_literal
	closure
	yield_await
}

pub enum ClosureKind {
	ordinary
	async_block
	async_function
	async_closure
}

pub struct Span {
pub:
	start          int
	end            int
	from_expansion bool
}

// ADT identity after peeling references.
pub struct TypeInfo {
pub:
	is_adt     bool
	crate_name string
	item_name  string
}

pub struct Definition {
pub:
	name                   string
	path                   string
	inputs                 []TypeInfo
	is_function            bool
	is_associated_function bool
	has_impl               bool
	impl_type              TypeInfo
	trait_path             string
}

pub enum ParentKind {
	other
	closure
	function
	impl_function
	trait_function
	non_function_item
}

pub struct HirParent {
pub:
	kind  ParentKind
	owner int = -1 // index into Context.definitions for functions
}

pub struct Expr {
pub:
	kind                   ExprKind
	span                   Span
	type_info              TypeInfo
	callee                 int = -1
	receiver               int = -1
	arguments              []int
	children               []int
	method_name            string
	literal                string
	definition             ?int
	parents                []HirParent // nearest first
	closure_kind           ClosureKind
	enclosing_trait_method bool
	body                   int = -1
}

pub struct Context {
pub:
	expressions []Expr
	definitions []Definition
	source      string
}

pub struct LintRegistration {
pub:
	name     string
	pass     string
	external bool
}

pub struct LintStore {
pub mut:
	configuration_initialized bool
	lints                     []LintRegistration
}

// The rustc/dylint host supplies the remaining external passes.
pub fn register_lints(mut store LintStore) {
	store.configuration_initialized = true
	names := ['SHARED_STRING_FROM_STR_LITERAL', 'ASYNC_BLOCK_WITHOUT_AWAIT', 'BLOCKING_IO_ON_FOREGROUND',
		'ENTITY_UPDATE_IN_RENDER', 'MAP_LOOKUP_THEN_INSERT', 'NOTIFY_IN_RENDER',
		'OWNED_STRING_INTO_SHARED']
	passes := ['SharedStringFromStrLiteral', 'AsyncBlockWithoutAwait', 'BlockingIoOnForeground',
		'EntityUpdateInRender', 'MapLookupThenInsert', 'NotifyInRender', 'OwnedStringIntoShared']
	for i, name in names {
		store.lints << LintRegistration{ name: name.clone(), pass: passes[i].clone(), external: i >= 3 }
	}
}

pub struct LiteralSource {
pub:
	contents     string
	replace_span Span
}

pub struct Diagnostic {
pub:
	lint               string
	span               Span
	message            string
	notes              []string
	help               string
	suggestion         ?string
	replace_span       ?Span
	machine_applicable bool
}

pub struct SharedStringFromStrLiteral {}

pub fn (_ SharedStringFromStrLiteral) check_expr(cx &Context, id int) ?Diagnostic {
	expr := &cx.expressions[id]
	// Do not descend into macro-expanded code: we'd be suggesting edits to
	// spans the user cannot actually touch.
	if expr.span.from_expansion || !is_shared_string(&expr.type_info) { return none }
	literal := extract_literal_source(cx, id)?
	return emit_shared_string(cx, expr.span, literal)
}

pub fn extract_literal_source(cx &Context, id int) ?LiteralSource {
	expr := &cx.expressions[id]
	match expr.kind {
		.call {
			if expr.arguments.len != 1 { return none }
			definition := call_def_id(cx, expr.callee)?
			if !is_interesting_shared_string_constructor(cx, definition) { return none }
			return LiteralSource{ contents: str_literal_contents(cx, expr.arguments[0])?, replace_span: expr.span }
		}
		.method_call {
			if expr.method_name != 'into' || expr.arguments.len != 0 { return none }
			return LiteralSource{ contents: str_literal_contents(cx, expr.receiver)?, replace_span: expr.span }
		}
		else { return none }
	}
}

pub fn str_literal_contents(cx &Context, id int) ?string {
	expr := &cx.expressions[id]
	inner_id := if expr.kind == .address_of { expr.receiver } else { id }
	inner := &cx.expressions[inner_id]
	if inner.kind != .string_literal { return none }
	return inner.literal.clone()
}

pub fn call_def_id(cx &Context, id int) ?int {
	expr := &cx.expressions[id]
	if expr.kind != .path { return none }
	definition := expr.definition?
	item := &cx.definitions[definition]
	if item.is_function || item.is_associated_function { return definition }
	return none
}

pub fn is_interesting_shared_string_constructor(cx &Context, id int) bool {
	item := &cx.definitions[id]
	if item.name == 'new_static' || item.name !in ['from', 'new'] { return false }
	if item.has_impl { return is_shared_string(&item.impl_type) }
	if item.trait_path.len > 0 {
		return item.trait_path in ['core::convert::From', 'std::convert::From']
	}
	return false
}

pub fn is_shared_string(ty &TypeInfo) bool {
	return ty.is_adt && ty.crate_name == 'gpui_shared_string' && ty.item_name == 'SharedString'
}

pub fn emit_shared_string(cx &Context, call_span Span, literal LiteralSource) Diagnostic {
	byte_len := literal.contents.len
	over_inline := byte_len > smol_str_inline_cap
	// Preserve original raw-string syntax and escapes when the source is available.
	span := literal.replace_span
	replacement_lit := source_token(cx, span) or { rust_debug_string(&literal.contents) }
	mut notes := []string{}
	if over_inline {
		notes << "the literal is ${byte_len} bytes, which exceeds `SmolStr`'s ${smol_str_inline_cap}-byte inline capacity, so `SmolStr::from` allocates an `Arc<str>` here"
	} else {
		notes << 'the literal is ${byte_len} bytes (≤ ${smol_str_inline_cap}) so it stays inline, but the copy is still avoidable'
	}
	notes << "`SharedString::new_static` stores the `'static` pointer directly and performs no allocation or copy"
	return Diagnostic{
		lint:               'SHARED_STRING_FROM_STR_LITERAL'.to_owned()
		span:               call_span
		message:            if over_inline {
			'this `SharedString` construction heap-allocates on every call'.to_owned()
		} else {
			'this `SharedString` construction copies the literal on every call'.to_owned()
		}
		notes:              notes
		help:               'use the zero-cost static constructor'.to_owned()
		suggestion:         'SharedString::new_static(${replacement_lit})'
		replace_span:       span
		machine_applicable: true
	}
}

fn source_token(cx &Context, span Span) ?string {
	if span.start < 0 || span.end <= span.start || span.end > cx.source.len { return none }
	return extract_embedded_string_literal(cx.source[span.start..span.end])
}

pub fn extract_embedded_string_literal(snippet string) ?string {
	mut i := 0
	for i < snippet.len {
		raw_start := i
		mut j := i
		if j < snippet.len && snippet[j] == `b` { j++ }
		if j < snippet.len && snippet[j] == `r` {
			mut hashes := 0
			mut k := j + 1
			for k < snippet.len && snippet[k] == `#` {
				hashes++
				k++
			}
			if k < snippet.len && snippet[k] == `"` {
				mut m := k + 1
				for m < snippet.len {
					if snippet[m] == `"` {
						mut close_hashes := 0
						mut n := m + 1
						for close_hashes < hashes && n < snippet.len && snippet[n] == `#` {
							close_hashes++
							n++
						}
						if close_hashes == hashes { return snippet[raw_start..n] }
					}
					m++
				}
				return none
			}
		}
		j = i
		if j < snippet.len && snippet[j] == `b` { j++ }
		if j < snippet.len && snippet[j] == `"` {
			mut m := j + 1
			for m < snippet.len {
				if snippet[m] == `\\` {
					m += 2
					continue
				}
				if snippet[m] == `"` { return snippet[raw_start..m + 1] }
				m++
			}
			return none
		}
		i++
	}
	return none
}

pub struct AsyncBlockWithoutAwait {}

pub fn (_ AsyncBlockWithoutAwait) check_expr(cx &Context, id int) ?Diagnostic {
	expr := &cx.expressions[id]
	if expr.span.from_expansion || expr.kind != .closure || expr.closure_kind != .async_block || expr.enclosing_trait_method {
		return none
	}
	mut visitor := AwaitVisitor{}
	// Rust starts with walk_expr rather than visit_expr at the body's root.
	visitor.walk_expr(cx, expr.body)
	if !visitor.found_await {
		return Diagnostic{
			lint:    'ASYNC_BLOCK_WITHOUT_AWAIT'.to_owned()
			span:    expr.span
			message: 'this `async` block contains no `.await`'.to_owned()
			help:    'consider removing the `async` block or adding the missing `.await`'.to_owned()
		}
	}
	return none
}

pub struct AwaitVisitor {
pub mut:
	found_await bool
	async_depth int
}

// The borrowed context corresponds to the rustc context returned by maybe_tcx.
pub fn (_ &AwaitVisitor) maybe_tcx(cx &Context) &Context { return cx }

pub fn (mut visitor AwaitVisitor) visit_expr(cx &Context, id int) {
	expr := &cx.expressions[id]
	if expr.kind == .yield_await && visitor.async_depth == 0 {
		visitor.found_await = true
		return
	}
	is_nested_async := expr.kind == .closure && expr.closure_kind != .ordinary
	if is_nested_async { visitor.async_depth++ }
	visitor.walk_expr(cx, id)
	if is_nested_async { visitor.async_depth-- }
}

// A complete child list takes precedence over the named HIR operands.
fn (mut visitor AwaitVisitor) walk_expr(cx &Context, id int) {
	expr := &cx.expressions[id]
	if expr.children.len > 0 {
		for child in expr.children { visitor.visit_expr(cx, child) }
		return
	}
	match expr.kind {
		.closure {
			if expr.body >= 0 { visitor.visit_expr(cx, expr.body) }
		}
		.call, .method_call, .address_of {
			if expr.callee >= 0 { visitor.visit_expr(cx, expr.callee) }
			if expr.receiver >= 0 { visitor.visit_expr(cx, expr.receiver) }
			for argument in expr.arguments { visitor.visit_expr(cx, argument) }
		}
		else {}
	}
}

fn rust_debug_string(text &string) string {
	mut result := strings.new_builder(text.len + 2)
	result.write_u8(`"`)
	for ch in text.runes_iterator() {
		match ch {
			`\\` { result.write_string('\\\\') }
			`"` { result.write_string('\\"') }
			`\n` { result.write_string('\\n') }
			`\r` { result.write_string('\\r') }
			`\t` { result.write_string('\\t') }
			0 { result.write_string('\\0') }
			else {
				if rust_debug_needs_escape(u32(ch)) {
					result.write_string('\\u{${u32(ch).hex()}}')
				} else {
					result.write_rune(ch)
				}
			}
		}
	}
	result.write_u8(`"`)
	return result.str()
}
