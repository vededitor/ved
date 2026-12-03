// SPDX-License-Identifier: GPL-3.0-or-later
module visualtestrunner

import os

fn draw(window &Handle, cx &Context) ! {
	cx.call(Request{ op: .draw_window, target: window.id() })!
	cx.park()!
}

fn refresh(window &Handle, cx &Context) ! {
	cx.call(Request{ op: .refresh_window, target: window.id() })!
	cx.park()!
}

fn mouse(window &Handle, x f32, y f32, cx &Context) ! {
	cx.call(Request{ op: .simulate_mouse_move, target: window.id(), x: x, y: y })!
}

// Captures all three source states: no hover, a debounced breakpoint indicator,
// and the tooltip after its independent 500 ms show delay.
// BEGIN ADAPTED SOURCE COMMENTS run_breakpoint_hover_visual_tests
// Source L1008: Runs visual tests for breakpoint hover states in the editor gutter.
// Source L1009:
// Source L1010: This test captures three states:
// Source L1011: 1. Gutter with line numbers, no breakpoint hover (baseline)
// Source L1012: 2. Gutter with breakpoint hover indicator (gray circle)
// Source L1013: 3. Gutter with breakpoint hover AND tooltip
// Source L1020: Create a temporary directory with a simple test file
// Source L1027: Create a simple file with a few lines
// Source L1038: Create a small window - just big enough to show gutter and a few lines
// Source L1045: Create project
// Source L1062: Open workspace window
// Source L1083: Add the project as a worktree
// Source L1100: Open the test file
// Source L1125: Wait for the editor to fully load
// Source L1131: Refresh window
// Source L1138: Test 1: Gutter visible with line numbers, no breakpoint hover
// Source L1146: Test 2: Breakpoint hover indicator (circle) visible
// Source L1147: The gutter is on the left side. We need to position the mouse over the gutter area
// Source L1148: for line 1. The breakpoint indicator appears in the leftmost part of the gutter.
// Source L1149:
// Source L1150: The breakpoint hover requires multiple steps:
// Source L1151: 1. Draw to register mouse listeners
// Source L1152: 2. Mouse move to trigger gutter_hovered and create GutterHoverButton
// Source L1153: 3. Wait 200ms for is_active to become true
// Source L1154: 4. Draw again to render the indicator
// Source L1155:
// Source L1156: The gutter_position should be in the gutter area to trigger the gutter hover button.
// Source L1157: The button_position should be directly over the breakpoint icon button for tooltip hover.
// Source L1158: Based on debug output: button is at origin=(3.12, 66.5) with size=(14, 16)
// Source L1160: Center of the breakpoint button
// Source L1162: Step 1: Initial draw to register mouse listeners
// Source L1168: Step 2: Simulate mouse move into gutter area
// Source L1176: Step 3: Advance clock past 200ms debounce
// Source L1180: Step 4: Draw again to pick up the indicator state change
// Source L1186: Step 5: Another mouse move to keep hover state active
// Source L1194: Step 6: Final draw
// Source L1207: Test 3: Breakpoint hover with tooltip visible
// Source L1208: The tooltip delay is 500ms (TOOLTIP_SHOW_DELAY constant)
// Source L1209: We need to position the mouse directly over the breakpoint button for the tooltip to show.
// Source L1210: The button hitbox is approximately at (3.12, 66.5) with size (14, 16).
// Source L1212: Move mouse directly over the button to trigger tooltip hover
// Source L1220: Draw to register the button's tooltip hover listener
// Source L1226: Move mouse over button again to trigger tooltip scheduling
// Source L1234: Advance clock past TOOLTIP_SHOW_DELAY (500ms)
// Source L1238: Draw to render the tooltip
// Source L1244: Refresh window
// Source L1258: Clean up: remove worktrees to stop background scanning
// Source L1274: Close the window
// Source L1282: Give background tasks time to finish
// Source L1288: Return combined result
// END ADAPTED SOURCE COMMENTS
pub fn run_breakpoint_hover_visual_tests(state &AppState, cx &Context, update bool) !TestResult {
	path := temporary_project()!
	src_dir := os.join_path(path, 'src')
	os.mkdir_all(src_dir)!
	os.write_file(os.join_path(src_dir, 'test.rs'), test_content)!
	project := new_project(state, cx)!
	window := open_workspace(&project, state, 300, 200, false, cx) or { return error('Failed to open breakpoint test window: ${err}') }
	cx.park()!
	discard_handle(add_worktree(&project, &path, cx)!)
	cx.park()!
	literal_1 := 'src/test.rs'
	open_first_path(&window, &project, &literal_1, false, cx)
	cx.park()!
	cx.settle(10, 100)!
	refresh(&window, cx)!
	literal_2 := 'breakpoint_hover_none'
	first := run_visual_test(&literal_2, &window, cx, update)!
	// Draw registers listeners; the gutter position starts the 200 ms debounce.
	// The tooltip hitbox is different: origin (3.12,66.5), size (14,16).
	draw(&window, cx)!
	mouse(&window, 30, 85, cx)!
	cx.advance(300)!
	draw(&window, cx)!
	mouse(&window, 30, 85, cx)!
	draw(&window, cx)!
	literal_3 := 'breakpoint_hover_circle'
	second := run_visual_test(&literal_3, &window, cx, update)!
	// Move over the actual icon twice: first register the tooltip listener,
	// then schedule it. Advance past TOOLTIP_SHOW_DELAY before drawing.
	mouse(&window, 10, 75, cx)!
	draw(&window, cx)!
	mouse(&window, 10, 75, cx)!
	cx.advance(tooltip_show_delay_ms + 100)!
	draw(&window, cx)!
	refresh(&window, cx)!
	literal_4 := 'breakpoint_hover_tooltip'
	third := run_visual_test(&literal_4, &window, cx, update)!
	cleanup_project_window(&window, &project, 15, cx)!
	results := [first, second, third]
	return combine_first(&results)
}

