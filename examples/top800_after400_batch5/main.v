// SPDX-License-Identifier: GPL-3.0-or-later
module main

import sync.arc
import modules.workspace.workspacestatusbar
import modules.debugger.dapadapterregistry
import modules.workspace.workspacesearchable
import modules.editor.editorsettingscore
import modules.search.fuzzynucleopaths
import modules.project.projectenvironment
import modules.gpui.gpuidebugoverlay
import modules.application.zedappmenus
import modules.agent.customagentserver
import modules.llm.providers.mistralclient
import modules.git.gitruntimediagnostics
import modules.terminal.replstorecore
import modules.agent.edit_prediction.predictioncontextview
import modules.terminal.replsessionsui
import modules.workspace.threadswitcher
import modules.platform.common.platformtitlebar
import modules.extensions.extensionhostproxy
import modules.project.sidebarrecentprojects
import modules.platform.web.webdispatcher
import modules.agent.edit_prediction.predictiondatacollection

struct ExampleFs {}

fn (_ &ExampleFs) native_name() string {
	return 'combined example filesystem adapter'
}

fn smoke_workspace_ports() {
	sb_owner := arc.new(workspacestatusbar.MultiWorkspace{ enabled: true, side: .right })
	sb_weak := [sb_owner.downgrade()]
	sb_status := workspacestatusbar.query_sidebar(&sb_weak)
	assert sb_status.show_toggle && sb_status.side == .right

	sa := workspacesearchable.App{}
	sh := workspacesearchable.new_handle(1,
		workspacesearchable.new_item(1, ''.to_owned(), workspacesearchable.ItemCallbacks{}))
	assert sh.supported_options(&sa).selection
	assert workspacesearchable.new_search_token(9).value() == 9

	pt_window := platformtitlebar.Window{ decorations: .client }
	pt_settings := platformtitlebar.Settings{ title_bar_visible: true }
	assert platformtitlebar.new_sidebar_window_controls(.left, &pt_window, .linux, &pt_settings).left
	pt_header := platformtitlebar.apply_title_bar_insets(platformtitlebar.Element{ kind: 'header' }, true, false, true, 1)
	assert pt_header.margin_top == -1 && pt_header.padding_left == 1

	ts := threadswitcher.new_thread_switcher([]threadswitcher.Entry{}, false,
		threadswitcher.Modifiers{}, arc.new(threadswitcher.FocusState{ id: 1 }))
	ts.confirm()
	ts_effects := ts.take_effects()
	assert ts_effects.len == 1 && ts_effects[0].kind == .dismiss_event
}

fn smoke_settings_and_menus() {
	minimap := editorsettingscore.Minimap{
		show:                   .never
		display_in:             .active_editor
		thumb:                  .hover
		thumb_border:           .left_only
		current_line_highlight: none
		max_width_columns:      editorsettingscore.non_zero_u32(80) or { panic(err) }
	}
	assert minimap.with_show_override().minimap_enabled()
	assert !minimap.minimap_enabled() && minimap.on_active_editor()
	assert editorsettingscore.ui_scrollbar_settings_from_raw(.system) == .system

	mut app := zedappmenus.App{ platform: .windows, disable_ai: true }
	tree := zedappmenus.app_menus(mut app)
	menus := tree.menus()
	assert tree.len() == 9 && (*menus)[0].items.len == 10

	mut overlay := gpuidebugoverlay.new_overlay()
	overlay.record_frame(gpuidebugoverlay.duration_from_millis(10))
	overlay.set_mode(.minimal)
	assert overlay.lines() == [' 10.0 MS']
}

