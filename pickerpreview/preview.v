// SPDX-License-Identifier: GPL-3.0-or-later
module pickerpreview

import sync.arc
import math

struct EditorPreview {
	project        Handle
	host           HostApi
	preview_editor Handle
	multibuffer    Handle
mut:
	worktree     Handle = empty_handle()
	has_worktree bool
	/// When set show a text message instead of a preview
	message     HighlightedText
	has_message bool
	// An empty-EOF match should keep highlighting one row even after it gains text.
	single_row_highlight_anchor ?Anchor
	/// Store the load preview task so we have only one at the time
	pending_update           Lease = ready_lease()
	multibuffer_subscription Lease = ready_lease()
}

pub struct EditorPreviewHandle implements Owned, IClone, Drop {
mut:
	state arc.Arc[EditorPreview]
}

pub fn (preview &EditorPreviewHandle) clone() EditorPreviewHandle {
	return EditorPreviewHandle{preview.state.clone()}
}

pub fn (mut preview EditorPreviewHandle) drop() { preview.state.drop() }

pub fn editor_preview(project Handle, host HostApi) EditorPreviewHandle {
	return new_editor_preview(project, host)
}

pub fn new_editor_preview(project Handle, host HostApi) EditorPreviewHandle {
	// Later narrowed per buffer
	mut multibuffer := host.new_multibuffer_without_headers_read_write()
	defer { multibuffer.drop() }
	mut editor := host.new_editor_for_multibuffer(&multibuffer)
	defer { editor.drop() }
	line_numbers := host.line_numbers_setting()
	// We want editing to happen in the multibuffer not in the modal. The editor acts
	// as one big <send to multibuffer> button.
	host.configure_editor(&editor, .read_only, true)
	host.configure_editor(&editor, .input_enabled, false)
	host.configure_editor(&editor, .forbid_vertical_scroll, true)
	for setting in [EditorSetting.disable_scrollbars_and_minimap, .disable_inline_diagnostics,
		.disable_diagnostics, .disable_expand_excerpt_buttons, .disable_mouse_wheel_zoom] {
		host.configure_editor(&editor, setting, true)
	}
	host.configure_editor(&editor, .show_gutter, line_numbers) // needed for line numbers
	host.configure_editor(&editor, .show_line_numbers, line_numbers)
	for setting in [EditorSetting.show_breakpoints, .show_bookmarks, .show_code_actions,
		.show_runnables, .show_git_diff_gutter, .show_wrap_guides, .show_indent_guides] {
		host.configure_editor(&editor, setting, false)
	}
	host.configure_editor(&editor, .show_cursor_when_unfocused, true)
	host.configure_editor(&editor, .soft_wrap_none, true)
	mut result := EditorPreviewHandle{arc.new(EditorPreview{
		project:        project
		host:           host
		preview_editor: editor.clone()
		multibuffer:    multibuffer.clone()
	})}
	mut state := unsafe { &EditorPreview(result.state.get()) }
	subscription := state.host.subscribe_multibuffer(&state.multibuffer, EditedCallback{result.state.downgrade()})
	state.multibuffer_subscription.drop()
	state.multibuffer_subscription = subscription
	result.clear() // picker starts with no results.
	return result
}

pub struct EditedCallback {
	preview arc.Weak[EditorPreview]
}

pub fn (callback &EditedCallback) dispatch(event MultiBufferEvent) {
	if event != .edited { return }
	mut state := callback.preview.upgrade() or { return }
	defer { state.drop() }
	mut preview := EditorPreviewHandle{state.clone()}
	defer { preview.drop() }
	preview.refresh_single_row_highlight()
}

pub fn (preview &EditorPreviewHandle) clear() {
	mut state := unsafe { &EditorPreview(preview.state.get()) }
	state.pending_update.drop()
	state.pending_update = ready_lease()
	state.single_row_highlight_anchor = none
	state.worktree.drop()
	state.worktree = empty_handle()
	state.has_worktree = false
	state.message = plain_message('No results to preview')
	state.has_message = true
}

pub fn (preview &EditorPreviewHandle) update(value PreviewUpdate) {
	mut update_owner := arc.new(value)
	defer { update_owner.drop() }
	update := update_owner.get()
	mut state := unsafe { &EditorPreview(preview.state.get()) }
	state.pending_update.drop()
	state.pending_update = ready_lease()
	state.single_row_highlight_anchor = none
	if update.source.kind != .path {
		state.worktree.drop()
		state.worktree = empty_handle()
		state.has_worktree = false
	}
	match update.source.kind {
		.path { preview.update_from_path(update.source.path.clone(), update.match_location) }
		.buffer {
			preview.update_from_buffer(update.source.buffer.clone(), update.match_location)
			state.host.notify()
		}
		.symbol { preview.update_from_symbol(update.source.symbol.clone()) }
		.message {
			state.message = update.source.message.clone()
			state.has_message = true
			state.host.notify()
		}
	}
}

pub fn (preview &EditorPreviewHandle) update_from_path(path string, highlight ?MatchLocation) {
	mut state := unsafe { &EditorPreview(preview.state.get()) }
	request := state.host.find_or_create_worktree(&state.project, path, false)
	task := state.host.spawn_path_job(PathJob{ request: request, preview: preview.state.downgrade(), highlight: highlight })
	state.pending_update.drop()
	state.pending_update = task
}

pub fn (preview &EditorPreviewHandle) update_from_symbol(symbol Symbol) {
	mut state := unsafe { &EditorPreview(preview.state.get()) }
	request := state.host.open_buffer_for_symbol(&state.project, &symbol)
	task := state.host.spawn_symbol_job(SymbolJob{ request: request, preview: preview.state.downgrade(), symbol: symbol })
	state.pending_update.drop()
	state.pending_update = task
}

