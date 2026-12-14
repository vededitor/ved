// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/activity_indicator/src/activity_indicator.rs.
module activityindicator

import sync.arc

pub struct ActivityIndicator {
mut:
 identity Entity @[required]
 project Entity @[required]
 workspace WeakEntity @[required]
 subscriptions []Entity
 statuses []ServerStatus
 fs_jobs []Job
 deferred_scan_message DeferredScanState
 dismiss_timer ?Entity
 dismiss_at_ms i64
}

pub fn new_indicator(project Entity, workspace &Entity, snapshot &Snapshot, mut host Host) ActivityIndicator {
 identity := host.resource('activity_indicator')
 mut subscriptions := []Entity{}
 for kind in ['fs_jobs', 'lsp_store', 'environment', 'git_store', 'project', 'show_status'] {
  subscriptions << host.subscribe(&project, kind, identity.downgrade())
 }
 mut indicator := ActivityIndicator{identity: identity, project: project, workspace: workspace.downgrade(), subscriptions: subscriptions}
 indicator.update_deferred_scan_status(snapshot, mut host)
 return indicator
}

pub fn (indicator &ActivityIndicator) downgrade() WeakEntity { return indicator.identity.downgrade() }
pub fn (indicator &ActivityIndicator) scan_state() DeferredScanState { return indicator.deferred_scan_message }

pub fn (mut indicator ActivityIndicator) job_event(event JobEvent, mut host Host) {
 match event.kind {
  .started {
   for i := indicator.fs_jobs.len - 1; i >= 0; i-- {
    if indicator.fs_jobs[i].id == event.job.id { indicator.fs_jobs.delete(i) }
   }
   indicator.fs_jobs << event.job
  }
  .updated {
   for i in 0 .. indicator.fs_jobs.len {
    if indicator.fs_jobs[i].id == event.job.id {
     previous := indicator.fs_jobs[i].clone()
     indicator.fs_jobs[i] = Job{id: previous.id, start_ms: previous.start_ms, message: event.job.message.clone()}
     break
    }
   }
  }
  .completed {
   for i := indicator.fs_jobs.len - 1; i >= 0; i-- {
    if indicator.fs_jobs[i].id == event.job.id { indicator.fs_jobs.delete(i) }
   }
  }
 }
 host.notify()
}

pub fn (mut indicator ActivityIndicator) language_server_update(name ?string, is_status bool, incoming IncomingStatus, mut host Host) {
 if is_status {
  server_name := name or { return }
  kind := incoming.kind or { return }
  status := match kind {
   .binary {
    binary := incoming.binary or { return }
    if binary == .failed && incoming.message == none { return }
    ServerStatus{name: server_name.clone(), kind: .binary, binary: binary, message: copy_incoming_message(&incoming)}
   }
   .health {
    health := incoming.health or { return }
    ServerStatus{name: server_name.clone(), kind: .health, health: health, message: copy_incoming_message(&incoming)}
   }
  }
  for i := indicator.statuses.len - 1; i >= 0; i-- {
   if indicator.statuses[i].name == server_name { indicator.statuses.delete(i) }
  }
  indicator.statuses << status
 }
 host.notify()
}

pub fn (mut indicator ActivityIndicator) project_event(event ProjectEvent, snapshot &Snapshot, mut host Host) {
 if event in [.worktree_added, .worktree_removed, .worktree_updated_entries] { indicator.update_deferred_scan_status(snapshot, mut host) }
}
pub fn (indicator &ActivityIndicator) environment_errors_updated(mut host Host) { host.notify() }
pub fn (indicator &ActivityIndicator) git_jobs_updated(mut host Host) { host.notify() }

pub fn (indicator &ActivityIndicator) show_status(event Event, mut host Host) ShowStatusTask {
 return ShowStatusTask{request: host.begin_create_buffer(&indicator.project), project: indicator.project.clone(),
  workspace: indicator.workspace.clone(), server_name: event.server_name, status: event.status}
}

pub fn (mut indicator ActivityIndicator) show_error_message(mut host Host) {
 mut shown := false
 mut retained := []ServerStatus{}
 for status in indicator.statuses {
  if !shown && ((status.kind == .binary && status.binary == .failed) ||
   (status.kind == .health && status.health in [.error, .warning])) {
   if message := status.message {
    host.emit(Event{server_name: status.name.clone(), status: message.clone()})
    shown = true
   }
  } else { retained << status.clone() }
 }
 indicator.statuses = retained
}

pub fn (indicator &ActivityIndicator) dismiss_message(snapshot &Snapshot, mut host Host) {
 if snapshot.formatting_failure != none { host.reset_formatting_failure(&indicator.project) }
}

