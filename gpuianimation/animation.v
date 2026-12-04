// SPDX-License-Identifier: Apache-2.0
// Modified translation of Zed crates/gpui/src/elements/animation.rs.
module gpuianimation

import math
import sync.arc

pub struct Animation {
pub mut:
	duration Duration
	oneshot  bool = true
	synced   bool
	easing   arc.Arc[Easing]
	max_fps  ?f32
	steps    ?u64
}

pub fn new_animation(duration Duration) Animation {
	return Animation{ duration: duration, easing: arc.new(Easing{}) }
}

pub fn (animation &Animation) clone() Animation {
	return Animation{
		duration: animation.duration.copy_value()
		oneshot:  animation.oneshot
		synced:   animation.synced
		easing:   animation.easing.clone()
		max_fps:  animation.max_fps
		steps:    animation.steps
	}
}

// These builders consume self, matching Rust's by-value mutable builders.
pub fn (animation Animation) repeat() Animation {
	mut result := animation
	result.oneshot = false
	return result
}

pub fn (animation Animation) repeat_synced() Animation {
	mut result := animation
	result.oneshot = false
	result.synced = true
	return result
}

pub fn (animation Animation) with_easing(easing EasingFunction) Animation {
	mut result := animation
	result.easing = arc.new(Easing{ callback: easing })
	return result
}

pub fn (animation Animation) with_max_fps(max_fps f32) Animation {
	mut result := animation
	result.max_fps = max_fps
	return result
}

pub fn (animation Animation) with_steps(steps u64) Animation {
	mut result := animation
	result.steps = if steps == 0 { ?u64(none) } else { ?u64(steps) }
	return result
}

pub struct AnimationElement {
	element_id string
	animator   Animator @[required]
mut:
	// A one-slot array implements Option.take through ownership-aware pop.
	elements   []Element
	animations []Animation
}

pub struct SpringAnimationElement {
	element_id string
	config     SpringConfig
	target     f32
	epsilon    f32
	initial    ?f32
	playback   SpringPlayback
mut:
	elements  []Element
	callbacks []SpringCallback
}

// The one-shot owner keeps the complete spring value intact while transferring
// it, then releases its target and animator together after the invocation.
struct SpringCallback implements Owned {
	animation SpringAnimation
	animator SpringAnimator
}

pub fn with_animation(element Element, id string, animation Animation, animator SingleAnimator) AnimationElement {
	return with_animations(element, id, [animation], SingleAnimationAdapter{ animator: animator })
}

struct SingleAnimationAdapter implements Owned {
	animator SingleAnimator
}

fn (adapter &SingleAnimationAdapter) animate(element Element, _ int, value f32) Element {
	return adapter.animator.animate(element, value)
}

pub fn with_animations(element Element, id string, animations []Animation, animator Animator) AnimationElement {
	return AnimationElement{
		element_id: id
		elements:   [element]
		animations: animations
		animator:   animator
	}
}

pub fn with_spring(element Element, id string, animation SpringAnimation, animator SpringAnimator) SpringAnimationElement {
	target := animation.target.value
	config := animation.config
	epsilon := animation.epsilon
	initial := animation.initial
	playback := animation.playback
	return SpringAnimationElement{
		element_id: id
		elements:   [element]
		config:     config
		target:     target
		callbacks:  [SpringCallback{ animation: animation, animator: animator }]
		epsilon:    epsilon
		initial:    initial
		playback:   playback
	}
}

pub fn (mut wrapper AnimationElement) extend(elements []Element, host &Host) {
	if wrapper.elements.len == 0 {
		return
	}
	host.adapters.extend(mut wrapper.elements[0], elements)
}

pub fn (mut wrapper SpringAnimationElement) extend(elements []Element, host &Host) {
	if wrapper.elements.len == 0 {
		return
	}
	host.adapters.extend(mut wrapper.elements[0], elements)
}

pub fn (wrapper AnimationElement) map_element(mapper ElementMapper) AnimationElement {
	mut result := wrapper
	invoke_element_mapping(ElementMapping{ mapper: mapper }, mut result.elements)
	return result
}

