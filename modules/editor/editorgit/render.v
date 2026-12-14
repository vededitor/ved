// SPDX-License-Identifier: GPL-3.0-or-later
module editorgit

pub fn render_hunk_as_staged(status HunkStatus) bool { return !has_secondary_hunk(status) }

pub fn hidden_unstaged_render_hunk_as_staged(_ HunkStatus) bool { return false }

pub fn renderer_hunk_as_staged(renderer &Renderer, status HunkStatus, host &Host) bool {
	if renderer.kind == .hidden_unstaged { return hidden_unstaged_render_hunk_as_staged(status) }
	if renderer.kind == .custom {
		assert renderer.owner.len == 1
		reply := query(host, Query{ kind: .renderer_as_staged, target: renderer.owner[0].id, flag: has_secondary_hunk(status), auxiliary: number_status(status) })
		return reply.flag
	}
	return render_hunk_as_staged(status)
}

fn number_status(status HunkStatus) u64 { return u64(status.kind) | (u64(status.secondary) << 32) }

pub fn (_ DefaultDiffHunkRenderer) render_hunk_controls(request RenderHunkRequest, host &Host) Node {
	return default_render_hunk_controls(request, host)
}

pub fn (_ HiddenDiffHunkRenderer) render_hunk_controls(request RenderHunkRequest, host &Host) Node {
	return hidden_render_hunk_controls(request, host)
}

pub fn (_ HiddenUnstagedDiffHunkRenderer) render_hunk_controls(request RenderHunkRequest, host &Host) Node {
	return hidden_unstaged_render_hunk_controls(request, host)
}

pub fn default_render_hunk_controls(request RenderHunkRequest, host &Host) Node {
	return render_diff_hunk_controls(&request, host)
}

pub fn hidden_render_hunk_controls(_ RenderHunkRequest, _ &Host) Node { return Node{} }

pub fn hidden_unstaged_render_hunk_controls(_ RenderHunkRequest, _ &Host) Node { return Node{} }

pub fn render_with_renderer(renderer &Renderer, request RenderHunkRequest, host &Host) Node {
	if renderer.kind == .hidden { return hidden_render_hunk_controls(request, host) }
	if renderer.kind == .hidden_unstaged {
		return hidden_unstaged_render_hunk_controls(request, host)
	}
	if renderer.kind == .custom {
		assert renderer.owner.len == 1
		reply := create(host, CreateRequest{ kind: .custom_render, natives: renderer.owner.clone(), hunk_requests: [request.clone()] })
		assert reply.nodes.len == 1
		return reply.nodes[0].clone()
	}
	return default_render_hunk_controls(request, host)
}

fn attr(kind AttributeKind, number f32) Attribute { return Attribute{ kind: kind, number: number } }

fn text_attr(kind AttributeKind, text string) Attribute {
	return Attribute{ kind: kind, text: text.clone() }
}

fn color_attr(kind AttributeKind, color Color) Attribute {
	return Attribute{ kind: kind, color: color }
}

fn opacity(color Color, factor f32) Color {
	clipped := if factor < 0 {
		f32(0)
	} else if factor > 1 {
		f32(1)
	} else {
		factor
	}
	return Color{ h: color.h, s: color.s, l: color.l, a: color.a * clipped }
}

fn action_callback(host &Host, action Action) Callback {
	return Callback{ kind: .dispatch_action, action: action, host: host.clone() }
}

fn action_button(host &Host, id string, icon string, tooltip string, action Action, small bool) Node {
	size := if small { AttributeKind.icon_small } else { AttributeKind.icon_xsmall }
	return Node{
		kind:       .icon_button
		attributes: [text_attr(.id, id), text_attr(.icon, icon), text_attr(.color, 'Muted'),
			attr(size, 0), text_attr(.tooltip, tooltip)]
		callbacks:  [action_callback(host, action)]
	}
}

