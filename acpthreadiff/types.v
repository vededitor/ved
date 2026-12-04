// SPDX-License-Identifier: GPL-3.0-or-later
// Typed native/sibling boundaries for crates/acp_thread/src/diff.rs.
module acpthreadiff

import sync.arc

pub interface NativeRelease {
mut:
	release(id u64)
	drop()
}

pub struct NativeHandle implements Drop {
pub:
	id u64
mut:
	releasers []NativeRelease
	dropped   bool
}

pub fn native_handle(id u64, release NativeRelease) arc.Arc[NativeHandle] {
	return arc.new(NativeHandle{ id: id, releasers: [release] })
}

@[markused]
fn (mut handle NativeHandle) drop() {
	if handle.dropped { return }
	handle.dropped = true
	for handle.releasers.len > 0 {
		mut context := handle.releasers.pop()
		context.release(handle.id)
		drop_owned(context)
	}
	unsafe { handle.releasers.free() }
}

pub enum Operation {
	add
	delete
	modify
	move
	copy
	unsupported
}

pub enum FileType {
	text
	binary
	other
}

pub struct Change {
pub:
	operation Operation
	path      string
	old_path  string
	file_type ?FileType
}

pub enum PatchFormat {
	git_patch
	other
}

pub struct Patch {
pub:
	format PatchFormat
	text   string
}

pub struct SourceDiff {
pub:
	changes []Change
	patch   ?Patch
}

pub struct PatchHunk {
pub:
	old_start u32
	old_count u32
	new_start u32
	new_count u32
pub mut:
	old_text string
	new_text string
}

pub struct PatchFile {
pub mut:
	old_path     string
	new_path     string
	has_old_path bool
	has_new_path bool
	hunks        []PatchHunk
}

pub struct IndexedPatchFile {
pub:
	change_index int
pub mut:
	file PatchFile
}

struct Paths['a] {
pub:
	old_path ?&'a string
	new_path ?&'a string
}

pub interface PatchParser {
mut:
	parse_patch(text &string) ![]PatchFile
}

// Path equality/suffix use the executing platform's std::path semantics;
// windows_has_root explicitly uses Zed PathStyle::Windows on every platform.
pub interface PathServices {
	windows_has_root(path &string) bool
	equal(left &string, right &string) bool
	ends_with(path &string, suffix &string) bool
	key(path &string) string
}

pub struct Point implements Copy {
pub:
	row    u32
	column u32
}

pub struct PointRange implements Copy {
pub:
	start Point
	end   Point
}

pub struct Anchor implements Copy {
pub:
	buffer_id u64
	native_id u64
}

pub struct AnchorRange implements Copy {
pub:
	start Anchor
	end   Anchor
}

pub enum Capability {
	read_only
	read_write
}

pub enum LineEnding {
	unix
	windows
}

pub struct BufferSnapshot implements Drop {
pub mut:
	lease arc.Arc[NativeHandle]
	// Native immutable text/rope snapshot, retained without flattening to String.
	text        arc.Arc[NativeHandle]
	max_point   Point
	replica_id  u64
	line_ending LineEnding
}

@[markused]
fn (mut snapshot BufferSnapshot) drop() {
	snapshot.lease.drop()
	snapshot.text.drop()
}

pub struct LanguagePoll {
pub:
	ready bool
pub mut:
	languages []arc.Arc[NativeHandle]
}

pub struct DiffUpdatePoll {
pub:
	ready bool
pub mut:
	updates []arc.Arc[NativeHandle]
}

// The host owns this task after spawn. Pending returns control to the native
// executor; dropping it cancels any native wait and releases every capture.
pub interface AsyncJob {
mut:
	poll(mut host Host) !bool
	drop()
}

pub struct BufferObserver {}

