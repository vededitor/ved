// vtest vflags: -ownership -gc none -enable-globals
module projectsearchcore

import sync.arc

__global resource_drops int
__global remote_cancels int
__global guard_drops int
__global file_rewinds int
__global file_closes int
__global wake_events int

struct ProbeWake {
	signals arc.Atomic[int]
}

fn (wake &ProbeWake) wake() {
	wake_events++
	wake.signals.store(wake.signals.load() + 1)
}

fn fixture_waker() Waker { return waker(ProbeWake{ signals: arc.new_atomic[int](0) }) }

struct ProbeResource implements Drop {
	name string
}

fn (resource &ProbeResource) resource_marker() {}

fn (mut resource ProbeResource) drop() { resource_drops++ }

struct ProbeGuard implements Drop {
	name string
}

fn (guard &ProbeGuard) resource_marker() {}

fn (mut guard ProbeGuard) drop() { guard_drops++ }

struct TextResource {
	text string
}

fn (text &TextResource) resource_marker() {}

fn resource(name string) ProbeResource { return ProbeResource{ name: name } }

fn fixture_buffer(id u64) Buffer { return buffer(resource('buffer'), id, id) }

fn fixture_model() Model { return model(resource('store')) }

struct Immediate[T] {
mut:
	values  []T
	delay   int
	failure string
}

fn immediate[T](value T, delay int) Job[T] {
	return job[T](Immediate[T]{ values: [value], delay: delay })
}

fn failed_job[T](message string) Job[T] { return job[T](Immediate[T]{ failure: message }) }

fn (mut future Immediate[T]) poll[T](wake &Waker) Poll[T] {
	if future.delay > 0 {
		future.delay--
		wake.wake()
		return pending[T]()
	}
	if future.failure != '' { return failed[T](future.failure.clone()) }
	if future.values.len == 0 { return Poll[T]{ state: .closed } }
	return ready(future.values.pop())
}

fn (mut future Immediate[T]) cancel[T]() { clear_owned(mut future.values) }

struct ProbeSnapshot {
	text string
	id   u64
}

struct ProbeAnchor {
	buffer_id  u64
	offset     uint
	bias_after bool
	timestamp  u64 = 42
}

fn (anchor &ProbeAnchor) anchor_marker() {}

fn (anchor &ProbeAnchor) clone_anchor() NativeAnchor {
	return ProbeAnchor{ buffer_id: anchor.buffer_id, offset: anchor.offset, bias_after: anchor.bias_after, timestamp: anchor.timestamp }
}

fn native_offset(anchor &Anchor) uint {
	if anchor.native is ProbeAnchor {
		assert anchor.native.timestamp == 42
		return anchor.native.offset
	}
	panic('wrong native anchor')
}

fn native_after(anchor &Anchor) bool {
	if anchor.native is ProbeAnchor { return anchor.native.bias_after }
	panic('wrong native anchor')
}

struct ProbeEncoding {
	code u32
}

fn (encoding &ProbeEncoding) encoding_marker() {}

fn (encoding &ProbeEncoding) clone_encoding() EncodingIdentity {
	return ProbeEncoding{ code: encoding.code }
}

fn (snapshot &ProbeSnapshot) len() uint { return uint(snapshot.text.len) }

fn (snapshot &ProbeSnapshot) point_to_offset(row uint) uint {
	mut line := uint(0)
	for index, byte in snapshot.text.bytes() {
		if line == row { return uint(index) }
		if byte == `\n` { line++ }
	}
	return uint(snapshot.text.len)
}

fn (snapshot &ProbeSnapshot) anchor_before(offset uint) Anchor {
	return Anchor{ native: ProbeAnchor{ buffer_id: snapshot.id, offset: offset } }
}

fn (snapshot &ProbeSnapshot) anchor_after(offset uint) Anchor {
	return Anchor{ native: ProbeAnchor{ buffer_id: snapshot.id, offset: offset, bias_after: true } }
}

struct ProbeFile implements Drop {
mut:
	bytes          []u8
	position       int
	force_fallback bool
}

fn (mut file ProbeFile) drop() {
	file_closes++
	drop_owned(file.bytes)
}

fn (mut file ProbeFile) read_prefix(limit int) ![]u8 {
	end := if file.position + limit < file.bytes.len {
		file.position + limit
	} else {
		file.bytes.len
	}
	result := file.bytes[file.position..end].clone()
	file.position = end
	return result
}

fn (mut file ProbeFile) rewind() ! {
	file_rewinds++
	file.position = 0
}

struct ProbeFs {
	paths    map[string]string
	fallback bool
}

fn (fs &ProbeFs) open_sync(path PathHandle) Job[ReadFile] {
	defer { drop_owned(path) }
	key := fixture_path_text(&path)
	if text := fs.paths[key] {
		return immediate(ReadFile{ backend: ProbeFile{ bytes: text.bytes(), force_fallback: fs.fallback } }, 0)
	}
	return failed_job[ReadFile]('missing file')
}

// This fixture models canonical Unix Path/RelPath primitives. Production uses
// the required native adapter, including its platform-specific path behavior.
struct ProbePath {
	raw string
}