pub fn (wrapper SpringAnimationElement) map_element(mapper ElementMapper) SpringAnimationElement {
	mut result := wrapper
	invoke_element_mapping(ElementMapping{ mapper: mapper }, mut result.elements)
	return result
}

struct ElementMapping implements Owned {
	mapper ElementMapper
}

fn invoke_element_mapping(mapping ElementMapping, mut elements []Element) {
	if elements.len > 0 {
		element := elements.pop()
		elements << mapping.mapper.map_element(element)
	}
}

pub fn (wrapper &AnimationElement) id() string {
	return wrapper.element_id.clone()
}

pub fn (wrapper &SpringAnimationElement) id() string {
	return wrapper.element_id.clone()
}

pub fn (_ &AnimationElement) source_location() ?string {
	return none
}

pub fn (_ &SpringAnimationElement) source_location() ?string {
	return none
}

struct Wake {
	due  Instant
	task WakeTask
}

pub struct AnimationState {
mut:
	initialized  bool
	start        Instant
	animation_ix int
	wake         []Wake
}

pub fn (state &AnimationState) wake_due() ?Instant {
	if state.wake.len == 0 {
		return none
	}
	return state.wake[0].due
}

pub fn (state &AnimationState) index() int {
	return state.animation_ix
}

fn (mut state AnimationState) render_at(instant Instant, host &Host) {
	if state.wake.len > 0 {
		due := state.wake[0].due
		if host.now.nanos.cmp(due.nanos) < 0 && due.nanos.cmp(instant.nanos) <= 0 {
			return
		}
	}
	wake := host.adapters.spawn_wake(WakeRequest{ due: instant, view_id: host.current_view })
	// Replacing the previous owner invokes Drop and cancels its timer.
	state.wake.clear()
	state.wake << Wake{ due: instant, task: wake }
}

pub struct SpringElementState {
mut:
	initialized bool
	spring      SpringState
	target      f32
	config      SpringConfig
	initial     f32
	playback    SpringPlayback
	updated_at  Instant
}

pub fn (state &SpringElementState) value() SpringState {
	return state.spring
}

pub fn (mut wrapper AnimationElement) request_layout(mut state AnimationState, host &Host) LayoutResult {
	assert wrapper.animations.len > 0
	now := host.now
	if !state.initialized {
		state.initialized = true
		state.start = now
	}
	mut animation_ix := state.animation_ix
	mut delta := f32(0)
	mut done := false
	mut next_step := ?Instant(none)
	if host.reduce_motion {
		animation_ix = wrapper.animations.len - 1
		delta = if wrapper.animations[animation_ix].oneshot { f32(1) } else { f32(0) }
		done = true
	} else {
		// A new render can provide a shorter chain after an earlier handoff.
		state.animation_ix = if state.animation_ix < wrapper.animations.len {
			state.animation_ix
		} else {
			wrapper.animations.len - 1
		}
		animation_ix = state.animation_ix
		animation := &wrapper.animations[animation_ix]
		duration := animation.duration.copy_value()
		mut elapsed := now.since(state.start)
		if animation.synced && !duration.is_zero() {
			since_epoch := now.since(host.synced_epoch)
			// Apply integer modulo before the precision-losing f32 conversion.
			elapsed = duration_ns(since_epoch.nanos.mod(duration.nanos).lo)
		}
		delta = elapsed.seconds_f32() / duration.seconds_f32()
		mut finished := delta > 1
		if steps := animation.steps {
			if !duration.is_zero() {
				step := elapsed.nanos.mul_64(steps).div(duration.nanos)
				delta = f32(step.mod_64(steps)) / f32(steps)
				finished = animation.oneshot && step.cmp_64(steps) >= 0
				if !finished {
					starts_in := ceiling_div(step.add_64(1).mul(duration.nanos), steps).sub(elapsed.nanos)
					next_step = now.add(duration_ns(starts_in.lo))
				}
			}
		}
		if finished {
			if animation.oneshot {
				if animation_ix >= wrapper.animations.len - 1 {
					done = true
				} else {
					state.start = now
					state.animation_ix++
					state.wake.clear()
				}
				delta = 1
			} else {
				delta = f32(math.fmod(f64(delta), 1))
			}
		}
	}
	delta = wrapper.animations[animation_ix].easing.get().apply(delta)
	assert finite(delta), 'animated value should be finite'
	assert wrapper.elements.len == 1, 'should only be called once'
	element := wrapper.elements.pop()
	mut animated := wrapper.animator.animate(element, animation_ix, delta)
	if next := next_step {
		state.render_at(next, host)
	} else if !done {
		animation := &wrapper.animations[animation_ix]
		handed_off := state.animation_ix != animation_ix
		mut capped := false
		if animation.steps == none {
			if max_fps := animation.max_fps {
				if finite(max_fps) && max_fps > 0 && !handed_off {
					state.render_at(now.add(seconds_duration(1 / max_fps)), host)
					capped = true
				}
			}
		}
		if !capped {
			host.adapters.request_frame(host.current_view)
		}
	}
	layout_id := host.adapters.request_layout(mut animated)
	return LayoutResult{ layout_id: layout_id, element: animated }
}

