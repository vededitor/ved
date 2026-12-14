// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/diagnostics/src/items.rs at 1ee5d079.
module diagnosticsitems

import sync.arc

pub struct Summary implements Copy { pub: error_count u64 warning_count u64 }
pub enum Severity { error warning information hint }
pub struct Diagnostic implements IClone {
pub:
	severity Severity
	message string
	metadata map[string]string
}
pub struct Entry implements IClone { pub: start int end int diagnostic Diagnostic }
pub struct Workspace implements Owned { pub: id u64 }
pub struct Editor implements Owned { pub: id u64 }

pub struct Subscription implements Drop {
mut:
	disposed bool
pub:
	id u64
	release fn (u64) @[required]
}
@[markused]
pub fn (mut subscription Subscription) drop() {
	if subscription.disposed { return }
	subscription.disposed = true
	subscription.release(subscription.id)
}

// The host supplies actual editor/project snapshots and native UI operations.
// It drives project_event, update and advance from its subscriptions/executor.
pub interface Backend {
mut:
	summary(workspace_id u64) Summary
	subscribe_project(workspace_id u64) Subscription
	observe_editor(editor_id u64) Subscription
	diagnostics_at_newest_cursor(editor_id u64) []Entry
	any_active_diagnostics(editor_id u64) bool
	go_to_next_diagnostic(editor_id u64)
	deploy_project_diagnostics(workspace_id u64, include_warnings bool)
	notify()
}

pub enum ProjectEvent { disk_started disk_finished server_removed diagnostics_updated other }

pub struct DiagnosticIndicator implements Drop {
mut:
	summary Summary
	workspace arc.Weak[Workspace]
	active_editor ?arc.Weak[Editor]
	current_diagnostic ?Diagnostic
	observe_active_editor ?Subscription
	project_subscription Subscription
	pending_diagnostic ?Diagnostic
	diagnostic_pending bool
	diagnostic_due u64
	summary_pending bool
	summary_due u64
	disposed bool
}

pub fn new_indicator(workspace &arc.Arc[Workspace], mut backend Backend) DiagnosticIndicator {
	id := workspace.get().id
	return DiagnosticIndicator{
		summary: backend.summary(id)
		workspace: workspace.downgrade()
		project_subscription: backend.subscribe_project(id)
	}
}

@[markused]
pub fn (mut indicator DiagnosticIndicator) drop() {
	if indicator.disposed { return }
	indicator.disposed = true
	indicator.workspace.drop()
	if mut editor := indicator.active_editor { editor.drop() }
	indicator.active_editor = none
	if mut subscription := indicator.observe_active_editor { subscription.drop() }
	indicator.observe_active_editor = none
	indicator.project_subscription.drop()
	indicator.current_diagnostic = none
	indicator.pending_diagnostic = none
	indicator.diagnostic_pending = false
	indicator.summary_pending = false
}

pub fn (indicator &DiagnosticIndicator) summary() Summary { return indicator.summary }
pub fn (indicator &DiagnosticIndicator) current() ?Diagnostic {
	if diagnostic := indicator.current_diagnostic { return diagnostic.clone() }
	return none
}

pub fn (mut indicator DiagnosticIndicator) project_event(event ProjectEvent, now_ms u64, mut backend Backend) {
	match event {
		.disk_started { backend.notify() }
		.disk_finished, .server_removed {
			if mut workspace := indicator.workspace.upgrade() {
				indicator.summary = backend.summary(workspace.get().id)
				workspace.drop()
				backend.notify()
			}
		}
		.diagnostics_updated {
			// Replacing the pending task cancels the previous 30 ms timer.
			indicator.summary_pending = true
			indicator.summary_due = now_ms + 30
		}
		.other {}
	}
}

pub fn (indicator &DiagnosticIndicator) any_active_diagnostics(mut backend Backend) bool {
	if editor := indicator.active_editor {
		if mut strong := editor.upgrade() {
			result := backend.any_active_diagnostics(strong.get().id)
			strong.drop()
			return result
		}
	}
	return false
}

pub fn (indicator &DiagnosticIndicator) go_to_next_diagnostic(mut backend Backend) {
	if editor := indicator.active_editor {
		if mut strong := editor.upgrade() {
			backend.go_to_next_diagnostic(strong.get().id)
			strong.drop()
		}
	}
}

fn choose_diagnostic(entries &[]Entry) ?Diagnostic {
	mut best := -1
	for i, entry in entries {
		if entry.start == entry.end { continue }
		if best < 0 || int(entry.diagnostic.severity) < int(entries[best].diagnostic.severity)
			|| (entry.diagnostic.severity == entries[best].diagnostic.severity && entry.end - entry.start < entries[best].end - entries[best].start) {
			best = i
		}
	}
	if best < 0 { return none }
	return entries[best].diagnostic.clone()
}

