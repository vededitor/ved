// SPDX-License-Identifier: GPL-3.0-or-later
module gitgraph

import time

// Rust: git_graph.rs:93 CopiedState::new
pub fn new_copied_state() CopiedState { return CopiedState{} }

// Rust: git_graph.rs:97 CopiedState::is_copied
pub fn (state CopiedState) is_copied(now_ms i64) bool {
	if copied := state.copied_at { return now_ms - copied < copied_state_duration_ms }
	return false
}

// Rust: git_graph.rs:103 CopiedState::mark_copied
pub fn (mut state CopiedState) mark_copied(now_ms i64) { state.copied_at = now_ms }

// Rust: git_graph.rs:115 CommitTagPicker::new
pub fn new_commit_tag_picker(tag_names []string, mut cx Host) CommitTagPicker {
	id := cx.create_local_entity(.graph, 'CommitTagPicker', []StrongLease{})
	picker := cx.create_local_entity(.editor, 'Picker::nonsearchable_uniform_list', []StrongLease{})
	focus := cx.create_local_entity(.focus, 'Picker::focus_handle', []StrongLease{})
	return CommitTagPicker{
		id:       id
		picker:   picker
		focus_id: focus
		delegate: CommitTagPickerDelegate{ picker: WeakEntity{ id: id, kind: .graph }, tag_names: tag_names.clone() }
	}
}

// Rust: git_graph.rs:133 Focusable for CommitTagPicker::focus_handle
pub fn (picker &CommitTagPicker) focus_handle() u64 { return picker.focus_id }

// Rust: git_graph.rs:139 Render for CommitTagPicker::render
pub fn (picker &CommitTagPicker) render() UiElement {
	return UiElement{
		kind:     'v_flex'
		children: [UiElement{
			kind:      'picker'
			entity_id: picker.picker
			styles:    {
				'initial_width_rems': '${commit_tag_list_width_in_rems}'
				'searchable':         'false'
				'list':               'uniform'
			}
			text:      picker.delegate.placeholder_text()
		}]
	}
}

// Rust: git_graph.rs:153 CommitTagPickerDelegate::name
pub fn commit_tag_picker_name() string { return 'commit-tag' }

// Rust: git_graph.rs:157 CommitTagPickerDelegate::placeholder_text
pub fn (delegate &CommitTagPickerDelegate) placeholder_text() string { return 'Copy Tag' }

// Rust: git_graph.rs:161 CommitTagPickerDelegate::match_count
pub fn (delegate &CommitTagPickerDelegate) match_count() int { return delegate.tag_names.len }

// Rust: git_graph.rs:165 CommitTagPickerDelegate::selected_index
pub fn (delegate &CommitTagPickerDelegate) selected_index() int { return delegate.selected_index }

// Rust: git_graph.rs:169 CommitTagPickerDelegate::set_selected_index
pub fn (mut delegate CommitTagPickerDelegate) set_selected_index(ix int) {
	delegate.selected_index = ix
}

// Rust: git_graph.rs:178 CommitTagPickerDelegate::update_matches
pub fn (delegate &CommitTagPickerDelegate) update_matches(query string) bool { return true }

// Rust: git_graph.rs:187 CommitTagPickerDelegate::confirm
pub fn (mut delegate CommitTagPickerDelegate) confirm(secondary bool, mut cx Host) {
	if delegate.selected_index >= 0 && delegate.selected_index < delegate.tag_names.len {
		cx.request(NativeRequest{ operation: .clipboard, text: delegate.tag_names[delegate.selected_index].clone() })
	}
	delegate.dismissed(mut cx)
}

// Rust: git_graph.rs:194 CommitTagPickerDelegate::dismissed
pub fn (delegate &CommitTagPickerDelegate) dismissed(mut cx Host) {
	if lease := cx.upgrade(delegate.picker) {
		cx.request(NativeRequest{ operation: .emit_dismiss, object_id: delegate.picker.id })
		cx.release(lease)
	}
}

// Rust: git_graph.rs:200 CommitTagPickerDelegate::render_match
pub fn (delegate &CommitTagPickerDelegate) render_match(ix int, selected bool) ?UiElement {
	if ix < 0 || ix >= delegate.tag_names.len { return none }
	return UiElement{
		kind:     'list_item'
		id:       '${ix}'
		text:     delegate.tag_names[ix].clone()
		selected: selected
		styles:   {
			'inset':   'true'
			'spacing': 'sparse'
		}
	}
}

