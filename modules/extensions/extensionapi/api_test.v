// vtest vflags: -ownership
module extensionapi

import json2

struct TestExtension { DefaultExtension }
fn (extension &TestExtension) label_for_completion(id &LanguageServerId, completion Completion) ?CodeLabel {
	if !completion.label.starts_with('keep') { return none }
	return CodeLabel{code: completion.label}
}
fn (extension &TestExtension) label_for_symbol(id &LanguageServerId, symbol Symbol) ?CodeLabel {
	if symbol.kind != 1 { return none }
	return CodeLabel{code: symbol.name}
}
fn (mut extension TestExtension) language_server_initialization_options(id &LanguageServerId, worktree &Worktree) !OptionalJson {
	return OptionalJson{value: json2.Any({'name': json2.Any(id.value.clone()), 'tree': json2.Any(worktree.id)})}
}
fn (mut extension TestExtension) dap_request_kind(adapter string, config json2.Any) !RequestKind {
	if config is map[string]json2.Any {
		if request := config['request'] {
			if request is string {
				if request == 'launch' { return .launch }
				if request == 'attach' { return .attach }
			}
		}
	}
	return error('missing request')
}
fn make_extension() Extension { return TestExtension{} }

fn test_default_hooks_preserve_errors_and_absence() {
	mut extension := new_default_extension()
	id := new_language_server_id('server'.to_owned())
	worktree := Worktree{id: 1}
	if _ := extension.language_server_command(&id, &worktree) { assert false } else { assert err.msg() == '`language_server_command` not implemented' }
	value := extension.language_server_initialization_options(&id, &worktree) or { panic(err) }
	assert value.value == none
	assert extension.language_server_workspace_configuration_schema(&id, &worktree) == none
	assert (extension.suggest_docs_packages('docs'.to_owned()) or { panic(err) }).len == 0
}

fn test_component_serialization_and_json_errors() {
	mut component := register_extension(make_extension)
	worktree := Worktree{id: 42}
	result := component.language_server_initialization_options('rust'.to_owned(), &worktree) or { panic(err) }
	encoded := result.value or { panic('missing value') }
	assert encoded.contains('rust') && encoded.contains('42')
	assert component.dap_request_kind('go'.to_owned(), '{"request":"attach"}'.to_owned()) or { panic(err) } == .attach
	if _ := component.dap_request_kind('go'.to_owned(), '{'.to_owned()) { assert false } else { assert err.msg().starts_with('Failed to parse config:') }
}

fn test_sparse_labels_drop_trailing_absence() {
	mut component := register_extension(make_extension)
	labels := component.labels_for_completions('server'.to_owned(), [Completion{label: 'skip'}, Completion{label: 'keep value'}, Completion{label: 'skip trailing'}]) or { panic(err) }
	assert labels.len == 2
	assert labels[0].value == none
	label := labels[1].value or { panic('missing selected label') }
	assert label.code == 'keep value'
	symbols := component.labels_for_symbols('server'.to_owned(), [Symbol{name: 'skip'}, Symbol{name: 'selected', kind: 1}, Symbol{name: 'skip'}]) or { panic(err) }
	assert symbols.len == 2
	assert (symbols[1].value or { panic('missing symbol') }).code == 'selected'
}

fn test_identifiers_ranges_and_chdir_rejection() {
	id := new_context_server_id('context'.to_owned())
	assert *id.as_ref() == 'context'
	copy := id.clone()
	assert copy.value == id.value
	range := range_from_usize(u64(4294967297), u64(4294967301))
	assert range.start == 1 && range.end == 5
	span := literal('text'.to_owned(), 'highlight'.to_owned())
	match span { CodeLabelSpanLiteral { assert span.text == 'text' } else { assert false } }
	mut errno := Errno{}
	assert chdir(mut errno) == -1 && errno.value == 58
}
