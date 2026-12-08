// SPDX-License-Identifier: Apache-2.0
module gpuiappcontext

fn with_window_delivery(d &Delivery, window WindowId) Delivery {
	mut delivery := d.clone()
	delivery.window = window
	return delivery
}

fn valid_event(delivery &Delivery, event_type TypeId) {
	assert delivery.event_type == event_type && delivery.events.len == 1 && delivery.events[0].kind == event_type, 'invalid event type'
}

fn valid_release(delivery &Delivery, entity_type TypeId) {
	assert delivery.released.len == 1 && delivery.released[0].kind == entity_type, 'invalid entity type'
}

fn last_is(path []u64, id u64) bool { return path.len > 0 && path.last() == id }

fn focus_matches(kind Kind, id u64, delivery &Delivery) bool {
	return match kind {
		.focus {
			!last_is(delivery.previous_focus_path, id) && last_is(delivery.current_focus_path, id)
		}
		.focus_in { id !in delivery.previous_focus_path && id in delivery.current_focus_path }
		.blur {
			last_is(delivery.previous_focus_path, id) && !last_is(delivery.current_focus_path, id)
		}
		.focus_out {
			delivery.previous_focus_path.len > 0 && id in delivery.previous_focus_path && id !in delivery.current_focus_path
		}
		else { true }
	}
}

fn invoke_update(kind Kind, observer &Entity, peers []Entity, app &App, delivery &Delivery, callback &Callback, focus_id u64, windows []Handle) Value {
	mut leases := []Handle{cap: windows.len + 1}
	for i in 0 .. windows.len { leases << windows[i].clone() }
	leases << app.api.lease(&app.owner, observer, true)
	// Rust enters Entity::update even when this focus transition is filtered.
	if !focus_matches(kind, focus_id, delivery) { return unit() }
	mut blurred := []WeakFocusHandle{}
	if kind == .focus_out {
		owner := app.api.focus_owners(&app.owner)
		blurred << WeakFocusHandle{ id: delivery.previous_focus_path.last(), owner: owner.resource.downgrade() }
	}
	invocation := Invocation{ kind: kind, delivery: delivery.clone(), subjects: [observer.clone()], peers: peers, leases: leases, blurred: blurred }
	result := callback.invoke(&callback.capture, &invocation, app)
	return result
}

pub fn invoke_observer(observer &WeakEntity, observed Entity, app &App, callback &Callback) bool {
	current := observer.upgrade() or { return false }
	result := invoke_update(.observe, &current, [observed], app, &Delivery{}, callback, 0, [])
	drop_owned(result)
	return true
}

pub fn invoke_subscriber(observer &WeakEntity, emitter Entity, delivery &Delivery, app &App, callback &Callback) bool {
	current := observer.upgrade() or { return false }
	result := invoke_update(.subscribe, &current, [emitter], app, delivery, callback, 0, [])
	drop_owned(result)
	return true
}

pub fn invoke_observer_in(observer &WeakEntity, observed &WeakEntity, app &App, callback &Callback) bool {
	current := observer.upgrade() or { return false }
	peer := observed.upgrade() or { return false }
	window := app.api.current_window(&app.owner, current.id) or { return true }
	windows := app.api.window(&app.owner, window)
	if windows.len == 0 { return true }
	result := invoke_update(.observe_in, &current, [peer], app, &Delivery{ window: window }, callback, 0, windows)
	drop_owned(result)
	return true
}

pub fn invoke_subscriber_in(observer &WeakEntity, emitter &WeakEntity, event_type TypeId, delivery &Delivery, app &App, callback &Callback) bool {
	current := observer.upgrade() or { return false }
	peer := emitter.upgrade() or { return false }
	// Downcast only after both upgrades, and before looking for a window.
	valid_event(delivery, event_type)
	window := app.api.current_window(&app.owner, current.id) or { return true }
	windows := app.api.window(&app.owner, window)
	if windows.len == 0 { return true }
	data := with_window_delivery(delivery, window)
	result := invoke_update(.subscribe_in, &current, [peer], app, &data, callback, 0, windows)
	drop_owned(result)
	return true
}

pub fn invoke_listener(view &WeakEntity, delivery &Delivery, app &App, callback &Callback) {
	current := view.upgrade() or { return }
	result := invoke_update(.listener, &current, [], app, delivery, callback, 0, [])
	drop_owned(result)
}

fn fire_release(r &Registration, app &App, delivery &Delivery) bool {
	invocation := Invocation{ kind: r.kind, delivery: delivery.clone() }
	result := r.callback.invoke(&r.callback.capture, &invocation, app)
	drop_owned(result)
	return false
}

fn fire_global_in(r &Registration, app &App, delivery &Delivery) bool {
	// End the initial strong probe before the reentrant window lease.
	if !r.observers[0].is_alive() { return false }
	windows := app.api.window(&app.owner, r.window)
	if windows.len == 0 { return true }
	current := r.observers[0].upgrade() or { return false }
	data := with_window_delivery(delivery, r.window)
	result := invoke_update(r.kind, &current, [], app, &data, &r.callback, 0, windows)
	drop_owned(result)
	return true
}

