// SPDX-License-Identifier: GPL-3.0-or-later
module debuggerrunning

import sync.arc

// Imported GPUI, project, DAP, persistence and task boundaries.
pub struct Host {
pub:
	merge_non_null           fn (JsonValue, JsonValue) JsonValue              = missing_merge_non_null
	new_owner                fn () arc.Arc[debuggerrunning.Resource]          = missing_new_owner
	new_focus                fn () arc.Arc[debuggerrunning.Resource]          = missing_new_focus
	focus_handle             fn (&Resource) arc.Arc[debuggerrunning.Resource] = missing_focus_handle
	focus                    fn (&Resource, &Window)      = missing_focus
	contains_focus           fn (&Resource, &Window) bool = missing_contains_focus
	new_child                fn (ChildInit, &Window) arc.Arc[debuggerrunning.Resource] = missing_new_child
	new_subview              fn (SubView) arc.Arc[debuggerrunning.Resource]            = missing_new_subview
	new_terminal             fn (DebugTerminal) arc.Arc[debuggerrunning.Resource]      = missing_new_terminal
	subscribe_terminal_focus fn (&Resource, &Window) Resource = missing_subscribe_terminal_focus
	subscribe                fn (Observer, &Window) Resource  = missing_subscribe
	subscribe_pane           fn (&Resource, arc.Weak[debuggerrunning.Resource], &Window) Resource = missing_subscribe_pane
	new_pane                 fn (PaneOptions, &Window) arc.Arc[debuggerrunning.Resource]          = missing_new_pane
	configure_pane           fn (&Resource, PaneCallbacks)                                                    = missing_configure_pane
	has_search_callbacks     fn () bool                                                                       = missing_has_search_callbacks
	project_languages        fn (&Resource) arc.Arc[debuggerrunning.Resource]                                 = missing_project_languages
	pane_toolbar             fn (&Resource) arc.Arc[debuggerrunning.Resource]                                 = missing_pane_toolbar
	setup_search_bar         fn (arc.Arc[debuggerrunning.Resource], &Resource, &Window)                       = missing_setup_search_bar
	wrap_search_actions      fn (Element, arc.Arc[debuggerrunning.Resource]) Element                          = missing_wrap_search_actions
	new_group                fn (Axis, []arc.Arc[debuggerrunning.Resource]) arc.Arc[debuggerrunning.Resource] = missing_new_group
	group_panes              fn (&Resource) []arc.Arc[debuggerrunning.Resource]                       = missing_group_panes
	group_split              fn (&Resource, &Resource, &Resource, Direction)                          = missing_group_split
	group_remove             fn (&Resource, &Resource) bool                                           = missing_group_remove
	group_at_position        fn (&Resource, Point) []arc.Arc[debuggerrunning.Resource]                = missing_group_at_position
	group_in_direction       fn (&Resource, &Resource, Direction) []arc.Arc[debuggerrunning.Resource] = missing_group_in_direction
	group_invert             fn (&Resource) = missing_group_invert
	deserialize_layout       fn (SerializedLayout, bool, &RestoreContext, &Window, &Host) LayoutRestore = missing_deserialize_layout
	build_layout             fn (&Resource, Axis) SerializedLayout = missing_build_layout
	pane_snapshot            fn (&Resource) PaneSnapshot           = missing_pane_snapshot
	add_item                 fn (&Resource, arc.Arc[debuggerrunning.Resource], AddItemOptions, &Window) = missing_add_item
	remove_item              fn (&Resource, u64, bool, bool, &Window) = missing_remove_item
	activate_item            fn (&Resource, int, bool, bool, &Window) = missing_activate_item
	focus_active_item        fn (&Resource, &Window)                  = missing_focus_active_item
	set_zoomed               fn (&Resource, bool)                     = missing_set_zoomed
	clear_drag_split         fn (&Resource) = missing_clear_drag_split
	handle_tab_drop          fn (&Resource, &DraggedTab, int, bool, &Window)    = missing_handle_tab_drop
	move_item                fn (&Resource, &Resource, u64, int, bool, &Window) = missing_move_item
	item_snapshot            fn (&Resource) PaneItem = missing_item_snapshot
	item_tab_content         fn (&Resource, TabContentParams, &Window) Element  = missing_item_tab_content
	set_subview_host         fn (&Resource, arc.Weak[debuggerrunning.Resource]) = missing_set_subview_host
	render_subview_actions   fn (&Resource, &Host) Element                      = missing_render_subview_actions
	console_indicator        fn (&Resource) bool    = missing_console_indicator
	control_strip            fn (&Resource) Element = missing_control_strip
	terminal_view            fn (&Resource) []arc.Arc[debuggerrunning.Resource] = missing_terminal_view
	set_terminal_view        fn (&Resource, arc.Arc[debuggerrunning.Resource])  = missing_set_terminal_view
	kill_terminal_task       fn (&Resource) = missing_kill_terminal_task
	set_toolbar_active       fn (&Resource, []arc.Arc[debuggerrunning.Resource], &Window) = missing_set_toolbar_active
	render_pane              fn (&Resource, &Window) Element = missing_render_pane
	render_group             fn (&Resource, arc.Arc[debuggerrunning.Resource], arc.Weak[debuggerrunning.Resource], &Window) Element = missing_render_group
	theme                    fn () Theme                      = missing_theme
	notify                   fn ()                            = missing_notify
	log_error                fn (&string)                     = missing_log_error
	stop_drag                fn (&Window) bool                = missing_stop_drag
	propagate                fn ()                            = missing_propagate
	session_snapshot         fn (&Resource) SessionSnapshot   = missing_session_snapshot
	thread_status            fn (&Resource, i64) ThreadStatus = missing_thread_status
	disable_variables        fn (&Resource, bool)             = missing_disable_variables
	refresh_stack            fn (&Resource, bool, &Window)    = missing_refresh_stack
	opened_stack_frame       fn (&Resource) ?i64              = missing_opened_stack_frame
	go_to_stack_frame        fn (&Resource, i64, &Window) arc.Arc[debuggerrunning.Resource] = missing_go_to_stack_frame
	detach_task              fn (arc.Arc[debuggerrunning.Resource], bool)                   = missing_detach_task
	has_variable_menu        fn (&Resource) bool                              = missing_has_variable_menu
	stepping_granularity     fn () string                                     = missing_stepping_granularity
	session_command          fn (&Resource, SessionCommand)                   = missing_session_command
	shutdown_session         fn (&Resource) arc.Arc[debuggerrunning.Resource] = missing_shutdown_session
	quit_session             fn (&Resource) arc.Arc[debuggerrunning.Resource] = missing_quit_session
	await_shutdown           fn (&Resource) = missing_await_shutdown
	toggle_breakpoints       fn (&Resource) arc.Arc[debuggerrunning.Resource] = missing_toggle_breakpoints
	remove_active_position   fn (&Resource, u64) = missing_remove_active_position
	open_debug_panel         fn (&Resource, &Window) []arc.Arc[debuggerrunning.Resource] = missing_open_debug_panel
	activate_debug_session   fn (&Resource, u64, &Window)        = missing_activate_debug_session
	defer_panel              fn (ActivatePanelJob, &Window)      = missing_defer_panel
	defer_split              fn (DropSplitJob, &Window)          = missing_defer_split
	schedule_serialization   fn (SerializeJob, &Window) Resource = missing_schedule_serialization
	read_serialization       fn (&arc.Weak[debuggerrunning.Resource], &Host) !SerializationInput = missing_read_serialization
	write_layout             fn (&string, SerializedLayout, &Resource) !                         = missing_write_layout
	global_kvp               fn () []arc.Arc[debuggerrunning.Resource] = missing_global_kvp
	wait_millis              fn (int) = missing_wait_millis
	running_update           fn (&arc.Weak[debuggerrunning.Resource], RunningUpdate, &Window, &Host) ! = missing_running_update
	split_running            fn (&arc.Weak[debuggerrunning.Resource], SplitRequest, &Window, &Host) !arc.Arc[debuggerrunning.Resource] = missing_split_running
	workspace_direction      fn (&Resource, Direction, &Window)               = missing_workspace_direction
	workspace_project        fn (&Resource) arc.Arc[debuggerrunning.Resource] = missing_workspace_project
	project_snapshot         fn (&Resource) ProjectSnapshot                   = missing_project_snapshot
	dap_registry             fn () arc.Arc[debuggerrunning.Resource]          = missing_dap_registry
	process_id_placeholder   fn () string = missing_process_id_placeholder
	substitute_variables     fn (&string, &TaskContext) OptionalText                     = missing_substitute_variables
	resolve_path             fn (&string) string                                         = missing_resolve_path
	pick_process             fn (ProcessPickerRequest, &Window) ?i32                     = missing_pick_process
	find_adapter             fn (&Resource, &string) []arc.Arc[debuggerrunning.Resource] = missing_find_adapter
	request_kind             fn (&Resource, &JsonValue) !string = missing_request_kind
	find_task_template       fn (&arc.Weak[debuggerrunning.Resource], &[]arc.Arc[debuggerrunning.Resource], ?u64, &string) ![]TaskTemplate = missing_find_task_template
	resolve_task             fn (&TaskTemplate, &string, &TaskContext) []ResolvedTask = missing_resolve_task
	scenario_for_build       fn (&arc.Weak[debuggerrunning.Resource], TaskTemplate, string, string) !LocatedBuild = missing_scenario_for_build
	shell_command            fn (&Shell, bool, &OptionalText, &[]string) ShellCommand          = missing_shell_command
	save_for_task            fn (&arc.Weak[debuggerrunning.Resource], &string)                 = missing_save_for_task
	create_terminal_task     fn (&Resource, SpawnInTerminal) arc.Arc[debuggerrunning.Resource] = missing_create_terminal_task
	await_terminal           fn (&Resource) !arc.Arc[debuggerrunning.Resource]                 = missing_await_terminal
	new_terminal_view        fn (arc.Arc[debuggerrunning.Resource], arc.Weak[debuggerrunning.Resource], arc.Weak[debuggerrunning.Resource], &Window) !arc.Arc[debuggerrunning.Resource] = missing_new_terminal_view
	await_terminal_exit      fn (&Resource) !bool = missing_await_terminal_exit
	run_locator              fn (&arc.Weak[debuggerrunning.Resource], &string, SpawnInTerminal) !JsonValue = missing_run_locator
	config_from_zed          fn (&Resource, ZedDebugConfig) !DebugScenario = missing_config_from_zed
	terminal_shell           fn (&Resource, &OptionalText) Shell           = missing_terminal_shell
	terminal_pid             fn (&Resource) ?u32                  = missing_terminal_pid
	send_pid                 fn (&Resource, ?u32, OptionalText) ! = missing_send_pid
	spawn_terminal           fn (RunTerminalJob, &Window) arc.Arc[debuggerrunning.Resource] = missing_spawn_terminal
	start_session            fn (&Resource, StartSession, &Window) = missing_start_session
}

