// SPDX-License-Identifier: Apache-2.0
// Translated from crates/gpui/examples/animation.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module gpuianimationexample

import math
import os

pub const arrow_circle_svg = 'examples/image/arrow_circle.svg'
pub const minimum_damping = f32(2)
pub const maximum_damping = f32(32)
pub const damping_slider_width = f32(224)

pub struct Assets {}

pub struct AssetBytes {
pub:
	present bool
	bytes   []u8
}

pub fn (_ &Assets) load(path &string) !AssetBytes {
	return AssetBytes{ present: true, bytes: os.read_bytes(*path)! }
}

pub fn (_ &Assets) list(path &string) ![]string {
	entries := os.ls(*path)!
	mut result := []string{}
	for entry in entries {
		result << os.join_path(*path, entry)
	}
	return result
}

pub struct DampingDrag {
pub:
	start_position f32
	start_damping  f32
}

pub struct AnimationExample {
pub mut:
	spring_phase        u8
	spring_damping      f32 = 14
	spring_damping_drag ?DampingDrag
}

pub struct EventContext {
pub mut:
	propagation_stopped bool
	notifications       int
}

pub enum Event {
	advance_phase
	controls_click
	damping_mouse_down
	damping_mouse_move
	damping_mouse_up
	damping_mouse_up_out
}

// dispatch_event preserves the source's listener captures as a mutable borrow
// of the view. No callback owns or copies the view itself.
pub fn (mut view AnimationExample) dispatch_event(event Event, x f32, mut cx EventContext) {
	match event {
		.advance_phase {
			view.spring_phase = (view.spring_phase + 1) % 3
			cx.notifications++
		}
		.controls_click { cx.propagation_stopped = true }
		.damping_mouse_down {
			view.spring_damping_drag = DampingDrag{x, view.spring_damping}
			cx.propagation_stopped = true
		}
		.damping_mouse_move {
			if drag := view.spring_damping_drag {
				delta := (x - drag.start_position) / damping_slider_width
				view.spring_damping = math.clamp(drag.start_damping + delta *
					(maximum_damping - minimum_damping), minimum_damping, maximum_damping)
				cx.propagation_stopped = true
				cx.notifications++
			}
		}
		.damping_mouse_up, .damping_mouse_up_out {
			view.spring_damping_drag = none
			cx.propagation_stopped = true
		}
	}
}

pub enum AnimationKind {
	none
	spring_position
	spring_phase
	rotation
}

pub struct AnimationDescription implements IClone {
pub:
	id               string
	kind             AnimationKind
	stiffness        f32
	damping          f32
	mass             f32
	target           f32
	epsilon          f32
	duration_seconds f32
	repeat           bool
	easing           string
}

// Element is the typed GPUI adapter boundary. Styles, hierarchy, listeners and
// animation closures remain explicit and executable without a native window.
pub struct Element implements IClone {
pub:
	kind           string = 'div'
	id             string
	text           string
	styles         []string
	children       []Element
	events         []Event
	animation      AnimationDescription
	debug_selector string
}

pub struct PhaseStyle {
pub:
	width f32
	color u32
}

fn interpolate_color(left u32, right u32, fraction f32) u32 {
	t := math.clamp(fraction, f32(0), f32(1))
	mut result := u32(0)
	for shift in [24, 16, 8, 0] {
		a := f32((left >> shift) & 255)
		b := f32((right >> shift) & 255)
		result |= u32(math.round(a + (b - a) * t)) << shift
	}
	return result
}

// phase_style implements the source spring-phase closure. Width extrapolates;
// its color interpolation clamps independently at each color endpoint.
pub fn phase_style(phase f32) PhaseStyle {
	if phase <= 1 {
		return PhaseStyle{48 + phase * 176, interpolate_color(0xf97316ff, 0x22c55eff, phase)}
	}
	return PhaseStyle{224 + (phase - 1) * -128, interpolate_color(0x22c55eff, 0xa855f7ff, phase - 1)}
}

pub fn rotation_turns(delta f32) f32 {
	return delta
}

