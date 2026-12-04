// SPDX-License-Identifier: GPL-3.0-or-later
module vimstate

import sync.arc

// Imported GPUI, buffer, Unicode, clipboard and SQLite service boundaries.
pub struct Host {
pub:
	focused_editor            fn (&Resource, &Window) []arc.Arc[vimstate.Resource] = missing_focused_editor
	lowercase_first           fn (rune) rune                                       = missing_lowercase_first
	is_uppercase              fn (rune) bool                                       = missing_is_uppercase
	platform                  fn () Platform                                       = missing_platform
	clipboard_setting         fn () UseSystemClipboard                             = missing_clipboard_setting
	write_clipboard           fn (ClipboardItem)                                   = missing_write_clipboard
	write_primary             fn (ClipboardItem)                                   = missing_write_primary
	read_clipboard            fn () []ClipboardItem                                = missing_read_clipboard
	read_primary              fn () []ClipboardItem                                = missing_read_primary
	clipboard_text            fn (&ClipboardItem) OptionalText                     = missing_clipboard_text
	editor_snapshot           fn (&Resource) EditorSnapshot                        = missing_editor_snapshot
	multibuffer_snapshot      fn (&Resource) MultiBufferSnapshot                   = missing_multibuffer_snapshot
	anchor_to_buffer_anchor   fn (&Resource, Anchor) ?TextAnchor                   = missing_anchor_to_buffer_anchor
	multibuffer_buffer        fn (&Resource, u64) []arc.Arc[vimstate.Resource]     = missing_multibuffer_buffer
	buffer_file_path_display  fn (&Resource) OptionalText                          = missing_buffer_file_path_display
	new_marks_entity          fn () arc.Arc[vimstate.Resource]                     = missing_new_marks_entity
	install_marks_state       fn (&Resource, MarksState)                           = missing_install_marks_state
	workspace_snapshot        fn (&Resource) WorkspaceSnapshot                     = missing_workspace_snapshot
	project_buffer_store      fn (&Resource) arc.Arc[vimstate.Resource]            = missing_project_buffer_store
	subscribe_buffer_store    fn (&Resource, arc.Weak[vimstate.Resource]) Resource = missing_subscribe_buffer_store
	schedule_load             fn (LoadMarksJob)                                         = missing_schedule_load
	marks_workspace_id        fn (&Resource, &Host) ?i64                                = missing_marks_workspace_id
	apply_loaded              fn (&Resource, LoadedMarks, &Host)                        = missing_apply_loaded
	global_db                 fn () VimDb                                               = missing_global_db
	project_worktrees         fn (&Resource) []WorktreeSnapshot                         = missing_project_worktrees
	strip_prefix              fn (&PathValue, &PathValue) OptionalText                  = missing_strip_prefix
	relative_path             fn (&string, PathStyle) !arc.Arc[vimstate.PathValue]      = missing_relative_path
	open_buffer               fn (&Resource, &ProjectPath) []arc.Arc[vimstate.Resource] = missing_open_buffer
	buffer_project_path       fn (&Resource) []ProjectPath = missing_buffer_project_path
	absolute_path             fn (&Resource, &ProjectPath) []arc.Arc[vimstate.PathValue] = missing_absolute_path
	buffer_id                 fn (&Resource) u64                          = missing_buffer_id
	clip_point                fn (&Resource, Point, Bias) Point           = missing_clip_point
	anchor_before             fn (&Resource, Point) TextAnchor            = missing_anchor_before
	summaries_for_anchors     fn (&Resource, &[]TextAnchor) []Point       = missing_summaries_for_anchors
	raw_text_anchor           fn (Anchor) ?TextAnchor                     = missing_raw_text_anchor
	multibuffer_singleton     fn (&Resource) []arc.Arc[vimstate.Resource] = missing_multibuffer_singleton
	entity_id                 fn (&Resource) u64 = missing_entity_id
	subscribe_buffer          fn (&Resource, arc.Weak[vimstate.Resource], WatchKind) Resource = missing_subscribe_buffer
	anchor_in_excerpt         fn (&Resource, TextAnchor) ?Anchor = missing_anchor_in_excerpt
	schedule_database         fn (DatabaseJob)                   = missing_schedule_database
	log_error                 fn (&string)                       = missing_log_error
	log_debug                 fn (&string)                       = missing_log_debug
	install_observer          fn (ObserveKind)                   = missing_install_observer
	set_vim_keybindings       fn (bool)                                 = missing_set_vim_keybindings
	show_namespace            fn (bool)                                 = missing_show_namespace
	set_command_interceptor   fn (bool)                                 = missing_set_command_interceptor
	vim_enabled               fn () bool                                = missing_vim_enabled
	multi_workspaces          fn () []MultiWorkspaceSnapshot            = missing_multi_workspaces
	observe_workspace_release fn (&Resource, u64)                       = missing_observe_workspace_release
	register_modal_action     fn (&Resource, ModalKind)                 = missing_register_modal_action
	toggle_registers          fn (&Resource, RegisterModalJob, &Window) = missing_toggle_registers
	toggle_marks              fn (&Resource, MarksModalJob, &Window)    = missing_toggle_marks
	notify                    fn ()                                               = missing_notify
	theme                     fn () Theme                                         = missing_theme
	is_invisible              fn (rune) bool                                      = missing_is_invisible
	replacement               fn (rune) OptionalText                              = missing_replacement
	syntax_style              fn (u32) []HighlightStyle                           = missing_syntax_style
	schedule_matches          fn (UpdateMarksJob) Resource                        = missing_schedule_matches
	read_marks_matches        fn (&Resource, &MarksReadInput, &Host) []MarksMatch = missing_read_marks_matches
	apply_marks_matches       fn (&Resource, MarksMatchesUpdate, &Host)           = missing_apply_marks_matches
	anchor_to_point           fn (&Resource, Anchor) Point                        = missing_anchor_to_point
	text_anchor_to_point      fn (&Resource, TextAnchor) Point                    = missing_text_anchor_to_point
	multibuffer_line_chunks   fn (&Resource, LineRequest) []Chunk                 = missing_multibuffer_line_chunks
	buffer_line_chunks        fn (&Resource, LineRequest) []Chunk                 = missing_buffer_line_chunks
	multibuffer_title         fn (&Resource) string                                             = missing_multibuffer_title
	vim_addon                 fn (&Resource) []arc.Arc[vimstate.Resource]                       = missing_vim_addon
	vim_jump                  fn (&Resource, arc.Arc[vimstate.SharedText], bool, bool, &Window) = missing_vim_jump
	emit_dismiss              fn ()                                      = missing_emit_dismiss
	path_lossy                fn (&PathValue) string                     = missing_path_lossy
	register_database         fn (DatabaseDomain)                        = missing_register_database
	sql_write                 fn (&Resource) !Resource                   = missing_sql_write
	sql_prepare               fn (&Resource, &string) !Resource          = missing_sql_prepare
	sql_execute               fn (&Resource, &[]SqlValue) !              = missing_sql_execute
	sql_select_marks          fn (&Resource, &string, i64) ![]SqlMarkRow = missing_sql_select_marks
	sql_select_paths          fn (&Resource, &string, i64) ![]NamePath   = missing_sql_select_paths
	encode_pairs              fn (&[]PointPair) !string                  = missing_encode_pairs
	decode_pairs              fn (&string) ![]PointPair                  = missing_decode_pairs
}

