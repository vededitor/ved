// SPDX-License-Identifier: GPL-3.0-or-later
module visualtestrunner

pub enum ViewKind {
	empty
	error_wrapping
	thread_branch_names
	thread_icon_decorations
}

pub enum WorktreeKind {
	main
	linked
}

pub enum ThreadStatus {
	idle
	waiting_for_confirmation
	error
	running
}

pub struct WorktreeInfo implements IClone {
pub:
	name                ?string
	full_path           string
	highlight_positions []int
	kind                WorktreeKind
	branch_name         ?string
}

pub struct ThreadItem implements IClone {
pub:
	id        string
	title     string
	icon      string
	timestamp string
	added     ?int
	removed   ?int
	worktrees []WorktreeInfo
	notified  bool
	status    ThreadStatus
}

pub struct ThreadSection implements IClone {
pub:
	label        string
	item         ThreadItem
	label_size   string = 'small'
	label_color  string = 'muted'
	width_units  int    = 80
	border_units int    = 1
	border_color string = 'border_variant'
	background   string = 'panel_background'
}

pub struct Callout implements IClone {
pub:
	icon              string
	severity          string
	title             string
	description       string
	action_id         string
	action_label      string
	action_label_size string = 'small'
}

// The sibling UI adapter builds actual GPUI elements from this owned tree. No
// scenario-specific selection or render decisions are delegated to that bridge.
pub struct RenderView implements IClone {
pub:
	kind          ViewKind
	full_size     bool   = true
	background    string = 'background'
	padding_units int    = 4
	gap_units     int
	title         string
	title_size    string = 'large'
	title_color   string = 'default'
	callouts      []Callout
	sections      []ThreadSection
}

pub struct ErrorWrappingTestView {}

pub struct ThreadItemBranchNameTestView {}

pub struct ThreadItemIconDecorationsTestView {}

pub fn (_ &ErrorWrappingTestView) render() RenderView {
	long_error := 'Rate limit reached for gpt-5.2-codex in organization org-QmYpir6k6dkULKU1XUSN6pal on tokens per min (TPM): Limit 500000, Used 442480, Requested 59724. Please try again in 264ms. Visit https://platform.openai.com/account/rate-limits to learn more.'
	return RenderView{
		kind:      .error_wrapping
		gap_units: 4
		callouts:  [
			Callout{ icon: 'Warning', severity: 'Warning', title: long_error, description: 'Retrying. Next attempt in 4 seconds (Attempt 1 of 2).' },
			Callout{ icon: 'XCircle', severity: 'Error', title: 'An Error Happened', description: long_error, action_id: 'dismiss', action_label: 'Dismiss' },
			Callout{ icon: 'XCircle', severity: 'Error', title: long_error, action_id: 'retry', action_label: 'Retry' },
		]
	}
}

pub fn (_ &ThreadItemBranchNameTestView) render() RenderView {
	return RenderView{
		kind:      .thread_branch_names
		gap_units: 3
		title:     'ThreadItem Branch Names'
		sections:  [
			ThreadSection{ label: 'Linked worktree with branch (worktree / branch)', item: ThreadItem{ id: 'ti-linked-branch', title: 'Fix scrolling behavior', icon: 'AiClaude', timestamp: '5m', worktrees: [WorktreeInfo{ name: 'jade-glen', full_path: '/worktrees/jade-glen/zed', kind: .linked, branch_name: 'fix-scrolling' }] } },
			ThreadSection{ label: 'Linked worktree without branch (detached HEAD)', item: ThreadItem{ id: 'ti-linked-no-branch', title: 'Review worktree cleanup', icon: 'AiClaude', timestamp: '1h', worktrees: [WorktreeInfo{ name: 'focal-arrow', full_path: '/worktrees/focal-arrow/zed', kind: .linked }] } },
			ThreadSection{ label: 'Main worktree with branch (nothing shown)', item: ThreadItem{ id: 'ti-main-branch', title: 'Request for Long Classic Poem', icon: 'ZedAgent', timestamp: '2d', worktrees: [WorktreeInfo{ name: 'zed', full_path: '/projects/zed', branch_name: 'main' }] } },
			ThreadSection{ label: 'Main worktree without branch (nothing shown)', item: ThreadItem{ id: 'ti-main-no-branch', title: 'Simple greeting thread', icon: 'ZedAgent', timestamp: '3d', worktrees: [WorktreeInfo{ name: 'zed', full_path: '/projects/zed' }] } },
			ThreadSection{ label: 'Linked worktree where name matches branch', item: ThreadItem{ id: 'ti-same-name', title: 'Implement feature', icon: 'AiClaude', timestamp: '6d', worktrees: [WorktreeInfo{ name: 'stoic-reed', full_path: '/worktrees/stoic-reed/zed', kind: .linked, branch_name: 'stoic-reed' }] } },
			ThreadSection{ label: 'Manually opened linked worktree (main_path resolves to original repo)', item: ThreadItem{ id: 'ti-manual-linked', title: 'Robust Git Worktree Rollback', icon: 'ZedAgent', timestamp: '40m', worktrees: [WorktreeInfo{ name: 'focal-arrow', full_path: '/worktrees/focal-arrow/zed', kind: .linked, branch_name: 'persist-worktree-3-wiring' }] } },
			ThreadSection{ label: 'Linked worktree + branch + diff stats + timestamp', item: ThreadItem{ id: 'ti-linked-full', title: 'Full metadata with diff stats', icon: 'AiClaude', timestamp: '3w', added: 42, removed: 17, worktrees: [WorktreeInfo{ name: 'jade-glen', full_path: '/worktrees/jade-glen/zed', kind: .linked, branch_name: 'feature-branch' }] } },
			ThreadSection{ label: 'Long branch name truncation with diff stats', item: ThreadItem{ id: 'ti-long-branch', title: 'Overflow test with very long branch', icon: 'AiClaude', timestamp: '2d', added: 108, removed: 53, worktrees: [WorktreeInfo{ name: 'my-project', full_path: '/worktrees/my-project/zed', kind: .linked, branch_name: 'fix-very-long-branch-name-that-should-truncate' }] } },
			ThreadSection{ label: 'Main worktree with branch + diff stats + timestamp (branch hidden)', item: ThreadItem{ id: 'ti-main-full', title: 'Main worktree with everything', icon: 'ZedAgent', timestamp: '5m', added: 23, removed: 8, worktrees: [WorktreeInfo{ name: 'zed', full_path: '/projects/zed', branch_name: 'sidebar-show-branch-name' }] } },
		]
	}
}

