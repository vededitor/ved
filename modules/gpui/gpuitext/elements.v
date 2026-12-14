// SPDX-License-Identifier: Apache-2.0
module gpuitext

import modules.gpui.gpuistyle

pub struct Text implements Drop {
mut:
	ids   []ElementId
	value SharedString
}

pub fn new_text(id ElementId, text SharedString) Text { return Text{[id], text} }

pub fn new_inaccessible_text(text SharedString) Text { return Text{ value: text } }

pub fn (text &'a Text) id_ref['a]() ?&'a ElementId {
	if text.ids.len > 0 { return &text.ids[0] }
	return none
}

pub fn (text Text) with_id(id ElementId) Text {
	mut result := text
	result.ids = [id]
	return result
}

pub fn (text &'a Text) text['a]() &'a SharedString { return &text.value }

pub fn (text &'a Text) deref['a]() &'a SharedString { return &text.value }

pub fn (mut text Text) deref_mut() &SharedString { return &text.value }

pub fn hash_text_macro_location(location &string) u64 {
	mut hash := u64(0xcbf29ce484222325)
	for byte in location.bytes() {
		hash ^= u64(byte)
		hash *= u64(0x100000001b3)
	}
	return hash
}

// V callers pass @FILE, @LINE and their chosen column to preserve the Rust
// macro's stable source-location identity without assigning an ID from content.
pub fn text_at(text SharedString, file &string, line int, column int) Text {
	location := '${file}/${line}:${column}'
	return new_text(ElementId(hash_text_macro_location(&location)), text)
}

pub fn (text &Text) clone() Text { return Text{ ids: text.ids.clone(), value: text.value.clone() } }

pub fn (text &Text) id() ?ElementId {
	if text.ids.len > 0 { return text.ids[0] }
	return none
}

pub fn (_ &Text) source_location() ?string { return none }

pub fn (text &Text) a11y_role() ?AccessibilityRole {
	if text.ids.len > 0 { return .label }
	return none
}

pub fn (text &Text) write_a11y_info(mut node AccessibilityNode) { node.value = text.value.str() }

pub fn (mut text Text) request_layout(mut host TextHost) (LayoutId, TextLayout) {
	return shared_request_layout(&text.value, mut host)
}

pub fn (text &Text) prepaint(bounds Bounds, layout &TextLayout) {
	layout.prepaint(bounds, text.value.text())
}

pub fn (text &Text) paint(layout &TextLayout, mut host TextHost) {
	layout.paint(text.value.text(), mut host)
}

pub struct StaticText {
	value string
}

pub fn static_text(value string) StaticText { return StaticText{value} }

pub fn (_ &StaticText) id() ?ElementId { return none }

pub fn (_ &StaticText) source_location() ?string { return none }

pub fn (text &StaticText) request_layout(mut host TextHost) (LayoutId, TextLayout) {
	state := new_text_layout()
	id := state.layout(gpuistyle.shared_string(text.value.clone()), []RunList{}, mut host)
	return id, state
}

pub fn (text &StaticText) prepaint(bounds Bounds, layout &TextLayout) {
	layout.prepaint(bounds, &text.value)
}

pub fn (text &StaticText) paint(layout &TextLayout, mut host TextHost) {
	layout.paint(&text.value, mut host)
}

pub fn string_into_element(value string) SharedString { return gpuistyle.shared_string(value) }

pub fn cow_into_element(value string) SharedString { return gpuistyle.shared_string(value) }

pub struct SharedTextElement {
pub:
	value SharedString
}

pub fn (_ &SharedTextElement) id() ?ElementId { return none }

pub fn (_ &SharedTextElement) source_location() ?string { return none }

pub fn (text &SharedTextElement) request_layout(mut host TextHost) (LayoutId, TextLayout) {
	return shared_request_layout(&text.value, mut host)
}

fn shared_request_layout(text &SharedString, mut host TextHost) (LayoutId, TextLayout) {
	state := new_text_layout()
	id := state.layout(text.clone(), []RunList{}, mut host)
	return id, state
}

pub fn (text &SharedTextElement) prepaint(bounds Bounds, layout &TextLayout) {
	layout.prepaint(bounds, text.value.text())
}

pub fn (text &SharedTextElement) paint(layout &TextLayout, mut host TextHost) {
	layout.paint(text.value.text(), mut host)
}

pub struct StyledText implements Drop {
pub:
	text SharedString
mut:
	runs                          []RunList
	delayed_highlights            []HighlightList
	delayed_font_family_overrides []OverrideList
	text_layout                   TextLayout
}

pub fn new_styled_text(text SharedString) StyledText {
	return StyledText{ text: text, text_layout: new_text_layout() }
}

pub fn (text &'a StyledText) layout['a]() &'a TextLayout { return &text.text_layout }

