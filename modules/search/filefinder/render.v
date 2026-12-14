// SPDX-License-Identifier: GPL-3.0-or-later
module filefinder

import modules.foundation.utilpaths

pub struct ComponentRange implements Copy {
pub:
	normal   bool
	range    ByteRange
	byte_len int
}

pub struct PathComponentSlice {
	path             string
	component_ranges []ComponentRange
}

pub fn new_path_component_slice(path &string) PathComponentSlice {
	// utilpaths provides the separately translated std::path component primitive.
	// Retain an independent string snapshot: the compiler does not enforce a
	// source-owner loan stored in a returned aggregate with named lifetimes.
	owned := utilpaths.path(path.clone(), utilpaths.local_style())
	parsed := utilpaths.components(&owned)
	mut ranges := []ComponentRange{}
	for c in parsed.values {
		ranges << ComponentRange{c.kind == .normal, ByteRange{c.start, c.end}, c.end - c.start}
	}
	return PathComponentSlice{path.clone(), ranges}
}

pub fn (s &PathComponentSlice) elision_range(budget int, matches &[]int) ?ByteRange {
	return file_finder_path_component_slice_elision_range(s, budget, matches)
}

fn file_finder_path_component_slice_elision_range(s &PathComponentSlice, budget int, matches &[]int) ?ByteRange {
	for i in 1 .. matches.len {
		assert matches[i - 1] <= matches[i]
	}
	mut match_index := 0
	mut longest := ByteRange{}
	mut current := ByteRange{}
	mut seen_normal := false
	for i, component in s.component_ranges {
		first_normal := component.normal && !seen_normal
		seen_normal = seen_normal || component.normal
		last := i == s.component_ranges.len - 1
		contains_match := match_index < matches.len && matches[match_index] >= component.range.start && matches[match_index] < component.range.end
		if contains_match { match_index++ }
		if first_normal || last || !component.normal || contains_match {
			if longest.end - longest.start <= current.end - current.start { longest = current }
			current = ByteRange{i + 1, i + 1}
		} else {
			current = ByteRange{current.start, i + 1}
		}
	}
	if longest.end - longest.start <= current.end - current.start { longest = current }
	assert longest.start <= longest.end
	if longest.start == longest.end { return none }
	bytes := ByteRange{s.component_ranges[longest.start].range.start, s.component_ranges[longest.end - 1].range.end}
	midpoint := s.path.len / 2
	start_distance := if bytes.start > midpoint {
		bytes.start - midpoint
	} else {
		midpoint - bytes.start
	}
	end_distance := if bytes.end > midpoint { bytes.end - midpoint } else { midpoint - bytes.end }
	from_end := start_distance > end_distance
	mut remaining := s.path.len
	mut i := longest.start
	for i < longest.end {
		x := if from_end { longest.end - i + longest.start - 1 } else { i }
		remaining -= s.component_ranges[x].byte_len + 1
		if remaining <= budget { break }
		i++
	}
	if remaining > budget { return none }
	range := if from_end {
		ByteRange{longest.end - i + longest.start - 1, longest.end}
	} else {
		ByteRange{longest.start, i + 1}
	}
	return ByteRange{s.component_ranges[range.start].range.start, s.component_ranges[range.end - 1].range.end}
}

pub struct Labels implements IClone {
pub mut:
	file_name      string
	file_positions []int
	full_path      string
	path_positions []int
}

pub fn (d &FileFinderDelegate) labels_for_path_match(pm &PathMatch, style PathStyle) Labels {
	return file_finder_file_finder_delegate_labels_for_path_match(d, pm, style)
}

fn file_finder_file_finder_delegate_labels_for_path_match(_ &FileFinderDelegate, pm &PathMatch, style PathStyle) Labels {
	full := path_join(&pm.path_prefix, &pm.path, .unix)
	name := filename(&full, .unix)
	start := full.len - name.len
	mut filename_positions := []int{}
	mut path_positions := []int{}
	for p in pm.positions {
		if p >= start { filename_positions << p - start } else { path_positions << p }
	}
	prefix := full[..start]
	display := if style == .windows { prefix.replace('/', '\\') } else { prefix.clone() }
	for p in filename_positions {
		assert p >= 0 && p < name.len && (name[p] & 0xc0) != 0x80
	}
	for p in path_positions {
		assert p >= 0 && p < display.len && (display[p] & 0xc0) != 0x80
	}
	return Labels{name, filename_positions, display, path_positions}
}

pub fn (d &FileFinderDelegate) labels_for_match(item &Match) !Labels {
	return file_finder_file_finder_delegate_labels_for_match(d, item)
}

