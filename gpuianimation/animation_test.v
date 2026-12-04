// vtest vflags: -ownership
// SPDX-License-Identifier: Apache-2.0
module gpuianimation

import math
import sync.arc

fn mock_layout(mut element Element) u64 { return element.id }

fn mock_prepaint(mut element Element) { element.value += 2 }

fn mock_paint(mut element Element) { element.value += 3 }

fn mock_extend(mut element Element, children []Element) { element.value += f32(children.len) }

fn mock_step(config &SpringConfig, state SpringState, target f32, elapsed f32) SpringState {
	return SpringState{
		position: state.position + state.velocity * elapsed + target * elapsed
		velocity: state.velocity + config.stiffness * elapsed
	}
}

fn mock_settled(_ &SpringConfig, state SpringState, target f32, epsilon f32) bool {
	return math.abs(state.position - target) <= epsilon && math.abs(state.velocity) <= epsilon
}

struct MockAnimator {}

fn (_ MockAnimator) animate(element Element, _ int, value f32) Element {
	mut result := element
	result.value = value
	return result
}

struct MockSpringAnimator {}

fn (_ MockSpringAnimator) animate(element Element, value SpringValue) Element {
	mut result := element
	result.value = value.scalar
	return result
}

fn mock_host(now u64, frames arc.Atomic[int], cancellations arc.Atomic[int]) Host {
	return Host{
		now:          instant_ns(now)
		current_view: 7
		adapters:     HostAdapters{
			spawn_wake:     fn [cancellations] (request WakeRequest) WakeTask {
				counter := cancellations.clone()
				return WakeTask{
					id:     request.due.nanos.lo
					cancel: fn [counter] (_ u64) { counter.add(1) }
				}
			}
			request_frame:  fn [frames] (_ u64) { frames.add(1) }
			request_layout: mock_layout
			prepaint:       mock_prepaint
			paint:          mock_paint
			extend:         mock_extend
			spring_step:    mock_step
			spring_settled: mock_settled
		}
	}
}

fn mock_wrapper(animation Animation) AnimationElement {
	return with_animations(Element{ id: 5, payload: 'owned'.to_owned() }, 'animation'.to_owned(), [animation], MockAnimator{})
}

fn mock_spring_wrapper(target f32, initial ?f32, playback SpringPlayback, stiffness f32) SpringAnimationElement {
	return with_spring(Element{ id: 8, payload: 'owned'.to_owned() }, 'spring'.to_owned(), SpringAnimation{
		config:   SpringConfig{ stiffness: stiffness }
		target:   SpringTarget{ value: target }
		initial:  initial
		playback: playback
		epsilon:  0.001
	}, MockSpringAnimator{})
}

struct DoubleEasing {}

fn (_ DoubleEasing) apply(value f32) f32 {
	return value * 2
}

struct TestElementMapper {}

fn (_ TestElementMapper) map_element(element Element) Element {
	mut result := element
	result.id = 19
	return result
}

fn test_easing_endpoints_bounce_and_overshoot() {
	assert linear(0.4) == f32(0.4)
	assert quadratic(0.5) == f32(0.25)
	assert ease_in_out(0.25) == f32(0.125)
	assert ease_in_out(0.75) == f32(0.875)
	quint := ease_out_quint()
	assert quint.apply(0) == 0
	assert quint.apply(1) == 1
	bounced := bounce(QuadraticEasing{})
	assert bounced.apply(0.25) == bounced.apply(0.75)
	assert heartbeat(0.2) > 0.99
	pulse := pulsating_between(0.1, 0.9)
	assert math.abs(pulse.apply(0.25) - f32(0.9)) < 0.00001
	animation := new_animation(duration_ns(1_000_000_000)).with_easing(DoubleEasing{})
	assert animation.easing.get().apply(1) == 2
	cloned := animation.clone()
	assert animation.easing.strong_count() == 2
	assert cloned.oneshot
}

fn test_continuous_boundary_chain_handoff_and_shortened_chain() {
	frames := arc.new_atomic(0)
	cancels := arc.new_atomic(0)
	mut state := AnimationState{}
	for now in [u64(0), 1_000_000_000, 1_000_000_001, 1_000_001_000] {
		host := mock_host(now, frames.clone(), cancels.clone())
		mut wrapper := with_animations(Element{}, 'chain', [
			new_animation(duration_ns(1_000_000_000)),
			new_animation(duration_ns(2_000_000_000)),
		], MockAnimator{})
		rendered := wrapper.request_layout(mut state, &host)
		if now == 0 {
			assert rendered.element.value == 0
		} else {
			assert rendered.element.value == 1
		}
	}
	assert state.index() == 1
	assert frames.load() == 4
	host := mock_host(1_000_001_000, frames.clone(), cancels.clone())
	mut shorter := mock_wrapper(new_animation(duration_ns(1_000_000_000)))
	assert shorter.request_layout(mut state, &host).element.value == 0
	assert state.index() == 0
}