fn missing_lowercase_first(_value rune) rune {
	panic('vimstate: imported lowercase_first is not installed')
}

fn missing_is_uppercase(_value rune) bool {
	panic('vimstate: imported is_uppercase is not installed')
}

fn missing_platform() Platform { panic('vimstate: imported platform is not installed') }

fn missing_clipboard_setting() UseSystemClipboard {
	panic('vimstate: imported clipboard_setting is not installed')
}

fn missing_write_clipboard(_item ClipboardItem) {
	panic('vimstate: imported write_clipboard is not installed')
}

fn missing_write_primary(_item ClipboardItem) {
	panic('vimstate: imported write_primary is not installed')
}

fn missing_read_clipboard() []ClipboardItem {
	panic('vimstate: imported read_clipboard is not installed')
}

fn missing_read_primary() []ClipboardItem {
	panic('vimstate: imported read_primary is not installed')
}

fn missing_clipboard_text(_item &ClipboardItem) OptionalText {
	panic('vimstate: imported clipboard_text is not installed')
}

fn missing_editor_snapshot(_editor &Resource) EditorSnapshot {
	panic('vimstate: imported editor_snapshot is not installed')
}

fn missing_multibuffer_snapshot(_buffer &Resource) MultiBufferSnapshot {
	panic('vimstate: imported multibuffer_snapshot is not installed')
}

fn missing_anchor_to_buffer_anchor(_snapshot &Resource, _anchor Anchor) ?TextAnchor {
	panic('vimstate: imported anchor_to_buffer_anchor is not installed')
}

fn missing_multibuffer_buffer(_buffer &Resource, _id u64) []arc.Arc[vimstate.Resource] {
	panic('vimstate: imported multibuffer_buffer is not installed')
}

