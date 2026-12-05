// SPDX-License-Identifier: GPL-3.0-or-later
module terminalalacritty

// Typed placeholders for imported Alacritty, OS, event-loop and hyperlink APIs.
// The native adapter must keep the borrowed Term/Grid mirror synchronized with
// the native object, and owns all by-value parameters. Missing integrations fail
// explicitly; no local translation branch is delegated to these placeholders.
pub struct NativeApi implements IClone {
pub:
	process_id             fn (u64) u32                                      = missing_process_id
	signal_mask            fn () !NativeHandle                               = missing_signal_mask
	config_defaults        fn () TermConfig                                  = missing_config_defaults
	semantic_escape_chars  fn () string                                      = missing_semantic_escape_chars
	open_pty               fn (&PtyOptions, WindowSize, u64) !Pty            = missing_open_pty
	term_new               fn (TermConfig, TerminalBounds, ZedListener) Term = missing_term_new
	unset_alternate_scroll fn (mut Term)             = missing_unset_alternate_scroll
	set_options            fn (mut Term, TermConfig) = missing_set_options
	new_event_loop         fn (TermLock, ZedListener, Pty, bool, bool) !EventLoop = missing_new_event_loop
	event_loop_channel     fn (&EventLoop) NativeHandle        = missing_event_loop_channel
	event_loop_spawn       fn (EventLoop)                      = missing_event_loop_spawn
	notify_input           fn (&NativeHandle, []u8)            = missing_notify_input
	send_message           fn (&NativeHandle, PtyMessage) !    = missing_send_message
	log_error              fn (string)                         = missing_log_error
	log_debug              fn (string)                         = missing_log_debug
	resize                 fn (mut Term, TerminalBounds)       = missing_resize
	parser_new             fn () NativeHandle                  = missing_parser_new
	parser_advance         fn (&NativeHandle, mut Term, &[]u8) = missing_parser_advance
	scroll_display         fn (mut Term, AlacScroll)           = missing_scroll_display
	selection_new          fn (AlacSelectionType, AlacPoint, AlacDirection) AlacSelection = missing_selection_new
	selection_update       fn (mut AlacSelection, AlacPoint, AlacDirection)               = missing_selection_update
	selection_text         fn (&Term) ?string                      = missing_selection_text
	scroll_to_point        fn (mut Term, AlacPoint)                = missing_scroll_to_point
	vi_goto_point          fn (mut Term, AlacPoint)                = missing_vi_goto_point
	toggle_vi_mode         fn (mut Term)                           = missing_toggle_vi_mode
	vi_motion              fn (mut Term, AlacViMotion)             = missing_vi_motion
	search_new             fn (string) !NativeHandle               = missing_search_new
	hyperlink_new          fn (?string, string) AlacHyperlink      = missing_hyperlink_new
	clear_saved_screen     fn (mut Term)                           = missing_clear_saved_screen
	reset_region           fn (mut Grid, ?int, ?int)               = missing_reset_region
	truncate_grid          fn (mut Grid)                           = missing_truncate_grid
	row_is_clear           fn (&Row) bool                          = missing_row_is_clear
	bounds_to_string       fn (&Term, AlacPoint, AlacPoint) string = missing_bounds_to_string
	vi_scroll              fn (&Term, AlacPoint, int) AlacPoint    = missing_vi_scroll
	grid_clamp             fn (&Term, AlacPoint) AlacPoint         = missing_grid_clamp
	find_from_grid_point   fn (&Term, AlacPoint, mut RegexSearches, PathStyle) ?HyperlinkMatch = missing_find_from_grid_point
	newline                fn (mut Term)       = missing_newline
	input                  fn (mut Term, rune) = missing_input
	regex_matches          fn (&Term, mut AlacrittySearch, AlacPoint, AlacPoint, AlacDirection) []AlacRange = missing_regex_matches
}

fn missing_process_id(_ u64) u32 { panic('external terminal API `process_id` is not connected') }

fn missing_signal_mask() !NativeHandle {
	panic('external terminal API `signal_mask` is not connected')
}

fn missing_config_defaults() TermConfig {
	panic('external terminal API `config_defaults` is not connected')
}

fn missing_semantic_escape_chars() string {
	panic('external terminal API `semantic_escape_chars` is not connected')
}

fn missing_open_pty(_ &PtyOptions, _ WindowSize, _ u64) !Pty {
	panic('external terminal API `open_pty` is not connected')
}

fn missing_term_new(_ TermConfig, _ TerminalBounds, _ ZedListener) Term {
	panic('external terminal API `term_new` is not connected')
}

