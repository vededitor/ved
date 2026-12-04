// SPDX-License-Identifier: GPL-3.0-or-later
// Owned resumable forms of the async closures in crates/acp_thread/src/diff.rs.
module acpthreadiff

import sync.arc

pub fn new_patch_hunk(hunk PatchHunk, path &string, registry arc.Arc[NativeHandle], mut host Host) DiffPatchHunk {
	header := arc.new('@@ -${range_label(hunk.old_start, hunk.old_count)} +${range_label(hunk.new_start, hunk.new_count)} @@')
	buffer := host.new_local_buffer(hunk.new_text)
	host.buffer_set_capability(buffer.get().id, .read_only)
	multibuffer := host.new_multibuffer(.read_only, false)
	mut snapshot := host.buffer_snapshot(buffer.get().id)
	defer { snapshot.drop() }
	host.multibuffer_set_excerpts(multibuffer.get().id, buffer.clone(), [PointRange{ start: Point{}, end: snapshot.max_point }], 0)
	job := HunkJob{ buffer: buffer, multibuffer: multibuffer.clone(), registry: registry, path: path.clone(), old_text: [hunk.old_text] }
	task := host.spawn(job)
	return DiffPatchHunk{ header: header, buffer: multibuffer, update_diff: task }
}

fn range_label(start u32, count u32) string {
	return if count == 1 { '${start}' } else { '${start},${count}' }
}

struct HunkJob implements Drop, AsyncJob {
mut:
	buffer      arc.Arc[NativeHandle]
	multibuffer arc.Arc[NativeHandle]
	registry    arc.Arc[NativeHandle]
	path        string
	old_text    []string
	waits       []arc.Arc[NativeHandle]
	diffs       []arc.Arc[NativeHandle]
	phase       int
	dropped     bool
}

fn (mut job HunkJob) poll(mut host Host) !bool {
	for {
		match job.phase {
			0 {
				job.waits << host.start_load_language(job.registry.get().id, &job.path)
				job.phase = 1
			}
			1 {
				mut loaded := host.poll_language(job.waits[0].get().id) or {
					host.report_language_load_error(err.msg())
					LanguagePoll{ ready: true }
				}
				if !loaded.ready { return false }
				release_handles(mut job.waits)
				host.buffer_set_language(job.buffer.get().id, clone_handles(&loaded.languages))
				mut snapshot := host.buffer_snapshot(job.buffer.get().id)
				// A hunk is only a snippet: it must never offer restore/apply operations.
				diff := host.new_buffer_diff(&snapshot, loaded.languages, [job.registry.clone()], false)
				old := job.old_text.pop()
				job.waits << host.start_set_base(diff.get().id, [arc.new(old)], snapshot.text.clone())
				snapshot.drop()
				job.diffs << diff
				job.phase = 2
			}
			2 {
				if !host.poll_unit(job.waits[0].get().id) { return false }
				release_handles(mut job.waits)
				diff := job.diffs.pop()
				host.multibuffer_add_diff(job.multibuffer.get().id, diff)
				host.multibuffer_expand_hunks(job.multibuffer.get().id)
				job.phase = 3
				return true
			}
			else { return true }
		}
	}
	return true
}

@[markused]
fn (mut job HunkJob) drop() {
	if job.dropped { return }
	job.dropped = true
	job.buffer.drop()
	job.multibuffer.drop()
	job.registry.drop()
	release_handles(mut job.waits)
	release_handles(mut job.diffs)
	for job.old_text.len > 0 {
		text := job.old_text.pop()
		drop_owned(text)
	}
	unsafe {
		job.path.free()
		job.old_text.free()
		job.waits.free()
		job.diffs.free()
	}
}

struct PendingUpdateJob implements Drop, AsyncJob {
mut:
	buffer    arc.Arc[NativeHandle]
	diff      arc.Arc[NativeHandle]
	base_text arc.Arc[string]
	receiver  arc.Weak[NativeHandle]
	waits     []arc.Arc[NativeHandle]
	phase     int
	dropped   bool
}

pub struct PendingCompletion {}

pub fn (_ PendingCompletion) apply(mut value Diff, mut host Host) {
	if value.pending.len > 0 { value.pending[0].update_visible_ranges(mut host) }
}

