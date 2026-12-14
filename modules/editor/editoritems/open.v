// SPDX-License-Identifier: GPL-3.0-or-later
module editoritems

// Open a path-like target and apply an optional one-based row/column. Directory
// targets activate the project panel. A missing or unsupported target is false.
pub fn open_resolved_target(host &Host, workspace &WeakEntity, target &OpenTarget) !bool {
	mut live := workspace.upgrade() or { return error('workspace update: workspace dropped') }
	mut open_task := start_task(host, Request{ kind: .open_paths, target: live.id(), text: target.path.clone(), flag: true }, []Entity{}) or {
		live.drop()
		return err
	}
	live.drop()
	defer { open_task.drop() }
	opened := open_task.wait()!
	mut leases := []Entity{}
	for item in opened.items {
		if item.present && item.id != 0 { leases << adopt_entity(host, item.entity_kind, item.id) }
	}
	defer {
		for mut lease in leases { lease.drop() }
	}
	if opened.items.len != 1 {
		$if debug ? {
			panic('Received ${opened.items.len} items for one path ${target.path}')
		}
		host.command(Command{ kind: .log_error, text: 'Received ${opened.items.len} items for one path ${target.path}' })!
	}
	if opened.items.len == 0 { return false }
	item := &opened.items[opened.items.len - 1]
	if target.is_file {
		if !item.present { return false }
		if item.error_text.present {
			return error('opening ${target.path}: ${item.error_text.value}')
		}
		if target.row.present && item.is_editor {
			navigate_opened_item(host, item.id, target.row, target.column) or {
				host.command(Command{ kind: .log_error, text: err.msg() })!
			}
		}
		return true
	}
	if target.is_dir {
		mut current := workspace.upgrade() or { return error('workspace dropped while opening directory') }
		defer { current.drop() }
		host.command(Command{ kind: .activate_project_panel, target: current.id() })!
		return true
	}
	return false
}

fn navigate_opened_item(host &Host, editor_id u64, row OptionalId, column OptionalId) ! {
	snapshot := host.snapshot(editor_id)!
	if !snapshot.singleton || snapshot.buffers.len != 1 { return }
	zero_row := if row.value > 0 { row.value - 1 } else { 0 }
	zero_column := if column.present && column.value > 0 { column.value - 1 } else { 0 }
	core := host.core.get()
	point := core.api.external_point(core.id, snapshot.buffers[0].id, Point{ row: u32(zero_row), column: u32(zero_column) })!
	host.command(Command{ kind: .go_to_point, target: editor_id, point_ranges: [PointRange{ start: point, end: point }] })!
}

pub struct ShowDocumentTask implements Owned {
	host    Host
	request LspShowDocumentRequest
mut:
	open_task Task
	consumed  bool
}

pub fn handle_lsp_show_document(host &Host, workspace &Entity, source &LspShowDocumentRequest) ![]ShowDocumentTask {
	if source.response.len != 1 {
		return error('show-document request must own its responder entity')
	}
	request := source.clone()
	if request.external {
		host.command(Command{ kind: .open_url, text: request.uri.clone() })!
		host.command(Command{ kind: .respond_show_document, target: request.response[0].id(), number: request.response_id, flag: true })!
		return []ShowDocumentTask{}
	}
	core := host.core.get()
	abs_path := core.api.uri_to_file_path(core.id, &request.uri) or {
		host.command(Command{ kind: .log_error, text: 'language server requested to show document with unsupported uri ${request.uri}' })!
		host.command(Command{ kind: .respond_show_document, target: request.response[0].id(), number: request.response_id, flag: false })!
		return []ShowDocumentTask{}
	}
	task := start_task(host, Request{ kind: .open_abs_path, target: workspace.id(), text: abs_path, flag: false, other_flag: request.take_focus }, []Entity{})!
	return [ShowDocumentTask{ host: host.clone(), request: request, open_task: task }]
}

pub fn (mut task ShowDocumentTask) run() ! {
	if task.consumed { return error('show-document continuation already consumed') }
	task.consumed = true
	mut success := false
	if opened := task.open_task.wait() {
		mut leases := []Entity{}
		for item in opened.items {
			if item.present && item.id != 0 {
				leases << adopt_entity(&task.host, item.entity_kind, item.id)
			}
		}
		defer {
			for mut lease in leases { lease.drop() }
		}
		if opened.items.len == 1 && opened.items[0].present && !opened.items[0].error_text.present {
			item := &opened.items[0]
			success = true
			if item.is_editor && task.request.selection.len > 0 {
				if snapshot := task.host.snapshot(item.id) {
					selection := task.request.selection[0]
					core := task.host.core.get()
					start := core.api.utf16_point(core.id, &snapshot, selection.start, .left) or {
						task.respond(false)!
						return
					}
					end := core.api.utf16_point(core.id, &snapshot, selection.end, .left) or {
						task.respond(false)!
						return
					}
					a := anchor_at(&task.host, &snapshot, start, .left) or {
						task.respond(false)!
						return
					}
					b := anchor_at(&task.host, &snapshot, end, .right) or {
						task.respond(false)!
						return
					}
					task.host.command(Command{ kind: .autoscroll_center, target: item.id }) or { success = false }
					task.host.command(Command{ kind: .select_ranges, target: item.id, anchor_ranges: [AnchorRange{ start: a, end: b }] }) or { success = false }
				} else {
					success = false
				}
			}
		} else {
			for item in opened.items {
				if item.error_text.present {
					task.host.command(Command{ kind: .log_error, text: 'failed to show document for a language server: ${item.error_text.value}' })!
				}
			}
		}
	} else {
		task.host.command(Command{ kind: .log_error, text: 'failed to show document for a language server: ${err.msg()}' })!
	}
	task.respond(success)!
}

fn (task &ShowDocumentTask) respond(success bool) ! {
	task.host.command(Command{ kind: .respond_show_document, target: task.request.response[0].id(), number: task.request.response_id, flag: success })!
}
