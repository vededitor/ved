// vtest vflags: -ownership -enable-globals
module webviewport

import sync.arc

__global (
	view_sample Snapshot
	view_height []string
	view_restore_canvas_height f64
	view_next u64
	view_removed int
	view_observed int
	view_properties int
	view_released int
	view_fail_attach bool
)

fn sample_view(_ u64) !Snapshot { return view_sample }
fn create_view_probe(_ u64) !u64 { view_next++; return view_next }
fn property_view_probe(_ u64, _ u64, key &string, value &string) ! {
	assert key.len > 0 && value.len > 0
	view_properties++
}
fn attach_view_probe(_ u64, _ u64) ! { if view_fail_attach { return error('attach failed') } }
fn remove_view_probe(_ u64, _ u64) { view_removed++ }
fn observe_view_probe(_ u64, _ u64) { view_observed++ }
fn height_view(_ u64) !string { return view_height.last().clone() }
fn set_height_view(_ u64, value &string) ! { view_height << value.clone()
	if *value == '100%' && view_restore_canvas_height > 0 {
		view_sample = Snapshot{...view_sample, canvas: Bounds{...view_sample.canvas, height: view_restore_canvas_height}}
	} }
fn release_view(_ u64) { view_released++ }

fn setup_view() arc.Arc[DomApi] {
	view_sample = Snapshot{layout_width: 800, layout_height: 600, canvas: Bounds{width: 800, height: 600}}
	view_height = ['100%'.to_owned()]
	view_restore_canvas_height = 0
	view_next = 0
	view_removed = 0
	view_observed = 0
	view_properties = 0
	view_released = 0
	view_fail_attach = false
	return arc.new(DomApi{create_probe: create_view_probe, set_probe_property: property_view_probe,
		attach_probe: attach_view_probe, remove_probe: remove_view_probe, observe_probe: observe_view_probe,
		sample: sample_view, canvas_height: height_view, set_canvas_height: set_height_view, release: release_view})
}

fn test_cached_geometry_safe_area_and_zoom() {
	mut view := new_viewport(setup_view()) or { panic(err) }
	assert view_properties == 36
	view.observe_safe_area()
	assert view_observed == 4
	view_sample = Snapshot{layout_width: 800, layout_height: 600,
		canvas: Bounds{x: 20, y: 10, width: 760, height: 580},
		visual: VisualViewport{left: 30, top: 40, width: 400, height: 300, scale: 2},
		safe_area: [30.0, 25.0, 30.0, 30.0]!}
	assert view.update() or { panic(err) }
	assert view.visible_bounds == Bounds{x: 10, y: 30, width: 400, height: 300}
	assert view.insets == Insets{top: 20, right: 5, bottom: 20, left: 10}
	assert !(view.update() or { panic(err) })
	assert view.keyboard_height() == none
}

fn test_keyboard_hold_release_and_retake() {
	mut view := new_viewport(setup_view()) or { panic(err) }
	view.hold_canvas_height()
	assert view.has_held_layout()
	view_sample = Snapshot{layout_width: 800, layout_height: 350, canvas: Bounds{width: 800, height: 600},
		visual: VisualViewport{width: 800, height: 350}, now_ms: 100}
	assert view.keyboard_height() or { -1 } == 250
	view.release_canvas_height()
	view.hold_canvas_height()
	assert view.has_held_layout()
	view.release_canvas_height()
	height := '75%'
	view.set_canvas_height(&height)
	view_sample = Snapshot{layout_width: 800, layout_height: 600, canvas: Bounds{width: 800, height: 600}, now_ms: 200}
	view.update() or { panic(err) }
	assert !view.has_held_layout()
	assert view_height.last() == '75%'
}

fn test_hold_timeout_and_rotation() {
	mut view := new_viewport(setup_view()) or { panic(err) }
	view.hold_canvas_height()
	view_sample = Snapshot{layout_width: 600, layout_height: 800, canvas: Bounds{width: 600, height: 800}}
	view.update() or { panic(err) }
	assert view.has_held_layout()
	view.release_canvas_height()
	view_sample = Snapshot{layout_width: 600, layout_height: 400, canvas: Bounds{width: 600, height: 800}, now_ms: 1001}
	view.update() or { panic(err) }
	assert !view.has_held_layout()
}

fn create_and_release_view() {
	view := new_viewport(setup_view()) or { panic(err) }
	assert view.visible_bounds.width == 0
}

fn test_probe_cleanup_and_constructor_failure() {
	create_and_release_view()
	assert view_removed == 4
	assert view_released == 1
	api := setup_view()
	view_fail_attach = true
	if _ := new_viewport(api) { assert false } else { assert err.msg() == 'attach failed' }
	assert view_removed == 4
}

fn test_expired_hold_resamples_after_restoring_css_height() {
	mut view := new_viewport(setup_view()) or { panic(err) }
	view.hold_canvas_height()
	view.release_canvas_height()
	view_sample = Snapshot{layout_width: 800, layout_height: 350, canvas: Bounds{width: 800, height: 600}, now_ms: 2000}
	view_restore_canvas_height = 350
	view.hold_canvas_height()
	assert view_height.last() == '350.0px'
	assert (view.held_layout or { panic('missing fresh hold') }).height == 350
}
