// SPDX-License-Identifier: GPL-3.0-or-later
module lsplocations

import sync.arc

// Required realization of the complete local render descriptions into GPUI.
pub interface NativeRenderer {
mut:
	row(plan RowPlan) arc.Arc[NativeEntity]
	picker(plan PickerRender) arc.Arc[NativeEntity]
}

pub fn render_matched_line(item &LocationMatch, mut host Host) StyledLine {
	font := host.font_settings()
	colors := host.theme_colors()
	text_style := TextStyle{color: colors.text, font: font, line_height: 1}
	mut syntax := []StyledHighlight{}
	for item_highlight in item.syntax_highlights {
		if style := host.syntax_style(item_highlight.id) { syntax << StyledHighlight{range: item_highlight.range, style: style} }
	}
	style := HighlightStyle{background_color: colors.search_match_background, font_weight: 700}
	overlay := StyledHighlight{range: item.match_range, style: style}
	highlights := host.combine_highlights(syntax, overlay)
	return StyledLine{text: item.display_text.clone(), style: text_style, highlights: highlights}
}

pub fn (delegate &LspLocationsDelegate) render_match(index int, selected bool, mut host Host) ?RowPlan {
	if index < 0 || index >= delegate.entries.len { return none }
	entry := &delegate.entries[index]
	match entry.kind {
		.separator { return RowPlan{kind: .separator, divider_horizontal: true, padding_vertical_rems: host.base_spacing_04_rems()} }
		.header {
			file_name := host.path_file_name(&entry.path)
			directory := host.path_parent_display(delegate.project.get().id, &entry.path)
			mut icon := ?string(none)
			if host.file_icons_enabled() { icon = host.file_icon(&entry.path) }
			return RowPlan{kind: .header, full_width: true, minimum_width_zero: true, padding_horizontal_rems: host.base_spacing_06_rems(), padding_vertical_rems: 0.25, gap_rems: 0.375, header_label_gap_rems: 0.25, file_name: file_name, directory: directory, directory_visible: directory.len > 0, directory_muted: true, directory_truncate_start: true, icon: icon, icon_muted: true, icon_small: true, labels_small: true}
		}
		.matched {
			if entry.match_index < 0 || entry.match_index >= delegate.all_matches.len { return none }
			item := &delegate.all_matches[entry.match_index]
			mut remaining := if delegate.max_line_number > 0 { delegate.max_line_number } else { u32(1) }
			mut digits := 1
			for remaining >= 10 { remaining /= 10; digits++ }
			colors := host.theme_colors()
			mut rgba := colors.text_muted.rgba
			rgba[3] *= 0.5
			return RowPlan{kind: .matched, index: index, selected: selected, full_width: true, minimum_width_zero: true, gap_rems: 0.625, list_spacing_sparse: true, inset: true, line_number: item.line_number.str(), line_number_width_rems: f32(digits) * 0.5, line_number_color: Color{rgba: rgba}, line_number_align_end: true, line_flex_one: true, line_truncate: true, text_small: true, line: render_matched_line(item, mut host)}
		}
	}
}
