// SPDX-License-Identifier: Apache-2.0
module shadowexample

import modules.gpui.gpuistylemacros

pub struct Shadow implements Owned {}

pub struct Hsla implements Copy {
pub:
	h f32
	s f32
	l f32
	a f32
}

pub struct BoxShadow implements Copy {
pub:
	x             f32
	y             f32
	color         Hsla
	blur_radius   f32
	spread_radius f32
	inset         bool
}

pub struct Style implements Copy {
pub:
	flex              bool
	column            bool
	row               bool
	justify_center    bool
	items_center      bool
	flex_grow         f32
	width_relative    f32
	width_rems        f32
	height_rems       f32
	width_full        bool
	height_full       bool
	rounded_full      bool
	radius_pixels     f32
	border_width      f32
	border_right      f32
	border_top        f32
	border_bottom     f32
	border_color      Hsla
	background        Hsla
	padding_rems      f32
	padding_y_rems    f32
	overflow_y_scroll bool
	text_xs           bool
}

// Div is a consumed render tree, like the source GPUI Div/IntoElement values.
// Its recursive children and shadow vector are owned; inspection borrows them.
pub struct Div implements Owned {
pub mut:
	id       string
	text     string
	style    Style
	shadows  []BoxShadow
	children []Div
}

pub fn base() Div {
	return Div{ style: Style{ width_rems: 4, height_rems: 4, background: Hsla{ l: 1, a: 1 }, rounded_full: true, border_width: 1, border_color: Hsla{ a: 0.1 } } }
}

pub fn square() Div {
	return Div{ style: Style{ width_rems: 4, height_rems: 4, background: Hsla{ l: 1, a: 1 }, border_width: 1, border_color: Hsla{ a: 0.1 } } }
}

pub fn rounded_small() Div { return rounded_shape(4) }

pub fn rounded_medium() Div { return rounded_shape(8) }

pub fn rounded_large() Div { return rounded_shape(12) }

fn rounded_shape(radius f32) Div {
	return Div{ style: Style{ width_rems: 4, height_rems: 4, background: Hsla{ l: 1, a: 1 }, radius_pixels: radius, border_width: 1, border_color: Hsla{ a: 0.1 } } }
}

pub fn (node Div) with_shadows(shadows []BoxShadow) Div {
	mut result := node
	set_shadows(mut result, shadows)
	return result
}

fn set_shadows(mut node Div, shadows []BoxShadow) { node.shadows = shadows }

pub fn example(label string, shape Div) Div {
	return Div{
		style:    Style{ flex: true, column: true, justify_center: true, items_center: true, width_relative: f32(1.0) / f32(6.0), border_right: 1, border_color: Hsla{ a: 1 } }
		children: [
			Div{ style: Style{ flex: true, items_center: true, justify_center: true, flex_grow: 1, padding_y_rems: 3 }, children: [shape] },
			Div{ style: Style{ width_full: true, border_top: 1, border_color: Hsla{ a: 1 }, padding_rems: 0.25, flex: true, items_center: true }, children: [Div{ text: label }] },
		]
	}
}

fn row(children []Div, width_full bool) Div {
	return Div{ style: Style{ border_bottom: 1, border_color: Hsla{ a: 1 }, flex: true, row: true, width_full: width_full }, children: children }
}

fn preset_shadows(name string) []BoxShadow {
	methods := gpuistylemacros.box_shadow_style_methods('') or { panic(err) }
	mut result := []BoxShadow{}
	for index in 0 .. methods.len {
		method := &methods[index]
		if method.name != name { continue }
		for shadow in method.shadows {
			result << BoxShadow{ x: f32(shadow.x), y: f32(shadow.y), color: Hsla{ h: f32(shadow.color.h), s: f32(shadow.color.s), l: f32(shadow.color.l), a: f32(shadow.color.a) }, blur_radius: f32(shadow.blur_radius), spread_radius: f32(shadow.spread_radius) }
		}
		break
	}
	return result
}
