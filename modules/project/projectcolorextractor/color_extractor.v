// Port of crates/project/src/color_extractor.rs (rank 1335).
module projectcolorextractor

import modules.gpui.gpuicolor
import strconv

// CompletionItem/Documentation adapter; markup uses its value string.
pub struct CompletionItem {
pub:
	label string
	detail ?string
	documentation ?string
}

enum ParseMode {
	strict
	relaxed
}

// Extracts a color from an LSP CompletionItem.
//
// Adapted from https://github.com/microsoft/vscode/blob/a6870fcb6d79093738c17e8319b760cf1c41764a/src/vs/editor/contrib/suggest/browser/suggestWidgetRenderer.ts#L34-L61
pub fn extract_color(item &CompletionItem) ?gpuicolor.Hsla {
	// Try to extract from entire label field.
	if value := parse(&item.label, .strict) { return value }
	// Try to extract from entire detail field.
	if detail := item.detail {
		if value := parse(&detail, .strict) { return value }
	}
	// Try to extract from beginning or end of documentation field.
	if documentation := item.documentation {
		return parse(&documentation, .relaxed)
	}
	return none
}

fn is_hex(ch u8) bool {
	return (ch >= `0` && ch <= `9`) || (ch >= `a` && ch <= `f`) || (ch >= `A` && ch <= `F`)
}

fn is_digit(ch u8) bool {
	return ch >= `0` && ch <= `9`
}

fn is_component(text &string) bool {
	mut n := text.len
	if n > 0 && (*text)[n - 1] == `%` { n-- }
	if n < 1 || n > 3 { return false }
	for i in 0 .. n {
		if !is_digit((*text)[i]) { return false }
	}
	return true
}

fn is_alpha(text &string) bool {
	if *text == '1' { return true }
	mut i := 0
	if text.len > 0 && (*text)[0] == `0` { i++ }
	if i >= text.len || (*text)[i] != `.` { return false }
	i++
	if i >= text.len { return false }
	for j in i .. text.len {
		if !is_digit((*text)[j]) { return false }
	}
	return true
}

fn parse(text &string, mode ParseMode) ?gpuicolor.Hsla {
	// Equivalent to the relaxed/strict HEX pattern, preferring six digits.
	for i in 0 .. text.len {
		if (*text)[i] != `#` { continue }
		mut n := 0
		for i + n + 1 < text.len && n < 6 && is_hex((*text)[i + n + 1]) { n++ }
		n = if n >= 6 { 6 } else if n >= 3 { 3 } else { 0 }
		if n == 0 { continue }
		end := i + n + 1
		if mode == .strict && (i != 0 || end != text.len) { continue }
		// Color must be anchored to start or end of string.
		if i > 0 && end != text.len { return none }
		value := (*text)[i..end]
		return from_hex(&value)
	}

	// Equivalent to the relaxed/strict RGB_OR_HSL capture pattern.
	for i in 0 .. text.len {
		for prefix in ['rgba(', 'rgb(', 'hsla(', 'hsl('] {
			if i + prefix.len > text.len { continue }
			head := (*text)[i..i + prefix.len]
			if mode == .strict {
				if head.to_lower() != prefix { continue }
			} else if head != prefix {
				continue
			}
			mut end := i + prefix.len
			for end < text.len && (*text)[end] != `)` { end++ }
			if end == text.len { continue }
			inside := (*text)[i + prefix.len..end]
			parts := inside.split(',')
			if parts.len != 3 && parts.len != 4 { continue }
			r := parts[0].trim_space()
			g := parts[1].trim_space()
			b := parts[2].trim_space()
			if !is_component(&r) || !is_component(&g) || !is_component(&b) { continue }
			mut a := ?string(none)
			if parts.len == 4 {
				alpha := parts[3].trim_space()
				if !is_alpha(&alpha) { continue }
				a = alpha
			}
			if mode == .strict && (i != 0 || end + 1 != text.len) { continue }
			// Color must be anchored to start or end of string.
			if i > 0 && end + 1 != text.len { return none }
			if head != prefix { return none }
			match prefix {
				'rgb(' { if a == none { return from_rgb(&r, &g, &b, a) } }
				'rgba(' { if a != none { return from_rgb(&r, &g, &b, a) } }
				'hsl(' { if a == none { return from_hsl(&r, &g, &b, a) } }
				'hsla(' { if a != none { return from_hsl(&r, &g, &b, a) } }
				else {}
			}
			return none
		}
	}
	return none
}

fn parse_component(value &string, maximum f32) ?f32 {
	if value.ends_with('%') {
		field := (*value)[..value.len - 1]
		number := strconv.atof64(field) or { return none }
		return f32(number) / 100.0
	}
	number := strconv.atof64(*value) or { return none }
	return f32(number) / maximum
}

fn from_hex(hex &string) ?gpuicolor.Hsla {
	color := gpuicolor.parse_rgba(hex) or { return none }
	return gpuicolor.hsla_from_rgba(color)
}

fn from_rgb(r &string, g &string, b &string, alpha ?string) ?gpuicolor.Hsla {
	rv := parse_component(r, 255)?
	gv := parse_component(g, 255)?
	bv := parse_component(b, 255)?
	mut av := f32(1)
	if a := alpha { av = parse_component(&a, 1) or { f32(1) } }
	return gpuicolor.hsla_from_rgba(gpuicolor.Rgba{r: rv, g: gv, b: bv, a: av})
}

fn from_hsl(h &string, s &string, l &string, alpha ?string) ?gpuicolor.Hsla {
	hv := parse_component(h, 360)?
	sv := parse_component(s, 100)?
	lv := parse_component(l, 100)?
	mut av := f32(1)
	if a := alpha { av = parse_component(&a, 1) or { f32(1) } }
	return gpuicolor.Hsla{h: hv, s: sv, l: lv, a: av}
}
