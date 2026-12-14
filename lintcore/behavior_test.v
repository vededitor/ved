// vtest vflags: -ownership
module lintcore

fn test_literal_scanner_preserves_raw_and_escaped_tokens() {
	assert extract_embedded_string_literal('SharedString::from(r##"a"#b"##)')? == 'r##"a"#b"##'
	assert extract_embedded_string_literal('b"a\\\"b".into()')? == 'b"a\\\"b"'
	assert extract_embedded_string_literal('"hi".into()')? == '"hi"'
	assert extract_embedded_string_literal('no_literal') == none
	assert extract_embedded_string_literal('r#"unterminated') == none
	assert extract_embedded_string_literal('"unterminated\\') == none
}

fn test_shared_string_lint_resolves_types_and_constructors() {
	type_info := TypeInfo{ is_adt: true, crate_name: 'gpui_shared_string', item_name: 'SharedString' }
	context := Context{
		source:      'SharedString::from("hello")'
		expressions: [Expr{ kind: .path, definition: 0 },
			Expr{ kind: .string_literal, literal: 'hello' },
			Expr{ kind: .call, type_info: type_info, callee: 0, arguments: [1], span: Span{ end: 27 } }]
		definitions: [Definition{ name: 'from', is_associated_function: true, trait_path: 'core::convert::From' }]
	}
	diagnostic := SharedStringFromStrLiteral{}.check_expr(&context, 2)?
	assert diagnostic.message.contains('copies')
	assert diagnostic.suggestion? == 'SharedString::new_static("hello")'
	assert diagnostic.machine_applicable
	assert context.expressions.len == 3
}

fn test_constructor_exclusions_and_heap_threshold() {
	context := Context{ definitions: [Definition{ name: 'new_static' },
		Definition{ name: 'new', has_impl: true, impl_type: TypeInfo{ is_adt: true, crate_name: 'other', item_name: 'SharedString' } }] }
	assert !is_interesting_shared_string_constructor(&context, 0)
	assert !is_interesting_shared_string_constructor(&context, 1)
	short := emit_shared_string(&context, Span{}, LiteralSource{ contents: 'a'.repeat(23) })
	long := emit_shared_string(&context, Span{}, LiteralSource{ contents: 'a'.repeat(24) })
	assert short.message.contains('copies')
	assert long.message.contains('heap-allocates')
	assert long.notes[0].contains('24 bytes')
}

fn test_await_visitor_ignores_nested_async_but_visits_ordinary_closures() {
	context := Context{
		expressions: [
			Expr{ kind: .closure, closure_kind: .async_block, body: 1 },
			Expr{ children: [2] },
			Expr{ kind: .closure, closure_kind: .async_block, children: [3] },
			Expr{ kind: .yield_await },
			Expr{ kind: .closure, closure_kind: .async_block, body: 5 },
			Expr{ children: [6] },
			Expr{ kind: .closure, closure_kind: .ordinary, children: [3] },
			Expr{ kind: .closure, closure_kind: .async_block, enclosing_trait_method: true, body: 1 },
		]
	}
	assert AsyncBlockWithoutAwait{}.check_expr(&context, 0) != none
	assert AsyncBlockWithoutAwait{}.check_expr(&context, 4) == none
	assert AsyncBlockWithoutAwait{}.check_expr(&context, 7) == none
	mut visitor := AwaitVisitor{}
	visitor.visit_expr(&context, 2)
	assert !visitor.found_await && visitor.async_depth == 0
	assert visitor.maybe_tcx(&context).expressions.len == 8
}

fn test_registration_exposes_local_and_external_passes() {
	mut store := LintStore{}
	register_lints(mut store)
	assert store.configuration_initialized
	assert store.lints.len == 7
	assert !store.lints[0].external
	assert store.lints[2].name == 'BLOCKING_IO_ON_FOREGROUND'
	assert !store.lints[2].external
	assert store.lints[3].external
}

fn test_await_visitor_follows_named_operands_and_closure_bodies() {
	cx := Context{
		expressions: [
			Expr{ kind: .yield_await },
			Expr{ kind: .address_of, receiver: 0 },
			Expr{ kind: .method_call, receiver: 1 },
			Expr{ kind: .closure, closure_kind: .ordinary, body: 2 },
			Expr{ kind: .call, callee: 5, arguments: [3] },
			Expr{ kind: .path },
			Expr{ kind: .closure, closure_kind: .async_block, body: 4 },
			Expr{ kind: .closure, closure_kind: .async_closure, body: 2 },
			Expr{ kind: .call, callee: 5, arguments: [7] },
			Expr{ kind: .closure, closure_kind: .async_block, body: 8 },
			Expr{ kind: .call, callee: 2 },
			Expr{ kind: .closure, closure_kind: .async_block, body: 10 },
		]
	}
	assert AsyncBlockWithoutAwait{}.check_expr(&cx, 6) == none
	assert AsyncBlockWithoutAwait{}.check_expr(&cx, 9) != none
	assert AsyncBlockWithoutAwait{}.check_expr(&cx, 11) == none
}

fn test_suggestion_escapes_invisible_unicode_only_without_original_token() {
	text := 'e\u0301\u200b\u0085λ'.to_owned()
	fallback := emit_shared_string(&Context{}, Span{}, LiteralSource{ contents: text.clone() })
	assert fallback.suggestion? == 'SharedString::new_static("e\\u{301}\\u{200b}\\u{85}λ")'
	source := 'r#"${text}"#.into()'
	span := Span{ end: source.len }
	original := emit_shared_string(&Context{ source: source.clone() }, span, LiteralSource{
		contents: text.clone()
		replace_span: span
	})
	assert original.suggestion? == 'SharedString::new_static(r#"${text}"#)'
}

fn test_debug_fallback_uses_rust_short_escapes_and_unpadded_hex() {
	text := '\0\n\r\t"\\\u0001\u007f😀'
	assert rust_debug_string(&text) == '"\\0\\n\\r\\t\\"\\\\\\u{1}\\u{7f}😀"'
}
