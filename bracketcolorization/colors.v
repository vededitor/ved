// SPDX-License-Identifier: GPL-3.0-or-later
// Bracket highlights, also known as "rainbow brackets".
// Uses tree-sitter queries from brackets.scm to capture bracket pairs,
// and theme accents to colorize those.
module bracketcolorization

import math
import sync.arc

pub const background_apca_light = f32(35.0)
pub const background_apca_dark = f32(30.0)
pub const adjacent_oklab_light = f32(0.10)
pub const adjacent_oklab_dark = f32(0.08)
pub const adjacent_oklab_light_intervention = f32(0.095)
pub const adjacent_oklab_dark_intervention = f32(0.08)
pub const lightness_clamp_min = f32(0.18)
pub const lightness_clamp_max = f32(0.92)

pub fn bracket_colorization_accents(accents &[]Hsla, appearance Appearance, background Hsla, host &Host) arc.Arc[AccentColors] {
	intervention := if appearance == .light {
		adjacent_oklab_light_intervention
	} else {
		adjacent_oklab_dark_intervention
	}
	comfortable := if appearance == .light { adjacent_oklab_light } else { adjacent_oklab_dark }
	contrast := if appearance == .light { background_apca_light } else { background_apca_dark }
	mut adjusted := []Hsla{cap: accents.len}
	for accent in accents {
		adjusted << adjust_color_for_background(accent, background, contrast, host)
	}
	if accents.len < 3 || min_adjacent_oklab_distance(&adjusted, background, host) >= intervention {
		return arc.new(AccentColors{ colors: adjusted })
	}
	reordered := maximize_adjacent_separation(&adjusted, background, host)
	if min_adjacent_oklab_distance(&reordered, background, host) >= comfortable {
		return arc.new(AccentColors{ colors: reordered })
	}
	return arc.new(AccentColors{ colors: adjusted })
}

pub fn maximize_adjacent_separation(accents &[]Hsla, background Hsla, host &Host) []Hsla {
	if accents.len == 0 { return []Hsla{} }
	first := accents[0]
	mut remaining := accents[1..].clone()
	mut order := []Hsla{cap: accents.len}
	order << first
	mut last := first
	for remaining.len > 0 {
		mut position := 0
		for i in 1 .. remaining.len {
			// Rust Iterator::max_by selects the last candidate on equal ordering.
			if compare_candidates(background, last, first, remaining[position], remaining[i], host) <= 0 {
				position = i
			}
		}
		next := remaining[position]
		remaining[position] = remaining[remaining.len - 1]
		remaining.delete_last()
		order << next
		last = next
	}
	return order
}

fn partial_compare(left f32, right f32) int {
	if left < right { return -1 }
	if left > right { return 1 }
	return 0
}

pub fn compare_candidates(background Hsla, last Hsla, first Hsla, left Hsla, right Hsla, host &Host) int {
	comparison := partial_compare(adjacent_distance(last, left, background, host), adjacent_distance(last, right, background, host))
	if comparison != 0 { return comparison }
	return partial_compare(adjacent_distance(first, left, background, host), adjacent_distance(first, right, background, host))
}

pub fn min_adjacent_oklab_distance(accents &[]Hsla, background Hsla, host &Host) f32 {
	mut result := f32(3.4028234663852886e38)
	if accents.len < 2 { return result }
	for i, color in accents {
		distance := adjacent_distance(color, accents[(i + 1) % accents.len], background, host)
		if distance < result { result = distance }
	}
	return result
}

pub fn oklab_distance(left Oklab, right Oklab) f32 {
	dl := left.l - right.l
	da := left.a - right.a
	db := left.b - right.b
	return f32(math.sqrt(dl * dl + da * da + db * db))
}

pub fn adjacent_distance(left Hsla, right Hsla, background Hsla, host &Host) f32 {
	return oklab_distance(host.hsla_to_oklab(host.blend(background, left)), host.hsla_to_oklab(host.blend(background, right)))
}

pub fn adjust_color_for_background(color Hsla, background Hsla, minimum_contrast f32, host &Host) Hsla {
	if background_contrast(color, background, host) >= minimum_contrast { return color }
	original := host.hsla_to_oklab(color)
	darker := adjusted_lightness_candidate(color, background, minimum_contrast, lightness_clamp_min, host)
	lighter := adjusted_lightness_candidate(color, background, minimum_contrast, lightness_clamp_max, host)
	if dark := darker {
		if light := lighter {
			if oklab_distance(original, host.hsla_to_oklab(dark)) <= oklab_distance(original, host.hsla_to_oklab(light)) {
				return dark
			}
			return light
		}
		return dark
	}
	if light := lighter { return light }
	return color
}

pub fn adjusted_lightness_candidate(color Hsla, background Hsla, minimum_contrast f32, target_lightness f32, host &Host) ?Hsla {
	original := host.hsla_to_oklch(color)
	delta := target_lightness - original.l
	if math.abs(delta) <= f32(1.1920928955078125e-7) { return none }
	for step in 1 .. 129 {
		amount := f32(step) / f32(128)
		candidate := host.oklch_to_hsla(Oklch{ l: math.clamp(original.l + delta * amount, f32(0), f32(1)), chroma: original.chroma, hue: original.hue }, color.a)
		if background_contrast(candidate, background, host) >= minimum_contrast { return candidate }
	}
	return none
}

pub fn background_contrast(foreground Hsla, background Hsla, host &Host) f32 {
	return math.abs(host.apca_contrast(host.blend(background, foreground), background))
}
