// SPDX-License-Identifier: GPL-3.0-or-later
// Imported ownership integration checks for all twenty batch-six modules.
module main

import modules.agent.acp.acpdebuglog
import modules.agent.copypathtool
import modules.agent.edit_prediction.cursorexcerpt
import modules.debugger.dapadapterregistry
import modules.debugger.dapclient
import modules.git.gitlabhost
import modules.ui.markdownselection
import modules.ui.mermaidrender
import modules.agent.movepathtool
import modules.foundation.pathcore
import modules.application.predictionregistry
import modules.project.projectbookmarks
import modules.network.proxyhandshake
import modules.remote.remotetcp
import modules.settings.settingsprofileselector
import modules.storage.sqlezconnection
import sync.arc
import modules.ui.tabulardatapreview
import modules.vim.vimhelixpaste
import modules.vim.vimhelixsurround
import modules.vim.vimreplace
import modules.vim.vimscroll

// Rank 449: crates/path/src/path.rs
fn pathcore_consume(owner pathcore.PathBuffer) { drop_owned(owner) }

fn check_pathcore() ! {
	path := pathcore.new_path('/dir/file.txt'.to_owned())
	view := path.file_name(.unix) or { panic('name') }
	pathcore_consume(path)
	assert view.text() == 'file.txt'
	source := './a/../b'
	normalized := pathcore.to_rel_path_buf(&source, .unix) or { panic(err) }
	assert normalized.text() == 'b'
}

// Rank 487: crates/mermaid_render/src/render.rs
fn check_mermaidrender() ! {
	context := mermaidrender.new_render_context()
	other := context.clone()
	drop_owned(other)
	drop_owned(context)
	text := 'abc'
	assert mermaidrender.measurement_cost(&text) == 67
}

// Rank 504: crates/vim/src/helix/surround.rs
fn check_vimhelixsurround() ! {
	mut vim := vimhelixsurround.Vim{}
	mut host := vimhelixsurround.UnavailableHost{}
	text := '('
	vim.helix_surround_add(&text, mut host) or {
		assert err.msg() == 'native editor snapshot unavailable'
		assert !vim.recording
		return
	}
	assert false
}

// Rank 522: crates/agent/src/tools/move_path_tool.rs
fn check_movepathtool() ! {
	project := arc.new(movepathtool.Project{ id: 1 })
	weak := project.downgrade()
	tool := arc.new(movepathtool.new(project))
	move_work := movepathtool.run(tool, movepathtool.failed_input('closed'.to_owned()), movepathtool.EventStream{})
	if mut alive := weak.upgrade() {
		alive.drop()
	} else {
		assert false
	}
	mut runtime := movepathtool.UnavailableRuntime{}
	movepathtool.execute(move_work, mut runtime) or {
		assert err.msg() == 'closed'
		assert weak.upgrade() == none
		return
	}
	assert false
}

// Rank 539: crates/agent/src/tools/copy_path_tool.rs
fn check_copypathtool() ! {
	project := arc.new(copypathtool.Project{ id: 1 })
	weak := project.downgrade()
	tool := arc.new(copypathtool.new(project))
	copy_work := copypathtool.run(tool, copypathtool.failed_input('closed'.to_owned()), copypathtool.EventStream{})
	if mut alive := weak.upgrade() {
		alive.drop()
	} else {
		assert false
	}
	mut runtime := copypathtool.UnavailableRuntime{}
	copypathtool.execute(copy_work, mut runtime) or {
		assert err.msg() == 'closed'
		assert weak.upgrade() == none
		return
	}
	assert false
}

// Rank 542: crates/settings_profile_selector/src/settings_profile_selector.rs
fn check_settingsprofileselector() ! {
	mut store := settingsprofileselector.SettingsStore{ configured: ['work'] }
	mut selector := settingsprofileselector.new_selector(&store, 1)
	task := selector.delegate.update_matches(''.to_owned())
	assert task.run(mut selector.delegate, mut store, settingsprofileselector.unavailable_matcher)!
	assert selector.delegate.match_count() == 2
}

