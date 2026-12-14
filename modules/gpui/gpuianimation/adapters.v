// SPDX-License-Identifier: Apache-2.0
module gpuianimation

// Typed owning carrier for missing AnyElement / IntoElement services. The host
// bridge supplies native construction, child extension, layout, prepaint/paint.
pub struct Element {
pub mut:
	id      u64
	value   f32
	payload string
}

// Callable implementations own their captured fields. Plain fn values do not
// release closure environments when dropped by the current ownership compiler.
pub interface Animator {
	animate(Element, int, f32) Element
}

pub interface SingleAnimator {
	animate(Element, f32) Element
}

pub interface ElementMapper {
	map_element(Element) Element
}

pub struct SpringValue {
pub:
	scalar     f32
	components []f32
	payload    string
}

pub interface SpringAnimator {
	animate(Element, SpringValue) Element
}

pub interface SpringResolver {
	resolve(&SpringTarget, f32) SpringValue
}

// A target retains owned resolution context until the one-shot animator runs.
pub struct SpringTarget {
pub:
	value   f32
	context string
	resolver SpringResolver = ScalarTargetResolver{}
}

pub struct ScalarTargetResolver {}

fn (_ ScalarTargetResolver) resolve(_ &SpringTarget, value f32) SpringValue {
	return SpringValue{ scalar: value }
}

pub struct SpringConfig implements Copy {
pub:
	stiffness f32
	damping   f32
	mass      f32
}

pub struct SpringState implements Copy {
pub:
	position f32
	velocity f32
}

pub enum SpringPlayback {
	running
	paused
	stopped
	completed
	cancelled
}

pub struct SpringAnimation {
pub:
	config   SpringConfig
	target   SpringTarget
	epsilon  f32
	initial  ?f32
	playback SpringPlayback
}

pub struct LayoutResult {
pub:
	layout_id u64
pub mut:
	element Element
}

// Dropping or replacing the timer owner cancels the native scheduled task.
// cancel is a capture-free native entry point; the task ID identifies native state.
pub struct WakeTask implements Drop {
pub:
	id     u64
	cancel fn (u64) = unavailable_cancel
}

fn (mut task WakeTask) drop() {
	task.cancel(task.id)
}

pub struct WakeRequest {
pub:
	due     Instant
	view_id u64
}

// The scheduler runs run_wake on its worker and returns a cancellation owner.
// These missing native services use capture-free entry points. Stateful native
// service ownership remains with the host, outside this translated element.
pub struct HostAdapters {
pub:
	spawn_wake     fn (WakeRequest) WakeTask   = unavailable_spawn
	request_frame  fn (u64)                    = unavailable_frame
	request_layout fn (mut Element) u64        = unavailable_layout
	prepaint       fn (mut Element)            = unavailable_prepaint
	paint          fn (mut Element)            = unavailable_paint
	extend         fn (mut Element, []Element) = unavailable_extend
	spring_step    fn (&SpringConfig, SpringState, f32, f32) SpringState = unavailable_step
	spring_settled fn (&SpringConfig, SpringState, f32, f32) bool        = unavailable_settled
}

pub struct Host {
pub:
	now           Instant
	synced_epoch  Instant
	reduce_motion bool
	current_view  u64
	adapters      HostAdapters
}

pub struct WakeRuntime {
pub:
	now    fn () Instant @[required]
	timer  fn (Duration) @[required]
	notify fn (u64) @[required]
}

// Exact translation of the spawned task's loop: an early timer is retried,
// and the view is notified only once the requested instant has been reached.
pub fn run_wake(request WakeRequest, runtime &WakeRuntime) {
	for {
		now := runtime.now()
		if now.nanos.cmp(request.due.nanos) >= 0 {
			break
		}
		runtime.timer(request.due.since(now))
	}
	runtime.notify(request.view_id)
}

fn unavailable_cancel(_ u64) { panic('GPUI task cancellation adapter is not connected') }

fn unavailable_spawn(_ WakeRequest) WakeTask {
	panic('GPUI wake scheduler adapter is not connected')
}

fn unavailable_frame(_ u64) { panic('GPUI animation-frame adapter is not connected') }

fn unavailable_layout(mut element Element) u64 { panic('GPUI layout adapter is not connected') }

fn unavailable_prepaint(mut element Element) { panic('GPUI prepaint adapter is not connected') }

fn unavailable_paint(mut element Element) { panic('GPUI paint adapter is not connected') }

fn unavailable_extend(mut element Element, _ []Element) {
	panic('GPUI parent-element adapter is not connected')
}

fn unavailable_step(_ &SpringConfig, _ SpringState, _ f32, _ f32) SpringState {
	panic('GPUI spring-step adapter is not connected')
}

fn unavailable_settled(_ &SpringConfig, _ SpringState, _ f32, _ f32) bool {
	panic('GPUI spring-settled adapter is not connected')
}
