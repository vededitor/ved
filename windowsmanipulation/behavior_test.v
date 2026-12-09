module windowsmanipulation

import sync.arc

__global (
	manipulation_ops = []Operation{}
	manipulation_host_drops = 0
	manipulation_reentry = []EventHandler{}
	manipulation_reentered = false
)

fn fixture_call(_ &HostLease, request &Request) !Reply {
	manipulation_ops << request.op
	if request.op == .zoom_to_rect && manipulation_reentry.len > 0 && !manipulation_reentered {
		manipulation_reentered = true
		manipulation_reentry[0].on_viewport_status_changed(3, .running, .ready)!
		manipulation_reentry[0].on_content_updated(transform(1, 0, 0))!
		manipulation_reentry[0].on_viewport_status_changed(3, .ready, .running)!
		// A fresh gesture delivered before the native call returns must survive.
		manipulation_reentry[0].on_content_updated(transform(1, 12, 0))!
	}
	return match request.op {
		.create_manager { Reply{object: 1} }
		.get_update_manager { Reply{object: 2} }
		.create_viewport { Reply{object: 3} }
		.cursor_position { Reply{point: Point{x: 30, y: 50}} }
		.screen_to_client { Reply{point: Point{x: request.point.x - 10, y: request.point.y - 10}} }
		.current_modifiers { Reply{modifiers: 7} }
		.pointer_type { Reply{pointer_type: if request.pointer_id == 42 { .touchpad } else { .mouse }} }
		else { Reply{} }
	}
}
fn fixture_register(_ &HostLease, viewport u64, window u64, event EventHandler) !u32 {
	assert viewport == 3 && window == 9
	assert event.mouse_position() == Point{x: 10, y: 20}
	return 100
}
fn fixture_release(_ u64) { manipulation_host_drops++ }
fn fixture_backend() Backend {
	return Backend{owner: arc.new(HostLease{id: 8, release: fixture_release}), invoke: fixture_call, register: fixture_register}
}
fn transform(scale f32, x f32, y f32) Content { return Content{transform: [scale, 0, 0, scale, x, y]!} }

fn test_scroll_pinch_inertia_and_ready_reset() {
	manipulation_ops.clear()
	handler := new(fixture_backend(), 9, 2) or { panic(err) }
	assert manipulation_ops[..9] == [.create_manager, .get_update_manager, .create_viewport, .activate_configuration, .set_viewport_options, .set_viewport_rect, .activate, .enable, .cursor_position]
	handler.on_pointer_hit_test(0x1002a)
	handler.on_pointer_hit_test(1)
	assert manipulation_ops.filter(it == .set_contact).len == 1
	events := handler.events()
	events.on_content_updated(transform(1, 10, 20)) or { panic(err) }
	events.on_content_updated(transform(1, 10, 20)) or { panic(err) }
	first := handler.drain_events()
	assert first.len == 1 && first[0].phase == .started
	assert first[0].delta == Point{x: 5, y: 10}
	assert first[0].position == Point{x: 10, y: 20}
	events.on_content_updated(transform(1, 14, 24)) or { panic(err) }
	assert handler.drain_events()[0].phase == .moved
	events.on_content_updated(transform(2, 16, 28)) or { panic(err) }
	pinch := handler.drain_events()
	assert pinch.len == 3
	assert pinch[0].kind == .scroll && pinch[0].phase == .ended
	assert pinch[1].kind == .pinch && pinch[1].phase == .started
	assert pinch[2].pinch_delta == 1
	events.on_content_updated(transform(1, 20, 30)) or { panic(err) }
	assert handler.drain_events()[0].kind == .pinch
	events.on_viewport_status_changed(3, .running, .inertia) or { panic(err) }
	assert handler.drain_events()[0].phase == .ended
	events.on_viewport_status_changed(3, .ready, .running) or { panic(err) }
	assert manipulation_ops.filter(it == .zoom_to_rect).len == 1
	events.on_viewport_status_changed(3, .ready, .running) or { panic(err) }
	assert manipulation_ops.filter(it == .zoom_to_rect).len == 1
	events.on_content_updated(transform(0, 99, 99)) or { panic(err) }
	assert handler.drain_events().len == 0
	mut rejected := false
	events.on_content_updated(none) or { rejected = err.msg() == 'E_POINTER' }
	assert rejected
	events.on_content_updated(Content{failure: 'native failure'}) or { assert err.msg() == 'native failure' }
	handler.set_scale_factor(4)
	assert events.mouse_position() == Point{x: 5, y: 10}
	assert float_equals(1, 1.000001)
	assert !float_equals(1, 1.01)
}

fn lifetime_scope() arc.Weak[HostLease] {
	backend := fixture_backend()
	weak := backend.owner.downgrade()
	{
		handler := new(backend, 9, 2) or { panic(err) }
		events := handler.events()
		events.on_viewport_updated(none) or { panic(err) }
	}
	return weak
}

fn test_native_owners_are_released() {
	manipulation_ops.clear()
	manipulation_host_drops = 0
	weak := lifetime_scope()
	assert weak.upgrade() == none
	assert manipulation_host_drops == 1
	assert manipulation_ops.filter(it == .release).len == 3
	assert manipulation_ops.filter(it == .stop).len == 1
	assert manipulation_ops.filter(it == .abandon).len == 1
	assert manipulation_ops.filter(it == .deactivate).len == 1
}

fn test_synchronous_zoom_callbacks_do_not_deadlock_or_overwrite_new_transform() {
	manipulation_ops.clear()
	manipulation_reentered = false
	handler := new(fixture_backend(), 9, 2) or { panic(err) }
	events := handler.events()
	manipulation_reentry << events.clone()
	events.on_content_updated(transform(1, 20, 0)) or { panic(err) }
	assert handler.drain_events().len == 1
	events.on_viewport_status_changed(3, .ready, .running) or { panic(err) }
	assert manipulation_reentered
	assert manipulation_ops.filter(it == .zoom_to_rect).len == 1
	sequence := handler.drain_events()
	assert sequence.len == 2
	assert sequence[0].phase == .ended
	assert sequence[1].phase == .started && sequence[1].delta.x == 6
	events.on_content_updated(transform(1, 16, 0)) or { panic(err) }
	assert handler.drain_events()[0].delta.x == 2
	manipulation_reentry.clear()
}
