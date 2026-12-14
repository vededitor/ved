// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module zedbootstrap

import sync.arc

#include "@VMODROOT/modules/application/zedbootstrap/fixture.h"

fn C.zb_reset(int)
fn C.zb_mode() int
fn C.zb_record(int, &char, &char, int, u64)
fn C.zb_count(int) int
fn C.zb_hit(int)
fn C.zb_flag(int) int
fn C.zb_number(int) u64
fn C.zb_find(&char) int
fn C.zb_pending(int)
fn C.zb_pending_op() int
fn C.zb_ready(int)
fn C.zb_is_ready() int
fn C.zb_time(u64)
fn C.zb_now() u64

fn native_close(resource &Resource) { C.zb_hit(int(resource.id)) }

fn native_cancel(_ &Resource) { C.zb_hit(1001) }

fn native_clock(_ &Resource) u64 { return C.zb_now() }

fn native_detach(_ &Resource, _ &NativeLease) ! { C.zb_hit(1002) }

fn fake_owner(id u64) arc.Arc[Resource] {
	return native_resource(id, 'fixture'.to_owned(), native_close)
}

fn fake_backend() arc.Arc[Backend] {
	return arc.new(Backend{ resource: fake_owner(1000), start: native_start, poll: native_poll, now_ms: native_clock, detach: native_detach })
}

fn native_poll(_ &Resource, task &NativeLease) !Reply {
	C.zb_hit(1003)
	if C.zb_is_ready() == 0 { return Reply{ ready: false } }
	if task.resource.get().id == u64(2000 + int(Operation.cli_next)) {
		return Reply{ present: true, cli: CliRequest{ paths: ['/a'.to_owned()] } }
	}
	return Reply{ text: 'ready-id'.to_owned(), present: true }
}

