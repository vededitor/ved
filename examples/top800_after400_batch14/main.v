// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.ui.buttonlike
import modules.collaboration.channelmodal
import modules.ui.contextmenupreview
import modules.settings.editorsettingscontent
import modules.editor.editorrewrap
import modules.agent.edit_prediction.editpredictionspec
import modules.gpui.gpuiactions
import modules.git.gitcommittooltip
import modules.git.gitstashpicker
import modules.language.jsonschemastore
import modules.llm.languagemodelregistry
import modules.llm.languagemodelselector
import modules.language.languageproto
import modules.agent.edit_prediction.predictionrepair
import modules.agent.edit_prediction.predictionscore
import modules.workspace.securitymodal
import modules.gpui.shadowexample
import modules.ui.tabularheader
import modules.agent.terminalthreadmetadata
import modules.ui.togglebuttongroup
import modules.application.zedactions
import modules.workspace.welcomepage

fn main() {
	check_editor_settings_and_actions() or { panic(err) }
	check_component_state() or { panic(err) }
	check_prediction_and_protocol_flow() or { panic(err) }
	check_metadata_models_and_schemas() or { panic(err) }
	check_workspace_and_git_views() or { panic(err) }
	println('All 20 after-400 batch-14 translations passed the combined example.')
}

fn check_editor_settings_and_actions() ! {
	source := '{"relative_line_numbers":"wrapped","code_lens":"menu","cursor_blink":false}'
	settings := editorsettingscontent.editor_settings_content_from_json(&source)!
	relative_lines := settings.relative_line_numbers or { return error('relative line number setting missing') }
	code_lens := settings.code_lens or { return error('code lens setting missing') }
	cursor_blink := settings.cursor_blink or { return error('cursor blink setting missing') }
	assert relative_lines.is_wrapped()
	assert code_lens.show_in_menu()
	assert !cursor_blink
	encoded := settings.to_json()
	roundtrip := editorsettingscontent.editor_settings_content_from_json(&encoded)!
	decoded_lines := roundtrip.relative_line_numbers or { return error('relative line number round trip missing') }
	assert decoded_lines == .wrapped
	mut registry := gpuiactions.default_action_registry()
	zedactions.register_actions(mut registry, zedactions.BuildOptions{})
	settings_action := 'zed::OpenSettings'
	legacy_action := 'zed_actions::OpenSettingsEditor'
	modern := registry.build_action(&settings_action, none)!
	legacy := registry.build_action(&legacy_action, none)!
	assert modern.partial_eq(&legacy)
	assert zedactions.replace().replace_enabled
}

// These callbacks implement only the example's native focus/notification
// boundary. The translated menu keeps all state changes and owner lifetimes.
fn create_preview_focus() !contextmenupreview.FocusHandle {
	return contextmenupreview.new_focus(42, release_preview_focus)
}

fn release_preview_focus(id u64) {
	assert id == 42
}

fn notify_preview(id u64) ! {
	assert id == 42
}

fn check_component_state() ! {
	host := contextmenupreview.Host{
		create_focus: create_preview_focus
		notify:       notify_preview
	}
	preview := contextmenupreview.new_preview(.persistent, &host)!
	menu := contextmenupreview.open_menu(&preview, .dense, none)
	menu.items[1].confirm(&host)!
	refreshed := menu.builder.build()
	toggle := refreshed.items[1].toggle or { return error('persistent menu toggle missing') }
	assert toggle.checked
	assert preview.values().confirmations == 1
	theme := buttonlike.Theme{}
	group := togglebuttongroup.single_row('archive', [
		togglebuttongroup.new_simple('Archived', buttonlike.no_op_callback())
			.selected(preview.values().archived).into_configuration(),
	]).render(&theme)
	toggled := group.rows[0].buttons[0].node.accessibility.toggled or { return error('archive button toggle missing') }
	assert toggled == .on
	shadow := shadowexample.Shadow{}
	tree := shadow.render()
	assert tree.children[0].children.len == 12
	mut examples := 0
	for row in &tree.children[0].children { examples += row.children.len }
	assert examples == 50
}

