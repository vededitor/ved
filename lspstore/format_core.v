module lspstore

import math

pub fn (mut local LocalLspStore) format_locally(buffer_ids []u64, ranges map[u64][]LspRange, trigger FormatTrigger, push_to_history bool, mut cx LspContext) !u64 {
	mut buffers := []FormattableBuffer{}
	mut seen := map[u64]bool{}
	for buffer_id in buffer_ids {
		if buffer_id in local.buffers_being_formatted || buffer_id in seen { continue }
		buffer := cx.buffers[buffer_id] or { return error('buffer ${buffer_id} not found') }
		mut formattable := FormattableBuffer{ handle: buffer_id, ranges_version: buffer.version }
		if file := buffer.file_snapshot() { formattable.abs_path = file.abs_path.clone() }
		if environment := cx.buffer_environments[buffer_id] {
			formattable.env = environment.clone()
		}
		if selected := ranges[buffer_id] { formattable.ranges = selected.clone() }
		buffers << formattable
		seen[buffer_id] = true
	}
	for buffer in buffers { local.buffers_being_formatted[buffer.handle] = true }
	id := cx.allocate_id()
	cx.format_operations[id] = FormatOperation{ id: id, buffers: buffers, trigger: trigger, push_to_history: push_to_history }
	return id
}

fn resolve_formattable_buffer(buffer &FormattableBuffer, cx &LspContext) !FormattableBuffer {
	current := cx.buffers[buffer.handle] or { return error('buffer no longer exists') }
	mut resolved := buffer.clone()
	if ranges := buffer.ranges {
		mut updated := []LspRange{}
		for range in ranges {
			updated << LspRange{
				start: map_snapshot_anchor(range.start, true, current.edits.clone(), buffer.ranges_version, current.version)
				end:   map_snapshot_anchor(range.end, false, current.edits.clone(), buffer.ranges_version, current.version)
			}
		}
		resolved.ranges = updated
		resolved.ranges_version = current.version
	}
	return resolved
}

fn start_formatting_transaction(buffer_id u64, mut cx LspContext) !u64 {
	mut buffer := cx.buffers[buffer_id] or { return error('buffer no longer exists') }
	if buffer.open_transaction { return error('transaction already open') }
	id := cx.allocate_id()
	buffer.undo_transactions << Transaction{ id: id, buffer_id: buffer_id, version_before: buffer.version, version_after: buffer.version, text_before: buffer.text.clone(), text_after: buffer.text.clone() }
	buffer.transaction_id = id
	cx.buffers[buffer_id] = buffer
	cx.emit('buffer.finalize_transaction_group', buffer_id, {
		'transaction': id.str()
	})
	return id
}

pub fn extend_formatting_transaction(buffer &FormattableBuffer, formatting_transaction_id u64, edits []TextEdit, mut cx LspContext) ! {
	current := cx.buffers[buffer.handle] or { return error('buffer no longer exists') }
	if current.undo_transactions.len == 0 || current.undo_transactions.last().id != formatting_transaction_id {
		return error('Buffer edited while formatting. Aborting')
	}
	if edits.len == 0 { return }
	transaction := apply_text_edits(buffer.handle, edits, mut cx)!
	merge_formatting_transaction(buffer.handle, transaction, formatting_transaction_id, mut cx)!
}

fn merge_formatting_transaction(buffer_id u64, transaction Transaction, target_id u64, mut cx LspContext) ! {
	mut buffer := cx.buffers[buffer_id] or { return error('buffer no longer exists') }
	mut index := -1
	for i, item in buffer.undo_transactions {
		if item.id == target_id {
			index = i
			break
		}
	}
	if index < 0 { return error('formatting transaction no longer exists') }
	mut combined := buffer.undo_transactions[index].clone()
	combined.edits << transaction.edits.clone()
	combined.version_after = transaction.version_after
	combined.text_after = transaction.text_after.clone()
	buffer.undo_transactions = buffer.undo_transactions.filter(it.id != transaction.id || it.id == target_id)
	for i, item in buffer.undo_transactions {
		if item.id == target_id {
			buffer.undo_transactions[i] = combined.clone()
			break
		}
	}
	buffer.transaction_id = target_id
	cx.buffers[buffer_id] = buffer
}