fn fixture_path(raw string) PathHandle { return path_handle(ProbePath{ raw: raw }) }

fn fixture_path_text(path &PathHandle) string {
	native := path.native()
	if native is ProbePath { return native.raw.clone() }
	panic('unexpected native path adapter')
}

fn (path &ProbePath) is_absolute() bool { return path.raw.starts_with('/') }

fn (path &ProbePath) join(relative &string) PathHandle {
	if *relative == '' { return fixture_path(path.raw.clone()) }
	if path.raw == '' || relative.starts_with('/') { return fixture_path(relative.clone()) }
	separator := if path.raw.ends_with('/') { '' } else { '/' }
	return fixture_path('${path.raw}${separator}${*relative}')
}

fn fixture_component_prefix(path &string, prefix &string) bool {
	if *prefix == '' || *path == *prefix { return true }
	if prefix.ends_with('/') { return path.starts_with(*prefix) }
	return path.starts_with('${*prefix}/')
}

fn (path &ProbePath) starts_with(prefix &PathHandle) bool {
	text := fixture_path_text(prefix)
	return fixture_component_prefix(&path.raw, &text)
}

fn (path &ProbePath) to_relative(style PathStyle) ?string {
	if path.is_absolute() { return none }
	for part in path.raw.split('/') { if part == '..' { return none } }
	return path.raw.clone()
}

fn (path &ProbePath) compare(other &PathHandle) int {
	text := fixture_path_text(other)
	return if path.raw < text {
		-1
	} else if path.raw > text {
		1
	} else {
		0
	}
}

fn (path &ProbePath) relative_join(root &string, relative &string) string {
	if *root == '' { return relative.clone() }
	if *relative == '' { return root.clone() }
	return '${*root}/${*relative}'
}

fn (path &ProbePath) relative_starts_with(relative &string, prefix &string) bool {
	return fixture_component_prefix(relative, prefix)
}

fn (path &ProbePath) relative_parent(relative &string) ?string {
	if *relative == '' { return none }
	if offset := relative.last_index('/') { return relative[..offset].clone() }
	return ''.to_owned()
}

struct ProbeContent {}

fn (content &ProbeContent) analysis_bytes() int { return 4096 }

fn (content &ProbeContent) decode_byte_header(bytes &[]u8) ByteHeader {
	for byte in *bytes { if byte == 0 { return ByteHeader{ binary: true } } }
	if bytes.len >= 3 && (*bytes)[0] == 0xef && (*bytes)[1] == 0xbb && (*bytes)[2] == 0xbf {
		return ByteHeader{ bom: [Encoding{ native: ProbeEncoding{ code: 1 } }] }
	}
	return ByteHeader{ unknown: true }
}

struct ProbeQuery {
	needle  string = 'hit'
	include string
	exclude string
}

fn (query &ProbeQuery) match_path(path &string) bool {
	return (query.include == '' || path.contains(query.include)) && (query.exclude == '' || !path.contains(query.exclude))
}

fn (query &ProbeQuery) match_exclusion(path &string) bool {
	return query.exclude != '' && *path == query.exclude
}

fn (query &ProbeQuery) partition_glob(pattern &string) ?PathHandle {
	if pattern.contains('[') { return none }
	return fixture_path(pattern.all_before('*').trim_right('/').clone())
}

fn (query &ProbeQuery) detect_rope(text Rope) Job[Detection] {
	native := text.owner.get()
	if native.resource is TextResource {
		found := native.resource.text.contains(query.needle)
		return immediate(Detection{ hint: if found {
			?MatchPositionHint(MatchPositionHint{ kind: .byte_offset, value: 7 })
		} else {
			?MatchPositionHint(none)
		} }, 0)
	}
	return immediate(Detection{}, 0)
}

fn (query &ProbeQuery) detect_file(file ReadFile, prefix []u8, encoding []Encoding) Job[DetectedFile] {
	if encoding.len == 0 && file.backend is ProbeFile && file.backend.force_fallback {
		return immediate(DetectedFile{ files: [file], failed: true, invalid_data: true }, 0)
	}
	mut owned := file
	mut bytes := prefix
	bytes << owned.backend.read_prefix(1000000) or { []u8{} }
	found := bytes.bytestr().contains(query.needle)
	return immediate(DetectedFile{ files: [owned], hint: if found {
		?MatchPositionHint(MatchPositionHint{ kind: .line, value: 9 })
	} else {
		?MatchPositionHint(none)
	} }, 0)
}

fn (query &ProbeQuery) detect_encoding(file ReadFile) Job[EncodedFile] {
	return immediate(EncodedFile{ files: [file], encoding: Encoding{ native: ProbeEncoding{ code: 1 } } }, 0)
}

fn (query &ProbeQuery) search(snapshot BufferSnapshot, subrange ?OffsetRange) Job[Ranges] {
	mut ranges := []OffsetRange{}
	mut delay := 0
	native := snapshot.owner.get()
	if native.backend is ProbeSnapshot {
		text := native.backend.text.clone()
		start := if range := subrange { int(range.start) } else { 0 }
		mut offset := start
		for offset <= text.len {
			if found := text[offset..].index(query.needle) {
				ranges << OffsetRange{ start: uint(offset + found - start), end: uint(offset + found - start + query.needle.len) }
				offset += found + query.needle.len
			} else {
				break
			}
		}
		if native.backend.id == 1 { delay = 3 }
	}
	return immediate(Ranges{ values: ranges }, delay)
}

