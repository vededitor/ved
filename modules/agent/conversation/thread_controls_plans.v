// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import modules.agent.acp.acpthread

pub fn (view &ThreadView) render_plan_summary(plan &acpthread.Plan, window &Window, cx &ViewContext) UiElement {
	mut title := UiElement{}
	if plan.content.kind == .items {
		title = view.render_plan_items_title(plan, window, cx)
	} else {
		mut children := [ctrl_label('Plan')]
		if markdown := plan.content.markdown {
			if heading := markdown_plan_heading(markdown.text) { children << ctrl_label(heading) }
		}
		title = UiElement{
			kind:     'h_flex'
			children: children
			style:    {
				'truncate': 'true'
				'color':    'muted'
			}
		}
	}
	mut children := [
		UiElement{
			kind:  'disclosure'
			id:    'plan_disclosure'
			style: {
				'expanded': view.plan_expanded.str()
			}
		},
		title,
	]
	if plan.content.kind == .markdown {
		if path := plan.content.path {
			children << ctrl_button('open-plan-file', 'Open Plan File', 'open_plan', {
				'path':             path.clone()
				'stop_propagation': 'true'
			})
		}
	}
	children << ctrl_button('dismiss-plan', 'Clear Plan', 'clear_plan', {
		'stop_propagation': 'true'
	})
	return UiElement{
		kind:     'h_flex'
		id:       'plan_summary'
		children: children
		style:    {
			'border_bottom': view.plan_expanded.str()
			'gap':           '1'
		}
		actions:  [ctrl_action('toggle_plan', {})]
	}
}

pub fn (view &ThreadView) open_plan_file(path string, mut window Window, mut cx ViewContext) {
	// The project adapter resolves a project path before falling back to an
	// absolute path; both branches retain focus and report asynchronous errors.
	cx.effect(HostEffect{
		kind:       'workspace.open_plan_path'
		session_id: view.session_id.clone()
		payload:    {
			'path':                       path
			'focus':                      'true'
			'resolve_project_path_first': 'true'
			'window':                     window.id.clone()
		}
	})
}

fn plan_stats_in_progress_entry(stats &acpthread.PlanStats) ?acpthread.PlanEntry {
	if entry := stats.in_progress_entry { return entry.clone() }
	return none
}

pub fn (view &ThreadView) render_plan_items_title(plan &acpthread.Plan, window &Window, cx &ViewContext) UiElement {
	stats := plan.stats()
	if entry := plan_stats_in_progress_entry(&stats) {
		if !view.plan_expanded {
			mut children := [ctrl_label('Current:'), UiElement{
				kind:           'markdown'
				markdown:       entry.content
				markdown_style: plan_label_markdown_style(entry.source.status, window, cx)
				style:          {
					'line_clamp': '1'
				}
			}]
			if stats.pending > 0 {
				children << UiElement{
					kind:  'label'
					text:  '${stats.pending} left'
					style: {
						'position':   'right'
						'background': view.activity_bar_bg(cx)
						'gradient':   '90,background/0.2,background'
					}
				}
			}
			return UiElement{
				kind:     'h_flex'
				children: children
				style:    {
					'truncate': 'true'
					'cursor':   'default'
					'gap':      '1'
				}
			}
		}
	}
	return UiElement{
		kind:     'h_flex'
		children: [ctrl_label('Plan'), ctrl_label(plan_summary_label(&stats, plan.entries().len))]
		style:    {
			'justify': 'between'
			'color':   'muted'
		}
	}
}

pub fn (view &ThreadView) render_plan_body(plan &acpthread.Plan, window &Window, cx &ViewContext) UiElement {
	if plan.content.kind == .items {
		return view.render_plan_entries(plan.content.items, window, cx)
	}
	mut children := []UiElement{}
	if markdown := plan.content.markdown {
		children << view.render_markdown(markdown, themed_markdown_style(window, cx), cx)
	}
	return UiElement{
		kind:     'v_flex'
		id:       'plan_markdown'
		children: children
		style:    {
			'max_height': '64'
			'overflow_y': 'scroll'
			'padding_x':  '2'
			'padding_y':  '1'
			'background': cx.ui.theme.editor_background.clone()
			'text_size':  'xsmall'
		}
	}
}

