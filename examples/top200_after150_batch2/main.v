module main

import modules.agent.copilotchat
import modules.agent.threadsarchive
import modules.editor.selectionscollection
import modules.agent.edit_prediction.pullexamples
import modules.runtime.noderuntime
import modules.workspace.titlebar
import modules.platform.graphics.cosmictext
import modules.agent.inlineprompt
import modules.agent.edit_prediction.copilotclient
import modules.platform.macos.nativeviews

fn main() {
	configuration := copilotchat.Configuration{}
	assert configuration.oauth_domain() == 'github.com'
	model := copilotchat.Model{ capabilities: copilotchat.ModelCapabilities{ limits: copilotchat.ModelLimits{ max_context_window_tokens: 128000, max_output_tokens: 4096 } } }
	assert model.max_token_count() == 128000
	assert threadsarchive.time_bucket_from_dates(threadsarchive.LocalDate{ epoch_day: 0 }, threadsarchive.LocalDate{ epoch_day: 0 }) == .today
	assert threadsarchive.format_timestamp(threadsarchive.Timestamp{}, threadsarchive.Timestamp{ seconds: 3600 }) == '1h'
	selections := selectionscollection.new()
	assert selections.count() == 1
	assert selectionscollection.should_merge(u64(1), u64(3), u64(3), u64(3), true)
	assert !selectionscollection.should_merge(u64(1), u64(3), u64(3), u64(5), true)
	input := 'rated-negative-after:2026-12-04'
	rated := pullexamples.parse_rated_after_input(&input) or { panic('rated input') }
	assert rated.timestamp == '2026-12-04'
	assert (rated.rating or { panic('rating') }) == .negative
	assert pullexamples.query_statement(.requested).contains('ORDER BY requested_at ASC')
	version_text := '24.22.1'
	version := noderuntime.parse_version(&version_text) or { panic(err) }
	assert version.major == 24
	assert titlebar.branch_status_icon(titlebar.RepositoryStatus{ conflict: 1 }).icon == .warning
	features := [cosmictext.Feature{ tag: 'liga', value: 1 }]
	assert (cosmictext.cosmic_font_features(&features) or { panic(err) }).len == 1
	assert inlineprompt.GenerationMode.generate.start_label() == 'Generate'
	mut assist_id := inlineprompt.InlineAssistId{}
	assert assist_id.post_inc().value == 0 && assist_id.value == 1
	status := copilotclient.Status{ kind: .authorized }
	assert status.is_authorized() && status.is_configured()
	language := copilotclient.OptionalText{}
	assert copilotclient.id_for_language(&language) == 'plaintext'
	assert nativeviews.may_take_input(nativeviews.InputHolder{ kind: .native_view, id: 2 },
		nativeviews.InputHolder{ kind: .gpui_view }, none, u64(2), false)
	println('top200 after150 batch2: combined ownership checks passed')
}