fn finish_formatting_transaction(buffer_id u64, transaction_id u64, push_to_history bool, mut cx LspContext) ?Transaction {
	mut buffer := cx.buffers[buffer_id] or { return none }
	mut result := ?Transaction(none)
	for transaction in buffer.undo_transactions {
		if transaction.id == transaction_id {
			result = transaction.clone()
			break
		}
	}
	transaction := result or {
		cx.log('no formatting transaction')
		return none
	}
	if transaction.edits.len == 0 || !push_to_history {
		buffer.undo_transactions = buffer.undo_transactions.filter(it.id != transaction_id)
		cx.buffers[buffer_id] = buffer
	}
	if transaction.edits.len == 0 { return none }
	return transaction
}

pub fn (mut store LspStore) resume_format_locally(id u64, mut cx LspContext) !Pending[ProjectTransaction] {
	mut operation := cx.format_operations[id] or { return error('unknown formatting operation') }
	if operation.complete {
		if operation.error != '' { return error(operation.error) }
		return Pending[ProjectTransaction]{ value: operation.transaction.clone() }
	}
	for operation.index < operation.buffers.len {
		buffer := operation.buffers[operation.index]
		if operation.child_id == 0 {
			transaction_id := start_formatting_transaction(buffer.handle, mut cx) or {
				// Opening the history transaction is outside the per-buffer formatter
				// error handler in Rust. Abort here and run the deferred guard cleanup.
				failure := err.msg()
				for guarded in operation.buffers {
					store.local.buffers_being_formatted.delete(guarded.handle)
				}
				operation.error = failure.clone()
				operation.complete = true
				cx.format_operations[id] = operation
				return error(failure)
			}
			operation.transaction_id = transaction_id
			child := store.format_buffer_locally(buffer.clone(), transaction_id, operation.trigger, mut cx) or {
				if operation.error == '' { operation.error = err.msg() }
				if transaction := finish_formatting_transaction(buffer.handle, transaction_id, operation.push_to_history, mut cx) {
					operation.transaction.transactions[buffer.handle] = transaction
				}
				operation.index++
				continue
			}
			operation.child_id = child
		}
		mut finished := true
		response := store.resume_format_buffer_locally(operation.child_id, mut cx) or {
			if operation.error == '' { operation.error = err.msg() }
			Pending[bool]{ value: true }
		}
		if response.value == none { finished = false }
		if !finished {
			cx.format_operations[id] = operation
			return Pending[ProjectTransaction]{}
		}
		if transaction := finish_formatting_transaction(buffer.handle, operation.transaction_id, operation.push_to_history, mut cx) {
			operation.transaction.transactions[buffer.handle] = transaction
		}
		operation.index++
		operation.child_id = 0
	}
	for buffer in operation.buffers { store.local.buffers_being_formatted.delete(buffer.handle) }
	operation.complete = true
	result := operation.transaction.clone()
	failure := operation.error.clone()
	cx.format_operations[id] = operation
	if failure != '' { return error(failure) }
	return Pending[ProjectTransaction]{ value: result }
}

fn selection_rows(ranges ?[]LspRange) ?[]OffsetRange {
	selections := ranges or { return none }
	mut rows := []OffsetRange{}
	for range in selections {
		rows << OffsetRange{
			start: range.start.row
			end:   if range.end.column == 0 && range.end.row > range.start.row {
				range.end.row
			} else {
				range.end.row + 1
			}
		}
	}
	return rows
}

struct SelectedRows {
	ranges ?[]OffsetRange
}

fn row_is_selected(row int, rows &SelectedRows) bool {
	selected := rows.ranges or { return true }
	for range in selected { if row >= range.start && row < range.end { return true } }
	return false
}

fn trim_whitespace_edits(buffer &Buffer, rows &SelectedRows) []TextEdit {
	mut result := []TextEdit{}
	mut offset := 0
	for row, line in buffer.text.split('\n') {
		if row_is_selected(row, rows) {
			trimmed := line.trim_right(' \t\r')
			if trimmed.len < line.len {
				result << TextEdit{ range: LspRange{ start: buffer.point_for_offset(offset + trimmed.len), end: buffer.point_for_offset(offset + line.len) } }
			}
		}
		offset += line.len + 1
	}
	return result
}

fn final_newline_edits(buffer &Buffer, rows &SelectedRows) []TextEdit {
	if buffer.text == '' { return []TextEdit{} }
	end := buffer.point_for_offset(buffer.text.len)
	if rows.ranges != none {
		if end.column == 0 || !row_is_selected(end.row, rows) { return []TextEdit{} }
		return [TextEdit{ range: LspRange{ start: end, end: end }, new_text: '\n' }]
	}
	trimmed := buffer.text.trim_right(' \t\r\n\v\f')
	if buffer.text == trimmed + '\n' { return []TextEdit{} }
	return [TextEdit{ range: LspRange{ start: buffer.point_for_offset(trimmed.len), end: end }, new_text: '\n' }]
}