fn native_start(_ &Resource, c &Call) !Dispatch {
	C.zb_record(int(c.op), c.text.str, c.other.str, int(c.flag), c.number)
	if C.zb_pending_op() == int(c.op) {
		return Dispatch{ tasks: [NativeLease{ resource: fake_owner(u64(2000 + int(c.op))), cancel: native_cancel }] }
	}
	mode := C.zb_mode()
	mut reply := Reply{}
	match c.op {
		.sandbox_launcher { reply = Reply{ flag: mode == 10 } }
		.parse_args { reply = Reply{ args: c.job.args.clone() } }
		.single_instance, .has_app_state { reply = Reply{ flag: true } }
		.current_settings, .current_session {
			reply = Reply{ settings: Settings{ current_session_id: 'current'.to_owned(), last_session_id: Text{ present: true, value: 'previous'.to_owned() }, theme_name: 'One'.to_owned(), keymap_name: 'Default'.to_owned(), ui_font: Font{ family: 'UI'.to_owned() }, buffer_font: Font{ family: 'Mono'.to_owned() } } }
		}
		.app_version {
			reply = Reply{ version: Version{ display: '1.2.3'.to_owned(), major: 1, minor: 2, patch: 3 } }
		}
		.uuid { reply = Reply{ text: 'new-id'.to_owned() } }
		.read_kvp {
			if mode == 2 && c.text == 'device_id' {
				reply = Reply{ present: true, text: 'legacy-id'.to_owned() }
			} else if mode == 12 && c.text == 'system_id' {
				reply = Reply{ present: true, text: 'existing-id'.to_owned() }
			} else if mode == 13 {
				reply = Reply{ failure: 'read failed'.to_owned() }
			}
		}
		.credentials { reply = Reply{ flag: mode == 1 } }
		.canonicalize {
			if c.text.starts_with('/canonical') {
				reply = Reply{ text: c.text.clone() }
			} else if c.text == 'crates/grammars/src' {
				reply = Reply{ text: '/grammars'.to_owned() }
			} else {
				reply = Reply{ failure: 'missing'.to_owned() }
			}
		}
		.sanitize_path, .repository_identity, .normalize_path_list {
			reply = Reply{ text: c.text.clone(), strings: c.strings.clone() }
		}
		.derive_paths { reply = Reply{ strings: c.strings.clone() } }
		.path_contains {
			reply = Reply{ flag: c.text == c.other || c.text.starts_with(c.other.trim_right('/') + '/') }
		}
		.is_directory {
			reply = Reply{ flag: c.text.ends_with('/dir') || c.text == '/grammars/sub' }
		}
		.discover_repository {
			if c.text.starts_with('/repo/') {
				reply = Reply{ present: true, text: '/repo/.git'.to_owned() }
			}
		}
		.parse_zed_link { reply = Reply{ present: c.text.starts_with('https://zed.dev/') } }
		.parse_open_request {
			reply = Reply{ request: OpenRequest{ open_paths: c.raw.urls.clone(), diff_paths: c.raw.diff_paths.clone(), behavior: c.raw.behavior, dev_container: c.raw.dev_container } }
		}
		.last_workspace {
			if mode in [3, 5, 6] {
				reply = Reply{
					present: true
					saved:   [SavedWorkspace{
						workspace_id: 7
						paths:        ['/saved'.to_owned()]
						location:     Remote{
							kind: if mode == 6 {
								.ssh
							} else {
								.local
							}
						}
					}]
				}
			}
		}
		.workspace_locations {
			reply = Reply{
				present: true
				saved:   [SavedWorkspace{ workspace_id: 1 }, SavedWorkspace{ workspace_id: 2 }]
			}
		}
		.serialized_workspaces { reply = Reply{ saved: c.saved_list.clone() } }
		.restore_multiworkspace {
			if mode == 5 { reply = Reply{ failure: 'restore failed'.to_owned() } }
		}
		.all_windows { reply = Reply{ windows: []Window{} } }
		.active_window { reply = Reply{ present: false } }
		.active_or_new_workspace, .open_paths, .open_remote, .open_saved {
			reply = Reply{ window: Window{ resource: fake_owner(1100), multi_workspace: true, active: mode != 14 }, resources: [fake_owner(1101)] }
		}
		.focus_agent_panel { reply = Reply{ present: mode != 15 } }
		.active_repository { reply = Reply{ present: mode != 16, resources: [fake_owner(1102)] } }
		.window_active { reply = Reply{ flag: true } }
		.language_for_name, .lsp_store, .create_buffer {
			reply = Reply{ resources: [fake_owner(1103)] }
		}
		.schema_request { reply = Reply{ text: '{"type":"object"}'.to_owned() } }
		.pretty_json { reply = Reply{ text: '{\n  "type": "object"\n}'.to_owned() } }
		.connect {
			if mode == 17 { reply = Reply{ failure: 'offline'.to_owned() } }
		}
		.asset_list {
			reply = Reply{
				strings: ['fonts/a.ttf'.to_owned(), 'fonts/b.txt'.to_owned(), 'fonts/c.ttf'.to_owned()]
			}
		}
		.asset_load { reply = Reply{ present: true, bytes: [u8(1), 2, 3] } }
		.add_fonts {
			assert c.bytes.len == 2
		}
		.prewarm_fonts {}
		.schedule_native {
			if c.target == .prewarm_fonts {
				assert c.fonts.len == 9
				assert c.fonts[8].weight == 700 && c.fonts[8].italic
			}
		}
		.metadata {
			reply = Reply{ present: true, flag: c.text.ends_with('themes') || c.text.ends_with('/dir') }
		}
		.read_directory {
			reply = Reply{
				entries: if c.text == '/grammars' {
					[DirectoryEntry{ path: '/grammars/sub'.to_owned() },
						DirectoryEntry{ path: '/grammars/file.scm'.to_owned() }]
				} else {
					[DirectoryEntry{ failure: 'entry failure'.to_owned() },
						DirectoryEntry{ path: 'bad.json'.to_owned() },
						DirectoryEntry{ path: 'good.json'.to_owned() }]
				}
			}
		}
		.load_bytes {
			reply = if c.text == 'bad.json' {
				Reply{ failure: 'load failure'.to_owned() }
			} else {
				Reply{ bytes: [u8(123), 125] }
			}
		}
		.begin_watch, .observe_workspace, .listener_new, .first_window_subscription, .spawn_shared {
			reply = Reply{ resources: [fake_owner(1104)] }
		}
		.next_watch {
			reply = Reply{
				present: C.zb_count(int(Operation.next_watch)) <= 2
				strings: if mode == 18 {
					['file.scm'.to_owned()]
				} else {
					['good.json'.to_owned(), 'folder/dir'.to_owned()]
				}
			}
		}
		.expand_tilde { reply = Reply{ text: c.text.replace('~', '/home/user') } }
		.path_parent { reply = Reply{ present: true, text: c.text.all_before_last('/') } }
		.path_join { reply = Reply{ text: c.text + '/' + c.other } }
		.local_task {
			mut nested := new_task(c.job.clone(), fake_backend())
			defer { nested.drop() }
			completed := nested.poll()!
			assert completed.ready
			reply = Reply{ id: completed.outcome.id.clone(), project: completed.outcome.project.clone(), saved: completed.outcome.workspaces.clone(), window: completed.outcome.window.clone() }
		}
		else {}
	}
	return Dispatch{ ready: true, reply: reply }
}

