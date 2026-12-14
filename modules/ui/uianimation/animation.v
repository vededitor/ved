// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/ui/src/styles/animation.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module uianimation

import modules.gpui.gpuicolor

pub enum AnimationDuration {
	instant = 50
	fast = 150
	slow = 300
}

pub fn (duration AnimationDuration) duration() u64 { return u64(duration) }
pub fn (duration AnimationDuration) into_duration() u64 { return duration.duration() }

pub enum AnimationDirection { from_bottom from_left from_right from_top }

// The native GPUI element is represented by its owned element identity and
// style. An animation consumes that element, just as Rust's self parameter does.
// Native hosts retain the opaque child id in their own element registry.
pub struct Element implements IClone {
pub:
	id ?string
	native_child u64
pub mut:
	style Style
}

pub struct Style implements IClone {
pub mut:
	absolute bool
	width f32
	height f32
	left ?f32
	right ?f32
	top ?f32
	bottom ?f32
	opacity ?f32
	background gpuicolor.Hsla
	rounded string
}

pub struct AnimationId implements IClone {
pub:
	parent ?string
	name string
}

pub struct AnimationElement {
pub:
	element Element
	id AnimationId
	duration_ms u64
	easing string
	direction AnimationDirection
	fade_in bool
}

pub fn (element Element) animate_in(direction AnimationDirection, fade_in bool) AnimationElement {
	name := match direction {
		.from_bottom { 'animate_from_bottom' }
		.from_left { 'animate_from_left' }
		.from_right { 'animate_from_right' }
		.from_top { 'animate_from_top' }
	}
	parent := if id := element.id { ?string(id.clone()) } else { ?string(none) }
	return AnimationElement{
		element: element
		id: AnimationId{parent: parent, name: name}
		duration_ms: AnimationDuration.fast.into_duration()
		easing: 'ease_out_quint'
		direction: direction
		fade_in: fade_in
	}
}

pub fn (element Element) animate_in_from_bottom(fade bool) AnimationElement { return element.animate_in(.from_bottom, fade) }
pub fn (element Element) animate_in_from_left(fade bool) AnimationElement { return element.animate_in(.from_left, fade) }
pub fn (element Element) animate_in_from_right(fade bool) AnimationElement { return element.animate_in(.from_right, fade) }
pub fn (element Element) animate_in_from_top(fade bool) AnimationElement { return element.animate_in(.from_top, fade) }

// delta is the eased phase supplied to the original animation closure. The
// closure intentionally does not clamp it. A frame owns an independent style.
pub fn (animation &AnimationElement) frame(delta f32) Element {
	mut element := animation.element.clone()
	start_opacity := f32(0.4)
	start_pos := f32(0)
	end_pos := f32(40)
	if animation.fade_in {
		element.style.opacity = start_opacity + delta * (1 - start_opacity)
	}
	position := start_pos + delta * (end_pos - start_pos)
	match animation.direction {
		.from_bottom { element.style.bottom = position }
		.from_left { element.style.left = position }
		.from_right { element.style.right = position }
		.from_top { element.style.top = position }
	}
	return element
}

// GPUI's ease_out_quint is the only external easing dependency in this source.
pub fn ease_out_quint(phase f32) f32 {
	t := 1 - phase
	return 1 - t * t * t * t * t
}

// Don't use this directly, it only exists to show animation previews
pub struct Animation {}
pub fn scope() string { return 'Utilities' }
pub fn description() string { return 'Demonstrates various animation patterns and transitions available in the UI system.' }

pub struct Theme {
pub:
	text gpuicolor.Hsla
	border gpuicolor.Hsla
}
pub struct ContainerStyle implements IClone {
pub:
	width f32
	height f32
	relative bool = true
	horizontal_flex bool = true
	justify_center bool = true
	background gpuicolor.Hsla
	border_width f32 = 1
	border_color gpuicolor.Hsla
	rounded string = 'small'
}
pub struct PreviewCase {
pub:
	title string
	container ContainerStyle
	animation AnimationElement
}
pub struct PreviewGroup {
pub:
	title string
	cases []PreviewCase
}
pub struct Preview {
pub:
	vertical_flex bool = true
	gap_rems f32 = 1.5
	groups []PreviewGroup
}

pub fn preview(theme &Theme) Preview {
	container_size := f32(128)
	element_size := f32(32)
	offset := container_size / 2 - element_size / 2
	container := ContainerStyle{width: container_size, height: container_size,
		background: theme.text.opacity(0.05), border_color: theme.border}
	directions := [AnimationDirection.from_bottom, .from_top, .from_left, .from_right]
	labels := ['From Bottom', 'From Top', 'From Left', 'From Right']
	suffixes := ['bottom', 'top', 'left', 'right']
	colors := [gpuicolor.red(), gpuicolor.blue(), gpuicolor.green(), gpuicolor.yellow()]
	mut groups := []PreviewGroup{}
	for fade in [false, true] {
		mut cases := []PreviewCase{}
		for index, direction in directions {
			id := if fade { 'fade-animate-in-from-${suffixes[index]}' } else { 'animate-in-from-${suffixes[index]}' }
			element := Element{id: id, style: Style{
				absolute: true, width: element_size, height: element_size,
				left: if index < 2 { ?f32(offset) } else { none },
				top: if index >= 2 { ?f32(offset) } else { none },
				rounded: 'medium', background: colors[index]
			}}
			cases << PreviewCase{title: labels[index].clone(), container: container.clone(),
				animation: element.animate_in(direction, fade)}
		}
		groups << PreviewGroup{title: if fade { 'Fade and Animate In' } else { 'Animate In' }, cases: cases}
	}
	return Preview{groups: groups}
}

// Typed placeholder for the missing GPUI painter. All animation calculations
// and preview styles have already been resolved before this call.
pub interface Painter { paint(preview &Preview) ! }
pub struct MissingPainter {}
pub fn (_ &MissingPainter) paint(_ &Preview) ! { return error('GPUI animation painter is not connected') }
