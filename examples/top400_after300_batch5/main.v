// SPDX-License-Identifier: GPL-3.0-or-later
// Combined ownership smoke for the fifth ten-file batch after rank 300.
module main

import modules.agent.manageprofiles
import modules.ui.threaditem
import modules.llm.providers.cloudprovider
import modules.ui.divinspector
import modules.application.quickactionbar
import modules.project.prettierstore
import modules.agent.threadsearchbar
import modules.settings.predictionsetup
import modules.debugger.memoryview
import modules.ui.activityindicator

// These example handles have no associated native allocation. Production
// adapters supply the release operation for their actual native resources.
fn release_example_handle(_ u64) {}

fn main() {
	profile := manageprofiles.profile_id('example-profile')
	assert *profile.borrowed_text() == 'example-profile'
	edit := manageprofiles.SettingsEdit{ kind: .set_model, profile_id: profile }
	mut settings_file := manageprofiles.SettingsFile{}
	edit.apply(mut settings_file)
	assert settings_file.has_agent && !settings_file.has_profiles

	thread_item := threaditem.new_thread_item('example-thread', 'Owned translation')
		.status(.running).selected(true).added(3).removed(1)
	thread_plan := thread_item.render(&threaditem.Theme{})
	assert thread_plan.children.len > 0
	assert threaditem.scope() == 'Agent'

	assert cloudprovider.zed_ai_description(false, none, false, false).len > 0
	configuration := cloudprovider.configuration_preview()
	assert configuration.children.len == 9

	layout := divinspector.render_layout_state(&divinspector.InspectorState{
		bounds:       divinspector.Bounds{ origin: divinspector.Point{ x: 1, y: 2 }, size: divinspector.Size{ width: 3, height: 4 } }
		content_size: divinspector.Size{ width: 3, height: 4 }
	})
	assert layout.children.len == 2 && layout.children[1].text == ''

	focus := quickactionbar.new_handle(1, .focus, release_example_handle)
	button := quickactionbar.new_button('example-search', .search, true,
		quickactionbar.Action{ kind: .find }, focus, 'Find', quickactionbar.Handler{})
	button_plan := button.render()
	assert button_plan.small_icon && button_plan.toggled

	formatting := prettierstore.LanguageSettings{
		formatters:       [.prettier]
		prettier_plugins: ['example-plugin']
	}
	plugins := prettierstore.prettier_plugins_for_language(&formatting) or { panic('missing plugins') }
	assert *plugins.values() == ['example-plugin']
	default_formatter := prettierstore.default_prettier()
	assert default_formatter.instance() == none

	markdown := threadsearchbar.entity(threadsearchbar.NativeLease{ id: 2, release: release_example_handle })
	compaction := threadsearchbar.Compaction{ summary: [markdown] }
	assert threadsearchbar.compaction_markdowns(&compaction, false).len == 0
	visible := threadsearchbar.compaction_markdowns(&compaction, true)
	assert visible.len == 1 && visible[0].id() == 2

	mut prediction_settings := predictionsetup.SettingsContent{}
	url_field := predictionsetup.TextField{ key: .ollama_api_url }
	url_field.write(mut prediction_settings, 'http://localhost:11434')
	url := url_field.pick(&prediction_settings) or { panic('missing URL') }
	assert *url.value() == 'http://localhost:11434'
	assert predictionsetup.ollama_settings().len == 5
	assert predictionsetup.open_ai_compatible_settings().len == 5
	assert predictionsetup.codestral_settings().len == 4

	drag := memoryview.Drag{ start_address: 9, end_address: 3 }
	assert drag.memory_range() == memoryview.AddressRange{ start: 3, end: 9 }
	assert drag.contains(3) && drag.contains(9) && !drag.contains(10)
	assert memoryview.widths().len == 7

	status := 'абвгд'
	assert activityindicator.truncate_and_trailoff(&status, 3) == 'абв…'
	println('All ten after-300 batch-five ports passed the combined ownership smoke.')
}
