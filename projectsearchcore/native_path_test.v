// vtest vflags: -ownership -gc none -enable-globals
module projectsearchcore

import sync.arc

__global path_live int
__global path_joins int
__global path_relative_conversions int
__global path_binary_logs int

// This adapter supplies native component identities independently of display
// bytes. The tests verify routing/ownership across the imported boundary,
// without substituting a second platform-path parser for that boundary.
struct PathProbe implements Drop {
	key        string
	raw        []u8
	absolute   bool
	relative   ?string
	ancestors  []string
	child_name string
	child_key  string
	child_raw  []u8
}

fn native_path_fixture(native PathProbe) PathHandle {
	path_live++
	return path_handle(native)
}

fn (mut native PathProbe) drop() { path_live-- }

fn path_probe_key(path &PathHandle) string {
	native := path.native()
	if native is PathProbe { return native.key.clone() }
	panic('unexpected native path')
}

fn path_probe_bytes(path &PathHandle) []u8 {
	native := path.native()
	if native is PathProbe { return native.raw.clone() }
	panic('unexpected native path')
}

fn (native &PathProbe) is_absolute() bool { return native.absolute }

fn (native &PathProbe) join(relative &string) PathHandle {
	path_joins++
	assert *relative == native.child_name
	return native_path_fixture(PathProbe{ key: native.child_key.clone(), raw: native.child_raw.clone(), absolute: true, ancestors: [native.key.clone()] })
}

fn (native &PathProbe) starts_with(prefix &PathHandle) bool {
	key := path_probe_key(prefix)
	return native.key == key || key in native.ancestors
}

fn (native &PathProbe) to_relative(style PathStyle) ?string {
	path_relative_conversions++
	return if value := native.relative { ?string(value.clone()) } else { ?string(none) }
}

fn (native &PathProbe) compare(other &PathHandle) int {
	key := path_probe_key(other)
	return if native.key < key {
		-1
	} else if native.key > key {
		1
	} else {
		0
	}
}

fn (native &PathProbe) relative_join(root &string, path &string) string {
	if *root == '' { return path.clone() }
	if *path == '' { return root.clone() }
	return '${*root}/${*path}'
}

fn (native &PathProbe) relative_starts_with(path &string, prefix &string) bool {
	return *prefix == '' || *path == *prefix || path.starts_with('${*prefix}/')
}

fn (native &PathProbe) relative_parent(path &string) ?string {
	if *path == '' { return none }
	if offset := path.last_index('/') { return path[..offset].clone() }
	return ''.to_owned()
}

struct PathUnusedFuture[T] {}

fn (mut future PathUnusedFuture[T]) poll[T](wake &Waker) Poll[T] {
	return Poll[T]{ state: .closed }
}

fn (mut future PathUnusedFuture[T]) cancel[T]() {}

struct PathQuery {
	sources  []string
	prefixes []PathHandle
	excluded string
}

fn (query &PathQuery) match_path(path &string) bool { return true }

fn (query &PathQuery) match_exclusion(path &string) bool {
	return query.excluded != '' && *path == query.excluded
}

fn (query &PathQuery) partition_glob(pattern &string) ?PathHandle {
	for index, source in query.sources {
		if source == *pattern { return query.prefixes[index].clone() }
	}
	return none
}

fn (query &PathQuery) detect_rope(text Rope) Job[Detection] {
	return job[Detection](PathUnusedFuture[Detection]{})
}

fn (query &PathQuery) detect_file(file ReadFile, prefix []u8, encoding []Encoding) Job[DetectedFile] {
	return job[DetectedFile](PathUnusedFuture[DetectedFile]{})
}

fn (query &PathQuery) detect_encoding(file ReadFile) Job[EncodedFile] {
	return job[EncodedFile](PathUnusedFuture[EncodedFile]{})
}

fn (query &PathQuery) search(snapshot BufferSnapshot, subrange ?OffsetRange) Job[Ranges] {
	return job[Ranges](PathUnusedFuture[Ranges]{})
}

struct PathResource {}

fn (resource &PathResource) resource_marker() {}

struct PathSettings {}