pub fn (mut indicator DiagnosticIndicator) update(editor &arc.Arc[Editor], now_ms u64, mut backend Backend) {
	entries := backend.diagnostics_at_newest_cursor(editor.get().id)
	next := choose_diagnostic(&entries)
	if next != indicator.current_diagnostic {
		indicator.pending_diagnostic = next
		indicator.diagnostic_pending = true
		indicator.diagnostic_due = now_ms + 50
	}
}

// advance is the executor adapter's timer-completion entry point. It reads the
// latest project summary at completion and commits the captured diagnostic.
pub fn (mut indicator DiagnosticIndicator) advance(now_ms u64, mut backend Backend) {
	if indicator.disposed { return }
	if indicator.summary_pending && now_ms >= indicator.summary_due {
		indicator.summary_pending = false
		if mut workspace := indicator.workspace.upgrade() {
			indicator.summary = backend.summary(workspace.get().id)
			workspace.drop()
			backend.notify()
		}
	}
	if indicator.diagnostic_pending && now_ms >= indicator.diagnostic_due {
		indicator.diagnostic_pending = false
		if diagnostic := indicator.pending_diagnostic {
			indicator.current_diagnostic = diagnostic
		} else { indicator.current_diagnostic = none }
		indicator.pending_diagnostic = none
		backend.notify()
	}
}

pub fn (mut indicator DiagnosticIndicator) set_active_pane_item(editor ?arc.Arc[Editor], now_ms u64, mut backend Backend) {
	if mut old := indicator.active_editor { old.drop() }
	indicator.active_editor = none
	if mut old := indicator.observe_active_editor { old.drop() }
	indicator.observe_active_editor = none
	if mut active := editor {
		indicator.active_editor = active.downgrade()
		indicator.observe_active_editor = backend.observe_editor(active.get().id)
		indicator.update(&active, now_ms, mut backend)
		active.drop()
	} else { indicator.current_diagnostic = none }
	backend.notify()
}

pub struct Settings { pub mut: diagnostics_button ?bool }
pub struct HideStatusItem implements Copy {}
pub fn (indicator &DiagnosticIndicator) hide_setting() ?HideStatusItem { return HideStatusItem{} }
pub fn (_ HideStatusItem) apply(mut settings Settings) { settings.diagnostics_button = false }

pub struct Counter implements IClone { pub: icon string color string count string }
pub struct MessageButton implements IClone {
pub:
	id string = 'diagnostic_message'
	message string
	tooltip string
	action string = 'GoToDiagnostic'
	truncate bool = true
	tab_index int
	label_size string = 'Small'
}
pub struct RenderedIndicator implements IClone {
pub:
	id string = 'diagnostic-indicator'
	hidden bool
	gap int = 2
	minimum_width int
	overflow_x_hidden bool = true
	count_gap int = 1
	icon_size string = 'Small'
	label_size string = 'Small'
	tab_index int
	aria_label string
	tooltip string = 'Project Diagnostics'
	action string = 'Deploy'
	counters []Counter
	status ?MessageButton
}

pub fn (indicator &DiagnosticIndicator) render(button_enabled bool, mut backend Backend) RenderedIndicator {
	if !button_enabled { return RenderedIndicator{hidden: true} }
	mut counters := []Counter{}
	mut parts := []string{}
	if indicator.summary.error_count == 0 && indicator.summary.warning_count == 0 {
		counters << Counter{icon: 'Check', color: 'Default'}
	} else {
		if indicator.summary.error_count > 0 {
			count := indicator.summary.error_count
			counters << Counter{icon: 'XCircle', color: 'Error', count: count.str()}
			parts << '${count} error${if count == 1 { '' } else { 's' }}'
		}
		if indicator.summary.warning_count > 0 {
			count := indicator.summary.warning_count
			counters << Counter{icon: 'Warning', color: 'Warning', count: count.str()}
			parts << '${count} warning${if count == 1 { '' } else { 's' }}'
		}
	}
	label := if parts.len == 0 { 'Project diagnostics: no problems' } else { 'Project diagnostics: ' + parts.join(', ') }
	mut status := ?MessageButton(none)
	if diagnostic := indicator.current_diagnostic {
		message := diagnostic.message.all_before('\n')
		tooltip := if indicator.any_active_diagnostics(mut backend) { 'Next Diagnostic' } else { 'Expand Diagnostics' }
		status = MessageButton{message: message, tooltip: tooltip}
	}
	return RenderedIndicator{counters: counters, aria_label: label, status: status}
}

pub fn (indicator &DiagnosticIndicator) click_project_diagnostics(mut backend Backend) {
	if mut workspace := indicator.workspace.upgrade() {
		backend.deploy_project_diagnostics(workspace.get().id, indicator.summary.error_count == 0 && indicator.summary.warning_count > 0)
		workspace.drop()
	}
}
