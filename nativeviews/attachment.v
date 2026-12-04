module nativeviews

import sync.arc

fn required_object(reply NativeReply) !arc.Arc[nativeviews.NativeObject] {
	defer { drop_owned(reply) }
	return reply.object_owner() or { return error('nativeviews native operation did not return its retained object') }
}

pub fn attach(window &WindowRef, id u64, view u64) !OptionalAttachment {
	retained := window.call(NativeCall{ op: .retain_object, target: view })!
	defer { drop_owned(retained) }
	owner := retained.object_owner() or { return OptionalAttachment{} }
	guard := window.state.get().borrow_mut()
	gpui := guard.data.native_view.get().id()
	drop_owned(guard)
	class := container_class(&window.runtime)!
	container := required_object(window.call(NativeCall{ op: .new_container, target: class })!)!
	_ := window.call(NativeCall{ op: .set_clips_to_bounds, target: container.get().id(), boolean: true })!
	_ := window.call(NativeCall{ op: .set_hidden, target: container.get().id(), boolean: true })!
	_ := window.call(NativeCall{ op: .add_subview, target: container.get().id(), other: owner.get().id() })!
	content := window.call(NativeCall{ op: .superview, target: gpui })!
	_ := window.call(NativeCall{ op: .add_subview_below, target: content.raw_object, other: gpui, ordered: [container.get().id()] })!
	{
		mut attach_guard := window.state.get().borrow_mut()
		attach_guard.data.native_views.views << AttachedView{ id: id, view: owner, container: container }
		drop_owned(attach_guard)
	}
	return OptionalAttachment{ value: Attachment{ window: window.downgrade(), id: id } }
}

@[markused]
fn (mut attachment Attachment) drop() {
	if attachment.released { return }
	attachment.released = true
	window := attachment.window.upgrade() or {
		attachment.window.drop()
		return
	}
	defer {
		drop_owned(window)
		attachment.window.drop()
	}
	detach(&window, attachment.id) or { panic(err) }
}

fn detach(window &WindowRef, id u64) ! {
	mut removed := []AttachedView{}
	mut native_window := u64(0)
	mut gpui := u64(0)
	{
		mut guard := window.state.get().borrow_mut()
		for index in 0 .. guard.data.native_views.views.len {
			if guard.data.native_views.views[index].id != id { continue }
			if guard.data.native_views.focused == ?u64(id) {
				guard.data.native_views.focused = none
			}
			removed << guard.data.native_views.views[index].clone()
			guard.data.native_views.views.delete(index)
			native_window = guard.data.native_window.get().id()
			gpui = guard.data.native_view.get().id()
			break
		}
		drop_owned(guard)
	}
	defer { drop_owned(removed) }
	if removed.len == 0 { return }
	give_up_first_responder(&window.runtime, native_window, gpui, removed[0].view.get().id())!
	_ := window.call(NativeCall{ op: .remove_from_superview, target: removed[0].container.get().id() })!
	_ := window.call(NativeCall{ op: .remove_from_superview, target: removed[0].view.get().id() })!
}

pub fn container_class(runtime &Runtime) !u64 {
	mut guard := runtime.classes.get().borrow_mut()
	value := ensure_container_class(mut guard.cell, runtime) or {
		drop_owned(guard)
		return err
	}
	drop_owned(guard)
	return value
}

fn ensure_container_class(mut cell ClassCell, runtime &Runtime) !u64 {
	if value := cell.value { return value }
	created := runtime.call(NativeCall{ op: .create_container_class, name: 'GPUINativeViewContainer' })!
	mut class := created.raw_object
	if class == 0 {
		class = (runtime.call(NativeCall{ op: .find_class, name: 'GPUINativeViewContainer' })!).raw_object
		if class == 0 { class = (runtime.call(NativeCall{ op: .base_view_class })!).raw_object }
	} else {
		_ := runtime.call(NativeCall{ op: .add_method, target: class, name: 'performKeyEquivalent:', method: .container_perform_key_equivalent })!
		class = (runtime.call(NativeCall{ op: .register_class, target: class })!).raw_object
	}
	cell.value = class
	return class
}

pub fn container_perform_key_equivalent(_ u64, _ u64) bool { return false }

pub fn add_window_methods(runtime &Runtime, builder u64) ! {
	names := ['makeFirstResponder:', 'sendEvent:', 'performKeyEquivalent:', 'keyDown:']
	methods := [NativeMethod.make_first_responder, .send_event, .window_perform_key_equivalent,
		.window_key_down]
	for i, name in names {
		_ := runtime.call(NativeCall{ op: .add_method, target: builder, name: name, method: methods[i] })!
	}
}

pub fn add_view_methods(runtime &Runtime, builder u64) ! {
	names := ['hitTest:', 'becomeFirstResponder', 'resignFirstResponder']
	methods := [NativeMethod.hit_test, .become_first_responder, .resign_first_responder]
	for i, name in names {
		_ := runtime.call(NativeCall{ op: .add_method, target: builder, name: name, method: methods[i] })!
	}
}

pub fn window_superclass(runtime &Runtime, window u64) !WindowSuperclass {
	return if (runtime.call(NativeCall{ op: .is_panel, target: window })!).boolean {
		.panel
	} else {
		.window
	}
}