fn (settings &PathSettings) is_path_excluded(path &string) bool { return false }

fn windows_root() PathHandle {
	return native_path_fixture(PathProbe{ key: 'WIN_REPO', raw: r'c:\repo'.bytes(), absolute: true, child_name: 'src', child_key: 'WIN_SRC', child_raw: r'c:\repo\src'.bytes() })
}

fn native_matcher_scope() {
	prefixes := [
		native_path_fixture(PathProbe{ key: 'WIN_SRC', raw: r'C:\repo\src'.bytes(), absolute: true, ancestors: ['WIN_REPO'] }),
		native_path_fixture(PathProbe{ key: 'WIN_SRC', raw: 'c:/repo/src'.bytes(), absolute: true, ancestors: ['WIN_REPO'] }),
	]
	matcher := new_path_inclusion_matcher(arc.new(SearchQuery{ backend: PathQuery{ sources: [
		'upper',
		'lower',
	], prefixes: prefixes }, include_ignored: true, filters_path: true, include_patterns: [
		'upper',
		'lower',
	] }))
	assert matcher.included.len == 1
	snapshot := WorktreeSnapshot{ resource: PathResource{}, abs_path: windows_root(), root_name: 'repo', path_style: .windows }
	settings := WorktreeSettings(PathSettings{})
	assert matcher.should_scan_gitignored_dir(&Entry{ path: 'src', kind: .unloaded_directory, ignored: true }, &snapshot, &settings)
	drop_owned(snapshot)
	drop_owned(matcher)
}

fn test_native_component_comparison_deduplicates_windows_drive_variants() {
	before := path_live
	path_joins = 0
	native_matcher_scope()
	assert path_joins == 1
	assert path_live == before
}

fn rejected_native_prefix(prefix PathHandle, expected_conversions int, expected_joins int) {
	path_joins = 0
	path_relative_conversions = 0
	matcher := new_path_inclusion_matcher(arc.new(SearchQuery{ backend: PathQuery{ sources: ['prefix'], prefixes: [prefix] }, include_ignored: true, filters_path: true, include_patterns: ['prefix'] }))
	snapshot := WorktreeSnapshot{ resource: PathResource{}, abs_path: windows_root(), root_name: 'repo', path_style: .windows }
	settings := WorktreeSettings(PathSettings{})
	assert !matcher.should_scan_gitignored_dir(&Entry{ path: 'src', kind: .unloaded_directory, ignored: true }, &snapshot, &settings)
	assert path_relative_conversions == expected_conversions
	assert path_joins == expected_joins
	drop_owned(snapshot)
	drop_owned(matcher)
}

fn test_native_rooted_and_verbatim_paths_use_adapter_classification_and_components() {
	before := path_live
	rejected_native_prefix(native_path_fixture(PathProbe{ key: 'ROOT_ONLY', raw: r'\repo\src'.bytes(), absolute: false }), 1, 0)
	// A slash inside a verbatim component is not normalized into a separator.
	rejected_native_prefix(native_path_fixture(PathProbe{ key: 'VERBATIM_LITERAL_SLASH', raw: r'\\?\c:\repo/src'.bytes(), absolute: true }), 0, 1)
	assert path_live == before
}

