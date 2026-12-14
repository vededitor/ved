// SPDX-License-Identifier: GPL-3.0-or-later
module replsession

import json2

// Typed placeholders for imported GPUI/editor/kernel/protocol operations.
// Owning task and event inputs transfer to the host; borrowed values cannot
// escape a call. Host callbacks apply SessionUpdate synchronously after a
// successful weak upgrade and cancel/drop every retained owner on release.
pub struct NativeApi implements IClone {
pub mut:
	empty_subscription         fn () Entity = missing_empty_subscription
	subscribe_buffer           fn (&Entity, &WeakEntity, BufferEventHandler) Entity = missing_subscribe_buffer
	setup_editor_actions       fn (&Entity, WeakEntity)                            = missing_setup_editor_actions
	editor_workspace           fn (&Entity) ?Entity                                = missing_editor_workspace
	editor_buffer              fn (&Entity) Entity                                 = missing_editor_buffer
	buffer_snapshot            fn (&Entity) BufferSnapshot                         = missing_buffer_snapshot
	anchor_to_point            fn (Anchor, &BufferSnapshot) Point                  = missing_anchor_to_point
	anchor_to_offset           fn (Anchor, &BufferSnapshot) u64                    = missing_anchor_to_offset
	anchor_valid               fn (Anchor, &BufferSnapshot) bool                   = missing_anchor_valid
	anchor_before              fn (&BufferSnapshot, Point) Anchor                  = missing_anchor_before
	anchor_after               fn (&BufferSnapshot, Point) Anchor                  = missing_anchor_after
	range_overlaps             fn (AnchorRange, AnchorRange, &BufferSnapshot) bool = missing_range_overlaps
	range_includes             fn (AnchorRange, Anchor, &BufferSnapshot) bool      = missing_range_includes
	edit_buffer                fn (&Entity, TextEdit)                  = missing_edit_buffer
	insert_block               fn (&Entity, BlockProperties) u64       = missing_insert_block
	remove_blocks              fn (&Entity, []u64)                     = missing_remove_blocks
	splice_inlays              fn (&Entity, []u64, []Inlay)            = missing_splice_inlays
	insert_gutter_highlight    fn (&Entity, AnchorRange)               = missing_insert_gutter_highlight
	remove_gutter_highlights   fn (&Entity, []AnchorRange)             = missing_remove_gutter_highlights
	clear_gutter_highlights    fn (&Entity)                            = missing_clear_gutter_highlights
	move_selection             fn (&Entity, Anchor, f32)               = missing_move_selection
	new_execution_view         fn (ExecutionStatus, WeakEntity) Entity = missing_new_execution_view
	execution_status           fn (&Entity) ExecutionStatus            = missing_execution_status
	set_execution_status       fn (&Entity, ExecutionStatus)           = missing_set_execution_status
	notify_execution           fn (&Entity)                                            = missing_notify_execution
	handle_input_request       fn (&Entity, &Message)                                  = missing_handle_input_request
	push_message               fn (&Entity, &MessageContent)                           = missing_push_message
	update_display_data        fn (&Entity, &map[string]json2.Any, string)             = missing_update_display_data
	subscribe_execution        fn (&Entity, &WeakEntity, ExecutionSubscription) Entity = missing_subscribe_execution
	editor_project             fn (&Entity) ?Entity = missing_editor_project
	project_first_root         fn (&Entity) ?string = missing_project_first_root
	editor_working_directory   fn (&Entity) ?string = missing_editor_working_directory
	temporary_directory        fn () string         = missing_temporary_directory
	python_env_local_spec      fn (&KernelSpecification) KernelSpecification = missing_python_env_local_spec
	begin_kernel_launch        fn (LaunchRequest) !Entity                    = missing_begin_kernel_launch
	poll_kernel_launch         fn (&Entity) !KernelPoll                      = missing_poll_kernel_launch
	spawn_start                fn (KernelStartTask) Entity                   = missing_spawn_start
	detach_execution           fn (QueuedExecutionTask)                      = missing_detach_execution
	force_shutdown             fn (mut RunningKernel) Entity                 = missing_force_shutdown
	poll_forced_shutdown       fn (&Entity) !bool                     = missing_poll_forced_shutdown
	begin_timer                fn (u64) Entity                        = missing_begin_timer
	poll_timer                 fn (&Entity) bool                      = missing_poll_timer
	detach_lifecycle           fn (LifecycleTask)                     = missing_detach_lifecycle
	update_session             fn (&WeakEntity, SessionUpdate) bool   = missing_update_session
	send_request               fn (&Entity, Message) !                = missing_send_request
	send_stdin                 fn (&Entity, Message) !                = missing_send_stdin
	new_message                fn (MessageContent) Message            = missing_new_message
	new_child_message          fn (MessageContent, &Message) Message  = missing_new_child_message
	kernel_info                fn (&RunningKernel) ?KernelInfo        = missing_kernel_info
	kernel_execution_state     fn (&RunningKernel) ExecutionState     = missing_kernel_execution_state
	set_kernel_execution_state fn (mut RunningKernel, ExecutionState) = missing_set_kernel_execution_state
	set_kernel_info            fn (mut RunningKernel, &KernelInfo)    = missing_set_kernel_info
	kernel_status              fn (&Kernel) string                    = missing_kernel_status
	telemetry                  fn (string, string, string)            = missing_telemetry
	emit_shutdown              fn (&WeakEntity, WeakEntity)           = missing_emit_shutdown
	notify                     fn (&WeakEntity)                       = missing_notify
	log_error                  fn (string) = missing_log_error
	log_debug                  fn (string) = missing_log_debug
}