fn missing_unset_alternate_scroll(mut _ Term) {
	panic('external terminal API `unset_alternate_scroll` is not connected')
}

fn missing_set_options(mut _ Term, _ TermConfig) {
	panic('external terminal API `set_options` is not connected')
}

fn missing_new_event_loop(_ TermLock, _ ZedListener, _ Pty, _ bool, _ bool) !EventLoop {
	panic('external terminal API `new_event_loop` is not connected')
}

fn missing_event_loop_channel(_ &EventLoop) NativeHandle {
	panic('external terminal API `event_loop_channel` is not connected')
}

fn missing_event_loop_spawn(_ EventLoop) {
	panic('external terminal API `event_loop_spawn` is not connected')
}

fn missing_notify_input(_ &NativeHandle, _ []u8) {
	panic('external terminal API `notify_input` is not connected')
}

fn missing_send_message(_ &NativeHandle, _ PtyMessage) ! {
	panic('external terminal API `send_message` is not connected')
}

fn missing_log_error(_ string) { panic('external terminal API `log_error` is not connected') }

fn missing_log_debug(_ string) { panic('external terminal API `log_debug` is not connected') }

fn missing_resize(mut _ Term, _ TerminalBounds) {
	panic('external terminal API `resize` is not connected')
}

fn missing_parser_new() NativeHandle {
	panic('external terminal API `parser_new` is not connected')
}

fn missing_parser_advance(_ &NativeHandle, mut _ Term, _ &[]u8) {
	panic('external terminal API `parser_advance` is not connected')
}

fn missing_scroll_display(mut _ Term, _ AlacScroll) {
	panic('external terminal API `scroll_display` is not connected')
}

fn missing_selection_new(_ AlacSelectionType, _ AlacPoint, _ AlacDirection) AlacSelection {
	panic('external terminal API `selection_new` is not connected')
}

fn missing_selection_update(mut _ AlacSelection, _ AlacPoint, _ AlacDirection) {
	panic('external terminal API `selection_update` is not connected')
}

fn missing_selection_text(_ &Term) ?string {
	panic('external terminal API `selection_text` is not connected')
}

fn missing_scroll_to_point(mut _ Term, _ AlacPoint) {
	panic('external terminal API `scroll_to_point` is not connected')
}

fn missing_vi_goto_point(mut _ Term, _ AlacPoint) {
	panic('external terminal API `vi_goto_point` is not connected')
}

fn missing_toggle_vi_mode(mut _ Term) {
	panic('external terminal API `toggle_vi_mode` is not connected')
}

fn missing_vi_motion(mut _ Term, _ AlacViMotion) {
	panic('external terminal API `vi_motion` is not connected')
}

fn missing_search_new(_ string) !NativeHandle {
	panic('external terminal API `search_new` is not connected')
}

fn missing_hyperlink_new(_ ?string, _ string) AlacHyperlink {
	panic('external terminal API `hyperlink_new` is not connected')
}

fn missing_clear_saved_screen(mut _ Term) {
	panic('external terminal API `clear_saved_screen` is not connected')
}

fn missing_reset_region(mut _ Grid, _ ?int, _ ?int) {
	panic('external terminal API `reset_region` is not connected')
}

fn missing_truncate_grid(mut _ Grid) {
	panic('external terminal API `truncate_grid` is not connected')
}

fn missing_row_is_clear(_ &Row) bool {
	panic('external terminal API `row_is_clear` is not connected')
}

fn missing_bounds_to_string(_ &Term, _ AlacPoint, _ AlacPoint) string {
	panic('external terminal API `bounds_to_string` is not connected')
}

fn missing_vi_scroll(_ &Term, _ AlacPoint, _ int) AlacPoint {
	panic('external terminal API `vi_scroll` is not connected')
}

fn missing_grid_clamp(_ &Term, _ AlacPoint) AlacPoint {
	panic('external terminal API `grid_clamp` is not connected')
}

fn missing_find_from_grid_point(_ &Term, _ AlacPoint, mut _ RegexSearches, _ PathStyle) ?HyperlinkMatch {
	panic('external terminal API `find_from_grid_point` is not connected')
}

fn missing_newline(mut _ Term) { panic('external terminal API `newline` is not connected') }

fn missing_input(mut _ Term, _ rune) { panic('external terminal API `input` is not connected') }

fn missing_regex_matches(_ &Term, mut _ AlacrittySearch, _ AlacPoint, _ AlacPoint, _ AlacDirection) []AlacRange {
	panic('external terminal API `regex_matches` is not connected')
}
