// SPDX-License-Identifier: GPL-3.0-or-later
// Full local render decisions represented as owning GPUI descriptors.
module codecontextmenus

import sync.arc

pub struct CompletionRow implements Owned, IClone {
pub:
	kind                      EntryKind
	item_ix                   int
	candidate_id              u64
	header                    string
	header_inset              bool = true
	horizontal_divider        bool = true
	divider_full_size         bool = true
	divider_flex_one          bool = true
	min_width                 f32  = 280
	max_width                 f32  = 540
	inset                     bool = true
	selected                  bool
	label                     LabelParts
	main_style                HighlightStyle
	suffix_style              HighlightStyle
	suffix_present            bool
	suffix_truncate           bool = true
	detail_alignment          DetailAlignment
	main_no_wrap              bool = true
	main_flex_none            bool = true
	labels_flex_grow          f32  = 1
	documentation             string
	documentation_present     bool
	documentation_margin_left int  = 4
	documentation_small       bool = true
	documentation_muted       bool = true
	documentation_truncate    bool = true
	documentation_flex_shrink f32  = 1
	documentation_margin_auto bool = true
	documentation_min_width   f32
	kind_slot                 bool
	badge                     KindBadge
	color_slot                ?Color
	color_slot_size           string = 'size_3p5'
	color_slot_rounding       string = 'rounded_xs'
	color_slot_flex_shrink    bool
	icon_path                 []string
	icon_color                ?Color
	icon_muted                bool
	icon_size                 string = 'IconSize.XSmall'
	combined_slots_gap        f32    = 0.5
}

pub struct CompletionMenuView implements Owned, IClone, Drop {
pub mut:
	completions                   Shared[Completions]
	entries                       Shared[Entries]
	label_matches                 Shared[LabelMatches]
	last_rendered_range           Shared[LastRange]
	scroll                        ScrollHandle
	host                          arc.Arc[CompletionHost]
	style                         CompletionStyle
	settings                      CompletionSettings
	selected_item                 int
	show_completion_documentation bool
	widest_completion_ix          ?int
	dynamic_width                 bool
	fixed_width_rems              f32 = 34
	max_height                    f32
	occlude                       bool   = true
	infer_sizing                  bool   = true
	popover                       bool   = true
	list_id                       string = 'completions'
	item_count                    int
	vertical_scrollbars           bool = true
}

pub fn (menu &CompletionsMenu) render(style &CompletionStyle, settings CompletionSettings, max_height_in_lines u32, line_height f32) CompletionMenuView {
	mut entries := menu.entries.snapshot()
	defer { entries.drop() }
	mut widest := ?int(none)
	if menu.display_options.dynamic_width {
		mut completions := menu.completions.snapshot()
		defer { completions.drop() }
		mut max_length := -1
		for i, entry in entries.values {
			if !entry.is_selectable() { continue }
			completion := &completions.values[int(entry.matches[0].candidate_id)]
			mut length := completion.label.text.runes().len
			if menu.show_completion_documentation && completion.documentation.kind in [
				.single_line,
				.single_and_multiline_plain_text,
			] {
				length += completion.documentation.text.runes().len
			}
			if length >= max_length {
				max_length = length
				widest = i
			}
		}
	}
	return CompletionMenuView{ completions: menu.completions.clone(), entries: menu.entries.clone(), label_matches: menu.label_match_state.label_matches.clone(), last_rendered_range: menu.last_rendered_range.clone(), scroll: menu.scroll_handle.clone(), host: menu.host.clone(), style: style.clone(), settings: settings, selected_item: menu.selected_item, show_completion_documentation: menu.show_completion_documentation, widest_completion_ix: widest, dynamic_width: menu.display_options.dynamic_width, max_height: f32(max_height_in_lines) * line_height, item_count: entries.values.len }
}

