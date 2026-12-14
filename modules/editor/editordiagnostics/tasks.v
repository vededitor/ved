// SPDX-License-Identifier: GPL-3.0-or-later
module editordiagnostics

import sync.arc

struct InlineCancellation implements Drop {
	cancelled arc.Atomic[bool]
	native    arc.Arc[NativeHandle]
}

@[markused]
fn (mut cancellation InlineCancellation) drop() {
	cancellation.cancelled.store(true)
	cancellation.native.drop()
	cancellation.cancelled.drop()
}

pub struct InlineTask implements Drop {
	editor    arc.Weak[NativeHandle]
	debounce  ?u64
	cancelled arc.Atomic[bool]
mut:
	completed bool
}

@[markused]
fn (mut task InlineTask) drop() {
	task.editor.drop()
	task.cancelled.drop()
}

pub struct InlineWork implements Drop {
pub:
	snapshot BufferSnapshot
}

@[markused]
fn (mut work InlineWork) drop() { work.snapshot.drop() }

pub struct InlineCompletion implements Drop {
	editor    arc.Weak[NativeHandle]
	cancelled arc.Atomic[bool]
	entries   []InlineEntry
}

@[markused]
fn (mut completion InlineCompletion) drop() {
	completion.editor.drop()
	completion.cancelled.drop()
	unsafe { completion.entries.free() }
}

// The native scheduler awaits this worker without holding an editor borrow.
// run_inline_background must run compute_inline on its background executor and
// return that worker's actual result. The immutable snapshot is its sole input.
pub fn complete_inline_task(mut task InlineTask, mut host Host) ?InlineCompletion {
	if task.completed || task.cancelled.load() { return none }
	task.completed = true
	if delay := task.debounce { host.await_timer(delay) }
	if task.cancelled.load() { return none }
	snapshot := snapshot_for_inline(&task.editor, mut host) or { return none }
	entries := host.run_inline_background(InlineWork{ snapshot: snapshot })
	if task.cancelled.load() { return none }
	return InlineCompletion{ editor: task.editor.clone(), cancelled: task.cancelled.clone(), entries: entries }
}

fn snapshot_for_inline(editor &arc.Weak[NativeHandle], mut host Host) ?BufferSnapshot {
	mut owner := editor.upgrade() or { return none }
	defer { owner.drop() }
	return host.buffer_snapshot(owner.get().id)
}

pub fn compute_inline(work InlineWork, mut host Host) []InlineEntry {
	mut entries := []InlineEntry{}
	mut source := host.diagnostic_source(&work.snapshot, OffsetRange{ start: 0, end: work.snapshot.len() })
	defer { drop_owned(source) }
	for {
		index := source.next() or { break }
		entry := work.snapshot.entry(index)
		start := host.anchor_before(work.snapshot.id(), entry.range.start)
		position := inline_insertion_index(&entries, start, work.snapshot.id(), mut host)
		value := make_inline_entry(entry, start, host.offset_to_point(work.snapshot.id(), entry.range.start))
		insert_inline(mut entries, position, value)
	}
	return entries
}

fn insert_inline(mut entries []InlineEntry, position int, value InlineEntry) {
	entries.insert(position, value)
}

fn make_inline_entry(entry &DiagnosticEntry, anchor Anchor, point Point) InlineEntry {
	text := &entry.diagnostic.message.text
	message := if newline := text.index('\n') { text[..newline].clone() } else { text.clone() }
	return InlineEntry{
		anchor:     anchor
		diagnostic: InlineDiagnostic{
			message:    message
			group_id:   entry.diagnostic.group_id
			start:      point
			is_primary: entry.diagnostic.is_primary
			severity:   entry.diagnostic.severity
		}
	}
}

// Rust slice binary_search_by chooses the final probe when keys compare equal;
// inserting at that returned Ok/Err index also preserves its tie behavior.
fn inline_insertion_index(entries &[]InlineEntry, target Anchor, snapshot_id u64, mut host Host) int {
	mut size := entries.len
	if size == 0 { return 0 }
	mut base := 0
	for size > 1 {
		half := size / 2
		mid := base + half
		comparison := host.anchor_compare(snapshot_id, entries[mid].anchor, target)
		if comparison <= 0 { base = mid }
		size -= half
	}
	comparison := host.anchor_compare(snapshot_id, entries[base].anchor, target)
	return if comparison < 0 { base + 1 } else { base }
}

pub fn finish_inline(mut editor EditorState, completion InlineCompletion, mut host Host) {
	if completion.cancelled.load() { return }
	mut owner := completion.editor.upgrade() or { return }
	defer { owner.drop() }
	mut current := editor.entity.upgrade() or { return }
	defer { current.drop() }
	if !arc.ptr_eq(&owner, &current) { return }
	editor.inline_diagnostics = completion.entries.clone()
	host.notify(editor.id)
}

pub struct PullFactory implements Drop {
	project   arc.Weak[NativeHandle]
	buffer_id u64
	debounce  u64
}

@[markused]
fn (mut factory PullFactory) drop() { factory.project.drop() }

pub fn (factory &PullFactory) new_task(buffer arc.Arc[NativeHandle]) PullTask {
	return PullTask{ project: factory.project.clone(), buffer_id: factory.buffer_id, debounce: factory.debounce, buffers: [buffer] }
}

pub struct PullTask implements Drop {
	project   arc.Weak[NativeHandle]
	buffer_id u64
	debounce  u64
mut:
	buffers   []arc.Arc[NativeHandle]
	completed bool
}

fn (mut task PullTask) take_buffer() arc.Arc[NativeHandle] { return task.buffers.pop() }

@[markused]
fn (mut task PullTask) drop() {
	task.project.drop()
	release_handles(mut task.buffers)
	unsafe { task.buffers.free() }
}

pub fn (mut editor EditorState) pull_diagnostics(buffer_id u64, mut host Host) ?Unit {
	// `ActiveDiagnostic::All` is a special mode where editor's diagnostics are managed by the external view,
	// skip any LSP updates for it.
	if editor.active == .all || !editor.diagnostics_enabled() { return none }
	settings := host.pull_settings()
	if !settings.enabled { return none }
	project := weak_project(editor.id, mut host) or { return none }
	buffer := host.buffer(editor.id, buffer_id) or { return none }
	factory := PullFactory{ project: project, buffer_id: buffer_id, debounce: settings.debounce_ms }
	host.spawn_lsp_data_tasks(editor.id, .pull_diagnostics, buffer_id, [buffer], factory)
	return Unit{}
}

fn weak_project(editor_id u64, mut host Host) ?arc.Weak[NativeHandle] {
	mut project := host.project(editor_id) or { return none }
	defer { project.drop() }
	return project.downgrade()
}

// Upgrade only for the project.update that constructs the native LSP future;
// the temporary strong project owner is gone before the future is awaited.
fn begin_pull(project &arc.Weak[NativeHandle], buffer arc.Arc[NativeHandle], mut host Host) ?PullSource {
	mut owner := project.upgrade() or { return none }
	defer { owner.drop() }
	return host.begin_pull(&owner, buffer)
}

pub fn complete_pull_task(mut task PullTask, mut host Host) {
	if task.completed { return }
	task.completed = true
	host.await_timer(task.debounce)
	if mut source := begin_pull(&task.project, task.take_buffer(), mut host) {
		defer { drop_owned(source) }
		source.await_result() or {
			message := err.msg()
			host.log_error(&message)
		}
	}
	if mut project := task.project.upgrade() {
		defer { project.drop() }
		host.pull_document_diagnostics_for_buffer_edit(&project, task.buffer_id)
	} else {
		host.log_expired_project_update()
	}
}
