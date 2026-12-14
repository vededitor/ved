// vtest vflags: -ownership
module appledisplaylink

import sync.arc

fn noop() {}

fn test_frames_pause_only_when_neither_presented_nor_woken() {
	mut frames := new_frames(MainThreadMarker{}, create_native_placeholder, noop)
	assert frames.debug_state() == DisplayLinkDebugState{ attached: true, paused: true }
	frames.resume()
	frames.begin_frame()
	frames.did_present()
	assert !frames.end_frame()
	frames.begin_frame()
	frames.wake()
	assert !frames.end_frame()
	frames.wake()
	frames.begin_frame()
	assert frames.end_frame()
	frames.did_present()
	frames.begin_frame()
	assert frames.end_frame()
	frames.begin_frame()
	assert frames.end_frame()
}

fn test_early_draws_are_limited_until_the_next_tick() {
	mut frames := new_frames(MainThreadMarker{}, create_native_placeholder, noop)
	assert !frames.can_draw_early()
	frames.resume()
	assert frames.can_draw_early()
	frames.did_present()
	assert !frames.can_draw_early()
	frames.begin_frame()
	assert frames.can_draw_early()
	frames.did_present()
	frames.stop()
	assert !frames.can_draw_early()
	frames.resume()
	assert frames.can_draw_early()
}

fn test_wake_and_invalidate_preserve_independent_flags() {
	mut frames := new_frames(MainThreadMarker{}, create_native_placeholder, noop)
	frames.wake()
	assert frames.has_pending_wake()
	assert frames.debug_state().paused
	frames.resume()
	frames.begin_frame()
	assert !frames.has_pending_wake()
	assert frames.end_frame()
	frames.wake()
	assert !frames.debug_state().paused
	frames.stop()
	assert frames.has_pending_wake()
	frames.clear_pending_wake()
	assert !frames.has_pending_wake()
	frames.invalidate()
	assert !frames.debug_state().attached
	assert !frames.debug_state().active
}

fn test_link_invalidation_is_idempotent_and_observations_borrow() {
	mut link := for_main_display(MainThreadMarker{}, noop)
	assert !link.is_paused()
	link.fire()
	link.set_paused(true)
	assert link.is_paused()
	link.invalidate()
	link.invalidate()
	assert link.is_invalidated()
	assert link.invalidation_count() == 1
}

fn released_callback() arc.Weak[DisplayLinkTarget] {
	link := new(MainThreadMarker{}, create_native_placeholder, noop)
	return link.target.downgrade()
}

fn test_callback_owner_is_released_when_the_link_drops() {
	weak := released_callback()
	assert weak.upgrade() == none
}