fn missing_empty_subscription() Entity {
	panic('external REPL API `empty_subscription` is not connected')
}

fn missing_subscribe_buffer(_ &Entity, _ &WeakEntity, _ BufferEventHandler) Entity {
	panic('external REPL API `subscribe_buffer` is not connected')
}

fn missing_setup_editor_actions(_ &Entity, _ WeakEntity) {
	panic('external REPL API `setup_editor_actions` is not connected')
}

fn missing_editor_workspace(_ &Entity) ?Entity {
	panic('external REPL API `editor_workspace` is not connected')
}

fn missing_editor_buffer(_ &Entity) Entity {
	panic('external REPL API `editor_buffer` is not connected')
}

fn missing_buffer_snapshot(_ &Entity) BufferSnapshot {
	panic('external REPL API `buffer_snapshot` is not connected')
}

fn missing_anchor_to_point(_ Anchor, _ &BufferSnapshot) Point {
	panic('external REPL API `anchor_to_point` is not connected')
}

fn missing_anchor_to_offset(_ Anchor, _ &BufferSnapshot) u64 {
	panic('external REPL API `anchor_to_offset` is not connected')
}

fn missing_anchor_valid(_ Anchor, _ &BufferSnapshot) bool {
	panic('external REPL API `anchor_valid` is not connected')
}

fn missing_anchor_before(_ &BufferSnapshot, _ Point) Anchor {
	panic('external REPL API `anchor_before` is not connected')
}

fn missing_anchor_after(_ &BufferSnapshot, _ Point) Anchor {
	panic('external REPL API `anchor_after` is not connected')
}

fn missing_range_overlaps(_ AnchorRange, _ AnchorRange, _ &BufferSnapshot) bool {
	panic('external REPL API `range_overlaps` is not connected')
}

fn missing_range_includes(_ AnchorRange, _ Anchor, _ &BufferSnapshot) bool {
	panic('external REPL API `range_includes` is not connected')
}

fn missing_edit_buffer(_ &Entity, _ TextEdit) {
	panic('external REPL API `edit_buffer` is not connected')
}

fn missing_insert_block(_ &Entity, _ BlockProperties) u64 {
	panic('external REPL API `insert_block` is not connected')
}

fn missing_remove_blocks(_ &Entity, _ []u64) {
	panic('external REPL API `remove_blocks` is not connected')
}

fn missing_splice_inlays(_ &Entity, _ []u64, _ []Inlay) {
	panic('external REPL API `splice_inlays` is not connected')
}

fn missing_insert_gutter_highlight(_ &Entity, _ AnchorRange) {
	panic('external REPL API `insert_gutter_highlight` is not connected')
}

fn missing_remove_gutter_highlights(_ &Entity, _ []AnchorRange) {
	panic('external REPL API `remove_gutter_highlights` is not connected')
}

fn missing_clear_gutter_highlights(_ &Entity) {
	panic('external REPL API `clear_gutter_highlights` is not connected')
}

fn missing_move_selection(_ &Entity, _ Anchor, _ f32) {
	panic('external REPL API `move_selection` is not connected')
}

fn missing_new_execution_view(_ ExecutionStatus, _ WeakEntity) Entity {
	panic('external REPL API `new_execution_view` is not connected')
}

fn missing_execution_status(_ &Entity) ExecutionStatus {
	panic('external REPL API `execution_status` is not connected')
}

