// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership -enable-globals
module visualtestrunner

import math
import os

struct Trace implements IClone {
	op           Operation
	target       u64
	other        u64
	text         string
	path         string
	milliseconds int
	x            f32
	y            f32
	flag         bool
}

struct MockState {
mut:
	weak               map[u64]u64
	next               u64 = 100
	refs               map[u64]int
	releases           int
	host_releases      int
	cancelled          int
	task_releases      int
	trace              []Trace
	pending            map[u64]Request
	worktrees          map[u64][]u64
	worktree_paths     map[u64]string
	workspace_projects map[u64]u64
	root_workspaces    map[u64][]u64
	window_roots       map[u64]u64
	windows            []u64
	settings           []u64
	editors            map[u64]u64
	thread_id          u64
	view_id            u64
	events             int
	content_kind       ContentKind
	fail_wait          bool
	fail_capture       bool
	fail_remove        bool
	mismatch           bool
	allow_count        int
	forbid_count       int
	captured           int
	saved              []string
	views              []RenderView
	threads            []SavedThread
	prompt_title       string
}

__global (
	mock           MockState
	queued_prompts = []PromptAction{}
)

fn reset_mock() {
	queued_prompts.clear()
	mock.next = 100
	mock.refs.clear()
	mock.weak.clear()
	mock.releases = 0
	mock.host_releases = 0
	mock.cancelled = 0
	mock.task_releases = 0
	mock.trace.clear()
	mock.pending.clear()
	mock.worktrees.clear()
	mock.worktree_paths.clear()
	mock.workspace_projects.clear()
	mock.root_workspaces.clear()
	mock.window_roots.clear()
	mock.windows.clear()
	mock.settings.clear()
	mock.editors.clear()
	mock.thread_id = 0
	mock.view_id = 0
	mock.events = 0
	mock.content_kind = .content
	mock.fail_wait = false
	mock.fail_capture = false
	mock.fail_remove = false
	mock.mismatch = false
	mock.allow_count = 0
	mock.forbid_count = 0
	mock.captured = 0
	mock.saved.clear()
	mock.views.clear()
	mock.threads.clear()
	mock.prompt_title = ''
}

fn allocate() u64 {
	mock.next++
	mock.refs[mock.next] = 1
	return mock.next
}

fn mock_retain(_ u64, _ ResourceKind, id u64) ! {
	assert mock.refs[id] > 0
	mock.refs[id]++
}

fn mock_release(_ u64, kind ResourceKind, id u64) {
	if id == 0 {
		eprintln(mock.trace[if mock.trace.len > 8 { mock.trace.len - 8 } else { 0 }..].str())
		panic('zero native id release for ${kind}')
	}
	assert mock.refs[id] > 0, 'duplicate native release ${id}'
	mock.refs[id]--
	mock.releases++
}

fn mock_host_release(_ u64) { mock.host_releases++ }

fn mock_cancel(_ u64, _ u64) { mock.cancelled++ }

fn mock_release_task(_ u64, ticket u64) {
	mock.pending.delete(ticket)
	mock.task_releases++
}

fn mock_start(_ u64, req &Request) !u64 {
	id := allocate()
	mock.pending[id] = Request{ op: req.op, target: req.target, other: req.other, path: req.path.clone(), strings: req.strings.clone(), thread: req.thread.clone() }
	return id
}

fn mock_wait(_ u64, ticket u64) !Reply {
	if mock.fail_wait { return error('executor failed') }
	req := mock.pending[ticket] or { return error('missing test ticket') }
	match req.op {
		.find_or_create_worktree {
			id := allocate()
			mock.refs[id]++ // Native project and returned Entity each own a ref.
			mut trees := mock.worktrees[req.target].clone()
			trees << id
			mock.worktrees[req.target] = trees
			mock.worktree_paths[id] = req.path.clone()
			return Reply{ id: id }
		}
		.save_thread {
			mock.threads << req.thread.clone()
			return Reply{}
		}
		.send_message {
			if queued_prompts.len > 0 { execute_queued_prompt(req.target)! }
			return Reply{}
		}
		else { return Reply{ id: allocate() } }
	}
}

