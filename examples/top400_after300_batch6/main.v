// SPDX-License-Identifier: GPL-3.0-or-later
// Combined ownership smoke for the sixth ten-file batch after rank 300.
module main

import modules.agent.entryviewstate
import modules.editor.editorheader
import modules.ui.imageviewer
import modules.project.toolchainselector
import modules.git.branchdiff
import modules.extensions.wasmhostv080
import modules.settings.externalagents
import modules.agent.edit_prediction.copilotsignin
import modules.debugger.daplog
import modules.gpui.elementcore

// Example leases have no native allocation. Production adapters must provide
// release callbacks for their actual native resources.
fn release_example(_ u64) {}

fn completed_example(_ &wasmhostv080.Handle) wasmhostv080.NativePoll[wasmhostv080.Unit] {
	return wasmhostv080.native_ready[wasmhostv080.Unit](wasmhostv080.Unit{})
}

fn example_result(_ wasmhostv080.Unit) string { return 'completed' }

fn main() {
	removed := entryviewstate.IndexRange{ start: 2, end: 5 }
	assert entryviewstate.reindex_after_removal(3, removed) == none
	assert entryviewstate.reindex_after_removal(8, removed) or { panic('index') } == 5
	assert editorheader.file_status_label_color(editorheader.FileStatus{ conflicted: true, modified: true }) == .conflict
	assert imageviewer.compute_fit_to_view_zoom(imageviewer.Bounds{ size: imageviewer.Size{ width: 100, height: 50 } },
		imageviewer.ImageSize{ width: 200, height: 100 }) == 0.5

	scope := toolchainselector.global_scope()
	assert scope.label() == 'Global'
	assert scope.description() == 'Available in all of your projects on this machine.'
	toolbar := branchdiff.new_toolbar()
	assert toolbar.branch_diff() == none
	assert branchdiff.serialized_item_kind() == 'BranchDiff'

	assert wasmhostv080.min_version == wasmhostv080.max_version
	address := wasmhostv080.IpAddress{ family: .ipv4, ipv4: [u8(127), 0, 0, 1]! }
	assert wasmhostv080.ip_from_native(wasmhostv080.ip_to_native(address)) == address
	future := wasmhostv080.job[wasmhostv080.Unit](wasmhostv080.handle(1, .future, release_example), completed_example)
	mut call := wasmhostv080.call_task[wasmhostv080.Unit, string](wasmhostv080.handle(2, .state, release_example), future, example_result, false)
	mut completed := call.poll()
	assert completed.state == .ready && completed.take() == 'completed'

	agent := externalagents.build_settings_from_values(externalagents.CustomAgentFormValues{
		name:    ' Example agent '
		command: ' /usr/bin/example '
		args:    '--one\u00a0--two'
	}) or { panic(err) }
	assert agent.id.text() == 'Example agent'
	assert agent.content.path == '/usr/bin/example' && agent.content.args == ['--one', '--two']

	verification := copilotsignin.CopilotCodeVerification{
		identity:     copilotsignin.entity(copilotsignin.NativeLease{ id: 3, release: release_example })
		focus:        copilotsignin.entity(copilotsignin.NativeLease{ id: 4, release: release_example })
		copilot:      copilotsignin.entity(copilotsignin.NativeLease{ id: 5, release: release_example })
		subscription: copilotsignin.NativeLease{ id: 6, release: release_example }
	}
	enabled := verification.render_enabled_modal()
	assert enabled.children[0].text == 'Copilot Edit Predictions Enabled!'
	assert daplog.MessageKind.send.label() == '// Send'
	lines := ['one', 'two']
	assert daplog.log_contents(&lines) == 'one\ntwo\n'

	id := elementcore.default_global_element_id()
	cloned_id := id.clone()
	assert id.eq(&cloned_id) && id.str() == '' && id.accesskit_node_id() == 0
	println('All ten after-300 batch-six ports passed the combined ownership smoke.')
}