fn (mut job PendingUpdateJob) poll(mut host Host) !bool {
	if job.phase == 0 {
		snapshot := host.buffer_snapshot(job.buffer.get().id)
		base := host.diff_base_snapshot(job.diff.get().id)
		job.waits << host.start_update_diff(job.diff.get().id, snapshot, base, job.base_text.clone())
		job.phase = 1
	}
	if job.phase == 1 {
		mut result := host.poll_diff_update(job.waits[0].get().id)
		if !result.ready { return false }
		release_handles(mut job.waits)
		update := result.updates.pop()
		host.set_diff_snapshot(job.diff.get().id, update)
		host.deliver_pending_update(job.receiver.clone(), PendingCompletion{})!
		job.phase = 2
	}
	return true
}

@[markused]
fn (mut job PendingUpdateJob) drop() {
	if job.dropped { return }
	job.dropped = true
	job.buffer.drop()
	job.diff.drop()
	job.base_text.drop()
	job.receiver.drop()
	release_handles(mut job.waits)
	unsafe { job.waits.free() }
}

// Owned form of the private build_buffer_diff future; native parsing and
// buffer-diff computation remain typed native waits, with local orchestration.
struct BufferDiffBuild implements Drop {
mut:
	buffer           arc.Arc[NativeHandle]
	old_text         []arc.Arc[string]
	base_text_exists bool
	waits            []arc.Arc[NativeHandle]
	diffs            []arc.Arc[NativeHandle]
	started          bool
	completed        bool
	dropped          bool
}

fn build_buffer_diff(old_text arc.Arc[string], base_text_exists bool, buffer &arc.Arc[NativeHandle]) BufferDiffBuild {
	return BufferDiffBuild{ buffer: buffer.clone(), old_text: [old_text], base_text_exists: base_text_exists }
}

fn (mut build BufferDiffBuild) poll(mut host Host) bool {
	if build.completed { return true }
	if !build.started {
		languages := host.buffer_language(build.buffer.get().id)
		registries := host.buffer_registry(build.buffer.get().id)
		mut snapshot := host.buffer_snapshot(build.buffer.get().id)
		diff := host.new_buffer_diff(&snapshot, languages, registries, false)
		host.set_restore_operations(diff.get().id)
		mut base := []arc.Arc[string]{}
		if build.base_text_exists {
			base << build.old_text.pop()
		} else {
			release_strings(mut build.old_text)
		}
		build.waits << host.start_set_base(diff.get().id, base, snapshot.text.clone())
		snapshot.drop()
		build.diffs << diff
		build.started = true
	}
	if !host.poll_unit(build.waits[0].get().id) { return false }
	release_handles(mut build.waits)
	build.completed = true
	return true
}

fn (mut build BufferDiffBuild) take_result() arc.Arc[NativeHandle] {
	assert build.completed
	return build.diffs.pop()
}

@[markused]
fn (mut build BufferDiffBuild) drop() {
	if build.dropped { return }
	build.dropped = true
	build.buffer.drop()
	release_strings(mut build.old_text)
	release_handles(mut build.waits)
	release_handles(mut build.diffs)
	unsafe {
		build.old_text.free()
		build.waits.free()
		build.diffs.free()
	}
}

struct FinalizeJob implements Drop, AsyncJob {
mut:
	buffer     arc.Arc[NativeHandle]
	base_text  arc.Arc[string]
	range_sets [][]PointRange
	receiver   arc.Weak[NativeHandle]
	waits      []arc.Arc[NativeHandle]
	builds     []BufferDiffBuild
	phase      int
	dropped    bool
}

pub struct FinalizeCompletion {
pub:
	buffer arc.Arc[NativeHandle]
	diff   arc.Arc[NativeHandle]
	ranges []PointRange
}

pub fn (completion FinalizeCompletion) apply(mut value Diff, mut host Host) {
	mut multi := value.multibuffer(mut host)
	defer { multi.drop() }
	host.multibuffer_clear(multi.get().id)
	host.multibuffer_set_excerpts(multi.get().id, completion.buffer, completion.ranges, host.excerpt_context_lines())
	host.multibuffer_add_diff(multi.get().id, completion.diff)
	host.notify_diff()
}