pub interface Host {
mut:
	current_diff_entity() arc.Weak[NativeHandle]
	spawn(job AsyncJob) arc.Arc[NativeHandle]
	observe_buffer(buffer_id u64, observer BufferObserver) arc.Arc[NativeHandle]
	deliver_pending_update(receiver arc.Weak[NativeHandle], completion PendingCompletion) !
	deliver_finalization(receiver arc.Weak[NativeHandle], completion FinalizeCompletion) !
	notify_diff()
	report_language_load_error(message string)
	patch_preview(source &SourceDiff) string
	create_markdown(text string, registry &arc.Arc[NativeHandle]) arc.Arc[NativeHandle]
	default_multibuffer_title() string
	excerpt_context_lines() u32
	buffer_snapshot(buffer_id u64) BufferSnapshot
	snapshot_text(snapshot_id u64) string
	buffer_language(buffer_id u64) []arc.Arc[NativeHandle]
	buffer_registry(buffer_id u64) []arc.Arc[NativeHandle]
	buffer_text(buffer_id u64) string
	buffer_equals(buffer_id u64, text &string) bool
	buffer_full_path(buffer_id u64) ?string
	buffer_display_path(buffer_id u64) ?string
	buffer_set_text(buffer_id u64, text &string)
	buffer_set_language(buffer_id u64, languages []arc.Arc[NativeHandle])
	new_local_buffer(text string) arc.Arc[NativeHandle]
	new_normalized_buffer(snapshot &BufferSnapshot, language []arc.Arc[NativeHandle], capability Capability) arc.Arc[NativeHandle]
	buffer_set_capability(buffer_id u64, capability Capability)
	new_multibuffer(capability Capability, show_headers bool) arc.Arc[NativeHandle]
	multibuffer_set_excerpts(multibuffer_id u64, buffer arc.Arc[NativeHandle], ranges []PointRange, context_lines u32)
	multibuffer_add_diff(multibuffer_id u64, diff arc.Arc[NativeHandle])
	multibuffer_expand_hunks(multibuffer_id u64)
	multibuffer_clear(multibuffer_id u64)
	multibuffer_is_empty(multibuffer_id u64) bool
	multibuffer_buffers(multibuffer_id u64) []arc.Arc[NativeHandle]
	multibuffer_end_point(multibuffer_id u64) Point
	new_buffer_diff(snapshot &BufferSnapshot, languages []arc.Arc[NativeHandle], registries []arc.Arc[NativeHandle], unchanged bool) arc.Arc[NativeHandle]
	set_restore_operations(diff_id u64)
	diff_base_snapshot(diff_id u64) arc.Arc[NativeHandle]
	diff_hunk_ranges(diff_id u64, buffer_id u64) []PointRange
	anchor_range_to_points(buffer_id u64, range AnchorRange) PointRange
	start_load_language(registry_id u64, path &string) arc.Arc[NativeHandle]
	poll_language(ticket_id u64) !LanguagePoll
	start_parsing_idle(buffer_id u64) arc.Arc[NativeHandle]
	start_set_base(diff_id u64, old_text []arc.Arc[string], new_text arc.Arc[NativeHandle]) arc.Arc[NativeHandle]
	poll_unit(ticket_id u64) bool
	start_update_diff(diff_id u64, snapshot BufferSnapshot, base_snapshot arc.Arc[NativeHandle], base_text arc.Arc[string]) arc.Arc[NativeHandle]
	poll_diff_update(ticket_id u64) DiffUpdatePoll
	set_diff_snapshot(diff_id u64, update arc.Arc[NativeHandle])
}

fn release_handles(mut handles []arc.Arc[NativeHandle]) {
	for handles.len > 0 {
		handle := handles.pop()
		drop_owned(handle)
	}
}

fn release_strings(mut strings []arc.Arc[string]) {
	for strings.len > 0 {
		value := strings.pop()
		drop_owned(value)
	}
}

fn clone_handles(handles &[]arc.Arc[NativeHandle]) []arc.Arc[NativeHandle] {
	mut result := []arc.Arc[NativeHandle]{cap: handles.len}
	for handle in *handles { result << handle.clone() }
	return result
}