pub fn (view &CompletionMenuView) rows(range IndexRange) ![]CompletionRow {
	view.last_rendered_range.replace(LastRange{ values: [range] })
	mut entries := view.entries.snapshot()
	defer { entries.drop() }
	mut completions := view.completions.snapshot()
	defer { completions.drop() }
	mut labels := view.label_matches.snapshot()
	defer { labels.drop() }
	mut result := []CompletionRow{}
	for index in range.start .. range.end {
		entry := entries.values[index].clone()
		if !entry.is_selectable() {
			result << CompletionRow{ kind: entry.kind, item_ix: index, header: entry.label.clone() }
			continue
		}
		matched := &entry.matches[0]
		mut completion := completions.values[int(matched.candidate_id)].clone()
		defer { completion.drop() }
		filter_text := completion.label.filter_text()
		mut matches := []Highlight{}
		if int(matched.candidate_id) < labels.values.len && labels.values[int(matched.candidate_id)].values.len > 0 && labels.values[int(matched.candidate_id)].values[0].string == filter_text {
			matches = render_match_ranges(&labels.values[int(matched.candidate_id)].values[0], completion.label.filter_range.start, view.host.get())
		} else if matched.string == filter_text {
			matches = render_match_ranges(matched, completion.label.filter_range.start, view.host.get())
		}
		mut syntax := view.host.get().styled_runs(view.host.get().resource.resource(), &completion.label, &view.style)!
		for i in 0 .. syntax.len {
			mut style := HighlightStyle{ ...syntax[i].style, font_weight: none }
			if completion.source_kind == .lsp && completion.deprecated {
				style = HighlightStyle{ ...style, strikethrough: DecorationStyle{ thickness: 1 }, color: view.style.text_muted }
			}
			syntax[i] = Highlight{ range: syntax[i].range, style: style }
		}
		highlights := view.host.get().combine_highlights(view.host.get().resource.resource(), &matches, &syntax)!
		parts := split_completion_label(&completion.label.text, &completion.label.filter_range, &highlights)
		documentation := if view.show_completion_documentation && completion.documentation.kind in [
			.single_line,
			.single_and_multiline_plain_text,
		] {
			rust_trim(&completion.documentation.text)
		} else {
			''
		}
		kind_slot := view.settings.item_kind == .symbol
		badge := if kind_slot {
			render_completion_kind_letter(completion.effective_kind(), u64(index), &view.style.syntax)
		} else {
			KindBadge{}
		}
		icon := if completion.effective_color() == none {
			completion.icon_path.clone()
		} else {
			[]string{}
		}
		result << CompletionRow{
			kind:                  .match_entry
			item_ix:               index
			candidate_id:          matched.candidate_id
			selected:              index == view.selected_item
			label:                 parts
			main_style:            view.style.text
			suffix_style:          HighlightStyle{ ...view.style.text, color: view.style.text_muted }
			suffix_present:        completion.label.filter_range.end < completion.label.text.len
			detail_alignment:      view.settings.detail_alignment
			documentation:         documentation
			documentation_present: documentation.len > 0
			kind_slot:             kind_slot
			badge:                 badge
			color_slot:            completion.effective_color()
			icon_path:             icon
			icon_color:            completion.icon_color
			icon_muted:            completion.icon_color == none
		}
	}
	return result
}

fn render_match_ranges(matched &StringMatch, offset int, host &CompletionHost) []Highlight {
	mut result := []Highlight{}
	text := matched.string.clone()
	mut index := 0
	for index < matched.positions.len {
		start := matched.positions[index]
		if start < 0 || start >= matched.string.len || (text[start] & 0xc0) == 0x80 {
			host.perform(CompletionOperation{ kind: .log_error, text: 'Invariant violation: fuzzy position ${start} is not a valid UTF-8 byte position' }) or {}
			break
		}
		_, width := sort_decode_at(&matched.string, start)
		mut end := start + width
		index++
		mut invalid := false
		for index < matched.positions.len && matched.positions[index] == end {
			if end >= matched.string.len || (text[end] & 0xc0) == 0x80 {
				invalid = true
				break
			}
			_, next_width := sort_decode_at(&matched.string, end)
			end += next_width
			index++
		}
		if invalid {
			host.perform(CompletionOperation{ kind: .log_error, text: 'Invariant violation: fuzzy position ${end} is not a valid UTF-8 byte position' }) or {}
			break
		}
		result << Highlight{ range: ByteRange{ start: offset + start, end: offset + end }, style: HighlightStyle{ font_weight: 700 } }
	}
	return result
}

pub fn (view &CompletionMenuView) click(item_ix int) ! {
	view.host.get().perform(CompletionOperation{ kind: .stop_propagation })!
	mut result := view.host.get().confirm(view.host.get().resource.resource(), item_ix)!
	defer { result.drop() }
	for i in 0 .. result.tasks.len {
		mut task := result.tasks[i].clone()
		defer { task.drop() }
		view.host.get().detach(view.host.get().resource.resource(), &task, .completion_confirmation)!
	}
}

fn rust_whitespace(value rune) bool {
	return value in [`\t`, `\n`, `\x0b`, `\x0c`, `\r`, ` `, rune(0x85), rune(0xa0), rune(0x1680),
		rune(0x2028), rune(0x2029), rune(0x202f), rune(0x205f), rune(0x3000)] || (value >= 0x2000 && value <= 0x200a)
}

fn rust_trim(text &string) string {
	mut start := 0
	mut end := 0
	mut begun := false
	mut index := 0
	for index < text.len {
		value, width := sort_decode_at(text, index)
		if !rust_whitespace(value) {
			if !begun {
				start = index
				begun = true
			}
			end = index + width
		}
		index += width
	}
	return if begun { (*text)[start..end] } else { '' }
}