fn missing_new_owner() arc.Arc[debuggerrunning.Resource] {
	panic('debuggerrunning: imported new_owner is not installed')
}

fn missing_new_focus() arc.Arc[debuggerrunning.Resource] {
	panic('debuggerrunning: imported new_focus is not installed')
}

fn missing_focus_handle(_resource &Resource) arc.Arc[debuggerrunning.Resource] {
	panic('debuggerrunning: imported focus_handle is not installed')
}

fn missing_focus(_focus &Resource, _window &Window) {
	panic('debuggerrunning: imported focus is not installed')
}

fn missing_contains_focus(_focus &Resource, _window &Window) bool {
	panic('debuggerrunning: imported contains_focus is not installed')
}

fn missing_new_child(_child ChildInit, _window &Window) arc.Arc[debuggerrunning.Resource] {
	panic('debuggerrunning: imported new_child is not installed')
}

fn missing_new_subview(_view SubView) arc.Arc[debuggerrunning.Resource] {
	panic('debuggerrunning: imported new_subview is not installed')
}

fn missing_new_terminal(_terminal DebugTerminal) arc.Arc[debuggerrunning.Resource] {
	panic('debuggerrunning: imported new_terminal is not installed')
}

fn missing_subscribe_terminal_focus(_focus &Resource, _window &Window) Resource {
	panic('debuggerrunning: imported subscribe_terminal_focus is not installed')
}

