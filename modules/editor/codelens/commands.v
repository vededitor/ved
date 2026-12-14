// SPDX-License-Identifier: GPL-3.0-or-later
module codelens

import json2
import sync.arc

pub fn try_handle_client_command(action &CodeAction, mut editor Editor, workspace &arc.Arc[NativeResource], host &Host) bool {
	command := action.command or { return false }
	project := host.workspace_project(workspace.get())
	path_style := host.path_style(workspace.get())
	mut client := host.client_command(project.get(), action.server_id, &command.command, &command.arguments, path_style)
	if client == none {
		if command.command in ['editor.action.showReferences', 'editor.action.goToLocations', 'editor.action.peekLocations'] {
			client = ClientCommand{kind: .show_locations}
		}
	}
	if value := client {
		match value.kind {
			.schedule_task { return schedule_task(&value.task_template, action, mut editor, workspace, host) }
			.show_locations { return try_show_references(&command.arguments, action, mut editor, host) }
		}
	}
	return false
}

pub fn schedule_task(template &TaskTemplate, action &CodeAction, mut editor Editor, workspace &arc.Arc[NativeResource], host &Host) bool {
	mut context := TaskContext{}
	if cwd := template.cwd { context = TaskContext{cwd: cwd.clone()} }
	mut source := TaskSource{}
	if name := host.language_name(&editor, action.range.start.buffer_id) {
		source = TaskSource{kind: .lsp, server_id: action.server_id, language_name: name}
	} else {
		path := template.cwd or { '' }
		source = TaskSource{kind: .abs_path, id_base: 'code-lens', abs_path: path.clone()}
	}
	id_base := host.task_id_base(&source)
	task := host.resolve_task(template, &id_base, &context) or { return true }
	mut key := ?RunnableKey(none)
	if buffer := host.buffer(&editor, action.range.start.buffer_id) {
		snapshot := host.snapshot(&editor)
		offset := host.buffer_offset(&snapshot, action.range.start)
		key = host.runnable_key(&editor, buffer.get().id, offset)
	}
	mut completion := ?TaskCompletion(none)
	if runnable := key {
		host.runnable_status(mut editor, runnable, .running)
		completion = TaskCompletion{editor: editor.identity.downgrade(), key: runnable}
	}
	host.schedule_task(workspace.get(), source, task, completion, false)
	return true
}

pub fn complete_scheduled_task(completion TaskCompletion, status RunnableTaskStatus, mut editor Editor, host &Host) {
	if target := completion.editor.upgrade() {
		if arc.ptr_eq(&target, &editor.identity) {
			host.runnable_status(mut editor, completion.key, status)
		}
	}
}

pub fn try_show_references(arguments &[]string, action &CodeAction, mut editor Editor, host &Host) bool {
	if arguments.len < 3 { return false }
	encoded_locations := arguments[2].clone()
	locations := decode_locations(&encoded_locations, host) or { return false }
	if locations.len == 0 { return false }
	entry := host.navigation_entry(&editor, host.newest_selection_head(&editor))
	mut links := []HoverLink{cap: locations.len}
	for i in 0 .. locations.len {
		links << HoverLink{location: locations[i].clone(), server_id: action.server_id}
	}
	host.navigate(mut editor, links, entry, false)
	return true
}

struct WirePosition {
	line string @[raw]
	character string @[raw]
}
struct WireRange {
	start ?WirePosition
	end ?WirePosition
}
struct WireLocation {
	uri ?string
	range ?WireRange
}

// serde_json requires every Location/Range/Position field. Optional wire fields
// distinguish omissions from valid zero coordinates. Raw number tokens retain
// their JSON kind, so fractional/exponent values cannot be coerced into u32.
fn decode_locations(encoded &string, host &Host) ![]Location {
	wire := json2.decode[[]WireLocation](*encoded, strict: true)!
	mut locations := []Location{cap: wire.len}
	for i in 0 .. wire.len {
		location := &wire[i]
		uri := location.uri or { return error('missing location uri') }
		range := location.range or { return error('missing location range') }
		start := range.start or { return error('missing range start') }
		end := range.end or { return error('missing range end') }
		start_line := decode_lsp_u32(&start.line)!
		start_character := decode_lsp_u32(&start.character)!
		end_line := decode_lsp_u32(&end.line)!
		end_character := decode_lsp_u32(&end.character)!
		locations << Location{
			uri: host.parse_lsp_uri(&uri)!
			range: LocationRange{
				start: LspPosition{line: start_line, character: start_character}
				end: LspPosition{line: end_line, character: end_character}
			}
		}
	}
	return locations
}

fn decode_lsp_u32(raw &string) !u32 {
	token := raw.trim_space()
	if token.len == 0 { return error('missing LSP position integer') }
	mut value := u64(0)
	for byte in token.bytes() {
		if byte < 48 || byte > 57 { return error('LSP position requires a JSON unsigned integer') }
		value = value * 10 + u64(byte - 48)
		if value > u64(4294967295) { return error('LSP position overflows u32') }
	}
	return u32(value)
}
