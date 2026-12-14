// SPDX-License-Identifier: GPL-3.0-or-later
// Imported integration checks for all twenty selected production modules.
module main

import modules.agent.agentregistryui
import modules.platform.common.askpasscore
import modules.collaboration.channelview
import modules.collaboration.collabdb
import modules.git.gitcommitmodal
import modules.git.gitconflictview
import modules.git.gitunstageddiff
import modules.gpui.gpuiexecutor
import modules.gpui.gpuiview
import modules.llm.languagemodelapi
import modules.sandbox.linuxsandboxruntime
import modules.sandbox.linuxsandboxsupervisor
import modules.application.onboardingbasics
import modules.application.onboardingflow
import modules.agent.edit_prediction.predictioncontextcore
import modules.project.projecttoolchainstore
import modules.network.rpcprotoclient
import modules.foundation.sumtreecursor
import sync.arc
import modules.gpui.threadeddispatcher
import modules.extensions.wasmhostv060

// Rank 498: crates/onboarding/src/basics_page.rs
fn check_onboardingbasics() {
	cx := onboardingbasics.Context{}
	page := onboardingbasics.render_basics_page(&cx)
	assert page.children.len == 8
	assert onboardingbasics.render_basics_page(&cx).children.len == 8
	assert page.id == 'basics-page'
}

// Rank 499: crates/agent_ui/src/agent_registry_ui.rs
fn check_agentregistryui() {
	page := agentregistryui.new_page([agentregistryui.RegistryAgent{ id: 'one', name: 'Agent' }], map[string]agentregistryui.RegistryInstallStatus{}, []agentregistryui.Subscription{})
	assert page.render('https://zed.dev', 0, 1).children.len == 2
	assert page.registry_agents.len == 1
}

// Rank 500: crates/project/src/toolchain_store.rs
fn check_projecttoolchainstore() {
	value := projecttoolchainstore.Toolchain{ name: 'rust'.to_owned(), as_json: '{}' }
	other := value.clone()
	assert value.equals(&other)
}

// Rank 502: crates/language_model/src/language_model.rs
fn check_languagemodelapi() {
	model := languagemodelapi.new_model('m', 'M', 'p', 'P', 't', 100)
	assert model.id() == 'm'
	assert model.provider_id() == 'p'
	assert model.max_input_tokens() == 100
	usage := languagemodelapi.new_usage()
	another := usage.clone()
	assert usage.read() == another.read()
}

// Rank 505: crates/edit_prediction_context/src/edit_prediction_context.rs
fn check_predictioncontextcore() {
	snapshot := predictioncontextcore.Snapshot{ text: 'a😀b'.to_owned() }
	assert snapshot.clip_utf16(predictioncontextcore.Point{ column: 2 }) == 1
	assert snapshot.text == 'a😀b'
}

// Rank 506: crates/gpui/src/platform/threaded_dispatcher.rs
fn check_threadeddispatcher() {
	dispatcher := threadeddispatcher.new()
	assert dispatcher.is_main_thread()
	assert dispatcher.is_idle()
	dispatcher.run_until_idle()
}

// Rank 508: crates/git_ui/src/commit_modal.rs
fn check_gitcommitmodal() {
	dock := arc.new(gitcommitmodal.DockIdentity{ id: 1 })
	panel := arc.new(gitcommitmodal.PanelIdentity{ id: 2 })
	modal := gitcommitmodal.CommitModal{ git_panel: panel.clone(), restore_dock: gitcommitmodal.RestoreDock{ dock: dock.downgrade() }, properties: gitcommitmodal.new_properties(50, none), commit_editor_focus: 9 }
	assert modal.focus_handle() == 9
	assert panel.strong_count() == 2
	assert modal.render(20, 72, false, &gitcommitmodal.PanelSnapshot{}, none).id == 'commit-modal'
	assert modal.focus_handle() == 9
}

// Rank 513: crates/rpc/src/proto_client.rs
fn rpcprotoclient_release(_ u64) {}

fn check_rpcprotoclient() {
	owner := rpcprotoclient.entity('Buffer', rpcprotoclient.handle(10, rpcprotoclient_release))
	weak := owner.downgrade()
	upgraded := weak.upgrade() or { panic('live') }
	assert upgraded.id() == owner.id()
}

