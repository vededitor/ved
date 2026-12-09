// SPDX-License-Identifier: Apache-2.0
// Translated from crates/gpui_apple/src/display_link.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module appledisplaylink

import sync.arc

// The UI2 Apple host supplies a main-thread token and replaces this native
// bridge when its CADisplayLink binding is available. Frame scheduling below
// is independent of the Objective-C message transport.
pub struct MainThreadMarker {}

pub struct NativeDisplayLink implements Owned {
pub mut:
	paused             bool
	attached           bool
	invalidated        bool
	invalidation_count int
}

pub struct DisplayLinkTarget {
	@[required]
	callback fn ()
}

pub type CreateDisplayLink = fn (target &DisplayLinkTarget, selector &string) NativeDisplayLink

pub fn create_native_placeholder(_target &DisplayLinkTarget, _selector &string) NativeDisplayLink {
	return NativeDisplayLink{}
}

fn new_target(_main_thread MainThreadMarker, callback fn ()) arc.Arc[DisplayLinkTarget] {
	return arc.new(DisplayLinkTarget{ callback: callback })
}

fn (target &DisplayLinkTarget) display_link_fired() {
	target.callback()
}

// A native link owns its retained target; Drop invalidates exactly once before
// the final Arc releases the callback. Immutable observations borrow the link.
pub struct DisplayLink implements Drop {
	main_thread MainThreadMarker
mut:
	target      arc.Arc[DisplayLinkTarget]
	link        NativeDisplayLink
	invalidated bool
}

pub fn new(main_thread MainThreadMarker, create CreateDisplayLink, callback fn ()) DisplayLink {
	return build(main_thread, false, create, callback)
}

pub fn new_paused(main_thread MainThreadMarker, create CreateDisplayLink, callback fn ()) DisplayLink {
	return build(main_thread, true, create, callback)
}

fn build(main_thread MainThreadMarker, paused bool, create CreateDisplayLink, callback fn ()) DisplayLink {
	target := new_target(main_thread, callback)
	selector := 'displayLinkFired:'
	mut native := create(target.get(), &selector)
	native.paused = paused
	native.attached = true
	return DisplayLink{
		target: target
		main_thread: main_thread
		link: native
	}
}

pub fn for_main_display(main_thread MainThreadMarker, callback fn ()) DisplayLink {
	return new(main_thread, create_native_placeholder, callback)
}

pub fn (mut link DisplayLink) set_paused(paused bool) {
	link.link.paused = paused
}

pub fn (link &DisplayLink) is_paused() bool { return link.link.paused }

pub fn (mut link DisplayLink) invalidate() {
	if !link.invalidated {
		link.invalidated = true
		link.link.invalidated = true
		link.link.attached = false
		link.link.invalidation_count++
	}
}

pub fn (link &DisplayLink) is_invalidated() bool { return link.invalidated }

pub fn (link &DisplayLink) invalidation_count() int { return link.link.invalidation_count }

// Retaining the target before invocation keeps its callback alive even if the
// UI2 host removes the owning link during callback dispatch.
pub fn (link &DisplayLink) fire() {
	if link.invalidated || link.link.paused { return }
	retained := link.target.clone()
	retained.get().display_link_fired()
}

fn (mut link DisplayLink) drop() {
	link.invalidate()
	// V custom Drop owns cleanup of its fields. Arc::drop clears its pointer,
	// so the target is released exactly once after native invalidation.
	link.target.drop()
}

pub struct DisplayLinkDebugState {
pub:
	attached bool
	active   bool
	paused   bool
	woken    bool
}

struct FrameDemand {
mut:
	active    bool
	woken     bool
	presented bool
}

fn (mut demand FrameDemand) stop() {
	demand.active = false
	demand.presented = false
}

fn (mut demand FrameDemand) wake() bool {
	demand.woken = true
	return demand.active
}

fn (demand &FrameDemand) can_draw_early() bool { return demand.active && !demand.presented }

fn (mut demand FrameDemand) begin_frame() {
	demand.woken = false
	demand.presented = false
}

fn (demand &FrameDemand) should_pause_after_frame() bool {
	return !demand.presented && !demand.woken
}

pub struct DisplayLinkFrames {
mut:
	link   DisplayLink
	demand FrameDemand
}

pub fn new_frames(main_thread MainThreadMarker, create CreateDisplayLink, callback fn ()) DisplayLinkFrames {
	return DisplayLinkFrames{ link: new_paused(main_thread, create, callback) }
}

pub fn (mut frames DisplayLinkFrames) resume() {
	frames.demand.active = true
	frames.link.set_paused(false)
}

pub fn (mut frames DisplayLinkFrames) stop() {
	frames.demand.stop()
	frames.link.set_paused(true)
}

pub fn (mut frames DisplayLinkFrames) invalidate() {
	frames.demand.stop()
	frames.link.invalidate()
}

pub fn (mut frames DisplayLinkFrames) wake() {
	if frames.demand.wake() { frames.link.set_paused(false) }
}

pub fn (frames &DisplayLinkFrames) has_pending_wake() bool { return frames.demand.woken }

pub fn (mut frames DisplayLinkFrames) clear_pending_wake() { frames.demand.woken = false }

pub fn (mut frames DisplayLinkFrames) did_present() { frames.demand.presented = true }

pub fn (frames &DisplayLinkFrames) can_draw_early() bool { return frames.demand.can_draw_early() }

pub fn (mut frames DisplayLinkFrames) begin_frame() { frames.demand.begin_frame() }

pub fn (mut frames DisplayLinkFrames) end_frame() bool {
	pause := frames.demand.should_pause_after_frame()
	if pause { frames.link.set_paused(true) }
	return pause
}

pub fn (frames &DisplayLinkFrames) debug_state() DisplayLinkDebugState {
	return DisplayLinkDebugState{
		attached: !frames.link.is_invalidated()
		active: frames.demand.active
		paused: frames.link.is_paused()
		woken: frames.demand.woken
	}
}
