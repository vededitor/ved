// SPDX-License-Identifier: GPL-3.0-or-later
module visualtestrunner

import sync.arc
import os

struct AppStateCore {
	resources []Handle
}

pub struct AppState implements Owned, IClone, Drop {
	core arc.Arc[AppStateCore]
}

pub fn (state &AppState) clone() AppState { return AppState{ core: state.core.clone() } }

@[markused]
pub fn (mut state AppState) drop() { state.core.drop() }

fn (state &AppState) captures() []Handle {
	core := state.core.get()
	return clone_handles(&core.resources)
}

// Test settings are installed only if real defaults have not already been
// initialized. RealFs replaces FakeFs so worktrees scan actual fixture files.
// BEGIN ADAPTED SOURCE COMMENTS init_app_state
// Source L977: Use the real filesystem instead of FakeFs so we can access actual files on disk
// END ADAPTED SOURCE COMMENTS
pub fn init_app_state(cx &Context) !AppState {
	present := cx.perform(Request{ op: .has_settings_store })!
	if !present.found { cx.call(Request{ op: .install_test_settings })! }
	filesystem := cx.resource(.filesystem, Request{ op: .new_real_fs })!
	cx.call(Request{ op: .set_global_fs, target: filesystem.id(), captures: [filesystem.clone()] })!
	languages := cx.resource(.languages, Request{ op: .new_languages })!
	clock := cx.resource(.clock, Request{ op: .new_fake_clock })!
	http := cx.resource(.http_client, Request{ op: .new_fake_http_404 })!
	client := cx.resource(.client, Request{ op: .new_client, captures: [clock.clone(), http.clone()] })!
	session := cx.resource(.session, Request{ op: .new_session })!
	users := cx.resource(.user_store, Request{ op: .new_user_store, captures: [client.clone()] })!
	workspaces := cx.resource(.workspace_store, Request{ op: .new_workspace_store, captures: [client.clone()] })!
	cx.call(Request{ op: .init_theme, text: 'JustBase' })!
	cx.call(Request{ op: .init_client, target: client.id(), captures: [client.clone()] })!
	// NodeRuntime is unavailable and build_window_options uses native defaults.
	state := AppState{
		core: arc.new(AppStateCore{
			resources: [filesystem.clone(), languages.clone(), clock.clone(), http.clone(),
				client.clone(), session.clone(), users.clone(), workspaces.clone()]
		})
	}
	cx.call(Request{ op: .set_global_app_state, captures: state.captures() })!
	return state
}

fn new_project(state &AppState, cx &Context) !Handle {
	// init_worktree_trust is explicitly false; all other project flags default.
	return cx.resource(.project, Request{ op: .new_project, flag: false, captures: state.captures() })
}

fn open_workspace(project &Handle, state &AppState, width f32, height f32, multi bool, cx &Context) !Handle {
	kind := if multi { RootKind.multi_workspace } else { RootKind.workspace }
	return cx.open_native_window(width, height, [project.clone()], state.captures(), kind, true, RenderView{})
}

fn load_panel(window &Handle, operation Operation, cx &Context) !Handle {
	workspace := cx.perform(Request{ op: .window_workspace, target: window.id() }) or { return error('Failed to get workspace handle: ${err}') }
	weak := weak_handle(&cx.host, .workspace, workspace.id)!
	reply := cx.block(Request{ op: operation, target: window.id(), other: workspace.id, weak_captures: [weak] })!
	return adopt_handle(&cx.host, .panel, reply.id)
}

fn add_worktree(project &Handle, path &string, cx &Context) !Handle {
	reply := cx.block(Request{ op: .find_or_create_worktree, target: project.id(), path: path.clone(), flag: true, captures: [project.clone()] })!
	return adopt_handle(&cx.host, .worktree, reply.id)
}