fn missing_subscribe(_observer Observer, _window &Window) Resource {
	panic('debuggerrunning: imported subscribe is not installed')
}

fn missing_subscribe_pane(_pane &Resource, _running arc.Weak[debuggerrunning.Resource], _window &Window) Resource {
	panic('debuggerrunning: imported subscribe_pane is not installed')
}

fn missing_new_pane(_options PaneOptions, _window &Window) arc.Arc[debuggerrunning.Resource] {
	panic('debuggerrunning: imported new_pane is not installed')
}

fn missing_configure_pane(_pane &Resource, _callbacks PaneCallbacks) {
	panic('debuggerrunning: imported configure_pane is not installed')
}

fn missing_has_search_callbacks() bool {
	panic('debuggerrunning: imported has_search_callbacks is not installed')
}

fn missing_project_languages(_project &Resource) arc.Arc[debuggerrunning.Resource] {
	panic('debuggerrunning: imported project_languages is not installed')
}

fn missing_pane_toolbar(_pane &Resource) arc.Arc[debuggerrunning.Resource] {
	panic('debuggerrunning: imported pane_toolbar is not installed')
}

fn missing_setup_search_bar(_languages arc.Arc[debuggerrunning.Resource], _toolbar &Resource, _window &Window) {
	panic('debuggerrunning: imported setup_search_bar is not installed')
}

