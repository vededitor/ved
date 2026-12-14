// vtest vflags: -ownership
module replmenu
import sync.arc

fn release_test_session(_ u64) {}
struct TestServices {
pub mut:
 execution ExecutionState
 phase KernelPhase
 refreshes int
 actions []Action
 assigned_install bool
 assigned_name string
 url string
 advanced bool
}
fn (s &TestServices) snapshot(_ u64) !SessionSnapshot {
 return SessionSnapshot{spec: KernelSpecification{key: 'python', name: 'Python', language: 'python', has_ipykernel: true}, phase: s.phase, execution: s.execution, status: if s.execution == .busy { 'Busy' } else { 'Idle' }, connected: true, other_state: 'custom'}
}
fn (mut s TestServices) refresh_python_kernelspecs(_ u64, _ u64) ! { s.refreshes++ }
fn (mut s TestServices) dispatch(action Action, _ u64, advance bool) ! { s.actions << action; s.advanced = advance }
fn (mut s TestServices) assign_kernelspec(spec KernelSpecification, _ u64, install bool) ! { s.assigned_install = install; s.assigned_name = spec.name.clone() }
fn (mut s TestServices) open_url(url string) ! { s.url = url }

fn test_all_kernel_execution_states_and_transitions() {
 mut service := TestServices{}
 for execution in [ExecutionState.idle, .busy, .unknown, .starting, .restarting, .terminating, .auto_restarting, .dead, .other] {
  service.execution = execution
  snapshot := service.snapshot(1)!
  state := session_state(&snapshot)
  assert state.kernel_name == 'Python' && state.kernel_language == 'python'
  if execution == .idle { assert state.tooltip == 'Run code on Python (python)' && (state.indicator or { Color.default }) == Color.success && !state.popover_disabled }
  else if execution == .busy { assert state.tooltip == 'Interrupt Python (python)' && state.icon_is_animating && !state.popover_disabled && state.indicator == none }
  else if execution == .dead { assert state.status == 'Shutdown' && !state.popover_disabled && state.tooltip == 'Nothing running' }
  else { assert state.popover_disabled && state.icon_color == .muted && (state.indicator or { Color.default }) == Color.muted }
 }
 for phase in [KernelPhase.restarting, .starting, .shutting_down, .shutdown, .errored] {
  service.phase = phase
  snapshot := service.snapshot(1)!
  state := session_state(&snapshot)
  if phase == .errored { assert (state.indicator or { Color.default }) == Color.error && !state.popover_disabled }
  else if phase == .shutdown { assert state.tooltip == 'Nothing running' }
  else { assert state.popover_disabled }
 }
}
fn test_active_menu_keeps_owner_and_reloads_dropdown_status() {
 owner := arc.new(SessionOwner{id: 4, release: release_test_session})
 context := Context{enabled: true, editor_id: 8, workspace_exists: true, project_id: 2, worktree_id: 9, selection_count: 1, latest_selection_empty: false, support: .active, session: owner.clone()}
 bar := QuickActionBar{}
 mut service := TestServices{}
 menu := bar.render_repl_menu(&context, mut service)!
 assert menu.kind == .active && menu.has_nonempty_selection && service.refreshes == 1
 assert menu.selector.label == 'Python' && owner.strong_count() == 3
 service.execution = .busy
 rows := menu.open_dropdown(&service)!
 assert rows[1].label == 'Busy' && rows[3].label == 'Run Selection'
 assert (rows.last().action or { Action.run }) == Action.view_sessions
 menu.click(mut service)!
 assert service.actions == [Action.run] && !service.advanced
 menu.activate(.run, mut service)!
 assert service.advanced
 menu.selector.select(KernelSpecification{name: 'new', has_ipykernel: false}, mut service)!
 assert service.assigned_install && service.assigned_name == 'new'
}
fn test_hidden_launch_setup_and_empty_selector() {
 bar := QuickActionBar{}
 mut service := TestServices{}
 hidden := bar.render_repl_menu(&Context{}, mut service)!
 assert hidden.kind == .hidden
 collab := Context{enabled: true, editor_id: 4, workspace_exists: true, project_via_collab: true, support: .requires_setup}
 assert bar.render_repl_menu(&collab, mut service)!.kind == .hidden
 launch := Context{enabled: true, editor_id: 4, workspace_exists: true, support: .inactive, inactive_spec: KernelSpecification{name: 'Julia'}}
 launch_menu := bar.render_repl_menu(&launch, mut service)!
 assert launch_menu.kind == .launch && launch_menu.state.tooltip == 'Start REPL for Julia'
 assert !launch_menu.selector.visible
 setup := Context{enabled: true, editor_id: 4, workspace_exists: true, support: .requires_setup, setup_language: 'R'}
 setup_menu := bar.render_repl_menu(&setup, mut service)!
 assert setup_menu.state.tooltip == 'Setup Zed REPL for R' && setup_menu.setup_square
 setup_menu.click(mut service)!
 assert service.url == 'https://zed.dev/docs/repl#installation'
}
