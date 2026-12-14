// vtest vflags: -ownership
module lintcore

fn test_blocking_calls_require_resolved_paths_or_matching_receivers() {
	cx := Context{
		definitions: [Definition{ path: 'std::fs::read' }, Definition{ path: 'other::fs::read' },
			Definition{ path: 'std::path::Path::exists' }]
		expressions: [
			Expr{ kind: .path, definition: 0 },
			Expr{ kind: .path, definition: 1 },
			Expr{ kind: .path },
			Expr{ kind: .other, definition: 0 },
			Expr{ type_info: TypeInfo{ is_adt: true, item_name: 'Mutex' } },
			Expr{ type_info: TypeInfo{ item_name: 'Mutex' } },
		]
	}
	assert is_blocking_call(&cx, &Expr{ kind: .call, callee: 0 })
	for index in [1, 2, 3] {
		assert !is_blocking_call(&cx, &Expr{ kind: .call, callee: index })
	}
	assert is_blocking_call(&cx, &Expr{ kind: .method_call, definition: 2 })
	assert is_blocking_call(&cx, &Expr{ kind: .method_call, receiver: 4, method_name: 'lock' })
	assert !is_blocking_call(&cx, &Expr{ kind: .method_call, receiver: 4, method_name: 'read' })
	assert !is_blocking_call(&cx, &Expr{ kind: .method_call, receiver: 5, method_name: 'lock' })
	assert !is_blocking_call(&cx, &Expr{ kind: .path, definition: 0 })
}

fn test_foreground_signatures_and_boundaries() {
	for name in ['App', 'Window', 'Context'] {
		assert is_gpui_foreground_type(&TypeInfo{ is_adt: true, crate_name: 'gpui', item_name: name.clone() })
	}
	assert !is_gpui_foreground_type(&TypeInfo{ is_adt: true, crate_name: 'other', item_name: 'App' })
	assert !is_gpui_foreground_type(&TypeInfo{ is_adt: true, crate_name: 'gpui', item_name: 'AsyncApp' })
	assert !is_gpui_foreground_type(&TypeInfo{ crate_name: 'gpui', item_name: 'Window' })
	cx := Context{ definitions: [Definition{ inputs: [TypeInfo{}, TypeInfo{
		is_adt: true, crate_name: 'gpui', item_name: 'Context'
	}] }, Definition{}] }
	for kind in [ParentKind.function, .impl_function, .trait_function] {
		assert is_in_foreground_fn(&cx, &Expr{ parents: [HirParent{}, HirParent{ kind: kind, owner: 0 }] })
	}
	for kind in [ParentKind.closure, .non_function_item, .function] {
		assert !is_in_foreground_fn(&cx, &Expr{ parents: [HirParent{ kind: kind, owner: 1 },
			HirParent{ kind: .function, owner: 0 }] })
	}
}

fn test_render_trait_and_closure_boundaries() {
	cx := Context{
		definitions: [
			Definition{ name: 'render', trait_path: 'gpui::Render' },
			Definition{ name: 'render', trait_path: 'gpui::RenderOnce' },
			Definition{ name: 'render', trait_path: 'other::Render' },
			Definition{ name: 'paint', trait_path: 'gpui::Render' },
		]
		expressions: [
			Expr{ type_info: TypeInfo{ is_adt: true, item_name: 'Command' } },
			Expr{ kind: .method_call, receiver: 0, method_name: 'output', parents: [HirParent{ kind: .impl_function, owner: 0 }] },
			Expr{ kind: .method_call, receiver: 0, method_name: 'output', parents: [HirParent{ kind: .closure }, HirParent{ kind: .impl_function, owner: 0 }] },
		]
	}
	for i in 0 .. 4 {
		assert is_directly_in_render_method(&cx, &Expr{ parents: [HirParent{ kind: .impl_function, owner: i }] }) == (i < 2)
	}
	assert BlockingIoOnForeground{}.check_expr(&cx, 1) != none
	assert BlockingIoOnForeground{}.check_expr(&cx, 2) == none
}

fn test_blocking_io_diagnostic_uses_call_span_and_skips_expansions() {
	cx := Context{
		definitions: [Definition{ path: 'std::thread::sleep' }, Definition{
			inputs: [TypeInfo{ is_adt: true, crate_name: 'gpui', item_name: 'App' }]
		}]
		expressions: [
			Expr{ kind: .path, definition: 0 },
			Expr{ kind: .call, callee: 0, span: Span{ start: 4, end: 22 }, parents: [HirParent{ kind: .function, owner: 1 }] },
			Expr{ kind: .call, callee: 0, span: Span{ from_expansion: true }, parents: [HirParent{ kind: .function, owner: 1 }] },
			Expr{ kind: .call, callee: 0 },
		]
	}
	pass := BlockingIoOnForeground{}
	diagnostic := pass.check_expr(&cx, 1)?
	assert diagnostic.lint == 'BLOCKING_IO_ON_FOREGROUND'
	assert diagnostic.message == 'blocking IO call on the GPUI foreground thread'
	assert diagnostic.span == Span{ start: 4, end: 22 }
	assert pass.check_expr(&cx, 2) == none
	assert pass.check_expr(&cx, 3) == none
}