// Rank 521: crates/sum_tree/src/cursor.rs
fn sumtreecursor_copy_int(value &int) int { return *value }

fn sumtreecursor_zero(_ &int) int { return 0 }

fn sumtreecursor_add(left &int, right &int, _ &int) int { return *left + *right }

fn sumtreecursor_ops() sumtreecursor.CursorOperations[int, int, int] {
	return sumtreecursor.CursorOperations[int, int, int]{ clone_item: sumtreecursor_copy_int, clone_summary: sumtreecursor_copy_int, zero: sumtreecursor_zero, add: sumtreecursor_add }
}

fn sumtreecursor_dim() sumtreecursor.Dimension[int, int, int] {
	return sumtreecursor.Dimension[int, int, int]{ zero: sumtreecursor_zero, clone_value: sumtreecursor_copy_int, add: sumtreecursor_add }
}

fn check_sumtreecursor() {
	cx := 0
	table := sumtreecursor_ops()
	tree := sumtreecursor.leaf[int, int, int]([2, 3], [2, 3], &table, &cx)
	shared := tree.clone()
	assert tree.shares_root(&shared)
	mut cursor := sumtreecursor.TreeCursor[int, int, int, int]{ tree: &tree, cx: &cx, ops: sumtreecursor_ops(), dimension: sumtreecursor_dim() }
	cursor.initialize()
	cursor.next()
	item := cursor.item() or { panic('missing') }
	assert *item == 2 && cursor.end() == 2
	cursor.next()
	assert *item == 2 && *cursor.start() == 2
}

// Rank 524: crates/git_ui/src/conflict_view.rs
fn check_gitconflictview() {
	region := gitconflictview.ConflictRegion{ ours_branch_name: 'HEAD'.to_owned(), theirs_branch_name: 'origin'.to_owned() }
	assert gitconflictview.render_conflict_buttons(&region, true).len == 4
	assert gitconflictview.render_conflict_buttons(&region, false).len == 3
	clone := region.clone()
	assert clone.ours_branch_name == region.ours_branch_name
	addon := gitconflictview.ConflictAddon{}
	borrowed := addon.to_any()
	assert borrowed.buffers.len == 0
}

// Rank 527: crates/git_ui/src/unstaged_diff.rs
fn check_gitunstageddiff() {
	workspace := arc.new(gitunstageddiff.WorkspaceIdentity{ id: 1 })
	diff := arc.new(gitunstageddiff.DiffIdentity{ id: 2, focus: 8 })
	view := gitunstageddiff.from_diff(diff.clone(), arc.new(gitunstageddiff.ProjectIdentity{ id: 3 }), &workspace, gitunstageddiff.Subscription{})
	assert view.focus_handle() == 8
	assert diff.strong_count() == 2
	alias := view.render()
	assert alias.get().id == 2
	assert view.focus_handle() == 8
}

// Rank 529: crates/sandbox_linux/src/sandbox_linux.rs
fn linuxsandboxruntime_read(fd &linuxsandboxruntime.OwnedFd) int { return fd.fd }

fn check_linuxsandboxruntime() {
	first, second := linuxsandboxruntime.seqpacket_pair() or { panic(err) }
	assert linuxsandboxruntime_read(&first) >= 0
	assert linuxsandboxruntime_read(&second) >= 0
	assert first.fd != second.fd
}

// Rank 532: crates/onboarding/src/onboarding.rs
fn check_onboardingflow() {
	workspace := arc.new(onboardingflow.WorkspaceIdentity{ id: 1 })
	user := arc.new(onboardingflow.UserStoreIdentity{ id: 2 })
	page := onboardingflow.Onboarding{ workspace: workspace.downgrade(), focus: 3, user_store: user.clone(), settings_subscription: onboardingflow.Subscription{} }
	assert user.strong_count() == 2
	assert page.render(&onboardingbasics.Context{}).page.children.len == 8
	assert page.focus_handle() == 3
}

// Rank 536: crates/extension_host/src/wasm_host/wit/since_v0_6_0.rs
fn check_wasmhostv060() {
	value := wasmhostv060.TcpArguments{ host: 0x7f000001, port: 44 }
	mapped := wasmhostv060.tcp_arguments_to_latest(value)
	assert mapped.host.ipv4[0] == 127
	owner := wasmhostv060.LaunchRequest{ program: 'app'.to_owned() }
	duplicate := owner.clone()
	converted := wasmhostv060.launch_request_to_latest(duplicate)
	assert owner.program == converted.program
}

