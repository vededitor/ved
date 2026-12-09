// vtest vflags: -ownership -enable-globals
module agentmodeselector

import sync.arc

__global (
	mode_current []string
	mode_saved []string
	mode_set []string
	mode_errors []string
	mode_empty bool
	mode_fail bool
	mode_releases int
	mode_task_releases int
)

struct Queue { mut: tasks []PendingMode }
fn (mut queue Queue) spawn(task PendingMode) { queue.tasks << task }
fn (mut queue Queue) finish_next() { queue.tasks.pop_left().complete() }
fn native_release(_ u64) { mode_releases++ }
fn task_release(_ u64) { mode_task_releases++ }
fn all_test_modes(_ u64) []Mode {
	if mode_empty { return []Mode{} }
	return [Mode{value: 'auto', name: 'Auto', description: 'Automatic mode'},
		Mode{value: 'manual', name: 'Manual'}, Mode{value: 'ask', name: 'Ask'}]
}
fn current_test_mode(_ u64) string { return mode_current.last().clone() }
fn wait_test_task(_ u64) ! { if mode_fail { return error('rejected') } }
fn log_test_task(_ u64, message &string) { mode_errors << message.clone() }
fn set_test_mode(_ u64, mode string) TaskApi {
	mode_current << mode.clone()
	mode_set << mode
	return TaskApi{id: 4, wait: wait_test_task, log_error: log_test_task, release: task_release}
}
fn set_test_default(_ u64, mode ?string, fs arc.Arc[NativeOwner]) {
	assert fs.get().id == 3
	if value := mode { mode_saved << value.clone() }
}
fn setup_selector() ModeSelector {
	mode_current = ['auto'.to_owned()]
	mode_saved = []string{}
	mode_set = []string{}
	mode_errors = []string{}
	mode_empty = false
	mode_fail = false
	mode_releases = 0
	mode_task_releases = 0
	return new_selector(arc.new(SessionApi{id: 1, all_modes: all_test_modes, current_mode: current_test_mode,
		set_mode: set_test_mode, release: native_release}),
		arc.new(ServerApi{id: 2, set_default_mode: set_test_default, release: native_release}),
		arc.new(NativeOwner{id: 3, release: native_release}))
}

fn test_saved_default_and_async_busy_state() {
	selector := setup_selector()
	mut queue := Queue{}
	selector.set_mode('manual'.to_owned(), mut queue)
	assert mode_saved == ['manual'] && mode_set == ['manual']
	assert selector.is_setting_mode() && selector.notification_count() == 1
	assert selector.render().disabled
	queue.finish_next()
	assert !selector.is_setting_mode() && selector.notification_count() == 2
	assert mode_task_releases == 1
}

fn test_mode_cycle_order_wrap_unknown_and_empty() {
	selector := setup_selector()
	mut queue := Queue{}
	for _ in 0 .. 3 { selector.cycle_mode(mut queue); queue.finish_next() }
	assert mode_set == ['manual', 'ask', 'auto']
	assert mode_saved == mode_set
	mode_current << 'unknown'.to_owned()
	assert selector.render().label == 'Unknown'
	selector.cycle_mode(mut queue)
	assert selector.mode() == 'manual'
	queue.finish_next()
	mode_empty = true
	selector.cycle_mode(mut queue)
	assert queue.tasks.len == 0
}

fn test_menu_actions_tooltips_and_deployment() {
	selector := setup_selector()
	menu := selector.build_context_menu(.left)
	assert menu.entries.len == 3
	assert menu.entries[0].selected
	assert menu.entries[0].documentation or { '' } == 'Automatic mode'
	assert menu.entries[0].documentation_side == .left
	assert menu.entries[1].documentation == none
	mut queue := Queue{}
	assert menu.entries[1].action.activate(mut queue)
	queue.finish_next()
	handle := selector.menu_handle()
	handle.set_deployed(true)
	plan := selector.render()
	assert plan.icon == 'chevron_up' && plan.label == 'Manual'
	assert plan.tooltip[0].action == 'ToggleProfileSelector'
	assert plan.tooltip[1].action == 'CycleModeSelector'
	assert plan.offset_y == -2 && plan.anchor == 'bottom_right'
	assert (plan.menu.open(.right) or { panic('expired') }).entries[1].selected
}

fn make_expired_continuations(mut queue Queue) ModeAction {
	selector := setup_selector()
	selector.set_mode('manual'.to_owned(), mut queue)
	menu := selector.build_context_menu(.left)
	return ModeAction{mode_id: 'ask'.to_owned(), target: menu.entries[0].action.target.clone()}
}

fn test_weak_completion_after_view_release_and_failure_logging() {
	mut queue := Queue{}
	action := make_expired_continuations(mut queue)
	assert mode_releases == 3
	assert !action.activate(mut queue)
	mode_fail = true
	queue.finish_next()
	assert mode_errors.len == 1 && mode_errors[0].contains('Failed to set session mode')
	assert mode_task_releases == 1
}

fn cancel_mode_scope() {
	selector := setup_selector()
	mut queue := Queue{}
	selector.set_mode('manual'.to_owned(), mut queue)
	assert queue.tasks.len == 1
}

fn test_canceling_queued_continuation_releases_task() {
	cancel_mode_scope()
	assert mode_releases == 3
	assert mode_task_releases == 1
}
