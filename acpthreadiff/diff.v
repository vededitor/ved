// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of Zed crates/acp_thread/src/diff.rs.
module acpthreadiff

import sync.arc

// One-slot alternatives preserve Rust enum ownership without copying a variant
// out of a borrowed V sum type. Exactly one array is populated by constructors.
pub struct Diff implements Drop {
mut:
	pending   []PendingDiff
	finalized []FinalizedDiff
	dropped   bool
}

pub struct PendingDiff implements Drop {
mut:
	multibuffer     arc.Arc[NativeHandle]
	base_text       arc.Arc[string]
	new_buffer      arc.Arc[NativeHandle]
	diff            arc.Arc[NativeHandle]
	revealed_ranges []AnchorRange
	subscription    arc.Arc[NativeHandle]
	update_diff     []arc.Arc[NativeHandle]
	dropped         bool
}

pub struct FinalizedDiff implements Drop {
mut:
	path             string
	base_text        arc.Arc[string]
	base_text_exists bool
	deferred         []DeferredSource
	resolved         []ResolvedFinalized
	dropped          bool
}

struct DeferredSource implements Drop {
mut:
	new_text          []string
	language_registry arc.Arc[NativeHandle]
	has_changes       ?bool
	dropped           bool
}

pub struct ResolvedFinalized implements Drop {
mut:
	new_buffer  arc.Arc[NativeHandle]
	multibuffer arc.Arc[NativeHandle]
	update_diff arc.Arc[NativeHandle]
	populated   arc.Atomic[bool]
}

@[markused]
fn (mut value Diff) drop() {
	if value.dropped { return }
	value.dropped = true
	for value.pending.len > 0 {
		pending := value.pending.pop()
		drop_owned(pending)
	}
	for value.finalized.len > 0 {
		finalized := value.finalized.pop()
		drop_owned(finalized)
	}
	unsafe {
		value.pending.free()
		value.finalized.free()
	}
}

@[markused]
fn (mut value PendingDiff) drop() {
	if value.dropped { return }
	value.dropped = true
	value.multibuffer.drop()
	value.base_text.drop()
	value.new_buffer.drop()
	value.diff.drop()
	value.subscription.drop()
	release_handles(mut value.update_diff)
	unsafe {
		value.revealed_ranges.free()
		value.update_diff.free()
	}
}

@[markused]
fn (mut value FinalizedDiff) drop() {
	if value.dropped { return }
	value.dropped = true
	value.base_text.drop()
	for value.deferred.len > 0 {
		deferred := value.deferred.pop()
		drop_owned(deferred)
	}
	for value.resolved.len > 0 {
		resolved := value.resolved.pop()
		drop_owned(resolved)
	}
	unsafe {
		value.path.free()
		value.deferred.free()
		value.resolved.free()
	}
}

@[markused]
fn (mut value DeferredSource) drop() {
	if value.dropped { return }
	value.dropped = true
	value.language_registry.drop()
	for value.new_text.len > 0 {
		text := value.new_text.pop()
		drop_owned(text)
	}
	unsafe { value.new_text.free() }
}

@[markused]
fn (mut value ResolvedFinalized) drop() {
	value.new_buffer.drop()
	value.multibuffer.drop()
	value.update_diff.drop()
	value.populated.drop()
}

pub fn finalized(path string, old_text ?string, new_text string, registry arc.Arc[NativeHandle]) Diff {
	base_exists := old_text != none
	base := old_text or { ''.to_owned() }
	return Diff{ finalized: [FinalizedDiff{ path: path, base_text: arc.new(base), base_text_exists: base_exists, deferred: [DeferredSource{ new_text: [new_text], language_registry: registry }] }] }
}

// Restores an interrupted edit's buffer to its base text.
pub fn (mut value Diff) discard_partial_edit(mut host Host) {
	mut text := value.base_text().clone()
	defer { text.drop() }
	mut buffer := value.buffer(mut host)
	defer { buffer.drop() }
	host.buffer_set_text(buffer.get().id, text.get())
}

pub fn new_diff(buffer arc.Arc[NativeHandle], mut host Host) Diff {
	mut snapshot := host.buffer_snapshot(buffer.get().id)
	defer { snapshot.drop() }
	language := host.buffer_language(buffer.get().id)
	registry := host.buffer_registry(buffer.get().id)
	buffer_diff := host.new_buffer_diff(&snapshot, language, registry, true)
	host.set_restore_operations(buffer_diff.get().id)
	multibuffer := host.new_multibuffer(.read_only, false)
	host.multibuffer_add_diff(multibuffer.get().id, buffer_diff.clone())
	subscription := host.observe_buffer(buffer.get().id, BufferObserver{})
	return Diff{ pending: [PendingDiff{ multibuffer: multibuffer, base_text: arc.new(host.snapshot_text(snapshot.lease.get().id)), new_buffer: buffer, diff: buffer_diff, subscription: subscription }] }
}