fn check_prediction_and_protocol_flow() ! {
	base := 'old\n'
	patch := '--- a/file.txt\n+++ b/file.txt\n@@ -1 +1 @@\n-old\n+new\n'
	mut spec := editpredictionspec.new_spec()
	spec.name = 'combined ownership example'
	spec.expected_patches = [patch.clone()]
	spec.reasoning = editorrewrap.wrap_with_prefix('> ', '> ', 'one two three', 10, 4, false)
	markdown := spec.to_markdown()
	assert markdown.contains('> one two\n> three')
	assert markdown.contains('## Expected Patch')
	expected_inputs := [predictionscore.PatchCursor{ patch: patch.clone(), cursor_offset: 3 }]
	expected := predictionscore.prepare_expected_patches(&expected_inputs, &base, none)!
	assert expected[0].text == 'new\n'
	input := predictionscore.PredictionScoringInput{
		original_text:    &base
		expected_patches: &expected
		actual_patch:     &patch
		actual_cursor:    predictionscore.ActualPredictionCursor{ editable_region_offset: 3 }
	}
	services := predictionscore.Services{}
	score := predictionscore.score_prediction(&input, &services)
	cursor_distance := score.cursor_distance or { return error('prediction cursor distance missing') }
	assert score.delta_chr_f == 100 && cursor_distance == 0
	example := predictionrepair.Example{
		spec:  spec.clone()
		score: [score.clone()]
		qa:    [predictionrepair.QaEntry{ value: predictionrepair.Qa{ confidence: 5 } }]
	}
	assert !predictionrepair.needs_repair(&example, 2)
	assert example.score[0].delta_chr_f == 100
	anchor := languageproto.Anchor{
		timestamp: languageproto.Lamport{ replica_id: 2, value: 7 }
		offset:    3
		bias:      .right
		buffer_id: 9
	}
	wire := languageproto.serialize_anchor(&anchor)
	decoded := languageproto.deserialize_anchor(wire) or { return error('anchor round trip missing') }
	assert decoded.timestamp.value == 7 && decoded.offset == 3 && decoded.bias == .right
}

fn check_metadata_models_and_schemas() ! {
	identifier := 'openai/${predictionrepair.model_for_backend(.openai)}'
	model := languagemodelregistry.selected_model_from_str(&identifier)!
	assert *model.provider_name() == 'openai'
	models := [languagemodelselector.ModelInfo{
		model: languagemodelselector.LanguageModel{
			id:            'demo'
			name:          'Demo Model'
			provider_id:   'local'
			provider_name: 'Local'
		}
	}]
	matcher := languagemodelselector.new_matcher(models)
	query := 'DEMO'
	matched := matcher.exact_search(&query)
	assert matched.len == 1 && matched[0].model.id == 'demo'
	title := '✦ ${*model.model_name()}'
	assert terminalthreadmetadata.compose_terminal_thread_title(&title, 'Reviewed') == '✦ Reviewed'
	assert *terminalthreadmetadata.terminal_title_without_prefix(&title) == *model.model_name()
	first := tabularheader.FilterEntry{ content: 'Value2', count: 3 }
	second := tabularheader.FilterEntry{ content: 'Value10', count: 1 }
	left := tabularheader.natural_content(&first) or { return error('first filter content missing') }
	right := tabularheader.natural_content(&second) or { return error('second filter content missing') }
	assert left.cmp(&right) < 0 && first.occurred_times() == 3
	action_name := zedactions.find().name()
	normalized := jsonschemastore.normalize_action_name(&action_name)
	assert jsonschemastore.denormalize_action_name(&normalized) == action_name
	assert jsonschemastore.normalized_action_file_name(&action_name).ends_with('.json')
	schema := jsonschemastore.generate_jsonc_schema()
	key := 'allowTrailingCommas'
	index := schema.key_index(&key)
	assert index >= 0 && schema.children[index].boolean
}

fn check_workspace_and_git_views() ! {
	assert channelmodal.ToggleMode{}.name() == 'channel_modal::ToggleMode'
	channel_owner := channelmodal.native_handle(7, release_channel_owner)
	consume_channel_owner(channel_owner.clone())
	assert channel_owner.strong_count() == 1
	requested := '/home/developer/projects'
	project := '/home/developer/projects/editor'
	assert securitymodal.validate_trust_scope(&requested, &project, none, .unix)! == requested
	message := 'ownership port'
	assert gitstashpicker.format_message(2, &message) == '#2: ownership port'
	tags := ['v1.0', 'v1.1']
	chips := gitcommittooltip.commit_tag_chips(&tags) or { return error('commit tag chips missing') }
	assert chips.visible == tags && chips.hidden.len == 0
	sections := welcomepage.content()
	assert sections.len == 2 && sections[0].entries.len == 4
	assert sections[1].entries[0].title == 'Open Settings'
	assert sections[1].entries[0].action.kind == .open_settings
}

fn release_channel_owner(id u64) {
	assert id == 7
}

fn consume_channel_owner(owner channelmodal.NativeHandle) {
	assert owner.id() == 7
}
