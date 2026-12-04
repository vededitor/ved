// SPDX-License-Identifier: GPL-3.0-or-later
module debuggerpanel

import sync.arc

pub struct Host implements IClone {
pub:
	create_menu          fn (&NativeResource, &Node) !Handle = missing_create_menu
	resource             arc.Arc[NativeResource]
	initialize           fn (&NativeResource, &Handle) !PanelInit                  = missing_initialize
	settings             fn (&NativeResource) !Settings                            = missing_settings
	project_info         fn (&NativeResource, &Handle) !ProjectInfo                = missing_project
	session_info         fn (&NativeResource, &Handle) !SessionInfo                = missing_session
	running_info         fn (&NativeResource, &Handle) !RunningInfo                = missing_running
	adapter              fn (&NativeResource, &string, &StartRequest) !AdapterInfo = missing_adapter
	buffer_worktree      fn (&NativeResource, &Handle) !OptionalWorktree           = missing_buffer_worktree
	last_scenario        fn (&NativeResource, &Handle) !OptionalScheduledScenario  = missing_last_scenario
	create_session       fn (&NativeResource, &CreateSession) !Handle              = missing_create_session
	create_debug_session fn (&NativeResource, &CreateDebugSession) !DebugSession   = missing_create_debug_session
	resolve              fn (&NativeResource, &ResolveScenario) !Definition        = missing_resolve
	boot                 fn (&NativeResource, &BootSession) !Handle                = missing_boot
	shutdown             fn (&NativeResource, &Handle, bool) !Handle               = missing_shutdown
	wait                 fn (&NativeResource, &Handle) !                     = missing_wait
	session_exists       fn (&NativeResource, &Handle, u64) !bool            = missing_session_exists
	command              fn (&NativeResource, &Command) !                    = missing_command
	subscribe            fn (&NativeResource, &SubscriptionRequest) !Handle  = missing_subscribe
	schedule             fn (&NativeResource, Job) !Handle                   = missing_schedule
	prompt               fn (&NativeResource, &string, &[]string) !int       = missing_prompt
	persist              fn (&NativeResource, &PersistRequest) !PersistReply = missing_persist
	redact               fn (&NativeResource, &string) !string               = missing_redact
	widget               fn (&NativeResource, &WidgetRequest) ![]Node        = missing_widget
	has_pane_at          fn (&NativeResource, &Handle, Point) !bool          = missing_has_pane
	contains_focus       fn (&NativeResource, &Handle) !bool                 = missing_focus
	join_path            fn (&NativeResource, &string, &string) !string      = missing_join_path
	log                  fn (&NativeResource, &string)                       = default_log
}

pub fn placeholder_host() Host { return Host{ resource: arc.new(NativeResource{}) } }

fn missing_initialize(_ &NativeResource, _ &Handle) !PanelInit {
	return error('debuggerpanel: connect workspace/project/focus/popover/breakpoint construction')
}

fn missing_settings(_ &NativeResource) !Settings {
	return error('debuggerpanel: connect DebuggerSettings and feature flags')
}

fn missing_project(_ &NativeResource, _ &Handle) !ProjectInfo {
	return error('debuggerpanel: connect Project state')
}

fn missing_session(_ &NativeResource, _ &Handle) !SessionInfo {
	return error('debuggerpanel: connect debugger Session state')
}

fn missing_running(_ &NativeResource, _ &Handle) !RunningInfo {
	return error('debuggerpanel: connect RunningState')
}

fn missing_adapter(_ &NativeResource, _ &string, _ &StartRequest) !AdapterInfo {
	return error('debuggerpanel: connect DapRegistry adapter')
}

fn missing_buffer_worktree(_ &NativeResource, _ &Handle) !OptionalWorktree {
	return error('debuggerpanel: connect Buffer.file worktree')
}

fn missing_last_scenario(_ &NativeResource, _ &Handle) !OptionalScheduledScenario {
	return error('debuggerpanel: connect TaskInventory last scenario')
}

fn missing_create_session(_ &NativeResource, _ &CreateSession) !Handle {
	return error('debuggerpanel: connect DapStore.new_session')
}

fn missing_create_debug_session(_ &NativeResource, _ &CreateDebugSession) !DebugSession {
	return error('debuggerpanel: connect DebugSession.running')
}

fn missing_resolve(_ &NativeResource, _ &ResolveScenario) !Definition {
	return error('debuggerpanel: connect RunningState.resolve_scenario')
}

fn missing_boot(_ &NativeResource, _ &BootSession) !Handle {
	return error('debuggerpanel: connect debugger session boot task')
}