pub fn (mut store LspStore) format_buffer_locally(buffer FormattableBuffer, transaction_id u64, trigger FormatTrigger, mut cx LspContext) !u64 {
	// Earlier buffers can await formatters before this one begins. Resolve the
	// retained selection anchors before deciding which rows whitespace may touch.
	resolved_buffer := resolve_formattable_buffer(buffer, cx)!
	initial := cx.buffers[resolved_buffer.handle] or { return error('buffer no longer exists') }
	settings := initial.formatting_settings.clone()
	mut servers := store.local.language_servers_for_buffer(resolved_buffer.handle, cx)
	for line in initial.text.split('\n') {
		if line.len > store.local.max_buffer_line_length {
			servers.clear()
			break
		}
	}
	rows := SelectedRows{ ranges: selection_rows(resolved_buffer.ranges) }
	if settings.remove_trailing_whitespace_on_save {
		extend_formatting_transaction(resolved_buffer, transaction_id, trim_whitespace_edits(initial, rows), mut cx)!
	}
	if settings.ensure_final_newline_on_save {
		current := cx.buffers[resolved_buffer.handle] or { return error('buffer no longer exists') }
		extend_formatting_transaction(resolved_buffer, transaction_id, final_newline_edits(current, rows), mut cx)!
	}
	if settings.line_ending != .detect {
		mut current := cx.buffers[resolved_buffer.handle] or { return error('buffer no longer exists') }
		desired := if settings.line_ending in [.prefer_lf, .enforce_lf] { '\n' } else { '\r\n' }
		preserve := settings.line_ending in [.prefer_lf, .prefer_crlf]
		if current.line_ending != desired && !(preserve && initial.text.contains('\n')) {
			current.line_ending = desired
			cx.buffers[resolved_buffer.handle] = current
			cx.emit('buffer.line_ending_changed', resolved_buffer.handle, {
				'line_ending': desired
			})
		}
	}
	mut formatters := []Formatter{}
	if !(trigger == .save && settings.format_on_save == .off) {
		mut kinds := settings.code_actions_on_format.keys()
		kinds.sort()
		for kind in kinds {
			if settings.code_actions_on_format[kind] {
				formatters << Formatter{ kind: .code_action, code_action_kind: kind.clone() }
			}
		}
		formatters << settings.formatter.clone()
	}
	id := cx.allocate_id()
	cx.format_buffer_operations[id] = FormatBufferOperation{ id: id, buffer: resolved_buffer, transaction_id: transaction_id, trigger: trigger, settings: settings, servers: servers, formatters: formatters }
	return id
}

pub fn (mut store LspStore) resume_format_buffer_locally(id u64, mut cx LspContext) !Pending[bool] {
	mut operation := cx.format_buffer_operations[id] or { return error('unknown buffer formatting operation') }
	if operation.complete {
		if operation.error != '' { return error(operation.error) }
		return Pending[bool]{ value: true }
	}
	for operation.index < operation.formatters.len {
		configured := operation.formatters[operation.index]
		automatic := configured.kind == .auto
		mut formatter := configured.clone()
		if automatic {
			formatter = Formatter{
				kind: if operation.settings.prettier_allowed {
					.prettier
				} else {
					.language_server
				}
			}
		}
		if operation.child_id == 0 {
			resolved_buffer := resolve_formattable_buffer(operation.buffer, cx)!
			child := store.apply_formatter(formatter, resolved_buffer, operation.transaction_id, operation.servers.clone(), operation.settings.clone(), operation.trigger, mut cx) or {
				cx.log('Formatter failed, skipping: ${err.msg()}')
				if !automatic && operation.error == '' { operation.error = err.msg() }
				operation.index++
				continue
			}
			operation.child_id = child
		}
		result := store.resume_apply_formatter(operation.child_id, mut cx) or {
			cx.log('Formatter failed, skipping: ${err.msg()}')
			if !automatic && operation.error == '' { operation.error = err.msg() }
			Pending[bool]{ value: true }
		}
		if result.value == none {
			cx.format_buffer_operations[id] = operation
			return Pending[bool]{}
		}
		operation.index++
		operation.child_id = 0
	}
	operation.complete = true
	failure := operation.error.clone()
	cx.format_buffer_operations[id] = operation
	if failure != '' { return error(failure) }
	return Pending[bool]{ value: true }
}