fn avatar_node(uri &[]string) Node {
	mut container := Node{
		kind:       .div
		attributes: [attr(.width, 20), attr(.height, 20), attr(.shrink_0, 0), attr(.rounded_full, 0),
			attr(.overflow_hidden, 0)]
	}
	if uri.len > 0 {
		container.children << Node{
			kind:       .avatar
			attributes: [
				text_attr(.text, uri[0].clone()),
				attr(.avatar_size, 20),
			]
		}
	} else {
		container.children << Node{
			kind:       .icon
			attributes: [
				text_attr(.icon, 'Person'),
				attr(.icon_small, 0),
				text_attr(.color, 'Muted'),
			]
		}
	}
	return Node{ kind: container.kind, attributes: container.attributes.clone(), children: container.children.clone() }
}

fn input_node(editor &Native, theme Theme) Node {
	return Node{
		kind:       .div
		attributes: [attr(.flex_1, 0), attr(.border, 1), color_attr(.border_color, theme.border),
			attr(.rounded_md, 0), color_attr(.background, theme.editor_background),
			attr(.padding_x, 2), attr(.padding_y, 1)]
		children:   [Node{ kind: .native, natives: [clone_native(editor)] }]
	}
}

pub fn render_diff_review_button(editor &Editor, display_row u32, width f32) Node {
	snapshot := editor_snapshot(editor)
	return Node{
		kind:       .h_flex
		attributes: [text_attr(.id, 'diff_review_button'), attr(.cursor_pointer, 0),
			attr(.width, width - 1), attr(.relative_height, 0.9), attr(.justify_center, 0),
			attr(.rounded_sm, 0), attr(.border, 1),
			color_attr(.border_color, opacity(snapshot.theme.text, 0.1)),
			color_attr(.background, opacity(snapshot.theme.text, 0.15)),
			color_attr(.hover_background, opacity(snapshot.theme.icon_accent, 0.4)),
			color_attr(.hover_border, opacity(snapshot.theme.icon_accent, 0.5)),
			text_attr(.tooltip, 'Add Review (drag to select multiple lines)')]
		children:   [Node{
			kind:       .icon
			attributes: [
				text_attr(.icon, 'Plus'),
				attr(.icon_small, 0),
			]
		}]
		callbacks:  [Callback{ kind: .start_drag, row: display_row, weak_editor: [weak_editor(editor)], host: editor.host.clone() }]
	}
}

pub fn format_line_ranges(ranges &[]RowRange) Texts {
	if ranges.len == 0 { return Texts{} }
	mut formatted := Texts{}
	for range in ranges {
		start := range.start + 1
		end := range.end + 1
		if start == end {
			formatted.values << 'Line ${start}'
		} else {
			formatted.values << 'Lines ${start}-${end}'
		}
	}
	// git.rs:L2506:C126 translated
	// Don't show label for single line in single excerpt
	if ranges.len == 1 && ranges[0].start == ranges[0].end { return Texts{} }
	return Texts{ values: [formatted.values.join(' ⋯ ')] }
}

pub fn render_diff_review_overlay(host &Host, target &WeakEditor, prompt &Native, key &DiffHunkKey) Node {
	theme_reply := query(host, Query{ kind: .theme })
	mut comments := Comments{}
	mut expanded := true
	mut inline_editors := []InlineEdit{}
	mut avatar := []string{}
	mut rows := []RowRange{}
	owners := upgrade_editor(target)
	if owners.values.len > 0 {
		core := owners.values[0].core[0].get()
		lock core.state {
			editor := &core.state.values[0]
			snapshot := editor_snapshot(editor)
			values := comments_for_hunk(editor, key, &snapshot)
			comments.values = values.values.clone()
			for overlay in editor.overlays {
				if !hunk_keys_match(host, &snapshot, &overlay.key, key) { continue }
				expanded = overlay.comments_expanded
				inline_editors = overlay.inline_edits.clone()
				avatar = overlay.avatar_uri.clone()
				start := anchor_point(host, &snapshot, overlay.range.start)
				end := anchor_point(host, &snapshot, overlay.range.end)
				// git.rs:L2532:C127 translated
				// Get line ranges per excerpt to detect discontinuities
				ranges := query(host, Query{ kind: .range_to_buffers, target: snapshot.owner.id, points: PointRange{ start: start, end: end } })
				for range in ranges.spans {
					rows << RowRange{ start: range.points.start.row, end: range.points.end.row }
				}
				break
			}
		}
	}
	return build_review_overlay(host, prompt, theme_reply.theme, &comments, expanded, &inline_editors, &avatar, &rows)
}