fn execute_queued_prompt(target u64) ! {
	action := queued_prompts.pop()
	handle := retain_handle(&action.host, .thread, target)!
	action.run(&handle)!
}

fn mock_open(_ u64, req OpenWindow) !u64 {
	id := allocate()
	assert !req.show && !req.focus
	root := req.build_root(id)!
	mock_retain(0, .workspace, root.id())!
	mock.window_roots[id] = root.id()
	mock.windows << id
	return id
}

fn mock_install(_ u64, _ u64, action PromptAction) ! {
	mock.prompt_title = action.tool_call.title.clone()
	queued_prompts << action
}

fn mock_image() Image {
	return Image{ width: 1, height: 1, pixels: [[u8(20), 30, 40, 255]!] }
}

fn mock_perform(_ u64, req &Request) !Reply {
	mock.trace << Trace{ op: req.op, target: req.target, other: req.other, text: req.text.clone(), path: req.path.clone(), milliseconds: req.milliseconds, x: req.x, y: req.y, flag: req.flag }
	match req.op {
		.window_workspace { return Reply{ id: mock.window_roots[req.target] } }
		.new_view {
			mock.views << req.view.clone()
			return Reply{ id: allocate() }
		}
		.new_real_fs, .new_languages, .new_fake_clock, .new_fake_http_404, .new_client,
		.new_session, .new_user_store, .new_workspace_store, .new_project, .load_prompt_builder,
		.new_sidebar, .new_action_log, .new_read_file_tool, .new_stub_connection {
			return Reply{ id: allocate() }
		}
		.new_workspace {
			id := allocate()
			mock.workspace_projects[id] = req.target
			return Reply{ id: id }
		}
		.new_multi_workspace {
			id := allocate()
			mock.root_workspaces[id] = [req.target]
			return Reply{ id: id }
		}
		.activate_workspace {
			root := mock.window_roots[req.target] or { req.target }
			mut workspaces := mock.root_workspaces[root].clone()
			if req.other !in workspaces { workspaces << req.other }
			mock.root_workspaces[root] = workspaces
			return Reply{}
		}
		.window_workspaces {
			root := mock.window_roots[req.target] or { req.target }
			if root in mock.root_workspaces {
				return Reply{ ids: mock.root_workspaces[root].clone() }
			}
			return Reply{ ids: [root] }
		}
		.workspace_project { return Reply{ id: mock.workspace_projects[req.target] } }
		.worktrees { return Reply{ ids: mock.worktrees[req.target].clone() } }
		.worktree_visible { return Reply{ found: true } }
		.worktree_path { return Reply{ text: mock.worktree_paths[req.target].clone() } }
		.worktree_root_name { return Reply{ text: 'project' } }
		.remove_worktree {
			mut trees := mock.worktrees[req.target].clone()
			idx := trees.index(req.other)
			if idx >= 0 {
				trees.delete(idx)
				mock_release(0, .worktree, req.other)
			}
			mock.worktrees[req.target] = trees
			return Reply{}
		}
		.remove_window {
			if mock.fail_remove { return error('close failed') }
			idx := mock.windows.index(req.target)
			if idx >= 0 { mock.windows.delete(idx) }
			return Reply{}
		}
		.capture_screenshot {
			mock.captured++
			if mock.fail_capture { return error('capture failed') }
			return Reply{ image: mock_image() }
		}
		.save_image {
			mock.saved << req.path.clone()
			os.write_file(req.path, 'fake PNG codec')!
			return Reply{}
		}
		.load_image {
			if mock.mismatch {
				return Reply{ image: Image{ width: 1, height: 1, pixels: [[u8(0), 0, 0, 0]!] } }
			}
			return Reply{ image: mock_image() }
		}
		.windows { return Reply{ ids: mock.windows.clone() } }
		.dispatch_open_settings {
			id := allocate()
			mock.windows << id
			mock.settings << id
			return Reply{}
		}
		.window_is_settings { return Reply{ id: req.target, found: req.target in mock.settings } }
		.workspace_editors {
			if req.target !in mock.editors { mock.editors[req.target] = allocate() }
			return Reply{ ids: [mock.editors[req.target]] }
		}
		.diff_review_prompt_editor { return Reply{ found: true, id: req.target } }
		.new_read_file_stream { return Reply{ id: allocate(), ids: [allocate()] } }
		.try_receive_tool_event {
			mock.events++
			if mock.events > 1 { return Reply{} }
			return Reply{
				found: true
				event: ToolEvent{
					ok:                  true
					v2_tool_call_update: true
					content:             [ToolContent{ kind: mock.content_kind, encoded: '{"type":"image","data":"fixture"}' }]
					locations:           [ToolLocation{ path: 'project/test-image.png' }]
				}
			}
		}
		.active_thread_view {
			if mock.view_id == 0 { mock.view_id = allocate() }
			return Reply{ found: true, id: mock.view_id }
		}
		.active_thread {
			if mock.thread_id == 0 { mock.thread_id = allocate() }
			return Reply{ found: true, id: mock.thread_id }
		}
		.thread_tool_call_ids { return Reply{ strings: ['read_file'] } }
		.allow_parking {
			mock.allow_count++
			return Reply{}
		}
		.forbid_parking {
			mock.forbid_count++
			return Reply{}
		}
		else { return Reply{} }
	}
}

