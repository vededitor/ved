// vtest vflags: -ownership
module activityindicator

import sync.arc

fn release_fixture(_ u64) {}
struct FixtureHost {
mut:
 next u64 = 1
 releases arc.Atomic[int] = arc.new_atomic(0)
 notifications int
 timers []i64
 actions []string
 events []Event
 edits []string
 workspace ?Entity
 buffer_pending bool
 buffer_failure ?string
}
fn (mut host FixtureHost) resource(kind string) Entity {
 id := host.next
 host.next++
 host.actions << 'resource:${kind}'
 return new_entity(id, release_fixture, host.releases.clone())
}
fn (mut host FixtureHost) subscribe(project &Entity, kind string, indicator WeakEntity) Entity {
 mut owner := indicator.upgrade() or { panic('indicator owner') }
 assert project.id() != 0 && owner.id() != 0
 owner.release()
 host.actions << 'subscribe:${kind}'
 return host.resource('subscription')
}
fn (mut host FixtureHost) timer(timeout_ms i64, indicator WeakEntity) Entity {
 mut owner := indicator.upgrade() or { panic('indicator owner') }
 assert owner.id() != 0
 owner.release()
 host.timers << timeout_ms
 return host.resource('timer')
}
fn (mut host FixtureHost) notify() { host.notifications++ }
fn (mut host FixtureHost) pop_environment_error(project &Entity) { assert project.id() != 0; host.actions << 'pop_environment_error' }
fn (mut host FixtureHost) reset_formatting_failure(project &Entity) { assert project.id() != 0; host.actions << 'reset_formatting_failure' }
fn (mut host FixtureHost) open_log() { host.actions << 'open_log' }
fn (mut host FixtureHost) emit(event Event) { host.events << event }
fn (mut host FixtureHost) begin_create_buffer(project &Entity) Entity { assert project.id() != 0; return host.resource('buffer_request') }
fn (mut host FixtureHost) poll_buffer(request &Entity) BufferPoll {
 assert request.id() != 0
 if host.buffer_pending { return BufferPoll{} }
 if message := host.buffer_failure { return BufferPoll{state: .failed, message: message.clone()} }
 return BufferPoll{state: .completed, buffer: host.resource('buffer')}
}
fn (mut host FixtureHost) edit_buffer(buffer &Entity, start int, end int, text string) {
 assert buffer.id() != 0 && start == 0 && end == 0
 host.edits << text
 host.actions << 'edit'
}
fn (mut host FixtureHost) set_buffer_read_only(buffer &Entity) { assert buffer.id() != 0; host.actions << 'read_only_buffer' }
fn (mut host FixtureHost) create_editor(buffer Entity, read_only bool) Entity {
 assert buffer.id() != 0 && read_only
 host.actions << 'read_only_editor'
 return host.resource('editor')
}
fn (mut host FixtureHost) add_to_active_pane(workspace &Entity, editor Entity, focus bool) { assert workspace.id() != 0 && editor.id() != 0 && focus; host.actions << 'add_to_pane' }
fn (mut host FixtureHost) cancel_language_server_work(project &Entity, server_id u64, token ProgressToken) {
 assert project.id() != 0
 kind := match token { i32 { 'number' } string { 'string' } }
 host.actions << 'cancel:${server_id}:${kind}:${token.text()}'
}
fn (mut host FixtureHost) hide_context_menu() { host.actions << 'hide_menu' }
fn indicator_for(mut host FixtureHost) ActivityIndicator {
 project := host.resource('project')
 if host.workspace == none { host.workspace = host.resource('workspace') }
 mut workspace := host.workspace_owner()
 defer { workspace.release() }
 return new_indicator(project, &workspace, &Snapshot{}, mut host)
}
fn (host &FixtureHost) workspace_owner() Entity {
 if workspace := host.workspace { return workspace.clone() }
 panic('workspace')
}
fn status_binary(mut indicator ActivityIndicator, name string, binary BinaryStatus, message ?string, mut host FixtureHost) {
 indicator.language_server_update(name, true, IncomingStatus{kind: .binary, binary: binary, message: message}, mut host)
}
fn status_health(mut indicator ActivityIndicator, name string, health Health, message ?string, mut host FixtureHost) {
 indicator.language_server_update(name, true, IncomingStatus{kind: .health, health: health, message: message}, mut host)
}