fn open_first_path(window &Handle, project &Handle, path &string, activate bool, cx &Context) {
	worktrees := cx.perform(Request{ op: .worktrees, target: project.id() }) or {
		cx.log_error(err.msg())
		return
	}
	if worktrees.ids.len == 0 { return }
	reply := cx.block(Request{
		op:       .open_path
		target:   window.id()
		other:    worktrees.ids[0]
		path:     path.clone()
		flag:     true
		captures: [
			window.clone(),
			project.clone(),
		]
	}) or {
		cx.log_error(err.msg())
		return
	}
	item := adopt_handle(&cx.host, .item, reply.id)
	if activate {
		cx.log_call(Request{ op: .activate_item, target: window.id(), other: item.id(), flag: true, second_flag: true, captures: [item.clone()] })
	}
}

fn remove_worktrees(project &Handle, cx &Context) ! {
	worktrees := cx.perform(Request{ op: .worktrees, target: project.id() })!
	// Collect IDs first: removing a worktree must not mutate an active iterator.
	for id in worktrees.ids {
		cx.call(Request{ op: .remove_worktree, target: project.id(), other: id })!
	}
}

fn cleanup_project_window(window &Handle, project &Handle, ticks int, cx &Context) ! {
	remove_worktrees(project, cx) or { cx.log_error(err.msg()) }
	cx.park()!
	cx.log_call(Request{ op: .remove_window, target: window.id() })
	cx.park()!
	// Scrollbar hide timers can still be queued after closing a window.
	cx.settle(ticks, 100)!
}

fn initialize_subsystems(state &AppState, cx &Context) ! {
	for name in ['gpui_tokio', 'theme_settings:JustBase', 'client', 'audio', 'workspace',
		'release_channel:0.0.0', 'command_palette', 'editor', 'call', 'title_bar', 'project_panel',
		'outline_panel', 'terminal_view', 'image_viewer', 'search', 'lsp_locations'] {
		cx.call(Request{ op: .init_subsystem, text: name.clone(), captures: state.captures() })!
	}
	// Install the sibling BufferSearchBar constructor, toolbar attachment and
	// register_pane_search_actions function, in that order for each pane.
	cx.call(Request{
		op:      .install_pane_search_callbacks
		strings: [
			'BufferSearchBar::new',
			'Toolbar::add_item',
			'register_pane_search_actions',
		]
	})!
	cx.call(Request{ op: .init_subsystem, text: 'prompt_store' })!
	prompt := cx.resource(.prompt_builder, Request{ op: .load_prompt_builder, flag: false, captures: state.captures() })!
	cx.call(Request{ op: .init_subsystem, text: 'language_model' })!
	cx.call(Request{ op: .register_llm_token_listener, captures: state.captures() })!
	cx.call(Request{ op: .init_language_models, captures: state.captures() })!
	cx.call(Request{ op: .init_subsystem, text: 'git_ui' })!
	cx.call(Request{ op: .init_agent_registry, captures: state.captures() })!
	mut captures := state.captures()
	captures << prompt.clone()
	cx.call(Request{ op: .init_agent_ui, flag: true, second_flag: false, captures: captures })!
	cx.call(Request{ op: .init_subsystem, text: 'settings_ui' })!
	// Minimal real keymap lets the breakpoint tooltip show its F9 shortcut.
	cx.call(Request{ op: .bind_key, text: 'f9', strings: ['ToggleBreakpoint', 'Editor'] })!
	// Both notification and done-sound settings become Never, preventing popups.
	cx.call(Request{ op: .disable_agent_notifications })!
}

pub struct Summary implements IClone {
pub mut:
	passed   int
	failed   int
	updated  int
	failures []string
}

fn (mut summary Summary) record(name &string, result TestResult, cx &Context) {
	if result.kind == .passed {
		summary.passed++
		cx.print_line('✓ ${*name}: PASSED')
	} else {
		summary.updated++
		cx.print_line('✓ ${*name}: Baseline updated')
	}
}

fn (mut summary Summary) record_error(name &string, message string, cx &Context) {
	summary.failed++
	summary.failures << '${*name}: ${message}'
	cx.log_error('✗ ${*name}: FAILED - ${message}')
}

