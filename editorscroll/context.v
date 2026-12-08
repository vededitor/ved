module editorscroll

pub struct EditorSettings implements Copy {
pub:
	vertical_scroll_margin  f64                  = 3
	scroll_beyond_last_line ScrollBeyondLastLine = .one_page
	scrollbar_auto_hide     bool                 = true
	bounded_soft_wrap       bool
	preferred_line_length   f64 = 80
}

// The native UI/executor/database boundary. Timer callbacks wake the editor;
// pending work remains owned by ScrollManager and replacement cancels old work.
pub struct EditorServices implements Copy {
pub:
	notify                fn ()                             = ignore_notify
	emit                  fn (ScrollEvent)                  = ignore_emit
	schedule_timer        fn (u64, i64)                     = ignore_timer
	save_position         fn (SavedScrollPosition) !        = missing_save
	read_position         fn (u64, u64) !StoredScrollResult = missing_read
	log                   fn (&string)                      = ignore_log
	log_debug             fn (&string)                      = ignore_log
	hide_hover            fn (u64)       = ignore_item
	propagate             fn ()          = ignore_notify
	rename_taken          fn (u64, bool) = ignore_rename
	update_data_on_scroll fn (u64, bool) = ignore_update
	change_selections     fn (u64, &[]Selection, SelectionEffects)           = ignore_selections
	filter_delta          fn (mut OngoingScroll, mut FloatPoint, TouchPhase) = identity_filter
	em_advance            fn () ?f64 = absent_em_advance
}

fn ignore_notify() {}

fn ignore_emit(_ ScrollEvent) {}

fn ignore_timer(_ u64, _ i64) {}

fn missing_save(_ SavedScrollPosition) ! {
	return error('missing EditorDb::save_scroll_position adapter')
}

fn missing_read(_ u64, _ u64) !StoredScrollResult {
	return error('missing EditorDb::get_scroll_position adapter')
}

fn ignore_log(_ &string) {}

fn ignore_item(_ u64) {}

fn ignore_rename(_ u64, _ bool) {}

fn ignore_update(_ u64, _ bool) {}

fn ignore_selections(_ u64, _ &[]Selection, _ SelectionEffects) {}

fn identity_filter(mut ongoing OngoingScroll, mut delta FloatPoint, phase TouchPhase) {
	ongoing.phase = phase
	ongoing.last_delta = delta
}

fn absent_em_advance() ?f64 { return none }

pub struct EditorContext {
pub:
	settings  EditorSettings
	services  EditorServices
	entity_id u64
pub mut:
	now_ms                 i64
	notifications          int
	events                 []ScrollEvent
	propagated_events      int
	hidden_hovers          int
	initial_scroll_updates int
	saved_positions        []SavedScrollPosition
	logs                   []string
	timer_deadlines        []i64
}

fn (mut context EditorContext) notify() {
	context.notifications++
	context.services.notify()
}

fn (mut context EditorContext) emit(event ScrollEvent) {
	context.events << event
	context.services.emit(event)
}

fn (mut context EditorContext) schedule(deadline i64) {
	context.timer_deadlines << deadline
	context.services.schedule_timer(context.entity_id, deadline)
}

fn (mut context EditorContext) hide_hover() {
	context.hidden_hovers++
	context.services.hide_hover(context.entity_id)
}

fn (mut context EditorContext) log(message string) {
	context.services.log(&message)
	context.logs << message
}