fn run_request(request OpenRequest) {
	mut r := runner(fake_backend(), Number{})
	defer { r.drop() }
	handle_open_request(mut r, &request, &Environment{}, &Settings{}) or { panic(err) }
}

fn test_requested_path_policy_and_cli_modes() {
	assert !requested_paths_of_request(&OpenRequest{}).present
	request := OpenRequest{ open_paths: ['/a'.to_owned()] }
	selected := requested_paths_of_request(&request)
	assert selected.present && selected.value.reuses_windows
	assert !requested_paths_of_request(&OpenRequest{ open_paths: ['/a'.to_owned()], dev_container: true }).value.reuses_windows
	assert !requested_paths_of_request(&OpenRequest{ open_paths: ['/a'.to_owned()], remote: Remote{ kind: .ssh } }).present
	C.zb_reset(0)
	mut r := runner(fake_backend(), Number{})
	defer { r.drop() }
	cli := requested_paths_of_cli_request(mut r, &CliRequest{ paths: ['/a'.to_owned()], wait: true }) or { panic(err) }
	assert !cli.present
	diff := requested_paths_of_cli_request(mut r, &CliRequest{ diff_paths: [DiffPair{ old_path: 'a'.to_owned(), new_path: 'b'.to_owned() }], cwd: Text{ present: true, value: '/cwd'.to_owned() } }) or { panic(err) }
	assert diff.value.paths == ['/cwd'] && !diff.value.reuses_windows
	modified := requested_paths_of_cli_request(mut r, &CliRequest{ paths: ['/a'.to_owned()], env_present: true }) or { panic(err) }
	assert !modified.value.reuses_windows
	mut startup := StartupRequest{ cli: true, cli_request: CliRequest{} }
	startup.open_in_new_window()
	assert startup.cli_request.behavior == .always_new
}

fn test_path_resolution_root_filter_and_project_matching() {
	C.zb_reset(0)
	mut r := runner(fake_backend(), Number{})
	defer { r.drop() }
	roots := outermost_paths(mut r, &['/repo'.to_owned(), '/repo/a'.to_owned(),
		'/repository'.to_owned()]) or { panic(err) }
	assert roots == ['/repo', '/repository']
	project := new_requested_project(mut r, &RequestedPaths{ paths: ['/repo/a'.to_owned()], reuses_windows: true }) or { panic(err) }
	assert project.joins_restored_windows && project.repositories == ['/repo/.git']
	assert project.opens(mut r, &['/repo/b'.to_owned()]) or { panic(err) }
	assert !(project.opens(mut r, &[]string{}) or { panic(err) })
	kept := project.window_to_restore(mut r, &SavedWorkspace{
		paths:  ['/other'.to_owned()]
		groups: [
			ProjectGroup{ roots: ['/repo/c'.to_owned()] },
			ProjectGroup{ roots: ['/remote'.to_owned()], remote: Remote{ kind: .ssh } },
		]
	}) or { panic(err) }
	assert kept.present && kept.value.groups.len == 1 && kept.value.groups[0].remote.kind == .ssh
}

