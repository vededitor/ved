// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module acpthreadiff

import sync.arc

struct NoRelease implements Drop, NativeRelease {}

fn (mut r NoRelease) release(_ u64) {}

fn (mut r NoRelease) drop() {}

fn handle(id u64) arc.Arc[NativeHandle] { return native_handle(id, NoRelease{}) }

struct JobBox implements Drop {
mut:
	jobs []AsyncJob
}

@[markused]
fn (mut box JobBox) drop() {
	for box.jobs.len > 0 {
		job := box.jobs.pop()
		drop_owned(job)
	}
	unsafe { box.jobs.free() }
}

struct TaskRelease implements Drop, NativeRelease {
mut:
	box      arc.Arc[JobBox]
	releases arc.Atomic[int]
}

fn (mut r TaskRelease) release(_ u64) { r.releases.add(1) }

fn (mut r TaskRelease) drop() {
	r.box.drop()
	r.releases.drop()
}

struct BaseCall {
	diff_id  u64
	has_base bool
	old_text string
	new_text string
}

struct MockHost {
mut:
	next_id          u64                   = 100
	entity           arc.Arc[NativeHandle] = handle(1)
	jobs             []arc.Weak[JobBox]
	task_releases    arc.Atomic[int] = arc.new_atomic(0)
	texts            map[u64]string
	paths            map[u64]string
	multi_buffers    map[u64][]u64
	multi_ranges     map[u64][]PointRange
	diff_ranges      []PointRange
	restores         []u64
	base_calls       []BaseCall
	pending_events   []PendingCompletion
	final_events     []FinalizeCompletion
	notifications    int
	updates          int
	snapshots_set    int
	language_calls   int
	parsing_calls    int
	language_ready   bool = true
	unit_ready       bool = true
	update_ready     bool = true
	language_error   bool
	logs             []string
	expanded         int
	cleared          int
	created_markdown string
	last_capability  Capability
	last_context     u32
}

fn (mut h MockHost) next() u64 {
	h.next_id++
	return h.next_id
}

fn (mut h MockHost) current_diff_entity() arc.Weak[NativeHandle] { return h.entity.downgrade() }

fn (mut h MockHost) spawn(job AsyncJob) arc.Arc[NativeHandle] {
	box := arc.new(JobBox{ jobs: [job] })
	h.jobs << box.downgrade()
	return native_handle(h.next(), TaskRelease{ box: box, releases: h.task_releases.clone() })
}

fn (mut h MockHost) poll_jobs() ! {
	mut pending := []arc.Weak[JobBox]{}
	for h.jobs.len > 0 {
		mut weak := h.jobs.pop()
		mut owner := weak.upgrade() or {
			weak.drop()
			continue
		}
		mut box := unsafe { owner.get() }
		if box.jobs.len > 0 {
			ready := box.jobs[0].poll(mut h) or {
				owner.drop()
				weak.drop()
				return err
			}
			if ready {
				job := box.jobs.pop()
				drop_owned(job)
			} else {
				pending << weak.clone()
			}
		}
		owner.drop()
		weak.drop()
	}
	for pending.len > 0 { h.jobs << pending.pop() }
}

fn (mut h MockHost) apply_events(mut value Diff) {
	for h.pending_events.len > 0 {
		event := h.pending_events.pop()
		event.apply(mut value, mut h)
	}
	for h.final_events.len > 0 {
		event := h.final_events.pop()
		event.apply(mut value, mut h)
	}
}

fn (mut h MockHost) observe_buffer(_ u64, _ BufferObserver) arc.Arc[NativeHandle] {
	return handle(h.next())
}

fn (mut h MockHost) deliver_pending_update(receiver arc.Weak[NativeHandle], completion PendingCompletion) ! {
	mut target := receiver.upgrade() or { return error('receiver released') }
	target.drop()
	h.pending_events << completion
}

fn (mut h MockHost) deliver_finalization(receiver arc.Weak[NativeHandle], completion FinalizeCompletion) ! {
	mut target := receiver.upgrade() or { return error('receiver released') }
	target.drop()
	h.final_events << completion
}

fn (mut h MockHost) notify_diff() { h.notifications++ }

fn (mut h MockHost) report_language_load_error(message string) { h.logs << message }

fn (mut h MockHost) patch_preview(_ &SourceDiff) string { return 'raw patch'.to_owned() }