// BEGIN file_finder adapted L1690
// If the computed budget is zero, we certainly won't be able to achieve it,
// END file_finder adapted
// BEGIN file_finder adapted L1691
// so no point trying to elide the path.
// END file_finder adapted
fn file_finder_file_finder_delegate_labels_for_match(d &FileFinderDelegate, item &Match) !Labels {
	project := d.host.api().snapshot()!
	settings := d.host.api().settings()
	style := project.style
	mut labels := Labels{}
	match item.kind {
		.history {
			if pm := item.panel_match() {
				labels = d.labels_for_path_match(&pm, style)
			} else {
				mut inside := false
				if w := project.worktree(item.found.project.worktree_id) {
					if w.visible {
						full := if should_hide_root_in_entry_path(&project, &settings) {
							item.found.project.path.clone()
						} else {
							path_join(&w.root_name, &item.found.project.path, .unix)
						}
						name := filename(&full, .unix)
						prefix := parent_path(&full, .unix)
						labels = Labels{ file_name: name, full_path: (if style == .windows {
							prefix.replace('/', '\\')
						} else {
							prefix.clone()
						}) + separator(style) }
						inside = true
					}
				}
				if !inside {
					name := filename(&item.found.absolute, style)
					prefix := parent_path(&item.found.absolute, style)
					labels = Labels{ file_name: name, full_path: prefix + separator(style) }
				}
			}
		}
		.search {
			if pm := item.panel_match() { labels = d.labels_for_path_match(&pm, style) }
		}
		.absolute {
			name := filename(&item.absolute, style)
			prefix := parent_path(&item.absolute, style)
			labels = Labels{ file_name: name, full_path: if prefix.len == 0 {
				''.clone()
			} else {
				prefix + separator(style)
			} }
		}
		.channel {
			labels = Labels{ file_name: item.channel_name.clone(), file_positions: item.channel_positions.clone(), full_path: 'Channel Notes' }
		}
		.create_new {
			display := if style == .windows {
				item.create_path.path.replace('/', '\\')
			} else {
				item.create_path.path.clone()
			}
			labels = Labels{ file_name: 'Create File: ${display}' }
		}
	}
	if labels.file_positions.len == 0 && settings.home_dir.len > 0 && labels.full_path.starts_with(settings.home_dir) {
		labels.full_path = '~' + labels.full_path[settings.home_dir.len..]
		mut positions := []int{}
		for p in labels.path_positions {
			if p >= settings.home_dir.len { positions << p - settings.home_dir.len + 1 }
		}
		labels.path_positions = positions
	}
	if labels.full_path.is_pure_ascii() {
		budget := full_path_budget(&labels.file_name, settings.normal_em, settings.small_em, modal_max_width(&settings))
		// A zero budget is impossible to attain, so do not try to elide at all.
		if budget > 0 && labels.full_path.len > budget {
			full := labels.full_path.clone()
			components := new_path_component_slice(&full)
			if range := components.elision_range(budget - 1, &labels.path_positions) {
				mut positions := []int{}
				for p in labels.path_positions {
					if p >= range.end {
						positions << p - (range.end - range.start) + '…'.len
					} else if p < range.start {
						positions << p
					}
				}
				labels.path_positions = positions
				labels.full_path = full[..range.start] + '…' + full[range.end..]
			}
		}
	}
	return labels
}

pub struct SearchbarTrailer {
pub:
	focus             Target
	id                string
	icon              string
	tooltip           string
	including_ignored bool
	query_present     bool
	small_icon        bool
	action            Action
}

pub fn (d &FileFinderDelegate) searchbar_trailer() SearchbarTrailer {
	return file_finder_file_finder_delegate_searchbar_trailer(d)
}

// BEGIN file_finder adapted L2139
// Clicking includes ignored files unless they're already included, in
// END file_finder adapted
// BEGIN file_finder adapted L2140
// which case it excludes them again (see `handle_toggle_ignored`).
// END file_finder adapted
fn file_finder_file_finder_delegate_searchbar_trailer(d &FileFinderDelegate) SearchbarTrailer {
	included := d.include_ignored.present && d.include_ignored.value
	return SearchbarTrailer{d.focus.clone(), 'filter-ignored', 'FileIgnored', if included {
		'Exclude Ignored Files'
	} else {
		'Include Ignored Files'
	}, included, d.latest_search_query.present, true, .toggle_ignored}
}

pub enum PreviewKind {
	path
	message
}

pub struct PreviewUpdate implements IClone {
pub:
	present      bool
	kind         PreviewKind
	text         string
	accent_range ByteRange
}

pub fn (d &FileFinderDelegate) try_get_preview_data_for_match() !PreviewUpdate {
	return file_finder_file_finder_delegate_try_get_preview_data_for_match(d)
}

fn file_finder_file_finder_delegate_try_get_preview_data_for_match(d &FileFinderDelegate) !PreviewUpdate {
	item := d.matches.get(d.selected) or { return PreviewUpdate{} }
	if item.kind == .create_new { return create_file_preview(d, &item) }
	project := d.host.api().snapshot()!
	if path := item.abs_path(&project) { return PreviewUpdate{true, .path, path, ByteRange{}} }
	return PreviewUpdate{}
}

pub enum CheckboxSlot {
	none
	control
	spacer
}

pub enum EndSlot {
	none
	history
	spacer
}

