// SPDX-License-Identifier: GPL-3.0-or-later
module main

import acpthread
import conversation
import workspace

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
	mut ui_context := conversation.ViewContext{}
	mut window := conversation.Window{ id: 'conversation-example' }
	mut view := conversation.new_conversation_view(conversation.ConversationOptions{
		agent:          conversation.AgentServer{ id: 'Example ACP Agent', name: 'Example ACP Agent' }
		connection_key: 'example-agent'
		thread_id:      'conversation-example'
	}, mut window, mut ui_context)
	view.insert_selection(conversation.AgentContextSelection{ kind: 'text', text: 'An editor selection retained while the agent connects.' }, mut window, mut ui_context)
	layout := view.render(mut window, mut ui_context)
	println('Conversation view: ${view.title(&ui_context)}; layout: ${layout.kind}; queued selection: ${view.has_pending_selections()}')
	println('Pending host operations: ${ui_context.effects.len}')
	mut workspace_context := workspace.WorkspaceContext{}
	mut workspace_window := workspace.Window{
		id:     42
		bounds: workspace.Bounds{ width: 1200, height: 800 }
	}
	mut workspace_view := workspace.Workspace.new(none, workspace.Project{
		id:        11
		worktrees: [workspace.Worktree{ id: 12, root_name: 'zed.v', abs_path: '/example/zed.v' }]
	}, workspace.AppState{}, mut workspace_window, mut workspace_context)
	workspace_view.refresh_window_state(mut workspace_window, mut workspace_context)
	workspace_layout := workspace_view.render(mut workspace_window, mut workspace_context)
	println('Workspace title: ${workspace_window.title}; layout: ${workspace_layout.kind}; panes: ${workspace_view.panes.len}')
	println('Pending workspace host operations: ${workspace_context.effects.len}')
}