pub fn (view &ThreadView) render_plan_entries(entries []acpthread.PlanEntry, window &Window, cx &ViewContext) UiElement {
	mut children := []UiElement{}
	for index, entry in entries {
		icon, color := match entry.source.status {
			.in_progress { 'todo_progress', 'accent' }
			.completed { 'todo_complete', 'success' }
			.cancelled { 'close', 'muted' }
			else { 'todo_pending', 'muted' }
		}
		children << UiElement{
			kind:     'h_flex'
			id:       'plan_entry_row:${index}'
			tooltip:  entry.content.text.clone()
			style:    {
				'padding_x':     '2'
				'padding_y':     '1'
				'gap':           '2'
				'border_bottom': (index < entries.len - 1).str()
				'overflow':      'hidden'
				'background':    cx.ui.theme.editor_background.clone()
				'fade_right':    'true'
			}
			children: [
				UiElement{
					kind:  'icon'
					text:  icon
					style: {
						'color':            color
						'rotate_animation': (entry.source.status == .in_progress).str()
					}
				},
				UiElement{ kind: 'markdown', markdown: entry.content, markdown_style: plan_label_markdown_style(entry.source.status, window, cx) },
			]
		}
	}
	return UiElement{
		kind:     'v_flex'
		id:       'plan_items_list'
		children: children
		style:    {
			'max_height': '40'
			'overflow_y': 'scroll'
		}
	}
}

pub fn (view &ThreadView) render_context_compaction(entry_ix int, compaction &acpthread.ContextCompaction, window &Window, cx &ViewContext) UiElement {
	blocks := compaction.summary.blocks()
	has_details := blocks.len > 0 || compaction.error != none
	expanded := view.controls.compaction_expanded[entry_ix]
	label := match compaction.status.kind {
		.in_progress { 'Compacting Context…' }
		.completed { 'Context Compacted' }
		.failed { 'Compaction Failed' }
		.canceled { 'Compaction Canceled' }
		.other { 'Context Compaction' }
	}
	mut header := ctrl_disabled(ctrl_button('context-compaction:${entry_ix}', label, 'toggle_compaction', {
		'index': entry_ix.str()
	}), !has_details)
	header.style['loading'] = compaction.is_in_progress().str()
	header.style['icon'] = 'compact'
	if has_details {
		header.style['end_icon'] = if expanded { 'chevron_up' } else { 'chevron_down' }
	}
	mut children := [UiElement{ kind: 'h_flex', children: [ctrl_divider(), header, ctrl_divider()] }]
	if expanded && has_details {
		if blocks.len > 0 {
			mut content := []UiElement{}
			for index, block in blocks {
				content << view.render_output_content_block(entry_ix, index, &block, none, true, window, cx)
			}
			children << UiElement{
				kind:     'v_flex'
				id:       'compaction-summary:${entry_ix}'
				style:    {
					'padding': '2'
					'gap':     '2'
				}
				children: content
			}
		}
		if failure := compaction.error {
			mut style := themed_markdown_style(window, cx)
			style.text_color = 'error'
			children << view.render_markdown(failure, style, cx)
		}
		children << ctrl_button('compaction-summary-collapse:${entry_ix}', 'Collapse', 'collapse_compaction', {
			'index': entry_ix.str()
		})
	}
	return UiElement{
		kind:     'v_flex'
		id:       'compaction:${entry_ix}'
		children: children
		style:    {
			'padding_x':  '5'
			'border':     if expanded && has_details { 'border' } else { 'transparent' }
			'background': if expanded && has_details {
				'editor_background/0.2'
			} else {
				'transparent'
			}
			'rounded':    'small'
		}
	}
}

pub fn (mut view ThreadView) toggle_compaction_expansion(entry_ix int, mut window Window, mut cx ViewContext) {
	if view.list_state.follow_tail && !view.controls.compaction_expanded[entry_ix] {
		view.list_state.follow_tail = false
	}
	view.controls.compaction_expanded[entry_ix] = !view.controls.compaction_expanded[entry_ix]
	cx.effect(HostEffect{
		kind:       'list_state.remeasure_items'
		session_id: view.session_id.clone()
		payload:    {
			'start': entry_ix.str()
			'end':   (entry_ix + 1).str()
		}
	})
	view.refresh_thread_search(mut window, mut cx)
	cx.notify()
}