fn missing_wrap_search_actions(_element Element, _pane arc.Arc[debuggerrunning.Resource]) Element {
	panic('debuggerrunning: imported wrap_search_actions is not installed')
}

fn missing_new_group(_axis Axis, _panes []arc.Arc[debuggerrunning.Resource]) arc.Arc[debuggerrunning.Resource] {
	panic('debuggerrunning: imported new_group is not installed')
}

fn missing_group_panes(_group &Resource) []arc.Arc[debuggerrunning.Resource] {
	panic('debuggerrunning: imported group_panes is not installed')
}

fn missing_group_split(_group &Resource, _current &Resource, _new_pane &Resource, _direction Direction) {
	panic('debuggerrunning: imported group_split is not installed')
}

fn missing_group_remove(_group &Resource, _pane &Resource) bool {
	panic('debuggerrunning: imported group_remove is not installed')
}

fn missing_group_at_position(_group &Resource, _position Point) []arc.Arc[debuggerrunning.Resource] {
	panic('debuggerrunning: imported group_at_position is not installed')
}

fn missing_group_in_direction(_group &Resource, _pane &Resource, _direction Direction) []arc.Arc[debuggerrunning.Resource] {
	panic('debuggerrunning: imported group_in_direction is not installed')
}

fn missing_group_invert(_group &Resource) {
	panic('debuggerrunning: imported group_invert is not installed')
}

fn missing_deserialize_layout(_layout SerializedLayout, _invert bool, _running &RestoreContext, _window &Window, _host &Host) LayoutRestore {
	panic('debuggerrunning: imported deserialize_layout is not installed')
}

fn missing_build_layout(_group &Resource, _axis Axis) SerializedLayout {
	panic('debuggerrunning: imported build_layout is not installed')
}

fn missing_pane_snapshot(_pane &Resource) PaneSnapshot {
	panic('debuggerrunning: imported pane_snapshot is not installed')
}

fn missing_add_item(_pane &Resource, _item arc.Arc[debuggerrunning.Resource], _options AddItemOptions, _window &Window) {
	panic('debuggerrunning: imported add_item is not installed')
}

fn missing_remove_item(_pane &Resource, _id u64, _activate bool, _emit bool, _window &Window) {
	panic('debuggerrunning: imported remove_item is not installed')
}

fn missing_activate_item(_pane &Resource, _index int, _focus bool, _history bool, _window &Window) {
	panic('debuggerrunning: imported activate_item is not installed')
}