fn missing_set_execution_status(_ &Entity, _ ExecutionStatus) {
	panic('external REPL API `set_execution_status` is not connected')
}

fn missing_notify_execution(_ &Entity) {
	panic('external REPL API `notify_execution` is not connected')
}

fn missing_handle_input_request(_ &Entity, _ &Message) {
	panic('external REPL API `handle_input_request` is not connected')
}

fn missing_push_message(_ &Entity, _ &MessageContent) {
	panic('external REPL API `push_message` is not connected')
}

fn missing_update_display_data(_ &Entity, _ &map[string]json2.Any, _ string) {
	panic('external REPL API `update_display_data` is not connected')
}

fn missing_subscribe_execution(_ &Entity, _ &WeakEntity, _ ExecutionSubscription) Entity {
	panic('external REPL API `subscribe_execution` is not connected')
}

fn missing_editor_project(_ &Entity) ?Entity {
	panic('external REPL API `editor_project` is not connected')
}

fn missing_project_first_root(_ &Entity) ?string {
	panic('external REPL API `project_first_root` is not connected')
}

fn missing_editor_working_directory(_ &Entity) ?string {
	panic('external REPL API `editor_working_directory` is not connected')
}

fn missing_temporary_directory() string {
	panic('external REPL API `temporary_directory` is not connected')
}

fn missing_python_env_local_spec(_ &KernelSpecification) KernelSpecification {
	panic('external REPL API `python_env_local_spec` is not connected')
}

fn missing_begin_kernel_launch(_ LaunchRequest) !Entity {
	panic('external REPL API `begin_kernel_launch` is not connected')
}

fn missing_poll_kernel_launch(_ &Entity) !KernelPoll {
	panic('external REPL API `poll_kernel_launch` is not connected')
}

fn missing_spawn_start(_ KernelStartTask) Entity {
	panic('external REPL API `spawn_start` is not connected')
}

fn missing_detach_execution(_ QueuedExecutionTask) {
	panic('external REPL API `detach_execution` is not connected')
}

fn missing_force_shutdown(mut _ RunningKernel) Entity {
	panic('external REPL API `force_shutdown` is not connected')
}

fn missing_poll_forced_shutdown(_ &Entity) !bool {
	panic('external REPL API `poll_forced_shutdown` is not connected')
}

fn missing_begin_timer(_ u64) Entity { panic('external REPL API `begin_timer` is not connected') }

fn missing_poll_timer(_ &Entity) bool { panic('external REPL API `poll_timer` is not connected') }

fn missing_detach_lifecycle(_ LifecycleTask) {
	panic('external REPL API `detach_lifecycle` is not connected')
}

fn missing_update_session(_ &WeakEntity, _ SessionUpdate) bool {
	panic('external REPL API `update_session` is not connected')
}

fn missing_send_request(_ &Entity, _ Message) ! {
	panic('external REPL API `send_request` is not connected')
}

fn missing_send_stdin(_ &Entity, _ Message) ! {
	panic('external REPL API `send_stdin` is not connected')
}

fn missing_new_message(_ MessageContent) Message {
	panic('external REPL API `new_message` is not connected')
}

fn missing_new_child_message(_ MessageContent, _ &Message) Message {
	panic('external REPL API `new_child_message` is not connected')
}

fn missing_kernel_info(_ &RunningKernel) ?KernelInfo {
	panic('external REPL API `kernel_info` is not connected')
}

fn missing_kernel_execution_state(_ &RunningKernel) ExecutionState {
	panic('external REPL API `kernel_execution_state` is not connected')
}

fn missing_set_kernel_execution_state(mut _ RunningKernel, _ ExecutionState) {
	panic('external REPL API `set_kernel_execution_state` is not connected')
}

fn missing_set_kernel_info(mut _ RunningKernel, _ &KernelInfo) {
	panic('external REPL API `set_kernel_info` is not connected')
}

fn missing_kernel_status(_ &Kernel) string {
	panic('external REPL API `kernel_status` is not connected')
}

fn missing_telemetry(_ string, _ string, _ string) {
	panic('external REPL API `telemetry` is not connected')
}

fn missing_emit_shutdown(_ &WeakEntity, _ WeakEntity) {
	panic('external REPL API `emit_shutdown` is not connected')
}

fn missing_notify(_ &WeakEntity) { panic('external REPL API `notify` is not connected') }

fn missing_log_error(_ string) { panic('external REPL API `log_error` is not connected') }

fn missing_log_debug(_ string) { panic('external REPL API `log_debug` is not connected') }