fn test_identifier_migration_and_authentication() {
	C.zb_reset(2)
	mut r := runner(fake_backend(), Number{})
	defer { r.drop() }
	id := installation_id(mut r) or { panic(err) }
	assert !id.is_new && id.to_string() == 'legacy-id'
	assert C.zb_count(int(Operation.write_kvp)) == 1 && C.zb_count(int(Operation.delete_kvp)) == 1
	C.zb_reset(0)
	mut auth := runner(fake_backend(), Number{})
	defer { auth.drop() }
	authenticate(mut auth, &Environment{ stdout_terminal: true, impersonate_login: true }) or { panic(err) }
	assert C.zb_count(int(Operation.credentials)) == 0 && C.zb_flag(int(Operation.sign_in)) == 0
	C.zb_reset(1)
	mut normal := runner(fake_backend(), Number{})
	defer { normal.drop() }
	authenticate(mut normal, &Environment{ stdout_terminal: true, force_cli_present: true }) or { panic(err) }
	assert C.zb_count(int(Operation.credentials)) == 1 && C.zb_flag(int(Operation.sign_in)) == 1
}

fn test_url_order_and_font_assets() {
	C.zb_reset(0)
	mut r := runner(fake_backend(), Number{})
	defer { r.drop() }
	assert (parse_url_arg(mut r, '/canonical/a'.to_owned()) or { panic(err) }) == 'file:///canonical/a'
	assert (parse_url_arg(mut r, 'ssh://host/a'.to_owned()) or { panic(err) }) == 'ssh://host/a'
	assert (parse_url_arg(mut r, 'https://zed.dev/channel'.to_owned()) or { panic(err) }) == 'https://zed.dev/channel'
	assert (parse_url_arg(mut r, 'relative:2:3'.to_owned()) or { panic(err) }) == 'file://relative:2:3'
	load_embedded_fonts(mut r) or { panic(err) }
	assert C.zb_count(int(Operation.asset_load)) == 2
	prewarm_fonts(mut r, &Settings{ ui_font: Font{ family: 'UI'.to_owned() }, buffer_font: Font{ family: 'Mono'.to_owned() } }) or { panic(err) }
}

fn test_session_restore_order_and_fallbacks() {
	C.zb_reset(3)
	mut r := runner(fake_backend(), Number{})
	defer { r.drop() }
	fallback := restorable_workspace_locations(mut r, &Settings{ restore: .last_session }) or { panic(err) }
	assert fallback.present && fallback.values[0].workspace_id == 7 && !fallback.values[0].window_id.present
	ordered := restorable_workspace_locations(mut r, &Settings{
		restore:              .last_session
		last_session_id:      Text{ present: true, value: 'old'.to_owned() }
		window_stack_present: true
		last_window_stack:    [
			u64(1),
			2,
		]
	}) or { panic(err) }
	assert ordered.values[0].workspace_id == 2 && ordered.values[1].workspace_id == 1
	C.zb_reset(5)
	mut failed := runner(fake_backend(), Number{})
	defer { failed.drop() }
	restore_or_create_workspace(mut failed, &Environment{}, &Settings{ restore: .last_workspace }) or { panic(err) }
	assert C.zb_count(int(Operation.open_new)) >= 1 && C.zb_count(int(Operation.onboarding)) == 0
	C.zb_reset(6)
	mut remote := runner(fake_backend(), Number{})
	defer { remote.drop() }
	restore_or_create_workspace(mut remote, &Environment{}, &Settings{ restore: .last_workspace }) or { panic(err) }
	assert C.zb_count(int(Operation.open_remote)) == 1 && C.zb_flag(int(Operation.open_remote)) == 1 && C.zb_count(int(Operation.open_new)) == 1
	assert restore_errors_message(1) == 'Failed to restore 1 workspace. Check logs for details.'
}

