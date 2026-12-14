// SPDX-License-Identifier: GPL-3.0-or-later
module completionprovider

pub fn plain_label(text string) CodeLabel {
	length := text.len
	return CodeLabel{ text: text, filter_range: OffsetRange{ end: length } }
}

// BEGIN completion_provider adapted L2541
// If path is empty, this means we're matching with the root directory itself
// END completion_provider adapted
// BEGIN completion_provider adapted L2542
// so we use the path_prefix as the name
// END completion_provider adapted
pub fn extract_file_name_and_directory(path &string, prefix &string, style PathStyle) (string, OptionalText) {
	// Empty paths denote the root itself; its root prefix supplies the name.
	if path.len == 0 && prefix.len > 0 { return display_path(prefix, style), OptionalText{} }
	full := if prefix.len == 0 {
		path.clone()
	} else if path.len == 0 {
		prefix.clone()
	} else {
		'${*prefix}/${*path}'
	}
	display := display_path(&full, style)
	mut split := 0
	for i, b in display.bytes() {
		if b == `/` || (style == .windows && b == `\\`) { split = i + 1 }
	}
	file := display[split..].clone()
	directory := if split > 0 { some_text(display[..split].clone()) } else { OptionalText{} }
	return file, directory
}

fn display_path(path &string, style PathStyle) string {
	return if style == .windows { path.replace('/', '\\') } else { path.clone() }
}

pub fn build_slash_command_label(command &AvailableCommand, highlight int) CodeLabel {
	return build_slash_item_label(&command.name, &command.source, highlight)
}

// The origin is displayed in the muted variable style but excluded from the
// filter range: slash matching considers only the name, never the source label.
// BEGIN completion_provider adapted L2564
// Build the autocomplete-popup label for a slash menu item, appending
// END completion_provider adapted
// BEGIN completion_provider adapted L2565
// the item origin after the name when one is present and non-empty.
// END completion_provider adapted
// BEGIN completion_provider adapted L2566
// The suffix is styled with the muted `variable` highlight and excluded
// END completion_provider adapted
// BEGIN completion_provider adapted L2567
// from the fuzzy filter range so typing the source doesn't match the entry.
// END completion_provider adapted
// BEGIN completion_provider adapted L2581
// The filter range defaults to the entire label after `build()`,
// END completion_provider adapted
// BEGIN completion_provider adapted L2582
// which would let the source text participate in fuzzy filtering.
// END completion_provider adapted
// BEGIN completion_provider adapted L2583
// Slash commands are matched up-front in `search_slash_commands`
// END completion_provider adapted
// BEGIN completion_provider adapted L2584
// against the command name, and the editor doesn't re-filter
// END completion_provider adapted
// BEGIN completion_provider adapted L2585
// (`filter_completions()` is false), so this is mostly defensive
// END completion_provider adapted
// BEGIN completion_provider adapted L2586
// — but it keeps the displayed filter consistent with what we
// END completion_provider adapted
// BEGIN completion_provider adapted L2587
// actually matched against.
// END completion_provider adapted
pub fn build_slash_item_label(name &string, source &OptionalText, highlight int) CodeLabel {
	if !source.present || source.value.len == 0 { return plain_label(name.clone()) }
	mut highlights := []Highlight{}
	if highlight >= 0 {
		highlights << Highlight{ range: OffsetRange{ start: name.len + 1, end: name.len + 1 + source.value.len }, id: highlight }
	}
	return CodeLabel{ text: '${*name} ${source.value}', filter_range: OffsetRange{ end: name.len }, highlights: highlights }
}

// BEGIN completion_provider adapted L2611
// Account for: file_name + space (ellipsis is handled by truncate_front)
// END completion_provider adapted
pub fn build_code_label_for_path(file &string, directory &OptionalText, line_number ?int, max_chars int, highlight int) CodeLabel {
	mut text := '${*file} '
	mut highlights := []Highlight{}
	if directory.present {
		// Budget includes the filename and separating space; truncation owns the
		// ellipsis. Keep at least five characters of directory context.
		budget := max(5, max(0, max_chars - file.runes().len - 1))
		truncated := truncate_front(&directory.value, budget)
		start := text.len
		text += truncated
		if highlight >= 0 {
			highlights << Highlight{ range: OffsetRange{ start: start, end: text.len }, id: highlight }
		}
	}
	if number := line_number {
		start := text.len
		text += ' L${number}'
		if highlight >= 0 {
			highlights << Highlight{ range: OffsetRange{ start: start, end: text.len }, id: highlight }
		}
	}
	length := text.len
	return CodeLabel{ text: text, filter_range: OffsetRange{ end: length }, highlights: highlights }
}

fn truncate_front(value &string, max_chars int) string {
	chars := value.runes()
	if chars.len <= max_chars { return value.clone() }
	if max_chars <= 0 { return ''.to_owned() }
	return '…' + chars[chars.len - max_chars + 1..].string()
}

// BEGIN completion_provider adapted L1698
// Calculate maximum characters available for the full label (file_name + space + directory)
// END completion_provider adapted
// BEGIN completion_provider adapted L1699
// based on maximum menu width after accounting for padding, spacing, and icon width
// END completion_provider adapted
// BEGIN completion_provider adapted L1701
// Base06 left padding + Base06 gap + Base06 right padding + icon width
// END completion_provider adapted
// BEGIN completion_provider adapted L1709
// Fallback em_width of 10px matches file_finder.rs fallback for TextSize::Small
// END completion_provider adapted
// BEGIN completion_provider adapted L1715
// Calculate available pixels for text (file_name + directory)
// END completion_provider adapted
// BEGIN completion_provider adapted L1716
// Using max width since dynamic_width allows the menu to expand up to this
// END completion_provider adapted
// BEGIN completion_provider adapted L1719
// Convert to character count (total available for file_name + directory)
// END completion_provider adapted
pub fn label_max_chars(style Style) int {
	// Three Base06 spaces and the extra-small icon consume menu width. Use
	// the file finder's 10px em fallback if native font measurement failed.
	used := style.base06 * 3 + style.icon_rems * style.rem_size
	em := if style.em_width > 0 { style.em_width } else { f32(10) }
	return max(0, int((style.menu_max_width - used) / em))
}

pub fn skill_completion_icon_path(host &Host, skill &AvailableSkill, uri &MentionUri) !string {
	c := host.core.get()
	if skill.warning.present { return c.api.icon_path(c.id, 'warning') }
	return c.api.mention_icon(c.id, uri)
}

pub fn skill_completion_icon_color(skill &AvailableSkill, style Style) ?Hsla {
	if skill.warning.present { return style.warning_color }
	return none
}

pub fn skill_completion_documentation(skill &AvailableSkill) Documentation {
	return Documentation{
		text: if skill.warning.present {
			skill.warning.value.clone()
		} else {
			skill.description.clone()
		}
	}
}
