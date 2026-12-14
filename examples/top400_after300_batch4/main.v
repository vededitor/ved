// SPDX-License-Identifier: GPL-3.0-or-later
// Combined ownership smoke for the ten fourth-batch ports after rank 300.
module main

import modules.llm.providers.openaiclient
import modules.debugger.pythondap
import modules.llm.providers.lmstudioprovider
import modules.network.protocore
import modules.network.proxyconnection
import modules.ui.uitoggle
import modules.agent.edit_prediction.zetaprediction
import modules.agent.profileselector
import modules.ui.buttonlike
import modules.project.projectundo

fn main() {
	// Model identifiers round-trip through the pinned provider catalogue.
	model_id := 'gpt-4o-mini'
	openai_model := openaiclient.model_from_id(&model_id) or { panic(err) }
	assert openai_model.id() == model_id
	assert openai_model.display_name().len > 0 && openai_model.max_token_count() > 0

	// The Python adapter exposes its language without launching a debugger.
	python_adapter := pythondap.new_adapter()
	assert python_adapter.name() == 'Debugpy'
	assert python_adapter.adapter_language_name() == ?string('Python')

	// LM Studio metadata and URL selection need no native provider services.
	local_model := lmstudioprovider.Model{ name: 'local-coder', display_name: 'Local Coder', max_tokens: 8192, supports_tool_calls: true, supports_images: false }
	language_model := lmstudioprovider.language_model(&local_model)
	assert language_model.id == 'local-coder' && language_model.name == 'Local Coder'
	assert language_model.max_token_count == 8192 && language_model.supports_tools
	assert language_model.telemetry_id == 'lmstudio/local-coder'
	local_settings := lmstudioprovider.LmStudioSettings{ api_url: lmstudioprovider.lmstudio_api_url }
	assert lmstudioprovider.api_url(&local_settings) == 'http://localhost:1234/api/v0'
	assert !lmstudioprovider.has_custom_url(&local_settings)

	// The proto port preserves both halves of a nonce and its final empty chunk.
	wide_nonce := protocore.Uint128{ high: 0xfedcba9876543210, low: 0x123456789abcdef0 }
	assert protocore.nonce_to_u128(protocore.nonce_from_u128(wide_nonce)) == wide_nonce
	mut chunks := protocore.split_worktree_update(protocore.UpdateWorktree{ project_id: 7, worktree_id: 9, is_last_update: true })
	chunk := chunks.next() or { panic('missing final worktree update') }
	assert chunk.project_id == 7 && chunk.worktree_id == 9 && chunk.is_last_update
	assert chunks.next() == none

	// Header boundaries and host normalization operate only on supplied bytes.
	request := 'GET / HTTP/1.1\r\nHost: example.test\r\n\r\nbody'.bytes()
	boundary := proxyconnection.find_double_crlf(&request) or { panic('missing headers') }
	assert request[boundary..].bytestr() == 'body'
	ipv6 := '[::1]'
	assert proxyconnection.normalize_host(&ipv6) == '::1'
	dotted := 'Example.Test.'
	assert proxyconnection.normalize_host(&dotted) == 'Example.Test'

	// Consuming component builders return owned native rendering plans.
	theme := buttonlike.Theme{}
	button := buttonlike.new_button(buttonlike.element_id('batch-button'))
		.style(buttonlike.ButtonStyle{ kind: .outlined })
		.child(buttonlike.label('Run'))
	button_plan := button.render(&theme)
	assert button_plan.ids.len == 1 && button_plan.children[0].text == 'Run'
	assert button_plan.style.border_width == 1
	control := uitoggle.new_switch(buttonlike.element_id('batch-switch'), .selected)
		.label('Enabled')
		.label_position(.end)
	control_plan := control.render(&theme)
	assert control_plan.ids.len == 1 && control_plan.children[0].accessibility.role == .switch_
	assert control_plan.children[0].accessibility.label == ?string('Enabled')

	// Update notices retain their severity and native action target.
	update := zetaprediction.UpdateRequiredError{ message: 'An update is required.' }
	assert update.primary_message() == 'An update is required.'
	assert update.severity() == .critical
	update_action := update.primary_action()
	assert update_action.label == 'Update Zed' && update_action.url == 'https://zed.dev/releases'

	// Profile ordering inserts one custom header and retains Arc-backed IDs.
	candidates := profileselector.candidates_from(profileselector.AvailableProfiles{
		entries: [
			profileselector.AvailableProfile{ id: profileselector.profile_id('write'), name: 'Write' },
			profileselector.AvailableProfile{ id: profileselector.profile_id('custom'), name: 'Custom' },
		]
	})
	profile_entries := profileselector.entries_from_candidates(&candidates)
	assert profile_entries.len == 3 && profile_entries[1].kind == .header
	assert profile_entries[1].header == 'Custom Profiles'
	assert candidates[0].id.text() == 'write'
	assert profileselector.documentation(&candidates[0]) == ?string('Get help to write anything.')

	// Undo inversion transfers a created path into its corresponding trash action.
	created_path := projectundo.project_path(17, 'src/main.v')
	inverse := projectundo.created_change(created_path).to_inverse()
	assert inverse.kind == .trash
	retained_path := inverse.path(0)
	assert retained_path.get().worktree_id == 17 && retained_path.get().path == 'src/main.v'

	println('All ten after-300 batch-four ports passed the combined ownership smoke.')
}