// BEGIN ADAPTED SOURCE COMMENTS run_visual_tests
// Source L94: All macOS-specific imports grouped together
// Source L126: All macOS-specific constants grouped together
// Source L131: Baseline images are stored relative to this file
// Source L134: Embedded test image (Zed app icon) for visual tests.
// Source L137: Threshold for image comparison (0.0 to 1.0)
// Source L138: Images must match at least this percentage to pass
// Source L141: Tooltip show delay - must match TOOLTIP_SHOW_DELAY in gpui/src/elements/div.rs
// Source L150: Create the visual test context with deterministic task scheduling
// Source L151: Use real Assets so that SVG icons render properly
// Source L157: Load embedded fonts (IBM Plex Sans, Lilex, etc.) so UI renders with correct fonts
// Source L162: Initialize settings store with real default settings (not test settings)
// Source L163: Test settings use Courier font, but we want the real Zed fonts for visual tests
// Source L168: Create AppState using the test initialization
// Source L171: Set the global app state so settings_ui and other subsystems can find it
// Source L176: Initialize all Zed subsystems
// Source L228: Load default keymaps so tooltips can show keybindings like "f9" for ToggleBreakpoint
// Source L229: We load a minimal set of editor keybindings needed for visual tests
// Source L236: Disable agent notifications during visual tests to avoid popup windows
// Source L247: Run until all initialization tasks complete
// Source L250: Open workspace window
// Source L257: Create a project for the workspace
// Source L294: Add the test project as a worktree
// Source L304: Use Context.block to wait for the worktree task
// Source L305: Context.block runs both foreground and background tasks, which is needed because
// Source L306: worktree creation spawns foreground tasks via cx.spawn
// Source L307: Allow parking since filesystem operations happen outside the test dispatcher
// Source L315: Create and add the project panel
// Source L337: Open the project panel
// Source L346: Open main.rs in the editor
// Source L383: Request a window refresh
// Source L391: Track test results
// Source L396: Run Test 1: Project Panel (with project panel visible)
// Source L418: Run Test 2: Workspace with Editor
// Source L421: Close project panel for this test
// Source L450: Run Test: ThreadItem branch names visual test
// Source L467: Run Test 3: Multi-workspace sidebar visual tests
// Source L484: Run Test 4: Error wrapping visual tests
// Source L501: Run Test 5: Agent Thread View tests
// Source L521: Run Test 6: Breakpoint Hover visual tests
// Source L538: Run Test 7: Diff Review Button visual tests
// Source L555: Run Test 8: ThreadItem icon decorations visual tests
// Source L573: Run Test: Sidebar with duplicate project names
// Source L594: Run Test 9: Tool Permissions Settings UI visual test
// Source L611: Run Test 10: Settings UI sub-page auto-open visual tests
// Source L628: Clean up the main workspace's worktree to stop background scanning tasks
// Source L629: This prevents "root path could not be canonicalized" errors when main() drops temp_dir
// Source L645: Close the main window
// Source L651: Run until all cleanup tasks complete
// Source L654: Give background tasks time to finish, including scrollbar hide timers (1 second)
// Source L660: Print summary
// END ADAPTED SOURCE COMMENTS
pub fn run_visual_tests(project_path string, update bool, cx &Context) !Summary {
	// The native context uses actual Assets, Metal rendering and TestDispatcher.
	cx.call(Request{ op: .load_fonts })!
	cx.call(Request{ op: .init_settings })!
	state := init_app_state(cx)!
	cx.call(Request{ op: .set_global_app_state, captures: state.captures() })!
	initialize_subsystems(&state, cx)!
	cx.park()!
	project := new_project(&state, cx)!
	window := open_workspace(&project, &state, 1280, 800, false, cx)!
	cx.park()!
	discard_handle(add_worktree(&project, &project_path, cx)!)
	cx.park()!
	panel := load_panel(&window, .load_project_panel, cx) or { return error('Failed to load project panel: ${err}') }
	cx.log_call(Request{ op: .add_panel, target: window.id(), other: panel.id(), captures: [panel.clone()] })
	cx.park()!
	cx.log_call(Request{ op: .open_panel, target: window.id(), text: 'ProjectPanel' })
	cx.park()!
	literal_30 := 'src/main.rs'
	open_first_path(&window, &project, &literal_30, true, cx)
	cx.park()!
	cx.log_call(Request{ op: .refresh_window, target: window.id() })
	cx.park()!
	mut summary := Summary{}
	// Every scenario runs even after a previous scenario fails. Count groups,
	// not individual variant screenshots, exactly as the upstream summary does.
	for name in ['project_panel', 'workspace_with_editor', 'thread_item_branch_names',
		'multi_workspace_sidebar', 'error_message_wrapping', 'agent_thread_with_image',
		'breakpoint_hover', 'diff_review_button', 'thread_item_icon_decorations',
		'sidebar_duplicate_names', 'tool_permissions_settings', 'settings_ui_subpage_auto_open'] {
		if name == 'agent_thread_with_image' && !cx.visual_tests_enabled { continue }
		cx.print_line('\n--- Test: ${name} ---')
		result := run_group(&name, &state, &project, &window, cx, update) or {
			summary.record_error(&name, err.msg(), cx)
			continue
		}
		summary.record(&name, result, cx)
	}
	cleanup_project_window(&window, &project, 15, cx)!
	cx.print_line('\n=== Test Summary ===')
	cx.print_line('Passed: ${summary.passed}')
	cx.print_line('Failed: ${summary.failed}')
	if summary.updated > 0 { cx.print_line('Baselines Updated: ${summary.updated}') }
	if summary.failed > 0 {
		cx.log_error('\n=== Visual Tests FAILED ===')
		return error('${summary.failed} tests failed')
	}
	cx.print_line('\n=== All Visual Tests PASSED ===')
	return summary
}