struct ProbeSettings {
	exclude string
}

fn (settings &ProbeSettings) is_path_excluded(path &string) bool {
	return settings.exclude != '' && path.starts_with(settings.exclude)
}

struct ProbeClient {
	failure bool
}

fn (client &ProbeClient) request_candidates(project_id u64, query arc.Arc[SearchQuery], limit uint, handle u64) Job[Unit] {
	if client.failure { return failed_job[Unit]('remote request failed') }
	return immediate(Unit{}, 0)
}

fn (client &ProbeClient) cancel_candidates(project_id u64, handle u64) { remote_cancels++ }

struct BufferData implements IClone {
	text       string
	files      []FileInfo
	entry      ?u64
	searchable bool = true
	ignored    bool
}

struct TreeData implements IClone {
	root       string
	name       string
	entries    []Entry
	scan_delay int
}

struct ProbeServices {
mut:
	loaded     []Buffer
	info       map[u64]BufferData
	trees      map[u64]TreeData
	visible    []u64
	opened     []string
	prefixes   []string
	errors     []string
	remote_ids []u64
}

struct ProbeLogger {}

fn (logger &ProbeLogger) error(message &string) {}

fn (logger &ProbeLogger) binary_skipped(path &PathHandle) {}

fn (mut services ProbeServices) logger() Logger { return ProbeLogger{} }

fn (mut services ProbeServices) loaded_buffers(store &Model) []Buffer {
	mut buffers := []Buffer{}
	for buffer in services.loaded { buffers << buffer.clone() }
	return buffers
}

fn (mut services ProbeServices) buffer_info(buffer &Buffer) BufferInfo {
	data := services.info[buffer.entity_id] or { BufferData{} }
	return BufferInfo{ searchable: data.searchable, file: data.files.clone(), entry_id: data.entry, text: rope(TextResource{ text: data.text.clone() }) }
}

fn (mut services ProbeServices) visible_worktrees(store &Model) []Worktree {
	mut trees := []Worktree{}
	for id in services.visible { trees << worktree(resource('tree'), id) }
	return trees
}

fn (mut services ProbeServices) entry_ignored(store &Model, entry_id u64) ?bool {
	for _, data in services.info { if data.entry == ?u64(entry_id) { return data.ignored } }
	return none
}

fn (mut services ProbeServices) worktree_scan(tree &Worktree) []Job[Unit] {
	data := services.trees[tree.id] or { return []Job[Unit]{} }
	return [immediate(Unit{}, data.scan_delay)]
}

fn (mut services ProbeServices) worktree_snapshot(tree &Worktree) !WorktreeSnapshot {
	data := services.trees[tree.id] or { return error('The worktree is not local') }
	return WorktreeSnapshot{ resource: resource('snapshot'), id: tree.id, root_name: data.name.clone(), abs_path: fixture_path(data.root.clone()), entries: data.entries.clone() }
}

fn (mut services ProbeServices) worktree_settings(tree &Worktree) !WorktreeSettings {
	return ProbeSettings{}
}

fn (mut services ProbeServices) add_path_prefix_to_scan(tree &Worktree, path string) Job[Unit] {
	services.prefixes << path
	return immediate(Unit{}, 1)
}

fn (mut services ProbeServices) open_buffer(store &Model, path ProjectPath) Job[Buffer] {
	services.opened << path.path.clone()
	for id, data in services.info {
		if data.files.len > 0 && data.files[0].worktree_id == path.worktree_id && data.files[0].path == path.path {
			return immediate(fixture_buffer(id), if id == 1 { 2 } else { 0 })
		}
	}
	return failed_job[Buffer]('buffer open failed')
}

fn (mut services ProbeServices) buffer_snapshot(buffer &Buffer) BufferSnapshot {
	data := services.info[buffer.entity_id] or { BufferData{} }
	return buffer_snapshot(ProbeSnapshot{ text: data.text.clone(), id: buffer.entity_id })
}

fn (mut services ProbeServices) register_search(store &Model) RemoteRegistration {
	mut sender, receiver := channel[u64](0)
	for id in services.remote_ids { sender.send_unbounded(id) }
	sender.close()
	return RemoteRegistration{ handle: 17, ids: receiver }
}

fn (mut services ProbeServices) wait_for_remote_buffer(store &Model, id u64) Job[Buffer] {
	return immediate(fixture_buffer(id), if id == 1 { 3 } else { 0 })
}

fn (mut services ProbeServices) retain_remote_models(models &Model, buffer_store &Model, worktree_store &Model) RetainGuard {
	return RetainGuard{ resource: ProbeGuard{ name: 'retained' } }
}

fn (mut services ProbeServices) log_error(message &string) { services.errors << message.clone() }

struct HeldRun {
mut:
	runs []SearchRun
}