fn mock_api() NativeApi {
	return NativeApi{
		open_external_thread: mock_open_external
		downgrade:            mock_downgrade
		upgrade:              mock_upgrade
		release_weak:         mock_release_weak
		perform:              mock_perform
		open_window:          mock_open
		install_prompt:       mock_install
		start:                mock_start
		wait:                 mock_wait
		retain:               mock_retain
		release:              mock_release
		cancel_task:          mock_cancel
		release_task:         mock_release_task
		release_context:      mock_host_release
	}
}

fn make_test_context(directory &string) Context {
	return new_context(new_host(0, mock_api()), os.join_path(*directory, 'output'), os.join_path(*directory, 'crates', 'zed'), [
		u8(1),
		2,
		3,
	])
}

fn test_pixels_include_alpha_and_allow_exact_tolerance() {
	a := [u8(10), 20, 30, 255]!
	b := [u8(12), 18, 32, 253]!
	c := [u8(10), 20, 30, 252]!
	assert pixels_are_similar(&a, &b)
	assert !pixels_are_similar(&a, &c)
}

fn test_image_extent_transparency_diff_colors_and_empty_nan() {
	a := Image{ width: 2, height: 1, pixels: [[u8(10), 20, 30, 255]!, [u8(0), 0, 0, 0]!] }
	b := Image{ width: 1, height: 1, pixels: [[u8(12), 20, 30, 255]!] }
	comparison := compare_images(&a, &b)
	assert comparison.match_percentage == 1
	assert comparison.total_pixels == 2 && comparison.diff_pixel_count == 0
	assert comparison.diff_image.pixels[1] == [u8(0), 255, 0, 64]!
	assert a.pixels.len == 2 && b.pixels.len == 1 // borrowed, not consumed
	c := Image{ width: 1, height: 1, pixels: [[u8(13), 20, 30, 255]!] }
	different := compare_images(&a, &c)
	assert different.diff_pixel_count == 1
	assert different.diff_image.pixels[0] == [u8(255), 0, 0, 255]!
	empty := Image{}
	nothing := compare_images(&empty, &empty)
	assert math.is_nan(nothing.match_percentage)
}

fn test_baseline_lexical_parent_paths() {
	name := 'sample'
	for pair in [['/repo/crates/zed', '/repo'], ['/repo/crates/zed/', '/repo'], ['crates/zed',
		''], ['zed', '.'], ['.', '.'], ['/', '.'], ['repo/./crates/zed', 'repo'], ['foo/./bar',
		'']] {
		manifest := pair[0].clone()
		assert get_baseline_path(&name, &manifest) == os.join_path(pair[1], baseline_dir, 'sample.png')
	}
}

