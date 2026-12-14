// SPDX-License-Identifier: GPL-3.0-or-later
module markdownpreview

pub fn handle_url_click(mut view MarkdownPreviewView, url &string, project &[]ProjectSnapshot, alt bool) ! {
	path, fragment := split_local_url_fragment(url)
	if path.len == 0 {
		if fragment.len > 0 {
			view.requests << Request{ kind: .heading, view: [view.identity.downgrade()], target: LinkTarget{ kind: .heading, slug: fragment.clone() } }
		}
		return
	}
	source_views := [view.identity.downgrade()]
	requests := open_preview_url(&path, &fragment, &view.base_directory, &source_views, &view.workspace, project, &view.host, alt)!
	for i in 0 .. requests.len { view.requests << requests[i].clone() }
}

pub fn handle_render_url_click(model &MarkdownRender, url &string, host &Host, alt bool) ![]Request {
	path, fragment := split_local_url_fragment(url)
	if path.len == 0 {
		if fragment.len == 0 { return []Request{} }
		return [Request{ kind: .heading, view: [model.preview.clone()], target: LinkTarget{ kind: .heading, slug: fragment.clone() } }]
	}
	source_views := [model.preview.clone()]
	return open_preview_url(&path, &fragment, &model.base_directory, &source_views, &model.workspace, &model.project, host, alt)
}

pub fn complete_heading_click(mut view MarkdownPreviewView, request &Request) bool {
	if request.kind != .heading || request.view.len != 1 || request.view[0].id != view.identity.id || !request.view[0].is_alive() {
		return false
	}
	emit(mut view, Effect{ kind: .scroll_to_heading, target: view.markdown.id, text: request.target.slug.clone(), owners: [view.markdown.clone()] })
	if offset := view.parsed.heading_offsets[request.target.slug] {
		change_selection_to_source_index(mut view, offset, true)
	}
	return true
}

pub fn open_preview_url(url &string, fragment &string, base &string, source_view &[]WeakHandle, workspace &WeakHandle, project &[]ProjectSnapshot, host &Host, alt bool) ![]Request {
	decoded := decode_url_path(url)
	// Only :// bypasses local handling. A URI-scheme test here would mistake
	// main.rs:2 for a URI; tel:123 is deliberately attempted as a file first.
	if !decoded.contains('://') {
		parsed := host.parse_path_position(&decoded)!
		mut position := []SourcePosition{}
		if fragment.starts_with('L') {
			line_fragment := (*fragment)[1..]
			if point := source_position_from_fragment(&line_fragment) { position << point }
		}
		mut markdown_path := false
		if project.len == 1 {
			project_snapshot := project[0].clone()
			markdown_path = is_markdown_path(&parsed.path, &project_snapshot, host)
		}
		if !alt && workspace.is_alive() && markdown_path {
			mut target := LinkTarget{}
			if row := parsed.row {
				column := parsed.column or { u32(1) }
				target = LinkTarget{
					kind:   .position
					row:    if row > 0 { row - 1 } else { 0 }
					column: if column > 0 {
						column - 1
					} else {
						0
					}
				}
			} else if position.len > 0 {
				target = LinkTarget{ kind: .position, row: position[0].row, column: position[0].column }
			} else if fragment.len > 0 {
				target = LinkTarget{ kind: .heading, slug: fragment.clone() }
			}
			return [open_markdown_link_in_preview(&parsed.path, target, &decoded, base, source_view, workspace)]
		}
		mut path_with_position := ''
		if parsed.row != none {
			path_with_position = decoded.clone()
		} else if position.len > 0 {
			path_with_position = if position[0].column == 0 {
				'${decoded}:${position[0].row + 1}'
			} else {
				'${decoded}:${position[0].row + 1}:${position[0].column + 1}'
			}
		}
		if path_with_position.len > 0 {
			return [open_preview_path_with_position(&path_with_position, &decoded, base, workspace)]
		}
	}
	if workspace.is_alive() {
		host.open_url_or_file(workspace, &decoded, base)!
	} else {
		host.open_url(url)!
	}
	return []Request{}
}

