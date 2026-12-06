// SPDX-License-Identifier: GPL-3.0-or-later
module vimreplace

import sync.arc

pub fn register() []Action { return [.toggle_replace, .undo_replace] }

pub fn (mut vim Vim) dispatch(action Action, mut host EditorHost) ! {
	if action == .toggle_replace {
		vim.replacements = []Replacement{}
		vim.recording = true
		vim.mode = .replace
	} else {
		if vim.mode != .replace { return }
		times := vim.count
		vim.count = none
		vim.forced_motion = false
		vim.undo_replace(times, mut host)!
	}
}

pub fn (mut vim Vim) multi_replace(text arc.Arc[string], mut host EditorHost) ! {
	mut owner := text
	defer { owner.drop() }
	host.begin_transaction()
	defer { host.end_transaction() }
	host.set_clip_at_line_ends(false)
	defer { host.set_clip_at_line_ends(true) }
	snapshot := host.snapshot()!
	mut edits := []Edit{}
	mut selections := []AnchorRange{}
	// Handles all string that require manipulation, including inserts and replaces
	for selection in snapshot.selections {
		is_new_line := *owner.get() == '\n'
		// "\n" need to be handled separately, because when a "\n" is typing,
		// we don't do a replace, we need insert a "\n"
		end := if is_new_line { selection.end } else { host.next_column(&snapshot, selection.end) }
		range := AnchorRange{before(&snapshot, selection.start), after(&snapshot, end)}
		current := text_for(range, &snapshot, mut host)
		vim.replacements << Replacement{range, current}
		edits << new_edit(range, owner.clone())
		selections << AnchorRange{range.end, range.end}
	}
	host.edit(edits, true)!
	host.select_anchor_ranges(selections)
}

pub fn (mut vim Vim) undo_replace(maybe_times ?int, mut host EditorHost) ! {
	host.begin_transaction()
	defer { host.end_transaction() }
	host.set_clip_at_line_ends(false)
	defer { host.set_clip_at_line_ends(true) }
	snapshot := host.snapshot()!
	mut edits := []Edit{}
	mut selections := []AnchorRange{}
	for selection in snapshot.selections {
		end := head(selection)
		start := host.wrapping_left(&snapshot, end, maybe_times or { 1 })
		anchor := before(&snapshot, start)
		selections << AnchorRange{anchor, anchor}
		for i := vim.replacements.len - 1; i >= 0; i-- {
			range := vim.replacements[i].range
			if host.resolve(range.start, &snapshot) <= start && host.resolve(range.end, &snapshot) >= end {
				inverse := vim.replacements[i].inverse.clone()
				vim.replacements.delete(i)
				edits << new_edit(AnchorRange{before(&snapshot, start), before(&snapshot, end)}, arc.new(inverse))
				break
			}
		}
	}
	host.edit(edits, false)!
	host.select_anchor_ranges(selections)
}

pub fn (mut vim Vim) exchange_object(object Object, around bool, mut host EditorHost) ! {
	vim.recording = false
	vim.stopped_recordings++
	host.set_clip_at_line_ends(false)
	defer { host.set_clip_at_line_ends(true) }
	snapshot := host.snapshot()!
	selection := host.expand_object(&snapshot, newest(&snapshot), object, around)
	range := AnchorRange{before(&snapshot, selection.start), before(&snapshot, selection.end)}
	vim.exchange_impl(range, &snapshot, mut host)!
}

pub fn (mut vim Vim) exchange_visual(mut host EditorHost) ! {
	vim.recording = false
	vim.stopped_recordings++
	snapshot := host.snapshot()!
	selection := newest(&snapshot)
	range := AnchorRange{before(&snapshot, selection.start), before(&snapshot, selection.end)}
	vim.exchange_impl(range, &snapshot, mut host)!
	vim.mode = .normal
}

pub fn (mut vim Vim) clear_exchange(mut host EditorHost) {
	vim.recording = false
	vim.stopped_recordings++
	host.clear_background_highlights()
	vim.operator = .none
}

pub fn (mut vim Vim) exchange_motion(motion Motion, times ?int, forced_motion bool, mut host EditorHost) ! {
	vim.recording = false
	vim.stopped_recordings++
	host.set_clip_at_line_ends(false)
	defer { host.set_clip_at_line_ends(true) }
	snapshot := host.snapshot()!
	selection := host.expand_motion(&snapshot, newest(&snapshot), motion, times, forced_motion)
	range := AnchorRange{before(&snapshot, selection.start), before(&snapshot, selection.end)}
	vim.exchange_impl(range, &snapshot, mut host)!
}

pub fn (vim &Vim) exchange_impl(new_range AnchorRange, snapshot &Snapshot, mut host EditorHost) ! {
	if ranges := host.clear_background_highlights() {
		previous := ranges[0]
		new_start := host.resolve(new_range.start, snapshot)
		new_end := host.resolve(new_range.end, snapshot)
		old_end := host.resolve(previous.end, snapshot)
		old_start := host.resolve(previous.start, snapshot)
		mut cursor := ?DisplayPoint(none)
		if old_end < new_start || new_end < old_start {
			old_text := text_for(previous, snapshot, mut host)
			new_text := text_for(new_range, snapshot, mut host)
			cursor = host.display_point(snapshot, new_start)
			host.edit([new_edit(previous, arc.new(new_text)), new_edit(new_range, arc.new(old_text))], false)!
		} else if new_start <= old_start && new_end >= old_end {
			cursor = host.display_point(snapshot, new_start)
			text := text_for(previous, snapshot, mut host)
			host.edit([new_edit(new_range, arc.new(text))], false)!
		} else if old_start <= new_start && old_end >= new_end {
			cursor = host.display_point(snapshot, old_start)
			text := text_for(new_range, snapshot, mut host)
			host.edit([new_edit(previous, arc.new(text))], false)!
		}
		if position := cursor { host.collapse_selections(position) }
	} else {
		host.highlight_background([new_range])
	}
}

pub fn (mut vim Vim) paste_replace(mut host EditorHost) ! {
	clipboard := host.read_clipboard()
	for i in 0 .. clipboard.len {
		if clipboard[i].kind == .text {
			text := clipboard[i].text.clone()
			vim.operator = .replace
			vim.operator_pushes++
			host.normal_replace(arc.new(text))!
			break
		}
	}
}
