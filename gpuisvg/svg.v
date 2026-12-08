// SPDX-License-Identifier: Apache-2.0
module gpuisvg

import math
import os
import sync.arc

pub struct Point {
pub:
	x f32
	y f32
}

pub struct Size {
pub:
	width  f32 = 1
	height f32 = 1
}

pub struct Bounds {
pub:
	origin Point
	size   Size
}

pub fn (bounds Bounds) center() Point {
	return Point{bounds.origin.x + bounds.size.width / 2, bounds.origin.y + bounds.size.height / 2}
}

pub struct Matrix {
pub:
	a f32 = 1
	b f32
	c f32
	d f32 = 1
	x f32
	y f32
}

pub struct Transformation {
pub:
	scaling     Size
	translation Point
	rotation    f32
	opacity     f32 = 1
}

pub fn default_transformation() Transformation { return Transformation{} }

pub fn scale(value Size) Transformation { return Transformation{ scaling: value } }

pub fn translate(value Point) Transformation { return Transformation{ translation: value } }

pub fn rotate(value f32) Transformation { return Transformation{ rotation: value } }

pub fn alpha(value f32) Transformation { return Transformation{ opacity: value } }

pub fn (value Transformation) with_alpha(opacity f32) Transformation {
	return Transformation{ ...value, opacity: opacity }
}

pub fn (value Transformation) alpha_factor() f32 { return value.opacity }

pub fn (value Transformation) with_scaling(scaling Size) Transformation {
	return Transformation{ ...value, scaling: scaling }
}

pub fn (value Transformation) with_translation(translation Point) Transformation {
	return Transformation{ ...value, translation: translation }
}

pub fn (value Transformation) with_rotation(rotation f32) Transformation {
	return Transformation{ ...value, rotation: rotation }
}

pub fn (value Transformation) into_matrix(center Point, scale_factor f32) Matrix {
	// Note: if you read this as a sequence of matrix multiplications, start from the bottom
	sine := f32(math.sin(f64(value.rotation)))
	cosine := f32(math.cos(f64(value.rotation)))
	a := cosine * value.scaling.width
	b := -sine * value.scaling.height
	c := sine * value.scaling.width
	d := cosine * value.scaling.height
	return Matrix{
		a: a
		b: b
		c: c
		d: d
		x: (center.x + value.translation.x - a * center.x - b * center.y) * scale_factor
		y: (center.y + value.translation.y - c * center.x - d * center.y) * scale_factor
	}
}

pub enum Easing {
	linear
	quadratic
	ease_in_out
	ease_out_quint
	heartbeat
}

pub fn (easing Easing) apply(delta f32) f32 {
	return match easing {
		.linear { delta }
		.quadratic { delta * delta }
		.ease_in_out {
			if delta < 0.5 {
				2 * delta * delta
			} else {
				x := -2 * delta + 2
				1 - x * x / 2
			}
		}
		.ease_out_quint {
			x := 1 - delta
			1 - x * x * x * x * x
		}
		.heartbeat {
			a := (delta - f32(0.2)) / f32(0.06)
			b := (delta - f32(0.4)) / f32(0.05)
			f32(math.exp(f64(-a * a))) + f32(0.58) * f32(math.exp(f64(-b * b)))
		}
	}
}

pub struct TimedTransformation {
pub:
	period_ns          u64
	from_pose          Transformation
	to_pose            Transformation
	scale_easing       Easing
	translation_easing Easing
	rotation_easing    Easing
	alpha_easing       Easing
	alternating        bool
	frame_interval     ?u64
}

pub fn new_timed_transformation(period_ns u64) TimedTransformation {
	return TimedTransformation{ period_ns: period_ns }
}

pub fn rotation(period_ns u64, from Transformation) TimedTransformation {
	return new_timed_transformation(period_ns).from(from).to(from.with_rotation(from.rotation + f32(2 * math.pi)))
}

pub fn (value &TimedTransformation) is_animated() bool {
	return value.period_ns != 0 && value.from_pose != value.to_pose
}

pub fn (value TimedTransformation) from(pose Transformation) TimedTransformation {
	return TimedTransformation{ ...value, from_pose: pose }
}

pub fn (value TimedTransformation) to(pose Transformation) TimedTransformation {
	return TimedTransformation{ ...value, to_pose: pose }
}

pub fn (value TimedTransformation) with_easing(easing Easing) TimedTransformation {
	return TimedTransformation{ ...value, scale_easing: easing, translation_easing: easing, rotation_easing: easing, alpha_easing: easing }
}

