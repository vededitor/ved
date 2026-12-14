// SPDX-License-Identifier: GPL-3.0-or-later
module semantictokens

pub fn version_changed_since(value &Version, other &Version) bool {
	if value.values.len > other.values.len { return true }
	for i := 0; i < value.values.len && i < other.values.len; i++ {
		if value.values[i] > other.values[i] { return true }
	}
	return false
}

pub fn no_style_defined(rule &Rule) bool {
	return rule.style.len == 0 && !rule.foreground_color.present && !rule.background_color.present
		&& !rule.underline.present && !rule.strikethrough.present && !rule.font_weight.present && !rule.font_style.present
}

pub fn rgba_equal(a Rgba, b Rgba) bool {
	return a.r == b.r && a.g == b.g && a.b == b.b && a.a == b.a
}

fn rgba_option_equal(a RgbaOption, b RgbaOption) bool {
	return a.present == b.present && (!a.present || rgba_equal(a.value, b.value))
}

fn override_equal(a OverrideOption, b OverrideOption) bool {
	if a.present != b.present { return false }
	if !a.present { return true }
	if a.value.kind != b.value.kind { return false }
	return if a.value.kind == .replace {
		rgba_equal(a.value.color, b.value.color)
	} else {
		a.value.inherit == b.value.inherit
	}
}

pub fn rules_equal(a &Rules, b &Rules) bool {
	if a.values.len != b.values.len { return false }
	for i in 0 .. a.values.len {
		x := &a.values[i]
		y := &b.values[i]
		if x.token_type.present != y.token_type.present || (x.token_type.present && x.token_type.value != y.token_type.value)
			|| x.token_modifiers != y.token_modifiers || x.style != y.style
			|| !rgba_option_equal(x.foreground_color, y.foreground_color) || !rgba_option_equal(x.background_color, y.background_color)
			|| !override_equal(x.underline, y.underline) || !override_equal(x.strikethrough, y.strikethrough)
			|| x.font_weight.present != y.font_weight.present || (x.font_weight.present && x.font_weight.value != y.font_weight.value)
			|| x.font_style.present != y.font_style.present || (x.font_style.present && x.font_style.value != y.font_style.value) {
			return false
		}
	}
	return true
}

pub fn has_modifier(stylizer &Stylizer, modifiers u32, name &string) bool {
	for entry in stylizer.modifiers {
		if entry.name == *name { return modifiers & entry.mask != 0 }
	}
	return false
}

pub fn rule_matches(rule &Rule, stylizer &Stylizer, modifiers u32) bool {
	for name in rule.token_modifiers {
		if !has_modifier(stylizer, modifiers, &name) { return false }
	}
	return true
}

fn named_style(theme &Theme, rule &Rule) ?HighlightStyle {
	for name in rule.style {
		for entry in theme.styles { if entry.name == name { return entry.style } }
	}
	return none
}

fn convert_color(host &Host, color Rgba) Hsla {
	return host.color(host.owner.id, color) or { panic(err.msg()) }
}

fn decoration_color(value ColorOverride, foreground ColorOption, host &Host) ColorOption {
	if value.kind == .replace {
		return ColorOption{ present: true, value: convert_color(host, value.color) }
	}
	if value.inherit { return foreground }
	return ColorOption{}
}

pub fn apply_rule(mut highlight HighlightStyle, rule &Rule, theme &Theme, host &Host) {
	style := named_style(theme, rule) or { HighlightStyle{} }
	if rule.foreground_color.present {
		highlight.color = ColorOption{ present: true, value: convert_color(host, rule.foreground_color.value) }
	} else if style.color.present {
		highlight.color = style.color
	}
	if rule.background_color.present {
		highlight.background_color = ColorOption{ present: true, value: convert_color(host, rule.background_color.value) }
	} else if style.background_color.present {
		highlight.background_color = style.background_color
	}
	if rule.font_weight.present {
		highlight.font_weight = WeightOption{
			present: true
			value:   if rule.font_weight.value == .normal {
				f32(400)
			} else {
				f32(700)
			}
		}
	} else if style.font_weight.present {
		highlight.font_weight = style.font_weight
	}
	if rule.font_style.present {
		highlight.font_style = FontStyleOption{
			present: true
			value:   if rule.font_style.value == .normal {
				FontStyle.normal
			} else {
				FontStyle.italic
			}
		}
	} else if style.font_style.present {
		highlight.font_style = style.font_style
	}
	if rule.underline.present {
		highlight.underline = DecorationOption{ present: true, value: Decoration{ thickness: 1, color: decoration_color(rule.underline.value, highlight.color, host), wavy: false } }
	} else if style.underline.present {
		highlight.underline = style.underline
	}
	if rule.strikethrough.present {
		highlight.strikethrough = DecorationOption{ present: true, value: Decoration{ thickness: 1, color: decoration_color(rule.strikethrough.value, highlight.color, host) } }
	} else if style.strikethrough.present {
		highlight.strikethrough = style.strikethrough
	}
}