fn test_status_validation_deduplication_and_event_notifications() {
 mut host := FixtureHost{}
 mut indicator := indicator_for(mut host)
 indicator.language_server_update(none, true, IncomingStatus{}, mut host)
 indicator.language_server_update('a', true, IncomingStatus{kind: .binary, binary: .failed}, mut host)
 assert host.notifications == 0 && indicator.statuses.len == 0
 status_binary(mut indicator, 'a', .downloading, none, mut host)
 status_binary(mut indicator, 'b', .checking_for_update, none, mut host)
 status_health(mut indicator, 'a', .warning, 'warn', mut host)
 assert indicator.statuses.len == 2 && indicator.statuses[1].name == 'a'
 indicator.language_server_update(none, false, IncomingStatus{}, mut host)
 indicator.environment_errors_updated(mut host)
 indicator.git_jobs_updated(mut host)
 assert host.notifications == 6
}

fn test_fs_job_started_replaces_moves_to_back_updates_and_completes() {
 mut host := FixtureHost{}
 mut indicator := indicator_for(mut host)
 indicator.job_event(JobEvent{job: Job{id: 1, message: 'first'}}, mut host)
 indicator.job_event(JobEvent{job: Job{id: 2, message: 'second'}}, mut host)
 indicator.job_event(JobEvent{job: Job{id: 1, message: 'replacement'}}, mut host)
 assert indicator.fs_jobs.len == 2 && indicator.fs_jobs[0].id == 2
 indicator.job_event(JobEvent{kind: .updated, job: Job{id: 2, message: 'updated'}}, mut host)
 assert indicator.primary_content(&Snapshot{}) or { panic('job') }.message == 'updated'
 indicator.job_event(JobEvent{kind: .completed, job: Job{id: 2}}, mut host)
 assert indicator.fs_jobs.len == 1 && host.notifications == 5
}

fn test_work_sorting_is_reverse_server_order_then_descending_update() {
 mut host := FixtureHost{}
 indicator := indicator_for(mut host)
 snapshot := Snapshot{servers: [ServerProgress{server_id: 1, pending: [Progress{token: 'old server', last_update_at: 100}]},
  ServerProgress{server_id: 2, pending: [Progress{token: 'older', last_update_at: 1}, Progress{token: 'newer', last_update_at: 2}]}]}
 works := indicator.pending_language_server_work(&snapshot)
 assert works.items.len == 3 && works.items[0].progress_token.text() == 'newer' && works.items[0].language_server_id == 2
 assert works.items[1].progress_token.text() == 'older' && works.items[2].progress_token.text() == 'old server'
}

fn test_priority_environment_progress_debug_git_fs() {
 mut host := FixtureHost{}
 mut indicator := indicator_for(mut host)
 snapshot := Snapshot{environment_errors: ['direnv failed'], servers: [ServerProgress{pending: [Progress{token: 'index', title: 'Indexing', percentage: u32(25), message: 'a.rs'}]}]}
 content := indicator.primary_content(&snapshot) or { panic('environment') }
 assert content.message == 'direnv failed'
 callback := content.callback() or { panic('callback') }
 callback.get().invoke(mut indicator, &snapshot, mut host)
 assert host.actions[host.actions.len - 2..] == ['pop_environment_error', 'open_log']
 work := Snapshot{servers: [ServerProgress{pending: [Progress{token: 'index', title: 'Indexing', percentage: u32(25), message: 'a.rs'}, Progress{token: 'other'}]}]}
 assert indicator.primary_content(&work) or { panic('progress') }.message == 'Indexing (25%): a.rs + 1 more'
 debug := Snapshot{debug_sessions: [DebugSession{adapter: 'lldb', label: 'Run'}], git_job: Job{message: 'git'}}
 assert indicator.primary_content(&debug) or { panic('debug') }.message == 'Debug: lldb'
 git := Snapshot{git_job: Job{message: 'git'}, now_ms: 1}
 assert indicator.primary_content(&git) or { panic('git') }.message == 'git'
}

fn test_status_priority_clears_stopped_and_missing_health() {
 mut host := FixtureHost{}
 mut indicator := indicator_for(mut host)
 status_binary(mut indicator, 'stopped', .stopped, none, mut host)
 status_health(mut indicator, 'silent', .warning, none, mut host)
 status_binary(mut indicator, 'check', .checking_for_update, none, mut host)
 status_binary(mut indicator, 'download', .downloading, none, mut host)
 status_binary(mut indicator, 'failed', .failed, 'oops', mut host)
 snapshot := Snapshot{formatting_failure: 'format'}
 content := indicator.primary_content(&snapshot) or { panic('status') }
 assert content.message == 'Downloading download...'
 assert indicator.statuses.len == 3
 action := content.callback() or { panic('action') }
 action.get().invoke(mut indicator, &snapshot, mut host)
 assert indicator.primary_content(&snapshot) or { panic('check') }.message == 'Checking for updates to check...'
 assert host.actions.last() == 'reset_formatting_failure'
}