pub fn (registration &Registration) fire(app &App, delivery &Delivery) bool {
	return fire_registration(registration, app, delivery)
}

fn fire_registration(r &Registration, app &App, delivery &Delivery) bool {
	if r.kind in [.release, .observe_release, .release_in, .observe_release_in] {
		valid_release(delivery, r.entity_type)
	}
	if r.kind in [.release, .release_in] {
		return fire_release(r, app, delivery)
	}
	if r.kind in [.observe_self, .subscribe_self] {
		assert delivery.emitters.len == 1 && delivery.emitters[0].kind == r.entity_type, 'invalid entity type'
		if r.kind == .subscribe_self { valid_event(delivery, r.event_type) }
		result := invoke_update(r.kind, &delivery.emitters[0], [], app, delivery, &r.callback, 0, [])
		drop_owned(result)
		return true
	}
	assert r.observers.len == 1
	if r.kind == .observe_in {
		assert r.peers.len == 1
		return invoke_observer_in(&r.observers[0], &r.peers[0], app, &r.callback)
	}
	if r.kind == .subscribe_in {
		assert r.peers.len == 1
		return invoke_subscriber_in(&r.observers[0], &r.peers[0], r.event_type, delivery, app, &r.callback)
	}
	if r.kind == .global_in { return fire_global_in(r, app, delivery) }
	if r.kind == .observe {
		assert delivery.emitters.len == 1 && delivery.emitters[0].kind == r.entity_type, 'invalid entity type'
		return invoke_observer(&r.observers[0], delivery.emitters[0].clone(), app, &r.callback)
	}
	if r.kind == .subscribe {
		valid_event(delivery, r.event_type)
		assert delivery.emitters.len == 1 && delivery.emitters[0].kind == r.entity_type, 'invalid entity type'
		return invoke_subscriber(&r.observers[0], delivery.emitters[0].clone(), delivery, app, &r.callback)
	}
	current := r.observers[0].upgrade() or { return r.kind in [.restart, .quit, .listener, .action] }
	result := invoke_update(r.kind, &current, [], app, delivery, &r.callback, r.focus_id, [])
	if r.kind == .quit { app.api.await_future(&app.owner, result) } else { drop_owned(result) }
	return !r.once
}

// The executor owns Work until completion/cancellation. Processor is reusable
// and holds its strong entity; the other work variants are delivered once.
pub fn (work &Work) run(app &App, delivery &Delivery) Value { return run_work(work, app, delivery) }

fn run_work(work &Work, app &App, delivery &Delivery) Value {
	if work.activation.len > 0 {
		app.api.activate(&app.owner, work.activation[0].clone())
		return unit()
	}
	if work.kind == .spawned { return run_spawned(work, app, delivery) }
	if work.strong_subjects.len > 0 { return run_strong(work, app, delivery) }
	assert work.weak_subjects.len == 1 && work.callbacks.len == 1
	if work.kind == .deferred { return run_deferred(work, app, delivery) }
	return run_weak(work, app, delivery)
}

fn run_spawned(work &Work, app &App, delivery &Delivery) Value {
	mut weak := []WeakEntity{}
	for i in 0 .. work.weak_subjects.len { weak << work.weak_subjects[i].clone() }
	invocation := Invocation{ kind: .spawned, delivery: with_window_delivery(delivery, work.window), weak_subjects: weak }
	assert work.callbacks.len == 1
	result := work.callbacks[0].invoke(&work.callbacks[0].capture, &invocation, app)
	return result
}

fn run_strong(work &Work, app &App, delivery &Delivery) Value {
	if work.kind == .focus_self {
		id := app.api.focus_handle(&app.owner, &work.strong_subjects[0], true)
		app.api.focus(&app.owner, work.window, id)
		return unit()
	}
	assert work.callbacks.len == 1
	window := if work.kind == .processor { delivery.window } else { work.window }
	data := with_window_delivery(delivery, window)
	result := invoke_update(work.kind, &work.strong_subjects[0], [], app, &data, &work.callbacks[0], 0, [])
	return result
}

fn run_deferred(work &Work, app &App, delivery &Delivery) Value {
	// Resolve the current mapping at delivery rather than retaining the initial window.
	window := app.api.current_window(&app.owner, work.weak_subjects[0].id) or { return unit() }
	windows := app.api.window(&app.owner, window)
	if windows.len == 0 { return unit() }
	current := work.weak_subjects[0].upgrade() or { return unit() }
	data := with_window_delivery(delivery, window)
	result := invoke_update(work.kind, &current, [], app, &data, &work.callbacks[0], 0, windows)
	return result
}

fn run_weak(work &Work, app &App, delivery &Delivery) Value {
	current := work.weak_subjects[0].upgrade() or { return unit() }
	result := invoke_update(work.kind, &current, [], app, delivery, &work.callbacks[0], 0, [])
	return result
}