pub fn (_ &BufferObserver) invoke(mut value Diff, mut host Host) {
	if value.pending.len > 0 { value.pending[0].update(mut host) }
}

pub fn (mut value Diff) reveal_range(range AnchorRange, mut host Host) {
	if value.pending.len > 0 { value.pending[0].reveal_range(range, mut host) }
}

pub fn (mut value Diff) finalize(mut host Host) {
	if value.pending.len == 0 { return }
	resolved := value.pending[0].finalize(mut host)
	pending := value.pending.pop()
	drop_owned(pending)
	value.finalized << resolved
}

// Returns the original text before any edits were applied.
pub fn (value &'a Diff) base_text['a]() &'a arc.Arc[string] {
	if value.pending.len > 0 { return &value.pending[0].base_text }
	return &value.finalized[0].base_text
}

pub fn (value &Diff) file_path(mut host Host) ?string {
	if value.pending.len > 0 { return host.buffer_full_path(value.pending[0].new_buffer.get().id) }
	return value.finalized[0].path.clone()
}

pub fn (mut value Diff) multibuffer(mut host Host) arc.Arc[NativeHandle] {
	if value.pending.len > 0 { return value.pending[0].multibuffer.clone() }
	value.finalized[0].with_resolved(mut host)
	return value.finalized[0].resolved[0].multibuffer.clone()
}

pub fn (value &Diff) to_markdown(mut host Host) string {
	mut path := ?string(none)
	mut text := ''.to_owned()
	if value.pending.len > 0 {
		text = export_multibuffer(value.pending[0].multibuffer.get().id, mut host)
		path = host.buffer_display_path(value.pending[0].new_buffer.get().id)
	} else {
		path = value.finalized[0].path.clone()
		if value.finalized[0].resolved.len > 0 {
			text = value.finalized[0].export_resolved(&value.finalized[0].resolved[0], mut host)
		} else {
			text = value.finalized[0].normalized_changed_text(value.finalized[0].deferred[0].new_text[0].clone()) or { ''.to_owned() }
		}
	}
	label := path or { host.default_multibuffer_title() }
	return 'Diff: ${label}\n```\n${text}\n```\n'
}

pub fn (value &Diff) has_revealed_range(mut host Host) bool {
	if value.pending.len > 0 {
		return !host.multibuffer_is_empty(value.pending[0].multibuffer.get().id)
	}
	return value.finalized[0].resolved.len > 0 && !host.multibuffer_is_empty(value.finalized[0].resolved[0].multibuffer.get().id)
}

pub fn (mut value Diff) has_changes(mut host Host) bool {
	if value.pending.len > 0 {
		return !host.multibuffer_is_empty(value.pending[0].multibuffer.get().id)
	}
	if value.finalized[0].resolved.len > 0 {
		return value.finalized[0].resolved_has_changes(&value.finalized[0].resolved[0], mut host)
	}
	if value.finalized[0].deferred[0].has_changes != none {
		return value.finalized[0].deferred[0].has_changes
	}
	changed := value.finalized[0].normalized_changed_text(value.finalized[0].deferred[0].new_text[0].clone()) != none
	value.finalized[0].deferred[0].has_changes = changed
	return changed
}

pub fn (value &Diff) needs_update(old_text &string, new_text &string, mut host Host) bool {
	if value.pending.len > 0 {
		return *value.pending[0].base_text.get() != *old_text || !host.buffer_equals(value.pending[0].new_buffer.get().id, new_text)
	}
	if value.finalized[0].resolved.len == 0 { return true }
	return *value.finalized[0].base_text.get() != *old_text || !host.buffer_equals(value.finalized[0].resolved[0].new_buffer.get().id, new_text)
}

fn (mut value Diff) buffer(mut host Host) arc.Arc[NativeHandle] {
	if value.pending.len > 0 { return value.pending[0].new_buffer.clone() }
	value.finalized[0].with_resolved(mut host)
	return value.finalized[0].resolved[0].new_buffer.clone()
}

pub fn (mut pending PendingDiff) update(mut host Host) {
	job := PendingUpdateJob{ buffer: pending.new_buffer.clone(), diff: pending.diff.clone(), base_text: pending.base_text.clone(), receiver: host.current_diff_entity() }
	// Assignment replaces and cancels the previous Rust Task owner.
	task := host.spawn(job)
	release_handles(mut pending.update_diff)
	pending.update_diff << task
}

pub fn (mut pending PendingDiff) reveal_range(range AnchorRange, mut host Host) {
	pending.revealed_ranges << range
	pending.update_visible_ranges(mut host)
}