fn test_show_error_skips_missing_messages_then_removes_only_first_displayed_error() {
 mut host := FixtureHost{}
 mut indicator := indicator_for(mut host)
 status_health(mut indicator, 'empty', .error, none, mut host)
 status_binary(mut indicator, 'first', .failed, 'one', mut host)
 status_health(mut indicator, 'later', .warning, 'two', mut host)
 indicator.show_error_message(mut host)
 assert host.events.len == 1 && host.events[0].server_name == 'first'
 assert indicator.statuses.len == 1 && indicator.statuses[0].name == 'later'
 mut task := indicator.show_status(Event{server_name: 'first', status: 'one'}, mut host)
 assert task.poll(mut host) == .completed
 assert host.edits == ['Language server first:\n\none']
 assert host.actions[host.actions.len - 5..] == ['edit', 'read_only_buffer', 'read_only_editor', 'resource:editor', 'add_to_pane']
}

fn test_health_severity_last_tie_multiline_truncation_tooltip_and_dismissal() {
 mut host := FixtureHost{}
 mut indicator := indicator_for(mut host)
 status_health(mut indicator, 'warn', .warning, 'warning', mut host)
 status_health(mut indicator, 'first', .error, 'first', mut host)
 status_health(mut indicator, 'last', .error, '  line one\n\n line two  ', mut host)
 content := indicator.primary_content(&Snapshot{}) or { panic('health') }
 assert content.message == '(last) Error: line one line two'
 assert content.tooltip_message or { '' } == '(last) Error:   line one\n\n line two  '
 action := content.callback() or { panic('action') }
 assert action.get().kind == .show_error
 status_health(mut indicator, 'last', .error, 'plain', mut host)
 plain := indicator.primary_content(&Snapshot{}) or { panic('plain') }
 dismiss := plain.callback() or { panic('dismiss') }
 assert dismiss.get().kind == .clear_health
 dismiss.get().invoke(mut indicator, &Snapshot{}, mut host)
 assert indicator.statuses.len == 2
}

fn test_extension_messages_and_formatting_failure_precedence() {
 mut host := FixtureHost{}
 mut indicator := indicator_for(mut host)
 for operation in [ExtensionOperation.install, .upgrade, .remove] {
  snapshot := Snapshot{extension_operations: [ExtensionJob{id: 'vim', operation: operation}]}
  content := indicator.primary_content(&snapshot) or { panic('extension') }
  assert content.message.ends_with('vim extension…')
  assert content.icon == if operation == .upgrade { ActivityIcon.download } else { ActivityIcon.loading_spinner }
 }
 failure := Snapshot{formatting_failure: 'bad', extension_operations: [ExtensionJob{id: 'vim'}]}
 content := indicator.primary_content(&failure) or { panic('formatting') }
 assert content.message == 'Formatting failed: bad. Click to see logs.'
 action := content.callback() or { panic('action') }
 action.get().invoke(mut indicator, &failure, mut host)
 assert host.actions[host.actions.len - 2..] == ['reset_formatting_failure', 'open_log']
}

fn test_deferred_scan_detection_delay_primary_priority_dismiss_and_reset() {
 mut host := FixtureHost{}
 mut indicator := indicator_for(mut host)
 local_unlimited := Snapshot{visible_worktrees: [Worktree{deferred_dirs: 2, local: true}]}
 indicator.update_deferred_scan_status(&local_unlimited, mut host)
 assert indicator.scan_state() == .undetected
 snapshot := Snapshot{now_ms: 100, visible_worktrees: [Worktree{deferred_dirs: 2, local: true, file_scan_depth: 2}]}
 indicator.update_deferred_scan_status(&snapshot, mut host)
 assert indicator.scan_state() == .pending && host.timers.len == 0
 primary := Snapshot{environment_errors: ['blocked']}
 indicator.content_to_render(&primary, mut host) or { panic('primary') }
 assert host.timers.len == 0
 content := indicator.content_to_render(&snapshot, mut host) or { panic('scan') }
 assert content.message == 'Partial file index' && host.timers == [i64(10000)]
 indicator.tick(10099, mut host)
 assert indicator.scan_state() == .shown
 indicator.tick(10100, mut host)
 assert indicator.scan_state() == .dismissed
 before := host.notifications
 indicator.update_deferred_scan_status(&Snapshot{}, mut host)
 assert indicator.scan_state() == .undetected && host.notifications == before
}