fn (mut held HeldRun) poll(wake &Waker) Poll[Unit] { return pending[Unit]() }

fn (mut held HeldRun) cancel() { clear_owned(mut held.runs) }

struct ProbeExecutor {
	cpus int = 3
}

fn (executor &ProbeExecutor) num_cpus() int { return executor.cpus }

fn (mut executor ProbeExecutor) start_search(run SearchRun) Job[Unit] {
	return job[Unit](HeldRun{ runs: [run] })
}

struct DrivenWorker {
mut:
	workers []Worker
}

fn (mut worker DrivenWorker) poll(wake &Waker) Poll[Unit] {
	if worker.workers[0].run(wake) { return ready(Unit{}) }
	return pending[Unit]()
}

fn (mut worker DrivenWorker) cancel() { clear_owned(mut worker.workers) }

fn (mut executor ProbeExecutor) start_worker(worker Worker) Job[Unit] {
	return job[Unit](DrivenWorker{ workers: [worker] })
}

fn app(services ProbeServices) App {
	return App{ services: services, executor: ProbeExecutor{}, waker: fixture_waker() }
}

fn begin_all(handle SearchResultsHandle, mut cx App) (SearchRun, Receiver[SearchResult]) {
	mut owned := handle
	close_receiver(owned.matching_buffers.pop())
	return owned.trigger.pop().start(mut cx), owned.results.pop()
}

fn begin_matching(handle SearchResultsHandle, mut cx App) (SearchRun, Receiver[MatchingBuffer]) {
	mut owned := handle
	close_receiver(owned.results.pop())
	return owned.trigger.pop().start(mut cx), owned.matching_buffers.pop()
}

fn run_to_completion(mut run SearchRun, mut cx App) {
	for _ in 0 .. 2000 {
		before := wake_events
		if run.poll(mut cx).state == .ready { return }
		if wake_events == before {
			eprintln('no wake: stages=${run.providers.len}/${run.paths.len}/${run.openers.len}/${run.remotes.len}/${run.fills.len}/${run.snapshots.len}/${run.reports.len}')
			for i in 0 .. run.workers.len {
				future := &run.workers[i].task.futures[0]
				if future is DrivenWorker {
					worker := &future.workers[0]
					eprintln('worker done=${worker.done} closed=${worker.all_closed}/${worker.first_closed}/${worker.paths_closed} active=${worker.full.len}/${worker.first.len}/${worker.scan.len} writers=${worker.all_rx.owner.get().writers}/${worker.first_rx.owner.get().writers}/${worker.paths_rx.owner.get().writers}')
				}
			}
		}
		assert wake_events > before, 'pipeline returned pending without a wake'
	}
	eprintln('stalled stages: providers=${run.providers.len}, paths=${run.paths.len}, opens=${run.openers.len}, remote=${run.remotes.len}, fill=${run.fills.len}, snapshot=${run.snapshots.len}, report=${run.reports.len}')
	panic('search did not complete')
}

fn test_utf8_prefix_accepts_only_valid_or_incomplete_final_codepoint() {
	wake := fixture_waker()
	valid := 'hello 世界'.bytes()
	assert is_utf8_prefix(&valid)
	assert is_utf8_prefix(&[u8(0xe2), 0x82])
	assert is_utf8_prefix(&[u8(0xf4), 0x8f, 0xbf])
	assert !is_utf8_prefix(&[u8(0xe0), 0x80])
	assert !is_utf8_prefix(&[u8(0xed), 0xa0])
	assert !is_utf8_prefix(&[u8(0xf4), 0x90])
	assert !is_utf8_prefix(&[u8(0xc0)])
	assert !is_utf8_prefix(&[u8(0x80)])
	assert !is_utf8_prefix(&[u8(0xe2), 0x20])
}

fn test_inverse_glob_scans_ancestors_descendants_and_prunes_excluded_parents() {
	wake := fixture_waker()
	query := arc.new(SearchQuery{ backend: ProbeQuery{ exclude: 'src/private' }, include_ignored: true, filters_path: true, include_patterns: [
		'src/lib/**/*.v',
		'[invalid',
	], exclude_patterns: ['src/private'] })
	matcher := new_path_inclusion_matcher(query)
	snapshot := WorktreeSnapshot{ resource: resource('tree'), root_name: 'root', abs_path: fixture_path('/repo') }
	settings := WorktreeSettings(ProbeSettings{})
	assert matcher.included.len == 1 && fixture_path_text(&matcher.included[0]) == 'src/lib'
	assert matcher.should_scan_gitignored_dir(&Entry{ path: 'src', kind: .unloaded_directory, ignored: true }, &snapshot, &settings)
	assert matcher.should_scan_gitignored_dir(&Entry{ path: 'src/lib/nested', kind: .unloaded_directory, ignored: true }, &snapshot, &settings)
	assert !matcher.should_scan_gitignored_dir(&Entry{ path: 'src/library', kind: .unloaded_directory, ignored: true }, &snapshot, &settings)
	assert !matcher.should_scan_gitignored_dir(&Entry{ path: 'src/private/nested', kind: .unloaded_directory, ignored: true }, &snapshot, &settings)
	assert !matcher.should_scan_gitignored_dir(&Entry{ path: 'src', kind: .directory, ignored: true }, &snapshot, &settings)
	assert !matcher.should_scan_gitignored_dir(&Entry{ path: 'src', kind: .unloaded_directory }, &snapshot, &settings)
}