fn (mut h MockHost) create_markdown(text string, _ &arc.Arc[NativeHandle]) arc.Arc[NativeHandle] {
	h.created_markdown = text
	return handle(h.next())
}

fn (mut h MockHost) default_multibuffer_title() string { return 'untitled'.to_owned() }

fn (mut h MockHost) excerpt_context_lines() u32 { return 3 }

fn point_for_text(text &string) Point {
	mut row := u32(0)
	mut column := u32(0)
	for byte in text.bytes() {
		if byte == `\n` {
			row++
			column = 0
		} else {
			column++
		}
	}
	return Point{ row: row, column: column }
}

fn (mut h MockHost) buffer_snapshot(id u64) BufferSnapshot {
	text := h.texts[id].clone()
	snapshot_id := h.next()
	h.texts[snapshot_id] = text.clone()
	lease := handle(snapshot_id)
	return BufferSnapshot{ lease: lease.clone(), text: lease, max_point: point_for_text(&text), replica_id: 7, line_ending: .unix }
}

fn (mut h MockHost) snapshot_text(id u64) string { return h.texts[id].clone() }

fn (mut h MockHost) buffer_language(_ u64) []arc.Arc[NativeHandle] {
	return []arc.Arc[NativeHandle]{}
}

fn (mut h MockHost) buffer_registry(_ u64) []arc.Arc[NativeHandle] {
	return []arc.Arc[NativeHandle]{}
}

fn (mut h MockHost) buffer_text(id u64) string { return h.texts[id].clone() }

fn (mut h MockHost) buffer_equals(id u64, text &string) bool { return h.texts[id] == *text }

fn (mut h MockHost) buffer_full_path(id u64) ?string {
	if id in h.paths { return '/root/${h.paths[id]}' }
	return none
}

fn (mut h MockHost) buffer_display_path(id u64) ?string {
	if id in h.paths { return h.paths[id].clone() }
	return none
}

fn (mut h MockHost) buffer_set_text(id u64, text &string) { h.texts[id] = text.clone() }

fn (mut h MockHost) buffer_set_language(_ u64, languages []arc.Arc[NativeHandle]) {
	drop_owned(languages)
}

fn (mut h MockHost) new_local_buffer(text string) arc.Arc[NativeHandle] {
	id := h.next()
	h.texts[id] = normalize_lines(text)
	return handle(id)
}

fn (mut h MockHost) new_normalized_buffer(snapshot &BufferSnapshot, language []arc.Arc[NativeHandle], capability Capability) arc.Arc[NativeHandle] {
	assert snapshot.replica_id == 7 && snapshot.line_ending == .unix
	h.last_capability = capability
	drop_owned(language)
	return h.new_local_buffer(h.texts[snapshot.text.get().id].clone())
}

fn (mut h MockHost) buffer_set_capability(_ u64, capability Capability) {
	h.last_capability = capability
}

fn (mut h MockHost) new_multibuffer(capability Capability, show_headers bool) arc.Arc[NativeHandle] {
	assert capability == .read_only && !show_headers
	return handle(h.next())
}

fn (mut h MockHost) multibuffer_set_excerpts(id u64, buffer arc.Arc[NativeHandle], ranges []PointRange, context u32) {
	h.multi_buffers[id] = [buffer.get().id]
	h.multi_ranges[id] = ranges
	h.last_context = context
}

fn (mut h MockHost) multibuffer_add_diff(_ u64, diff arc.Arc[NativeHandle]) {
	assert diff.get().id > 0
}

fn (mut h MockHost) multibuffer_expand_hunks(_ u64) { h.expanded++ }

fn (mut h MockHost) multibuffer_clear(id u64) {
	h.cleared++
	h.multi_ranges[id] = []PointRange{}
	h.multi_buffers[id] = []u64{}
}

fn (mut h MockHost) multibuffer_is_empty(id u64) bool { return h.multi_ranges[id].len == 0 }

fn (mut h MockHost) multibuffer_buffers(id u64) []arc.Arc[NativeHandle] {
	mut result := []arc.Arc[NativeHandle]{}
	for buffer in h.multi_buffers[id] { result << handle(buffer) }
	return result
}

fn (mut h MockHost) multibuffer_end_point(id u64) Point {
	return Point{ row: u32(h.multi_ranges[id].len) }
}