pub fn (_ &ThreadItemIconDecorationsTestView) render() RenderView {
	return RenderView{
		kind:      .thread_icon_decorations
		gap_units: 3
		title:     'ThreadItem Icon Decorations'
		sections:  [
			ThreadSection{ label: 'No decoration (default idle)', item: ThreadItem{ id: 'ti-none', title: 'Default idle thread', timestamp: '1:00 AM' } },
			ThreadSection{ label: 'Blue dot (notified)', item: ThreadItem{ id: 'ti-done', title: 'Generation completed successfully', timestamp: '1:05 AM', notified: true } },
			ThreadSection{ label: 'Yellow triangle (waiting for confirmation)', item: ThreadItem{ id: 'ti-waiting', title: 'Waiting for user confirmation', timestamp: '1:10 AM', status: .waiting_for_confirmation } },
			ThreadSection{ label: 'Red X (error)', item: ThreadItem{ id: 'ti-error', title: 'Failed to connect to server', timestamp: '1:15 AM', status: .error } },
			ThreadSection{ label: 'Spinner (running)', item: ThreadItem{ id: 'ti-running', title: 'Generating response...', icon: 'AiClaude', timestamp: '1:20 AM', status: .running } },
			ThreadSection{ label: 'Spinner + yellow triangle (waiting for confirmation)', item: ThreadItem{ id: 'ti-running-waiting', title: 'Running but needs confirmation', icon: 'AiClaude', timestamp: '1:25 AM', status: .waiting_for_confirmation } },
		]
	}
}

fn run_view_test(name &string, width f32, height f32, view RenderView, cx &Context, update bool, context_message &string) !TestResult {
	window := cx.open_native_window(width, height, []Handle{}, []Handle{}, .custom_view, false, view) or { return error('${*context_message}: ${err}') }
	cx.park()!
	cx.call(Request{ op: .refresh_window, target: window.id() })!
	cx.park()!
	result := run_visual_test(name, &window, cx, update)!
	cx.log_call(Request{ op: .remove_window, target: window.id() })
	cx.park()!
	cx.settle(15, 100)!
	return result
}

pub fn run_thread_item_branch_name_visual_tests(_ &AppState, cx &Context, update bool) !TestResult {
	view := ThreadItemBranchNameTestView{}
	literal_24 := 'thread_item_branch_names'
	literal_25 := 'Failed to open thread item branch name test window'
	return run_view_test(&literal_24, 400, 1150, view.render(), cx, update, &literal_25)
}

pub fn run_thread_item_icon_decorations_visual_tests(_ &AppState, cx &Context, update bool) !TestResult {
	view := ThreadItemIconDecorationsTestView{}
	literal_26 := 'thread_item_icon_decorations'
	literal_27 := 'Failed to open thread item icon decorations test window'
	return run_view_test(&literal_26, 400, 600, view.render(), cx, update, &literal_27)
}

pub fn run_error_wrapping_visual_tests(_ &AppState, cx &Context, update bool) !TestResult {
	view := ErrorWrappingTestView{}
	literal_28 := 'error_message_wrapping'
	literal_29 := 'Failed to open error wrapping test window'
	return run_view_test(&literal_28, 500, 400, view.render(), cx, update, &literal_29)
}