fn test_absolute_include_prefix_and_full_path_exclusion() {
	wake := fixture_waker()
	matcher := new_path_inclusion_matcher(arc.new(SearchQuery{ backend: ProbeQuery{ exclude: 'root/secret' }, include_ignored: true, filters_path: true, match_full_paths: true, include_patterns: ['/repo/src/**'], exclude_patterns: ['root/secret'] }))
	snapshot := WorktreeSnapshot{ resource: resource('tree'), root_name: 'root', abs_path: fixture_path('/repo') }
	settings := WorktreeSettings(ProbeSettings{})
	assert matcher.should_scan_gitignored_dir(&Entry{ path: 'src', kind: .unloaded_directory, ignored: true }, &snapshot, &settings)
	excluded := 'secret/child'
	unexcluded := 'secretive'
	assert matcher.path_is_definitely_excluded(&excluded, &snapshot)
	assert !matcher.path_is_definitely_excluded(&unexcluded, &snapshot)
}

fn test_equal_loaded_path_keys_keep_source_order() {
	mut services := ProbeServices{
		info: {
			u64(3): BufferData{ files: [FileInfo{ worktree_id: 1, path: 'same' }] }
			u64(1): BufferData{ files: [FileInfo{ worktree_id: 1, path: 'same' }] }
			u64(2): BufferData{ files: [FileInfo{ worktree_id: 1, path: 'same' }] }
		}
	}
	ordered := sorted_buffers([fixture_buffer(3), fixture_buffer(1), fixture_buffer(2)], mut services)
	assert ordered.len == 3
	assert ordered[0].entity_id == 3 && ordered[1].entity_id == 1 && ordered[2].entity_id == 2
}

fn test_channel_bounded_backpressure_fifo_cloned_endpoint_lifetime() {
	wake := fixture_waker()
	mut sender, mut receiver := channel[string](1)
	mut writer := sender.clone()
	mut reader := receiver.clone()
	mut first := ['one'.to_owned()]
	mut second := ['two'.to_owned()]
	assert sender.try_send(mut first, &wake) == .ready && first.len == 0
	assert sender.try_send(mut second, &wake) == .pending && second == ['two']
	sender.close()
	receiver.close()
	mut value := reader.poll(&wake)
	assert value.values.pop() == 'one'
	assert writer.try_send(mut second, &wake) == .ready
	writer.close()
	mut last := reader.poll(&wake)
	assert last.values.pop() == 'two'
	assert reader.poll(&wake).state == .closed
}

fn queued_resource_scope() arc.Weak[ResourceOwner] {
	mut sender, mut receiver := channel[Buffer](0)
	buffer := fixture_buffer(1)
	weak := buffer.owner.downgrade()
	sender.send_unbounded(buffer)
	assert native_alive(&weak)
	receiver.close()
	assert weak.upgrade() == none
	sender.close()
	return weak
}

fn native_alive(weak &arc.Weak[ResourceOwner]) bool {
	if owner := weak.upgrade() { return owner.strong_count() > 0 }
	return false
}

fn test_channel_closure_destroys_native_payload_exactly_once() {
	wake := fixture_waker()
	resource_drops = 0
	weak := queued_resource_scope()
	assert weak.upgrade() == none
	assert resource_drops == 1
}

fn test_sorted_candidates_wait_for_first_and_skip_cancelled_paths() {
	wake := fixture_waker()
	mut inputs, input := channel[PathMatchWait](0)
	output, results := channel[PathMatch](0)
	mut first_tx, first := channel[PathMatch](1)
	second_tx, second := channel[PathMatch](1)
	mut skipped_tx, skipped := channel[PathMatch](1)
	inputs.send_unbounded(PathMatchWait{ receiver: first })
	inputs.send_unbounded(PathMatchWait{ receiver: second })
	inputs.send_unbounded(PathMatchWait{ receiver: skipped })
	inputs.close()
	second_tx.send_unbounded(PathMatch{ path: ProjectPath{ path: 'second' } })
	mut task := maintain_sorted_search_results(input, output, 10)
	assert !task.poll(&wake) && results.poll(&wake).state == .pending
	first_tx.send_unbounded(PathMatch{ path: ProjectPath{ path: 'first' } })
	assert !task.poll(&wake)
	assert !task.poll(&wake)
	mut one := results.poll(&wake)
	mut two := results.poll(&wake)
	assert one.values.pop().path.path == 'first'
	assert two.values.pop().path.path == 'second'
	skipped_tx.close()
	assert !task.poll(&wake)
	assert task.poll(&wake)
	first_tx.close()
}

