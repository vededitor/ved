module lspstore

import json2

pub struct DiffEdit implements IClone {
pub mut:
	range OffsetRange
	text  string
}

pub struct BufferDiff implements IClone {
pub mut:
	base_version u64
	edits        []DiffEdit
}

pub struct PrettierFormatRequest implements IClone {
pub mut:
	buffer_id   u64
	version     u64
	text        string
	range_utf16 ?OffsetRange
}

pub fn (mut store LspStore) apply_formatter(formatter Formatter, buffer FormattableBuffer, transaction_id u64, servers []ServerAndAdapter, settings FormattingSettings, trigger FormatTrigger, mut cx LspContext) !u64 {
	snapshot := cx.buffers[buffer.handle] or { return error('buffer no longer exists') }
	id := cx.allocate_id()
	mut operation := FormatterOperation{ id: id, formatter: formatter.clone(), buffer: buffer.clone(), transaction_id: transaction_id, settings: settings.clone(), trigger: trigger, servers: servers.clone(), snapshot: snapshot.snapshot() }
	match formatter.kind {
		.none, .auto { operation.complete = true }
		.prettier {
			mut request := PrettierFormatRequest{ buffer_id: buffer.handle, version: snapshot.version, text: snapshot.text.clone() }
			if ranges := buffer.ranges {
				if ranges.len > 0 {
					request.range_utf16 = encompassing_utf16_range(snapshot, ranges.clone())
					for range in ranges {
						operation.byte_ranges << OffsetRange{ start: snapshot.offset_for_point(range.start), end: snapshot.offset_for_point(range.end) }
					}
				}
			}
			operation.request_id = cx.begin_request(store.local.prettier_store_id, 'prettier.format', json2.encode(request))
			operation.stage = 'prettier'
		}
		.external {
			if buffer.ranges != none {
				operation.complete = true
				cx.log('External formatter does not support range formatting; skipping')
			} else {
				operation.request_id = format_via_external_command(buffer, formatter.command, formatter.arguments, mut cx)!
				operation.stage = 'external'
			}
		}
		.language_server {
			if abs_path := buffer.abs_path {
				mut chosen := ?ServerAndAdapter(none)
				if formatter.server_name != '' {
					for pair in servers {
						if pair.adapter.name == formatter.server_name {
							chosen = pair.clone()
							break
						}
					}
				} else if buffer.ranges != none {
					for pair in servers {
						if buffer_supports_lsp_range_formatting(store.local, snapshot, pair.adapter, pair.server, cx) {
							chosen = pair.clone()
							break
						}
					}
					if chosen == none && trigger == .save && settings.format_on_save == .modifications_if_available {
						for pair in servers {
							if buffer_supports_lsp_formatting(store.local, snapshot, pair.adapter, pair.server, cx) {
								chosen = pair.clone()
								break
							}
						}
					}
				} else {
					for pair in servers {
						if buffer_supports_lsp_formatting(store.local, snapshot, pair.adapter, pair.server, cx) || buffer_supports_lsp_range_formatting(store.local, snapshot, pair.adapter, pair.server, cx) {
							chosen = pair.clone()
							break
						}
					}
				}
				if pair := chosen {
					operation.server_id = pair.server.id
					operation.stage = 'lsp'
					if ranges := buffer.ranges {
						child := store.local.format_ranges_via_lsp(buffer.handle, ranges, abs_path.clone(), pair.adapter, pair.server, settings, mut cx)!
						if child.supported {
							operation.child_id = child.operation_id
						} else if trigger == .save && settings.format_on_save == .modifications_if_available {
							operation.child_id = store.local.format_via_lsp(buffer.handle, abs_path, pair.adapter, pair.server, settings, mut cx)!
						} else {
							operation.complete = true
						}
					} else {
						operation.child_id = store.local.format_via_lsp(buffer.handle, abs_path, pair.adapter, pair.server, settings, mut cx)!
					}
				} else {
					operation.complete = true
					cx.log('No language server found to format buffer ${abs_path}; skipping')
				}
			} else {
				operation.complete = true
				cx.log('Cannot format a buffer without a file using a language server')
			}
		}
		.code_action {
			if buffer.abs_path == none {
				operation.complete = true
				cx.log('Cannot format a buffer without a file using code actions')
			} else {
				operation.stage = 'collect_actions'
			}
		}
	}
	cx.formatter_operations[id] = operation
	return id
}