// Rust: git_graph.rs:528 QueryState::next_state
pub fn (mut state QueryState) next_state(mut cx Host) {
	if state.kind == .confirmed {
		cx.finish_request(state.task_id, true)
		query := state.query.clone()
		state = QueryState{ kind: .pending, query: query }
	}
}

// Rust: git_graph.rs:549 SplitState::new
pub fn new_split_state() SplitState { return SplitState{ visible_left_ratio: 1 } }

// Rust: git_graph.rs:555 SplitState::right_ratio
pub fn (state SplitState) right_ratio() f32 { return 1 - state.visible_left_ratio }

// Rust: git_graph.rs:559 SplitState::on_drag_move
pub fn (mut state SplitState) on_drag_move(position Point, bounds Bounds) {
	new_ratio := (position.x - bounds.x) / bounds.width
	state.visible_left_ratio = clamp(new_ratio, 0.1, 0.9)
}

// Rust: git_graph.rs:576 SplitState::on_double_click
pub fn (mut state SplitState) on_double_click() { state.visible_left_ratio = 1 }

// Rust: git_graph.rs:581 actions! and the OpenAtCommit action derive.
pub fn builtin_action_definitions() []ActionDefinition {
	return [ActionDefinition{'git_graph::Open', 'Opens the Git Graph Tab.'},
		ActionDefinition{'git_graph::FocusSearch', 'Focuses the search field.'},
		ActionDefinition{'git_graph::FocusNextTabStop', 'Focuses the next git graph tab stop.'},
		ActionDefinition{'git_graph::FocusPreviousTabStop', 'Focuses the previous git graph tab stop.'},
		ActionDefinition{'git_graph::ScrollUp', 'Selects a commit half a page above the current selection.'},
		ActionDefinition{'git_graph::ScrollDown', 'Selects a commit half a page below the current selection.'},
		ActionDefinition{'git_graph::ToggleChangedFilesView', "Toggles the selected commit's changed files between flat and tree views."},
		ActionDefinition{'git_graph::OpenAtCommit', 'Opens the Git Graph Tab at a specific commit.'}]
}

// Rust: git_graph.rs:608 timestamp_format
pub fn timestamp_format() string { return '[day] [month repr:short] [year] [hour]:[minute]' }

// Rust: git_graph.rs:622 GitGraphSettings::from_settings
pub fn git_graph_settings_from_settings(content GitGraphSettingsContent) !GitGraphSettings {
	entry := content.git_graph or { return error('git_graph settings were not resolved') }
	style := entry.date_style or { return error('git_graph date_style was not resolved') }
	return GitGraphSettings{ date_style: style }
}

// Rust: git_graph.rs:629 format_timestamp
pub fn format_timestamp(timestamp i64, date_style DateStyle, cx &Host) string {
	// time::OffsetDateTime's default supported calendar range is -9999..9999.
	if timestamp < -377705116800 || timestamp > 253402300799 { return 'Unknown' }
	if date_style == .relative { return (cx.relative_dates[timestamp] or { '' }).clone() }
	if formatted := cx.custom_dates[timestamp] { return formatted.clone() }
	datetime := time.unix(timestamp + i64(cx.local_utc_offset_seconds))
	months := ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec']
	return '${datetime.day:02} ${months[datetime.month - 1]} ${datetime.year:04} ${datetime.hour:02}:${datetime.minute:02}'
}

// Rust: git_graph.rs:651 accent_colors_count
pub fn accent_colors_count(accents []Color) int { return accents.len }

// Timer completion carries only an identity, as in the Rust detached task.
// The copy click itself owns the keyed CopiedState until its synchronous update.
pub fn (mut graph GitGraph) copy_with_feedback(key string, text string, mut cx Host) {
	mut copied := graph.copied_states[key] or { new_copied_state() }
	copied.mark_copied(cx.now_ms)
	graph.copied_states[key] = copied
	cx.request(NativeRequest{ operation: .clipboard, text: text.clone() })
	cx.copy_timers << CopyTimer{ state_key: key.clone(), graph: WeakEntity{ id: graph.id, kind: .graph }, deadline_ms: cx.now_ms + copied_state_duration_ms }
}

pub fn (mut cx Host) advance_copy_timers() {
	mut pending := []CopyTimer{}
	for timer in cx.copy_timers {
		if cx.now_ms >= timer.deadline_ms {
			cx.notify(timer.graph.id)
		} else {
			pending << timer.clone()
		}
	}
	cx.copy_timers = pending
}
