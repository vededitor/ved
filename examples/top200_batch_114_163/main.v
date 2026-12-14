// SPDX-License-Identifier: GPL-3.0-or-later
// Link all ten selected ports and exercise their actual owning APIs together.
module main

import modules.agent.agentsettings
import modules.agent.agentskills
import modules.llm.providers.anthropiccompletion
import modules.project.devcontainerjson
import modules.gpui.keydispatch
import modules.language.languagesettings
import modules.agent.readfiletool
import modules.settings.settingsjson
import sync.arc
import modules.editor.tabmap
import modules.agent.toolpermissions

fn retained_tab_chunks() tabmap.TabChunks {
	snapshot := tabmap.TabSnapshot{
		fold_snapshot: tabmap.plain_text_snapshot('a\tb'.to_owned(), 1)
		tab_size: 4
	}
	return snapshot.chunks(tabmap.TabRange{start: tabmap.TabPoint.zero(), end: snapshot.max_point()})
}

fn retained_language_settings() arc.Arc[languagesettings.LanguageSettings] {
	content := languagesettings.SettingsContent{defaults: languagesettings.LanguageSettings{tab_size: 4}}
	context := languagesettings.SettingsContext{global: languagesettings.from_settings(&content)}
	return languagesettings.resolve(none, none, &context)
}

fn dispatch_scope(services keydispatch.Services) {
	mut tree := keydispatch.new_tree(services)
	id := tree.push_node()
	node := tree.node(id)
	assert node.key_listeners.len == 0
}

fn main() {
	mapper := anthropiccompletion.new('Anthropic', 'anthropic', anthropiccompletion.Host{})
	mut stream := mapper.map_stream(anthropiccompletion.event_stream([
		anthropiccompletion.WireEvent{kind: .message_stop},
	]))
	event := stream.next() or { panic('missing stop event') }
	assert event.kind == .stop

	proto := agentskills.ProtoSkill{name: 'sample'.to_owned(), description: 'example'}
	skill := agentskills.skill_from_proto(proto.clone())
	assert skill.name == proto.name
	source := agentskills.project_source(agentskills.SkillScopeId{value: 1}, 'project'.to_owned())
	assert *source.scope_prefix() == 'project'

	mut chunks := retained_tab_chunks()
	chunk := chunks.next() or { panic('missing retained chunk') }
	assert chunk.text_view().len > 0

	profile := agentsettings.profile_id('owned'.to_owned())
	retained_profile := profile.clone()
	assert *profile.as_str() == *retained_profile.as_str()
	pattern := '^hello$'
	matcher := agentsettings.compiled_regex(&pattern, false) or { panic(err) }
	retained_matcher := matcher.clone()
	input := 'HELLO'
	assert retained_matcher.is_match(&input)

	decision := toolpermissions.ToolPermissionDecision{kind: .deny, message: 'denied'.to_owned()}
	result := toolpermissions.most_restrictive(decision.clone(), toolpermissions.ToolPermissionDecision{kind: .allow})
	assert result.message == decision.message

	tool := arc.new(readfiletool.new(readfiletool.placeholder_host(), readfiletool.placeholder_host(), false))
	task := readfiletool.run(tool, readfiletool.InputPayload{input: readfiletool.ReadFileToolInput{path: 'missing-adapter'}}, readfiletool.placeholder_host())
	if _ := task.complete() {
		panic('an absent filesystem adapter must return an error')
	} else {
		assert err.msg().len > 0
	}

	services := keydispatch.placeholder_services()
	initial_count := services.native.strong_count()
	dispatch_scope(services.clone())
	assert services.native.strong_count() == initial_count

	language_owner := retained_language_settings()
	assert language_owner.get().tab_size == 4

	value := settingsjson.json_string('owned'.to_owned())
	mut object := settingsjson.json_object()
	object.put('first', value.clone())
	object.put('second', value)
	mut text := settingsjson.Text{value: '{}'.to_owned()}
	path := ['key']
	edit := settingsjson.replace_value_in_json_text(text.as_str(), &path, 2, &object, none)
	edit.apply(mut text)
	parsed := settingsjson.parse_json_with_comments(text.as_str()) or { panic(err) }
	assert parsed.keys == ['key']

	config_text := '{"image":"base"}'.to_owned()
	config_value := devcontainerjson.deserialize_devcontainer_json_to_value(&config_text) or { panic(err) }
	config := devcontainerjson.deserialize_devcontainer_json_from_value(devcontainerjson.clone_json(&config_value)) or { panic(err) }
	println(config.build_type().kind)
	println('All ten selected modules linked; owned values and retained views passed.')
}
