// SPDX-License-Identifier: GPL-3.0-or-later
module projectsearchcore

import sync.arc

pub struct RequestHandler['worker] {
	query        &'worker SearchQuery
	open_entries &'worker OpenEntries
	filesystems  &'worker []FileSystem
	first_tx     &'worker Sender[MatchingEntry]
}

pub struct FullMatchTask {
mut:
	buffer   Buffer
	snapshot BufferSnapshot
	offset   uint
	report   Sender[BufferMatches]
	search   Job[Ranges]
}

pub fn (handler &RequestHandler['a]) handle_find_all_matches['a](request FindAllMatchesRequest) FullMatchTask {
	snapshot := request.snapshot.owner.get()
	offset := match request.line_hint.kind {
		.line {
			if request.line_hint.value > 0 {
				snapshot.backend.point_to_offset(request.line_hint.value)
			} else {
				uint(0)
			}
		}
		.byte_offset { request.line_hint.value }
		.none { uint(0) }
	}
	subrange := if offset > 0 {
		?OffsetRange(OffsetRange{ start: offset, end: snapshot.backend.len() })
	} else {
		?OffsetRange(none)
	}
	search := handler.query.backend.search(request.snapshot.clone(), subrange)
	return FullMatchTask{ buffer: request.buffer, snapshot: request.snapshot, offset: offset, report: request.report_matches, search: search }
}

fn (mut task FullMatchTask) poll(wake &Waker) bool {
	mut outcome := task.search.poll(wake)
	if outcome.state == .pending { return false }
	if outcome.state == .ready {
		found := outcome.values.pop()
		mut ranges := []AnchorRange{}
		for range in found.values {
			ranges << AnchorRange{ start: task.snapshot.owner.get().backend.anchor_before(range.start + task.offset), end: task.snapshot.owner.get().backend.anchor_after(range.end + task.offset) }
		}
		task.report.send_unbounded(BufferMatches{ buffer: task.buffer.clone(), ranges: ranges })
	}
	task.report.close()
	return true
}

pub struct ScanPathTask {
mut:
	requests []InputPath
	detect   []Job[Detection]
	pending  []MatchingEntry
	first    []Sender[MatchingEntry]
	done     bool
}

pub fn (handler &RequestHandler['a]) handle_scan_path['a](request InputPath) ScanPathTask {
	if request.entry.fifo || request.entry.kind != .file {
		drop_owned(request)
		return ScanPathTask{ done: true }
	}
	if handler.query.filters_path {
		path := if handler.query.match_full_paths {
			request.snapshot.get().abs_path.relative_join(&request.snapshot.get().root_name, &request.entry.path)
		} else {
			request.entry.path.clone()
		}
		if !handler.query.backend.match_path(&path) {
			drop_owned(request)
			return ScanPathTask{ done: true }
		}
	}
	if text := handler.open_entries.texts[request.entry.id] {
		return ScanPathTask{ requests: [request], detect: [handler.query.backend.detect_rope(text.clone())] }
	}
	entry := MatchingEntry{ worktree_root: request.snapshot.get().abs_path.clone(), path: ProjectPath{ worktree_id: request.snapshot.get().id, path: request.entry.path.clone() }, should_scan_tx: request.should_scan_tx }
	return ScanPathTask{ pending: [entry], first: [handler.first_tx.clone()] }
}

fn (mut task ScanPathTask) poll(wake &Waker) bool {
	if task.done { return true }
	if task.pending.len > 0 { return task.first[0].try_send(mut task.pending, wake) != .pending }
	mut outcome := task.detect[0].poll(wake)
	if outcome.state == .pending { return false }
	if outcome.state == .ready {
		found := outcome.values.pop()
		if found.hint != none {
			request := &task.requests[0]
			request.should_scan_tx.send_unbounded(PathMatch{ path: ProjectPath{ worktree_id: request.snapshot.get().id, path: request.entry.path.clone() } })
		}
	}
	return true
}

enum FirstMatchStage {
	opening
	plain
	encoding
	decoded
}

pub struct FirstMatchTask {
mut:
	entries        []MatchingEntry
	absolute_path  PathHandle @[required]
	query          arc.Arc[SearchQuery]
	filesystem     FileSystem
	open           []Job[ReadFile]
	detect         []Job[DetectedFile]
	encoding       []Job[EncodedFile]
	known_encoding []Encoding
	stage          FirstMatchStage
}

pub fn (handler &RequestHandler['a]) handle_find_first_match['a](entry MatchingEntry, query arc.Arc[SearchQuery]) !FirstMatchTask {
	if handler.filesystems.len == 0 {
		drop_owned(entry)
		return error('Trying to query filesystem in remote project search')
	}
	path := entry.worktree_root.join(&entry.path.path)
	fs := &(*handler.filesystems)[0]
	open := fs.owner.get().fs.open_sync(path.clone())
	return FirstMatchTask{ entries: [entry], absolute_path: path, query: query, filesystem: fs.clone(), open: [open] }
}

pub fn (mut task FirstMatchTask) detect_in_decoded_file(file ReadFile, encoding []Encoding) ! {
	mut owned_file := file
	owned_file.backend.rewind() or {
		drop_owned(owned_file)
		drop_owned(encoding)
		return err
	}
	if encoding.len > 0 {
		task.stage = .decoded
		task.detect << task.query.get().backend.detect_file(owned_file, []u8{}, encoding)
	} else {
		drop_owned(encoding)
		task.stage = .encoding
		task.encoding << task.query.get().backend.detect_encoding(owned_file)
	}
}

fn (mut task FirstMatchTask) poll(logger &Logger, wake &Waker) bool {
	if task.stage == .opening {
		mut result := task.open[0].poll(wake)
		if result.state == .pending { return false }
		if result.state != .ready {
			logger.error(&result.failure)
			return true
		}
		mut file := result.values.pop()
		clear_owned(mut task.open)
		bytes := file.backend.read_prefix(8 * 1024) or {
			drop_owned(file)
			return true
		}
		analysis := task.filesystem.owner.get().content.analysis_bytes()
		count := if bytes.len < analysis { bytes.len } else { analysis }
		header := task.filesystem.owner.get().content.decode_byte_header(&bytes[..count])
		if header.binary {
			logger.binary_skipped(&task.absolute_path)
			drop_owned(header)
			drop_owned(bytes)
			drop_owned(file)
			return true
		}
		plain := header.bom.len == 0 && header.unknown && is_utf8_prefix(&bytes)
		if header.bom.len > 0 {
			task.known_encoding << header.bom[0].clone()
		} else if header.detected.len > 0 {
			task.known_encoding << header.detected[0].clone()
		}
		drop_owned(header)
		if plain {
			task.stage = .plain
			task.detect << task.query.get().backend.detect_file(file, bytes, []Encoding{})
		} else {
			drop_owned(bytes)
			task.detect_in_decoded_file(file, clone_encodings(&task.known_encoding)) or { return true }
		}
		wake.wake()
		return false
	}
	if task.stage == .encoding {
		mut result := task.encoding[0].poll(wake)
		if result.state == .pending { return false }
		if result.state != .ready { return true }
		mut encoded := result.values.pop()
		clear_owned(mut task.encoding)
		mut file := encoded.files.pop()
		encoding := encoded.encoding.clone()
		drop_owned(encoded)
		file.backend.rewind() or {
			drop_owned(file)
			drop_owned(encoding)
			return true
		}
		task.stage = .decoded
		task.detect << task.query.get().backend.detect_file(file, []u8{}, [encoding])
		wake.wake()
		return false
	}
	mut result := task.detect[0].poll(wake)
	if result.state == .pending { return false }
	if result.state != .ready { return true }
	mut detected := result.values.pop()
	clear_owned(mut task.detect)
	if detected.failed || detected.invalid_data || detected.failure != '' {
		if task.stage == .plain && detected.invalid_data {
			file := detected.files.pop()
			drop_owned(detected)
			task.detect_in_decoded_file(file, clone_encodings(&task.known_encoding)) or { return true }
			wake.wake()
			return false
		}
		drop_owned(detected)
		return true
	}
	if detected.hint != none {
		entry := &task.entries[0]
		entry.should_scan_tx.send_unbounded(PathMatch{ path: entry.path.clone() })
	}
	drop_owned(detected)
	return true
}

fn clone_encodings(values &[]Encoding) []Encoding {
	mut result := []Encoding{}
	for index in 0 .. values.len { result << (*values)[index].clone() }
	return result
}

pub struct Worker {
mut:
	logger       Logger
	query        arc.Arc[SearchQuery]
	open_buffers arc.Arc[OpenEntries]
	filesystems  []FileSystem
	all_rx       Receiver[FindAllMatchesRequest]
	first_rx     Receiver[MatchingEntry]
	paths_rx     Receiver[InputPath]
	first_tx     Sender[MatchingEntry]
	full         []FullMatchTask
	first        []FirstMatchTask
	scan         []ScanPathTask
	all_closed   bool
	first_closed bool
	paths_closed bool
	done         bool
}

pub fn (mut worker Worker) run(wake &Waker) bool {
	if worker.done { return true }
	if worker.full.len > 0 {
		if worker.full[0].poll(wake) {
			clear_owned(mut worker.full)
			wake.wake()
		}
		return false
	}
	if worker.first.len > 0 {
		if worker.first[0].poll(&worker.logger, wake) {
			clear_owned(mut worker.first)
			wake.wake()
		}
		return false
	}
	if worker.scan.len > 0 {
		if worker.scan[0].poll(wake) {
			clear_owned(mut worker.scan)
			wake.wake()
		}
		return false
	}
	handler := RequestHandler{ query: worker.query.get(), open_entries: worker.open_buffers.get(), filesystems: &worker.filesystems, first_tx: &worker.first_tx }
	if !worker.all_closed {
		mut result := worker.all_rx.poll(wake)
		if result.state == .ready {
			worker.full << handler.handle_find_all_matches(result.values.pop())
			wake.wake()
			return false
		}
		worker.all_closed = result.state == .closed
	}
	if !worker.first_closed {
		mut result := worker.first_rx.poll(wake)
		if result.state == .ready {
			if task := handler.handle_find_first_match(result.values.pop(), worker.query.clone()) {
				worker.first << task
			}
			wake.wake()
			return false
		}
		worker.first_closed = result.state == .closed
	}
	if !worker.paths_closed {
		mut result := worker.paths_rx.poll(wake)
		if result.state == .ready {
			worker.scan << handler.handle_scan_path(result.values.pop())
			wake.wake()
			return false
		}
		if result.state == .closed {
			worker.paths_closed = true
			worker.first_tx.close()
		}
	}
	worker.done = worker.all_closed && worker.first_closed && worker.paths_closed
	if worker.done {
		worker.all_rx.close()
		worker.first_rx.close()
		worker.paths_rx.close()
		worker.first_tx.close()
	}
	return worker.done
}