pub fn convert_token(stylizer &Stylizer, theme &Theme, token_type u32, modifiers u32, host &Host) ?HighlightStyle {
	mut index := -1
	for i, entry in stylizer.rules {
		if entry.token_type == token_type {
			index = i
			break
		}
	}
	if index < 0 { return none }
	count := stylizer.rules[index].values.len
	if count == 0 { return none }
	last := &stylizer.rules[index].values[count - 1]
	if no_style_defined(last) && rule_matches(last, stylizer, modifiers) { return none }
	mut highlight := HighlightStyle{}
	for rule in stylizer.rules[index].values {
		if rule_matches(&rule, stylizer, modifiers) {
			apply_rule(mut highlight, &rule, theme, host)
		}
	}
	return highlight
}

pub fn server_precedences(project &Native, language &Text, tokens &Tokens, host &Host) Precedences {
	mut ordered := []string{}
	if language.present {
		reply := call(host, Request{ op: .ordered_adapters, handles: [clone_native(project)], language: language.clone() })
		ordered = reply.texts.clone()
	}
	mut has_max := false
	mut maximum := u64(0)
	for server in tokens.servers {
		if !has_max || server.server_id > maximum {
			has_max = true
			maximum = server.server_id
		}
	}
	// We base this on the ids that are present rather than the adapter count,
	// otherwise a server we can't resolve an adapter for outranks the
	// configured ones and overrides them
	base := if has_max { maximum + u64(1) } else { u64(0) }
	mut values := []Precedence{}
	for server in tokens.servers {
		adapter := call(host, Request{ op: .adapter_for_server, handles: [clone_native(project)], server_id: server.server_id })
		mut precedence := server.server_id
		if adapter.text.present {
			for i, name in ordered {
				if name == adapter.text.value {
					precedence = base + u64(i)
					break
				}
			}
		}
		values << Precedence{ server_id: server.server_id, value: u32(precedence) }
	}
	return Precedences{ values: values }
}

fn precedence_for(values &Precedences, server_id u64) u32 {
	for value in values.values { if value.server_id == server_id { return value.value } }
	return 0
}

pub fn buffer_into_editor_highlights(buffer_tokens &[]BufferToken, stylizer &Stylizer, precedence u32, snapshot &Native, interner &Native, theme &Theme, host &Host) Highlights {
	mut anchors := []TextAnchor{}
	for token in buffer_tokens {
		anchors << token.start
		anchors << token.end
	}
	mapped := call(host, Request{ op: .visible_anchors, handles: [clone_native(snapshot)], anchors: anchors })
	mut highlights := []Highlight{}
	for i := 0; i < mapped.anchors.len / 2 && i < buffer_tokens.len; i++ {
		start := mapped.anchors[2 * i]
		end := mapped.anchors[2 * i + 1]
		if !start.present || !end.present { continue }
		token := buffer_tokens[i]
		style := convert_token(stylizer, theme, token.token_type, token.token_modifiers, host) or { continue }
		interned := call(host, Request{ op: .intern_style, handles: [clone_native(interner)], style: style })
		highlights << Highlight{ range: AnchorRange{ start: start.value, end: end.value }, style: u32(interned.index), token_type: token.token_type, token_modifiers: token.token_modifiers, server_id: stylizer.server_id, precedence: precedence }
	}
	return Highlights{ values: highlights }
}

fn highlight_compare(left Highlight, right Highlight, snapshot &Native, host &Host) int {
	result := call(host, Request{ op: .anchor_compare, handles: [clone_native(snapshot)], left: left.range.start, right: right.range.start })
	if result.int_value != 0 { return result.int_value }
	if left.precedence < right.precedence { return -1 }
	if left.precedence > right.precedence { return 1 }
	return 0
}

pub fn stable_sort_highlights(values &[]Highlight, snapshot &Native, host &Host) Highlights {
	mut current := values.clone()
	mut width := 1
	for width < current.len {
		mut next := []Highlight{cap: current.len}
		mut offset := 0
		for offset < current.len {
			middle := if offset + width < current.len { offset + width } else { current.len }
			end := if middle + width < current.len { middle + width } else { current.len }
			mut left := offset
			mut right := middle
			for left < middle || right < end {
				if right >= end || (left < middle && highlight_compare(current[left], current[right], snapshot, host) <= 0) {
					next << current[left]
					left++
				} else {
					next << current[right]
					right++
				}
			}
			offset = end
		}
		current = next.clone()
		width *= 2
	}
	return Highlights{ values: current }
}
