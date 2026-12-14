module picker

import sync.arc

pub struct Config {
pub:
	container        ContainerKind = .uniform_list
	head             HeadKind      = .editor
	preview_backends []Object
	query_editors    []Object
}

pub fn uniform_list(delegate Delegate, backend Backend) !Picker {
	return new_picker(delegate, backend, Config{})
}

pub fn uniform_list_with_preview(delegate Delegate, backend Backend, preview_backend Object) !Picker {
	return new_picker(delegate, backend, Config{ preview_backends: [preview_backend] })
}

pub fn list_with_preview(delegate Delegate, backend Backend, preview_backend Object) !Picker {
	return new_picker(delegate, backend, Config{ container: .list, preview_backends: [preview_backend] })
}

pub fn list_with_preview_and_query_editor(delegate Delegate, backend Backend, preview_backend Object, editor Object) !Picker {
	return new_picker(delegate, backend, Config{ container: .list, preview_backends: [preview_backend], query_editors: [editor] })
}

pub fn nonsearchable_uniform_list(delegate Delegate, backend Backend) !Picker {
	return new_picker(delegate, backend, Config{ head: .empty })
}

pub fn nonsearchable_list(delegate Delegate, backend Backend) !Picker {
	return new_picker(delegate, backend, Config{ container: .list, head: .empty })
}

pub fn list(delegate Delegate, backend Backend) !Picker {
	return new_picker(delegate, backend, Config{ container: .list })
}

pub fn new_picker(delegate Delegate, backend Backend, config Config) !Picker {
	if delegate.name_value.len == 0 {
		return error('picker delegate name is required for persistence')
	}
	if config.preview_backends.len > 1 || config.query_editors.len > 1 {
		return error('picker requires at most one preview backend and query editor')
	}
	owner := arc.new(PickerCell{ delegate: delegate, tracks: new_bounds_tracker(), backend: Environment{ owner: arc.new(backend) } })
	{
		mut cell := unsafe { owner.get() }
		cell.mutex.value.init()
		cell.mutex.initialized = true
	}
	view := Picker{ owner: owner }
	defer { drop_owned(view) }
	mut head := Head{ kind: config.head }
	if config.head == .editor {
		placeholder := view.delegate().placeholder_text(&view)!
		op := if config.query_editors.len > 0 {
			NativeOp.with_editor_head
		} else {
			NativeOp.new_editor_head
		}
		editor_id := if config.query_editors.len > 0 {
			config.query_editors[0].raw()
		} else {
			u64(0)
		}
		created_head := view.object(NativeCall{ op: op, object: editor_id, text: placeholder.text(), objects: config.query_editors.clone() }) or {
			drop_owned(placeholder)
			return err
		}
		drop_owned(placeholder)
		head.objects << created_head
	} else {
		head.objects << view.object(NativeCall{ op: .new_empty_head })!
	}
	container := view.create_element_container(config.container)!
	menu := view.object(NativeCall{ op: .new_actions_menu })!
	has_preview := config.preview_backends.len > 0
	mut layout := PreviewLayout.hidden
	if has_preview {
		reply := view.native(NativeCall{ op: .load_preview_layout, name: view.delegate().name() }) or {
			view.log_dependency_error(err.msg())
			NativeReply{}
		}
		layout = reply.layout or { PreviewLayout.hidden }
	}
	layout_option := if has_preview { ?PreviewLayout(layout) } else { ?PreviewLayout(none) }
	persisted := view.native(NativeCall{ op: .load_shape, name: view.delegate().name(), layout: layout_option }) or {
		view.log_dependency_error(err.msg())
		NativeReply{}
	}
	default_shape := Centered{ width: rems(default_modal_width), height: rems(default_modal_max_height) }
	mut bounds := (view.native(NativeCall{ op: .size_bounds_default })!).size_bounds
	if !has_preview {
		if width := default_shape.width.as_rems() {
			bounds.min_results = Size{ width: width, height: bounds.min_results.height }
		}
	}
	mut shape := Shape{ centered: default_shape_for_layout(default_shape, layout) }
	mut loaded := false
	if persisted_shape := persisted.shape {
		shape = persisted_shape
		loaded = true
	}
	mut previews := []Preview{}
	if has_preview {
		previews << Preview{ layout: layout, backend: config.preview_backends[0].clone() }
	}
	mut guard := view.owner.get().borrow_mut()
	guard.data.head = head
	guard.data.container = container
	guard.data.previews = previews
	guard.data.actions_menu = [menu]
	guard.data.default_shape = default_shape
	guard.data.size_bounds = bounds
	guard.data.shape = shape
	guard.data.shape_loaded_from_persistence = loaded
	guard.data.presentation = Presentation{ kind: .modal, resizable: has_preview }
	drop_owned(guard)
	view.delegate().preview_layout_changed(&view, layout == .right)!
	focus := view.focus_handle()!
	defer { drop_owned(focus) }
	view.native(NativeCall{ op: .register_reopenable, object: focus.raw() })!
	head_owner := view.head_object()
	defer { drop_owned(head_owner) }
	env := &view.owner.get().backend
	env.owner.get().bind_head(&env.owner.get().resource, head_owner.raw(), HeadListener{ view: view.downgrade() })!
	view.update_matches('')!
	view.delegate().finalize_update_matches(&view, '', 4)!
	return view.clone()
}

