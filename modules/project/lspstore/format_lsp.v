module lspstore

import json2

fn formatting_params(abs_path string, settings &FormattingSettings, range ?LspRange) !string {
	mut object := map[string]json2.Any{}
	object['textDocument'] = json2.Any({
		'uri': json2.Any(file_path_to_lsp_url(abs_path)!)
	})
	object['options'] = json2.Any({
		'tabSize':      json2.Any(settings.tab_size)
		'insertSpaces': json2.Any(settings.insert_spaces)
	})
	if selection := range { object['range'] = protocol_range_value(selection) }
	return json2.encode(object)
}

fn formatting_request_deadline(cx &LspContext) i64 {
	// GlobalLspSettings uses a zero duration to disable the request timeout.
	return if cx.request_timeout_ms > 0 { cx.now_ms + cx.request_timeout_ms } else { 0 }
}

fn decode_format_edits(payload string) ![]TextEdit {
	if payload == '' || payload == 'null' { return []TextEdit{} }
	items := json2.decode[[]json2.Any](payload)!
	mut result := []TextEdit{}
	for item in items {
		object := item.as_map()
		range := object['range'] or { return error('formatting edit has no range') }
		text := object['newText'] or { object['new_text'] or { json2.Any('') } }
		result << TextEdit{ range: decode_protocol_range(range)!, new_text: text.str() }
	}
	return result
}

fn diff_as_text_edits(snapshot &BufferSnapshot, after string) []TextEdit {
	mut edits := []TextEdit{}
	for change in minimal_text_changes(snapshot.text, after) {
		edits << TextEdit{ range: LspRange{ start: snapshot.point_for_offset(change.start), end: snapshot.point_for_offset(change.end) }, new_text: change.text.clone() }
	}
	return edits
}

pub fn (mut local LocalLspStore) format_ranges_via_lsp(buffer_id u64, ranges []LspRange, abs_path string, adapter &CachedLspAdapter, server &LanguageServer, settings &FormattingSettings, mut cx LspContext) !LspFormatRequest {
	buffer := cx.buffers[buffer_id] or { return error('buffer no longer exists') }
	if !buffer_supports_lsp_range_formatting(local, buffer, adapter, server, cx) {
		return LspFormatRequest{}
	}
	file_path_to_lsp_url(abs_path.clone())!
	id := cx.allocate_id()
	cx.formatter_operations[id] = FormatterOperation{ id: id, buffer: FormattableBuffer{ handle: buffer_id, abs_path: abs_path.clone() }, settings: settings.clone(), server_id: server.id, ranges: ranges, snapshot: buffer.snapshot(), stage: 'lsp_ranges', skip_apply: true }
	return LspFormatRequest{ supported: true, operation_id: id }
}

pub fn (mut local LocalLspStore) format_via_lsp(buffer_id u64, abs_path string, adapter &CachedLspAdapter, server &LanguageServer, settings &FormattingSettings, mut cx LspContext) !u64 {
	file_path_to_lsp_url(abs_path.clone())!
	buffer := cx.buffers[buffer_id] or { return error('buffer no longer exists') }
	id := cx.allocate_id()
	mut operation := FormatterOperation{ id: id, buffer: FormattableBuffer{ handle: buffer_id, abs_path: abs_path.clone() }, settings: settings.clone(), server_id: server.id, snapshot: buffer.snapshot(), stage: 'lsp_full', skip_apply: true }
	if buffer_supports_lsp_formatting(local, buffer, adapter, server, cx) {
		operation.request_id = cx.begin_request(server.id, 'textDocument/formatting', formatting_params(abs_path, settings, none)!)
		operation.deadline_ms = formatting_request_deadline(cx)
	} else if buffer_supports_lsp_range_formatting(local, buffer, adapter, server, cx) {
		// Whole-document range fallback returns one response directly. Only the
		// multi-selection path filters conflicts among separate range responses.
		operation.stage = 'lsp_range_full'
		operation.request_id = cx.begin_request(server.id, 'textDocument/rangeFormatting', formatting_params(abs_path, settings, LspRange{ end: buffer.point_for_offset(buffer.text.len) })!)
		operation.deadline_ms = formatting_request_deadline(cx)
	} else {
		operation.complete = true
	}
	cx.formatter_operations[id] = operation
	return id
}

pub fn (mut local LocalLspStore) resume_lsp_format(id u64, mut cx LspContext) !Pending[[]TextEdit] {
	mut operation := cx.formatter_operations[id] or { return error('unknown LSP formatting operation') }
	if operation.complete {
		if operation.error != '' { return error(operation.error) }
		return Pending[[]TextEdit]{ value: operation.edits.clone() }
	}
	finished := local.advance_lsp_format(mut operation, mut cx) or {
		operation.error = err.msg()
		operation.complete = true
		cx.formatter_operations[id] = operation
		return err
	}
	operation.complete = finished
	edits := operation.edits.clone()
	cx.formatter_operations[id] = operation
	return if finished { Pending[[]TextEdit]{ value: edits } } else { Pending[[]TextEdit]{} }
}