fn find_settings_window(cx &Context, message &string) !Handle {
	windows := cx.perform(Request{ op: .windows })!
	for id in windows.ids {
		check := cx.perform(Request{ op: .window_is_settings, target: id })!
		if check.found { return retain_handle(&cx.host, .window, check.id) }
	}
	return error(message.clone())
}

// Multiple matches must leave settings at its parent page; a unique SubPageLink
// opens the Configure Providers subpage automatically.
// BEGIN ADAPTED SOURCE COMMENTS run_settings_ui_subpage_visual_tests
// Source L1297: Runs visual tests for the settings UI sub-page auto-open feature.
// Source L1298:
// Source L1299: This test verifies that when opening settings via OpenSettingsAt with a path
// Source L1300: that maps to a single SubPageLink, the sub-page is automatically opened.
// Source L1301:
// Source L1302: This test captures two states:
// Source L1303: 1. Settings opened with a path that maps to multiple items (no auto-open)
// Source L1304: 2. Settings opened with a path that maps to a single SubPageLink (auto-opens sub-page)
// Source L1311: Create a workspace window for dispatching actions
// Source L1355: Test 1: Open settings with a path that maps to multiple items (e.g., "agent")
// Source L1356: This should NOT auto-open a sub-page since multiple items match
// Source L1371: Find the settings window
// Source L1380: Refresh and capture screenshot
// Source L1393: Close the settings window
// Source L1400: Test 2: Open settings with a path that maps to a single SubPageLink
// Source L1401: "edit_predictions.providers" maps to the "Configure Providers" SubPageLink
// Source L1402: This should auto-open the sub-page
// Source L1417: Find the new settings window
// Source L1426: Refresh and capture screenshot
// Source L1439: Clean up: close the settings window
// Source L1446: Clean up: close the workspace window
// Source L1453: Give background tasks time to finish
// Source L1459: Return combined result
// END ADAPTED SOURCE COMMENTS
pub fn run_settings_ui_subpage_visual_tests(state &AppState, cx &Context, update bool) !TestResult {
	project := new_project(state, cx)!
	window := open_workspace(&project, state, 1280, 800, true, cx) or { return error('Failed to open workspace window: ${err}') }
	cx.park()!
	cx.call(Request{ op: .dispatch_open_settings, target: window.id(), path: 'agent' }) or { return error('Failed to dispatch OpenSettingsAt for multiple items: ${err}') }
	cx.park()!
	literal_5 := 'Settings window not found'
	first_window := find_settings_window(cx, &literal_5)!
	refresh(&first_window, cx)!
	literal_6 := 'settings_ui_no_auto_open'
	first := run_visual_test(&literal_6, &first_window, cx, update)!
	cx.log_call(Request{ op: .remove_window, target: first_window.id() })
	cx.park()!
	cx.call(Request{ op: .dispatch_open_settings, target: window.id(), path: 'edit_predictions.providers' }) or { return error('Failed to dispatch OpenSettingsAt for single SubPageLink: ${err}') }
	cx.park()!
	literal_7 := 'Settings window not found for sub-page test'
	second_window := find_settings_window(cx, &literal_7)!
	refresh(&second_window, cx)!
	literal_8 := 'settings_ui_subpage_auto_open'
	second := run_visual_test(&literal_8, &second_window, cx, update)!
	cx.log_call(Request{ op: .remove_window, target: second_window.id() })
	cx.park()!
	cx.log_call(Request{ op: .remove_window, target: window.id() })
	cx.park()!
	cx.settle(5, 100)!
	results := [first, second]
	return combine_first(&results)
}