fn missing_focus_active_item(_pane &Resource, _window &Window) {
	panic('debuggerrunning: imported focus_active_item is not installed')
}

fn missing_set_zoomed(_pane &Resource, _zoomed bool) {
	panic('debuggerrunning: imported set_zoomed is not installed')
}

fn missing_clear_drag_split(_pane &Resource) {
	panic('debuggerrunning: imported clear_drag_split is not installed')
}

fn missing_handle_tab_drop(_pane &Resource, _tab &DraggedTab, _index int, _split bool, _window &Window) {
	panic('debuggerrunning: imported handle_tab_drop is not installed')
}

fn missing_move_item(_source &Resource, _target &Resource, _id u64, _index int, _activate bool, _window &Window) {
	panic('debuggerrunning: imported move_item is not installed')
}

fn missing_item_snapshot(_item &Resource) PaneItem {
	panic('debuggerrunning: imported item_snapshot is not installed')
}

fn missing_item_tab_content(_item &Resource, _params TabContentParams, _window &Window) Element {
	panic('debuggerrunning: imported item_tab_content is not installed')
}

fn missing_set_subview_host(_item &Resource, _pane arc.Weak[debuggerrunning.Resource]) {
	panic('debuggerrunning: imported set_subview_host is not installed')
}

fn missing_render_subview_actions(_item &Resource, _host &Host) Element {
	panic('debuggerrunning: imported render_subview_actions is not installed')
}

fn missing_console_indicator(_console &Resource) bool {
	panic('debuggerrunning: imported console_indicator is not installed')
}

fn missing_control_strip(_view &Resource) Element {
	panic('debuggerrunning: imported control_strip is not installed')
}

fn missing_terminal_view(_debug_terminal &Resource) []arc.Arc[debuggerrunning.Resource] {
	panic('debuggerrunning: imported terminal_view is not installed')
}

fn missing_set_terminal_view(_debug_terminal &Resource, _terminal arc.Arc[debuggerrunning.Resource]) {
	panic('debuggerrunning: imported set_terminal_view is not installed')
}

fn missing_kill_terminal_task(_terminal_view &Resource) {
	panic('debuggerrunning: imported kill_terminal_task is not installed')
}

fn missing_set_toolbar_active(_toolbar &Resource, _item []arc.Arc[debuggerrunning.Resource], _window &Window) {
	panic('debuggerrunning: imported set_toolbar_active is not installed')
}

fn missing_render_pane(_pane &Resource, _window &Window) Element {
	panic('debuggerrunning: imported render_pane is not installed')
}

fn missing_render_group(_group &Resource, _active arc.Arc[debuggerrunning.Resource], _workspace arc.Weak[debuggerrunning.Resource], _window &Window) Element {
	panic('debuggerrunning: imported render_group is not installed')
}

fn missing_theme() Theme { panic('debuggerrunning: imported theme is not installed') }

fn missing_notify() { panic('debuggerrunning: imported notify is not installed') }

fn missing_log_error(_message &string) {
	panic('debuggerrunning: imported log_error is not installed')
}

fn missing_stop_drag(_window &Window) bool {
	panic('debuggerrunning: imported stop_drag is not installed')
}

fn missing_propagate() { panic('debuggerrunning: imported propagate is not installed') }

fn missing_session_snapshot(_session &Resource) SessionSnapshot {
	panic('debuggerrunning: imported session_snapshot is not installed')
}

fn missing_thread_status(_session &Resource, _thread i64) ThreadStatus {
	panic('debuggerrunning: imported thread_status is not installed')
}

fn missing_disable_variables(_variables &Resource, _disabled bool) {
	panic('debuggerrunning: imported disable_variables is not installed')
}

fn missing_refresh_stack(_stack &Resource, _open bool, _window &Window) {
	panic('debuggerrunning: imported refresh_stack is not installed')
}

fn missing_opened_stack_frame(_stack &Resource) ?i64 {
	panic('debuggerrunning: imported opened_stack_frame is not installed')
}