pub fn (value TimedTransformation) with_scale_easing(easing Easing) TimedTransformation {
	return TimedTransformation{ ...value, scale_easing: easing }
}

pub fn (value TimedTransformation) with_translation_easing(easing Easing) TimedTransformation {
	return TimedTransformation{ ...value, translation_easing: easing }
}

pub fn (value TimedTransformation) with_rotation_easing(easing Easing) TimedTransformation {
	return TimedTransformation{ ...value, rotation_easing: easing }
}

pub fn (value TimedTransformation) with_alpha_easing(easing Easing) TimedTransformation {
	return TimedTransformation{ ...value, alpha_easing: easing }
}

pub fn (value TimedTransformation) alternate() TimedTransformation {
	return TimedTransformation{ ...value, alternating: true }
}

pub fn (value TimedTransformation) with_max_fps(max_fps f32) TimedTransformation {
	if math.is_nan(f64(max_fps)) || math.is_inf(f64(max_fps), 0) || max_fps <= 0 { return value }
	// Rust Duration::from_secs_f64 rounds to the nearest nanosecond.
	return TimedTransformation{ ...value, frame_interval: u64(math.round(1e9 / f64(max_fps))) }
}

pub fn (value &TimedTransformation) min_frame_interval() ?u64 { return value.frame_interval }

fn interpolate(from f32, to f32, easing Easing, delta f32) f32 {
	return from + (to - from) * easing.apply(delta)
}

pub fn (value &TimedTransformation) at(elapsed_ns u64) Transformation {
	if value.period_ns == 0 { return value.from_pose }
	mut delta := f32(f64(elapsed_ns % value.period_ns) / 1e9) / f32(f64(value.period_ns) / 1e9)
	if value.alternating { delta = 1 - math.abs(2 * delta - 1) }
	from := value.from_pose
	to := value.to_pose
	return Transformation{
		scaling:     Size{interpolate(from.scaling.width, to.scaling.width, value.scale_easing, delta), interpolate(from.scaling.height, to.scaling.height, value.scale_easing, delta)}
		translation: Point{interpolate(from.translation.x, to.translation.x, value.translation_easing, delta), interpolate(from.translation.y, to.translation.y, value.translation_easing, delta)}
		rotation:    interpolate(from.rotation, to.rotation, value.rotation_easing, delta)
		opacity:     interpolate(from.opacity, to.opacity, value.alpha_easing, delta)
	}
}

pub fn timed_from(transformation Transformation) TimedTransformation {
	return new_timed_transformation(0).from(transformation).to(transformation)
}

// Missing GPUI window/style services are represented by typed paint requests. A
// native adapter consumes requests and executes layout, hit testing and painting.
pub struct Style {
pub mut:
	text_alpha ?f32
}

pub struct Interactivity {
pub mut:
	element_id ?string
	source     string
	base_style Style
}

pub struct Hitbox {
pub:
	bounds Bounds
}

pub struct PaintRequest {
pub:
	bounds    Bounds
	path      string
	bytes     ?arc.Arc[[]u8]
	matrix    Matrix
	animation ?TimedTransformation
	alpha     f32
}

pub struct WindowAdapter {
pub mut:
	scale_factor   f32 = 1
	reduce_motion  bool
	next_layout_id int
	requests       []PaintRequest
	errors         []string
}

pub struct Svg {
mut:
	interactivity_value Interactivity
	transformation      ?TimedTransformation
	path_value          ?string
	external_path_value ?string
	data_value          ?arc.Arc[[]u8]
	data_path           ?string
}

pub fn svg() Svg { return Svg{} }

pub fn (value Svg) path(path string) Svg {
	mut next := value
	next.path_value = path
	return next
}

pub fn (value Svg) external_path(path string) Svg {
	mut next := value
	next.external_path_value = path
	return next
}

pub fn (value Svg) data(bytes &[]u8) Svg {
	// Generate a unique deterministic path based on the data hash for caching
	hash := rust_slice_hash(bytes)
	mut next := value
	next.data_value = arc.new(bytes.clone())
	next.data_path = '__binary_svg__${hash}'
	return next
}

pub fn (value Svg) with_transformation(transformation Transformation) Svg {
	mut next := value
	next.transformation = timed_from(transformation)
	return next
}

pub fn (value Svg) with_timed_transformation(transformation TimedTransformation) Svg {
	mut next := value
	next.transformation = transformation
	return next
}

