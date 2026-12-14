// SPDX-License-Identifier: GPL-3.0-or-later
module editsession

import json2
import sync.arc
import modules.project.lsplogstore as native

pub enum OutputKind {
	success
	error
}

pub struct SessionOutput {
pub:
	kind          OutputKind
	input_path    []string
	new_text      string
	old_text      []arc.Arc[string]
	diff          string
	error_message string
}

pub fn error_output(message string) SessionOutput {
	return SessionOutput{ kind: .error, error_message: message }
}

pub fn (output &SessionOutput) str() string {
	if output.kind == .success {
		if output.diff == '' { return 'No edits were made.' }
		assert output.input_path.len == 1
		return 'Edited ${output.input_path[0]} successfully'
	}
	if output.input_path.len > 0 && output.diff != '' {
		return '${output.error_message}\nEdited ${output.input_path[0]}:\n\n```diff\n${output.diff}\n```'
	}
	return '${output.error_message}\nNo edits were made.'
}

pub fn tool_result(output SessionOutput) string { return output.str() }

pub fn (output &SessionOutput) to_json() string {
	if output.kind == .success {
		assert output.input_path.len == 1 && output.old_text.len == 1
		return '{"input_path":' + json2.encode(output.input_path[0]) + ',"new_text":' + json2.encode(output.new_text) +
			',"old_text":' + json2.encode(*output.old_text[0].get()) + ',"diff":' + json2.encode(output.diff) + '}'
	}
	mut encoded := '{"error":' + json2.encode(output.error_message)
	if output.input_path.len > 0 {
		encoded += ',"input_path":' + json2.encode(output.input_path[0])
	}
	if output.diff != '' { encoded += ',"diff":' + json2.encode(output.diff) }
	return encoded + '}'
}

// Try the source's untagged Success branch before Error, validating only the
// fields owned by that variant. An Error does not alias `original_path`.
pub fn output_from_json(encoded &string) !SessionOutput {
	fields := json2.decode[map[string]json2.Any](*encoded, strict: true)!
	return output_from_fields(&fields)
}

fn required_json_string(fields &map[string]json2.Any, key string) !string {
	value := fields[key] or { return error('missing output field ' + key) }
	match value {
		string { return value.clone() }
		else { return error('invalid output field ' + key) }
	}
}

fn output_from_fields(fields &map[string]json2.Any) !SessionOutput {
	diff := if 'diff' in fields { required_json_string(fields, 'diff')! } else { '' }
	if success := success_from_fields(fields, &diff) { return success }
	message := required_json_string(fields, 'error') or { return error('invalid edit session output') }
	mut paths := []string{}
	if path_value := fields['input_path'] {
		if path_value !is json2.Null { paths << required_json_string(fields, 'input_path')! }
	}
	return SessionOutput{ kind: .error, input_path: paths, error_message: message, diff: diff.clone() }
}

fn success_from_fields(fields &map[string]json2.Any, diff &string) !SessionOutput {
	if 'input_path' in fields && 'original_path' in fields {
		return error('duplicate input_path field')
	}
	key := if 'input_path' in fields { 'input_path' } else { 'original_path' }
	path := required_json_string(fields, key)!
	new_text := required_json_string(fields, 'new_text')!
	old_text := required_json_string(fields, 'old_text')!
	return SessionOutput{ kind: .success, input_path: [path], new_text: new_text, old_text: [arc.new(old_text)], diff: diff.clone() }
}

pub fn (context &EditSessionContext) authorize(tool_name &string, path &string, event_stream &native.Entity, mut host Host) native.Entity {
	return host.begin(AuthorizeEditRequest{ thread_handle: context.thread_handle.clone(), event_stream: event_stream.clone(), tool_name: tool_name.clone(), path: path.clone() })
}

pub fn (context &EditSessionContext) set_agent_location(buffer native.WeakEntity, position Anchor, mut host Host) {
	if thread_handle := context.thread_handle.upgrade() {
		set_thread_location(thread_handle, buffer, position, &context.project, mut host)
	}
}

fn set_thread_location(thread_handle native.Entity, buffer native.WeakEntity, position Anchor, project &native.Entity, mut host Host) {
	if !host.thread_is_subagent(&thread_handle) {
		host.set_agent_location(project, buffer, position)
	}
}

pub fn (context &EditSessionContext) initial_title_from_path(path &string, default_title &string, mut host Host) string {
	if project_path := host.find_project_path(&context.project, path) {
		if short := host.short_full_path(&context.project, &project_path) { return short }
	}
	return if path.len == 0 { default_title.clone() } else { path.clone() }
}

// Caller-specific deserialization and path extraction are a typed adapter.
// A missing path, malformed JSON, or whitespace-only path chooses the fallback.
pub fn initial_title_from_partial_path(context &EditSessionContext, raw_json &string, extract_path fn (&string) !string, default_title &string, mut host Host) string {
	raw := extract_path(raw_json) or { return default_title.clone() }
	trimmed := rust_trim(&raw)
	if trimmed.len > 0 { return context.initial_title_from_path(&trimmed, default_title, mut host) }
	return default_title.clone()
}

pub fn (context &EditSessionContext) replay_output(output SessionOutput, event_stream native.Entity, mut host Host) ! {
	if output.kind == .success {
		if output.input_path.len != 1 || output.old_text.len != 1 {
			return error('invalid successful edit output')
		}
		host.update_finalized_diff(&event_stream, FinalizedDiff{ path: output.input_path[0].clone(), old_text: (*output.old_text[0].get()).clone(), new_text: output.new_text.clone(), language_registry: context.language_registry.clone() })
	}
}

fn rust_whitespace(value rune) bool {
	return value in [`\t`, `\n`, `\v`, `\f`, `\r`, ` `, rune(0x85), rune(0xa0), rune(0x1680),
		rune(0x2028), rune(0x2029), rune(0x202f), rune(0x205f), rune(0x3000)] || (value >= 0x2000 && value <= 0x200a)
}

fn rust_trim(value &string) string {
	characters := value.runes()
	mut first := 0
	mut last := characters.len
	for first < last && rust_whitespace(characters[first]) { first++ }
	for last > first && rust_whitespace(characters[last - 1]) { last-- }
	return characters[first..last].string()
}