fn (mut job FinalizeJob) poll(mut host Host) !bool {
	for {
		match job.phase {
			0 {
				job.waits << host.start_parsing_idle(job.buffer.get().id)
				job.phase = 1
			}
			1 {
				if !host.poll_unit(job.waits[0].get().id) { return false }
				release_handles(mut job.waits)
				job.builds << build_buffer_diff(job.base_text.clone(), true, &job.buffer)
				job.phase = 2
			}
			2 {
				if !job.builds[0].poll(mut host) { return false }
				diff := job.builds[0].take_result()
				ranges := job.range_sets.pop()
				host.deliver_finalization(job.receiver.clone(), FinalizeCompletion{ buffer: job.buffer.clone(), diff: diff, ranges: ranges })!
				job.phase = 3
				return true
			}
			else { return true }
		}
	}
	return true
}

@[markused]
fn (mut job FinalizeJob) drop() {
	if job.dropped { return }
	job.dropped = true
	job.buffer.drop()
	job.base_text.drop()
	job.receiver.drop()
	release_handles(mut job.waits)
	for job.builds.len > 0 {
		build := job.builds.pop()
		drop_owned(build)
	}
	for job.range_sets.len > 0 {
		ranges := job.range_sets.pop()
		drop_owned(ranges)
	}
	unsafe {
		job.waits.free()
		job.builds.free()
		job.range_sets.free()
	}
}

fn build_finalized(path string, base_text_exists bool, base_text arc.Arc[string], new_text string, registry arc.Arc[NativeHandle], mut host Host) ResolvedFinalized {
	multibuffer := host.new_multibuffer(.read_only, false)
	buffer := host.new_local_buffer(new_text)
	populated := arc.new_atomic(false)
	job := BuildFinalizedJob{ path: path, base_text_exists: base_text_exists, base_text: base_text, buffer: buffer.clone(), registry: registry, multibuffer: multibuffer.clone(), populated: populated.clone() }
	task := host.spawn(job)
	return ResolvedFinalized{ new_buffer: buffer, multibuffer: multibuffer, update_diff: task, populated: populated }
}

struct BuildFinalizedJob implements Drop, AsyncJob {
mut:
	path             string
	base_text_exists bool
	base_text        arc.Arc[string]
	buffer           arc.Arc[NativeHandle]
	registry         arc.Arc[NativeHandle]
	multibuffer      arc.Arc[NativeHandle]
	populated        arc.Atomic[bool]
	waits            []arc.Arc[NativeHandle]
	builds           []BufferDiffBuild
	phase            int
	dropped          bool
}

fn (mut job BuildFinalizedJob) poll(mut host Host) !bool {
	for {
		match job.phase {
			0 {
				job.waits << host.start_load_language(job.registry.get().id, &job.path)
				job.phase = 1
			}
			1 {
				loaded := host.poll_language(job.waits[0].get().id) or {
					host.report_language_load_error(err.msg())
					LanguagePoll{ ready: true }
				}
				if !loaded.ready { return false }
				release_handles(mut job.waits)
				host.buffer_set_language(job.buffer.get().id, loaded.languages)
				job.waits << host.start_parsing_idle(job.buffer.get().id)
				job.phase = 2
			}
			2 {
				if !host.poll_unit(job.waits[0].get().id) { return false }
				release_handles(mut job.waits)
				job.builds << build_buffer_diff(job.base_text.clone(), job.base_text_exists, &job.buffer)
				job.phase = 3
			}
			3 {
				if !job.builds[0].poll(mut host) { return false }
				diff := job.builds[0].take_result()
				ranges := host.diff_hunk_ranges(diff.get().id, job.buffer.get().id)
				host.multibuffer_set_excerpts(job.multibuffer.get().id, job.buffer.clone(), ranges, host.excerpt_context_lines())
				host.multibuffer_add_diff(job.multibuffer.get().id, diff)
				job.populated.store(true)
				job.phase = 4
				return true
			}
			else { return true }
		}
	}
	return true
}

@[markused]
fn (mut job BuildFinalizedJob) drop() {
	if job.dropped { return }
	job.dropped = true
	job.base_text.drop()
	job.buffer.drop()
	job.registry.drop()
	job.multibuffer.drop()
	job.populated.drop()
	release_handles(mut job.waits)
	for job.builds.len > 0 {
		build := job.builds.pop()
		drop_owned(build)
	}
	unsafe {
		job.path.free()
		job.waits.free()
		job.builds.free()
	}
}