fn (mut h MockHost) new_buffer_diff(_ &BufferSnapshot, languages []arc.Arc[NativeHandle], registries []arc.Arc[NativeHandle], _ bool) arc.Arc[NativeHandle] {
	drop_owned(languages)
	drop_owned(registries)
	return handle(h.next())
}

fn (mut h MockHost) set_restore_operations(id u64) { h.restores << id }

fn (mut h MockHost) diff_base_snapshot(_ u64) arc.Arc[NativeHandle] { return handle(h.next()) }

fn (mut h MockHost) diff_hunk_ranges(_ u64, _ u64) []PointRange { return h.diff_ranges.clone() }

fn (mut h MockHost) anchor_range_to_points(_ u64, range AnchorRange) PointRange {
	return PointRange{ start: Point{ row: u32(range.start.native_id) }, end: Point{ row: u32(range.end.native_id) } }
}

fn (mut h MockHost) start_load_language(_ u64, _ &string) arc.Arc[NativeHandle] {
	h.language_calls++
	return handle(h.next())
}

fn (mut h MockHost) poll_language(_ u64) !LanguagePoll {
	if h.language_error { return error('language missing') }
	return LanguagePoll{ ready: h.language_ready }
}

fn (mut h MockHost) start_parsing_idle(_ u64) arc.Arc[NativeHandle] {
	h.parsing_calls++
	return handle(h.next())
}

fn (mut h MockHost) start_set_base(id u64, old_text []arc.Arc[string], new_text arc.Arc[NativeHandle]) arc.Arc[NativeHandle] {
	h.base_calls << BaseCall{ diff_id: id, has_base: old_text.len > 0, old_text: if old_text.len > 0 {
		old_text[0].get().clone()
	} else {
		''.to_owned()
	}, new_text: h.texts[new_text.get().id].clone() }
	drop_owned(old_text)
	return handle(h.next())
}

fn (mut h MockHost) poll_unit(_ u64) bool { return h.unit_ready }

fn (mut h MockHost) start_update_diff(_ u64, snapshot BufferSnapshot, base arc.Arc[NativeHandle], text arc.Arc[string]) arc.Arc[NativeHandle] {
	assert snapshot.lease.get().id > 0 && base.get().id > 0 && text.get().len >= 0
	h.updates++
	return handle(h.next())
}

fn (mut h MockHost) poll_diff_update(_ u64) DiffUpdatePoll {
	return DiffUpdatePoll{ ready: h.update_ready, updates: if h.update_ready {
		[handle(h.next())]
	} else {
		[]arc.Arc[NativeHandle]{}
	} }
}

fn (mut h MockHost) set_diff_snapshot(_ u64, update arc.Arc[NativeHandle]) {
	assert update.get().id > 0
	h.snapshots_set++
}

struct PosixPaths {}

fn (_ &PosixPaths) windows_has_root(path &string) bool {
	text := *path
	return text.starts_with('/') || text.starts_with('\\') || (text.len >= 3 && text[1] == `:` && (text[2] == `/` || text[2] == `\\`))
}

fn (_ &PosixPaths) equal(a &string, b &string) bool { return *a == *b }

fn (_ &PosixPaths) ends_with(path &string, suffix &string) bool {
	return *path == *suffix || path.ends_with('/${*suffix}')
}

fn (_ &PosixPaths) key(path &string) string { return path.clone() }

struct ParserFixture {
mut:
	files   []PatchFile
	failure string
}

fn (mut parser ParserFixture) parse_patch(_ &string) ![]PatchFile {
	if parser.failure.len > 0 { return error(parser.failure) }
	mut files := []PatchFile{}
	parser.files.reverse_in_place()
	for parser.files.len > 0 { files << parser.files.pop() }
	return files
}

fn patch_file(old ?string, new ?string, old_count u32, new_count u32) PatchFile {
	has_old := old != none
	has_new := new != none
	return PatchFile{ old_path: old or { ''.to_owned() }, new_path: new or { ''.to_owned() }, has_old_path: has_old, has_new_path: has_new, hunks: [PatchHunk{ old_start: 1, new_start: 2, old_count: old_count, new_count: new_count, old_text: 'old'.to_owned(), new_text: 'new'.to_owned() }] }
}

