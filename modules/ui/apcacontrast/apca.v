// SPDX-License-Identifier: GPL-3.0-or-later
// Port of crates/ui/src/utils/apca_contrast.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module apcacontrast

import math

/// APCA (Accessible Perceptual Contrast Algorithm) constants
/// Based on APCA 0.0.98G-4g W3 compatible constants
/// https://github.com/Myndex/apca-w3
// Rust does not derive Copy for this scalar-only struct. Owned preserves that
// distinction; luminance calculations borrow it instead of consuming it.
struct ApcaConstants implements Owned {
	// Main TRC exponent for monitor perception
	main_trc f32

	// sRGB coefficients
	s_rco f32
	s_gco f32
	s_bco f32

	// G-4g constants for use with 2.4 exponent
	norm_bg  f32
	norm_txt f32
	rev_txt  f32
	rev_bg   f32

	// G-4g Clamps and Scalers
	blk_thrs      f32
	blk_clmp      f32
	scale_bow     f32
	scale_wob     f32
	lo_bow_offset f32
	lo_wob_offset f32
	delta_y_min   f32
	lo_clip       f32
}

fn default_constants() ApcaConstants {
	return ApcaConstants{
		main_trc:      2.4
		s_rco:         0.2126729
		s_gco:         0.7151522
		s_bco:         0.0721750
		norm_bg:       0.56
		norm_txt:      0.57
		rev_txt:       0.62
		rev_bg:        0.65
		blk_thrs:      0.022
		blk_clmp:      1.414
		scale_bow:     1.14
		scale_wob:     1.14
		lo_bow_offset: 0.027
		lo_wob_offset: 0.027
		delta_y_min:   0.0005
		lo_clip:       0.1
	}
}

/// Calculates the perceptual lightness contrast using APCA.
/// Returns a value between approximately -108 and 106.
/// Negative values indicate light text on dark background.
/// Positive values indicate dark text on light background.
///
/// The APCA algorithm is more perceptually accurate than WCAG 2.x,
/// especially for dark mode interfaces. Key improvements include:
/// - Better accuracy for dark backgrounds
/// - Polarity-aware (direction matters)
/// - Perceptually uniform across the range
///
/// Common APCA Lc thresholds per ARC Bronze Simple Mode:
/// https://readtech.org/ARC/tests/bronze-simple-mode/
/// - Lc 45: Minimum for large fluent text (36px+)
/// - Lc 60: Minimum for other content text
/// - Lc 75: Minimum for body text
/// - Lc 90: Preferred for body text
///
/// Most terminal themes use colors with APCA values of 40-70.
///
/// https://github.com/Myndex/apca-w3
pub fn apca_contrast(text_color Hsla, background_color Hsla) f32 {
	constants := default_constants()

	text_y := srgb_to_y(text_color, &constants)
	bg_y := srgb_to_y(background_color, &constants)

	// Apply soft clamp to near-black colors
	text_y_clamped := if text_y > constants.blk_thrs {
		text_y
	} else {
		text_y + math.powf(constants.blk_thrs - text_y, constants.blk_clmp)
	}

	bg_y_clamped := if bg_y > constants.blk_thrs {
		bg_y
	} else {
		bg_y + math.powf(constants.blk_thrs - bg_y, constants.blk_clmp)
	}

	// Return 0 for extremely low delta Y
	if math.abs(bg_y_clamped - text_y_clamped) < constants.delta_y_min {
		return 0.0
	}

	mut output_contrast := f32(0)

	if bg_y_clamped > text_y_clamped {
		// Normal polarity: dark text on light background
		sapc := (math.powf(bg_y_clamped, constants.norm_bg) - math.powf(text_y_clamped, constants.norm_txt)) * constants.scale_bow

		// Low contrast smooth rollout to prevent polarity reversal
		output_contrast = if sapc < constants.lo_clip {
			f32(0)
		} else {
			sapc - constants.lo_bow_offset
		}
	} else {
		// Reverse polarity: light text on dark background
		sapc := (math.powf(bg_y_clamped, constants.rev_bg) - math.powf(text_y_clamped, constants.rev_txt)) * constants.scale_wob

		output_contrast = if sapc > -constants.lo_clip {
			f32(0)
		} else {
			sapc + constants.lo_wob_offset
		}
	}

	// Return Lc (lightness contrast) scaled to percentage
	return output_contrast * 100
}

