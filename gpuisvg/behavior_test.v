module gpuisvg

import math

fn test_transforms_and_easing() {
	center := Point{10, 20}
	transform := rotate(f32(math.pi / 2)).with_scaling(Size{2, 3}).with_translation(Point{4, 5})
	matrix := transform.into_matrix(center, 2)
	assert math.abs(matrix.a) < 0.00001
	assert math.abs(matrix.b + 3) < 0.00001
	assert math.abs(matrix.c - 2) < 0.00001
	assert math.abs(matrix.a * 20 + matrix.b * 40 + matrix.x - 28) < 0.0001
	assert math.abs(matrix.c * 20 + matrix.d * 40 + matrix.y - 50) < 0.0001
	assert Easing.quadratic.apply(0.5) == 0.25
	assert math.abs(Easing.ease_out_quint.apply(0.5) - 0.96875) < 0.00001
	assert Easing.heartbeat.apply(0.2) > 0.999
}

fn test_timing_alternate_and_fps() {
	timed := new_timed_transformation(1000000000).from(alpha(0.4)).to(scale(Size{1.5, 1.5}).with_alpha(0)).with_scale_easing(.ease_out_quint)
	assert timed.is_animated()
	half := timed.at(500000000)
	assert math.abs(half.scaling.width - 1.484375) < 0.000001
	assert math.abs(half.opacity - 0.2) < 0.000001
	assert timed.at(1000000000) == timed.from_pose
	alternating := timed.alternate()
	assert alternating.at(500000000) == timed.to_pose
	assert alternating.at(750000000) == alternating.at(250000000)
	assert timed.with_max_fps(20).min_frame_interval()? == 50000000
	assert timed.with_max_fps(-1).min_frame_interval() == none
	assert !timed_from(alpha(0.2)).is_animated()
	assert timed_from(alpha(0.2)).at(5000000).opacity == 0.2
}

fn test_paint_source_priority_and_motion() {
	bytes := '<svg/>'.bytes()
	mut icon := svg().path('fallback.svg').external_path('missing.svg').data(&bytes).with_timed_transformation(rotation(1000000000, alpha(0.4)))
	mut style := icon.style()
	style.text_alpha = 0.5
	mut window := WindowAdapter{}
	icon.paint(Bounds{}, mut window)
	assert window.requests.len == 1
	assert window.requests[0].path.starts_with('__binary_svg__')
	assert window.requests[0].animation != none
	assert window.requests[0].alpha == 0.5
	window.reduce_motion = true
	icon.paint(Bounds{}, mut window)
	assert window.requests.len == 2
	assert window.requests[1].animation == none
	assert window.requests[1].alpha == 0.2
	assert bytes == '<svg/>'.bytes()
	assert icon.request_layout(mut window) == 1
	assert icon.prepaint(Bounds{}) != none
}

fn test_missing_external_asset_is_logged() {
	mut icon := svg().external_path('/missing/zed-svg-test.svg')
	mut style := icon.style()
	style.text_alpha = 1
	mut window := WindowAdapter{}
	icon.paint(Bounds{}, mut window)
	assert window.requests.len == 0
	assert window.errors.len == 1
}

fn test_shared_data_keeps_original_bytes() {
	bytes := [u8(1), 2, 3]
	mut icon := svg().data(&bytes)
	mut style := icon.style()
	style.text_alpha = 1
	mut window := WindowAdapter{}
	icon.paint(Bounds{}, mut window)
	stored := window.requests[0].bytes or { panic('missing bytes') }
	assert *stored.get() == bytes
	assert stored.strong_count() >= 2
	assert rust_slice_hash(&bytes) == rust_slice_hash(&[u8(1), 2, 3])
}