fn test_steps_use_integer_ceiling_and_ignore_frame_cap() {
	frames := arc.new_atomic(0)
	cancels := arc.new_atomic(0)
	mut state := AnimationState{}
	for i, now in [u64(0), 4, 7, 10] {
		host := mock_host(now, frames.clone(), cancels.clone())
		mut wrapper := mock_wrapper(new_animation(duration_ns(10)).with_max_fps(0.01).with_steps(3))
		result := wrapper.request_layout(mut state, &host)
		expected := if i == 3 { f32(1) } else { f32(i) / 3 }
		assert result.element.value == expected
		if i < 3 {
			due := state.wake_due() or { panic('missing step') }
			assert due.nanos.lo == [u64(4), 7, 10][i]
		}
	}
	assert frames.load() == 0
}

fn test_capped_wake_reuses_earlier_due_task_and_cancels_replaced_owner() {
	frames := arc.new_atomic(0)
	cancels := arc.new_atomic(0)
	mut state := AnimationState{}
	for now in [u64(0), 100_000_000, 700_000_000] {
		host := mock_host(now, frames.clone(), cancels.clone())
		mut wrapper := mock_wrapper(new_animation(duration_ns(2_000_000_000)).with_max_fps(2))
		_ = wrapper.request_layout(mut state, &host)
	}
	due := state.wake_due() or { panic('missing wake') }
	assert due.nanos.lo == 1_200_000_000
	assert cancels.load() == 1
	assert frames.load() == 0
}

fn test_synced_phase_preserves_precision_and_reduce_motion_uses_last_animation() {
	frames := arc.new_atomic(0)
	cancels := arc.new_atomic(0)
	host := mock_host(10_000_000_000_250_000_000, frames.clone(), cancels.clone())
	mut state := AnimationState{}
	mut wrapper := mock_wrapper(new_animation(duration_ns(1_000_000_000)).repeat_synced())
	assert wrapper.request_layout(mut state, &host).element.value == f32(0.25)
	base_host := mock_host(0, frames.clone(), cancels.clone())
	reduced := Host{ ...base_host, reduce_motion: true }
	mut second := with_animations(Element{}, 'reduced', [
		new_animation(duration_ns(100)),
		new_animation(duration_ns(100)).repeat(),
	], MockAnimator{})
	mut second_state := AnimationState{}
	assert second.request_layout(mut second_state, &reduced).element.value == 0
	assert frames.load() == 1
}

fn test_spring_integrates_old_target_and_config_then_handles_playback() {
	frames := arc.new_atomic(0)
	cancels := arc.new_atomic(0)
	mut state := SpringElementState{}
	first_host := mock_host(0, frames.clone(), cancels.clone())
	mut first := mock_spring_wrapper(10, f32(0), .running, 1)
	assert first.request_layout(mut state, &first_host).element.value == 0
	second_host := mock_host(500_000_000, frames.clone(), cancels.clone())
	mut second := mock_spring_wrapper(20, none, .running, 2)
	assert second.request_layout(mut state, &second_host).element.value == 5
	assert state.value().velocity == f32(0.5)
	third_host := mock_host(1_000_000_000, frames.clone(), cancels.clone())
	mut paused := mock_spring_wrapper(20, none, .paused, 2)
	assert paused.request_layout(mut state, &third_host).element.value == f32(15.25)
	last_host := mock_host(2_000_000_000, frames.clone(), cancels.clone())
	mut cancelled := mock_spring_wrapper(20, none, .cancelled, 2)
	assert cancelled.request_layout(mut state, &last_host).element.value == 0
	mut completed := mock_spring_wrapper(30, none, .completed, 2)
	assert completed.request_layout(mut state, &last_host).element.value == 30
	assert state.value().velocity == 0
}

fn test_parent_mapping_and_paint_forwarding() {
	frames := arc.new_atomic(0)
	cancels := arc.new_atomic(0)
	host := mock_host(0, frames.clone(), cancels.clone())
	mut state := AnimationState{}
	mut wrapper := mock_wrapper(new_animation(duration_ns(100))).map_element(TestElementMapper{})
	wrapper.extend([Element{}, Element{}], &host)
	mut result := wrapper.request_layout(mut state, &host)
	assert result.layout_id == 19
	wrapper.prepaint(mut result, &host)
	wrapper.paint(mut result, &host)
	assert result.element.value == 5
	assert wrapper.id() == 'animation'
	assert wrapper.source_location() == none
}

