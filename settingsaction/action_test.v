module settingsaction

import json2

fn test_registered_actions_metadata_precedence_and_escaping() {
	names := ['editor::Cancel', 'old::Action', 'quote"action']
	docs := {'editor::Cancel': 'Cancel\nnow'}
	deprecations := {'old::Action': 'new::Action'}
	messages := {'old::Action': 'Do not use'}
	schema := build_action_schema(&names, &docs, &deprecations, &messages)
	parsed := json2.decode[json2.Any](schema.value) or { panic(err) }
	entries := parsed.as_map()['anyOf'] or { panic('missing anyOf') }
	items := entries.as_array()
	assert items.len == 3
	assert items[0].as_map()['description']!.str() == 'Cancel\nnow'
	assert items[1].as_map()['deprecationMessage']!.str() == 'Do not use'
	assert items[2].as_map()['const']!.str() == 'quote"action'
}

fn test_alias_fallback_and_placeholder_names() {
	names := ['workspace::Close']
	empty := map[string]string{}
	schema := build_alias_schema(&names, &empty, &empty, &empty)
	assert schema.value.contains('"not":{"anyOf":[{"const":"workspace::Close"},{"pattern":"::"}]}')
	assert action_name_json_schema().value == 'true'
	assert alias_target_json_schema().value == 'true'
	assert action_arguments_json_schema().value == 'true'
	assert action_name_schema_name() == 'ActionName'
	assert alias_target_schema_name() == 'CommandAliasTarget'
	assert action_arguments_schema_name() == 'ActionWithArguments'
	name := new_action_name('editor::Cancel'.to_owned())
	assert *name.as_ref() == 'editor::Cancel'
	assert name.str() == 'editor::Cancel'
	alias := new_command_alias_target('wq'.to_owned())
	assert *alias.as_ref() == 'wq'
}

fn test_transparent_json_derived_values_and_merge() {
	text := '"editor::Cancel"'
	mut name := action_name_from_json(&text) or { panic(err) }
	assert name.to_json() == text
	name.merge_from(new_action_name('workspace::Close'.to_owned()))
	assert name.str() == 'workspace::Close'
	mut alias := alias_target_from_json(&text) or { panic(err) }
	alias.merge_from(new_command_alias_target('wq'.to_owned()))
	assert alias.to_json() == '"wq"'
	for invalid in ['12', 'true', 'null', '{}', '[]'] {
		if _ := action_name_from_json(&invalid) { assert false }
		if _ := alias_target_from_json(&invalid) { assert false }
	}
	arguments := '["pane::ActivateItem",{"index":0}]'
	decoded := action_arguments_from_json(&arguments) or { panic(err) }
	assert decoded.to_json() == arguments
	assert ActionName{}.str() == ''
	assert CommandAliasTarget{}.str() == ''
	assert ActionWithArguments{}.to_json() == 'null'
}
