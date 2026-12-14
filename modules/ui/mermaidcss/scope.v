// SPDX-License-Identifier: GPL-3.0-or-later
module mermaidcss

pub fn should_scope_css_line(trimmed &string) bool {
	return trimmed.len > 0 && (trimmed.starts_with('.') || trimmed.starts_with('foreignObject') || trimmed.starts_with('g.') || trimmed.starts_with('text') || trimmed.starts_with('tspan') || trimmed.starts_with('rect.') || trimmed.starts_with('path.') || trimmed.starts_with('defs') || trimmed.starts_with('#'))
}

pub fn scoped_selector_count(raw_css &string) u64 {
	mut count := u64(0)
	for line in rust_lines(raw_css) {
		trimmed := rust_trim(&line)
		if !should_scope_css_line(&trimmed) { continue }
		brace := trimmed.index('{') or { continue }
		selectors := trimmed[..brace]
		increment := u64(selectors.split(',').len)
		count = if u64(-1) - count < increment { u64(-1) } else { count + increment }
	}
	return count
}

pub fn scope_css(raw_css &string, svg_id &string) string {
	// The owned result grows as needed. Rust's saturating capacity estimate is
	// an allocation optimization; selector order and whitespace remain exact.
	mut result := ''
	for line in rust_lines(raw_css) {
		trimmed := rust_trim(&line)
		if should_scope_css_line(&trimmed) {
			if brace := trimmed.index('{') {
				selectors := trimmed[..brace]
				rest := trimmed[brace..]
				mut first := true
				for selector in selectors.split(',') {
					if !first { result += ', ' }
					first = false
					result += '#${*svg_id} ${rust_trim(&selector)}'
				}
				result += '${rest}\n'
				continue
			}
		}
		result += '${line}\n'
	}
	return result
}