pub fn (view &AnimationExample) render() Element {
	position := f32(98) * f32(view.spring_phase)
	ratio := view.spring_damping / (2 * f32(math.sqrt(170)))
	fraction := (view.spring_damping - minimum_damping) / (maximum_damping - minimum_damping)
	return Element{
		styles:   ['flex', 'flex_col', 'size_full', 'bg:white', 'text_color:black', 'justify_around']
		children: [Element{
			styles:   ['flex', 'flex_col', 'size_full', 'justify_around']
			children: [Element{
				id:       'content'
				styles:   ['flex', 'flex_col', 'h:150px', 'overflow_y_scroll', 'w_full', 'flex_1',
					'justify_center', 'items_center', 'text_xl', 'gap_4']
				children: [Element{ text: 'Hello Animation' }, Element{
					id:       'spring-demo'
					styles:   ['flex', 'flex_col', 'gap_2', 'p_2', 'w:240px', 'rounded_md',
						'bg:00000010', 'cursor_pointer']
					events:   [.advance_phase]
					children: [Element{
						text: 'Target phase ${view.spring_phase}: click rapidly to redirect momentum'
					}, Element{
						id:       'spring-damping-controls'
						styles:   ['flex', 'flex_col', 'gap_1', 'text_sm']
						events:   [.controls_click]
						children: [Element{
							text: 'Drag damping: ${view.spring_damping:.1f} (ζ ${ratio:.2f})'
						}, Element{
							id:       'spring-damping'
							styles:   ['relative', 'h:20px', 'w:224px', 'cursor_pointer']
							events:   [.damping_mouse_down, .damping_mouse_move, .damping_mouse_up,
								.damping_mouse_up_out]
							children: [Element{
								styles: ['absolute', 'top:8px', 'h:4px', 'w_full', 'rounded_full',
									'bg:00000030']
							}, Element{
								styles: ['absolute', 'top:8px', 'h:4px', 'w_relative:${fraction}',
									'rounded_full', 'bg:3b82f6ff']
							}, Element{
								styles: ['absolute', 'top:3px', 'left_relative:${fraction}', 'ml:-7px',
									'size:14px', 'rounded_full', 'bg:2563ebff']
							}]
						}]
					}, Element{
						styles:   ['relative', 'h:32px', 'w_full']
						children: [Element{
							styles:         ['absolute', 'top_1', 'size:24px', 'rounded_full',
								'bg:3b82f6ff', 'cursor_pointer']
							debug_selector: 'spring-position'
							animation:      AnimationDescription{
								id:        'spring-position'
								kind:      .spring_position
								stiffness: 170
								damping:   view.spring_damping
								mass:      1
								target:    position
								epsilon:   0.25
							}
						}]
					}, Element{
						styles:    ['h:24px', 'rounded_sm']
						animation: AnimationDescription{
							id:        'spring-phase'
							kind:      .spring_phase
							stiffness: 170
							damping:   view.spring_damping
							mass:      1
							target:    f32(view.spring_phase)
							epsilon:   0.001
						}
					}]
				}, Element{
					kind:      'svg'
					styles:    ['size_20', 'overflow_hidden', 'path:${arrow_circle_svg}',
						'text_color:black']
					animation: AnimationDescription{
						id:               'image_circle'
						kind:             .rotation
						duration_seconds: 2
						repeat:           true
						easing:           'bounce(ease_in_out)'
					}
				}]
			}, Element{
				styles:   ['flex', 'h:64px', 'w_full', 'p_2', 'justify_center', 'items_center',
					'border_t_1', 'border_color:black@0.1', 'bg:black@0.05']
				children: [Element{ text: 'Other Panel' }]
			}]
		}]
	}
}

pub struct WindowOptions {
pub:
	width    f32  = 300
	height   f32  = 300
	centered bool = true
}

// The content factory is passed into the native window operation. Its mutable
// context borrow keeps activation inside that operation and before creating the
// view, as in the source's open_window callback.
pub struct WindowContentFactory {}

pub interface WindowContext {
mut:
	activate(ignoring_other_apps bool)
}

pub fn (_ WindowContentFactory) build(mut cx WindowContext) AnimationExample {
	cx.activate(false)
	return AnimationExample{}
}

// ApplicationHost stands in for gpui_platform and example_support/fonts.rs.
// install_assets transfers the provider before the application startup callback.
pub interface ApplicationHost {
mut:
	install_assets(assets Assets)
	load_fonts() bool
	open_window(options WindowOptions, content WindowContentFactory) !
	web_init()
}

pub fn run_example(mut app ApplicationHost) ! {
	app.install_assets(Assets{})
	if !app.load_fonts() {
		return
	}
	app.open_window(WindowOptions{}, WindowContentFactory{})!
}

pub fn main_example(mut app ApplicationHost) ! {
	run_example(mut app)!
}

pub fn start(mut app ApplicationHost) ! {
	app.web_init()
	run_example(mut app)!
}