fn smoke_services() {
	adapter := dapadapterregistry.new_adapter(dapadapterregistry.name_from_string('mock'), dapadapterregistry.AdapterHooks{})
	configuration := '{"request":"launch"}'
	assert (adapter.request_kind(&configuration) or { panic(err) }).kind == .launch

	candidate := fuzzynucleopaths.new_candidate(arc.new('main.rs'.to_owned()), false, none)
	assert *candidate.path() == 'main.rs'

	mut environment := map[string]string{}
	projectenvironment.set_origin_marker(mut environment, projectenvironment.EnvironmentOrigin{ kind: .worktree_shell })
	assert environment['ZED_ENVIRONMENT'] == 'worktree-shell'

	server := customagentserver.new('example'.to_owned())
	assert server.agent_id() == 'example' && server.logo() == 'Terminal'

	model := mistralclient.Model{}
	assert model.id() == 'codestral-latest' && model.max_token_count() == 128000
	mut content := mistralclient.empty()
	content.push_part(mistralclient.MessagePart{ text: 'hello' })
	assert content.text == 'hello'

	assert gitruntimediagnostics.redact_env_var_entry('A=secret'.to_owned()) == 'A=<redacted>'
	assert gitruntimediagnostics.truncate('aé中z'.to_owned(), 4) == 'aé\n…(truncated)'

	mut extension_app := extensionhostproxy.App{}
	proxy := extensionhostproxy.default_global(mut extension_app)
	proxy.set_extensions_loaded() or { panic(err) }
}

fn smoke_repl_and_prediction_views() {
	spec := replstorecore.specification(.jupyter, 'python', '/python', 'python', false,
		arc.new[replstorecore.KernelPayload](replstorecore.MissingKernelPayload{}))
	assert spec.has_ipykernel() && spec.data().name == 'python'

	mut container := replsessionsui.new_container('Sessions')
	container.extend([replsessionsui.Node{ kind: 'session' }])
	node := container.render()
	assert node.children.len == 2 && *node.children[0].text[0].get() == 'Sessions'

	block := predictioncontextview.Block{
		anchor: predictioncontextview.Anchor{ token: 1 }
		label:  arc.new('order: 3'.to_owned())
	}
	rendered := block.render(4, 0xff)
	assert rendered.padding_left == 4 && *rendered.text[0].get() == 'order: 3'
}

fn main() {
	smoke_workspace_ports()
	smoke_settings_and_menus()
	smoke_services()
	smoke_repl_and_prediction_views()
	smoke_recent_projects_dispatcher_and_capture()
	println('top800 after-400 batch 5: all 20 modules passed integration checks')
}

fn smoke_recent_projects_dispatcher_and_capture() {
	mut workspace := arc.new(sidebarrecentprojects.Workspace{
		database_id: i64(7)
		app_state:   arc.new(sidebarrecentprojects.AppState{
			fs: arc.new[sidebarrecentprojects.Fs](ExampleFs{})
		})
	})
	defer { workspace.drop() }
	mut delegate := sidebarrecentprojects.new_delegate(workspace.downgrade(),
		[]arc.Arc[sidebarrecentprojects.GroupIdentity]{},
		arc.new(sidebarrecentprojects.FocusHandle{ id: 9 }))
	defer { delegate.drop() }
	assert sidebarrecentprojects.name() == 'sidebar recent projects'
	assert delegate.match_count() == 0 && delegate.selected_index() == 0
	mut placeholder := delegate.placeholder_text()
	defer { placeholder.drop() }
	assert *placeholder.get() == 'Search projects…'
	delegate.set_selected_index(2)
	assert delegate.selected_index() == 2

	mut window := webdispatcher.new_window(webdispatcher.UnavailableBrowser{})
	defer { window.drop() }
	assert !webdispatcher.shared_memory_supported(&window)
	assert !webdispatcher.wait_async_supported(&window)
	mut dispatcher := webdispatcher.new(window.clone(), false, webdispatcher.BuildOptions{})
	defer { dispatcher.drop() }
	assert dispatcher.is_main_thread() && !dispatcher.supports_threads
	assert dispatcher.idle_time_remaining() == none

	excerpt := 'abc'
	prefix := '//'
	assert predictiondatacollection.format_cursor_excerpt(&excerpt, 1, &prefix) == 'abc\n // <[CURSOR_POSITION]'
	assert predictiondatacollection.exclusive_end_row(predictiondatacollection.Point{ row: 2, column: 1 }) == 3
}
