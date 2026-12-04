// SPDX-License-Identifier: GPL-3.0-or-later
module documentsymbols

import sync.arc

pub enum OutlineStage { immediate refresh background done }

// An owned future. An LSP task waits for the cloned refresh completion and then
// borrows the live editor; a background task owns its snapshot/theme request.
pub struct OutlineTask implements Drop {
mut:
	stage OutlineStage
	buffer_id u64
	editors []arc.Weak[EditorIdentity]
	waiting []SharedCompletion
	requests []OutlineRequest
}

pub fn (task &OutlineTask) is_done() bool { return task.stage == .done }

pub fn (mut task OutlineTask) poll(editor ?&Editor) ?SymbolItems {
	match task.stage {
		.immediate { task.stage = .done; return SymbolItems{} }
		.done { return none }
		.background {
			items := task.requests[0].poll() or { return none }
			task.stage = .done
			for task.requests.len > 0 { drop_owned(task.requests.pop()) }
			return items
		}
		.refresh {
			if task.waiting.len > 0 && !task.waiting[0].is_ready() { return none }
			task.stage = .done
			mut guard := task.editors[0].upgrade() or { return SymbolItems{} }
			defer { guard.drop() }
			active := editor or { return SymbolItems{} }
			if !arc.ptr_eq(&guard, &active.identity) { return SymbolItems{} }
			return active.symbols_for(task.buffer_id)
		}
	}
}

@[markused]
pub fn (mut task OutlineTask) drop() {
	for task.editors.len > 0 { drop_owned(task.editors.pop()) }
	for task.waiting.len > 0 { drop_owned(task.waiting.pop()) }
	for task.requests.len > 0 { drop_owned(task.requests.pop()) }
	unsafe { task.editors.free(); task.waiting.free(); task.requests.free() }
}

struct RefreshCapture implements Drop {
mut:
	project arc.Weak[ProjectIdentity]
	editor arc.Weak[EditorIdentity]
	buffer arc.Arc[BufferIdentity]
	completion SharedCompletion
}

@[markused]
fn (mut capture RefreshCapture) drop() {
	// Shared Task awaiters resume when the continuation finishes or is cancelled.
	capture.completion.finish()
	capture.completion.drop()
	capture.project.drop()
	capture.editor.drop()
	capture.buffer.drop()
}

pub enum RefreshStage { initial debounce fetching done }

// Each pending native operation remains an owner until the next poll or drop.
// No borrowed editor/project state crosses either Rust await point.
pub struct RefreshTask implements Drop {
mut:
	stage RefreshStage
	captures []RefreshCapture
	timers []Timer
	requests []SymbolRequest
}

pub fn (task &RefreshTask) is_done() bool { return task.stage == .done }

fn begin_request(capture &RefreshCapture, mut runtime TaskRuntime) !SymbolRequest {
	project := capture.project.upgrade() or { return error('project is closed') }
	return runtime.fetch_document_symbols(project.get(), capture.buffer.get())
}

pub fn (mut task RefreshTask) poll(mut runtime TaskRuntime) ?RefreshUpdate {
	if task.stage == .done { return none }
	if task.stage == .initial {
		task.timers << runtime.start_timer(lsp_request_debounce_timeout_ms)
		task.stage = .debounce
	}
	if task.stage == .debounce {
		if !task.timers[0].poll() { return none }
		for task.timers.len > 0 { drop_owned(task.timers.pop()) }
		request := begin_request(&task.captures[0], mut runtime) or {
			task.stage = .done
			for task.captures.len > 0 { drop_owned(task.captures.pop()) }
			return none
		}
		task.requests << request
		task.stage = .fetching
	}
	items := task.requests[0].poll() or { return none }
	for task.requests.len > 0 { drop_owned(task.requests.pop()) }
	task.stage = .done
	return RefreshUpdate{ capture: task.captures.pop(), values: [items] }
}

@[markused]
pub fn (mut task RefreshTask) drop() {
	for task.timers.len > 0 { drop_owned(task.timers.pop()) }
	for task.requests.len > 0 { drop_owned(task.requests.pop()) }
	for task.captures.len > 0 { drop_owned(task.captures.pop()) }
	unsafe { task.timers.free(); task.requests.free(); task.captures.free() }
}

// GPUI's final weak-editor update is an owned one-shot continuation. The host
// consumes it under editor update access, or drops it if the editor is closed.
pub struct RefreshUpdate {
	capture RefreshCapture
mut:
	// Take from an owning one-slot carrier before destroying the continuation.
	// This avoids the current compiler retaining cleanup for a moved struct field.
	values []SymbolItems
}

fn take_update_items(mut update RefreshUpdate) SymbolItems { return update.values.pop() }

struct RuntimeWords {
	runtime &TaskRuntime
}

fn (words &RuntimeWords) word_boundaries(text &string) []Range[int] {
	return words.runtime.word_boundaries(text)
}

pub fn apply_refresh(update RefreshUpdate, mut editor Editor, mut runtime TaskRuntime) bool {
	mut owned := update
	guard := owned.capture.editor.upgrade() or { return false }
	if !arc.ptr_eq(&guard, &editor.identity) { return false }
	syntax := runtime.syntax_theme()
	display := runtime.display_snapshot(editor.id())
	buffer_id := owned.capture.buffer.get().id
	language := runtime.buffer_language(buffer_id)
	words := RuntimeWords{ runtime: &runtime }
	for index in 0 .. owned.values[0].items.len {
		if highlights := highlights_from_buffer(&display, &owned.values[0].items[index], &syntax, &words) {
			owned.values[0].items[index].highlight_ranges = highlights
		} else if value := language {
			owned.values[0].items[index].highlight_ranges = runtime.highlight_ranges_from_text(&owned.values[0].items[index].text, value, &syntax)
		}
	}
	editor.set_symbols(buffer_id, take_update_items(mut owned))
	runtime.refresh_outline_symbols_at_cursor(editor.id())
	return true
}