fn source_diff(changes []Change) SourceDiff {
	return SourceDiff{ changes: changes, patch: Patch{ format: .git_patch, text: 'fixture'.to_owned() } }
}

fn parse_error(changes []Change, files []PatchFile) string {
	source := source_diff(changes)
	mut parser := ParserFixture{ files: files }
	paths := PathServices(PosixPaths{})
	parse_patch_diff(&source, mut parser, &paths) or { return err.msg() }
	return 'no error'.to_owned()
}

fn test_change_paths_and_labels_cover_every_operation() {
	for operation, label in {
		Operation.add: 'Added new'
		.delete:       'Deleted new'
		.modify:       'Modified new'
		.move:         'Moved old → new'
		.copy:         'Copied old → new'
		.unsupported:  'Unsupported file operation'
	} {
		change := Change{ operation: operation, path: 'new'.to_owned(), old_path: 'old'.to_owned() }
		assert diff_change_label(&change) == label
		paths := diff_change_paths(&change)
		if operation == .unsupported {
			assert paths == none
		} else if paths != none {
			assert (paths.old_path != none) == (operation != .add)
			assert (paths.new_path != none) == (operation != .delete)
		}
	}
}

fn test_patch_matches_exact_relative_and_missing_sides() {
	paths := PathServices(PosixPaths{})
	full := '/work/src/a.rs'.to_owned()
	relative := 'src/a.rs'.to_owned()
	bad := 'rc/a.rs'.to_owned()
	root_other := '/other/src/a.rs'.to_owned()
	assert patch_path_matches(&full, &full, &paths)
	assert patch_path_matches(&relative, &full, &paths)
	assert !patch_path_matches(&bad, &full, &paths)
	assert !patch_path_matches(&root_other, &full, &paths)
	assert patch_path_matches(none, none, &paths)
	assert !patch_path_matches(none, &full, &paths)
}

fn test_parse_resolves_relative_paths_and_preserves_patch_order() {
	source := source_diff([Change{ operation: .modify, path: '/root/a' },
		Change{ operation: .add, path: '/root/b' }])
	mut parser := ParserFixture{ files: [patch_file(none, 'b'.to_owned(), 0, 1),
		patch_file('a'.to_owned(), 'a'.to_owned(), 1, 1)] }
	paths := PathServices(PosixPaths{})
	result := parse_patch_diff(&source, mut parser, &paths) or { panic(err) }
	assert result.len == 2 && result[0].change_index == 1 && result[1].change_index == 0
	assert !result[0].file.has_old_path && result[0].file.new_path == '/root/b'
	assert result[1].file.old_path == '/root/a'
}

fn test_parse_anonymous_patch_requires_one_supported_change() {
	source := source_diff([Change{ operation: .add, path: '/root/a' }])
	mut parser := ParserFixture{ files: [patch_file(none, none, 0, 1)] }
	paths := PathServices(PosixPaths{})
	result := parse_patch_diff(&source, mut parser, &paths) or { panic(err) }
	assert result[0].file.new_path == '/root/a'
	assert parse_error([Change{ operation: .modify, path: 'a' }, Change{ operation: .modify, path: 'b' }], [patch_file(none, none, 0, 1)]) == 'patch without filenames requires exactly one file change'
	assert parse_error([Change{ operation: .unsupported }], [patch_file(none, none, 0, 1)]) == 'unsupported file operation'
}

fn test_parse_rejects_missing_ambiguous_duplicate_and_incompatible_changes() {
	assert parse_error([]Change{}, [patch_file(none, none, 0, 0)]) == 'patch has no reported file changes'
	assert parse_error([Change{ operation: .modify, path: '/a' }], [patch_file('/b'.to_owned(), '/b'.to_owned(), 1, 1)]) == 'patch paths are ambiguous or do not match the reported file changes'
	assert parse_error([Change{ operation: .modify, path: '/a' },
		Change{ operation: .modify, path: '/a' }], [patch_file('/a'.to_owned(), '/a'.to_owned(), 1, 1)]) == 'patch paths are ambiguous or do not match the reported file changes'
	assert parse_error([Change{ operation: .modify, path: '/x/a' },
		Change{ operation: .modify, path: '/y/a' }], [patch_file('a'.to_owned(), 'a'.to_owned(), 1, 1)]) == 'ambiguous relative patch paths'
	assert parse_error([Change{ operation: .modify, path: '/a' }], [
		patch_file('/a'.to_owned(), '/a'.to_owned(), 1, 1),
		patch_file('/a'.to_owned(), '/a'.to_owned(), 1, 1),
	]) == 'repeated patch file'
	assert parse_error([Change{ operation: .modify, path: '/a', file_type: .binary }], [patch_file('/a'.to_owned(), '/a'.to_owned(), 1, 1)]) == 'text patch supplied for a non-text file'
	assert parse_error([Change{ operation: .add, path: '/a' }], [patch_file(none, '/a'.to_owned(), 1, 1)]) == 'hunk contents conflict with the reported file operation'
}