pub fn open_markdown_link_in_preview(path &string, target LinkTarget, fallback &string, base &string, source_view &[]WeakHandle, workspace &WeakHandle) Request {
	return Request{ kind: .markdown_link, workspace: [workspace.clone()], view: source_view.clone(), path: path.clone(), fallback: fallback.clone(), base_directory: base.clone(), target: target }
}

// First continuation: resolve_open_target(PathMatching::Exact) has completed.
// A file continues through find_or_create_worktree then open_buffer; a miss
// keeps the exact decoded fallback and base directory for open_url_or_file.
pub fn complete_resolve_markdown_target(workspace &WorkspaceState, request &Request, resolved &ResolvedTarget) ![]Request {
	if request.kind != .markdown_link || request.workspace.len != 1 || !request.workspace[0].is_alive() {
		return error('Markdown link workspace was released')
	}
	if !resolved.found || !resolved.is_file {
		workspace.host.open_url_or_file(&request.workspace[0], &request.fallback, &request.base_directory)!
		return []Request{}
	}
	mut next := request.clone()
	next.kind = .open_link_buffer
	next.path = resolved.path.clone()
	next.owners = [workspace.project.handle.clone()]
	return [next]
}

// The external project continuation supplies the opened buffer.
// Source-view reuse precedes workspace-wide reuse, including Follow previews.
pub fn complete_open_markdown_buffer(mut workspace WorkspaceState, request &Request, buffer OpenedBuffer) !NativeHandle {
	if request.kind != .open_link_buffer || request.workspace.len != 1 || request.workspace[0].id != workspace.handle.id || !request.workspace[0].is_alive() {
		return error('stale Markdown link completion')
	}
	if request.view.len == 1 && request.view[0].is_alive() {
		for i in 0 .. workspace.views.len {
			if workspace.views[i].identity.id == request.view[0].id && is_previewing(&workspace.views[i], buffer.buffer.id) {
				navigate_to_link_target(mut workspace.views[i], &request.target)
				return workspace.views[i].identity.clone()
			}
		}
	}
	if i := find_preview_for_buffer(&workspace, buffer.buffer.id) {
		handle := workspace.views[i].identity.clone()
		workspace_emit(mut workspace, Effect{ kind: .activate_item, target: handle.id, activate: true, focus: true, owners: [handle.clone()] })
		navigate_to_link_target(mut workspace.views[i], &request.target)
		workspace.active_item = handle.id
		return handle
	}
	mut pane := workspace.active_pane
	if request.view.len == 1 && request.view[0].is_alive() {
		for pi in 0 .. workspace.panes.len {
			for ii in 0 .. workspace.panes[pi].items.len {
				if workspace.panes[pi].items[ii].handle.id == request.view[0].id {
					pane = pi
					break
				}
			}
		}
	}
	editor := workspace.host.create_editor(&buffer, &workspace.project)!
	handle := open_preview_in_pane(mut workspace, editor, pane)!
	for i in 0 .. workspace.views.len {
		if workspace.views[i].identity.id == handle.id {
			navigate_to_link_target(mut workspace.views[i], &request.target)
			break
		}
	}
	return handle
}

pub fn open_preview_path_with_position(path &string, fallback &string, base &string, workspace &WeakHandle) Request {
	return Request{ kind: .path_with_position, workspace: [workspace.clone()], path: path.clone(), fallback: fallback.clone(), base_directory: base.clone() }
}

pub fn complete_open_path_with_position(request &Request, opened bool, host &Host) ! {
	if request.kind != .path_with_position || request.workspace.len != 1 || !request.workspace[0].is_alive() {
		return error('Markdown link workspace was released')
	}
	if !opened {
		host.open_url_or_file(&request.workspace[0], &request.fallback, &request.base_directory)!
	}
}

pub fn fail_link(mut workspace WorkspaceState, stage &string, message &string) {
	context := match *stage {
		'worktree' { 'resolving Markdown preview link worktree' }
		'buffer' { 'opening Markdown preview link buffer' }
		else { 'opening Markdown preview link' }
	}
	workspace.errors << '${context}: ${*message}'
}