fn run_group(name &string, state &AppState, _ &Handle, window &Handle, cx &Context, update bool) !TestResult {
	match *name {
		'project_panel' { return run_visual_test(name, window, cx, update) }
		'workspace_with_editor' {
			cx.log_call(Request{ op: .close_panel, target: window.id(), text: 'ProjectPanel' })
			cx.park()!
			return run_visual_test(name, window, cx, update)
		}
		'thread_item_branch_names' {
			return run_thread_item_branch_name_visual_tests(state, cx, update)
		}
		'multi_workspace_sidebar' {
			return run_multi_workspace_sidebar_visual_tests(state, cx, update)
		}
		'error_message_wrapping' { return run_error_wrapping_visual_tests(state, cx, update) }
		'agent_thread_with_image' { return run_agent_thread_view_test(state, cx, update) }
		'breakpoint_hover' { return run_breakpoint_hover_visual_tests(state, cx, update) }
		'diff_review_button' { return run_diff_review_visual_tests(state, cx, update) }
		'thread_item_icon_decorations' {
			return run_thread_item_icon_decorations_visual_tests(state, cx, update)
		}
		'sidebar_duplicate_names' {
			return run_sidebar_duplicate_project_names_visual_tests(state, cx, update)
		}
		'tool_permissions_settings' { return run_tool_permissions_visual_tests(state, cx, update) }
		'settings_ui_subpage_auto_open' {
			return run_settings_ui_subpage_visual_tests(state, cx, update)
		}
		else { return error('unknown visual-test group: ${*name}') }
	}
}