fn exercise_resource_owners() {
	host := new_host(0, mock_api())
	id := allocate()
	handle := adopt_handle(&host, .project, id)
	other := handle.clone()
	assert handle.strong_count() == 2
	weak := handle.downgrade() or { panic(err) }
	upgraded := weak.upgrade() or { panic('missing live owner') }
	assert upgraded.id() == id
	assert other.id() == id
}

fn test_shared_handles_release_once_and_keep_native_context_alive() {
	reset_mock()
	exercise_resource_owners()
	assert mock.releases == 2
	assert mock.host_releases == 1
}

fn abandoned_task() {
	host := new_host(0, mock_api())
	task := start_task(&host, Request{ op: .send_message, text: 'owned capture'.to_owned() }) or { panic(err) }
	assert task.id > 0
}

fn failed_task() {
	host := new_host(0, mock_api())
	mut task := start_task(&host, Request{ op: .send_message }) or { panic(err) }
	task.wait() or {
		assert err.msg() == 'executor failed'
		return
	}
	assert false
}

fn test_tasks_cancel_only_unfinished_work_and_release_on_error() {
	reset_mock()
	abandoned_task()
	assert mock.cancelled == 1 && mock.task_releases == 1
	mock.fail_wait = true
	failed_task()
	assert mock.cancelled == 1 && mock.task_releases == 2
}

fn test_baseline_update_compare_failure_and_capture_error_order() {
	reset_mock()
	directory := temporary_directory() or { panic(err) }
	cx := make_test_context(&directory)
	window := adopt_handle(&cx.host, .window, allocate())
	name := 'comparison'
	if _ := run_visual_test(&name, &window, &cx, false) {
		assert false
	} else {
		assert err.msg().contains('Baseline not found:')
	}
	assert mock.saved.len == 1
	assert mock.trace.filter(it.op == .load_image).len == 0
	mock.saved.clear()
	updated := run_visual_test(&name, &window, &cx, true) or { panic(err) }
	assert updated.kind == .baseline_updated
	assert mock.saved.len == 2
	passed := run_visual_test(&name, &window, &cx, false) or { panic(err) }
	assert passed.kind == .passed
	mock.mismatch = true
	if _ := run_visual_test(&name, &window, &cx, false) {
		assert false
	} else {
		assert err.msg().contains('Image mismatch: 0.00%')
	}
	assert mock.saved.last().ends_with('comparison_diff.png')
	mock.fail_capture = true
	before := mock.saved.len
	if _ := run_visual_test(&name, &window, &cx, false) {
		assert false
	} else {
		assert err.msg() == 'capture failed'
	}
	assert mock.saved.len == before
}

fn test_all_scenarios_preserve_capture_names_and_summary_grouping() {
	reset_mock()
	directory := temporary_directory() or { panic(err) }
	cx := make_test_context(&directory)
	project := os.join_path(directory, 'project')
	os.mkdir_all(project) or { panic(err) }
	create_test_files(&project) or { panic(err) }
	summary := run_visual_tests(project.clone(), true, &cx) or { panic(err) }
	assert summary.passed == 1 && summary.updated == 11 && summary.failed == 0
	assert mock.captured == 24
	assert mock.allow_count == mock.forbid_count
	assert mock.saved.filter(it.ends_with('_diff.png')).len == 0
	for name in ['breakpoint_hover_none', 'breakpoint_hover_circle', 'breakpoint_hover_tooltip',
		'diff_review_button_enabled', 'diff_review_button_disabled', 'diff_review_button_regular_editor',
		'diff_review_overlay_shown', 'diff_review_overlay_with_text', 'diff_review_one_comment',
		'diff_review_multiple_comments_expanded', 'diff_review_comments_collapsed',
		'agent_thread_with_image_collapsed', 'agent_thread_with_image_expanded',
		'sidebar_two_projects_same_leaf_name', 'sidebar_three_projects_with_multi_worktree',
		'tool_permissions_test_rules', 'settings_ui_no_auto_open', 'settings_ui_subpage_auto_open',
		'thread_item_branch_names', 'thread_item_icon_decorations', 'error_message_wrapping',
		'multi_workspace_sidebar_open', 'project_panel', 'workspace_with_editor'] {
		assert mock.saved.any(os.file_name(it) == '${name}.png'), name
	}
	assert mock.prompt_title == 'Read file `project/test-image.png`'
	assert mock.views.len == 3
	assert mock.views[0].sections.len == 9
	assert mock.views[1].callouts.len == 3
	assert mock.views[2].sections.len == 6
	assert mock.threads.len == 2
	assert mock.threads[0].updated_at == '2024-06-15T10:30:00Z'
	assert mock.threads[1].title == 'Add line numbers option to FileEditBlock'
	// Re-run the same scenarios against the baselines they just wrote. Every
	// comparison-producing capture must load its baseline exactly once.
	mock.events = 0
	compared := run_visual_tests(project.clone(), false, &cx) or { panic(err) }
	assert compared.passed == 12 && compared.updated == 0 && compared.failed == 0
	assert mock.captured == 48
	assert mock.trace.filter(it.op == .load_image).len == 23
	assert mock.saved.filter(it.ends_with('_diff.png')).len == 0
}

