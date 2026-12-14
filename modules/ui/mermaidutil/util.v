// Zed crates/mermaid_render/src/postprocess/util.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module mermaidutil

import modules.gpui.gpuicolor
import math

// Produces a readable text color for a given background, subtly tinted by the
// background's own hue using the OKLCH color space.
//
// The result keeps ~15% of the background's chroma so the text feels
// harmonious with its surroundings rather than a flat black or white.
// Lightness is set to ensure readable contrast against the background.
pub fn text_color_for_background(background gpuicolor.Hsla) gpuicolor.Hsla {
	rgba := gpuicolor.rgba_from_hsla(background)
	r_lin := srgb_to_linear(rgba.r)
	g_lin := srgb_to_linear(rgba.g)
	b_lin := srgb_to_linear(rgba.b)
	_, ok_a, ok_b := linear_rgb_to_oklab(r_lin, g_lin, b_lin)
	chroma := f32(math.sqrt(f64(ok_a * ok_a + ok_b * ok_b)))
	hue := f32(math.atan2(f64(ok_b), f64(ok_a)))
	bg_luminance := relative_luminance(rgba)
	text_l := if bg_luminance > 0.18 { f32(0.18) } else { f32(0.96) }
	text_c := chroma * 0.15
	candidate := build_color(text_l, text_c, hue)
	if meets_contrast(bg_luminance, candidate) {
		return gpuicolor.hsla_from_rgba(candidate)
	}
	// Binary search for the maximum chroma that still meets 4.5:1.
	mut lo := f32(0)
	mut hi := text_c
	for _ in 0 .. 16 {
		mid := (lo + hi) * 0.5
		if meets_contrast(bg_luminance, build_color(text_l, mid, hue)) {
			lo = mid
		} else {
			hi = mid
		}
	}
	best := build_color(text_l, lo, hue)
	// Floating-point precision can leave the binary search result just
	// below the 4.5:1 threshold. Fall back to pure black or white.
	if meets_contrast(bg_luminance, best) {
		return gpuicolor.hsla_from_rgba(best)
	}
	return if bg_luminance > 0.18 { gpuicolor.black() } else { gpuicolor.white() }
}

fn clamp01(c f32) f32 {
	if c < 0 { return 0 }
	if c > 1 { return 1 }
	return c
}

fn build_color(l f32, c f32, hue f32) gpuicolor.Rgba {
	tr, tg, tb := oklab_to_linear_rgb(l, c * f32(math.cos(f64(hue))), c * f32(math.sin(f64(hue))))
	return gpuicolor.Rgba{r: linear_to_srgb(clamp01(tr)), g: linear_to_srgb(clamp01(tg)),
		b: linear_to_srgb(clamp01(tb)), a: 1}
}

fn meets_contrast(bg_luminance f32, fg gpuicolor.Rgba) bool {
	return contrast_ratio_between(bg_luminance, relative_luminance(fg)) >= 4.5
}

fn srgb_to_linear(c f32) f32 {
	return if c <= 0.04045 { c / 12.92 } else { f32(math.pow(f64((c + 0.055) / 1.055), 2.4)) }
}

fn linear_to_srgb(c f32) f32 {
	return if c <= 0.0031308 { c * 12.92 } else { 1.055 * f32(math.pow(f64(c), 1.0 / 2.4)) - 0.055 }
}

fn linear_rgb_to_oklab(r f32, g f32, b f32) (f32, f32, f32) {
	l := f32(math.cbrt(f64(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)))
	m := f32(math.cbrt(f64(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)))
	s := f32(math.cbrt(f64(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)))
	return 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
		1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
		0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
}

fn oklab_to_linear_rgb(l f32, a f32, b f32) (f32, f32, f32) {
	ll := l + 0.3963377774 * a + 0.2158037573 * b
	m := l - 0.1055613458 * a - 0.0638541728 * b
	s := l - 0.0894841775 * a - 1.2914855480 * b
	return 4.0767416621 * ll * ll * ll - 3.3077115913 * m * m * m + 0.2309699292 * s * s * s,
		-1.2684380046 * ll * ll * ll + 2.6097574011 * m * m * m - 0.3413193965 * s * s * s,
		-0.0041960863 * ll * ll * ll - 0.7034186147 * m * m * m + 1.7076147010 * s * s * s
}

fn relative_luminance(c gpuicolor.Rgba) f32 {
	return 0.2126 * srgb_to_linear(c.r) + 0.7152 * srgb_to_linear(c.g) + 0.0722 * srgb_to_linear(c.b)
}

fn contrast_ratio_between(a f32, b f32) f32 {
	if a > b { return (a + 0.05) / (b + 0.05) }
	return (b + 0.05) / (a + 0.05)
}