// Platform entry points preserve the original macOS-only executable guard.
// Library algorithms and mocked native contracts remain testable everywhere.
// BEGIN ADAPTED SOURCE COMMENTS runner_main
// Source L1: Allow blocking process commands in this binary - it's a synchronous test runner
// Source L4: Visual Test Runner
// Source L5:
// Source L6: This binary runs visual regression tests for Zed's UI. It captures screenshots
// Source L7: of real Zed windows and compares them against baseline images.
// Source L8:
// Source L9: **Note: This tool is macOS-only** because it uses `VisualTestAppContext` which
// Source L10: depends on the macOS Metal renderer for accurate screenshot capture.
// Source L11:
// Source L12: ## How It Works
// Source L13:
// Source L14: This tool uses `VisualTestAppContext` which combines:
// Source L15: - Real Metal/compositor rendering for accurate screenshots
// Source L16: - Deterministic task scheduling via TestDispatcher
// Source L17: - Controllable time via `advance_clock` for testing time-based behaviors
// Source L18:
// Source L19: This approach:
// Source L20: - Does NOT require Screen Recording permission
// Source L21: - Does NOT require the window to be visible on screen
// Source L22: - Captures raw GPUI output without system window chrome
// Source L23: - Is fully deterministic - tooltips, animations, etc. work reliably
// Source L24:
// Source L25: ## Usage
// Source L26:
// Source L27: Run the visual tests:
// Source L28:   invoke visualtestrunner.runner_main from the native V -ownership launcher
// Source L29:
// Source L30: Update baseline images (when UI intentionally changes):
// Source L31:   UPDATE_BASELINE=1 invoke visualtestrunner.runner_main from the native V -ownership launcher
// Source L32:
// Source L33: ## Environment Variables
// Source L34:
// Source L35:   UPDATE_BASELINE - Set to update baseline images instead of comparing
// Source L36:   VISUAL_TEST_OUTPUT_DIR - Directory to save test output (default: target/visual_tests)
// Source L38: Stub main for non-macOS platforms
// END ADAPTED SOURCE COMMENTS
pub fn runner_main(api NativeApi, embedded_image []u8) int {
	$if !macos {
		eprintln('Visual test runner is only supported on macOS')
		return 1
	} $else {
		return macos_main(api, embedded_image)
	}
}

// BEGIN ADAPTED SOURCE COMMENTS macos_main
// Source L47: Set ZED_STATELESS early to prevent file system access to real config directories
// Source L48: This must be done before any code accesses zed_env_vars::ZED_STATELESS
// Source L49: SAFETY: We're at the start of main(), before any threads are spawned
// Source L60: Create a temporary directory for test files
// Source L61: Canonicalize the path to resolve symlinks (on macOS, /var -> /private/var)
// Source L62: which prevents "path does not exist" errors during worktree scanning
// Source L63: Use keep() to prevent auto-cleanup - background worktree tasks may still be running
// Source L64: when tests complete, so we let the OS clean up temp directories on process exit
// Source L73: Create test files in the real filesystem
// Source L78: Note: We don't delete temp_path here because background worktree tasks may still
// Source L79: be running. The directory will be cleaned up when the process exits or by the OS.
// END ADAPTED SOURCE COMMENTS
fn macos_main(api NativeApi, embedded_image []u8) int {
	// Must precede native context creation, global configuration and threads.
	os.setenv('ZED_STATELESS', '1', true)
	api.configure_logging() or {
		eprintln(err.msg())
		return 1
	}
	update := os.getenv_opt('UPDATE_BASELINE') != none
	path := temporary_project() or {
		eprintln('Failed to create temp directory: ${err}')
		return 1
	}
	create_test_files(&path) or {
		eprintln(err.msg())
		return 1
	}
	context_id := api.create_context() or {
		eprintln(err.msg())
		return 1
	}
	output := os.getenv_opt('VISUAL_TEST_OUTPUT_DIR') or { 'target/visual_tests'.to_owned() }
	manifest := os.getenv_opt('CARGO_MANIFEST_DIR') or { '.'.to_owned() }
	cx := new_context(new_host(context_id, api), output, manifest, embedded_image)
	run_visual_tests(path.clone(), update, &cx) or {
		eprintln('Visual tests failed: ${err}')
		return 1
	}
	// Kept temporary paths intentionally survive outstanding background work.
	return 0
}