fn build_review_overlay(host &Host, prompt &Native, theme Theme, comments &Comments, expanded bool, inline_editors &[]InlineEdit, avatar &[]string, rows &[]RowRange) Node {
	mut root := Node{
		kind:       .v_flex
		attributes: [attr(.width_full, 0), color_attr(.background, theme.editor_background),
			attr(.border_bottom, 1), color_attr(.border_color, theme.border), attr(.padding_x, 2),
			attr(.padding_bottom, 2), attr(.gap, 2)]
	}
	// git.rs:L2571:C128 translated
	// Line range indicator (only shown for multi-line selections or multiple excerpts)
	labels := format_line_ranges(rows)
	if labels.values.len > 0 {
		root.children << Node{
			kind:       .h_flex
			attributes: [attr(.width_full, 0), attr(.padding_x, 2)]
			children:   [Node{
				kind:       .label
				attributes: [
					text_attr(.text, labels.values[0].clone()),
					attr(.label_small, 0),
					text_attr(.color, 'Muted'),
				]
			}]
		}
	}
	// git.rs:L2585:C129 translated
	// Top row: editable input with user's avatar
	input := Node{
		kind:       .h_flex
		attributes: [attr(.width_full, 0), attr(.items_center, 0), attr(.gap, 2), attr(.padding_x, 2),
			attr(.padding_y, 1.5), attr(.rounded_md, 0),
			color_attr(.background, theme.surface_background)]
		children:   [
			avatar_node(avatar),
			input_node(prompt, theme),
			Node{
				kind:       .h_flex
				attributes: [attr(.shrink_0, 0), attr(.gap, 1)]
				children:   [action_button(host, 'diff-review-close', 'Close', 'Close', Action{ kind: .cancel }, false),
					action_button(host, 'diff-review-add', 'Return', 'Add comment', Action{ kind: .submit_review }, false)]
			},
		]
	}
	root.children << input.clone()
	// git.rs:L2651:C130 translated
	// Expandable comments section (only shown when there are comments)
	if comments.values.len > 0 {
		root.children << render_comments_section(host, comments, expanded, inline_editors, avatar, theme)
	}
	return root.clone()
}

pub fn render_comments_section(host &Host, comments &Comments, expanded bool, inline_editors &[]InlineEdit, avatar &[]string, theme Theme) Node {
	count := comments.values.len
	suffix := if count == 1 { '' } else { 's' }
	icon := if expanded { 'ChevronDown' } else { 'ChevronRight' }
	// git.rs:L2680:C131 translated
	// Header with expand/collapse toggle
	header := Node{
		kind:       .h_flex
		attributes: [
			text_attr(.id, 'review-comments-header'),
			attr(.width_full, 0),
			attr(.items_center, 0),
			attr(.gap, 1),
			attr(.padding_x, 2),
			attr(.padding_y, 1),
			attr(.cursor_pointer, 0),
			attr(.rounded_md, 0),
			color_attr(.hover_background, theme.ghost_hover),
		]
		callbacks:  [action_callback(host, Action{ kind: .toggle_comments })]
		children:   [
			Node{
				kind:       .icon
				attributes: [text_attr(.icon, icon), attr(.icon_small, 0), text_attr(.color, 'Muted')]
			},
			Node{
				kind:       .label
				attributes: [text_attr(.text, '${count} Comment${suffix}'), attr(.label_small, 0),
					text_attr(.color, 'Muted')]
			},
		]
	}
	mut root := Node{ kind: .v_flex, attributes: [attr(.width_full, 0), attr(.gap, 1)], children: [header.clone()] }
	// git.rs:L2717:C132 translated
	// Comments list (when expanded)
	if expanded {
		for comment in comments.values {
			mut editors := Natives{}
			for inline_edit in inline_editors {
				if inline_edit.id == comment.id {
					editors.values << clone_native(&inline_edit.editor)
					break
				}
			}
			root.children << render_comment_row(host, &comment, &editors, avatar, theme, false)
		}
	}
	return root.clone()
}

