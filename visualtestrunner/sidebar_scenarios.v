// SPDX-License-Identifier: GPL-3.0-or-later
module visualtestrunner

import os

// All omitted DbThread fields carry the source's exact None/empty/false/zero
// defaults. The adapter converts these typed fixture values to the sibling DB.
pub struct SavedThread implements IClone {
pub:
	session_id                                  string
	title                                       string
	updated_at                                  string
	paths                                       []string
	messages                                    []string
	detailed_summary                            ?string
	initial_project_snapshot                    ?string
	cumulative_token_usage                      u64
	request_token_usage                         u64
	model                                       ?string
	profile                                     ?string
	subagent_context                            ?string
	speed                                       ?string
	thinking_enabled                            bool
	thinking_effort                             ?string
	thread_only                                 bool
	profile_downgraded_for_restricted_workspace bool
	ui_scroll_position                          ?string
	draft_prompt                                ?string
	sandboxed_terminal_temp_dir                 ?string
	sandbox_grants                              []string
}

// BEGIN ADAPTED SOURCE COMMENTS create_project_with_worktree
// Source L3331: Helper to create a project, add a worktree at the given path, and return the project.
// END ADAPTED SOURCE COMMENTS
pub fn create_project_with_worktree(worktree_dir &string, state &AppState, cx &Context) !Handle {
	project := new_project(state, cx)!
	discard_handle(add_worktree(&project, worktree_dir, cx) or { return error('Failed to add worktree: ${err}') })
	cx.park()!
	return project
}

fn create_register_sidebar(window &Handle, cx &Context) !Handle {
	// Sidebar::new reads the MultiWorkspace, so run it outside the update that
	// registers it. Moving the creation inside would trigger a reentrant read.
	sidebar := cx.resource(.sidebar, Request{ op: .new_sidebar, target: window.id(), captures: [window.clone()] }) or { return error('Failed to create sidebar: ${err}') }
	cx.call(Request{ op: .register_sidebar, target: window.id(), other: sidebar.id(), captures: [sidebar.clone()] }) or { return error('Failed to register sidebar: ${err}') }
	cx.park()!
	return sidebar
}

// BEGIN ADAPTED SOURCE COMMENTS open_sidebar_test_window
// Source L3419: Create the sidebar outside the MultiWorkspace update to avoid a
// Source L3420: re-entrant read panic (Sidebar::new reads the MultiWorkspace).
// Source L3438: Open the sidebar
// Source L3445: Let rendering settle
// Source L3451: Refresh the window
// END ADAPTED SOURCE COMMENTS
pub fn open_sidebar_test_window(projects []Handle, state &AppState, cx &Context) !Handle {
	if projects.len == 0 { return error('need at least one project') }
	window := cx.open_native_window(400, 600, projects, state.captures(), .multi_workspace, false, RenderView{}) or { return error('Failed to open MultiWorkspace window: ${err}') }
	cx.park()!
	discard_handle(create_register_sidebar(&window, cx)!)
	cx.call(Request{ op: .toggle_sidebar, target: window.id() }) or { return error('Failed to toggle sidebar: ${err}') }
	cx.settle(10, 100)!
	refresh(&window, cx)!
	return window
}

pub fn cleanup_sidebar_test_window(window &Handle, cx &Context) ! {
	workspaces := cx.perform(Request{ op: .window_workspaces, target: window.id() })!
	for workspace in workspaces.ids {
		project_reply := cx.perform(Request{ op: .workspace_project, target: workspace })!
		project := retain_handle(&cx.host, .project, project_reply.id)!
		remove_worktrees(&project, cx)!
	}
	cx.park()!
	cx.call(Request{ op: .remove_window, target: window.id() })!
	cx.park()!
	cx.settle(15, 100)!
}

