// SPDX-License-Identifier: GPL-3.0-or-later
module visualtestrunner

import os

// Screenshot-only source case: it deliberately ignores UPDATE_BASELINE and
// does not compare an expected image. Capture/save failures are logged.
// BEGIN ADAPTED SOURCE COMMENTS run_tool_permissions_visual_tests
// Source L2312: Visual test for the Tool Permissions Settings UI page
// Source L2313:
// Source L2314: Takes a screenshot showing the tool config page with matched patterns and verdict.
// Source L2326: Set up tool permissions with "hi" as both always_deny and always_allow for terminal
// Source L2347: Create a minimal workspace to dispatch the settings action from
// Source L2391: Dispatch the OpenSettingsAt action to open settings at the tool_permissions path
// Source L2406: Give the settings window time to open and render
// Source L2412: Find the settings window - it should be the newest window (last in the list)
// Source L2420: Navigate to the tool permissions sub-page using the public API
// Source L2433: Give the sub-page time to render
// Source L2439: Now navigate into a specific tool (Terminal) to show the tool config page
// Source L2456: Give the tool config page time to render
// Source L2462: Refresh and redraw so the "Test Your Rules" input is present
// Source L2475: Focus the first tab stop in the window (the "Test Your Rules" editor
// Source L2476: has tab_index(0) and tab_stop(true)) and type "hi" into it.
// Source L2485: Let the UI update with the matched patterns
// Source L2491: Refresh and redraw
// Source L2504: Save screenshot: Tool config page with "hi" typed and matched patterns visible
// Source L2516: Clean up - close the settings window
// Source L2522: Close the workspace window
// Source L2530: Give background tasks time to finish
// Source L2536: Return success - we're just capturing screenshots, not comparing baselines
// END ADAPTED SOURCE COMMENTS
pub fn run_tool_permissions_visual_tests(state &AppState, cx &Context, _ bool) !TestResult {
	// Preserve all settings except tool_permissions: global default Confirm,
	// terminal default None; both case-sensitive always_allow and always_deny
	// contain "hi". always_confirm and invalid_patterns are empty.
	cx.call(Request{
		op:      .override_tool_permissions
		text:    'Confirm'
		strings: [
			'terminal',
			'hi',
			'hi',
		]
		flag:    false
	})!
	project := new_project(state, cx)!
	window := open_workspace(&project, state, 900, 700, true, cx) or { return error('Failed to open workspace window for settings test: ${err}') }
	cx.park()!
	cx.call(Request{ op: .dispatch_open_settings, target: window.id(), path: 'agent.tool_permissions' }) or { return error('Failed to dispatch OpenSettingsAt action: ${err}') }
	cx.park()!
	cx.settle(10, 50)!
	// Source selects the newest window, then downcasts it; it does not search
	// backwards for a matching SettingsWindow.
	windows := cx.perform(Request{ op: .windows })!
	if windows.ids.len == 0 { return error('No windows found') }
	id := windows.ids[windows.ids.len - 1]
	os.mkdir_all(cx.output_dir) or { cx.log_error(err.msg()) }
	check := cx.perform(Request{ op: .window_is_settings, target: id })!
	if !check.found { return error('Failed to downcast to SettingsWindow') }
	settings := retain_handle(&cx.host, .window, check.id)!
	cx.call(Request{ op: .navigate_settings_subpage, target: settings.id(), path: 'agent.tool_permissions' }) or { return error('Failed to navigate to tool permissions sub-page: ${err}') }
	cx.park()!
	cx.settle(10, 50)!
	cx.call(Request{ op: .push_terminal_tool_config, target: settings.id(), text: 'Terminal', strings: ['Configure Tool Rules'], flag: true }) or { return error('Failed to navigate to Terminal tool config: ${err}') }
	cx.park()!
	cx.settle(10, 50)!
	cx.log_call(Request{ op: .draw_window, target: settings.id() })
	cx.park()!
	cx.log_call(Request{ op: .refresh_window, target: settings.id() })
	cx.park()!
	// Test Your Rules is the first tab stop: focus_next selects tab_index(0),
	// then input events exercise actual regex matching and verdict rendering.
	cx.log_call(Request{ op: .focus_next, target: settings.id() })
	cx.park()!
	cx.call(Request{ op: .simulate_input, target: settings.id(), text: 'hi' })!
	cx.settle(5, 50)!
	cx.log_call(Request{ op: .draw_window, target: settings.id() })
	cx.park()!
	cx.log_call(Request{ op: .refresh_window, target: settings.id() })
	cx.park()!
	output := os.join_path(cx.output_dir, 'tool_permissions_test_rules.png')
	if capture := cx.perform(Request{ op: .capture_screenshot, target: settings.id() }) {
		cx.log_call(Request{ op: .save_image, path: output.clone(), image: capture.image.clone() })
		cx.print_line('Screenshot (test rules) saved to: ${output}')
	}
	cx.log_call(Request{ op: .remove_window, target: settings.id() })
	cx.log_call(Request{ op: .remove_window, target: window.id() })
	cx.park()!
	cx.settle(5, 100)!
	return TestResult{}
}