fn test_wake_retries_early_timer_until_exact_deadline() {
	now := arc.new_atomic(u64(0))
	timers := arc.new_atomic(0)
	notices := arc.new_atomic(0)
	now_read := now.clone()
	now_write := now.clone()
	timer_count := timers.clone()
	notice_count := notices.clone()
	runtime := WakeRuntime{
		now:    fn [now_read] () Instant { return instant_ns(now_read.load()) }
		timer:  fn [now_write, timer_count] (delay Duration) {
			timer_count.add(1)
			now_write.add(if delay.nanos.lo > 1 { delay.nanos.lo / 2 } else { u64(1) })
		}
		notify: fn [notice_count] (_ u64) { notice_count.add(1) }
	}
	run_wake(WakeRequest{ due: instant_ns(10), view_id: 7 }, &runtime)
	assert now.load() == 10
	assert timers.load() > 1
	assert notices.load() == 1
}

fn leave_scope_with_scheduled_wake(cancellations &arc.Atomic[int]) {
	frames := arc.new_atomic(0)
	host := mock_host(0, frames.clone(), cancellations.clone())
	mut state := AnimationState{}
	mut wrapper := mock_wrapper(new_animation(duration_ns(2_000_000_000)).with_max_fps(2))
	_ = wrapper.request_layout(mut state, &host)
	due := state.wake_due() or { panic('missing scheduled wake') }
	assert due.nanos.lo == 500_000_000
	assert cancellations.load() == 0
}

fn test_last_animation_state_scope_cancels_its_wake() {
	cancellations := arc.new_atomic(0)
	leave_scope_with_scheduled_wake(&cancellations)
	assert cancellations.load() == 1
}

fn test_chain_handoff_cancels_future_wake_before_requesting_frame() {
	frames := arc.new_atomic(0)
	cancellations := arc.new_atomic(0)
	mut state := AnimationState{}
	// f32 seconds must exceed 1.0; a one-nanosecond excess rounds back to 1.0.
	for now in [u64(0), 1_000_001_000] {
		host := mock_host(now, frames.clone(), cancellations.clone())
		mut wrapper := with_animations(Element{}, 'handoff', [
			new_animation(duration_ns(1_000_000_000)).with_max_fps(0.5),
			new_animation(duration_ns(2_000_000_000)).with_max_fps(0.25),
		], MockAnimator{})
		result := wrapper.request_layout(mut state, &host)
		if now == 0 {
			due := state.wake_due() or { panic('missing first animation wake') }
			assert due.nanos.lo == 2_000_000_000
			assert cancellations.load() == 0
			assert frames.load() == 0
		} else {
			assert result.element.value == 1
			assert state.index() == 1
			assert state.wake_due() == none
			assert cancellations.load() == 1
			assert frames.load() == 1
		}
	}
}

struct SpringCaptureProbe {
	label string
}

struct CapturedSpringResolver {
	capture arc.Arc[SpringCaptureProbe]
}

fn (resolver &CapturedSpringResolver) resolve(target &SpringTarget, value f32) SpringValue {
	assert target.context == 'resolution-context'
	return SpringValue{ scalar: value, payload: resolver.capture.get().label.clone() }
}

struct CapturedSpringAnimator {
	capture arc.Arc[SpringCaptureProbe]
}

fn (animator &CapturedSpringAnimator) animate(element Element, value SpringValue) Element {
	mut result := element
	result.value = value.scalar
	result.payload = '${value.payload}/${animator.capture.get().label}'
	return result
}

fn spring_with_owned_captures() (SpringAnimationElement, arc.Weak[SpringCaptureProbe], arc.Weak[SpringCaptureProbe]) {
	animator_capture := arc.new(SpringCaptureProbe{ label: 'animator'.to_owned() })
	target_capture := arc.new(SpringCaptureProbe{ label: 'target'.to_owned() })
	animator_weak := animator_capture.downgrade()
	target_weak := target_capture.downgrade()
	animation := SpringAnimation{
		config:   SpringConfig{ stiffness: 1 }
		target:   SpringTarget{
			value:   7
			context: 'resolution-context'.to_owned()
			resolver: CapturedSpringResolver{ capture: target_capture }
		}
		playback: .completed
	}
	wrapper := with_spring(Element{}, 'owned-spring'.to_owned(), animation,
		CapturedSpringAnimator{ capture: animator_capture })
	return wrapper, animator_weak, target_weak
}

fn assert_spring_capture_alive(weak &arc.Weak[SpringCaptureProbe]) {
	owner := weak.upgrade() or { panic('capture dropped before its callback ran') }
	assert owner.get().label != ''
}