// BEGIN ADAPTED SOURCE COMMENTS run_multi_workspace_sidebar_visual_tests
// Source L2546: Create temporary directories to act as worktrees for active workspaces
// Source L2556: Create both projects upfront so we can build both workspaces during
// Source L2557: window creation, before the MultiWorkspace entity exists.
// Source L2558: This avoids a re-entrant read panic that occurs when Workspace::new
// Source L2559: tries to access the window root (MultiWorkspace) while it's being updated.
// Source L2598: Open a MultiWorkspace window with both workspaces created at construction time
// Source L2627: Add worktree to workspace 1 (index 0) so it shows as "private-test-remote"
// Source L2646: Add worktree to workspace 2 (index 1) so it shows as "zed"
// Source L2665: Switch to workspace 1 so it's highlighted as active (index 0)
// Source L2675: Create the sidebar outside the MultiWorkspace update to avoid a
// Source L2676: re-entrant read panic (Sidebar::new reads the MultiWorkspace).
// Source L2692: Save test threads to the ThreadStore for each workspace
// Source L2770: Open the sidebar
// Source L2777: Let rendering settle
// Source L2783: Refresh the window
// Source L2790: Capture: sidebar open with active workspaces and recent projects
// Source L2798: Clean up worktrees
// Source L2816: Close the window
// END ADAPTED SOURCE COMMENTS
pub fn run_multi_workspace_sidebar_visual_tests(state &AppState, cx &Context, update bool) !TestResult {
	directory := temporary_directory()!
	first_path := os.join_path(directory, 'private-test-remote')
	second_path := os.join_path(directory, 'zed')
	os.mkdir_all(first_path)!
	os.mkdir_all(second_path)!
	first_project := new_project(state, cx)!
	second_project := new_project(state, cx)!
	// Both Workspace objects must exist before the MultiWorkspace entity is
	// constructed. Its root may otherwise be read while already being updated.
	window := cx.open_native_window(1280, 800, [first_project.clone(), second_project.clone()], state.captures(), .multi_workspace, true, RenderView{}) or { return error('Failed to open MultiWorkspace window: ${err}') }
	cx.park()!
	discard_handle(add_worktree(&first_project, &first_path, cx) or { return error('Failed to add worktree 1: ${err}') })
	cx.park()!
	discard_handle(add_worktree(&second_project, &second_path, cx) or { return error('Failed to add worktree 2: ${err}') })
	cx.park()!
	workspaces := cx.perform(Request{ op: .window_workspaces, target: window.id() })!
	if workspaces.ids.len == 0 { return error('Failed to activate workspace 1: workspace missing') }
	cx.call(Request{ op: .activate_workspace, target: window.id(), other: workspaces.ids[0] }) or { return error('Failed to activate workspace 1: ${err}') }
	cx.park()!
	discard_handle(create_register_sidebar(&window, cx)!)
	mut tasks := []Task{}
	for i, workspace_id in workspaces.ids {
		if i > 1 { continue }
		project_reply := cx.perform(Request{ op: .workspace_project, target: workspace_id })!
		trees := cx.perform(Request{ op: .worktrees, target: project_reply.id })!
		mut paths := []string{}
		for tree_id in trees.ids {
			visible := cx.perform(Request{ op: .worktree_visible, target: tree_id })!
			if visible.found {
				absolute := cx.perform(Request{ op: .worktree_path, target: tree_id })!
				paths << absolute.text.clone()
			}
		}
		agent_thread := SavedThread{
			session_id: 'visual-test-thread-${i}'
			title:      if i == 0 {
				'Refine thread view scrolling behavior'
			} else {
				'Add line numbers option to FileEditBlock'
			}
			updated_at: if i == 0 { '2024-06-15T10:30:00Z' } else { '2024-06-15T11:00:00Z' }
			paths:      paths
		}
		// Start all saves before awaiting any; their owning payloads retain data.
		tasks << start_task(&cx.host, Request{ op: .save_thread, target: workspace_id, thread: agent_thread, captures: [window.clone()] }) or { return error('Failed to create test threads: ${err}') }
	}
	cx.call(Request{ op: .allow_parking })!
	for mut task in tasks {
		discard_reply(task.wait() or { return error('Failed to save test thread: ${err}') })
	}
	cx.call(Request{ op: .forbid_parking })!
	cx.park()!
	cx.call(Request{ op: .toggle_sidebar, target: window.id() }) or { return error('Failed to toggle sidebar: ${err}') }
	cx.settle(10, 100)!
	refresh(&window, cx)!
	literal_23 := 'multi_workspace_sidebar_open'
	result := run_visual_test(&literal_23, &window, cx, update)!
	// Unlike cleanup_sidebar_test_window, these native cleanup errors are logged.
	for project in [&first_project, &second_project] {
		remove_worktrees(project, cx) or { cx.log_error(err.msg()) }
	}
	cx.park()!
	cx.log_call(Request{ op: .remove_window, target: window.id() })
	cx.park()!
	cx.settle(15, 100)!
	return result
}

