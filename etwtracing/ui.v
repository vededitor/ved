module etwtracing

pub struct Notification implements Owned, Drop {
mut:
	message     string
	reveal_path ?string
	released    bool
}

pub fn notification(message string) Notification { return Notification{ message: message } }

pub fn (note &'a Notification) text['a]() &'a string { return &note.message }

pub fn (note &Notification) primary_label() ?string {
	return if note.reveal_path != none { 'Show in File Manager'.to_owned() } else { none }
}

pub fn (note &Notification) click(mut ui UiApi) bool {
	if path := note.reveal_path {
		ui.reveal_path(&path)
		ui.emit_dismiss()
		return true
	}
	return false
}

pub fn (mut note Notification) drop() {
	if note.released { return }
	note.released = true
	unsafe { note.message.free() }
	drop_owned(note.reveal_path)
}

pub struct StatusOutcome implements Owned {
pub:
	status ?StatusMessage
	error  ?string
}

pub interface UiApi {
mut:
	register_action(action Action)
	show_notification(note Notification)
	prompt_for_new_path(initial &string, suggested &string) Resource
	spawn_start(job StartJob)
	spawn_monitor(job MonitorJob)
	spawn_save_dialog(job SaveDialogJob)
	reveal_path(path &string)
	emit_dismiss()
}

pub fn show_etw_notification(message string, mut ui UiApi) {
	ui.show_notification(notification(message))
}

pub fn show_etw_status_notification(outcome StatusOutcome, mut ui UiApi) {
	if failure := outcome.error {
		show_etw_notification('Failed to complete ETW recording: ${failure}', mut ui)
		return
	}
	status := outcome.status or { panic('missing status result') }
	match status.kind {
		.stopped {
			ui.show_notification(Notification{ message: 'ETW trace saved to ${status.output_path}', reveal_path: status.output_path.clone() })
		}
		.cancelled { show_etw_notification('ETW recording cancelled'.to_owned(), mut ui) }
		.error { show_etw_notification('ETW recording failed: ${status.message}', mut ui) }
		.started { show_etw_notification('ETW recording ended unexpectedly'.to_owned(), mut ui) }
	}
}

pub fn init(mut app AppState, mut ui UiApi, windows bool) {
	if !windows { return }
	app.clear_session()
	for action in [Action.record, .record_with_heap, .save, .cancel] { ui.register_action(action) }
}

pub fn dispatch_action(action Action, mut app AppState, runtime &Runtime, mut ui UiApi) {
	match action {
		.record { start_etw_recording(&app, none, runtime, mut ui) }
		.record_with_heap { start_etw_recording(&app, runtime.native_process_id(), runtime, mut ui) }
		.save { prompt_for_etw_output_path(mut app, mut ui) }
		.cancel { cancel_etw_recording(mut app, mut ui) }
	}
}

pub fn start_etw_recording(app &AppState, heap_pid ?u32, runtime &Runtime, mut ui UiApi) {
	if app.active() {
		show_etw_notification('ETW recording is already in progress'.to_owned(), mut ui)
		return
	}
	ui.spawn_start(StartJob{ heap_pid: heap_pid, runtime: runtime.clone() })
}

pub fn prompt_for_etw_output_path(mut app AppState, mut ui UiApi) {
	if !app.active() {
		show_etw_notification('No active ETW recording to stop'.to_owned(), mut ui)
		return
	}
	match app.sessions[0].state {
		.recording { app.sessions[0].state = .choosing_output_path }
		.choosing_output_path {
			show_etw_notification('ETW recording is already waiting for a save location'.to_owned(), mut ui)
			return
		}
		.stopping {
			show_etw_notification('ETW recording is already stopping'.to_owned(), mut ui)
			return
		}
	}
	initial := ''
	suggested := 'zed-trace.etl'
	dialog := ui.prompt_for_new_path(&initial, &suggested)
	ui.spawn_save_dialog(SaveDialogJob{ dialog: dialog })
}

pub fn save_etw_recording(output_path string, mut app AppState, mut ui UiApi) {
	if !app.active() || app.sessions[0].state != .choosing_output_path { return }
	command := Command{ kind: .save, output_path: output_path }
	send_to_session(&app, &command) or {
		app.sessions[0].state = .recording
		show_etw_notification('Failed to stop ETW recording: ${err.msg()}', mut ui)
		return
	}
	app.sessions[0].state = .stopping
	show_etw_notification('Stopping ETW recording...'.to_owned(), mut ui)
}

pub fn resume_etw_recording(mut app AppState) {
	if app.active() && app.sessions[0].state == .choosing_output_path {
		app.sessions[0].state = .recording
	}
}

pub fn cancel_etw_recording(mut app AppState, mut ui UiApi) {
	if !app.active() {
		show_etw_notification('No active ETW recording to cancel'.to_owned(), mut ui)
		return
	}
	if app.sessions[0].state == .stopping {
		show_etw_notification('ETW recording is already stopping'.to_owned(), mut ui)
		return
	}
	command := Command{ kind: .cancel }
	send_to_session(&app, &command) or {
		app.sessions[0].state = .recording
		show_etw_notification('Failed to cancel ETW recording: ${err.msg()}', mut ui)
		return
	}
	app.sessions[0].state = .stopping
	show_etw_notification('Cancelling ETW recording...'.to_owned(), mut ui)
}

pub enum DialogKind {
	picked
	cancelled
	error
	channel_dropped
}

pub struct DialogOutcome implements Owned {
pub:
	kind        DialogKind
	output_path string
	message     string
}

pub struct SaveDialogJob implements Owned, Drop {
mut:
	dialog   Resource
	released bool
}

pub fn (mut job SaveDialogJob) drop() {
	if job.released { return }
	job.released = true
	job.dialog.drop()
}

pub fn (job SaveDialogJob) complete(outcome DialogOutcome, mut app AppState, mut ui UiApi) {
	mut owner := job
	owner.drop()
	match outcome.kind {
		.picked { save_etw_recording(outcome.output_path, mut app, mut ui) }
		.cancelled, .channel_dropped { resume_etw_recording(mut app) }
		.error {
			resume_etw_recording(mut app)
			show_etw_notification('Failed to pick save location: ${outcome.message}', mut ui)
		}
	}
}
