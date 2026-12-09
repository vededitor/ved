// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/gpui_web/src/viewport.rs at 1ee5d079.
module webviewport

import math
import sync.arc

pub const keyboard_close_timeout_ms = 1000.0

pub struct Bounds {
pub:
	x f64
	y f64
	width f64
	height f64
}

pub struct Insets {
pub:
	top f64
	right f64
	bottom f64
	left f64
}

pub struct VisualViewport {
pub:
	left f64
	top f64
	width f64
	height f64
	scale f64 = 1
}

// A single browser sample keeps geometry queries out of cached getters.
pub struct Snapshot {
pub:
	layout_width f64
	layout_height f64
	canvas Bounds
	visual ?VisualViewport
	safe_area [4]f64
	now_ms f64
}

// The DOM adapter owns its native identity. Callbacks must remain valid for
// every Arc clone; release executes only when the last native owner is dropped.
pub struct DomApi implements Drop {
pub:
	id u64
	create_probe fn (u64) !u64 = missing_create
	set_probe_property fn (u64, u64, &string, &string) ! = missing_property
	attach_probe fn (u64, u64) ! = missing_attach
	remove_probe fn (u64, u64) = missing_remove
	observe_probe fn (u64, u64) = missing_observe
	sample fn (u64) !Snapshot = missing_sample
	canvas_height fn (u64) !string = missing_height
	set_canvas_height fn (u64, &string) ! = missing_set_height
	warn fn (u64, &string) = missing_warn
	release fn (u64) = no_release
}

fn missing_create(_ u64) !u64 { return error('missing DOM create_element adapter') }
fn missing_property(_ u64, _ u64, _ &string, _ &string) ! { return error('missing DOM CSSOM adapter') }
fn missing_attach(_ u64, _ u64) ! { return error('missing document body adapter') }
fn missing_remove(_ u64, _ u64) { panic('missing DOM remove adapter') }
fn missing_observe(_ u64, _ u64) { panic('missing ResizeObserver adapter') }
fn missing_sample(_ u64) !Snapshot { return error('missing browser geometry adapter') }
fn missing_height(_ u64) !string { return error('missing canvas style adapter') }
fn missing_set_height(_ u64, _ &string) ! { return error('missing canvas style adapter') }
fn missing_warn(_ u64, message &string) { eprintln(*message) }
fn no_release(_ u64) {}

@[markused]
pub fn (mut api DomApi) drop() { api.release(api.id) }

pub struct HeldLayout implements IClone {
pub:
	width f64
	height f64
pub mut:
	canvas_height string
	release_deadline ?f64
}

pub struct WebViewport implements Drop {
	dom arc.Arc[DomApi]
mut:
	safe_area_probes []u64
	held_layout ?HeldLayout
	disposed bool
pub mut:
	visible_bounds Bounds
	insets Insets
}

pub fn new_viewport(dom arc.Arc[DomApi]) !WebViewport {
	mut viewport := WebViewport{dom: dom}
	for edge in ['top', 'right', 'bottom', 'left'] {
		probe := safe_area_probe(viewport.dom.get(), &edge)!
		viewport.safe_area_probes << probe
	}
	api := viewport.dom.get()
	for probe in viewport.safe_area_probes { api.attach_probe(api.id, probe)! }
	return viewport
}

pub fn (viewport &WebViewport) observe_safe_area() {
	api := viewport.dom.get()
	// Separate boxes detect redistribution between edges even when the
	// total inset, and therefore a single combined probe's size, is unchanged.
	for probe in viewport.safe_area_probes { api.observe_probe(api.id, probe) }
}

pub fn (mut viewport WebViewport) update() !bool {
	initial := viewport.dom.get().sample(viewport.dom.get().id)!
	layout_width := initial.layout_width
	mut layout_height := initial.layout_height
	if held := viewport.held_snapshot() {
		// A keyboard only ever makes the layout shorter at the same
		// width. Anything else is a rotation or a window resize, or a
		// hold taken while a keyboard was still up: measure again.
		releasing := held.release_deadline != none
		if held.width != layout_width || layout_height > held.height {
			viewport.restore_canvas_height()
			if !releasing { viewport.hold_canvas_height() }
		} else if deadline := held.release_deadline {
			if layout_height >= held.height || initial.now_ms >= deadline {
				viewport.restore_canvas_height()
			} else { layout_height = held.height }
		} else { layout_height = held.height }
	}
	// Holding/restoring the CSS height may change the canvas rectangle.
	sample := viewport.dom.get().sample(viewport.dom.get().id)!
	canvas := sample.canvas
	visual := sample.visual or { VisualViewport{width: layout_width, height: layout_height} }
	// VisualViewport offsets and getBoundingClientRect share layout CSS
	// coordinates. Multiplying by the pinch scale here would incorrectly
	// expand the visible rectangle back to its unzoomed size.
	x := math.clamp(visual.left - canvas.x, 0.0, canvas.width)
	y := math.clamp(visual.top - canvas.y, 0.0, canvas.height)
	right := math.clamp(visual.left + visual.width - canvas.x, x, canvas.width)
	bottom := math.clamp(visual.top + visual.height - canvas.y, y, canvas.height)
	visible := Bounds{x: f64(f32(x)), y: f64(f32(y)), width: f64(f32(right-x)), height: f64(f32(bottom-y))}
	insets := Insets{
		top: f64(f32(math.max[f64](sample.safe_area[0] - canvas.y, 0.0)))
		right: f64(f32(math.max[f64](canvas.x + canvas.width - layout_width + sample.safe_area[1], 0.0)))
		bottom: f64(f32(math.max[f64](canvas.y + canvas.height - layout_height + sample.safe_area[2], 0.0)))
		left: f64(f32(math.max[f64](sample.safe_area[3] - canvas.x, 0.0)))
	}
	changed := viewport.visible_bounds != visible || viewport.insets != insets
	viewport.visible_bounds = visible
	viewport.insets = insets
	return changed
}