fn (view &Picker) create_element_container(kind ContainerKind) !Container {
	if kind == .uniform_list {
		return Container{ kind: kind, objects: [view.object(NativeCall{ op: .new_uniform_scroll })!] }
	}
	// ListState::new(0, ListAlignment::Top, px(1000.0)). Top is the
	// explicit start alignment of the typed list-state adapter.
	return Container{ kind: kind, objects: [view.object(NativeCall{ op: .new_list_state, count: 0, scalar: 1000 })!] }
}

pub fn (view &Picker) focus_handle() !Object {
	head := view.head_object()
	defer { drop_owned(head) }
	return view.object(NativeCall{ op: .head_focus_handle, object: head.raw(), flag: view.snapshot().head_kind == .editor })
}

pub fn (view &Picker) focus() ! {
	focus := view.focus_handle()!
	defer { drop_owned(focus) }
	view.native(NativeCall{ op: .focus, object: focus.raw() })!
}

pub fn (view Picker) initial_width(width RelativeSize) Picker {
	live := view.live_shape_uses_hidden_default()
	mut guard := view.owner.get().borrow_mut()
	guard.data.default_shape.width = width
	if live && guard.data.shape.kind == .horizontally_centered {
		guard.data.shape.centered.width = width
	}
	if guard.data.previews.len == 0 {
		if rem_width := width.as_rems() {
			guard.data.size_bounds.min_results = Size{ width: rem_width, height: guard.data.size_bounds.min_results.height }
		}
	}
	drop_owned(guard)
	return view
}

pub fn (view Picker) max_height(height RelativeSize) Picker {
	live := view.live_shape_uses_hidden_default()
	mut guard := view.owner.get().borrow_mut()
	guard.data.default_shape.height = height
	if live && guard.data.shape.kind == .horizontally_centered {
		guard.data.shape.centered.height = height
	}
	drop_owned(guard)
	return view
}

pub fn (view &Picker) live_shape_uses_hidden_default() bool {
	state := view.snapshot()
	return !state.shape_loaded_from_persistence && (state.preview_layout or { PreviewLayout.hidden }) == .hidden
}

pub fn (view &Picker) fill_height() bool {
	if layout := view.preview_layout() { return layout != .hidden }
	return false
}

pub fn (view Picker) show_scrollbar(show bool) Picker {
	mut guard := view.owner.get().borrow_mut()
	guard.data.show_scrollbar = show
	drop_owned(guard)
	return view
}

pub fn (view Picker) reopenable(reopenable bool) !Picker {
	mut guard := view.owner.get().borrow_mut()
	if guard.data.reopenable == reopenable {
		drop_owned(guard)
		return view
	}
	guard.data.reopenable = reopenable
	drop_owned(guard)
	focus := view.focus_handle()!
	defer { drop_owned(focus) }
	view.native(NativeCall{
		op:     if reopenable {
			NativeOp.register_reopenable
		} else {
			NativeOp.deregister_reopenable
		}
		object: focus.raw()
	})!
	return view
}

pub fn (view Picker) embedded() Picker {
	mut guard := view.owner.get().borrow_mut()
	guard.data.presentation = Presentation{ kind: .embedded }
	drop_owned(guard)
	return view
}

pub fn (view Picker) popover() Picker {
	view.set_popover()
	return view
}

pub fn (view &Picker) set_popover() {
	mut guard := view.owner.get().borrow_mut()
	guard.data.presentation = Presentation{ kind: .popover }
	drop_owned(guard)
}

pub fn (view Picker) resizable(value bool) Picker {
	mut guard := view.owner.get().borrow_mut()
	if guard.data.presentation.kind == .modal {
		guard.data.presentation = Presentation{ kind: .modal, resizable: value }
	}
	drop_owned(guard)
	return view
}

pub fn (view &Picker) draws_own_container() bool {
	return view.snapshot().presentation.kind != .embedded
}

pub fn (view &Picker) is_resizable() bool {
	presentation := view.snapshot().presentation
	return presentation.kind == .modal && presentation.resizable
}

pub fn (view Picker) list_measure_all() !Picker {
	if view.snapshot().container_kind == .list {
		container := view.container_object()
		defer { drop_owned(container) }
		view.native(NativeCall{ op: .list_measure_all, object: container.raw() })!
	}
	return view
}