// All git invocations are argv based, never shell interpolation. Rust output()
// propagates spawn errors but does not reject nonzero child exit statuses.
fn git_executable() !string {
	// Resolve the Unix command into owned storage before spawning. In the
	// pinned compiler, repeated stdlib PATH lookup frees its shared suffix
	// array; this direct PATH walk keeps the same executable selection.
	environment := os.getenv_opt('PATH') or { '/bin:/usr/bin'.to_owned() }
	paths := environment.split(os.path_delimiter)
	for path in paths {
		candidate := os.join_path(path, 'git')
		if os.is_file(candidate) && os.is_executable(candidate) {
			return os.abs_path(candidate)
		}
	}
	return error('Failed to spawn git: executable not found')
}

fn git_command(directory &string, arguments []string) ! {
	executable := git_executable()!
	mut child := os.new_process(executable)
	child.set_args(arguments)
	child.set_work_folder(directory.clone())
	child.set_redirect_stdio()
	child.run()
	if child.pid <= 0 {
		child.close()
		return error('Failed to spawn git')
	}
	child.wait()
	child.close()
}

fn first_editor(window &Handle, cx &Context) ?Handle {
	reply := cx.perform(Request{ op: .workspace_editors, target: window.id() }) or {
		cx.log_error(err.msg())
		return none
	}
	if reply.ids.len == 0 { return none }
	return retain_handle(&cx.host, .editor, reply.ids[0]) or {
		cx.log_error(err.msg())
		return none
	}
}

fn insert_diff_review_prompt(editor &Handle, window &Handle, text &string, cx &Context) {
	reply := cx.perform(Request{ op: .diff_review_prompt_editor, target: editor.id() }) or {
		cx.log_error(err.msg())
		return
	}
	if reply.found {
		prompt := retain_handle(&cx.host, .editor, reply.id) or {
			cx.log_error(err.msg())
			return
		}
		cx.log_call(Request{ op: .insert_text, target: prompt.id(), other: window.id(), text: text.clone() })
	}
}

