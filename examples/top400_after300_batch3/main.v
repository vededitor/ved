// SPDX-License-Identifier: GPL-3.0-or-later
// Combined ownership smoke for the ten third-batch ports after rank 300.
module main

import modules.settings.projectcontent
import modules.agent.edit_prediction.copilotpredictiondelegate
import modules.llm.providers.googlecompletion
import tooling.compliancechecks
import modules.llm.providers.mistralprovider
import modules.telemetry.bufferdiagnostics
import modules.collaboration.clienttelemetry
import modules.agent.modelselector
import modules.gpui.uniformlist
import modules.application.watcherdebug

fn main() {
	// Project settings preserve their wire spelling in both directions.
	symlink_json := '"expanded"'
	symlinks := projectcontent.scan_symlinks_setting_from_json(&symlink_json) or {
		panic(err)
	}
	assert symlinks == .expanded
	assert symlinks.to_json() == symlink_json

	// Copilot prefix offsets remain byte offsets at Unicode boundaries.
	previous := 'α😀old'
	completion := 'α😀new'
	assert copilotpredictiondelegate.common_prefix(&previous, &completion) == 6
	assert copilotpredictiondelegate.name() == 'copilot'

	// Google usage separates cached input and includes thinking in output.
	google_usage := googlecompletion.UsageMetadata{
		prompt_token_count:         u64(20)
		cached_content_token_count: u64(5)
		candidates_token_count:     u64(7)
		thoughts_token_count:       u64(3)
	}
	usage := googlecompletion.convert_usage(&google_usage)
	assert usage.input_tokens == 15 && usage.cache_read_input_tokens == 5
	assert usage.output_tokens == 10

	// Compliance approval patterns and membership checks are local decisions.
	approval := 'Reviewed: @zed-zippy approve'
	ordinary_comment := 'Still reviewing'
	assert compliancechecks.contains_approving_pattern(&approval)
	assert !compliancechecks.contains_approving_pattern(&ordinary_comment)
	assert compliancechecks.AuthorAssociation.collaborator.has_write_access()
	assert !compliancechecks.AuthorAssociation.contributor.has_write_access()

	// Mistral catalog and endpoint selection do not require credentials.
	models := mistralprovider.built_in_models()
	assert models.len == 8 && models[0].name == 'codestral-latest'
	assert models[0].supports_tools && !models[0].supports_images
	default_settings := mistralprovider.MistralSettings{}
	assert mistralprovider.api_url(&default_settings) == 'https://api.mistral.ai/v1'

	assert bufferdiagnostics.max_diagnostics_severity(false) == .error
	assert bufferdiagnostics.max_diagnostics_severity(true) == .warning

	// Telemetry helpers use explicit inputs; the example sends no events.
	compositor := 'Wayland'
	assert clienttelemetry.os_name(.linux, &compositor) == 'Linux Wayland'
	payload := '{"event":"example"}'.bytes()
	assert clienttelemetry.calculate_json_checksum(&payload, none) == none
	checksum := clienttelemetry.calculate_json_checksum(&payload, 'batch-three'.bytes()) or {
		panic('missing checksum')
	}
	assert checksum == '5707195796a407e7f48359f3df92c6164bf5bd9794fee60c24aa0ac914f506d4'

	// A favorite appears in its own section and retains its regular row.
	favorites := ['fast']
	entries := modelselector.info_list_to_picker_entries(modelselector.AgentModelList{
		models: [
			modelselector.AgentModelInfo{ id: 'fast', name: 'Fast' },
			modelselector.AgentModelInfo{ id: 'deep', name: 'Deep' },
		]
	}, &favorites)
	assert entries.len == 5
	assert entries[0].kind == .separator && entries[0].title == 'Favorite'
	assert entries[1].model.id == 'fast' && entries[1].is_favorite
	assert entries[2].title == 'All' && entries[4].model.id == 'deep'

	// Cloned list handles share the same owned scroll state.
	scroll := uniformlist.new_scroll_handle()
	shared_scroll := scroll.clone()
	assert scroll.strong_count() == 2
	scroll.set_offset(uniformlist.Point{ y: -12 })
	assert shared_scroll.snapshot().offset.y == -12
	shared_scroll.scroll_to_item_strict_with_offset(4, .center, 1)
	request := scroll.snapshot().deferred_scroll_to_item or { panic('missing scroll request') }
	assert request.item_index == 4 && request.strategy == .center
	assert request.scroll_strict && request.offset == 1

	assert watcherdebug.WatcherTab.raw_events.label() == 'Raw Events'
	assert watcherdebug.WatcherTab.watch_roots.empty_message() == 'No watch roots.'
	assert watcherdebug.WatcherTab.scan_exclusions.description() == watcherdebug.exclusion_scope

	println('All ten after-300 batch-three ports passed the combined ownership smoke.')
}