pub fn (mut wrapper SpringAnimationElement) request_layout(mut state SpringElementState, host &Host) LayoutResult {
	now := host.now
	if !state.initialized {
		state.initialized = true
		initial := wrapper.initial or { wrapper.target }
		state.spring = SpringState{ position: initial }
		state.target = wrapper.target
		state.config = wrapper.config
		state.initial = initial
		state.playback = wrapper.playback
		state.updated_at = now
	}
	elapsed := now.since(state.updated_at).seconds_f32()
	// Integrate with the previous configuration/target before applying changes.
	if state.playback == .running {
		state.spring = host.adapters.spring_step(&state.config, state.spring, state.target, elapsed)
	}
	state.config = wrapper.config
	state.target = wrapper.target
	mut done := true
	match wrapper.playback {
		.running {
			if host.reduce_motion {
				state.spring = SpringState{ position: state.target }
			} else {
				done = host.adapters.spring_settled(&state.config, state.spring, state.target, wrapper.epsilon)
				if done {
					state.spring = SpringState{ position: state.target }
				}
			}
		}
		.paused {}
		.stopped {
			state.spring = SpringState{ position: state.spring.position }
		}
		.completed {
			state.spring = SpringState{ position: state.target }
		}
		.cancelled {
			state.spring = SpringState{ position: state.initial }
		}
	}
	state.playback = wrapper.playback
	state.updated_at = now
	assert wrapper.elements.len == 1 && wrapper.callbacks.len == 1, 'should only be called once'
	element := wrapper.elements.pop()
	callback := wrapper.callbacks.pop()
	mut animated := animate_spring_owned(callback, element, state.spring.position)
	if !done {
		host.adapters.request_frame(host.current_view)
	}
	layout_id := host.adapters.request_layout(mut animated)
	return LayoutResult{ layout_id: layout_id, element: animated }
}

// Rust FnOnce owns both its target and animator captures until invocation ends.
// A consuming boundary releases their owning callable implementations together.
fn animate_spring_owned(callback SpringCallback, element Element, value f32) Element {
	resolved := callback.animation.target.resolver.resolve(&callback.animation.target, value)
	return callback.animator.animate(element, resolved)
}

pub fn (_ &AnimationElement) prepaint(mut result LayoutResult, host &Host) {
	host.adapters.prepaint(mut result.element)
}

pub fn (_ &AnimationElement) paint(mut result LayoutResult, host &Host) {
	host.adapters.paint(mut result.element)
}

pub fn (_ &SpringAnimationElement) prepaint(mut result LayoutResult, host &Host) {
	host.adapters.prepaint(mut result.element)
}

pub fn (_ &SpringAnimationElement) paint(mut result LayoutResult, host &Host) {
	host.adapters.paint(mut result.element)
}