fn test_patch_omission_and_parse_failure_fallback() {
	mut host := MockHost{}
	registry := handle(10)
	paths := PathServices(PosixPaths{})
	mut parser := ParserFixture{ failure: 'malformed'.to_owned() }
	missing := SourceDiff{ changes: [Change{ operation: .modify, path: 'a' }] }
	omitted := new_patch(&missing, &registry, mut parser, &paths, mut host)
	assert omitted.files.len == 1 && omitted.files[0].hunks.len == 0 && omitted.fallback.len == 0
	unknown := SourceDiff{ changes: [Change{ operation: .modify, path: 'a' }], patch: Patch{ format: .other } }
	ignored := new_patch(&unknown, &registry, mut parser, &paths, mut host)
	assert ignored.fallback.len == 0
	source := source_diff([Change{ operation: .modify, path: 'a' }])
	fallback := new_patch(&source, &registry, mut parser, &paths, mut host)
	assert fallback.fallback.len == 1
	assert host.created_markdown == 'Diff preview unavailable: malformed\n\nraw patch'
}

fn test_patch_hunk_async_waits_have_no_restore_operations() {
	mut host := MockHost{ language_ready: false }
	registry := handle(10)
	path := '/a.rs'
	hunk := new_patch_hunk(PatchHunk{ old_start: 3, old_count: 1, new_start: 4, new_count: 2, old_text: 'old', new_text: 'new\ntext' }, &path, registry.clone(), mut host)
	assert *hunk.header.get() == '@@ -3 +4,2 @@' && host.last_capability == .read_only && host.last_context == 0
	host.poll_jobs() or { panic(err) }
	assert host.base_calls.len == 0 && registry.strong_count() == 2
	host.language_ready = true
	host.unit_ready = false
	host.poll_jobs() or { panic(err) }
	assert host.base_calls.len == 1 && host.expanded == 0
	assert host.base_calls[0].old_text == 'old' && host.base_calls[0].new_text == 'new\ntext'
	host.unit_ready = true
	host.poll_jobs() or { panic(err) }
	assert host.expanded == 1 && host.restores.len == 0 && registry.strong_count() == 1
}

fn test_successful_patch_assigns_hunks_and_drop_cancels_owned_tasks() {
	mut host := MockHost{ language_ready: false }
	registry := handle(10)
	paths := PathServices(PosixPaths{})
	source := source_diff([Change{ operation: .modify, path: '/a' },
		Change{ operation: .add, path: '/b' }])
	mut file := patch_file('/a'.to_owned(), '/a'.to_owned(), 1, 1)
	file.hunks << PatchHunk{ old_start: 5, old_count: 2, new_start: 8, new_count: 1, old_text: 'old2', new_text: 'new2' }
	mut parser := ParserFixture{ files: [file] }
	patch := new_patch(&source, &registry, mut parser, &paths, mut host)
	assert patch.files.len == 2 && patch.files[0].hunks.len == 2 && patch.files[1].hunks.len == 0
	assert *patch.files[0].hunks[0].header.get() == '@@ -1 +2 @@'
	assert *patch.files[0].hunks[1].header.get() == '@@ -5,2 +8 @@'
	assert registry.strong_count() == 3
	drop_owned(patch)
	assert registry.strong_count() == 1 && host.task_releases.load() == 2
	host.poll_jobs() or { panic(err) }
	assert host.jobs.len == 0
}

fn consume_hunk(hunk DiffPatchHunk) {}

fn consume_diff(value Diff) {}