fn test_candidate_limit_zero_still_forwards_first_source_match() {
	wake := fixture_waker()
	input_tx, input := channel[PathMatchWait](0)
	output, results := channel[PathMatch](0)
	match_tx, match_rx := channel[PathMatch](1)
	input_tx.send_unbounded(PathMatchWait{ receiver: match_rx })
	match_tx.send_unbounded(PathMatch{ path: ProjectPath{ path: 'first' } })
	mut task := maintain_sorted_search_results(input, output, 0)
	assert task.poll(&wake)
	assert results.poll(&wake).state == .ready
}

fn test_result_limit_uses_strict_preincrement_source_check() {
	wake := fixture_waker()
	input_tx, input := channel[BufferMatchWait](0)
	output, result := channel[SearchResult](0)
	mut task := ensure_matched_ranges_are_reported_in_order(input, output)
	task.matched_buffers = max_search_result_files
	for id in [u64(1), 2] {
		tx, rx := channel[BufferMatches](1)
		input_tx.send_unbounded(BufferMatchWait{ receiver: rx })
		tx.send_unbounded(BufferMatches{ buffer: fixture_buffer(id) })
	}
	assert !task.poll(&wake)
	assert task.poll(&wake)
	mut first := result.poll(&wake)
	mut second := result.poll(&wake)
	assert first.values.pop().kind == .buffer
	assert second.values.pop().kind == .limit_reached
}

fn test_full_match_hint_offsets_and_anchor_bias_are_preserved() {
	wake := fixture_waker()
	query := SearchQuery{ backend: ProbeQuery{} }
	entries := OpenEntries{}
	files := []FileSystem{}
	first_tx := closed_sender[MatchingEntry]()
	handler := RequestHandler{ query: &query, open_entries: &entries, filesystems: &files, first_tx: &first_tx }
	report, receiver := channel[BufferMatches](1)
	mut task := handler.handle_find_all_matches(FindAllMatchesRequest{ buffer: fixture_buffer(2), snapshot: buffer_snapshot(ProbeSnapshot{ text: 'skip\nhit hit', id: 2 }), line_hint: MatchPositionHint{ kind: .line, value: 1 }, report_matches: report })
	assert task.poll(&wake)
	mut found := receiver.poll(&wake)
	ranges := found.values.pop().ranges
	assert ranges.len == 2
	assert native_offset(&ranges[0].start) == 5 && native_offset(&ranges[0].end) == 8
	assert !native_after(&ranges[0].start) && native_after(&ranges[0].end)
	assert native_offset(&ranges[1].start) == 9
}

fn test_disk_invalid_data_falls_back_rewinds_and_resets_match_hint() {
	wake := fixture_waker()
	file_rewinds = 0
	file_closes = 0
	query := arc.new(SearchQuery{ backend: ProbeQuery{} })
	entries := OpenEntries{}
	files := [filesystem(ProbeFs{ paths: {
		'/repo/file': 'hit'
	}, fallback: true }, ProbeContent{})]
	first_tx := closed_sender[MatchingEntry]()
	handler := RequestHandler{ query: query.get(), open_entries: &entries, filesystems: &files, first_tx: &first_tx }
	report, receiver := channel[PathMatch](1)
	mut task := handler.handle_find_first_match(MatchingEntry{ worktree_root: fixture_path('/repo'), path: ProjectPath{ path: 'file' }, should_scan_tx: report }, query.clone()) or { panic(err) }
	logger := Logger(ProbeLogger{})
	mut done := false
	for _ in 0 .. 10 {
		if task.poll(&logger, &wake) {
			done = true
			break
		}
	}
	assert done && file_rewinds == 2
	mut outcome := receiver.poll(&wake)
	assert outcome.state == .ready
	assert outcome.values.pop().hint.kind == .none
	assert file_closes == 1
}

fn local_fixture() App {
	return app(ProbeServices{
		loaded:  [fixture_buffer(0), fixture_buffer(1), fixture_buffer(4)]
		info:    {
			u64(0): BufferData{ text: 'hit unnamed' }
			u64(1): BufferData{ text: 'hit hit', files: [FileInfo{ worktree_id: 2, path: 'a' }], entry: u64(101) }
			u64(2): BufferData{ text: 'hit', files: [FileInfo{ worktree_id: 2, path: 'c' }], entry: u64(102) }
			u64(4): BufferData{ text: 'hit entryless', files: [FileInfo{ worktree_id: 2, path: 'b' }] }
		}
		trees:   {
			u64(2): TreeData{ root: '/repo', name: 'root', scan_delay: 2, entries: [
				Entry{ id: 101, path: 'a' },
				Entry{ id: 102, path: 'c' },
				Entry{ id: 103, path: 'pipe', fifo: true },
				Entry{ id: 104, path: 'miss' },
			] }
		}
		visible: [u64(2)]
	})
}

fn local_search(mut cx App) Search {
	return local(filesystem(ProbeFs{ paths: {
		'/repo/c':    'hit'
		'/repo/miss': 'nothing'
	} }, ProbeContent{}), fixture_model(), fixture_model(), 10, mut cx)
}