fn missing_buffer_file_path_display(_buffer &Resource) OptionalText {
	panic('vimstate: imported buffer_file_path_display is not installed')
}

fn missing_new_marks_entity() arc.Arc[vimstate.Resource] {
	panic('vimstate: imported new_marks_entity is not installed')
}

fn missing_install_marks_state(_owner &Resource, _state MarksState) {
	panic('vimstate: imported install_marks_state is not installed')
}

fn missing_workspace_snapshot(_workspace &Resource) WorkspaceSnapshot {
	panic('vimstate: imported workspace_snapshot is not installed')
}

fn missing_project_buffer_store(_project &Resource) arc.Arc[vimstate.Resource] {
	panic('vimstate: imported project_buffer_store is not installed')
}

fn missing_subscribe_buffer_store(_store &Resource, _state arc.Weak[vimstate.Resource]) Resource {
	panic('vimstate: imported subscribe_buffer_store is not installed')
}

fn missing_schedule_load(_job LoadMarksJob) {
	panic('vimstate: imported schedule_load is not installed')
}

fn missing_marks_workspace_id(_owner &Resource, _host &Host) ?i64 {
	panic('vimstate: imported marks_workspace_id is not installed')
}

fn missing_apply_loaded(_owner &Resource, _loaded LoadedMarks, _host &Host) {
	panic('vimstate: imported apply_loaded is not installed')
}

fn missing_global_db() VimDb { panic('vimstate: imported global_db is not installed') }

fn missing_project_worktrees(_project &Resource) []WorktreeSnapshot {
	panic('vimstate: imported project_worktrees is not installed')
}

fn missing_strip_prefix(_path &PathValue, _root &PathValue) OptionalText {
	panic('vimstate: imported strip_prefix is not installed')
}

fn missing_relative_path(_relative &string, _style PathStyle) !arc.Arc[vimstate.PathValue] {
	panic('vimstate: imported relative_path is not installed')
}

fn missing_open_buffer(_project &Resource, _path &ProjectPath) []arc.Arc[vimstate.Resource] {
	panic('vimstate: imported open_buffer is not installed')
}

fn missing_buffer_project_path(_buffer &Resource) []ProjectPath {
	panic('vimstate: imported buffer_project_path is not installed')
}

fn missing_absolute_path(_project &Resource, _path &ProjectPath) []arc.Arc[vimstate.PathValue] {
	panic('vimstate: imported absolute_path is not installed')
}

fn missing_buffer_id(_buffer &Resource) u64 {
	panic('vimstate: imported buffer_id is not installed')
}

fn missing_clip_point(_buffer &Resource, _point Point, _bias Bias) Point {
	panic('vimstate: imported clip_point is not installed')
}

fn missing_anchor_before(_buffer &Resource, _point Point) TextAnchor {
	panic('vimstate: imported anchor_before is not installed')
}

fn missing_summaries_for_anchors(_buffer &Resource, _anchors &[]TextAnchor) []Point {
	panic('vimstate: imported summaries_for_anchors is not installed')
}

fn missing_raw_text_anchor(_anchor Anchor) ?TextAnchor {
	panic('vimstate: imported raw_text_anchor is not installed')
}

fn missing_multibuffer_singleton(_buffer &Resource) []arc.Arc[vimstate.Resource] {
	panic('vimstate: imported multibuffer_singleton is not installed')
}

fn missing_entity_id(_owner &Resource) u64 {
	panic('vimstate: imported entity_id is not installed')
}

fn missing_subscribe_buffer(_buffer &Resource, _state arc.Weak[vimstate.Resource], _kind WatchKind) Resource {
	panic('vimstate: imported subscribe_buffer is not installed')
}

fn missing_anchor_in_excerpt(_snapshot &Resource, _anchor TextAnchor) ?Anchor {
	panic('vimstate: imported anchor_in_excerpt is not installed')
}

fn missing_schedule_database(_job DatabaseJob) {
	panic('vimstate: imported schedule_database is not installed')
}

fn missing_log_error(_message &string) { panic('vimstate: imported log_error is not installed') }

fn missing_log_debug(_message &string) { panic('vimstate: imported log_debug is not installed') }

fn missing_install_observer(_kind ObserveKind) {
	panic('vimstate: imported install_observer is not installed')
}

fn missing_set_vim_keybindings(_enabled bool) {
	panic('vimstate: imported set_vim_keybindings is not installed')
}

fn missing_show_namespace(_enabled bool) {
	panic('vimstate: imported show_namespace is not installed')
}