fn test_hunk_task_cancellation_releases_captured_registry() {
	mut host := MockHost{ language_ready: false }
	registry := handle(10)
	path := 'a'
	hunk := new_patch_hunk(PatchHunk{ new_count: 1, new_text: 'x' }, &path, registry.clone(), mut host)
	host.poll_jobs() or { panic(err) }
	assert registry.strong_count() == 2
	consume_hunk(hunk)
	assert registry.strong_count() == 1 && host.task_releases.load() == 1
	host.poll_jobs() or { panic(err) }
	assert host.jobs.len == 0
}

fn test_pending_creation_restore_visibility_and_scroll_independent_export() {
	mut host := MockHost{}
	buffer := host.new_local_buffer('before'.to_owned())
	host.paths[buffer.get().id] = 'src/a'.to_owned()
	mut value := new_diff(buffer, mut host)
	assert *value.base_text().get() == 'before' && host.restores.len == 1
	assert !value.has_changes(mut host) && !value.has_revealed_range(mut host)
	assert value.file_path(mut host) or { panic('missing path') } == '/root/src/a'
	before := 'before'
	different := 'different'
	assert !value.needs_update(&before, &before, mut host)
	assert value.needs_update(&different, &before, mut host)
	assert value.to_markdown(mut host) == 'Diff: src/a\n```\n\n```\n'
	value.reveal_range(AnchorRange{ start: Anchor{ native_id: 1 }, end: Anchor{ native_id: 2 } }, mut host)
	assert value.has_changes(mut host) && value.has_revealed_range(mut host)
	assert value.to_markdown(mut host) == 'Diff: src/a\n```\nbefore\n```\n'
}

fn test_ranges_sort_by_start_then_reverse_end_and_merge_touching_ranges() {
	mut host := MockHost{ diff_ranges: [
		PointRange{ start: Point{ row: 5 }, end: Point{ row: 7 } },
		PointRange{ start: Point{ row: 1 }, end: Point{ row: 2 } },
		PointRange{ start: Point{ row: 1 }, end: Point{ row: 4 } },
		PointRange{ start: Point{ row: 7 }, end: Point{ row: 9 } },
	] }
	mut value := new_diff(host.new_local_buffer('text'.to_owned()), mut host)
	value.reveal_range(AnchorRange{ start: Anchor{ native_id: 4 }, end: Anchor{ native_id: 5 } }, mut host)
	ranges := value.pending[0].excerpt_ranges(mut host)
	assert ranges == [PointRange{ start: Point{ row: 1 }, end: Point{ row: 9 } }]
	assert host.notifications == 1 && host.last_context == 3
}

fn test_pending_updates_cancel_replaced_task_and_apply_weak_completion() {
	mut host := MockHost{ update_ready: false }
	mut value := new_diff(host.new_local_buffer('base'.to_owned()), mut host)
	observer := BufferObserver{}
	observer.invoke(mut value, mut host)
	host.poll_jobs() or { panic(err) }
	observer.invoke(mut value, mut host)
	assert host.task_releases.load() == 1
	host.update_ready = true
	host.poll_jobs() or { panic(err) }
	host.apply_events(mut value)
	assert host.updates == 2 && host.snapshots_set == 1 && host.notifications == 1
	value.discard_partial_edit(mut host)
	assert host.texts[value.pending[0].new_buffer.get().id] == 'base'
}

fn test_pending_update_reports_released_receiver_without_mutating_model() {
	mut host := MockHost{}
	mut value := new_diff(host.new_local_buffer('base'.to_owned()), mut host)
	value.pending[0].update(mut host)
	host.entity.drop()
	host.poll_jobs() or {
		assert err.msg() == 'receiver released'
		assert host.pending_events.len == 0
		return
	}
	assert false
}

fn test_deferred_finalized_cache_normalizes_crlf_and_added_empty_files() {
	mut host := MockHost{}
	mut unchanged := finalized('a'.to_owned(), 'a\r\nb\rc'.to_owned(), 'a\nb\nc'.to_owned(), handle(10))
	assert !unchanged.has_changes(mut host) && !unchanged.has_changes(mut host)
	assert unchanged.finalized[0].deferred[0].has_changes or { panic('cache empty') } == false
	old := 'a\r\nb\rc'
	normalized := 'a\nb\nc'
	assert !unchanged.has_revealed_range(mut host) && unchanged.needs_update(&old, &normalized, mut host)
	assert unchanged.to_markdown(mut host) == 'Diff: a\n```\n\n```\n'
	mut added := finalized('new'.to_owned(), none, ''.to_owned(), handle(11))
	assert added.has_changes(mut host) && host.jobs.len == 0
}