pub fn (text StyledText) with_default_highlights(default_style &TextStyle, highlights []HighlightRange) StyledText {
	assert text.delayed_highlights.len == 0, "Can't use `with_default_highlights` and `with_highlights`"
	runs := compute_runs(text.text.text(), default_style, highlights)
	return text.with_runs(runs)
}

pub fn (text StyledText) with_highlights(highlights []HighlightRange) StyledText {
	assert text.runs.len == 0, "Can't use `with_highlights` and `with_default_highlights`"
	for item in highlights {
		assert char_boundary(text.text.text(), item.range.start)
		assert char_boundary(text.text.text(), item.range.end)
	}
	mut result := text
	result.delayed_highlights = [HighlightList{highlights}]
	return result
}

pub fn compute_runs(text &string, default_style &TextStyle, highlights []HighlightRange) []TextRun {
	mut runs := []TextRun{}
	mut index := 0
	for item in highlights {
		if index < item.range.start {
			assert char_boundary(text, item.range.start)
			runs << default_style.clone().to_run(item.range.start - index)
		}
		assert char_boundary(text, item.range.end)
		runs << default_style.clone().highlight(item.style).to_run(item.range.end - item.range.start)
		index = item.range.end
	}
	if index < text.len { runs << default_style.to_run(text.len - index) }
	return runs
}

pub fn (text StyledText) with_font_family_overrides(overrides []FontFamilyOverride) StyledText {
	for index in 0 .. overrides.len {
		item := &overrides[index]
		assert char_boundary(text.text.text(), item.range.start)
		assert char_boundary(text.text.text(), item.range.end)
	}
	mut result := text
	result.delayed_font_family_overrides = [OverrideList{overrides}]
	return result
}

pub fn apply_font_family_overrides(mut runs []TextRun, overrides &[]FontFamilyOverride) {
	mut offset := 0
	mut override_index := 0
	for i in 0 .. runs.len {
		end := offset + runs[i].len
		for override_index < overrides.len && overrides[override_index].range.end <= offset {
			override_index++
		}
		if override_index < overrides.len {
			range := overrides[override_index].range
			if offset >= range.start && end <= range.end {
				next := runs[i].font.clone()
				// Font is an external immutable value in this adapter; replace it
				// with the same features and fallback owners plus the shared family.
				runs[i] = TextRun{ len: runs[i].len, font: gpuistyle.Font{ family: overrides[override_index].family.clone(), features: next.features, fallbacks: next.fallbacks, has_fallbacks: next.has_fallbacks, weight: next.weight, style: next.style }, color: runs[i].color, background_color: runs[i].background_color, underline: runs[i].underline, strikethrough: runs[i].strikethrough }
			}
		}
		offset = end
	}
}

pub fn (text StyledText) with_runs(runs []TextRun) StyledText {
	mut offset := 0
	for index in 0 .. runs.len {
		run := &runs[index]
		offset += run.len
		assert run.len >= 0 && char_boundary(text.text.text(), offset), 'invalid text run'
	}
	assert offset == text.text.len(), 'invalid text run'
	mut result := text
	result.runs = [RunList{runs}]
	return result
}

pub fn (_ &StyledText) id() ?ElementId { return none }

pub fn (_ &StyledText) source_location() ?string { return none }

pub fn (mut text StyledText) request_layout(mut host TextHost) LayoutId {
	mut overrides := []OverrideList{}
	if text.delayed_font_family_overrides.len > 0 {
		overrides << text.delayed_font_family_overrides.pop()
	}
	mut runs := []RunList{}
	if text.runs.len > 0 {
		runs << text.runs.pop()
	} else if text.delayed_highlights.len > 0 {
		highlights := text.delayed_highlights.pop()
		style := host.text_style()
		runs << RunList{compute_runs(text.text.text(), &style, highlights.values)}
	}
	if overrides.len > 0 {
		if runs.len == 0 {
			style := host.text_style()
			runs << RunList{[style.to_run(text.text.len())]}
		}
		apply_font_family_overrides(mut runs[0].values, &overrides[0].values)
	}
	return text.text_layout.layout(text.text.clone(), runs, mut host)
}

pub fn (text &StyledText) prepaint(bounds Bounds) {
	text.text_layout.prepaint(bounds, text.text.text())
}

pub fn (text &StyledText) paint(mut host TextHost) {
	text.text_layout.paint(text.text.text(), mut host)
}

@[markused]
pub fn (mut text Text) drop() {
	drop_owned(text.ids)
	drop_owned(text.value)
}

@[markused]
pub fn (mut text StyledText) drop() {
	drop_owned(text.text)
	drop_owned(text.runs)
	drop_owned(text.delayed_highlights)
	drop_owned(text.delayed_font_family_overrides)
	drop_owned(text.text_layout)
}