pub fn render_comment_row(host &Host, comment &StoredReviewComment, inline_editor &Natives, avatar &[]string, theme Theme, small_icons bool) Node {
	mut root := Node{
		kind:       .h_flex
		attributes: [attr(.width_full, 0), attr(.items_center, 0), attr(.gap, 2), attr(.padding_x, 2),
			attr(.padding_y, 1.5), attr(.rounded_md, 0),
			color_attr(.background, theme.surface_background)]
		children:   [avatar_node(avatar)]
	}
	if inline_editor.values.len > 0 {
		// git.rs:L2770:C133 translated
		// Inline edit mode: show an editable text field
		root.children << input_node(&inline_editor.values[0], theme)
	} else {
		root.children << Node{
			kind:       .div
			attributes: [attr(.flex_1, 0), attr(.text_small, 0), color_attr(.color, theme.text)]
			// git.rs:L2782:C134 translated
			// Display mode: show the comment text
			children:   [Node{ kind: .raw_text, attributes: [text_attr(.text, comment.comment.clone())] }]
		}
	}
	if inline_editor.values.len > 0 {
		root.children << Node{
			kind:       .h_flex
			attributes: [attr(.gap, 1)]
			children:   [
				// git.rs:L2791:C135 translated
				// Editing mode: show close and confirm buttons
				action_button(host, 'diff-review-cancel-edit-${comment.id}', 'Close', 'Cancel', Action{ kind: .cancel_edit, id: comment.id }, small_icons),
				action_button(host, 'diff-review-confirm-edit-${comment.id}', 'Return', 'Confirm', Action{ kind: .confirm_edit, id: comment.id }, small_icons),
			]
		}
	} else {
		// git.rs:L2830:C136 translated
		// Display mode: no action buttons for now (edit/delete not yet implemented)
		root.children << Node{}
	}
	return root.clone()
}

fn hunk_button(editor &Editor, request &RenderHunkRequest, kind EventKind, id string, label string, tooltip string, action string, icon string) Node {
	mut attributes := [
		Attribute{ kind: .id, text: id.clone(), id: u64(request.display_row), flag: true },
		text_attr(.tooltip_action, tooltip),
		Attribute{ kind: .tooltip_action, action: action.clone() },
	]
	node_kind := if icon.len > 0 { NodeKind.icon_button } else { NodeKind.button }
	if icon.len > 0 {
		attributes << text_attr(.icon, icon)
		attributes << attr(.square, 0)
		attributes << attr(.icon_small, 0)
	} else {
		attributes << text_attr(.text, label)
	}
	if kind in [.stage, .unstage] {
		attributes << attr(.alpha, if hunk_pending(request.status) { f32(0.66) } else { f32(1) })
	}
	if kind == .restore { attributes << Attribute{ kind: .disabled, flag: request.created_file } }
	return Node{ kind: node_kind, attributes: attributes.clone(), natives: [clone_native(&editor.focus)], callbacks: [Callback{ kind: kind, strong_editor: [clone_editor(&request.editor)], range: request.range, host: editor.host.clone() }] }
}

pub fn render_diff_hunk_controls(request &RenderHunkRequest, host &Host) Node {
	core := request.editor.core[0].get()
	mut nodes := []Node{}
	lock core.state {
		nodes << render_diff_hunk_controls_local(&core.state.values[0], request, host)
	}
	return nodes[0].clone()
}