fn test_lazy_resolution_fallback_then_populated_native_hunks() {
	mut host := MockHost{ language_ready: false, diff_ranges: [PointRange{ start: Point{}, end: Point{ row: 1 } }] }
	mut value := finalized('a'.to_owned(), 'old'.to_owned(), 'new\r\n'.to_owned(), handle(10))
	multi := value.multibuffer(mut host)
	assert value.finalized[0].deferred.len == 0 && !value.finalized[0].resolved[0].populated.load()
	assert value.has_changes(mut host) && value.to_markdown(mut host) == 'Diff: a\n```\nnew\n\n```\n'
	host.poll_jobs() or { panic(err) }
	assert host.parsing_calls == 0
	host.language_ready = true
	host.poll_jobs() or { panic(err) }
	assert value.finalized[0].resolved[0].populated.load() && host.parsing_calls == 1 && host.restores.len == 1
	assert value.has_revealed_range(mut host) && value.has_changes(mut host)
	assert host.multi_ranges[multi.get().id] == host.diff_ranges
	assert host.base_calls[0].has_base && host.base_calls[0].old_text == 'old'
	old := 'old'
	new_text := 'new\n'
	assert !value.needs_update(&old, &new_text, mut host)
}

fn test_finalized_added_file_omits_native_base_and_language_failures_continue() {
	mut host := MockHost{ language_error: true }
	mut value := finalized('new'.to_owned(), none, 'content'.to_owned(), handle(10))
	_ := value.multibuffer(mut host)
	host.poll_jobs() or { panic(err) }
	assert host.logs == ['language missing'] && host.base_calls.len == 1 && !host.base_calls[0].has_base
	assert value.finalized[0].resolved[0].populated.load()
}

fn test_pending_finalization_keeps_snapshot_excerpt_ranges_and_original_buffer_field() {
	mut host := MockHost{ unit_ready: false, diff_ranges: [PointRange{ start: Point{ row: 1 }, end: Point{ row: 2 } }] }
	buffer := host.new_local_buffer('new text'.to_owned())
	original_id := buffer.get().id
	host.paths[original_id] = 'a'.to_owned()
	mut value := new_diff(buffer, mut host)
	value.finalize(mut host)
	assert value.pending.len == 0 && value.finalized[0].resolved[0].new_buffer.get().id == original_id
	assert value.finalized[0].resolved[0].populated.load() && host.last_capability == .read_write
	host.poll_jobs() or { panic(err) }
	assert host.final_events.len == 0
	host.unit_ready = true
	host.poll_jobs() or { panic(err) }
	host.apply_events(mut value)
	assert host.cleared == 1 && host.notifications == 1 && host.last_context == 3
	multi_id := value.finalized[0].resolved[0].multibuffer.get().id
	assert host.multi_buffers[multi_id][0] != original_id
	assert host.multi_ranges[multi_id] == [PointRange{ start: Point{ row: 1 }, end: Point{ row: 2 } }]
	assert host.restores.len == 2
	value.finalize(mut host)
	assert host.jobs.len == 0
}

struct CapturedRelease implements Drop, NativeRelease {
mut:
	context arc.Arc[int]
	count   arc.Atomic[int]
}

fn (mut r CapturedRelease) release(_ u64) { r.count.add(1) }

fn (mut r CapturedRelease) drop() {
	r.context.drop()
	r.count.drop()
}

fn cancellation_context(counter arc.Atomic[int]) arc.Weak[int] {
	context := arc.new(1)
	weak := context.downgrade()
	registry := native_handle(10, CapturedRelease{ context: context, count: counter })
	mut host := MockHost{ language_ready: false }
	mut value := finalized('a'.to_owned(), none, 'x'.to_owned(), registry)
	_ := value.multibuffer(mut host)
	host.poll_jobs() or { panic(err) }
	consume_diff(value)
	assert host.task_releases.load() == 1
	return weak
}

fn test_cancelling_finalized_job_releases_every_native_capture_once() {
	count := arc.new_atomic(0)
	weak := cancellation_context(count.clone())
	assert count.load() == 1 && weak.upgrade() == none
}