fn test_themes_watch_cycles_and_language_subdirectories() {
	C.zb_reset(0)
	mut load := runner(fake_backend(), Number{})
	defer { load.drop() }
	load_user_themes_in_background(mut load, &Environment{ paths: Paths{ themes: '/themes'.to_owned() } }) or { panic(err) }
	assert C.zb_count(int(Operation.load_theme)) == 1 && C.zb_count(int(Operation.reload_theme)) == 1
	C.zb_reset(0)
	mut watcher := new_task(JobSpec{ kind: .watch_themes, environment: Environment{ paths: Paths{ themes: '/themes'.to_owned() } } }, fake_backend())
	defer { watcher.drop() }
	assert !(watcher.poll() or { panic(err) }).ready
	assert !(watcher.poll() or { panic(err) }).ready
	assert (watcher.poll() or { panic(err) }).ready
	assert C.zb_count(int(Operation.begin_watch)) == 1 && C.zb_count(int(Operation.reload_theme)) == 2
	C.zb_reset(18)
	mut languages := new_task(JobSpec{ kind: .watch_languages }, fake_backend())
	defer { languages.drop() }
	assert !(languages.poll() or { panic(err) }).ready
	assert C.zb_count(int(Operation.add_watch)) == 1 && C.zb_count(int(Operation.reload_languages)) == 1
}

fn test_open_request_branches_and_order() {
	C.zb_reset(0)
	run_request(OpenRequest{ kind: .builtin_json_schema, text: 'settings'.to_owned() })
	assert C.zb_count(int(Operation.buffer_insert)) == 2 && C.zb_count(int(Operation.add_readonly_editor)) == 1
	assert C.zb_find(c'zed://schemas/settings') >= 0
	C.zb_reset(15)
	run_request(OpenRequest{ kind: .agent_panel, text: 'external prompt'.to_owned() })
	assert C.zb_count(int(Operation.log_warning)) == 1 && C.zb_count(int(Operation.new_agent_thread)) == 0
	C.zb_reset(14)
	run_request(OpenRequest{ kind: .git_clone, text: 'https://example.test/repo'.to_owned() })
	assert C.zb_count(int(Operation.observe_workspace)) == 1 && C.zb_count(int(Operation.unsubscribe)) == 1 && C.zb_count(int(Operation.clone_and_open)) == 1
	C.zb_reset(17)
	run_request(OpenRequest{ open_paths: ['/a'.to_owned()], join_channel: Number{ present: true, value: 2 }, channel_notes: [ChannelNote{ channel_id: 3 }] })
	assert C.zb_count(int(Operation.open_paths)) == 1 && C.zb_count(int(Operation.join_channel)) == 1 && C.zb_count(int(Operation.channel_open)) == 1
}

fn test_main_short_circuits_and_full_initialization_order() {
	C.zb_reset(10)
	mut sandbox := new_task(JobSpec{ kind: .main }, fake_backend())
	defer { sandbox.drop() }
	assert (sandbox.poll() or { panic(err) }).outcome.exited
	assert C.zb_count(int(Operation.parse_args)) == 0
	C.zb_reset(0)
	mut printenv := new_task(JobSpec{ kind: .main, args: Args{ printenv: true, dump_all_actions: true } }, fake_backend())
	defer { printenv.drop() }
	assert (printenv.poll() or { panic(err) }).outcome.exited
	assert C.zb_count(int(Operation.print_environment)) == 1 && C.zb_count(int(Operation.action_list)) == 0
	C.zb_reset(0)
	mut main_task := new_task(JobSpec{ kind: .main, environment: Environment{ platform: .linux, available_parallelism: 5, version: '1.2.3'.to_owned(), paths: Paths{ themes: '/themes'.to_owned() } } }, fake_backend())
	defer { main_task.drop() }
	output := main_task.poll() or { panic(err) }
	assert output.ready && output.outcome.application_started
	assert C.zb_number(int(Operation.thread_pool)) == 3
	assert C.zb_find(c'extension_host::init') < C.zb_find(c'editor::init')
	assert C.zb_find(c'editor::init') < C.zb_find(c'workspace::init')
	assert C.zb_find(c'App First Opened') >= 0
	assert C.zb_count(int(Operation.spawn_shared)) == 1 && C.zb_count(int(Operation.first_window_subscription)) == 1
}