fn render_diff_hunk_controls_local(editor &Editor, request &RenderHunkRequest, _ &Host) Node {
	snapshot := editor_snapshot(editor)
	mut operations := Operations{}
	if request.range.start.kind == .excerpt {
		diff := query(&editor.host, Query{ kind: .diff_for, target: editor.buffer.id, auxiliary: request.range.start.text.buffer_id })
		if diff.natives.len > 0 {
			reply := query(&editor.host, Query{ kind: .operations, target: diff.natives[0].id })
			operations = reply.operations
		}
	}
	secondary := has_secondary_hunk(request.status)
	show_stage := snapshot.settings.show_stage_restore_buttons && operations.present && ((secondary && operations.stage) || (!secondary && operations.unstage))
	show_restore := snapshot.settings.show_stage_restore_buttons && operations.present && operations.restore
	show_navigation := !snapshot.all_expanded
	if !show_stage && !show_restore && !show_navigation { return Node{} }
	mut root := Node{
		kind:       .h_flex
		attributes: [attr(.height, request.line_height), attr(.margin_right, 1), attr(.gap, 1),
			attr(.padding_x, 0.5), attr(.padding_bottom, 1), attr(.border_x, 1),
			attr(.border_bottom, 1), color_attr(.border_color, snapshot.theme.border_variant),
			attr(.rounded_bottom_lg, 0), color_attr(.background, snapshot.theme.editor_background),
			attr(.gap, 1), attr(.mouse_except_scroll, 0), attr(.shadow_md, 0)]
	}
	if show_stage {
		if secondary {
			root.children << hunk_button(editor, request, .stage, 'stage', 'Stage', 'Stage Hunk', 'git::ToggleStaged', '')
		} else {
			root.children << hunk_button(editor, request, .unstage, 'unstage', 'Unstage', 'Unstage Hunk', 'git::ToggleStaged', '')
		}
	}
	if show_restore {
		root.children << hunk_button(editor, request, .restore, 'restore', 'Restore', 'Restore Hunk', 'git::Restore', '')
	}
	if show_navigation {
		// git.rs:L3156:C145 translated
		// Disabled-state check for has_multiple_hunks remains intentionally inactive, as in Rust.
		root.children << hunk_button(editor, request, .next_hunk, 'next-hunk', '', 'Next Hunk', 'GoToHunk', 'ArrowDown')
		// git.rs:L3186:C146 translated
		// Disabled-state check for has_multiple_hunks remains intentionally inactive, as in Rust.
		root.children << hunk_button(editor, request, .previous_hunk, 'prev-hunk', '', 'Previous Hunk', 'GoToPreviousHunk', 'ArrowUp')
	}
	return root.clone()
}

pub fn dispatch_callback(callback &Callback) Node {
	if callback.kind == .dispatch_action {
		command(&callback.host, Command{ kind: .dispatch_action, action: callback.action })
		return Node{}
	}
	if callback.kind == .render_overlay {
		assert callback.weak_editor.len == 1 && callback.natives.len == 1 && callback.key.len == 1
		return render_diff_review_overlay(&callback.host, &callback.weak_editor[0], &callback.natives[0], &callback.key[0])
	}
	mut targets := Editors{ values: callback.strong_editor.clone() }
	if targets.values.len == 0 && callback.weak_editor.len > 0 {
		upgraded := upgrade_editor(&callback.weak_editor[0])
		targets.values = upgraded.values.clone()
	}
	if targets.values.len == 0 { return Node{} }
	core := targets.values[0].core[0].get()
	lock core.state {
		dispatch_editor_callback(mut core.state.values[0], callback)
	}
	return Node{}
}

fn dispatch_editor_callback(mut editor Editor, callback &Callback) {
	match callback.kind {
		.submit_review { submit_diff_review_comment(mut editor) }
		.confirm_edit { confirm_edit_review_comment(mut editor, callback.id) }
		.blame_notify { notify(editor) }
		.blame_ready {
			assert callback.natives.len == 1
			ready := query(&editor.host, Query{ kind: .blame_generated, target: callback.natives[0].id })
			if ready.flag {
				editor.pending_blame_observation.clear()
				show_blame_hover_popover(mut editor)
			}
		}
		.stage, .unstage {
			stage_or_unstage_diff_hunks(mut editor, callback.kind == .stage, AnchorRanges{ values: [AnchorRange{ start: callback.range.start, end: callback.range.start }] })
		}
		.restore {
			snapshot := editor_snapshot(editor)
			point := anchor_point(&editor.host, &snapshot, callback.range.start)
			restore_hunks_in_ranges(mut editor, PointRanges{ values: [PointRange{ start: point, end: point }] })
		}
		.next_hunk, .previous_hunk {
			snapshot := editor_snapshot(editor)
			anchor := if callback.kind == .next_hunk {
				callback.range.end
			} else {
				callback.range.start
			}
			point := anchor_point(&editor.host, &snapshot, anchor)
			go_to_hunk_before_or_after_position(editor, &snapshot, point, callback.kind == .next_hunk, true)
			expand_selected_diff_hunks(editor)
		}
		.start_drag { start_diff_review_drag(mut editor, callback.row) }
		.render_overlay, .dispatch_action {}
	}
}