fn test_local_pipeline_orders_unnamed_entryless_disk_and_open_buffer_matches() {
	wake := fixture_waker()
	file_closes = 0
	mut cx := local_fixture()
	search := local_search(mut cx)
	handle := search.into_handle(SearchQuery{ backend: ProbeQuery{} }, mut cx)
	mut run, results := begin_all(handle, mut cx)
	run_to_completion(mut run, mut cx)
	mut ids := []u64{}
	mut statuses := []SearchResultKind{}
	for {
		mut next := results.poll(&wake)
		if next.state != .ready {
			assert next.state == .closed
			break
		}
		result := next.values.pop()
		if result.kind == .buffer {
			ids << result.buffers[0].buffer.entity_id
			if result.buffers[0].buffer.entity_id == 1 {
				assert result.buffers[0].ranges.len == 2
			}
		} else {
			statuses << result.kind
		}
	}
	assert ids == [u64(0), 1, 4, 2]
	assert statuses == [.waiting_for_scan, .searching]
	if cx.services is ProbeServices {
		assert cx.services.opened == ['a', 'c']
	}
	assert file_closes == 2
}

fn test_matching_buffer_mode_does_not_steal_the_callers_stream() {
	wake := fixture_waker()
	mut cx := local_fixture()
	handle := local_search(mut cx).into_handle(SearchQuery{ backend: ProbeQuery{} }, mut cx)
	mut run, results := begin_matching(handle, mut cx)
	assert run.snapshots.len == 0 && run.reports.len == 0
	run_to_completion(mut run, mut cx)
	mut ids := []u64{}
	for {
		mut next := results.poll(&wake)
		if next.state != .ready {
			assert next.state == .closed
			break
		}
		ids << next.values.pop().buffer.entity_id
	}
	assert ids == [u64(0), 1, 4, 2]
}

fn test_open_buffer_selection_filters_and_deduplicates_sorted_entities() {
	wake := fixture_waker()
	mut cx := app(ProbeServices{
		info: {
			u64(1): BufferData{ files: [FileInfo{ path: 'a', worktree_id: 1 }], entry: u64(1) }
			u64(2): BufferData{ files: [FileInfo{ path: 'b', worktree_id: 1 }], entry: u64(2) }
			u64(3): BufferData{ files: [FileInfo{ path: 'deleted', deleted: true }] }
			u64(4): BufferData{ files: [FileInfo{ path: 'ignored' }], entry: u64(4), ignored: true }
			u64(5): BufferData{ files: [FileInfo{ path: 'excluded' }] }
			u64(6): BufferData{ text: 'unnamed' }
		}
	})
	search := open_buffers_only(fixture_model(), fixture_model(), 100)
	query := SearchQuery{ backend: ProbeQuery{ exclude: 'excluded' }, buffers: [
		fixture_buffer(2),
		fixture_buffer(3),
		fixture_buffer(1),
		fixture_buffer(4),
		fixture_buffer(2),
		fixture_buffer(5),
		fixture_buffer(6),
	] }
	selected := search.all_loaded_buffers(&query, mut cx.services)
	mut ids := []u64{}
	for buffer in selected { ids << buffer.entity_id }
	assert ids == [u64(6), 1, 2]
}

fn test_ignored_directories_refresh_before_file_enumeration() {
	wake := fixture_waker()
	mut cx := app(ProbeServices{ trees: {
		u64(1): TreeData{ root: '/repo', entries: [Entry{ path: 'ignored', kind: .unloaded_directory, ignored: true }] }
	}, visible: [u64(1)] })
	search := local(filesystem(ProbeFs{}, ProbeContent{}), fixture_model(), fixture_model(), 5, mut cx)
	mut run, results := begin_all(search.into_handle(SearchQuery{ backend: ProbeQuery{}, include_ignored: true }, mut cx), mut cx)
	run_to_completion(mut run, mut cx)
	assert results.poll(&wake).state == .closed
	if cx.services is ProbeServices {
		assert cx.services.prefixes == ['ignored']
	}
}

fn test_remote_buffers_keep_id_order_and_disarm_cancellation_on_success() {
	wake := fixture_waker()
	remote_cancels = 0
	guard_drops = 0
	mut cx := app(ProbeServices{ remote_ids: [u64(1), 2], info: {
		u64(1): BufferData{ text: 'hit' }
		u64(2): BufferData{ text: 'hit' }
	} })
	search := remote(fixture_model(), fixture_model(), 10, remote_client(ProbeClient{}), 42, fixture_model())
	mut run, results := begin_all(search.into_handle(SearchQuery{ backend: ProbeQuery{} }, mut cx), mut cx)
	run_to_completion(mut run, mut cx)
	mut ids := []u64{}
	for {
		mut next := results.poll(&wake)
		if next.state != .ready {
			assert next.state == .closed
			break
		}
		value := next.values.pop()
		if value.kind == .buffer { ids << value.buffers[0].buffer.entity_id }
	}
	assert ids == [u64(1), 2]
	assert remote_cancels == 0 && guard_drops == 1
}

fn test_remote_request_failure_cancels_and_releases_guard() {
	wake := fixture_waker()
	remote_cancels = 0
	guard_drops = 0
	mut cx := app(ProbeServices{})
	search := remote(fixture_model(), fixture_model(), 10, remote_client(ProbeClient{ failure: true }), 42, fixture_model())
	mut run, results := begin_matching(search.into_handle(SearchQuery{ backend: ProbeQuery{} }, mut cx), mut cx)
	run_to_completion(mut run, mut cx)
	assert results.poll(&wake).state == .closed
	assert remote_cancels == 1 && guard_drops == 1
	if cx.services is ProbeServices {
		assert cx.services.errors == ['remote request failed']
	}
}