pub fn (mut store LspStore) resume_apply_formatter(id u64, mut cx LspContext) !Pending[bool] {
	mut operation := cx.formatter_operations[id] or { return error('unknown formatter operation') }
	if operation.complete {
		if operation.error != '' { return error(operation.error) }
		return Pending[bool]{ value: true }
	}
	finished := store.advance_formatter(mut operation, mut cx) or {
		// A failed future is terminal. Persist its last stage so polling again
		// cannot replay workspace edits or execute a formatting command twice.
		operation.error = err.msg()
		operation.complete = true
		cx.formatter_operations[id] = operation
		return err
	}
	operation.complete = finished
	cx.formatter_operations[id] = operation
	return if finished { Pending[bool]{ value: true } } else { Pending[bool]{} }
}

fn (mut store LspStore) advance_formatter(mut operation FormatterOperation, mut cx LspContext) !bool {
	match operation.stage {
		'prettier' {
			response := cx.request_result(operation.request_id)!
			payload := response.value or { return false }
			if payload != 'null' {
				diff := json2.decode[BufferDiff](payload)!
				mut edits := []TextEdit{}
				for edit in diff.edits {
					if operation.byte_ranges.len > 0 {
						mut matches := false
						for selected in operation.byte_ranges {
							if edit.range.start < selected.end && edit.range.end > selected.start {
								matches = true
								break
							}
						}
						if !matches { continue }
					}
					if edit.range.start < 0 || edit.range.end < edit.range.start || edit.range.end > operation.snapshot.text.len {
						return error('formatter returned invalid diff range')
					}
					edits << TextEdit{ range: LspRange{ start: operation.snapshot.point_for_offset(edit.range.start), end: operation.snapshot.point_for_offset(edit.range.end) }, new_text: edit.text.clone() }
				}
				if operation.byte_ranges.len > 0 && edits.len == 0 { return true }
				extend_formatting_transaction(operation.buffer, operation.transaction_id, edits, mut cx)!
			}
		}
		'external' {
			response := cx.request_result(operation.request_id)!
			payload := response.value or { return false }
			output := json2.decode[ProcessOutput](payload)!
			if !output.success {
				return error('command failed with exit code ${output.status}:\nstdout: ${output.stdout}\nstderr: ${output.stderr}')
			}
			if output.stdout == '' && operation.snapshot.text != '' {
				cx.log('External formatter produced no stdout; leaving the buffer unchanged')
			} else {
				current := cx.buffers[operation.buffer.handle] or { return error('buffer no longer exists') }
				extend_formatting_transaction(operation.buffer, operation.transaction_id, diff_as_text_edits(current.snapshot(), output.stdout), mut cx)!
			}
		}
		'lsp' {
			response := store.local.resume_lsp_format(operation.child_id, mut cx)!
			edits := response.value or { return false }
			if edits.len > 0 {
				extend_formatting_transaction(operation.buffer, operation.transaction_id, edits, mut cx)!
			}
		}
		'collect_actions', 'resolve_action', 'apply_action', 'command' {
			return store.advance_formatter_code_actions(mut operation, mut cx)
		}
		else { return error('unknown formatter continuation ${operation.stage}') }
	}
	return true
}