// Rank 543: crates/askpass/src/askpass.rs
fn check_askpasscore() {
	program := '/usr/bin/zed'.to_owned()
	socket := '/tmp/askpass.sock'.to_owned()
	script := askpasscore.generate_askpass_script(&program, &socket) or { panic(err) }
	assert script.contains('--askpass=')
	assert program.len > 0 && socket.len > 0
}

// Rank 546: crates/sandbox_linux/src/supervisor.rs
fn check_linuxsandboxsupervisor() {
	state := linuxsandboxsupervisor.new_sandbox_state(3, linuxsandboxruntime.WirePolicy{})
	first := state.policy()
	second := state.policy()
	assert first.strong_count() == 3
	assert second.get().fs.len == 0
}

// Rank 557: crates/collab_ui/src/channel_view.rs
fn channelview_check_borrow(hub &channelview.ChannelBufferCollaborationHub) {
	people := hub.collaborators()
	assert (people.get(1) or { panic('missing peer') }).user_id == 8
	indices := hub.user_participant_indices()
	assert indices.get(8) or { 0 } == 2
}

fn check_channelview() {
	state := arc.new(channelview.CollaborationState{
		collaborators:       {
			u64(1): channelview.Collaborator{ user_id: 8, replica_id: 7 }
		}
		participant_indices: {
			u64(8): 2
		}
		names:               {
			u64(8): 'Ada'
		}
	})
	hub := channelview.ChannelBufferCollaborationHub{ state: state.clone() }
	channelview_check_borrow(&hub)
	assert state.strong_count() == 2
	assert hub.user_names() == {
		u64(8): 'Ada'
	}
}

// Rank 564: crates/gpui/src/view.rs
fn gpuiview_release(_ u64) {}

fn check_gpuiview() {
	value := gpuiview.handle(1, gpuiview_release)
	copy := value.clone()
	assert value.id() == copy.id()
	mut view := gpuiview.new_view_element(gpuiview.EmptyView{})
	mut window := gpuiview.Window{}
	mut cx := gpuiview.App{}
	mut layout := view.request_layout(mut window, mut cx)
	mut painted := view.prepaint(none, gpuiview.Bounds{}, mut layout.elements, mut window, mut cx)
	view.paint(none, mut painted, mut window, mut cx)
}

// Rank 572: crates/collab/src/db.rs
fn collabdb_release(_ u64) {}

fn check_collabdb() {
	handle := collabdb.resource_handle(7, collabdb_release)
	other := handle.clone()
	assert handle.id() == other.id()
	transaction := collabdb.transaction_handle(9, collabdb_release)
	assert transaction.owners() == 1
	shared := transaction.clone()
	assert transaction.owners() == 2 && shared.deref().id == 9
}

// Rank 582: crates/gpui/src/executor.rs
struct ExecutorWork['a] {
	value &'a string
}

fn (work &ExecutorWork['a]) run['a]() ! {
	assert *work.value == 'captured'
}

fn (_ &ExecutorWork['a]) cancel['a]() {}

fn check_gpuiexecutor() {
	anchor := gpuiexecutor.ScopeAnchor{}
	value := 'captured'.clone()
	payload := ExecutorWork{&value}
	job := gpuiexecutor.ScopedJob{ work: payload, anchor: &anchor }
	job.work.run() or { panic(err) }
	job.work.run() or { panic(err) }
	assert value == 'captured'
	future := gpuiexecutor.empty_future()
	assert future.value.resource.strong_count() == 1
}

fn main() {
	check_onboardingbasics()
	check_agentregistryui()
	check_projecttoolchainstore()
	check_languagemodelapi()
	check_predictioncontextcore()
	check_threadeddispatcher()
	check_gitcommitmodal()
	check_rpcprotoclient()
	check_sumtreecursor()
	check_gitconflictview()
	check_gitunstageddiff()
	check_linuxsandboxruntime()
	check_onboardingflow()
	check_wasmhostv060()
	check_askpasscore()
	check_linuxsandboxsupervisor()
	check_channelview()
	check_gpuiview()
	check_collabdb()
	check_gpuiexecutor()
	println('Twenty selected ownership ports: combined checks passed')
}
