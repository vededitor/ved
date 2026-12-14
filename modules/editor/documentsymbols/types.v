// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of Zed crates/editor/src/document_symbols.rs.
module documentsymbols

import sync.arc

pub struct Range[T] implements Copy {
pub:
	start T
	end T
}

// Native stable-anchor identities. Offsets are resolved by the snapshot adapter.
pub struct TextAnchor implements Copy {
pub:
	buffer_id u64
	token u64
}

pub struct Anchor implements Copy {
pub:
	token u64
}

pub struct Point implements Copy {
pub mut:
	row int
	column int
}

// A Copy descriptor for the native GPUI HighlightStyle value.
pub struct HighlightStyle implements Copy {
pub:
	id u64
}

pub struct Highlight implements Copy {
pub:
	range Range[int]
	style HighlightStyle
}

pub struct SyntaxTheme implements IClone {
pub:
	styles map[u64]HighlightStyle
}

pub struct SymbolItem[A] implements IClone {
pub:
	depth usize
	range Range[A]
	selection_range Range[A]
	source_range_for_text Range[A]
	text string
	name_ranges []Range[int]
	body_range ?Range[A]
	annotation_range ?Range[A]
pub mut:
	highlight_ranges []Highlight
}

pub struct SymbolItems implements IClone {
pub mut:
	items []SymbolItem[TextAnchor]
}

pub struct CursorSymbols {
pub:
	buffer_id u64
	items []SymbolItem[Anchor]
}

pub struct CursorBuffer implements Copy {
pub:
	anchor TextAnchor
	remote_id u64
}

pub struct Chunk {
pub:
	text string
	syntax_highlight_id ?u64
}

pub struct LanguageAwareStyling implements Copy {
pub:
	tree_sitter bool
	diagnostics bool
}

pub struct Language implements Copy {
pub:
	id u64
}

// Native owners implement Drop; their captured fields belong to that owner.
// No raw function closure is used as an ownership-bearing callback.
pub interface NativeOwner {
mut:
	drop()
}

pub struct BufferIdentity implements Drop {
pub:
	id u64
mut:
	owners []NativeOwner
}

pub struct ProjectIdentity implements Drop {
pub:
	id u64
mut:
	owners []NativeOwner
}

pub struct EditorIdentity implements Copy {
pub:
	id u64
}

pub fn new_buffer(id u64, owner NativeOwner) arc.Arc[BufferIdentity] {
	return arc.new(BufferIdentity{ id: id, owners: [owner] })
}

pub fn new_project(id u64, owner NativeOwner) arc.Arc[ProjectIdentity] {
	return arc.new(ProjectIdentity{ id: id, owners: [owner] })
}

@[markused]
fn (mut identity BufferIdentity) drop() {
	for identity.owners.len > 0 { drop_owned(identity.owners.pop()) }
	unsafe { identity.owners.free() }
}

@[markused]
fn (mut identity ProjectIdentity) drop() {
	for identity.owners.len > 0 { drop_owned(identity.owners.pop()) }
	unsafe { identity.owners.free() }
}

pub struct SharedCompletion implements Drop {
mut:
	ready arc.Atomic[bool]
}

pub fn new_completion() SharedCompletion {
	return SharedCompletion{ ready: arc.new_atomic(false) }
}

pub fn (completion &SharedCompletion) clone() SharedCompletion {
	return SharedCompletion{ ready: completion.ready.clone() }
}

pub fn (completion &SharedCompletion) is_ready() bool { return completion.ready.load() }
pub fn (completion &SharedCompletion) finish() { completion.ready.store(true) }

@[markused]
pub fn (mut completion SharedCompletion) drop() { completion.ready.drop() }

pub struct Editor implements Drop {
	identity arc.Arc[EditorIdentity]
mut:
	projects []arc.Arc[ProjectIdentity]
	buffers map[u64]arc.Arc[BufferIdentity]
	symbols map[u64]SymbolItems
	refresh_tasks map[u64]SharedCompletion
}

pub fn new_editor(id u64) Editor {
	return Editor{ identity: arc.new(EditorIdentity{ id: id }) }
}

pub fn (editor &Editor) id() u64 { return editor.identity.get().id }

pub fn (mut editor Editor) set_project(project arc.Arc[ProjectIdentity]) {
	editor.projects.clear()
	editor.projects << project
}

pub fn (mut editor Editor) clear_project() { editor.projects.clear() }

pub fn (mut editor Editor) add_buffer(buffer arc.Arc[BufferIdentity]) {
	editor.buffers[buffer.get().id] = buffer
}

pub fn (mut editor Editor) remove_buffer(id u64) { editor.buffers.delete(id) }

pub fn (mut editor Editor) set_symbols(id u64, symbols SymbolItems) { editor.symbols[id] = symbols }

pub fn (editor &Editor) symbols_for(id u64) SymbolItems {
	if id !in editor.symbols { return SymbolItems{} }
	// Borrow the entry without cloning its native owners or changing the map.
	entry := unsafe { &editor.symbols[id] }
	return entry.clone()
}

pub fn (editor &Editor) weak_identity() arc.Weak[EditorIdentity] { return editor.identity.downgrade() }

@[markused]
pub fn (mut editor Editor) drop() {
	editor.identity.drop()
	for editor.projects.len > 0 { drop_owned(editor.projects.pop()) }
	// Ownership lowering destroys each owning map value before the map storage.
	unsafe {
		editor.projects.free()
		editor.buffers.free()
		editor.symbols.free()
		editor.refresh_tasks.free()
	}
}

pub enum LspDataKind { document_symbols }

pub struct TaskBatch {
pub mut:
	tasks []RefreshTask
}

// This value is defined in the pinned sibling editor.rs.
pub const lsp_request_debounce_timeout_ms = u64(50)
