// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.agent.acp.acpthread
import modules.agent.conversation
import modules.editor.editorelement
import modules.agent.agentpanel
import modules.git.gitpanel
import modules.project.gitstore
import modules.workspace.workspace
import modules.project.lspstore
import modules.settings.settingspage
import modules.editor.outlinepanel
import modules.editor.editorcore
import modules.agent.nativeagent
import modules.project.devcontainer
import modules.application.zedapp
import modules.gpui.gpuiwindow
import modules.agent.acp.acpv1
import modules.workspace.workspacepane
import modules.agent.acp.acpv2
import modules.git.gitgraph
import modules.agent.agentthread
import modules.ui.markdownview
import modules.search.projectsearch
import modules.project.projectpanel
import modules.workspace.sidebar
import modules.text.multibuffer
import modules.project.worktree
import modules.settings.settingsui
import modules.workspace.workspacepersistence
import modules.llm.providers.bedrock
import modules.agent.edit_prediction.zetaprompt
import modules.editor.blockmap
import modules.language.languagebuffer
import modules.project.lspcommand
import modules.editor.editorsplit

fn main() {
	$if !ownership ? {
		$compile_error('Build this port with V -ownership; see scripts/build.sh')
	}
	println(languagebuffer.example_summary())
	println(lspcommand.example_summary())
	println(editorsplit.example_summary())
	println(bedrock.example_summary())
	println(zetaprompt.example_summary())
	println(blockmap.example_summary())
	println(workspacepane.example_summary())
	println(acpv2.example_summary())
	println(gitgraph.example_summary())
	println(projectpanel.example_summary())
	println(sidebar.example_summary())
	println(multibuffer.example_summary())
	println(worktree.example_summary())
	println(settingsui.example_summary())
	println(workspacepersistence.example_summary())
	mut thread_runtime := agentthread.ThreadRuntime{ project: agentthread.ProjectState{ snapshot_ready: true } }
	mut native_thread := agentthread.new_thread(none, mut thread_runtime)
	native_thread.set_summarization_model(agentthread.LanguageModel{ provider: 'example', id: 'summary', name: 'Example summarizer' }, mut thread_runtime)
	native_thread.generate_title(mut thread_runtime)
	thread_requests := thread_runtime.take_effects().filter(it.kind == .generate_title)
	println('Agent thread: title pending=${native_thread.is_generating_title()}; native title requests=${thread_requests.len}')
	thread_runtime.cancel_title_tasks_for_generation(native_thread.generation)
	thread_runtime.release_thread(native_thread.thread_id.clone())
	mut markdown_runtime := markdownview.new_runtime(markdownview.NativeAdapters{}, markdownview.ThemeSnapshot{})
	markdown := markdownview.markdown_new_deferred('hello *V*', none, mut markdown_runtime)
	markdown.ensure_parsed(mut markdown_runtime) or { panic(err) }
	markdown_requests := markdown_runtime.take_requests()
	println('Markdown: parser requests=${markdown_requests.len}; parsing=${markdown.is_parsing(&markdown_runtime)}; escaped=${markdownview.markdown_escape('hello *V*')}')
	markdown_runtime.release(markdown)
	search_patterns := projectsearch.split_glob_patterns('src/{rust,v}/**,docs/**')
	println('Project search: ${search_patterns.len} include patterns; Unicode smart case=${projectsearch.contains_uppercase('Zed')}')
	acp_defaults := acpv1.AcpConnectionDefaults.new(none, {
		'model': acpv1.AgentConfigOptionValue{ value_id: 'example-model' }
		'fast':  acpv1.AgentConfigOptionValue{ kind: .boolean, boolean: true }
	})
	acp_builder := acpv1.client_builder('zed')
	println('ACP v1: ${acp_builder.request_handlers.len} client request handlers; ${acp_defaults.initial_config_options().len} sorted initial config options; transport version ${acp_builder.transport_version}')
	mut application_context := zedapp.AppContext{
		next_id:         1800
		package_version: '1.32.0'
		full_version:    '1.32.0'
		settings:        zedapp.AppSettings{ on_new_window: 'empty_tab' }
		app_states:      {
			u64(18): zedapp.AppState{ id: 18, fs_id: 18, languages_id: 18 }
		}
		windows:         {
			u64(18): zedapp.WindowState{ id: 18, workspace_id: 18, multi_workspace_id: 18 }
		}
		window_order:    [u64(18)]
		workspaces:      {
			u64(18): zedapp.WorkspaceState{ id: 18, window_id: 18, project_id: 18, app_state_id: 18, active_pane_id: 18 }
		}
		panes:           {
			u64(18): zedapp.PaneState{ id: 18, workspace_id: 18 }
		}
		projects:        {
			u64(18): zedapp.ProjectState{ id: 18, fs_id: 18, languages_id: 18 }
		}
	}
	zedapp.init(mut application_context)
	zedapp.initialize_new_window(18, 18, mut application_context)
	application_window_options := zedapp.build_window_options(none, mut application_context)
	println('Zed application: ${zedapp.builtin_action_definitions(application_context.debug_build).len} action types; ${application_context.workspace_runtime.global_actions.len} global handlers; ${application_context.editors.len} empty editor; window options pending: ${application_context.task_result(application_window_options) == none}')
	container_manifest := devcontainer.DevContainerManifest{
		config:                  devcontainer.DevContainer{
			name:       'Zed V'
			image:      'debian:bookworm'
			remote_env: {
				'EDITOR': 'v'
				'PATH':   '\${containerEnv:PATH}:/workspace/bin'
			}
		}
		config_status:           .variable_parsed
		local_project_directory: '/example/zed.v'
		config_directory:        '/example/zed.v/.devcontainer'
		file_name:               'devcontainer.json'
	}
	container_environment := container_manifest.runtime_remote_env({
		'HOME': '/root'
		'PATH': '/usr/bin'
	}) or { panic(err) }
	container_workspace := container_manifest.remote_workspace_folder() or { panic(err) }
	mut container_value := devcontainer.json_object({
		'workspaceFolder': devcontainer.JsonValue('\${containerWorkspaceFolder}')
		'remoteUser':      devcontainer.JsonValue('v')
	})
	container_manifest.substitute_nonremote_vars_in_value(mut container_value) or { panic(err) }
	container_metadata := devcontainer.build_devcontainer_metadata_entry(&container_value)
	println('Dev container: ${container_workspace}; editor: ${container_environment['EDITOR']}; metadata fields: ${container_metadata.len}; ID: ${container_manifest.devcontainer_id()}')
	mut gpui_context := gpuiwindow.App{}
	gpuiwindow.initialize_models(mut gpui_context)
	mut gpui_focus := gpuiwindow.FocusHandle.new(mut gpui_context)
	gpui_window := gpuiwindow.Window{ state: gpuiwindow.WindowState{ handle: gpuiwindow.AnyWindowHandle{ id: 13 }, focus: gpui_focus.id }, invalidator: gpuiwindow.WindowInvalidator.new(13, mut gpui_context) }
	println('GPUI window: focus=${gpui_focus.is_focused(&gpui_window)}; dirty=${gpui_window.invalidator.is_dirty(&gpui_context)}; arena=${gpui_context.models.app_arena_id}')
	gpui_focus.release(mut gpui_context)
	settings_context := settingspage.PageContext{
		language_names: ['Rust', 'V']
	}
	settings_pages := settingspage.settings_data(&settings_context)
	println('Settings catalogue: ${settings_pages.len} pages; language pages: ${settingspage.all_language_names(&settings_context).len}')
	mut core_context := editorcore.EditorContext{}
	mut core_window := editorcore.EditorWindow{ id: 12 }
	editorcore.init(mut core_context)
	core_editor := editorcore.Editor.for_buffer(editorcore.BufferSnapshot{ id: 12, text: 'fn main() {\n}\n', language: 'V' }, none, mut core_window, mut core_context)
	core_element := core_editor.render(&core_context)
	println('Editor core: ${core_editor.buffer.max_point().row + 1} lines; selections: ${core_editor.selections.len}; rendered editor: ${core_element.editor_id}')
	native_model := nativeagent.LanguageModel{ id: 'example', provider_id: 'local', name: 'Local example' }
	mut native_context := nativeagent.NativeContext{
		catalog_host:  nativeagent.CatalogHost{
			projects: {
				u64(14): nativeagent.Project{ id: 14 }
			}
		}
		protocol_host: nativeagent.ProtocolHost{
			providers:              [nativeagent.ModelProvider{
				id:            'local'
				name:          'Local'
				authenticated: true
				models:        [native_model.clone()]
			}]
			registry_default_model: native_model.clone()
		}
	}
	mut native_agent := nativeagent.NativeAgent.new_agent(nativeagent.ThreadStore{}, nativeagent.Templates{}, 14, mut native_context)
	native_session := native_agent.new_session(14, mut native_context) or { panic(err) }
	native_command := nativeagent.Command.parse([nativeagent.ContentBlock{ kind: .text, text: '/:explain local context' }]) or { panic('Invalid example slash command') }
	println('Native agent: ${native_agent.sessions.len} session; ${native_agent.models.models.len} model; slash command: ${native_command.prompt_name}; session: ${native_session.session_id}')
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
	mut agent_context := agentpanel.PanelContext{}
	mut agent_window := conversation.Window{ id: 'agent-panel-example-window' }
	agent_workspace := &agentpanel.PanelWorkspace{
		id:          'agent-panel-example-workspace'
		database_id: 43
		root_paths:  ['/example/zed.v']
		project:     &agentpanel.PanelProject{
			id:                  'agent-panel-example-project'
			worktree_paths:      ['/example/zed.v']
			main_worktree_paths: ['/example/zed.v']
			default_path_list:   ['/example/zed.v']
			visible_worktrees:   [agentpanel.PanelWorktree{ id: 'agent-panel-example-root', abs_path: '/example/zed.v', root_name: 'zed.v' }]
		}
	}
	agentpanel.init(mut agent_context)
	agentpanel.on_new_workspace(agent_workspace, mut agent_context)
	mut agent_panel := agentpanel.new_agent_panel(agent_workspace, mut agent_window, mut agent_context)
	agent_panel.ensure_thread_initialized(mut agent_window, mut agent_context)
	agent_layout := agent_panel.render(mut agent_window, mut agent_context)
	println('Agent panel: ${agent_panel.selected_agent.label()}; layout: ${agent_layout.kind}; retained threads: ${agent_panel.retained_threads.len}')
	println('Pending agent panel host operations: ${agent_context.conv.effects.len + agent_context.ui.effects.len}')
	mut editor_context := editorelement.ElementContext{
		editor:        editorelement.EditorState{ id: 1, wrap_width: f32(144), style: editorelement.EditorStyle{} }
		metrics:       editorelement.FontMetrics{ available: true }
		window_bounds: editorelement.Bounds{ size: editorelement.PixelSize{800, 600} }
		content_mask:  editorelement.Bounds{ size: editorelement.PixelSize{800, 600} }
		frame:         editorelement.FrameHost{ empty: true, snapshot: editorelement.FrameSnapshot{ position: editorelement.PositionSnapshot{ line_lengths: [0] }, rows: [editorelement.LayoutRowInfo{ buffer_id: u64(1), buffer_row: 0, wrapped_buffer_row: 0, multibuffer_row: 0 }] } }
	}
	editor_context.geometry.settings.show = .never
	editor_context.geometry.minimap_settings.show = .never
	editor_context.layout.settings.line_numbers = false
	// A native host supplies font measurements. These two fixed fixture samples
	// suffice for the empty editor's tab/space indicator shapes in this example.
	for text in ['→', '·'] {
		runs := [editorelement.TextRun{ len: text.len, font_id: 0 }]
		editor_context.text.shaping_samples << editorelement.ShapingSample{
			text:      text.clone()
			font_size: 7
			runs:      runs.clone()
			line:      editorelement.ShapedLine{ text: text.clone(), len: text.len, width: 4, font_size: 7, runs: runs.clone(), glyphs: [editorelement.TextGlyph{ index: 0, x: 0, advance: 4 }] }
		}
	}
	mut editor_element := editorelement.EditorElement.new(1, editorelement.EditorStyle{})
	mut editor_request := editorelement.EditorRequestLayoutState{}
	mut editor_layout := editor_element.prepaint(editorelement.Bounds{ size: editorelement.PixelSize{160, 60} }, mut editor_request, mut editor_context)
	editor_element.paint(mut editor_layout, mut editor_context)
	println('Editor element: ready=${editor_layout.ready}; visible rows: ${editor_layout.visible_display_row_range.start}..${editor_layout.visible_display_row_range.end}; paint commands: ${editor_context.paint_commands.len}')
	println('Pending editor host operations: ${editor_context.effects.len}')
	mut git_store_context := gitstore.GitContext{ fs_is_fake: true }
	mut project_git_store := gitstore.GitStore.remote(gitstore.GitStoreOptions{ id: 71, project_id: 11, client_id: 12 }, mut git_store_context)
	git_store_snapshot := gitstore.RepositorySnapshot.empty(1, '/example/zed.v', none, none, none, .posix)
	project_git_store.handle_update_repository(gitstore.RpcEnvelope{
		payload: gitstore.RpcPayload{ update: git_store_snapshot.initial_update(11) }
	}, mut git_store_context) or { panic(err) }
	project_git_store.advance(mut git_store_context)
	println('Git store: repositories: ${project_git_store.repositories.len}; RPC handlers: ${gitstore.GitStore.init().len}; active repository: ${project_git_store.active_repo_id or { 0 }}')
	println('Pending Git store host requests: ${git_store_context.requests.len}')
	mut outline_context := outlinepanel.OutlineContext{
		settings: outlinepanel.OutlinePanelSettings{ button: true, default_width: 240, indent_size: 12 }
	}
	mut outline_window := outlinepanel.Window{ id: 81 }
	outline_workspace := outlinepanel.WorkspaceSnapshot{ id: 82, project_id: 11, fs_id: 12 }
	outlinepanel.init(mut outline_context)
	mut outline_panel := outlinepanel.OutlinePanel.new(outline_workspace, none, mut outline_window, mut outline_context)
	outline_layout := outline_panel.render(mut outline_window, mut outline_context)
	println('Outline panel: ready=${outline_layout.ready}; entries: ${outline_panel.cached_entries.len}; actions: ${outline_layout.actions.len}')
	println('Pending outline host requests: ${outline_context.requests.len}; effects: ${outline_context.effects.len}')
}