pub fn (mut local LocalLspStore) execute_code_action_kind_locally(buffer_ids []u64, kind string, push_to_history bool, mut cx LspContext) !u64 {
	mut buffers := []u64{}
	mut seen := map[u64]bool{}
	for id in buffer_ids {
		if id !in local.buffers_being_formatted && id !in seen {
			if id !in cx.buffers { return error('buffer ${id} not found') }
			buffers << id
			seen[id] = true
		}
	}
	for id in buffers { local.buffers_being_formatted[id] = true }
	id := cx.allocate_id()
	cx.code_action_kind_operations[id] = CodeActionKindOperation{ id: id, buffers: buffers, kind: kind, push_to_history: push_to_history }
	return id
}

pub fn (mut store LspStore) resume_execute_code_action_kind_locally(id u64, mut cx LspContext) !Pending[ProjectTransaction] {
	mut operation := cx.code_action_kind_operations[id] or { return error('unknown code action operation') }
	if operation.complete {
		if operation.error != '' { return error(operation.error) }
		return Pending[ProjectTransaction]{ value: operation.transaction.clone() }
	}
	result := store.advance_code_action_kind(mut operation, mut cx) or {
		for buffer_id in operation.buffers { store.local.buffers_being_formatted.delete(buffer_id) }
		operation.error = err.msg()
		operation.complete = true
		cx.code_action_kind_operations[id] = operation
		return err
	}
	if result {
		for buffer_id in operation.buffers { store.local.buffers_being_formatted.delete(buffer_id) }
		operation.complete = true
	}
	transaction := operation.transaction.clone()
	cx.code_action_kind_operations[id] = operation
	return if result {
		Pending[ProjectTransaction]{ value: transaction }
	} else {
		Pending[ProjectTransaction]{}
	}
}

fn (mut store LspStore) advance_code_action_kind(mut operation CodeActionKindOperation, mut cx LspContext) !bool {
	for operation.buffer_index < operation.buffers.len {
		buffer_id := operation.buffers[operation.buffer_index]
		if operation.servers.len == 0 {
			operation.servers = store.local.language_servers_for_buffer(buffer_id, cx)
		}
		for operation.server_index < operation.servers.len {
			server := operation.servers[operation.server_index].server
			if operation.child_id == 0 {
				if operation.request_id == 0 {
					operation.request_id = store.get_server_code_actions_from_action_kinds(server.id, [operation.kind.clone()], buffer_id, mut cx)!
				}
				response := finish_get_server_code_actions(operation.request_id, buffer_id, server.id, cx)!
				actions := response.value or { return false }
				operation.child_id = store.local.execute_code_actions_on_server(server.id, buffer_id, actions, operation.push_to_history, operation.transaction.clone(), mut cx)!
			}
			response := store.resume_execute_code_actions_on_server(operation.child_id, mut cx)!
			operation.transaction = response.value or { return false }
			operation.request_id = 0
			operation.child_id = 0
			operation.server_index++
		}
		operation.buffer_index++
		operation.server_index = 0
		operation.servers.clear()
	}
	return true
}

pub fn (mut store LspStore) cancel_format_locally(id u64, mut cx LspContext) {
	mut operation := cx.format_operations[id] or { return }
	for buffer in operation.buffers { store.local.buffers_being_formatted.delete(buffer.handle) }
	if child := cx.format_buffer_operations[operation.child_id] {
		if formatter := cx.formatter_operations[child.child_id] {
			if formatter.request_id != 0 { cx.cancel_request(formatter.request_id) }
			if nested := cx.formatter_operations[formatter.child_id] {
				if nested.request_id != 0 { cx.cancel_request(nested.request_id) }
			}
		}
	}
	operation.error = 'formatting cancelled'
	operation.complete = true
	cx.format_operations[id] = operation
}

fn utf16_offset(text string, byte_offset int) int {
	mut bytes := 0
	mut units := 0
	for ch in text.runes() {
		if bytes >= byte_offset { break }
		bytes += ch.str().len
		units += if u32(ch) > 0xffff { 2 } else { 1 }
	}
	return units
}

fn encompassing_utf16_range(buffer &Buffer, ranges []LspRange) OffsetRange {
	mut result := OffsetRange{ start: 2147483647 }
	for range in ranges {
		result.start = math.min(result.start, utf16_offset(buffer.text, buffer.offset_for_point(range.start)))
		result.end = math.max(result.end, utf16_offset(buffer.text, buffer.offset_for_point(range.end)))
	}
	return result
}