fn test_one_shot_spring_consumption_releases_captured_owners() {
	frames := arc.new_atomic(0)
	cancellations := arc.new_atomic(0)
	host := mock_host(0, frames.clone(), cancellations.clone())
	mut wrapper, animator_weak, target_weak := spring_with_owned_captures()
	assert_spring_capture_alive(&animator_weak)
	assert_spring_capture_alive(&target_weak)
	mut state := SpringElementState{}
	result := wrapper.request_layout(mut state, &host)
	assert result.element.value == 7
	assert result.element.payload == 'target/animator'
	animator_released := animator_weak.upgrade() == none
	target_released := target_weak.upgrade() == none
	assert animator_released && target_released, 'animator released: ${animator_released}; target released: ${target_released}'
	// The wrapper still lives: the one-shot callbacks themselves released owners.
	assert wrapper.id() == 'owned-spring'
	assert wrapper.callbacks.len == 0
	assert frames.load() == 0
}

struct CapturedSingleAnimator {
	capture arc.Arc[SpringCaptureProbe]
}

fn (animator &CapturedSingleAnimator) animate(element Element, value f32) Element {
	mut result := element
	result.value = value
	result.payload = animator.capture.get().label.clone()
	return result
}

fn leave_scope_with_animation_capture() arc.Weak[SpringCaptureProbe] {
	capture := arc.new(SpringCaptureProbe{ label: 'ordinary-animator'.to_owned() })
	weak := capture.downgrade()
	frames := arc.new_atomic(0)
	cancellations := arc.new_atomic(0)
	host := mock_host(0, frames.clone(), cancellations.clone())
	mut wrapper := with_animation(Element{}, 'owned-animation'.to_owned(),
		new_animation(duration_ns(10)), CapturedSingleAnimator{ capture: capture })
	mut state := AnimationState{}
	result := wrapper.request_layout(mut state, &host)
	assert result.element.payload == 'ordinary-animator'
	// Rust Fn remains stored in the wrapper after layout, unlike the spring FnOnce.
	assert_spring_capture_alive(&weak)
	assert wrapper.id() == 'owned-animation'
	return weak
}

fn test_ordinary_animation_releases_capture_when_wrapper_drops() {
	weak := leave_scope_with_animation_capture()
	assert weak.upgrade() == none
	mapper_weak := empty_animation_consumes_mapping_callback()
	assert mapper_weak.upgrade() == none
}

struct CapturedElementMapper {
	capture arc.Arc[SpringCaptureProbe]
}

fn (mapper &CapturedElementMapper) map_element(element Element) Element {
	assert mapper.capture.get().label == 'mapper'
	return element
}

fn empty_animation_consumes_mapping_callback() arc.Weak[SpringCaptureProbe] {
	capture := arc.new(SpringCaptureProbe{ label: 'mapper'.to_owned() })
	weak := capture.downgrade()
	frames := arc.new_atomic(0)
	cancellations := arc.new_atomic(0)
	host := mock_host(0, frames.clone(), cancellations.clone())
	mut wrapper := mock_wrapper(new_animation(duration_ns(10)))
	mut state := AnimationState{}
	_ = wrapper.request_layout(mut state, &host)
	mapped := wrapper.map_element(CapturedElementMapper{ capture: capture })
	// Option.map consumes its FnOnce argument even when the element was taken.
	assert weak.upgrade() == none
	assert mapped.elements.len == 0
	return weak
}

struct CapturedEasing {
	capture arc.Arc[SpringCaptureProbe]
}

fn (easing &CapturedEasing) apply(value f32) f32 {
	assert easing.capture.get().label == 'shared-easing'
	return value
}

fn shared_easing_after_original_drops() (Animation, arc.Weak[SpringCaptureProbe]) {
	capture := arc.new(SpringCaptureProbe{ label: 'shared-easing'.to_owned() })
	weak := capture.downgrade()
	animation := new_animation(duration_ns(10)).with_easing(CapturedEasing{ capture: capture })
	cloned := animation.clone()
	assert animation.easing.strong_count() == 2
	assert cloned.easing.get().apply(0.5) == f32(0.5)
	return cloned, weak
}

fn consume_last_animation_clone(animation Animation) {
	assert animation.easing.strong_count() == 1
	assert animation.easing.get().apply(0.25) == f32(0.25)
}

fn test_shared_easing_releases_capture_after_last_animation_clone() {
	animation, weak := shared_easing_after_original_drops()
	assert animation.easing.strong_count() == 1
	assert_spring_capture_alive(&weak)
	consume_last_animation_clone(animation)
	assert weak.upgrade() == none
}