fn missing_go_to_stack_frame(_stack &Resource, _frame i64, _window &Window) arc.Arc[debuggerrunning.Resource] {
	panic('debuggerrunning: imported go_to_stack_frame is not installed')
}

fn missing_detach_task(_task arc.Arc[debuggerrunning.Resource], _log_errors bool) {
	panic('debuggerrunning: imported detach_task is not installed')
}

fn missing_has_variable_menu(_variables &Resource) bool {
	panic('debuggerrunning: imported has_variable_menu is not installed')
}

fn missing_stepping_granularity() string {
	panic('debuggerrunning: imported stepping_granularity is not installed')
}

fn missing_session_command(_session &Resource, _command SessionCommand) {
	panic('debuggerrunning: imported session_command is not installed')
}

fn missing_shutdown_session(_session &Resource) arc.Arc[debuggerrunning.Resource] {
	panic('debuggerrunning: imported shutdown_session is not installed')
}

fn missing_quit_session(_session &Resource) arc.Arc[debuggerrunning.Resource] {
	panic('debuggerrunning: imported quit_session is not installed')
}

fn missing_await_shutdown(_task &Resource) {
	panic('debuggerrunning: imported await_shutdown is not installed')
}

fn missing_toggle_breakpoints(_session &Resource) arc.Arc[debuggerrunning.Resource] {
	panic('debuggerrunning: imported toggle_breakpoints is not installed')
}

fn missing_remove_active_position(_workspace &Resource, _session_id u64) {
	panic('debuggerrunning: imported remove_active_position is not installed')
}

fn missing_open_debug_panel(_workspace &Resource, _window &Window) []arc.Arc[debuggerrunning.Resource] {
	panic('debuggerrunning: imported open_debug_panel is not installed')
}

fn missing_activate_debug_session(_panel &Resource, _session_id u64, _window &Window) {
	panic('debuggerrunning: imported activate_debug_session is not installed')
}

fn missing_defer_panel(_job ActivatePanelJob, _window &Window) {
	panic('debuggerrunning: imported defer_panel is not installed')
}

fn missing_defer_split(_job DropSplitJob, _window &Window) {
	panic('debuggerrunning: imported defer_split is not installed')
}

fn missing_schedule_serialization(_job SerializeJob, _window &Window) Resource {
	panic('debuggerrunning: imported schedule_serialization is not installed')
}

fn missing_read_serialization(_running &arc.Weak[debuggerrunning.Resource], _host &Host) !SerializationInput {
	panic('debuggerrunning: imported read_serialization is not installed')
}

fn missing_write_layout(_adapter &string, _layout SerializedLayout, _store &Resource) ! {
	panic('debuggerrunning: imported write_layout is not installed')
}

fn missing_global_kvp() []arc.Arc[debuggerrunning.Resource] {
	panic('debuggerrunning: imported global_kvp is not installed')
}

fn missing_wait_millis(_millis int) {
	panic('debuggerrunning: imported wait_millis is not installed')
}

fn missing_running_update(_running &arc.Weak[debuggerrunning.Resource], _update RunningUpdate, _window &Window, _host &Host) ! {
	panic('debuggerrunning: imported running_update is not installed')
}

fn missing_split_running(_running &arc.Weak[debuggerrunning.Resource], _request SplitRequest, _window &Window, _host &Host) !arc.Arc[debuggerrunning.Resource] {
	panic('debuggerrunning: imported split_running is not installed')
}

fn missing_workspace_direction(_workspace &Resource, _direction Direction, _window &Window) {
	panic('debuggerrunning: imported workspace_direction is not installed')
}

fn missing_workspace_project(_workspace &Resource) arc.Arc[debuggerrunning.Resource] {
	panic('debuggerrunning: imported workspace_project is not installed')
}

fn missing_project_snapshot(_project &Resource) ProjectSnapshot {
	panic('debuggerrunning: imported project_snapshot is not installed')
}

fn missing_dap_registry() arc.Arc[debuggerrunning.Resource] {
	panic('debuggerrunning: imported dap_registry is not installed')
}

fn missing_process_id_placeholder() string {
	panic('debuggerrunning: imported process_id_placeholder is not installed')
}

