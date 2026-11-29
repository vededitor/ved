// SPDX-License-Identifier: GPL-3.0-or-later
module editorelement

// Source prepaint calls these individual methods in stages. The stages expose
// the same boundary to the translated root lifecycle: block resize must settle
// before cursor geometry and popovers use the final rows.
pub fn (e &EditorElement) layout_before_blocks(frame &LayoutFrame, selections SelectionsOutput, mut cx ElementContext) LayoutOutput {
	host := cx.layout.clone()
	mut output := LayoutOutput{ selections: selections.groups.clone(), active_rows: selections.active_rows.clone(), newest_head: selections.newest_head }
	gutter := layout_gutter(frame, &host)
	output.indent_guides = e.layout_indent_guides(frame, &host)
	output.wrap_guides = e.layout_wrap_guides(frame, &host)
	output.line_numbers = e.layout_line_numbers(&gutter, output.active_rows.clone(), if head := output.newest_head {
		?int(head.row)
	} else {
		?int(none)
	}, &host, mut cx)
	output.crease_toggles = e.layout_crease_toggles(frame, output.active_rows.clone(), &host, mut cx)
	e.prepaint_crease_toggles(mut output.crease_toggles, frame, mut cx)
	output.expand_toggles = e.layout_expand_toggles(frame, &host, mut cx)
	e.prepaint_expand_toggles(mut output.expand_toggles, mut cx)
	trailers := e.layout_crease_trailers(&host, mut cx)
	output.crease_trailers = e.prepaint_crease_trailers(trailers, frame, mut cx)
	output.hunks = e.layout_gutter_diff_hunks(frame, &host, host.settings.git_gutter_tracked_files, mut cx)
	output.word_diff_highlights = EditorElement.layout_word_diff_highlights(output.hunks.clone(), &host, frame.visible_rows.start)
	output.gutter_elements << e.layout_run_indicators(&gutter, &host, mut cx)
	output.gutter_elements << e.layout_bookmarks(&gutter, &host, mut cx)
	output.gutter_elements << e.layout_breakpoints(&gutter, &host, mut cx)
	if item := host.hover_gutter_item {
		if element := e.layout_gutter_hover_button(&gutter, item.clone(), mut cx) {
			output.gutter_elements << element
		}
	}
	if indicator := e.should_render_diff_review_button(frame, &host) {
		layout_effect('editor.render_diff_review_button', {
			'row':        indicator.row.str()
			'buffer_row': (indicator.buffer_row or { -1 }).str()
		}, mut cx)
	}
	output.blamed_rows = e.layout_blame_entries(frame, &host, none, mut cx)
	return output
}

pub fn (e &EditorElement) layout_after_blocks(frame &LayoutFrame, mut output LayoutOutput, mut cx ElementContext) {
	host := cx.layout.clone()
	output.cursors = e.layout_visible_cursors(frame, output.selections.clone(), output.blocks.row_block_types.clone(), &host, mut cx)
	output.navigation = e.layout_navigation_overlays(frame, &host, mut cx)
	output.inline_code_actions = e.layout_inline_code_actions(frame, &host, mut cx)
	if head := frame.newest_head {
		index := head.row - frame.visible_rows.start
		if index >= 0 && index < frame.line_layouts.len {
			mut trailer := ?CreaseTrailerLayout(none)
			for candidate in output.crease_trailers {
				if (candidate.element.data['line_index'] or { '-1' }).int() == index {
					trailer = candidate.clone()
					break
				}
			}
			output.inline_blame = e.layout_inline_blame(head.row, &frame.line_layouts[index], trailer, frame, &host, mut cx)
		}
	}
	e.layout_blame_popover(frame, &host, mut cx)
	output.diff_controls = e.layout_diff_hunk_controls(frame, &host, if point := frame.newest_head {
		?int(point.row)
	} else {
		?int(none)
	}, mut cx)
	output.context_menu = e.layout_cursor_popovers(frame, &host, mut cx)
	e.layout_gutter_menu(frame, &host, mut cx)
	menu := layout_context_menu_snapshot(&output)
	e.layout_hover_popovers(frame, &host, menu, mut cx)
	e.layout_signature_help(frame, &host, menu, mut cx)
}

fn layout_context_menu_snapshot(output &LayoutOutput) ?ContextMenuLayout {
	return output.context_menu
}

pub fn (e &EditorElement) layout_ui(frame &LayoutFrame, mut cx ElementContext) LayoutOutput {
	host := cx.layout.clone()
	selections := e.layout_selections(frame, &host.selection)
	mut projected_frame := frame.clone()
	projected_frame.newest_head = selections.newest_head
	mut output := e.layout_before_blocks(&projected_frame, selections, mut cx)
	output.blocks = e.render_blocks(&projected_frame, &host, output.indent_guides.clone(), mut cx)
	e.layout_blocks(mut output.blocks.non_spacer_blocks, &projected_frame, mut cx)
	e.layout_blocks(mut output.blocks.spacer_blocks, &projected_frame, mut cx)
	if output.blocks.resized_blocks.len == 0 {
		e.layout_after_blocks(&projected_frame, mut output, mut cx)
	}
	return output
}

// Source expand-button closure retains its anchor and direction rather than
// looking up whichever row happens to occupy the screen when it is clicked.
pub fn (e &EditorElement) dispatch_layout_action(action string, data map[string]string, mut cx ElementContext) {
	if action == 'editor.expand_excerpt' {
		direction := data['direction'] or { return }
		if direction !in ['up', 'down', 'up_and_down'] { return }
		anchor := data['anchor'] or { return }
		cx.emit(HostEffect{
			kind:      'editor.expand_excerpt'
			editor_id: e.editor_id
			data:      {
				'anchor':    anchor.clone()
				'direction': direction.clone()
			}
		})
	}
}
