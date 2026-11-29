// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed GPUI window.rs; see docs/window_upstream.json.
module gpuiwindow

import json2

pub struct RequestFrameOptions implements IClone {
pub mut:
	require_presentation bool
	force_render         bool
	signal_at_ns         ?i64
	signal_source        string = 'native'
}

pub enum FrameRequestOutcome {
	reentrant
	throttled
	drawn
	presented
	idle
}

pub fn (mut window Window) on_next_frame(callback_id u64, mut cx App) {
	window.state.next_frame_callbacks << FrameCallbackRecord{ callback_id: callback_id }
	window.platform_effect('platform_window.schedule_frame', '', mut cx)
	// Callback demand does not mark the window dirty; wake its frame source.
	window.invalidator.wake_platform(mut cx)
}

pub fn (mut window Window) request_animation_frame(mut cx App) {
	entity := window.current_view(&cx)
	window.state.next_frame_callbacks << FrameCallbackRecord{ kind: .notify_entity, entity_id: entity }
	window.platform_effect('platform_window.schedule_frame', '', mut cx)
	window.invalidator.wake_platform(mut cx)
}

pub struct NativeSceneAnimation implements IClone {
pub mut:
	scene      Scene
	elapsed_ns i64
}

pub fn (mut window Window) advance_scene_animations(mut cx App) ! {
	elapsed := cx.now_ns - cx.core.synced_animation_epoch_ns
	window.rendered_frame.scene = cx.native_value[Scene](HostRequest{ kind: 'scene.advance_animations', window_id: window.window_id_value(), payload: json2.encode(NativeSceneAnimation{ scene: window.rendered_frame.scene.clone(), elapsed_ns: elapsed }) })!
}

fn max_optional_interval(first ?i64, second ?i64) ?i64 {
	if a := first {
		if b := second { return if a > b { a } else { b } }
		return a
	}
	return second
}

fn (window &Window) record_frame_skip(reason string, mut cx App) {
	if cx.core.profiler_enabled {
		cx.emit(HostEffect{ kind: 'profiler.record_frame_skipped', window_id: window.window_id_value(), text: reason, duration_ns: cx.now_ns })
	}
}

// The host calls PlatformCallbackIngress.receive before borrowing App. This
// method also guards direct invocations and never nests a draw within an arena.
pub fn (mut window Window) request_frame(options RequestFrameOptions, mut cx App) !FrameRequestOutcome {
	if cx.core.profiler_enabled {
		cx.emit(HostEffect{ kind: 'profiler.record_platform_signal', window_id: window.window_id_value(), payload: json2.encode(options.clone()), duration_ns: cx.now_ns })
	}
	if draw_in_progress(&cx) {
		window.state.deferred_force_render = window.state.deferred_force_render || options.force_render
		cx.emit(HostEffect{ kind: 'log.debug', message: 'deferring re-entrant window draw request' })
		if cx.core.profiler_enabled {
			cx.emit(HostEffect{ kind: 'profiler.record_reentrant_frame_skipped', window_id: window.window_id_value(), duration_ns: cx.now_ns })
		}
		return .reentrant
	}
	// Take before OR: short circuiting must not retain a second forced draw.
	deferred_force := window.state.deferred_force_render
	window.state.deferred_force_render = false
	force_render := deferred_force || options.force_render
	power := cx.native_value[NativePowerState](HostRequest{ kind: 'app.power_state', window_id: window.window_id_value() }) or {
		cx.log_error('reading power state for frame request: ' + err.msg())
		NativePowerState{ thermal: .nominal, power: .unknown }
	}
	high_rate := window.state.input_rate_tracker.is_high_rate(cx.now_ns)
	has_callbacks := window.state.next_frame_callbacks.len > 0
	other_demand := window.invalidator.is_dirty(&cx) || force_render || has_callbacks || options.require_presentation || window.state.needs_present || high_rate
	has_demand := other_demand || window.render.scene_animation_interval != none
	should_throttle := !options.require_presentation
	inactive := should_throttle && !window.state.active && !high_rate
	base_interval := minimum_frame_interval(should_throttle, inactive, window.state.inactive_frame_interval,
		window.state.low_power_frame_interval, window.state.thermal_frame_interval,
		power.thermal in [.serious, .critical], power.power == .low_power)
	mut animation_interval := ?i64(none)
	if interval := window.render.scene_animation_interval {
		if !other_demand && interval != 0 { animation_interval = interval }
	}
	interval := max_optional_interval(base_interval, animation_interval)
	// Idle ticks neither consume pacing slots nor wake a demand-driven source.
	if has_demand && window.state.frame_pacer.should_defer(cx.now_ns, interval) {
		window.state.deferred_force_render = window.state.deferred_force_render || force_render
		if cx.core.profiler_enabled && (animation_interval == none || animation_interval != interval) {
			cx.emit(HostEffect{ kind: 'window_profiler.record_frame_throttled', window_id: window.window_id_value() })
		}
		window.platform_effect('platform_window.schedule_frame', '', mut cx)
		window.invalidator.wake_platform(mut cx)
		reason := if animation_interval != none && animation_interval == interval {
			'AnimationFrameRateLimit'
		} else if inactive && window.state.inactive_frame_interval == interval {
			'InactiveFrameRateLimit'
		} else if power.power == .low_power && window.state.low_power_frame_interval == interval {
			'LowPowerFrameRateLimit'
		} else {
			'ThermalFrameRateLimit'
		}
		window.record_frame_skip(reason, mut cx)
		return .throttled
	}
	callbacks := window.state.next_frame_callbacks.clone()
	window.state.next_frame_callbacks.clear()
	for callback in callbacks {
		match callback.kind {
			.registered {
				window.invoke_callback(callback.callback_id, CallbackInput{}, mut cx) or { cx.log_error('running next-frame callback: ' + err.msg()) }
				cx.release_callback(callback.callback_id)
			}
			.notify_entity {
				// Notify invalidation is an App sibling effect. Its native handler
				// may call invalidate_view before the draw decision below.
				cx.native_call(HostRequest{ kind: 'app.notify', window_id: window.window_id_value(), entity_id: callback.entity_id }) or { cx.log_error(err.msg()) }
			}
		}
	}
	should_draw := window.invalidator.is_dirty(&cx) || force_render
	needs_present := options.require_presentation || window.state.needs_present || window.render.scene_animation_interval != none || high_rate
	mut outcome := FrameRequestOutcome.idle
	if should_draw {
		if cx.core.profiler_enabled {
			cx.emit(HostEffect{ kind: 'window_profiler.record_frame_signal', window_id: window.window_id_value(), payload: json2.encode(options.clone()) })
		}
		if force_render { window.refresh(mut cx) }
		mut arena_clear_needed := window.draw(mut cx)!
		// Explicit cleanup owns the token until presentation has finished.
		window.advance_scene_animations(mut cx) or {
			arena_clear_needed.clear(mut cx)
			return err
		}
		window.present(mut cx) or {
			arena_clear_needed.clear(mut cx)
			return err
		}
		arena_clear_needed.clear(mut cx)
		outcome = .drawn
	} else if needs_present {
		window.advance_scene_animations(mut cx)!
		window.present(mut cx)!
		outcome = .presented
	}
	if window.invalidator.is_dirty(&cx) || window.state.next_frame_callbacks.len > 0 || window.render.scene_animation_interval != none {
		window.platform_effect('platform_window.schedule_frame', '', mut cx)
		window.invalidator.wake_platform(mut cx)
	}
	if !should_draw { window.record_frame_skip('NoRenderNeeded', mut cx) }
	return outcome
}