fn test_screenshot_only_settings_case_logs_capture_failure_and_passes() {
	reset_mock()
	directory := temporary_directory() or { panic(err) }
	cx := make_test_context(&directory)
	state := init_app_state(&cx) or { panic(err) }
	mock.fail_capture = true
	result := run_tool_permissions_visual_tests(&state, &cx, true) or { panic(err) }
	assert result.kind == .passed
	assert mock.saved.len == 0
	assert mock.trace.filter(it.op == .remove_window).len == 2
}

fn test_duplicate_sidebar_closes_before_propagating_capture_failure() {
	reset_mock()
	directory := temporary_directory() or { panic(err) }
	cx := make_test_context(&directory)
	state := init_app_state(&cx) or { panic(err) }
	mock.fail_capture = true
	if _ := run_sidebar_duplicate_project_names_visual_tests(&state, &cx, true) {
		assert false
	} else {
		assert err.msg() == 'capture failed'
	}
	assert mock.trace.filter(it.op == .remove_window).len == 1
}

fn test_agent_rejects_non_content_events_before_opening_window() {
	reset_mock()
	directory := temporary_directory() or { panic(err) }
	cx := make_test_context(&directory)
	state := init_app_state(&cx) or { panic(err) }
	mock.content_kind = .diff
	if _ := run_agent_thread_view_test(&state, &cx, true) {
		assert false
	} else {
		assert err.msg().contains('non-content output')
	}
	assert mock.windows.len == 0
}

fn mock_downgrade(_ u64, _ ResourceKind, id u64) !u64 {
	mock.next++
	mock.weak[mock.next] = id
	return mock.next
}

fn mock_upgrade(_ u64, kind ResourceKind, token u64) ?u64 {
	id := mock.weak[token] or { return none }
	if mock.refs[id] == 0 { return none }
	mock_retain(0, kind, id) or { return none }
	return id
}

fn mock_release_weak(_ u64, token u64) { mock.weak.delete(token) }

fn mock_open_external(_ u64, _ u64, _ u64, server StubAgentServer) ! {
	assert server.logo() == 'ZedAssistant'
	assert server.agent_id() == 'Visual Test Agent'
	connection := server.connect()
	assert connection.id() > 0
}

fn test_threshold_is_inclusive_at_ninety_nine_percent() {
	actual := Image{ width: 100, height: 1, pixels: [][4]u8{len: 100} }
	mut expected_pixels := [][4]u8{len: 100}
	expected_pixels[0] = [u8(3), 0, 0, 0]!
	expected := Image{ width: 100, height: 1, pixels: expected_pixels }
	exact := compare_images(&actual, &expected)
	assert exact.match_percentage == match_threshold
	assert exact.diff_pixel_count == 1
}
