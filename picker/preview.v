module picker

pub fn (view &Picker) logical_scroll_top_index() !int {
	container := view.container_object()
	defer { drop_owned(container) }
	if view.snapshot().container_kind == .list {
		return (view.native(NativeCall{ op: .list_logical_scroll_top, object: container.raw() })!).offset.item_index
	}
	return (view.native(NativeCall{ op: .uniform_top_index, object: container.raw() })!).count
}

pub fn (view &Picker) preview_layout() ?PreviewLayout { return view.snapshot().preview_layout }

pub fn (view &Picker) is_auto_vertical() !bool {
	if (view.preview_layout() or { PreviewLayout.hidden }) != .right { return false }
	state := view.snapshot()
	return (view.native(NativeCall{ op: .shape_would_clamp_width, shape: state.shape, size_bounds: state.size_bounds })!).boolean
}

pub fn (view &Picker) rendered_preview_layout() !OptionalLayout {
	if view.is_auto_vertical()! { return OptionalLayout{ value: .below } }
	return OptionalLayout{ value: view.preview_layout() }
}

pub struct OptionalLayout {
pub:
	value ?PreviewLayout
}

pub fn (view &Picker) results_width() !f32 {
	state := view.snapshot()
	layout := view.rendered_preview_layout()!
	reply := view.native(NativeCall{ op: .shape_results_position, shape: state.shape, size_bounds: state.size_bounds, layout: layout.value or { PreviewLayout.hidden } })!
	return reply.position.right - reply.position.left
}

pub fn (view &Picker) toggle_preview() ! { view.toggle_preview_visible()! }

pub fn (view &Picker) toggle_preview_visible() ! {
	layout := view.preview_layout() or { PreviewLayout.hidden }
	view.set_preview_layout(if layout == .hidden {
		PreviewLayout.right
	} else {
		PreviewLayout.hidden
	})!
}

pub fn (view &Picker) set_preview_layout(layout PreviewLayout) ! {
	has_preview := view.preview_layout() != none
	// Persistence receives None even when this view has no Preview backend.
	view.native(NativeCall{
		op:     .store_preview_layout
		name:   view.delegate().name()
		layout: if has_preview {
			?PreviewLayout(layout)
		} else {
			?PreviewLayout(none)
		}
	})!
	if !has_preview { return }
	mut guard := view.owner.get().borrow_mut()
	was_hidden := guard.data.previews[0].layout == .hidden
	guard.data.previews[0].layout = layout
	default_shape := guard.data.default_shape
	drop_owned(guard)
	if was_hidden { view.update_preview()! }
	persisted := view.native(NativeCall{ op: .load_shape, name: view.delegate().name(), layout: layout }) or {
		view.log_dependency_error(err.msg())
		NativeReply{}
	}
	shape := persisted.shape or { Shape{ centered: default_shape_for_layout(default_shape, layout) } }
	mut update := view.owner.get().borrow_mut()
	update.data.shape = shape
	// The source's initial-persistence flag remains unchanged on layout toggles.
	drop_owned(update)
	view.delegate().preview_layout_changed(view, layout == .right)!
	view.notify()!
}
