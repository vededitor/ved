// SPDX-License-Identifier: GPL-3.0-or-later
module main

import acpthread
import conversation
import gitpanel
import workspace
import lspstore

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
	mut ui_context := conversation.ViewContext{ acp: cx }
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
	mut thread_conversation := &conversation.Conversation{
		threads: {
			'local-example': &demo
		}
	}
	thread_options := conversation.ThreadViewOptions{
		root_thread_id:      'local-example'
		thread:              &demo
		conversation:        thread_conversation
		connection:          &conversation.AgentConnection{ id: 'thread-example-agent' }
		agent_id:            'Example ACP Agent'
		agent_display_name:  'Example ACP Agent'
		workspace:           'thread-example-workspace'
		project_id:          'thread-example-project'
		entry_view_state_id: 'thread-example-entries'
		list_state:          conversation.ListState{ count: demo.entries.len }
	}
	mut thread_view := conversation.ThreadView.new(&thread_options, mut window, mut ui_context)
	thread_layout := thread_view.render(mut window, mut ui_context)
	println('Thread view: ${thread_view.session_id}; entries: ${thread_view.thread.entries.len}; layout: ${thread_layout.kind}')
	println('Pending thread host operations: ${ui_context.effects.len}')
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
	mut lsp_context := lspstore.LspContext{}
	lsp_context.insert_buffer(lspstore.Buffer{
		id:             100
		text:           'fn main() {\n}\n'
		version:        1
		version_vector: {
			u64(0): u64(1)
		}
		language_name:  'V'
		file:           lspstore.BufferFile{ worktree_id: 12, path: 'main.v', abs_path: '/example/zed.v/main.v' }
	})
	mut lsp_store := lspstore.LspStore.new_local(lspstore.LocalStoreOptions{}, mut lsp_context) or { panic(err) }
	format_request := lsp_store.format([u64(100)], map[u64][]lspstore.LspRange{}, true, .manual, mut lsp_context) or { panic(err) }
	format_result := lsp_store.finish_format(format_request, mut lsp_context) or { panic(err) }
	println('LSP store: ${lsp_store.mode}; buffers: ${lsp_context.buffers.len}; formatting pending: ${format_result.value == none}')
	println('Pending LSP host requests: ${lsp_context.requests.len}')
	mut git_context := gitpanel.PanelContext{}
	mut git_panel := gitpanel.GitPanel.new_with_serialized_panel(gitpanel.Workspace{
		id:          42
		database_id: 42
	}, gitpanel.Project{
		id:                   11
		active_repository_id: 1
		repositories:         [gitpanel.Repository{
			id:                      1
			worktree_id:             12
			work_directory_abs_path: '/example/zed.v'
			display_name:            'zed.v'
			statuses:                [gitpanel.StatusEntry{
				repo_path: 'main.v'
				status:    gitpanel.FileStatus.worktree(.modified)
			}]
		}]
	}, none, mut git_context)
	git_panel.update_visible_entries(mut git_context)
	git_layout := git_panel.render(mut git_context)
	println('Git panel: ${git_panel.entry_count} changed file(s); layout: ${git_layout.kind}; suggested commit: ${git_panel.suggest_commit_message() or { '' }}')
	println('Pending Git panel host operations: ${git_context.effects.len}')
}