// Rank 548: crates/project_bookmarks/src/project_bookmarks.rs
fn check_projectbookmarks() ! {
	workspace := arc.new(projectbookmarks.WorkspaceToken{1})
	delegate := projectbookmarks.new_delegate(workspace.downgrade(), arc.new(projectbookmarks.ProjectToken{1}), projectbookmarks.unavailable_loader)
	assert delegate.match_count() == 0
	assert delegate.placeholder_text() == 'Search for a bookmark...'
}

// Rank 593: crates/edit_prediction/src/cursor_excerpt.rs
fn check_cursorexcerpt() ! {
	snapshot := cursorexcerpt.new_snapshot('one\ntwo'.to_owned(), []cursorexcerpt.SyntaxNode{})
	assert snapshot.text_copy() == 'one\ntwo'
	assert cursorexcerpt.compute_cursor_excerpt(&snapshot, 5).cursor_offset == 5
	assert snapshot.max_row() == 1
}

// Rank 594: crates/vim/src/normal/scroll.rs
fn check_vimscroll() ! {
	assert vimscroll.register().len == 10
	mut vim := vimscroll.Vim{ editor: vimscroll.Editor{ line_lengths: [10] } }
	mut service := vimscroll.UnavailableScrollService{}
	vim.scroll(.line_up, mut service) or {
		assert err.msg() == 'native editor scroll manager is unavailable'
		assert vim.count == none
		return
	}
	assert false
}

// Rank 606: crates/agent_servers/src/acp/debug_log.rs
fn check_acpdebuglog() ! {
	log := acpdebuglog.new()
	shared_log := log.clone()
	line := 'diagnostic'.to_owned()
	shared_log.record_line(.stderr, &line)
	assert log.trailing_stderr() or { panic('line') } == 'diagnostic'
	assert line == 'diagnostic'
}

// Rank 621: crates/markdown/src/selection.rs
fn check_markdownselection() ! {
	source := 'hello'.to_owned()
	events := []markdownselection.Event{}
	starts := []int{}
	result := markdownselection.rebalanced_markdown_for_selection(&source, &events, &starts, markdownselection.Range{0, 5})
	assert result == 'hello'
	assert source == 'hello'
}

// Rank 622: crates/vim/src/replace.rs
fn check_vimreplace() ! {
	mut vim := vimreplace.Vim{}
	mut host := vimreplace.UnavailableHost{}
	text := arc.new('x'.to_owned())
	weak := text.downgrade()
	vim.multi_replace(text, mut host) or {
		assert err.msg() == 'native editor snapshot unavailable'
		assert weak.upgrade() == none
		return
	}
	assert false
}

// Rank 634: crates/tabular_data_preview/src/tabular_data_preview.rs
fn tabulardatapreview_subscribe(id u64, _ bool) !tabulardatapreview.Subscription {
	return tabulardatapreview.new_subscription(id, tabulardatapreview.noop_cancel)
}

fn tabulardatapreview_table() !arc.Arc[tabulardatapreview.TableToken] {
	return arc.new(tabulardatapreview.TableToken{2, 3})
}

fn tabulardatapreview_parse(id u64, _ bool) !tabulardatapreview.ParseTask {
	return tabulardatapreview.new_parse_task(id, tabulardatapreview.noop_cancel)
}

fn check_tabulardatapreview() ! {
	editor := arc.new(tabulardatapreview.EditorToken{1})
	host := tabulardatapreview.Host{ subscribe: tabulardatapreview_subscribe, create_table: tabulardatapreview_table, parse: tabulardatapreview_parse }
	preview := tabulardatapreview.new_preview(&editor, &host)!
	state := preview.editor_state()
	assert state.editor.get().id == 1
	assert preview.focus_handle() == 3
}

// Rank 661: crates/git_hosting_providers/src/providers/gitlab.rs
fn check_gitlabhost() ! {
	provider := gitlabhost.public_instance()
	provider_copy := provider.clone()
	assert provider.name() == provider_copy.name()
	remote := 'git@gitlab.com:group/repo.git'
	assert provider.parse_remote_url(&remote) != none
}

