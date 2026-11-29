// SPDX-License-Identifier: GPL-3.0-or-later
module main

import acpthread

fn main() {
	$if !ownership ? {
		$compile_error('Build this port with V -ownership; see scripts/build.sh')
	}
	mut cx := acpthread.App{}
	mut demo := acpthread.new_acp_thread(none, 'Ownership-checked ACP thread', none,
		acpthread.AgentConnection{}, acpthread.Project{}, acpthread.ActionLog{},
		'local-example', acpthread.AcpPromptCapabilities{}, mut cx)
	demo.push_user_content_block(none, acpthread.acp_text('Show the translated thread model.'), mut cx)
	demo.push_assistant_content_block(acpthread.acp_text('The transcript, streaming text, metadata, plans, permissions and tool-call state are V code.'), false, mut cx)
	println(demo.to_markdown(&cx))
	println('External GUI, protocol transport, project persistence and terminal backends require adapters.')
}
