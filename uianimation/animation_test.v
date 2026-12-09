// vtest vflags: -ownership
module uianimation

import math

fn test_durations_identity_and_consuming_builders() {
	assert AnimationDuration.instant.duration() == 50
	assert AnimationDuration.fast.into_duration() == 150
	assert AnimationDuration.slow.duration() == 300
	plain := Element{}.animate_in_from_left(false)
	assert plain.id.parent == none
	assert plain.id.name == 'animate_from_left'
	owned := Element{id: 'child'.to_owned()}.animate_in_from_bottom(true)
	assert owned.id.parent or { panic('missing id') } == 'child'
	assert owned.id.name == 'animate_from_bottom'
	assert owned.duration_ms == 150
	// An explicitly empty element identity is still Some("") in GPUI.
	empty_id := Element{id: ''.to_owned()}.animate_in_from_top(false)
	assert empty_id.id.parent != none
	assert empty_id.id.parent or { panic('empty identity lost') } == ''
}

fn test_animation_closure_for_every_direction_and_fade() {
	directions := [AnimationDirection.from_bottom, .from_left, .from_right, .from_top]
	for direction in directions {
		animation := Element{id: 'frame'.to_owned(), style: Style{opacity: 0.7}}.animate_in(direction, true)
		frame := animation.frame(0.5)
		assert math.abs((frame.style.opacity or { panic('opacity') }) - 0.7) < 0.00001
		position := match direction {
			.from_bottom { frame.style.bottom }
			.from_left { frame.style.left }
			.from_right { frame.style.right }
			.from_top { frame.style.top }
		}
		assert position or { panic('position') } == 20
		assert animation.element.style.bottom == none
	}
	no_fade := Element{style: Style{opacity: 0.2}}.animate_in_from_right(false)
	assert (no_fade.frame(1).style.opacity or { panic('opacity') }) == 0.2
	assert ease_out_quint(0) == 0
	assert ease_out_quint(1) == 1
	assert ease_out_quint(0.5) == 0.96875
}

fn test_preview_preserves_all_eight_cases_and_geometry() {
	preview := preview(&Theme{})
	assert preview.groups.len == 2
	assert preview.groups[0].cases.len == 4
	assert preview.groups[1].cases.len == 4
	assert preview.groups[0].cases[0].container.width == 128
	assert preview.groups[0].cases[0].animation.element.style.left == ?f32(48)
	assert preview.groups[1].cases[2].animation.element.style.top == ?f32(48)
	assert preview.groups[1].cases[3].animation.fade_in
	assert preview.groups[1].cases[3].animation.element.id == ?string('fade-animate-in-from-right')
	missing := MissingPainter{}
	missing.paint(&preview) or { assert err.msg().contains('not connected'); return }
	assert false
}
