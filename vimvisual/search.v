// SPDX-License-Identifier: GPL-3.0-or-later
module vimvisual

pub fn (mut vim Vim) select_next(host &Host) {
	vim.take_forced_motion()
	count := vim.take_count() or { if vim.mode.is_visual() { 1 } else { 2 } }
	if !vim.editor.available { return }
	host.set_clip(mut vim.editor, false)
	for _ in 0 .. count {
		host.select_occurrence(mut vim.editor, .next) or {
			message := err.msg()
			host.log_error(&message)
			break
		}
	}
}

pub fn (mut vim Vim) select_previous(host &Host) {
	vim.take_forced_motion()
	count := vim.take_count() or { if vim.mode.is_visual() { 1 } else { 2 } }
	if !vim.editor.available { return }
	for _ in 0 .. count {
		host.select_occurrence(mut vim.editor, .prev) or {
			message := err.msg()
			host.log_error(&message)
			break
		}
	}
}

pub fn (mut vim Vim) select_match(direction Direction, host &Host) {
	vim.take_forced_motion()
	count := vim.take_count() or { 1 }
	pane := host.pane(&vim) or { return }
	vim_is_normal := vim.mode == .normal
	mut start_selection := u64(0)
	mut end_selection := u64(0)
	if vim.editor.available { host.set_collapse_matches(mut vim.editor, false) }
	if vim_is_normal {
		if bar := host.search_bar(pane.get()) {
			if host.search_active(bar.get()) && host.search_show(bar.get()) {
				// without update_match_index there is a bug when the cursor is before the first match
				host.update_match_index(bar.get(), &vim.editor)
				host.select_match(bar.get(), direction.opposite(), 1, mut vim.editor)
			}
		}
	}
	if vim.editor.available {
		latest := host.newest_offsets(&vim.editor)
		start_selection = latest.start
		end_selection = latest.end
	}
	mut match_exists := false
	if bar := host.search_bar(pane.get()) {
		host.update_match_index(bar.get(), &vim.editor)
		host.select_match(bar.get(), direction, count, mut vim.editor)
		match_exists = host.match_exists(bar.get())
	}
	if !match_exists {
		if vim.editor.available { host.set_collapse_matches(mut vim.editor, true) }
		host.clear_operator(mut vim)
		host.stop_replaying(mut vim)
		return
	}
	if vim.editor.available {
		latest := host.newest_offsets(&vim.editor)
		if vim_is_normal {
			start_selection = latest.start
			end_selection = latest.end
		} else {
			if latest.start < start_selection { start_selection = latest.start }
			if latest.end > end_selection { end_selection = latest.end }
		}
		if direction == .prev {
			saved := start_selection
			start_selection = end_selection
			end_selection = saved
		}
		host.select_offsets(mut vim.editor, OffsetRange{start: start_selection, end: end_selection})
		host.set_collapse_matches(mut vim.editor, true)
	}
	if operator := vim.pop_operator() {
		match operator.kind {
			.change { host.substitute(mut vim, none, false) }
			.delete {
				host.stop_recording(mut vim)
				_ := vim.visual_delete(false, host) or { u64(0) }
			}
			.yank { vim.visual_yank(false, host) }
			else {} // Ignoring other operators
		}
	}
}