fn (mut local LocalLspStore) advance_lsp_format(mut operation FormatterOperation, mut cx LspContext) !bool {
	if operation.stage in ['lsp_full', 'lsp_range_full'] {
		response := cx.request_result(operation.request_id)!
		payload := response.value or {
			if operation.deadline_ms > 0 && operation.deadline_ms <= cx.now_ms {
				cx.cancel_request(operation.request_id)
				return error('formatting request timed out')
			}
			return false
		}
		mut edits := decode_format_edits(payload)!
		if edits.len == 0 { return true }
		if operation.stage == 'lsp_full' {
			current := cx.buffers[operation.buffer.handle] or { return error('buffer no longer exists') }
			if edits.len == 1 && edits[0].range.start == PointUtf16{} && edits[0].range.end == current.point_for_offset(current.text.len) {
				edits = diff_as_text_edits(current.snapshot(), edits[0].new_text)
			}
		}
		operation.edits = local.edits_from_lsp(operation.buffer.handle, edits, operation.server_id, none, cx)!
	} else {
		for operation.index < operation.ranges.len {
			range := operation.ranges[operation.index]
			if operation.request_id == 0 {
				mut covered := false
				for kept in operation.edits {
					if point_cmp(kept.range.start, range.start) <= 0 && point_cmp(range.end, kept.range.end) <= 0 {
						covered = true
						break
					}
				}
				if covered {
					operation.index++
					continue
				}
				abs_path := operation.buffer.abs_path or { return error('buffer is not backed by a file') }
				operation.request_id = cx.begin_request(operation.server_id, 'textDocument/rangeFormatting', formatting_params(abs_path, operation.settings, range)!)
				operation.deadline_ms = formatting_request_deadline(cx)
			}
			response := cx.request_result(operation.request_id)!
			payload := response.value or {
				if operation.deadline_ms > 0 && operation.deadline_ms <= cx.now_ms {
					cx.cancel_request(operation.request_id)
					return error('range formatting request timed out')
				}
				return false
			}
			range_edits := decode_format_edits(payload)!
			mut new_edits := []TextEdit{}
			mut conflicts_with_earlier := false
			for edit in range_edits {
				mut duplicate := false
				for kept in operation.edits {
					if kept.range == edit.range && kept.new_text == edit.new_text {
						duplicate = true
						break
					}
				}
				if duplicate { continue }
				for kept in operation.edits {
					if lsp_ranges_conflict(edit.range, kept.range) {
						conflicts_with_earlier = true
						break
					}
				}
				if conflicts_with_earlier { break }
				new_edits << edit.clone()
			}
			if conflicts_with_earlier {
				cx.log('Dropping range-formatting response conflicting with an earlier response')
			} else {
				mut kept_from_response := []TextEdit{}
				for edit in new_edits {
					mut overlap := false
					for kept in kept_from_response {
						if lsp_ranges_overlap(edit.range, kept.range) {
							overlap = true
							break
						}
					}
					if overlap {
						cx.log('Dropping later overlapping edit within a range-formatting response')
						continue
					}
					kept_from_response << edit.clone()
				}
				operation.edits << kept_from_response
			}
			operation.index++
			operation.request_id = 0
		}
		operation.edits = local.edits_from_lsp(operation.buffer.handle, operation.edits.clone(), operation.server_id, none, cx)!
	}
	return true
}

pub fn format_via_external_command(buffer &FormattableBuffer, command string, arguments []string, mut cx LspContext) !u64 {
	snapshot := cx.buffers[buffer.handle] or { return error('buffer no longer exists') }
	mut cwd := ''
	if file := snapshot.file_snapshot() {
		if worktree := cx.worktrees[file.worktree_id] {
			cwd = worktree.abs_path.clone()
			if !worktree.is_dir { cwd = cwd.replace('\\', '/').all_before_last('/') }
		}
	}
	path := buffer.abs_path or { 'Untitled' }
	mut args := []string{}
	for arg in arguments { args << arg.replace('{buffer_path}', path) }
	mut payload := map[string]json2.Any{}
	payload['command'] = command
	payload['arguments'] = json2.decode[json2.Any](json2.encode(args))!
	payload['environment'] = json2.decode[json2.Any](json2.encode(buffer.env or { map[string]string{} }))!
	payload['cwd'] = cwd
	payload['stdin'] = snapshot.text.clone()
	return cx.begin_request(0, 'process.format_buffer', json2.encode(payload))
}

pub fn (local &LocalLspStore) try_resolve_code_action(server_id u64, action CodeAction, can_resolve bool, mut cx LspContext) !u64 {
	if action.resolved || !can_resolve { return 0 }
	match action.lsp_action.kind {
		.action {
			if action.lsp_action.data != '' && action.lsp_action.data != 'null' && (action.lsp_action.command == none || action.lsp_action.edit == none) {
				return cx.begin_request(server_id, 'codeAction/resolve', encode_lsp_action(action.lsp_action))
			}
		}
		.code_lens {
			return cx.begin_request(server_id, 'codeLens/resolve', encode_lsp_action(action.lsp_action))
		}
		.command {}
	}
	return 0
}

pub fn (local &LocalLspStore) resume_try_resolve_code_action(request_id u64, action CodeAction, cx &LspContext) !Pending[CodeAction] {
	mut resolved := action
	if request_id != 0 {
		response := cx.request_result(request_id)!
		payload := response.value or { return Pending[CodeAction]{} }
		kind := resolved.lsp_action.kind
		resolved.lsp_action = decode_lsp_action(payload)!
		resolved.lsp_action.kind = kind
	}
	resolved.resolved = true
	return Pending[CodeAction]{ value: resolved }
}