// Eight captures are intentional: the documentation above the Rust function
// lists three button cases, while its executable body additionally tests the
// review overlay, typed prompt, submission, multiple comments and collapse.
// BEGIN ADAPTED SOURCE COMMENTS run_diff_review_visual_tests
// Source L1468: Runs visual tests for the diff review button in git diff views.
// Source L1469:
// Source L1470: This test captures three states:
// Source L1471: 1. Diff view with feature flag enabled (button visible)
// Source L1472: 2. Diff view with feature flag disabled (no button)
// Source L1473: 3. Regular editor with feature flag enabled (no button - only shows in diff views)
// Source L1480: Create a temporary directory with test files and a real git repo
// Source L1487: Initialize a real git repository
// Source L1493: Configure git user for commits
// Source L1503: Create a test file with original content
// Source L1507: Commit the original file
// Source L1517: Modify the file to create a diff
// Source L1525: Create window for the diff view - sized to show just the editor
// Source L1532: Create project
// Source L1549: Add the test directory as a worktree
// Source L1562: Wait for worktree to be fully scanned and git status to be detected
// Source L1568: Test 1: Diff view with feature flag enabled
// Source L1569: Enable the feature flag
// Source L1594: Create and add the ProjectDiff using the public deploy_at method
// Source L1601: Wait for diff to render
// Source L1607: Refresh window
// Source L1614: Capture Test 1: Diff with flag enabled
// Source L1622: Test 2: Diff view with feature flag disabled
// Source L1623: Disable the feature flag
// Source L1628: Refresh window
// Source L1638: Capture Test 2: Diff with flag disabled
// Source L1646: Test 3: Regular editor with flag enabled (should NOT show button)
// Source L1647: Re-enable the feature flag
// Source L1652: Create a new window with just a regular editor
// Source L1673: Open a regular file (not a diff view)
// Source L1696: Wait for file to open
// Source L1702: Refresh window
// Source L1709: Capture Test 3: Regular editor with flag enabled (no button)
// Source L1717: Test 4: Show the diff review overlay on the regular editor
// Source L1720: Get the first editor from the workspace
// Source L1730: Wait for overlay to render
// Source L1736: Refresh window
// Source L1743: Capture Test 4: Regular editor with overlay shown
// Source L1751: Test 5: Type text into the diff review prompt and submit it
// Source L1752: First, get the prompt editor from the overlay and type some text
// Source L1758: Get the prompt editor from the overlay and insert text
// Source L1773: Wait for text to be inserted
// Source L1779: Refresh window
// Source L1786: Capture Test 5: Diff review overlay with typed text
// Source L1794: Test 6: Submit a comment to store it locally
// Source L1800: Submit the comment that was typed in test 5
// Source L1807: Wait for comment to be stored
// Source L1813: Refresh window
// Source L1820: Capture Test 6: Overlay with one stored comment
// Source L1828: Test 7: Add more comments to show multiple comments expanded
// Source L1834: Add second comment
// Source L1842: Add third comment
// Source L1854: Wait for comments to be stored
// Source L1860: Refresh window
// Source L1867: Capture Test 7: Overlay with multiple comments expanded
// Source L1875: Test 8: Collapse the comments section
// Source L1881: Toggle collapse using the public method
// Source L1888: Wait for UI to update
// Source L1894: Refresh window
// Source L1901: Capture Test 8: Comments collapsed
// Source L1909: Clean up: remove worktrees to stop background scanning
// Source L1925: Close windows
// Source L1937: Give background tasks time to finish
// Source L1943: Return combined result
// Source L1955: Combine results: if any test updated a baseline, return BaselineUpdated;
// Source L1956: otherwise return Passed. The exhaustive match ensures the compiler
// Source L1957: verifies we handle all TestResult variants.
// END ADAPTED SOURCE COMMENTS
pub fn run_diff_review_visual_tests(state &AppState, cx &Context, update bool) !TestResult {
	path := temporary_project()!
	git_command(&path, ['init'])!
	git_command(&path, ['config', 'user.email', 'test@test.com'])!
	git_command(&path, ['config', 'user.name', 'Test User'])!
	file := os.join_path(path, 'thread-view.tsx')
	os.write_file(file, '// Original content\n')!
	git_command(&path, ['add', 'thread-view.tsx'])!
	git_command(&path, ['commit', '-m', 'Initial commit'])!
	os.write_file(file, modified_content)!
	project := new_project(state, cx)!
	if worktree := add_worktree(&project, &path, cx) {
		_ = worktree.id()
	} else {
		cx.log_error(err.msg())
	}
	cx.park()!
	cx.settle(5, 100)!
	cx.call(Request{ op: .update_flags, flag: true, strings: ['diff-review'] })!
	window := open_workspace(&project, state, 600, 400, false, cx) or { return error('Failed to open diff review test window: ${err}') }
	cx.park()!
	cx.log_call(Request{ op: .deploy_project_diff, target: window.id() })
	cx.settle(5, 100)!
	refresh(&window, cx)!
	mut results := []TestResult{}
	literal_9 := 'diff_review_button_enabled'
	results << run_visual_test(&literal_9, &window, cx, update)!
	cx.call(Request{ op: .update_flags, flag: false })!
	cx.call(Request{ op: .refresh_window, target: window.id() })!
	cx.settle(3, 100)!
	literal_10 := 'diff_review_button_disabled'
	results << run_visual_test(&literal_10, &window, cx, update)!
	cx.call(Request{ op: .update_flags, flag: true, strings: ['diff-review'] })!
	regular := open_workspace(&project, state, 600, 400, false, cx) or { return error('Failed to open regular editor window: ${err}') }
	cx.park()!
	literal_11 := 'thread-view.tsx'
	open_first_path(&regular, &project, &literal_11, false, cx)
	cx.settle(3, 100)!
	refresh(&regular, cx)!
	literal_12 := 'diff_review_button_regular_editor'
	results << run_visual_test(&literal_12, &regular, cx, update)!
	if editor := first_editor(&regular, cx) {
		cx.log_call(Request{ op: .show_diff_review_overlay, target: editor.id(), other: regular.id(), index: 1, end_index: 1 })
	}
	cx.settle(3, 100)!
	refresh(&regular, cx)!
	literal_13 := 'diff_review_overlay_shown'
	results << run_visual_test(&literal_13, &regular, cx, update)!
	if editor := first_editor(&regular, cx) {
		literal_14 := 'This change needs better error handling'
		insert_diff_review_prompt(&editor, &regular, &literal_14, cx)
	}
	cx.settle(3, 100)!
	refresh(&regular, cx)!
	literal_15 := 'diff_review_overlay_with_text'
	results << run_visual_test(&literal_15, &regular, cx, update)!
	if editor := first_editor(&regular, cx) {
		cx.log_call(Request{ op: .submit_diff_review_comment, target: editor.id(), other: regular.id() })
	}
	cx.settle(3, 100)!
	refresh(&regular, cx)!
	literal_16 := 'diff_review_one_comment'
	results << run_visual_test(&literal_16, &regular, cx, update)!
	if editor := first_editor(&regular, cx) {
		literal_17 := 'Second comment about imports'
		insert_diff_review_prompt(&editor, &regular, &literal_17, cx)
		cx.log_call(Request{ op: .submit_diff_review_comment, target: editor.id(), other: regular.id() })
		literal_18 := 'Third comment about naming conventions'
		insert_diff_review_prompt(&editor, &regular, &literal_18, cx)
		cx.log_call(Request{ op: .submit_diff_review_comment, target: editor.id(), other: regular.id() })
	}
	cx.settle(3, 100)!
	refresh(&regular, cx)!
	literal_19 := 'diff_review_multiple_comments_expanded'
	results << run_visual_test(&literal_19, &regular, cx, update)!
	if editor := first_editor(&regular, cx) {
		cx.log_call(Request{ op: .set_diff_review_comments_expanded, target: editor.id(), flag: false })
	}
	cx.settle(3, 100)!
	refresh(&regular, cx)!
	literal_20 := 'diff_review_comments_collapsed'
	results << run_visual_test(&literal_20, &regular, cx, update)!
	remove_worktrees(&project, cx) or { cx.log_error(err.msg()) }
	cx.park()!
	cx.log_call(Request{ op: .remove_window, target: window.id() })
	cx.log_call(Request{ op: .remove_window, target: regular.id() })
	cx.park()!
	cx.settle(15, 100)!
	// The exhaustive Rust fold returns the last updated baseline path.
	return combine_last(&results)
}