pub fn (value &Svg) id() ?string {
	if value.interactivity_value.element_id != none {
		return value.interactivity_value.element_id.clone()
	}
	return none
}

pub fn (value &Svg) source_location() string { return value.interactivity_value.source.clone() }

pub fn (mut value Svg) request_layout(mut window WindowAdapter) int {
	window.next_layout_id++
	return window.next_layout_id
}

pub fn (mut value Svg) prepaint(bounds Bounds) ?Hitbox { return Hitbox{ bounds: bounds } }

pub fn (mut value Svg) paint(bounds Bounds, mut window WindowAdapter) {
	color_alpha := value.interactivity_value.base_style.text_alpha or { return }
	mut animation := ?TimedTransformation(none)
	mut pose := ?Transformation(none)
	if timed := value.transformation {
		pose = timed.from_pose
		if timed.is_animated() && !window.reduce_motion { animation = timed }
	}
	// Without an animation, such as with reduced motion, the SVG is
	// drawn at its starting transformation.
	mut transformation := Matrix{}
	if start := pose { transformation = start.into_matrix(bounds.center(), window.scale_factor) }
	// The scene applies an animated sprite's alpha before each present,
	// on top of the color it is inserted with.
	mut opacity := f32(1)
	if animation == none {
		if start := pose { opacity = start.alpha_factor() }
	}
	if value.data_value != none {
		bytes := value.data_value.clone()
		if value.data_path != none {
			path := value.data_path.clone()
			window.requests << PaintRequest{ bounds: bounds, path: path.clone(), bytes: bytes.clone(), matrix: transformation, animation: animation, alpha: color_alpha * opacity }
			return
		}
	}
	if value.external_path_value != none {
		path := value.external_path_value.clone()
		bytes := load(path.clone()) or {
			window.errors << err.msg()
			return
		}
		window.requests << PaintRequest{ bounds: bounds, path: path.clone(), bytes: bytes, matrix: transformation, animation: animation, alpha: color_alpha * opacity }
	} else if value.path_value != none {
		path := value.path_value.clone()
		window.requests << PaintRequest{ bounds: bounds, path: path.clone(), matrix: transformation, animation: animation, alpha: color_alpha * opacity }
	}
}

pub fn (mut value Svg) style() &Style { return &value.interactivity_value.base_style }

pub fn (mut value Svg) interactivity() &Interactivity { return &value.interactivity_value }

pub fn load(source string) !arc.Arc[[]u8] {
	bytes := os.read_bytes(source)!
	return arc.new(bytes)
}

// Rust DefaultHasher currently uses SipHash-1-3 with zero keys. Hash for a
// byte slice prefixes its length as a native usize; the source target is 64 bit.
fn rotate_left(value u64, count u32) u64 { return (value << count) | (value >> (64 - count)) }

fn sip_round(mut state []u64) {
	state[0] += state[1]
	state[1] = rotate_left(state[1], 13)
	state[1] ^= state[0]
	state[0] = rotate_left(state[0], 32)
	state[2] += state[3]
	state[3] = rotate_left(state[3], 16)
	state[3] ^= state[2]
	state[0] += state[3]
	state[3] = rotate_left(state[3], 21)
	state[3] ^= state[0]
	state[2] += state[1]
	state[1] = rotate_left(state[1], 17)
	state[1] ^= state[2]
	state[2] = rotate_left(state[2], 32)
}

pub fn rust_slice_hash(bytes &[]u8) u64 {
	mut state := [u64(0x736f6d6570736575), 0x646f72616e646f6d, 0x6c7967656e657261, 0x7465646279746573]
	length := u64(bytes.len)
	state[3] ^= length
	sip_round(mut state)
	state[0] ^= length
	mut index := 0
	for index + 8 <= bytes.len {
		mut word := u64(0)
		for offset in 0 .. 8 { word |= u64(bytes[index + offset]) << u32(offset * 8) }
		state[3] ^= word
		sip_round(mut state)
		state[0] ^= word
		index += 8
	}
	mut last := u64((bytes.len + 8) & 255) << 56
	for offset in 0 .. bytes.len - index { last |= u64(bytes[index + offset]) << u32(offset * 8) }
	state[3] ^= last
	sip_round(mut state)
	state[0] ^= last
	state[2] ^= 0xff
	for _ in 0 .. 3 { sip_round(mut state) }
	return state[0] ^ state[1] ^ state[2] ^ state[3]
}