fn (mut store LspStore) advance_formatter_code_actions(mut operation FormatterOperation, mut cx LspContext) !bool {
	if operation.stage == 'collect_actions' {
		for operation.index < operation.servers.len {
			server := operation.servers[operation.index].server
			if operation.request_id == 0 {
				operation.request_id = store.get_server_code_actions_from_action_kinds(server.id, [operation.formatter.code_action_kind.clone()], operation.buffer.handle, mut cx) or {
					cx.log('Failed to resolve code actions: ${err.msg()}')
					operation.index++
					continue
				}
			}
			response := finish_get_server_code_actions(operation.request_id, operation.buffer.handle, server.id, cx) or {
				cx.log('Failed to resolve code actions: ${err.msg()}')
				operation.request_id = 0
				operation.index++
				continue
			}
			actions := response.value or { return false }
			for action in actions {
				operation.actions << FormatAction{ server_id: server.id, action: action.clone() }
			}
			operation.index++
			operation.request_id = 0
		}
		operation.stage = 'resolve_action'
	}
	for operation.action_index < operation.actions.len {
		mut current := operation.actions[operation.action_index].clone()
		// Rust retains each Arc<LanguageServer> across await points. Keep using
		// that server even if it is removed from the store while a request waits.
		mut retained_server := ?LanguageServer(none)
		for pair in operation.servers {
			if pair.server.id == current.server_id {
				retained_server = pair.server.clone()
				break
			}
		}
		server := retained_server or { return error('formatting action has no retained language server') }
		if operation.stage == 'resolve_action' {
			if operation.request_id == 0 {
				mut can_resolve := false
				buffer := cx.buffers[operation.buffer.handle] or { return error('buffer no longer exists') }
				if state := store.local.language_servers[current.server_id] {
					for capability in text_document_capabilities_for_buffer(store.local, 'textDocument/codeAction', buffer, state.adapter, server, cx) {
						if options := capability.server_capabilities.code_action_options {
							can_resolve = can_resolve || options.resolve_provider
						}
					}
				}
				operation.request_id = store.local.try_resolve_code_action(current.server_id, current.action.clone(), can_resolve, mut cx) or {
					cx.log(err.msg())
					operation.action_index++
					continue
				}
			}
			response := store.local.resume_try_resolve_code_action(operation.request_id, current.action.clone(), cx) or {
				cx.log(err.msg())
				operation.request_id = 0
				operation.action_index++
				continue
			}
			current.action = response.value or { return false }
			operation.actions[operation.action_index] = current.clone()
			operation.request_id = 0
			operation.stage = 'apply_action'
		}
		if operation.stage == 'apply_action' {
			if edit := current.action.lsp_action.edit {
				if edit.document_changes == none && edit.changes == none {
					operation.action_index++
					operation.stage = 'resolve_action'
					continue
				}
				mut operations := []WorkspaceDocumentChange{}
				if changes := edit.document_changes {
					operations = changes.clone()
				} else if changes := edit.changes {
					for uri, edits in changes {
						mut wrapped := []WorkspaceTextEdit{}
						for item in edits { wrapped << WorkspaceTextEdit{ edit: item.clone() } }
						operations << WorkspaceDocumentChange{ kind: .edit, uri: uri.clone(), edits: wrapped }
					}
				}
				if operations.len == 0 {
					operation.action_index++
					operation.stage = 'resolve_action'
					continue
				}
				mut edits := []TextEdit{}
				mut rejected := false
				abs_path := operation.buffer.abs_path or { return error('buffer no longer has a path') }
				for change in operations {
					if change.kind != .edit {
						cx.log('Code actions creating, deleting, or renaming files are not supported during formatting')
						rejected = true
						break
					}
					path := lsp_uri_to_path(change.uri) or {
						cx.log(err.msg())
						rejected = true
						break
					}
					if path != abs_path {
						cx.log('Code action changes a different file; skipping during formatting')
						rejected = true
						break
					}
					mut unique := []TextEdit{}
					for item in change.edits {
						if item.is_snippet {
							cx.log('Snippet edits are not supported during formatting')
							rejected = true
							break
						}
						mut plain := item.edit.clone()
						plain.annotation_id = none
						if plain !in unique { unique << plain }
					}
					if rejected { break }
					converted := store.local.edits_from_lsp(operation.buffer.handle, unique, current.server_id, change.version, cx) or {
						cx.log('Failed to resolve formatting edits: ${err.msg()}')
						rejected = true
						break
					}
					edits << converted
				}
				if rejected || edits.len == 0 {
					operation.action_index++
					operation.stage = 'resolve_action'
					continue
				}
				extend_formatting_transaction(operation.buffer, operation.transaction_id, edits, mut cx)!
			}
			operation.stage = 'command'
		}
		if operation.stage == 'command' {
			command := current.action.lsp_action.command or {
				operation.action_index++
				operation.stage = 'resolve_action'
				continue
			}
			if command.command !in server.capabilities.execute_command_provider {
				cx.log('Cannot execute a command not listed in server capabilities')
				operation.action_index++
				operation.stage = 'resolve_action'
				continue
			}
			if operation.request_id == 0 {
				extend_formatting_transaction(operation.buffer, operation.transaction_id, []TextEdit{}, mut cx)!
				store.local.last_workspace_edits_by_language_server.delete(current.server_id)
				operation.request_id = cx.begin_request(current.server_id, 'workspace/executeCommand', encode_lsp_command(command))
			}
			response := cx.request_result(operation.request_id) or {
				cx.log('Failed to execute formatting command: ${err.msg()}')
				operation.request_id = 0
				operation.action_index++
				operation.stage = 'resolve_action'
				continue
			}
			if response.value == none { return false }
			mut captured := store.local.last_workspace_edits_by_language_server[current.server_id].clone()
			store.local.last_workspace_edits_by_language_server.delete(current.server_id)
			if transaction := captured.transactions[operation.buffer.handle] {
				merge_formatting_transaction(operation.buffer.handle, transaction, operation.transaction_id, mut cx)!
				captured.transactions.delete(operation.buffer.handle)
			}
			if captured.transactions.len > 0 {
				cx.log('Formatting command unexpectedly edited other buffers: ${captured.transactions.keys()}')
			}
			operation.request_id = 0
			operation.action_index++
			operation.stage = 'resolve_action'
		}
	}
	return true
}