fn missing_shutdown(_ &NativeResource, _ &Handle, _ bool) !Handle {
	return error('debuggerpanel: connect debugger shutdown task')
}

fn missing_wait(_ &NativeResource, _ &Handle) ! {
	return error('debuggerpanel: connect owning task await')
}

fn missing_session_exists(_ &NativeResource, _ &Handle, _ u64) !bool {
	return error('debuggerpanel: connect DapStore.session_by_id')
}

fn missing_command(_ &NativeResource, _ &Command) ! {
	return error('debuggerpanel: connect GPUI/debugger command')
}

fn missing_subscribe(_ &NativeResource, _ &SubscriptionRequest) !Handle {
	return error('debuggerpanel: connect GPUI event subscription')
}

fn missing_schedule(_ &NativeResource, job Job) !Handle {
	drop_owned(job)
	return error('debuggerpanel: connect owning async/deferred job executor')
}

fn missing_prompt(_ &NativeResource, _ &string, _ &[]string) !int {
	return error('debuggerpanel: connect window confirmation prompt')
}

fn missing_persist(_ &NativeResource, _ &PersistRequest) !PersistReply {
	return error('debuggerpanel: connect persistence/filesystem/editor operation')
}

fn missing_redact(_ &NativeResource, _ &string) !string {
	return error('debuggerpanel: connect util.redact.redact_command')
}

fn missing_widget(_ &NativeResource, _ &WidgetRequest) ![]Node {
	return error('debuggerpanel: connect companion picker/breakpoint widget')
}

fn missing_has_pane(_ &NativeResource, _ &Handle, _ Point) !bool {
	return error('debuggerpanel: connect RunningState.has_pane_at_position')
}

fn missing_focus(_ &NativeResource, _ &Handle) !bool {
	return error('debuggerpanel: connect FocusHandle.contains_focused')
}

fn missing_join_path(_ &NativeResource, _ &string, _ &string) !string {
	return error('debuggerpanel: connect platform PathBuf.push')
}

fn default_log(_ &NativeResource, text &string) { eprintln(*text) }

fn (host &Host) emit(command Command) ! {
	defer { drop_owned(command) }
	host.command(host.resource.get(), &command)!
}

fn (host &Host) persisted(request PersistRequest) !PersistReply {
	defer { drop_owned(request) }
	return host.persist(host.resource.get(), &request)
}

fn (host &Host) report(text string) {
	host.log(host.resource.get(), &text)
	drop_owned(text)
}

fn (host &Host) detached(job Job) ! {
	task := host.schedule(host.resource.get(), job)!
	host.emit(Command{ action: .detach_task, task: task })!
}

fn (host &Host) await_task(task Handle) ! {
	defer { drop_owned(task) }
	host.wait(host.resource.get(), &task)!
}

fn missing_create_menu(_ &NativeResource, _ &Node) !Handle {
	return error('debuggerpanel: connect ContextMenu.build')
}

// Own the temporary native arguments until the borrowed callback returns.
fn (host &Host) make_session(request CreateSession) !Handle {
	result := host.create_session(host.resource.get(), &request) or {
		drop_owned(request)
		return err
	}
	drop_owned(request)
	return result
}

// Own the temporary native arguments until the borrowed callback returns.
fn (host &Host) make_debug_session(request CreateDebugSession) !DebugSession {
	result := host.create_debug_session(host.resource.get(), &request) or {
		drop_owned(request)
		return err
	}
	drop_owned(request)
	return result
}

// Own the temporary native arguments until the borrowed callback returns.
fn (host &Host) resolve_scenario(request ResolveScenario) !Definition {
	result := host.resolve(host.resource.get(), &request) or {
		drop_owned(request)
		return err
	}
	drop_owned(request)
	return result
}

// Own the temporary native arguments until the borrowed callback returns.
fn (host &Host) start_boot(request BootSession) !Handle {
	result := host.boot(host.resource.get(), &request) or {
		drop_owned(request)
		return err
	}
	drop_owned(request)
	return result
}

// Own the temporary native arguments until the borrowed callback returns.
fn (host &Host) listen(request SubscriptionRequest) !Handle {
	result := host.subscribe(host.resource.get(), &request) or {
		drop_owned(request)
		return err
	}
	drop_owned(request)
	return result
}

// Own the temporary native arguments until the borrowed callback returns.
fn (host &Host) render_widget(request WidgetRequest) ![]Node {
	result := host.widget(host.resource.get(), &request) or {
		drop_owned(request)
		return err
	}
	drop_owned(request)
	return result
}
