// vtest vflags: -ownership
module apcacontrast

import math

fn close(actual f32, expected f32, tolerance f32) {
	assert math.abs(actual - expected) <= tolerance, '${actual} != ${expected}'
}

fn test_signed_endpoints_and_polarity() {
	black := Hsla{ a: 1 }
	white := Hsla{ l: 1, a: 1 }
	close(apca_contrast(black, white), 106.04067, 0.0001)
	close(apca_contrast(white, black), -107.88473, 0.0001)
	assert math.abs(apca_contrast(black, white) + apca_contrast(white, black)) > 1
}

fn test_equal_near_black_and_low_contrast_rollout() {
	gray := Hsla{ l: 0.5, a: 1 }
	assert apca_contrast(gray, gray) == 0
	assert apca_contrast(Hsla{}, Hsla{ l: 0.0001 }) == 0
	assert apca_contrast(gray, Hsla{ l: 0.51 }) == 0
	assert apca_contrast(Hsla{ l: 0.51 }, gray) == 0
}

fn test_luminance_primaries_and_rounding_clamp() {
	constants := default_constants()
	close(srgb_to_y(Hsla{}, &constants), 0, 0.000001)
	close(srgb_to_y(Hsla{ l: 1 }, &constants), 1, 0.000001)
	close(srgb_to_y(Hsla{ s: 1, l: 0.5 }, &constants), 0.2126729, 0.000001)
	close(srgb_to_y(Hsla{ h: f32(1) / 3, s: 1, l: 0.5 }, &constants), 0.7151522, 0.000001)
	close(srgb_to_y(Hsla{ h: f32(2) / 3, s: 1, l: 0.5 }, &constants), 0.0721750, 0.000001)
	// The #5f0000 regression needs the source GPUI clamp before fractional powf.
	dark_red := Hsla{ s: 1, l: f32(95) / 255 / 2, a: 1 }
	assert !math.is_nan(f64(srgb_to_y(dark_red, &constants)))
	assert dark_red.to_rgb().g == 0
}

fn test_rgb_sectors_and_clamping() {
	expected := [Rgba{ r: 1 }, Rgba{ r: 1, g: 1 }, Rgba{ g: 1 }, Rgba{ g: 1, b: 1 }, Rgba{ b: 1 },
		Rgba{ r: 1, b: 1 }, Rgba{ r: 1 }]!
	for i, rgb in expected {
		actual := Hsla{ h: f32(i) / 6, s: 1, l: 0.5 }.to_rgb()
		close(actual.r, rgb.r, 0.000001)
		close(actual.g, rgb.g, 0.000001)
		close(actual.b, rgb.b, 0.000001)
	}
	outside := Hsla{ s: 2, l: 0.5, a: 0.25 }.to_rgb()
	assert outside.r == 1 && outside.g == 0 && outside.b == 0
	assert outside.a == 0.25
}

fn test_copy_colors_and_borrowed_constants_remain_usable() {
	color := Hsla{ h: 0.3, s: 0.5, l: 0.6, a: 1 }
	copy := color
	constants := default_constants()
	first := srgb_to_y(color, &constants)
	second := srgb_to_y(color, &constants)
	assert first == second && copy == color
	assert constants.main_trc == f32(2.4)
}

fn test_alpha_does_not_change_contrast() {
	one := Hsla{ h: 0.1, s: 0.8, l: 0.3, a: 1 }
	zero := Hsla{ h: one.h, s: one.s, l: one.l, a: 0 }
	background := Hsla{ l: 0.9, a: 1 }
	assert apca_contrast(one, background) == apca_contrast(zero, background)
}

fn test_nonpositive_threshold_and_sufficient_foreground() {
	foreground := Hsla{ h: 0.2, s: 0.7, l: 0.5, a: 0.4 }
	assert ensure_minimum_contrast(foreground, foreground, 0) == foreground
	assert ensure_minimum_contrast(foreground, foreground, -10) == foreground
	black := Hsla{ a: 0.3 }
	assert ensure_minimum_contrast(black, Hsla{ l: 1 }, 45) == black
}

fn test_binary_search_preserves_hue_saturation_and_alpha() {
	foreground := Hsla{ h: 0.2, s: 0.35, l: 0.55, a: 0.42 }
	dark := adjust_lightness_for_contrast(foreground, Hsla{ l: 1 }, 60)
	light := adjust_lightness_for_contrast(foreground, Hsla{}, 60)
	assert dark.l < foreground.l && light.l > foreground.l
	assert dark.h == foreground.h && dark.s == foreground.s && dark.a == foreground.a
	assert light.h == foreground.h && light.s == foreground.s && light.a == foreground.a
	close(math.abs(apca_contrast(dark, Hsla{ l: 1 })), 60, 1)
	close(math.abs(apca_contrast(light, Hsla{})), 60, 1)
}

fn test_achievable_threshold_is_met() {
	for lightness in [f32(0), 0.1, 0.5, 0.9, f32(250) / 255, 1] {
		background := Hsla{ l: lightness, a: 1 }
		foreground := Hsla{ h: 0.6, s: 0.4, l: lightness, a: 0.73 }
		for threshold in [f32(15), 45, 60] {
			adjusted := ensure_minimum_contrast(foreground, background, threshold)
			assert math.abs(apca_contrast(adjusted, background)) >= threshold
			assert adjusted.a == foreground.a
		}
	}
}

fn test_unattainable_threshold_extreme_and_grayscale_fallback() {
	foreground := Hsla{ h: 0.6, s: 0.9, l: 0.5, a: 0.37 }
	assert ensure_minimum_contrast(foreground, Hsla{}, 1000) == Hsla{ l: 1, a: 0.37 }
	assert ensure_minimum_contrast(foreground, Hsla{ l: 1 }, 1000) == Hsla{ a: 0.37 }
	grayscale := adjust_lightness_and_saturation_for_contrast(foreground, Hsla{}, 1000)
	assert grayscale.h == foreground.h && grayscale.l == foreground.l
	assert grayscale.s == 0 && grayscale.a == foreground.a
}
