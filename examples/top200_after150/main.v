// SPDX-License-Identifier: GPL-3.0-or-later
// A native integration check for the additional source translations.
// Native UI, network and filesystem adapters are exercised by module fixtures.
module main

import modules.editor.bracketcolorization
import modules.llm.chatcompletion
import modules.agent.copilotmodel
import modules.gpui.hangdetector
import modules.language.lspbutton
import modules.ui.mermaid
import modules.vim.pendingkeystrokes
import modules.project.projectsettings
import modules.agent.edit_prediction.promptformat
import modules.git.worktreeservice

fn main() {
	assert bracketcolorization.oklab_distance(bracketcolorization.Oklab{}, bracketcolorization.Oklab{ l: 3, a: 4 }) == 5
	assert hangdetector.as_millis(1_234_567) == 1.234

	budget := copilotmodel.compute_thinking_budget(none, none, 8192) or { panic('missing budget') }
	assert budget == 8191
	assert copilotmodel.intent_to_chat_location(none) == .panel

	info := 'mermaid 900'
	assert (mermaid.parse_mermaid_info(&info) or { panic('missing scale') }) == 500
	assert mermaid.mermaid_display_size(mermaid.Size{ width: 10, height: 20 }, 2).width == 20

	payload := '{"value":9007199254740993}'
	json := chatcompletion.parse_json(&payload) or { panic(err) }
	fields := json.object() or { panic(err) }
	assert (fields['value'].as_u64() or { panic('missing integer') }) == u64(9007199254740993)

	assert pendingkeystrokes.enabled(pendingkeystrokes.Settings{})
	assert !pendingkeystrokes.enabled(pendingkeystrokes.Settings{ vim_mode: true })
	settings := projectsettings.default_global_lsp_settings()
	assert settings.get_request_timeout().seconds == 120
	mut servers := lspbutton.LanguageServers{}
	server_name := lspbutton.some_text('example')
	servers.update_server_health(1, .ok, &lspbutton.OptionalText{}, &server_name)
	assert !servers.is_empty()

	remote_name := 'refs/remotes/origin/topic'
	branch := worktreeservice.parse_remote_branch_name(&remote_name) or { panic('missing branch') }
	assert branch.display_name() == 'origin/topic'

	prompt := '```v\nprintln(42)\n```\n'
	blocks := promptformat.extract_all_codeblocks(&prompt)
	assert blocks == ['println(42)\n']
	assert (promptformat.line_start_offset(&prompt, 1) or { panic('missing line') }) == 5

	println('Combined ownership integration passed.')
}
