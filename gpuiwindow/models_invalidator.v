// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed GPUI window.rs; see docs/window_upstream.json.
module gpuiwindow

import json2

pub fn WindowInvalidator.new(window_id u64, mut cx App) WindowInvalidator {
	id := cx.allocate_id()
	cx.models.invalidators[id] = WindowInvalidatorInner{ window_id: window_id }
	return WindowInvalidator{ id: id }
}

fn (invalidator &WindowInvalidator) inner(cx &App) WindowInvalidatorInner {
	return cx.models.invalidator(invalidator.id) or { panic('window invalidator no longer exists') }
}

pub fn (invalidator &WindowInvalidator) invalidate_view(entity u64, mut cx App) bool {
	mut inner := invalidator.inner(&cx)
	inner.update_count++
	inner.dirty_views[entity] = true
	if inner.draw_phase != .none {
		cx.models.invalidators[invalidator.id] = inner
		return false
	}
	if cx.core.profiler_enabled { inner.record_frame_dirty(cx.now_ns) }
	became_dirty := !inner.dirty
	inner.dirty = true
	waker := if became_dirty { inner.platform_waker } else { none }
	window_id := inner.window_id
	dirty := inner.frame_dirty
	cx.models.invalidators[invalidator.id] = inner
	// Publish state before invoking a native waker, which may re-enter a draw.
	if cx.core.profiler_enabled && became_dirty {
		cx.emit(HostEffect{ kind: 'profiler.frame_pending', window_id: window_id, payload: json2.encode(dirty) })
	}
	cx.emit(HostEffect{ kind: 'notify', entity_id: entity })
	if id := waker { cx.emit(HostEffect{ kind: 'callback.invoke', callback_id: id }) }
	return true
}

pub fn (invalidator &WindowInvalidator) is_dirty(cx &App) bool {
	return invalidator.inner(cx).dirty
}

pub fn (invalidator &WindowInvalidator) set_dirty(dirty bool, mut cx App) {
	mut inner := invalidator.inner(&cx)
	became_dirty := dirty && !inner.dirty
	inner.dirty = dirty
	if dirty { inner.update_count++ }
	if cx.core.profiler_enabled && dirty { inner.record_frame_dirty(cx.now_ns) }
	waker := if became_dirty { inner.platform_waker } else { none }
	window_id := inner.window_id
	frame_dirty := inner.frame_dirty
	cx.models.invalidators[invalidator.id] = inner
	if cx.core.profiler_enabled && became_dirty {
		cx.emit(HostEffect{ kind: 'profiler.frame_pending', window_id: window_id, payload: json2.encode(frame_dirty) })
	}
	if id := waker { cx.emit(HostEffect{ kind: 'callback.invoke', callback_id: id }) }
}

pub fn (invalidator &WindowInvalidator) set_platform_waker(waker ?u64, mut cx App) {
	mut inner := invalidator.inner(&cx)
	inner.platform_waker = waker
	invoke := if inner.dirty { waker } else { none }
	cx.models.invalidators[invalidator.id] = inner
	if id := invoke { cx.emit(HostEffect{ kind: 'callback.invoke', callback_id: id }) }
}

pub fn (invalidator &WindowInvalidator) wake_platform(mut cx App) {
	if id := invalidator.inner(&cx).platform_waker {
		cx.emit(HostEffect{ kind: 'callback.invoke', callback_id: id })
	}
}

pub fn (invalidator &WindowInvalidator) set_phase(phase DrawPhase, mut cx App) {
	mut inner := invalidator.inner(&cx)
	inner.draw_phase = phase
	cx.models.invalidators[invalidator.id] = inner
}

pub fn (invalidator &WindowInvalidator) update_count(cx &App) u64 {
	return invalidator.inner(cx).update_count
}

pub fn (mut inner WindowInvalidatorInner) record_frame_dirty(now_ns i64) i64 {
	if inner.frame_dirty.dirty_at_ns == none { inner.frame_dirty.dirty_at_ns = now_ns }
	inner.frame_dirty.invalidations++
	return inner.frame_dirty.dirty_at_ns or { now_ns }
}

pub fn (invalidator &WindowInvalidator) take_frame_dirty(mut cx App) FrameDirtyAccumulator {
	mut inner := invalidator.inner(&cx)
	dirty := inner.frame_dirty
	inner.frame_dirty = FrameDirtyAccumulator{}
	cx.models.invalidators[invalidator.id] = inner
	return dirty
}

pub fn (invalidator &WindowInvalidator) take_views(mut cx App) map[u64]bool {
	mut inner := invalidator.inner(&cx)
	views := inner.dirty_views.clone()
	inner.dirty_views.clear()
	cx.models.invalidators[invalidator.id] = inner
	return views
}

pub fn (invalidator &WindowInvalidator) replace_views(views map[u64]bool, mut cx App) {
	mut inner := invalidator.inner(&cx)
	inner.dirty_views = views
	cx.models.invalidators[invalidator.id] = inner
}

pub fn (invalidator &WindowInvalidator) not_drawing(cx &App) bool {
	return invalidator.inner(cx).draw_phase == .none
}

pub fn (invalidator &WindowInvalidator) debug_assert_paint(cx &App) {
	if cx.core.debug_assertions {
		assert invalidator.inner(cx).draw_phase == .paint, 'this method can only be called during paint'
	}
}

pub fn (invalidator &WindowInvalidator) debug_assert_prepaint(cx &App) {
	if cx.core.debug_assertions {
		assert invalidator.inner(cx).draw_phase == .prepaint, 'this method can only be called during request_layout, or prepaint'
	}
}

pub fn (invalidator &WindowInvalidator) debug_assert_paint_or_prepaint(cx &App) {
	if cx.core.debug_assertions {
		assert invalidator.inner(cx).draw_phase in [.paint, .prepaint], 'this method can only be called during request_layout, prepaint, or paint'
	}
}