fn test_observer_settings_and_node_options() {
	C.zb_reset(0)
	mut r := runner(fake_backend(), Number{})
	defer { r.drop() }
	node_settings_changed(mut r, &Settings{ node_ignore_system_version: true, node_path: Text{ present: true, value: '~/bin/node'.to_owned() } }) or { panic(err) }
	assert C.zb_count(int(Operation.path_join)) == 1 && C.zb_count(int(Operation.node_options)) == 1
	settings_changed(mut r, &Settings{ current_server_url: 'old'.to_owned(), server_url: 'new'.to_owned(), client_connected: true, rendering: .grayscale }) or { panic(err) }
	assert C.zb_count(int(Operation.reconnect)) == 1 && C.zb_number(int(Operation.set_text_mode)) == u64(TextRenderingMode.grayscale)
}

fn test_deadline_priority_and_cli_receiver_cancellation() {
	C.zb_reset(0)
	C.zb_pending(int(Operation.uuid))
	C.zb_time(5000)
	C.zb_ready(1)
	mut r := runner(fake_backend(), Number{})
	defer { r.drop() }
	ready := r.race(Call{ op: .uuid }, Number{ present: true, value: 5000 }) or { panic(err) }
	assert !ready.timed_out && ready.text == 'ready-id'
	assert C.zb_count(1001) == 0
	C.zb_reset(0)
	C.zb_pending(int(Operation.cli_next))
	mut task := new_task(JobSpec{ kind: .startup_request, request: OpenRequest{ kind: .cli_connection, connection: [fake_owner(1120)] } }, fake_backend())
	defer { task.drop() }
	assert !(task.poll() or { panic(err) }).ready
	C.zb_time(5000)
	assert (task.poll() or { panic(err) }).ready
	assert C.zb_count(int(Operation.cli_next)) == 1 && C.zb_count(1001) == 1 && C.zb_count(int(Operation.schedule_native)) == 1
}

fn test_completed_and_cancelled_tasks_release_native_owners() {
	C.zb_reset(0)
	C.zb_pending(int(Operation.uuid))
	mut backend := fake_backend()
	mut cancelled := new_task(JobSpec{ kind: .system_id }, backend.clone())
	assert !(cancelled.poll() or { panic(err) }).ready
	cancelled.drop()
	assert backend.strong_count() == 1 && C.zb_count(1001) == 1 && C.zb_count(2000 + int(Operation.uuid)) == 1
	backend.drop()
	assert C.zb_count(1000) == 1
	C.zb_reset(0)
	C.zb_pending(int(Operation.uuid))
	mut owner := fake_backend()
	mut completed := new_task(JobSpec{ kind: .system_id }, owner.clone())
	assert !(completed.poll() or { panic(err) }).ready
	C.zb_ready(1)
	result := completed.poll() or { panic(err) }
	assert result.ready
	completed.drop()
	assert result.outcome.id.value == 'ready-id' && result.outcome.id.is_new
	assert owner.strong_count() == 1 && C.zb_count(1001) == 0 && C.zb_count(2000 + int(Operation.uuid)) == 1
	owner.drop()
	assert C.zb_count(1000) == 1
}

fn test_weak_workspace_lsp_store_retention_and_expiry() {
	C.zb_reset(0)
	mut entity := arc.new(WorkspaceEntity{ resource: fake_owner(1121), lsp_store: fake_owner(1122) })
	mut weak := entity.downgrade()
	stores := retained_lsp_stores(&[weak.clone()])
	assert stores.len == 1
	entity.drop()
	assert C.zb_count(1121) == 1 && C.zb_count(1122) == 0
	assert retained_lsp_stores(&[weak.clone()]).len == 0
	drop_owned(stores)
	weak.drop()
	assert C.zb_count(1122) == 1
}

fn test_unconnected_backend_reports_unavailable_operation() {
	mut task := new_task(JobSpec{ kind: .system_id }, arc.new(Backend{}))
	defer { task.drop() }
	if _ := task.poll() {
		assert false
	} else {
		assert err.msg().contains('zedbootstrap: connect native uuid')
	}
}

fn test_native_window_and_reply_resources_release_after_open() {
	C.zb_reset(0)
	run_request(OpenRequest{ kind: .extension, text: 'test.extension'.to_owned() })
	assert C.zb_count(1000) == 1
	assert C.zb_count(int(Operation.active_or_new_workspace)) == 1
	assert C.zb_count(1100) == 1
	assert C.zb_count(1101) == 1
}