// Rank 675: crates/zed/src/zed/edit_prediction_registry.rs
fn check_predictionregistry() ! {
	mut store := predictionregistry.Store{}
	settings := predictionregistry.Settings{ provider: .zed }
	registry := predictionregistry.initialize(arc.new(predictionregistry.Client{}), arc.new(predictionregistry.UserStore{}), &settings, predictionregistry.unavailable_inference, mut store)
	assert registry.editor_count() == 0
	config := predictionregistry.edit_prediction_provider_config_for_settings(&settings, predictionregistry.unavailable_inference) or { panic('config') }
	assert config.name() == 'Zeta'
}

// Rank 686: crates/dap/src/client.rs
fn dapclient_release(_ u64) {}

fn dapclient_handle(_ u64, _ dapclient.Message) {}

fn dapclient_handler() dapclient.DapMessageHandler {
	return dapclient.dap_message_handler(0, dapclient_release, dapclient_handle)
}

fn dapclient_connect(_ u64, handler dapclient.DapMessageHandler) ! {
	mut owner := handler
	owner.drop()
}

fn dapclient_factory(_ &dapadapterregistry.DebugAdapterBinary) !dapclient.Transport {
	return dapclient.transport(1, dapclient_release, dapclient.TransportApi{ connect: dapclient_connect })
}

fn dapclient_owned_snapshot() !dapadapterregistry.DebugAdapterBinary {
	client := dapclient.start(dapclient.SessionId{1}, dapadapterregistry.DebugAdapterBinary{ command: 'adapter'.to_owned() }, dapclient_handler(), dapclient_factory)!
	return client.binary()
}

fn check_dapclient() ! {
	snapshot := dapclient_owned_snapshot()!
	assert (snapshot.command or { panic('command') }) == 'adapter'
	client := dapclient.start(dapclient.SessionId{1}, dapadapterregistry.DebugAdapterBinary{}, dapclient_handler(), dapclient_factory)!
	assert client.next_sequence_id() == 1
	assert client.next_sequence_id() == 2
}

// Rank 689: crates/remote_server/src/tcp.rs
fn check_remotetcp() ! {
	command := ['adapter'.to_owned()]
	task := remotetcp.proxy('localhost:1', 100, &command)
	assert command[0] == 'adapter'
	assert !task.finished()
}

// Rank 705: crates/vim/src/helix/paste.rs
fn check_vimhelixpaste() ! {
	texts := vimhelixpaste.replacement_texts(vimhelixpaste.Register{ text: 'x'.to_owned() }, 2)
	assert texts == ['x', 'x']
	mut vim := vimhelixpaste.Vim{ editor: vimhelixpaste.Editor{ text: 'abc'.to_owned() } }
	mut registers := vimhelixpaste.UnavailableRegisters{}
	vim.helix_paste(&vimhelixpaste.HelixPaste{}, mut registers)
	assert vim.mode == .helix_normal
}

// Rank 718: crates/sqlez/src/connection.rs
fn check_sqlezconnection() ! {
	source := sqlezconnection.open_memory(none)
	destination := sqlezconnection.open_memory(none)
	source.backup_main(&destination) or { panic(err) }
	assert !source.persistent() && !destination.persistent()
}

// Rank 759: crates/proxy_handshake/src/proxy_handshake.rs
fn check_proxyhandshake() ! {
	url := proxyhandshake.Url{ scheme: 'https', host: 'proxy' }
	spec := proxyhandshake.parse(&url) or { panic(err) }
	spec_copy := spec.clone()
	assert spec.tls() && spec_copy.remote_dns()
	assert url.host == 'proxy'
}

fn main() {
	check_pathcore()!
	check_mermaidrender()!
	check_vimhelixsurround()!
	check_movepathtool()!
	check_copypathtool()!
	check_settingsprofileselector()!
	check_projectbookmarks()!
	check_cursorexcerpt()!
	check_vimscroll()!
	check_acpdebuglog()!
	check_markdownselection()!
	check_vimreplace()!
	check_tabulardatapreview()!
	check_gitlabhost()!
	check_predictionregistry()!
	check_dapclient()!
	check_remotetcp()!
	check_vimhelixpaste()!
	check_sqlezconnection()!
	check_proxyhandshake()!
	println('All twenty ownership integration checks passed.')
}