fn missing_set_command_interceptor(_enabled bool) {
	panic('vimstate: imported set_command_interceptor is not installed')
}

fn missing_vim_enabled() bool { panic('vimstate: imported vim_enabled is not installed') }

fn missing_multi_workspaces() []MultiWorkspaceSnapshot {
	panic('vimstate: imported multi_workspaces is not installed')
}

fn missing_observe_workspace_release(_workspace &Resource, _id u64) {
	panic('vimstate: imported observe_workspace_release is not installed')
}

fn missing_register_modal_action(_workspace &Resource, _kind ModalKind) {
	panic('vimstate: imported register_modal_action is not installed')
}

fn missing_toggle_registers(_workspace &Resource, _job RegisterModalJob, _window &Window) {
	panic('vimstate: imported toggle_registers is not installed')
}

fn missing_toggle_marks(_workspace &Resource, _job MarksModalJob, _window &Window) {
	panic('vimstate: imported toggle_marks is not installed')
}

fn missing_notify() { panic('vimstate: imported notify is not installed') }

fn missing_theme() Theme { panic('vimstate: imported theme is not installed') }

fn missing_is_invisible(_value rune) bool {
	panic('vimstate: imported is_invisible is not installed')
}

fn missing_replacement(_value rune) OptionalText {
	panic('vimstate: imported replacement is not installed')
}

fn missing_syntax_style(_id u32) []HighlightStyle {
	panic('vimstate: imported syntax_style is not installed')
}

fn missing_schedule_matches(_job UpdateMarksJob) Resource {
	panic('vimstate: imported schedule_matches is not installed')
}

fn missing_read_marks_matches(_state &Resource, _input &MarksReadInput, _host &Host) []MarksMatch {
	panic('vimstate: imported read_marks_matches is not installed')
}

fn missing_apply_marks_matches(_picker &Resource, _update MarksMatchesUpdate, _host &Host) {
	panic('vimstate: imported apply_marks_matches is not installed')
}

fn missing_anchor_to_point(_snapshot &Resource, _anchor Anchor) Point {
	panic('vimstate: imported anchor_to_point is not installed')
}

fn missing_text_anchor_to_point(_buffer &Resource, _anchor TextAnchor) Point {
	panic('vimstate: imported text_anchor_to_point is not installed')
}

fn missing_multibuffer_line_chunks(_snapshot &Resource, _request LineRequest) []Chunk {
	panic('vimstate: imported multibuffer_line_chunks is not installed')
}

fn missing_buffer_line_chunks(_buffer &Resource, _request LineRequest) []Chunk {
	panic('vimstate: imported buffer_line_chunks is not installed')
}

fn missing_multibuffer_title(_buffer &Resource) string {
	panic('vimstate: imported multibuffer_title is not installed')
}

fn missing_vim_addon(_editor &Resource) []arc.Arc[vimstate.Resource] {
	panic('vimstate: imported vim_addon is not installed')
}

fn missing_vim_jump(_vim &Resource, _text arc.Arc[vimstate.SharedText], _line bool, _change bool, _window &Window) {
	panic('vimstate: imported vim_jump is not installed')
}

fn missing_emit_dismiss() { panic('vimstate: imported emit_dismiss is not installed') }

fn missing_path_lossy(_path &PathValue) string {
	panic('vimstate: imported path_lossy is not installed')
}

fn missing_register_database(_domain DatabaseDomain) {
	panic('vimstate: imported register_database is not installed')
}

fn missing_sql_write(_connection &Resource) !Resource {
	panic('vimstate: imported sql_write is not installed')
}

fn missing_sql_prepare(_connection &Resource, _query &string) !Resource {
	panic('vimstate: imported sql_prepare is not installed')
}

fn missing_sql_execute(_query &Resource, _bindings &[]SqlValue) ! {
	panic('vimstate: imported sql_execute is not installed')
}

fn missing_sql_select_marks(_connection &Resource, _query &string, _workspace_id i64) ![]SqlMarkRow {
	panic('vimstate: imported sql_select_marks is not installed')
}

fn missing_sql_select_paths(_connection &Resource, _query &string, _workspace_id i64) ![]NamePath {
	panic('vimstate: imported sql_select_paths is not installed')
}

fn missing_encode_pairs(_pairs &[]PointPair) !string {
	panic('vimstate: imported encode_pairs is not installed')
}

fn missing_decode_pairs(_text &string) ![]PointPair {
	panic('vimstate: imported decode_pairs is not installed')
}

fn missing_focused_editor(_workspace &Resource, _window &Window) []arc.Arc[vimstate.Resource] {
	panic('vimstate: imported focused_editor is not installed')
}
