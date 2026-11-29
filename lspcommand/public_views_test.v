// SPDX-License-Identifier: GPL-3.0-or-later
module lspcommand

fn test_capability_view_distinguishes_absence_from_an_empty_static_list() {
	requested := 'refactor'
	absent := Capabilities{}
	missing := supported_code_action_kinds(&absent)
	assert !missing.is_some()
	assert missing.len() == 0
	assert !missing.matches(&requested)
	static_empty := Capabilities{
		providers: {CommandKind.code_actions: Provider{kind: .options, action_kinds: []string{}}}
		dynamic_code_action_kinds: ['refactor.extract']
	}
	empty := supported_code_action_kinds(&static_empty)
	assert empty.is_some()
	assert empty.len() == 0
	assert !empty.matches(&requested)
	assert !Command{kind: .code_actions, kinds: ['refactor']}.check_capabilities(&static_empty)
}

fn copied_completion_defaults_from_scoped_view() CompletionDefaults {
	defaults := shared_completion_defaults(CompletionDefaults{
		edit_range: CompletionTextEdit{new_text: 'retained'.to_owned()}
		other_fields: JsonData{encoded: '{"kept":true}'.to_owned()}
	})
	view := defaults.view()
	return view.to_owned()
}

fn test_completion_defaults_view_explicit_copy_survives_original_owner() {
	copy := copied_completion_defaults_from_scoped_view()
	assert copy.other_fields.encoded == '{"kept":true}'
	edit := copy.edit_range or { panic('missing copied edit') }
	assert edit.new_text == 'retained'
}

fn copied_server_metadata() (Capabilities, string) {
	server := new_server(ServerData{
		id: 44
		adapter_name: 'retained adapter'.to_owned()
		capabilities: Capabilities{execute_commands: ['retained command']}
	}) or { panic(err) }
	return server.capabilities_owned(), server.adapter_name_owned()
}

fn copied_language_metadata() string {
	language := new_language(LanguageResource{name: 'retained language'.to_owned()})
	return language.name()
}

fn test_public_metadata_copies_survive_native_owner_scope() {
	capabilities, adapter := copied_server_metadata()
	assert capabilities.execute_commands == ['retained command']
	assert adapter == 'retained adapter'
	assert copied_language_metadata() == 'retained language'
}