fn test_full_relative_paths_preserve_backslash_root_names_and_prune_parents() {
	before := path_live
	path_joins = 0
	matcher := new_path_inclusion_matcher(arc.new(SearchQuery{ backend: PathQuery{ excluded: r'root\/secret' }, include_ignored: true, filters_path: true, match_full_paths: true, exclude_patterns: ['exclude'] }))
	snapshot := WorktreeSnapshot{ resource: PathResource{}, abs_path: native_path_fixture(PathProbe{ key: 'UNIX_ROOT', raw: r'/repo/root\'.bytes(), absolute: true }), root_name: r'root\' }
	settings := WorktreeSettings(PathSettings{})
	assert !matcher.should_scan_gitignored_dir(&Entry{ path: 'secret/child', kind: .unloaded_directory, ignored: true }, &snapshot, &settings)
	assert matcher.should_scan_gitignored_dir(&Entry{ path: 'secretive', kind: .unloaded_directory, ignored: true }, &snapshot, &settings)
	assert path_joins == 0
	drop_owned(snapshot)
	drop_owned(matcher)
	assert path_live == before
}

struct PathReader {
mut:
	bytes    []u8
	position int
}

fn (mut reader PathReader) read_prefix(limit int) ![]u8 {
	end := if reader.position + limit < reader.bytes.len {
		reader.position + limit
	} else {
		reader.bytes.len
	}
	bytes := reader.bytes[reader.position..end].clone()
	reader.position = end
	return bytes
}

fn (mut reader PathReader) rewind() ! { reader.position = 0 }

struct PathOpenFuture {
mut:
	paths []PathHandle
	delay int = 1
}

fn (mut future PathOpenFuture) poll(wake &Waker) Poll[ReadFile] {
	if future.delay > 0 {
		future.delay--
		wake.wake()
		return pending[ReadFile]()
	}
	return ready(ReadFile{ backend: PathReader{ bytes: [u8(0)] } })
}

fn (mut future PathOpenFuture) cancel() { clear_owned(mut future.paths) }

struct PathFs {
	expected []u8
}

fn (filesystem &PathFs) open_sync(path PathHandle) Job[ReadFile] {
	assert path_probe_bytes(&path) == filesystem.expected
	return job[ReadFile](PathOpenFuture{ paths: [path] })
}

struct PathContent {}

fn (content &PathContent) analysis_bytes() int { return 4096 }

fn (content &PathContent) decode_byte_header(bytes &[]u8) ByteHeader {
	return ByteHeader{ binary: true }
}

struct PathWake {}

fn (wake &PathWake) wake() {}

struct PathLogger {
	expected []u8
}

fn (logger &PathLogger) error(message &string) { panic(*message) }

fn (logger &PathLogger) binary_skipped(path &PathHandle) {
	assert path_probe_bytes(path) == logger.expected
	path_binary_logs++
}

fn native_open_scope(cancel bool) arc.Weak[PathOwner] {
	// The root ends in a literal backslash and contains an invalid UTF-8 byte.
	// Native join preserves every original byte and inserts only the separator.
	root_bytes := [u8(`/`), `r`, 0xff, `\\`]
	joined_bytes := [u8(`/`), `r`, 0xff, `\\`, `/`, `f`]
	root := native_path_fixture(PathProbe{ key: 'RAW_ROOT', raw: root_bytes, absolute: true, child_name: 'f', child_key: 'RAW_FILE', child_raw: joined_bytes.clone() })
	query := arc.new(SearchQuery{ backend: PathQuery{} })
	entries := OpenEntries{}
	files := [filesystem(PathFs{ expected: joined_bytes.clone() }, PathContent{})]
	first_tx := closed_sender[MatchingEntry]()
	handler := RequestHandler{ query: query.get(), open_entries: &entries, filesystems: &files, first_tx: &first_tx }
	report := closed_sender[PathMatch]()
	mut task := handler.handle_find_first_match(MatchingEntry{ worktree_root: root, path: ProjectPath{ path: 'f' }, should_scan_tx: report }, query.clone()) or { panic(err) }
	weak := task.absolute_path.owner.downgrade()
	wake := waker(PathWake{})
	logger := Logger(PathLogger{ expected: joined_bytes })
	assert !task.poll(&logger, &wake)
	mut retained := weak.upgrade() or { panic('pending open lost native path owner') }
	retained.drop()
	if !cancel {
		assert task.poll(&logger, &wake)
	}
	drop_owned(task)
	return weak
}

fn test_native_open_keeps_non_utf8_backslash_path_through_binary_logging() {
	before := path_live
	path_binary_logs = 0
	weak := native_open_scope(false)
	assert weak.upgrade() == none
	assert path_binary_logs == 1
	assert path_live == before
}

fn test_cancelled_pending_open_releases_both_native_path_owners() {
	before := path_live
	path_binary_logs = 0
	weak := native_open_scope(true)
	assert weak.upgrade() == none
	assert path_binary_logs == 0
	assert path_live == before
}