pub fn (mut viewport WebViewport) hold_canvas_height() {
	mut sample := viewport.dom.get().sample(viewport.dom.get().id) or { return }
	if mut held := viewport.held_snapshot() {
		deadline := held.release_deadline
		held.release_deadline = none
		viewport.held_layout = held.clone()
		if time := deadline {
			if sample.now_ms >= time {
				viewport.restore_canvas_height()
				// Restoring CSS height changes the rectangle; measure the new layout.
				sample = viewport.dom.get().sample(viewport.dom.get().id) or { return }
			} else { return }
		} else {
			// Still held, or the keyboard is still closing: the held
			// height predates it, where a fresh measurement would not.
			return
		}
	}
	api := viewport.dom.get()
	old_height := api.canvas_height(api.id) or { ''.to_owned() }
	height := '${sample.canvas.height}px'
	api.set_canvas_height(api.id, &height) or {
		message := 'Failed to hold the canvas height: ${err}'
		api.warn(api.id, &message)
		return
	}
	viewport.held_layout = HeldLayout{width: sample.layout_width, height: sample.layout_height, canvas_height: old_height}
}

pub fn (mut viewport WebViewport) release_canvas_height() {
	if mut held := viewport.held_snapshot() {
		if held.release_deadline == none {
			sample := viewport.dom.get().sample(viewport.dom.get().id) or { return }
			held.release_deadline = sample.now_ms + keyboard_close_timeout_ms
			viewport.held_layout = held.clone()
		}
	}
}

pub fn (mut viewport WebViewport) restore_canvas_height() {
	if held := viewport.held_snapshot() {
		old_height := held.canvas_height.clone()
		viewport.held_layout = none
		api := viewport.dom.get()
		api.set_canvas_height(api.id, &old_height) or {
			message := 'Failed to release the canvas height: ${err}'
			api.warn(api.id, &message)
		}
	}
}

pub fn (mut viewport WebViewport) set_canvas_height(height &string) {
	if mut held := viewport.held_snapshot() {
		held.canvas_height = height.clone()
		viewport.held_layout = held.clone()
	} else {
		api := viewport.dom.get()
		api.set_canvas_height(api.id, height) or {}
	}
}

pub fn (viewport &WebViewport) keyboard_height() ?f64 {
	sample := viewport.dom.get().sample(viewport.dom.get().id) or { return none }
	visual := sample.visual or { return none }
	if math.abs(visual.scale - 1.0) >= 0.001 { return none }
	mut height := sample.layout_height
	if held := viewport.held_snapshot() { height = held.height }
	return math.max[f64](height - visual.height, 0.0)
}

fn (viewport &WebViewport) held_snapshot() ?HeldLayout {
	if held := viewport.held_layout { return held.clone() }
	return none
}

pub fn (viewport &WebViewport) has_held_layout() bool { return viewport.held_layout != none }

@[markused]
pub fn (mut viewport WebViewport) drop() {
	if viewport.disposed { return }
	viewport.disposed = true
	api := viewport.dom.get()
	for probe in viewport.safe_area_probes { api.remove_probe(api.id, probe) }
	viewport.safe_area_probes.clear()
	unsafe { viewport.safe_area_probes.free() }
	viewport.held_layout = none
	viewport.dom.drop()
}

pub fn safe_area_probe(api &DomApi, edge &string) !u64 {
	probe := api.create_probe(api.id)!
	mut complete := false
	defer { if !complete { api.remove_probe(api.id, probe) } }
	height := 'env(safe-area-inset-${*edge},0px)'
	// A CSP that blocks inline styles still allows per-property CSSOM writes.
	properties := ['position', 'left', 'top', 'width', 'padding', 'border', 'visibility', 'pointer-events', 'height']
	values := ['fixed', '0', '0', '0', '0', '0', 'hidden', 'none', height.clone()]
	for index, property in properties { api.set_probe_property(api.id, probe, &property, &values[index])! }
	complete = true
	return probe
}