fn test_render_popover_menu_cancellation_and_plain_work_no_menu() {
 mut host := FixtureHost{}
 mut indicator := indicator_for(mut host)
 snapshot := Snapshot{servers: [ServerProgress{server_id: 7, pending: [Progress{token: 'a', title: 'Task', is_cancellable: true}, Progress{token: 'b', message: 'working'}]}]}
 view := indicator.render(&snapshot, mut host)
 button := view.button() or { panic('button') }
 assert button.loading && button.tab_index == 0
 factory := view.menu_factory() or { panic('factory') }
 menu := factory.build_menu(&indicator, &snapshot) or { panic('menu') }
 assert menu.entries.len == 2 && menu.entries[0].title == 'Cancel Task'
 assert menu.entries[1].title == 'b: working'
 action := menu.entries[0].cancel_action() or { panic('cancel') }
 assert action.invoke(&indicator, mut host)
 assert host.actions[host.actions.len - 2..] == ['cancel:7:string:a', 'hide_menu']
 plain := Snapshot{servers: [ServerProgress{pending: [Progress{token: 'not cancellable'}]}]}
 assert factory.build_menu(&indicator, &plain) == none
}

fn retired(counter &arc.Atomic[int]) WeakEntity {
 mut host := FixtureHost{releases: counter.clone()}
 indicator := indicator_for(mut host)
 return indicator.downgrade()
}
fn test_drop_cancels_subscriptions_and_weak_observer_expires() {
 counter := arc.new_atomic(0)
 weak := retired(&counter)
 assert weak.upgrade() == none
 assert counter.load() == 9
}

fn test_truncation_counts_unicode_scalars_and_retains_source_extra_ellipsis() {
 text := 'abcdefgh'
 assert truncate_and_trailoff(&text, 5) == 'abcde…'
 unicode := 'ééé'
 assert truncate_and_trailoff(&unicode, 3) == unicode
 assert truncate_and_trailoff(&text, 0) == '…'
 mut host := FixtureHost{}
 mut indicator := indicator_for(mut host)
 long := 'x'.repeat(65)
 snapshot := Snapshot{environment_errors: [long.clone()]}
 view := indicator.render(&snapshot, mut host)
 button := view.button() or { panic('trigger') }
 assert button.label.runes().len == 51 && button.tooltip or { '' } == long
 assert view.menu == none && indicator.hide_setting() == none
}

fn retained_view(mut host FixtureHost) View {
 mut indicator := indicator_for(mut host)
 snapshot := Snapshot{environment_errors: ['retained callback']}
 return indicator.render(&snapshot, mut host)
}

fn test_retained_render_callbacks_are_weak_and_do_not_keep_project_alive() {
 mut host := FixtureHost{}
 view := retained_view(mut host)
 assert !view.listener_alive()
 assert host.releases.load() == 8
 button := view.button() or { panic('retained button') }
 assert button.label == 'retained callback'
}

fn test_show_status_pending_request_error_and_closed_workspace_continuations() {
 mut host := FixtureHost{buffer_pending: true}
 indicator := indicator_for(mut host)
 mut task := indicator.show_status(Event{server_name: 'rust', status: 'pending text'}, mut host)
 assert task.poll(mut host) == .pending
 assert host.edits.len == 0
 host.buffer_pending = false
 host.buffer_failure = 'create failed'
 assert task.poll(mut host) == .failed
 assert task.error_message() == 'create failed'
 assert host.edits.len == 0
 host.buffer_failure = none
 mut closed := indicator.show_status(Event{server_name: 'rust', status: 'closed'}, mut host)
 host.workspace = none
 assert closed.poll(mut host) == .failed
 assert closed.error_message().contains('workspace was dropped')
 assert host.edits == ['Language server rust:\n\nclosed']
 assert host.actions.last() == 'read_only_buffer'
}

fn canceled_status(mut host FixtureHost) {
 indicator := indicator_for(mut host)
 host.buffer_pending = true
 mut task := indicator.show_status(Event{server_name: 's', status: 'cancel'}, mut host)
 assert task.poll(mut host) == .pending
}

fn test_pending_show_status_drop_releases_native_request_and_project_capture() {
 mut host := FixtureHost{}
 canceled_status(mut host)
 assert host.releases.load() == 9
 assert host.edits.len == 0
}

fn test_numeric_progress_token_and_string_token_preserve_cancellation_identity() {
 mut host := FixtureHost{}
 mut indicator := indicator_for(mut host)
 snapshot := Snapshot{servers: [ServerProgress{server_id: 7, pending: [
  Progress{token: i32(123), is_cancellable: true}, Progress{token: '123', is_cancellable: true}]}]}
 view := indicator.render(&snapshot, mut host)
 factory := view.menu_factory() or { panic('factory') }
 menu := factory.build_menu(&indicator, &snapshot) or { panic('menu') }
 numeric := menu.entries[0].cancel_action() or { panic('numeric') }
 string_token := menu.entries[1].cancel_action() or { panic('string') }
 assert numeric.invoke(&indicator, mut host) && string_token.invoke(&indicator, mut host)
 assert 'cancel:7:number:123' in host.actions
 assert 'cancel:7:string:123' in host.actions
}