fn cancel_remote_scope() {
	mut cx := app(ProbeServices{})
	search := remote(fixture_model(), fixture_model(), 10, remote_client(ProbeClient{}), 42, fixture_model())
	run, receiver := begin_matching(search.into_handle(SearchQuery{ backend: ProbeQuery{} }, mut cx), mut cx)
	drop_owned(run)
}

fn test_early_drop_cancels_remote_and_releases_native_model_owners() {
	resource_drops = 0
	remote_cancels = 0
	guard_drops = 0
	cancel_remote_scope()
	assert remote_cancels == 1
	assert guard_drops == 1
	assert resource_drops == 3
}

__global timer_cancellations int

struct ProbeClock {
	now arc.Atomic[u64]
}

struct ClockTimer {
	now      arc.Atomic[u64]
	deadline u64
mut:
	done bool
}

fn (clock &ProbeClock) timer(delay_ms u64, priority Priority) Job[Unit] {
	assert priority == .high
	return job[Unit](ClockTimer{ now: clock.now.clone(), deadline: clock.now.load() + delay_ms })
}

fn (mut timer ClockTimer) poll(wake &Waker) Poll[Unit] {
	if timer.now.load() < timer.deadline { return pending[Unit]() }
	timer.done = true
	return ready(Unit{})
}

fn (mut timer ClockTimer) cancel() {
	if !timer.done {
		timer.done = true
		timer_cancellations++
	}
}

struct DrivenBatch[T] {
mut:
	tasks []BatchTask[T]
}

fn (mut batch DrivenBatch[T]) poll[T](wake &Waker) Poll[Unit] {
	result := batch.tasks[0].poll(wake)
	if result.state == .ready { clear_owned(mut batch.tasks) }
	return result
}

fn (mut batch DrivenBatch[T]) cancel[T]() { clear_owned(mut batch.tasks) }

struct ProbeBatchExecutor[T] {
	token int
}

fn (mut executor ProbeBatchExecutor[T]) start_batch[T](task BatchTask[T], priority Priority) Job[Unit] {
	assert priority == .high
	return job[Unit](DrivenBatch[T]{ tasks: [task] })
}

fn test_adaptive_batcher_timer_growth_item_priority_and_final_flush() {
	wake := fixture_waker()
	timer_cancellations = 0
	now := arc.new_atomic[u64](0)
	items, flush, mut task, batches := prepare_adaptive_batcher[int](ProbeClock{ now: now.clone() })
	for value in [1, 2, 3] { items.send_unbounded(value) }
	for _ in 0 .. 3 {
		assert task.poll(&wake).state == .pending
	}
	assert batches.poll(&wake).state == .pending
	now.store(20)
	assert task.poll(&wake).state == .pending
	mut first := batches.poll(&wake)
	assert first.values.pop() == [1, 2, 3]
	items.send_unbounded(4)
	assert task.poll(&wake).state == .pending
	now.store(50)
	assert task.poll(&wake).state == .pending
	assert batches.poll(&wake).state == .pending
	flush.send_unbounded(true)
	assert task.poll(&wake).state == .ready
	mut last := batches.poll(&wake)
	assert last.values.pop() == [4]
	assert timer_cancellations == 1
	assert adaptive_delay_ms(1) == 20 && adaptive_delay_ms(2) == 40
	assert adaptive_delay_ms(6) == 60 && adaptive_delay_ms(u64(1) << 40) == 300
}

fn push_now(batcher &AdaptiveBatcher[int], item int, wake &Waker) {
	mut pushing := batcher.push(item)
	assert pushing.poll(wake).state == .ready
}

fn test_public_batcher_push_borrows_and_consuming_flush_joins_native_task() {
	wake := fixture_waker()
	now := arc.new_atomic[u64](0)
	mut executor := BatchExecutor[int](ProbeBatchExecutor[int]{})
	batcher, batches := new_adaptive_batcher[int](mut executor, ProbeClock{ now: now.clone() })
	push_now(&batcher, 7, &wake)
	mut flushing := batcher.flush()
	mut done := false
	for _ in 0 .. 10 {
		if flushing.poll(&wake).state == .ready {
			done = true
			break
		}
	}
	assert done
	mut result := batches.poll(&wake)
	assert result.values.pop() == [7]
	assert batches.poll(&wake).state == .closed
}

fn test_batcher_item_channel_close_emits_remaining_batch() {
	wake := fixture_waker()
	mut items, flush, mut task, batches := prepare_adaptive_batcher[string](ProbeClock{ now: arc.new_atomic[u64](0) })
	items.send_unbounded('last'.to_owned())
	assert task.poll(&wake).state == .pending
	items.close()
	assert task.poll(&wake).state == .ready
	mut result := batches.poll(&wake)
	assert result.values.pop() == ['last']
}