fn missing_substitute_variables(_text &string, _context &TaskContext) OptionalText {
	panic('debuggerrunning: imported substitute_variables is not installed')
}

fn missing_resolve_path(_path &string) string {
	panic('debuggerrunning: imported resolve_path is not installed')
}

fn missing_pick_process(_request ProcessPickerRequest, _window &Window) ?i32 {
	panic('debuggerrunning: imported pick_process is not installed')
}

fn missing_find_adapter(_registry &Resource, _name &string) []arc.Arc[debuggerrunning.Resource] {
	panic('debuggerrunning: imported find_adapter is not installed')
}

fn missing_request_kind(_adapter &Resource, _config &JsonValue) !string {
	panic('debuggerrunning: imported request_kind is not installed')
}

fn missing_find_task_template(_store &arc.Weak[debuggerrunning.Resource], _buffer &[]arc.Arc[debuggerrunning.Resource], _worktree ?u64, _label &string) ![]TaskTemplate {
	panic('debuggerrunning: imported find_task_template is not installed')
}

fn missing_resolve_task(_template &TaskTemplate, _id &string, _context &TaskContext) []ResolvedTask {
	panic('debuggerrunning: imported resolve_task is not installed')
}

fn missing_scenario_for_build(_store &arc.Weak[debuggerrunning.Resource], _task TaskTemplate, _adapter string, _label string) !LocatedBuild {
	panic('debuggerrunning: imported scenario_for_build is not installed')
}

fn missing_shell_command(_shell &Shell, _windows bool, _command &OptionalText, _args &[]string) ShellCommand {
	panic('debuggerrunning: imported shell_command is not installed')
}

fn missing_save_for_task(_workspace &arc.Weak[debuggerrunning.Resource], _save &string) {
	panic('debuggerrunning: imported save_for_task is not installed')
}

fn missing_create_terminal_task(_project &Resource, _task SpawnInTerminal) arc.Arc[debuggerrunning.Resource] {
	panic('debuggerrunning: imported create_terminal_task is not installed')
}

fn missing_await_terminal(_task &Resource) !arc.Arc[debuggerrunning.Resource] {
	panic('debuggerrunning: imported await_terminal is not installed')
}

fn missing_new_terminal_view(_terminal arc.Arc[debuggerrunning.Resource], _workspace arc.Weak[debuggerrunning.Resource], _project arc.Weak[debuggerrunning.Resource], _window &Window) !arc.Arc[debuggerrunning.Resource] {
	panic('debuggerrunning: imported new_terminal_view is not installed')
}

fn missing_await_terminal_exit(_terminal &Resource) !bool {
	panic('debuggerrunning: imported await_terminal_exit is not installed')
}

fn missing_run_locator(_store &arc.Weak[debuggerrunning.Resource], _locator &string, _task SpawnInTerminal) !JsonValue {
	panic('debuggerrunning: imported run_locator is not installed')
}

fn missing_config_from_zed(_adapter &Resource, _config ZedDebugConfig) !DebugScenario {
	panic('debuggerrunning: imported config_from_zed is not installed')
}

fn missing_terminal_shell(_project &Resource, _cwd &OptionalText) Shell {
	panic('debuggerrunning: imported terminal_shell is not installed')
}

fn missing_terminal_pid(_terminal &Resource) ?u32 {
	panic('debuggerrunning: imported terminal_pid is not installed')
}

fn missing_send_pid(_sender &Resource, _pid ?u32, _failure OptionalText) ! {
	panic('debuggerrunning: imported send_pid is not installed')
}

fn missing_spawn_terminal(_job RunTerminalJob, _window &Window) arc.Arc[debuggerrunning.Resource] {
	panic('debuggerrunning: imported spawn_terminal is not installed')
}

fn missing_start_session(_workspace &Resource, _request StartSession, _window &Window) {
	panic('debuggerrunning: imported start_session is not installed')
}

fn missing_merge_non_null(_source JsonValue, _target JsonValue) JsonValue {
	panic('debuggerrunning: imported merge_non_null is not installed')
}