/// Converts sRGB color to Y (luminance) for APCA calculation
fn srgb_to_y(color Hsla, constants &ApcaConstants) f32 {
	rgba := color.to_rgb()

	// Linearize and apply coefficients
	r_linear := math.powf(rgba.r, constants.main_trc)
	g_linear := math.powf(rgba.g, constants.main_trc)
	b_linear := math.powf(rgba.b, constants.main_trc)

	return constants.s_rco * r_linear + constants.s_gco * g_linear + constants.s_bco * b_linear
}

/// Adjusts the foreground color to meet the minimum APCA contrast against the background.
/// The minimum_apca_contrast should be an absolute value (e.g., 75 for Lc 75).
///
/// This implementation gradually adjusts the lightness while preserving the hue and
/// saturation as much as possible, only falling back to black/white when necessary.
pub fn ensure_minimum_contrast(foreground Hsla, background Hsla, minimum_apca_contrast f32) Hsla {
	if minimum_apca_contrast <= 0.0 {
		return foreground
	}

	current_contrast := math.abs(apca_contrast(foreground, background))

	if current_contrast >= minimum_apca_contrast {
		return foreground
	}

	// First, try to adjust lightness while preserving hue and saturation
	adjusted := adjust_lightness_for_contrast(foreground, background, minimum_apca_contrast)

	adjusted_contrast := math.abs(apca_contrast(adjusted, background))
	if adjusted_contrast >= minimum_apca_contrast {
		return adjusted
	}

	// If that's not enough, gradually reduce saturation while adjusting lightness
	desaturated :=
		adjust_lightness_and_saturation_for_contrast(foreground, background, minimum_apca_contrast)

	desaturated_contrast := math.abs(apca_contrast(desaturated, background))
	if desaturated_contrast >= minimum_apca_contrast {
		return desaturated
	}

	// Last resort: use black or white
	black := Hsla{
		h: 0.0
		s: 0.0
		l: 0.0
		a: foreground.a
	}

	white := Hsla{
		h: 0.0
		s: 0.0
		l: 1.0
		a: foreground.a
	}

	black_contrast := math.abs(apca_contrast(black, background))
	white_contrast := math.abs(apca_contrast(white, background))

	return if white_contrast > black_contrast { white } else { black }
}

/// Adjusts only the lightness to meet the minimum contrast, preserving hue and saturation
fn adjust_lightness_for_contrast(foreground Hsla, background Hsla, minimum_apca_contrast f32) Hsla {
	// Determine if we need to go lighter or darker
	constants := default_constants()
	bg_luminance := srgb_to_y(background, &constants)
	should_go_darker := bg_luminance > 0.5

	// Binary search for the optimal lightness
	mut low := if should_go_darker { f32(0) } else { foreground.l }
	mut high := if should_go_darker { foreground.l } else { f32(1) }
	mut best_l := foreground.l

	for _ in 0 .. 20 {
		mid := (low + high) / 2.0
		test_color := Hsla{
			h: foreground.h
			s: foreground.s
			l: mid
			a: foreground.a
		}

		contrast := math.abs(apca_contrast(test_color, background))

		if contrast >= minimum_apca_contrast {
			best_l = mid
			// Try to get closer to the minimum
			if should_go_darker {
				low = mid
			} else {
				high = mid
			}
		} else if should_go_darker {
			high = mid
		} else {
			low = mid
		}

		// If we're close enough to the target, stop
		if math.abs(contrast - minimum_apca_contrast) < 1.0 {
			best_l = mid
			break
		}
	}

	return Hsla{
		h: foreground.h
		s: foreground.s
		l: best_l
		a: foreground.a
	}
}

/// Adjusts both lightness and saturation to meet the minimum contrast
fn adjust_lightness_and_saturation_for_contrast(foreground Hsla, background Hsla, minimum_apca_contrast f32) Hsla {
	// Try different saturation levels
	saturation_steps := [f32(1), 0.8, 0.6, 0.4, 0.2, 0.0]!

	for sat_multiplier in saturation_steps {
		test_color := Hsla{
			h: foreground.h
			s: foreground.s * sat_multiplier
			l: foreground.l
			a: foreground.a
		}

		adjusted := adjust_lightness_for_contrast(test_color, background, minimum_apca_contrast)
		contrast := math.abs(apca_contrast(adjusted, background))

		if contrast >= minimum_apca_contrast {
			return adjusted
		}
	}

	// If we get here, even grayscale didn't work, so return the grayscale attempt
	return Hsla{
		h: foreground.h
		s: 0.0
		l: foreground.l
		a: foreground.a
	}
}