pub fn (indicator &ActivityIndicator) pending_language_server_work['a](snapshot &'a Snapshot) PendingWorkSet['a] {
 mut work := []PendingWork['a]{}
 for server_index := snapshot.servers.len - 1; server_index >= 0; server_index-- {
  mut indices := []int{}
  for index in 0 .. snapshot.servers[server_index].pending.len {
   mut insertion := indices.len
   for pos, other in indices {
    if snapshot.servers[server_index].pending[index].last_update_at > snapshot.servers[server_index].pending[other].last_update_at {
     insertion = pos
     break
    }
   }
   indices.insert(insertion, index)
  }
  for index in indices {
   work << PendingWork['a]{language_server_id: snapshot.servers[server_index].server_id,
    progress_token: &snapshot.servers[server_index].pending[index].token,
    progress: &snapshot.servers[server_index].pending[index]}
  }
 }
 return PendingWorkSet['a]{snapshot: snapshot, items: work}
}

pub fn (indicator &'a ActivityIndicator) pending_environment_error['a](snapshot &'a Snapshot) ?&'a string {
 if snapshot.environment_errors.len > 0 { return &snapshot.environment_errors[0] }
 return none
}

pub fn (mut indicator ActivityIndicator) update_deferred_scan_status(snapshot &Snapshot, mut host Host) {
 mut deferred := false
 for worktree in snapshot.visible_worktrees {
  if worktree.deferred_dirs > 0 && (!worktree.local || worktree.file_scan_depth != none) { deferred = true; break }
 }
 match indicator.deferred_scan_message {
  .undetected { if deferred { indicator.deferred_scan_message = .pending; host.notify() } }
  .pending, .shown {
   if !deferred { indicator.deferred_scan_message = .undetected; indicator.dismiss_timer = none; host.notify() }
  }
  .dismissed { if !deferred { indicator.deferred_scan_message = .undetected } }
 }
}

pub fn (mut indicator ActivityIndicator) content_to_render(snapshot &Snapshot, mut host Host) ?Content {
 if content := indicator.primary_content(snapshot) { return content }
 return indicator.deferred_scan_content(snapshot.now_ms, mut host)
}

fn click(kind ClickKind, names []string) ?arc.Arc[ClickAction] {
 return arc.new(ClickAction{kind: kind, server_names: names})
}

pub fn (mut indicator ActivityIndicator) primary_content(snapshot &Snapshot) ?Content {
 // Show if any direnv calls failed
 if message := indicator.pending_environment_error(snapshot) {
  return Content{icon: .warning, message: message.clone(), on_click: click(.environment, [])}
 }
 // Show any language server has pending activity.
 pending := indicator.pending_language_server_work(snapshot)
 if pending.items.len > 0 {
  first := &pending.items[0]
  mut message := if title := first.progress.title { title.clone() } else { first.progress_token.text() }
  if percentage := first.progress.percentage { message += ' (${percentage}%)' }
  if progress_message := first.progress.message { message += ': ${progress_message}' }
  if pending.items.len > 1 { message += ' + ${pending.items.len - 1} more' }
  return Content{icon: .loading_spinner, message: message}
 }
 for session in snapshot.debug_sessions {
  if !session.started {
   mut tooltip := ?string(none)
   if label := session.label { tooltip = label.clone() }
   return Content{icon: .loading_spinner, message: 'Debug: ${session.adapter}', tooltip_message: tooltip}
  }
 }
 // Show any long-running git command
 if job := snapshot.git_job {
  if snapshot.now_ms - job.start_ms >= git_operation_delay_ms { return Content{icon: .loading_spinner, message: job.message.clone()} }
 }
 // Show any long-running fs command
 for job in indicator.fs_jobs {
  if snapshot.now_ms - job.start_ms >= git_operation_delay_ms { return Content{icon: .loading_spinner, message: job.message.clone()} }
 }
 // Show any language server installation info.
 mut downloading := []string{}
 mut checking := []string{}
 mut failed := []string{}
 mut health_messages := []ServerStatus{}
 mut clear := []string{}
 for status in indicator.statuses {
  if status.kind == .binary {
   match status.binary {
    .starting, .stopping, .none {}
    .stopped { clear << status.name.clone() }
    .checking_for_update { checking << status.name.clone() }
    .downloading { downloading << status.name.clone() }
    .failed { failed << status.name.clone() }
   }
  } else {
   if status.message != none { health_messages << status.clone() }
   else { clear << status.name.clone() }
  }
 }
 indicator.clear_statuses(&clear)
 mut greatest_health := 0
 for index, status in health_messages {
  if int(status.health) >= int(health_messages[greatest_health].health) { greatest_health = index }
 }
 if downloading.len > 0 {
  message := 'Downloading ${downloading.clone().join(', ')}...'
  return Content{icon: .download, message: message, on_click: click(.clear_statuses, downloading)}
 }
 if checking.len > 0 {
  message := 'Checking for updates to ${checking.clone().join(', ')}...'
  return Content{icon: .download, message: message, on_click: click(.clear_statuses, checking)}
 }
 if failed.len > 0 {
  return Content{icon: .warning, message: 'Failed to run ${failed.join(', ')}. Click to show error.', on_click: click(.show_error, [])}
 }
 // Show any formatting failure
 if failure := snapshot.formatting_failure {
  return Content{icon: .warning, message: 'Formatting failed: ${failure}. Click to see logs.', on_click: click(.formatting, [])}
 }
 // Show any health messages for the language servers
 if health_messages.len > 0 {
  status := health_messages[greatest_health].clone()
  message := status.message or { '' }
  prefix := match status.health { .ok { '(${status.name}) ' } .warning { '(${status.name}) Warning: ' } .error { '(${status.name}) Error: ' } }
  mut lines := []string{}
  for line in message.split_into_lines() {
   trimmed := line.trim_space()
   if trimmed.len > 0 { lines << trimmed.clone() }
  }
  single := lines.join(' ')
  limit := if prefix.len < max_message_len { max_message_len - prefix.len } else { 0 }
  truncated := truncate_and_trailoff(&single, limit)
  altered := single != message || truncated != single
  mut tooltip := ?string(none)
  if altered { tooltip = '${prefix}${message}' }
  action := if altered { click(.show_error, []) } else { click(.clear_health, [status.name.clone()]) }
  return Content{icon: .warning, message: '${prefix}${truncated}', tooltip_message: tooltip, on_click: action}
 }
 // Show any extension installation info.
 if snapshot.extension_operations.len > 0 {
  job := &snapshot.extension_operations[0]
  message := match job.operation { .install { 'Installing ${job.id} extension…' } .upgrade { 'Updating ${job.id} extension…' } .remove { 'Removing ${job.id} extension…' } }
  return Content{icon: if job.operation == .upgrade { .download } else { .loading_spinner }, message: message, on_click: click(.dismiss_formatting, [])}
 }
 return none
}

fn (mut indicator ActivityIndicator) clear_statuses(names &[]string) {
 for i := indicator.statuses.len - 1; i >= 0; i-- {
  if indicator.statuses[i].name in *names { indicator.statuses.delete(i) }
 }
}

pub fn (mut indicator ActivityIndicator) deferred_scan_content(now_ms i64, mut host Host) ?Content {
 if indicator.deferred_scan_message !in [.pending, .shown] { return none }
 if indicator.deferred_scan_message == .pending {
  indicator.dismiss_timer = host.timer(deferred_scan_message_timeout_ms, indicator.downgrade())
  indicator.dismiss_at_ms = now_ms + deferred_scan_message_timeout_ms
  indicator.deferred_scan_message = .shown
 }
 return Content{icon: .info, message: 'Partial file index',
  tooltip_message: 'Directories outside of git repositories and deeper than the `file_scan_depth` setting will be indexed on demand.',
  on_click: click(.dismiss_scan, [])}
}

pub fn (mut indicator ActivityIndicator) tick(now_ms i64, mut host Host) {
 if indicator.deferred_scan_message == .shown && indicator.dismiss_timer != none && now_ms >= indicator.dismiss_at_ms {
  indicator.deferred_scan_message = .dismissed
  indicator.clear_dismiss_timer()
  host.notify()
 }
}

pub fn (action &ClickAction) invoke(mut indicator ActivityIndicator, snapshot &Snapshot, mut host Host) {
 match action.kind {
  .environment { host.pop_environment_error(&indicator.project); host.open_log() }
  .clear_statuses { indicator.clear_statuses(&action.server_names); indicator.dismiss_message(snapshot, mut host) }
  .show_error { indicator.show_error_message(mut host) }
  .formatting { host.reset_formatting_failure(&indicator.project); host.open_log() }
  .clear_health { indicator.clear_statuses(&action.server_names); host.notify() }
  .dismiss_formatting { indicator.dismiss_message(snapshot, mut host) }
  .dismiss_scan { indicator.deferred_scan_message = .dismissed; indicator.dismiss_timer = none; host.notify() }
 }
}

fn copy_incoming_message(incoming &IncomingStatus) ?string {
 if message := incoming.message { return message.clone() }
 return none
}

fn (mut indicator ActivityIndicator) clear_dismiss_timer() { indicator.dismiss_timer = none }