pub fn (view &ThreadView) render_edits_summary(changed []ThreadChangedBuffer, expanded bool, pending_edits bool, cx &ViewContext) UiElement {
	mut added := 0
	mut removed := 0
	for buffer in changed {
		added += buffer.lines_added
		removed += buffer.lines_removed
	}
	word := if changed.len == 1 { 'file' } else { 'files' }
	mut summary := UiElement{
		kind:    'h_flex'
		id:      'edits-container'
		text:    if pending_edits {
			'Editing ${changed.len} ${word}…'
		} else {
			'Edits • ${changed.len} ${word}'
		}
		style:   {
			'disclosure': expanded.str()
			'pulse':      pending_edits.str()
		}
		actions: [ctrl_action('toggle_edits', {})]
	}
	if !pending_edits {
		summary.children << UiElement{
			kind:  'diff_stat'
			id:    'total'
			style: {
				'added':   added.str()
				'removed': removed.str()
			}
		}
	}
	mut reject := ctrl_disabled(ctrl_button('reject-all-changes', 'Reject All', 'reject_all', {}), pending_edits)
	mut keep := ctrl_disabled(ctrl_button('keep-all-changes', 'Keep All', 'keep_all', {}), pending_edits)
	if pending_edits {
		reject.tooltip = 'Wait until file edits are complete.'
		keep.tooltip = 'Wait until file edits are complete.'
	}
	return UiElement{
		kind:     'h_flex'
		style:    {
			'justify':       'between'
			'wrap':          'true'
			'border_bottom': expanded.str()
		}
		children: [summary, UiElement{
			kind:     'h_flex'
			children: [
				ctrl_button('review-changes', 'Review Changes', 'open_agent_diff', {}),
				ctrl_divider(),
				reject,
				keep,
			]
		}]
	}
}

pub fn (view &ThreadView) is_subagent_canceled_or_failed(cx &ViewContext) bool {
	parent_id := view.parent_session_id or { return false }
	if view.thread.subagent_association != none && view.thread.received_session_state {
		return SubagentCardState.from_acp_subagent(view.thread, none).status.is_failed_or_canceled()
	}
	server := cx.thread_runtime.parents[view.server_view_id] or { return false }
	parent_view := server.thread_view(parent_id) or { return false }
	call := parent_view.thread.tool_call_for_subagent(view.session_id.clone()) or { return false }
	return SubagentStatus.from_tool_call(call, cx).is_failed_or_canceled()
}

pub fn (view &ThreadView) render_subagent_titlebar(cx &ViewContext) ?UiElement {
	if view.parent_session_id == none { return none }
	parent := view.thread.parent_session_id or { return none }
	done := view.thread.status() == .idle
	failed := view.is_subagent_canceled_or_failed(cx)
	can_stop := !done && if association := view.thread.subagent_association {
		association.can_cancel
	} else {
		true
	}
	mut children := [UiElement{
		kind:     'h_flex'
		children: [
			UiElement{ kind: 'icon', text: 'forward_arrow_up' },
			UiElement{ kind: 'editor', id: view.core.title_editor.focus_handle.clone(), text: view.core.title_editor.text.clone() },
		]
	}]
	if done {
		children << UiElement{
			kind:  'icon'
			text:  if failed { 'close' } else { 'check' }
			style: {
				'color': if failed { 'error' } else { 'success' }
			}
		}
	}
	if can_stop {
		children << ctrl_button('stop_subagent', 'Stop Subagent', 'stop_subagent', {
			'session_id': view.session_id.clone()
		})
	}
	children << ctrl_button('minimize_subagent', 'Minimize Subagent', 'navigate_thread', {
		'session_id': parent.clone()
	})
	mut style := ctrl_bound_style(cx)
	style['border_bottom'] = '1'
	style['border_dashed'] = (done && failed).str()
	style['background'] = 'editor_background/0.2'
	return UiElement{ kind: 'h_flex', id: 'subagent-titlebar', children: children, style: style }
}