fn (pending &PendingDiff) finalize(mut host Host) FinalizedDiff {
	ranges := pending.excerpt_ranges(mut host)
	path := host.buffer_display_path(pending.new_buffer.get().id) or { host.default_multibuffer_title() }
	mut snapshot := host.buffer_snapshot(pending.new_buffer.get().id)
	defer { snapshot.drop() }
	// Replace the buffer in the multibuffer with the snapshot
	buffer := host.new_normalized_buffer(&snapshot, host.buffer_language(pending.new_buffer.get().id), .read_write)
	job := FinalizeJob{ buffer: buffer, base_text: pending.base_text.clone(), range_sets: [ranges], receiver: host.current_diff_entity() }
	task := host.spawn(job)
	return FinalizedDiff{ path: path, base_text: pending.base_text.clone(), base_text_exists: true, resolved: [ResolvedFinalized{ new_buffer: pending.new_buffer.clone(), multibuffer: pending.multibuffer.clone(), update_diff: task, populated: arc.new_atomic(true) }] }
}

fn (mut pending PendingDiff) update_visible_ranges(mut host Host) {
	ranges := pending.excerpt_ranges(mut host)
	host.multibuffer_set_excerpts(pending.multibuffer.get().id, pending.new_buffer.clone(), ranges, host.excerpt_context_lines())
	// The source computes this optional row count even though its caller ignores it.
	_ := host.multibuffer_end_point(pending.multibuffer.get().id).row + 1
	host.notify_diff()
}

fn (pending &PendingDiff) excerpt_ranges(mut host Host) []PointRange {
	mut ranges := host.diff_hunk_ranges(pending.diff.get().id, pending.new_buffer.get().id)
	for range in pending.revealed_ranges {
		ranges << host.anchor_range_to_points(pending.new_buffer.get().id, range)
	}
	ranges.sort_with_compare(compare_ranges)
	// Merge adjacent ranges
	mut merged := []PointRange{cap: ranges.len}
	for range in ranges {
		if merged.len > 0 && compare_points(merged[merged.len - 1].end, range.start) >= 0 {
			previous := merged[merged.len - 1]
			end := if compare_points(previous.end, range.end) >= 0 {
				previous.end
			} else {
				range.end
			}
			merged[merged.len - 1] = PointRange{ start: previous.start, end: end }
		} else {
			merged << range
		}
	}
	return merged
}

fn compare_points(a Point, b Point) int {
	return if a.row < b.row {
		-1
	} else if a.row > b.row {
		1
	} else if a.column < b.column {
		-1
	} else if a.column > b.column {
		1
	} else {
		0
	}
}

fn compare_ranges(a &PointRange, b &PointRange) int {
	start := compare_points(a.start, b.start)
	return if start != 0 { start } else { compare_points(b.end, a.end) }
}

fn (mut value FinalizedDiff) with_resolved(mut host Host) {
	if value.resolved.len > 0 { return }
	new_text := value.deferred[0].new_text.pop()
	resolved := build_finalized(value.path.clone(), value.base_text_exists, value.base_text.clone(), new_text, value.deferred[0].language_registry.clone(), mut host)
	deferred := value.deferred.pop()
	drop_owned(deferred)
	value.resolved << resolved
}

fn (value &FinalizedDiff) resolved_has_changes(resolved &ResolvedFinalized, mut host Host) bool {
	if resolved.populated.load() {
		return !host.multibuffer_is_empty(resolved.multibuffer.get().id)
	}
	return value.normalized_changed_text(host.buffer_text(resolved.new_buffer.get().id)) != none
}

fn (value &FinalizedDiff) export_resolved(resolved &ResolvedFinalized, mut host Host) string {
	if resolved.populated.load() {
		return export_multibuffer(resolved.multibuffer.get().id, mut host)
	}
	return value.normalized_changed_text(host.buffer_text(resolved.new_buffer.get().id)) or { ''.to_owned() }
}

fn (value &FinalizedDiff) normalized_changed_text(new_text string) ?string {
	normalized := normalize_lines(new_text)
	if !value.base_text_exists { return normalized }
	if value.base_text.get().contains('\r') {
		base := normalize_borrowed(value.base_text.get())
		if normalized != base { return normalized }
	} else if normalized != *value.base_text.get() {
		return normalized
	}
	return none
}

fn normalize_lines(text string) string {
	if !text.contains('\r') { return text }
	return normalize_borrowed(&text)
}

fn normalize_borrowed(input &string) string {
	text := *input
	mut bytes := []u8{cap: text.len}
	mut index := 0
	for index < text.len {
		if text[index] == `\r` {
			bytes << u8(`\n`)
			if index + 1 < text.len && text[index + 1] == `\n` { index++ }
		} else {
			bytes << text[index]
		}
		index++
	}
	return bytes.bytestr()
}

fn export_multibuffer(multibuffer_id u64, mut host Host) string {
	mut buffers := host.multibuffer_buffers(multibuffer_id)
	mut texts := []string{cap: buffers.len}
	for buffer in buffers { texts << host.buffer_text(buffer.get().id) }
	release_handles(mut buffers)
	return texts.join('\n')
}