// BEGIN ADAPTED SOURCE COMMENTS run_sidebar_duplicate_project_names_visual_tests
// Source L3504: Create directory structure where every leaf directory is named "zed" but
// Source L3505: lives at a distinct path. This lets us test that the sidebar correctly
// Source L3506: disambiguates projects whose names would otherwise collide.
// Source L3507:
// Source L3508:   code/zed/       — project1 (single worktree)
// Source L3509:   code/foo/zed/   — project2 (single worktree)
// Source L3510:   code/bar/zed/   — project3, first worktree
// Source L3511:   code/baz/zed/   — project3, second worktree
// Source L3512:
// Source L3513: No two projects share a worktree path, so ProjectGroupBuilder will
// Source L3514: place each in its own group.
// Source L3530: Two single-worktree projects whose leaf name is "zed"
// Source L3553: Three projects, third has two worktrees (all leaf names "zed")
// Source L3554:
// Source L3555: project1: code/zed
// Source L3556: project2: code/foo/zed
// Source L3557: project3: code/bar/zed + code/baz/zed
// Source L3558:
// Source L3559: Each project has a unique set of worktree paths, so they form
// Source L3560: separate groups. The sidebar must disambiguate all three.
// END ADAPTED SOURCE COMMENTS
pub fn run_sidebar_duplicate_project_names_visual_tests(state &AppState, cx &Context, update bool) !TestResult {
	directory := temporary_directory()!
	// Every leaf is named zed, but no two projects share an absolute worktree
	// path. The sidebar must distinguish the project groups by their ancestors.
	code := os.join_path(directory, 'code', 'zed')
	foo := os.join_path(directory, 'code', 'foo', 'zed')
	bar := os.join_path(directory, 'code', 'bar', 'zed')
	baz := os.join_path(directory, 'code', 'baz', 'zed')
	for path in [code.clone(), foo.clone(), bar.clone(), baz.clone()] { os.mkdir_all(path)! }
	cx.call(Request{ op: .update_flags, flag: true, strings: ['agent-v2'] })!
	mut latest := TestResult{}
	for count in [2, 3] {
		first := create_project_with_worktree(&code, state, cx)!
		second := create_project_with_worktree(&foo, state, cx)!
		mut projects := [first.clone(), second.clone()]
		if count == 3 {
			third := create_project_with_worktree(&bar, state, cx)!
			discard_handle(add_worktree(&third, &baz, cx) or { return error('Failed to add second worktree to project 3: ${err}') })
			cx.park()!
			projects << third.clone()
		}
		window := open_sidebar_test_window(projects, state, cx)!
		name := if count == 2 {
			'sidebar_two_projects_same_leaf_name'
		} else {
			'sidebar_three_projects_with_multi_worktree'
		}
		// Preserve the deliberate result/cleanup ordering: close even when the
		// screenshot fails, and a cleanup failure takes precedence over it.
		mut screenshot_error := ''.to_owned()
		result := run_visual_test(&name, &window, cx, update) or {
			screenshot_error = err.msg()
			TestResult{}
		}
		cleanup_sidebar_test_window(&window, cx)!
		if screenshot_error.len > 0 { return error(screenshot_error) }
		if result.kind == .baseline_updated { latest = result.clone() }
	}
	return latest
}