pub fn (preview &EditorPreviewHandle) update_from_buffer(buffer Handle, highlight ?MatchLocation) {
	mut buffer_owner := buffer
	defer { buffer_owner.drop() }
	mut state := unsafe { &EditorPreview(preview.state.get()) }
	state.message = HighlightedText{}
	state.has_message = false // show the preview editor
	min_line_height_px := f32(6)
	margin := u32(2) // scrolling can offset things;
	max_visible_rows := rust_float_to_u32(math.ceil(state.host.viewport_height() / min_line_height_px)) + margin
	mut snapshot := state.host.buffer_text_snapshot(&buffer_owner)
	defer { snapshot.drop() }
	focus_row := if location := highlight {
		snapshot.api.get().anchor_to_point(location.anchor_range.start).row
	} else {
		u32(0)
	}
	mut highlight_empty_last_line := false
	if location := highlight {
		max_point := snapshot.api.get().max_point()
		highlight_empty_last_line = max_point.column == 0
			&& snapshot.api.get().anchor_to_point(location.anchor_range.start) == max_point
			&& snapshot.api.get().anchor_to_point(location.anchor_range.end) == max_point
	}
	state.host.clear_multibuffer(&state.multibuffer)
	state.host.set_excerpts_for_buffer(&state.multibuffer, buffer_owner.clone(), PointRange{Point{focus_row, 0}, Point{focus_row, 0}}, max_visible_rows)
	state.host.clear_row_highlights(&state.preview_editor)
	state.host.clear_background_highlights(&state.preview_editor, .picker_preview)
	state.single_row_highlight_anchor = none
	if location := highlight {
		mut multi := state.host.multibuffer_snapshot(&state.multibuffer)
		defer { multi.drop() }
		start := multi.api.get().anchor_in_excerpt(location.anchor_range.start)
		end := multi.api.get().anchor_in_excerpt(location.anchor_range.end)
		if start_anchor := start {
			if end_anchor := end {
				range := AnchorRange{start_anchor, end_anchor}
				if highlight_empty_last_line {
					state.single_row_highlight_anchor = start_anchor
				} else {
					state.host.highlight_rows(&state.preview_editor, range, .editor_active_line_background, true)
				}
				state.host.highlight_background(&state.preview_editor, .picker_preview, [range], .search_match_background)
			}
		}
	}
	preview.refresh_single_row_highlight()
	preview.scroll_to_focus_match()
}

pub fn (preview &EditorPreviewHandle) refresh_single_row_highlight() {
	state := preview.state.get()
	anchor := state.single_row_highlight_anchor or { return }
	state.host.clear_row_highlights(&state.preview_editor)
	mut snapshot := state.host.multibuffer_snapshot(&state.multibuffer)
	defer { snapshot.drop() }
	if snapshot.api.get().can_resolve(anchor) {
		row := snapshot.api.get().anchor_to_point(anchor).row
		start := snapshot.api.get().anchor_before(Point{row, 0})
		max_point := snapshot.api.get().max_point()
		end := if row < max_point.row {
			snapshot.api.get().anchor_before(Point{row + 1, 0})
		} else if max_point.column == 0 {
			// A zero-column endpoint excludes its row unless it is Max.
			Anchor{ kind: .max }
		} else {
			snapshot.api.get().anchor_before(max_point)
		}
		state.host.highlight_rows(&state.preview_editor, AnchorRange{start, end}, .editor_active_line_background, true)
	}
	state.host.notify()
}

/// Keep the scroll as far left as possible while showing the match.
/// Vertically center the match as much as possible
pub fn (preview &EditorPreviewHandle) scroll_to_focus_match() {
	state := preview.state.get()
	mut display := state.host.display_snapshot(&state.preview_editor)
	defer { display.drop() }
	search_range := AnchorRange{display.api.get().anchor_before_offset(0), display.api.get().anchor_after_offset(display.api.get().len())}
	// There is at most one highlighted match in the preview, so take the
	// first background highlight range as the match to focus.
	mut ranges := state.host.background_highlights_in_range(&state.preview_editor, search_range, &display)
	defer { ranges.drop() }
	if ranges.get().values.len == 0 { return }
	range := &ranges.get().values[0]
	target_row := f64(range.start.row)
	centered_y := if visible_lines := state.host.visible_line_count(&state.preview_editor) {
		rust_max(target_row - (visible_lines - 1) / 2, 0)
	} else {
		target_row
	}
	start_column := f64(range.start.column)
	end_column := f64(range.end.column)
	centered_x := if visible_columns := state.host.visible_column_count(&state.preview_editor) {
		rust_min(rust_max(end_column - visible_columns + 1, 0), start_column)
	} else {
		f64(0)
	}
	state.host.configure_editor(&state.preview_editor, .forbid_vertical_scroll, false)
	state.host.set_scroll_position(&state.preview_editor, ScrollPoint{centered_x, centered_y})
	state.host.configure_editor(&state.preview_editor, .forbid_vertical_scroll, true)
}

pub fn (preview &EditorPreviewHandle) adjust_to_new_size() { preview.scroll_to_focus_match() }

fn rust_max(a f64, b f64) f64 { return if math.is_nan(a) || a < b { b } else { a } }

fn rust_min(a f64, b f64) f64 { return if math.is_nan(a) || a > b { b } else { a } }

fn rust_float_to_u32(value f64) u32 {
	if math.is_nan(value) || value <= 0 { return 0 }
	if value >= f64(~u32(0)) { return ~u32(0) }
	return u32(value)
}