pub struct RenderedMatch implements IClone {
pub:
	present                  bool
	index                    int
	selected                 bool
	labels                   Labels
	icon                     string
	icon_muted               bool
	icon_small               bool
	checkbox                 CheckboxSlot
	checkbox_id              u64
	checkbox_owners          []Target
	end_slot                 EndSlot
	sparse                   bool = true
	inset                    bool = true
	horizontal_gap           f64  = 1.5
	filename_truncate_middle bool = true
	path_truncate_start      bool = true
	labels_single_line       bool = true
	path_small_muted         bool = true
}

pub fn (d &FileFinderDelegate) render_match(index int, selected bool) !RenderedMatch {
	return file_finder_file_finder_delegate_render_match(d, index, selected)
}

fn file_finder_file_finder_delegate_render_match(d &FileFinderDelegate, index int, selected bool) !RenderedMatch {
	return d.render_match_impl(index, selected, none)
}

pub fn (d &FileFinderDelegate) render_match_with_checkbox(index int, selected bool, checkbox Target) !RenderedMatch {
	return file_finder_file_finder_delegate_render_match_with_checkbox(d, index, selected, checkbox)
}

fn file_finder_file_finder_delegate_render_match_with_checkbox(d &FileFinderDelegate, index int, selected bool, checkbox Target) !RenderedMatch {
	return d.render_match_impl(index, selected, checkbox)
}

pub fn (d &FileFinderDelegate) render_match_impl(index int, selected bool, checkbox ?Target) !RenderedMatch {
	return file_finder_file_finder_delegate_render_match_impl(d, index, selected, checkbox)
}

fn file_finder_file_finder_delegate_render_match_impl(d &FileFinderDelegate, index int, selected bool, checkbox ?Target) !RenderedMatch {
	item := d.matches.get(index) or { return RenderedMatch{} }
	settings := d.host.api().settings()
	project := d.host.api().snapshot()!
	labels := d.labels_for_match(&item)!
	mut icon := ''
	mut muted := false
	mut small := false
	match item.kind {
		.create_new {
			icon = 'Plus'
			small = true
		}
		.channel {
			icon = 'Hash'
			muted = true
		}
		else {
			if settings.file_icons {
				if abs := item.abs_path(&project) {
					name := filename(&abs, project.style)
					if found := d.host.api().file_icon(&name) {
						icon = found
						muted = true
					}
				}
			}
		}
	}
	mut checkbox_slot := CheckboxSlot.none
	mut checkbox_owners := []Target{}
	mut checkbox_id := u64(0)
	if element := checkbox {
		if item.kind in [.channel, .create_new] {
			checkbox_slot = .spacer
		} else {
			checkbox_slot = .control
			checkbox_id = element.id()
			checkbox_owners << element.clone()
		}
	}
	end_slot := if item.kind == .history {
		EndSlot.history
	} else if item.kind == .create_new {
		EndSlot.none
	} else {
		EndSlot.spacer
	}
	return RenderedMatch{ present: true, index: index, selected: selected, labels: labels, icon: icon, icon_muted: muted, icon_small: small, checkbox: checkbox_slot, checkbox_id: checkbox_id, checkbox_owners: checkbox_owners, end_slot: end_slot }
}

pub enum MenuKind {
	header
	button
	separator
}

pub struct PickerAction implements IClone {
pub:
	kind   MenuKind
	label  string
	action Action
}

pub fn (d &FileFinderDelegate) actions_menu() []PickerAction {
	return file_finder_file_finder_delegate_actions_menu(d)
}

fn file_finder_file_finder_delegate_actions_menu(d &FileFinderDelegate) []PickerAction {
	label := if d.selected_matches.len > 1 { 'Open multiple' } else { 'Open File' }
	return [PickerAction{.header, 'Split…', .confirm}, PickerAction{.button, 'Left', .split_left},
		PickerAction{.button, 'Right', .split_right}, PickerAction{.button, 'Up', .split_up},
		PickerAction{.button, 'Down', .split_down}, PickerAction{.separator, '', .confirm},
		PickerAction{.button, label, .confirm}]
}

pub fn (s &PathComponentSlice) clone() PathComponentSlice {
	return file_finder_path_component_slice_clone(s)
}

fn file_finder_path_component_slice_clone(s &PathComponentSlice) PathComponentSlice {
	return PathComponentSlice{s.path.clone(), s.component_ranges.clone()}
}

pub fn (s &PathComponentSlice) equals(other &PathComponentSlice) bool {
	return file_finder_path_component_slice_equals(s, other)
}

fn file_finder_path_component_slice_equals(s &PathComponentSlice, other &PathComponentSlice) bool {
	return s.path == other.path && s.component_ranges == other.component_ranges
}

fn create_file_preview(d &FileFinderDelegate, item &Match) !PreviewUpdate {
	project := d.host.api().snapshot()!
	display := if project.style == .windows {
		item.create_path.path.replace('/', '\\')
	} else {
		item.create_path.path.clone()
	}
	range := ByteRange{12, 12 + display.len}
	message := 'Create file ' + display + '?'
	return PreviewUpdate{true, .message, message, range}
}
