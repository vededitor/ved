// vtest vflags: -ownership
module utilarchive

import sync.arc

#include <stdlib.h>

fn C.malloc(uint) voidptr
fn C.free(voidptr)

@[heap]
struct FixtureState {
mut:
	entries       []ZipEntry
	contents      [][]u8
	calls         []string
	paths         map[int]string
	written       map[string][]u8
	modes         []u32
	opens         int
	closes        int
	position      int
	fail_at       string
	canonical     bool
	backend_drops int
}

struct NativeToken {
	state &FixtureState
	id    int
	index int
}

fn release_native(handle voidptr) {
	unsafe {
		token := &NativeToken(handle)
		mut state := token.state
		state.closes++
		C.free(handle)
	}
}

fn fixture_resource(state &FixtureState, index int) Resource {
	unsafe {
		mut changed := state
		changed.opens++
		mut token := &NativeToken(C.malloc(uint(sizeof(NativeToken))))
		*token = NativeToken{ state: state, id: changed.opens, index: index }
		return native_resource(token, release_native)
	}
}

struct FixtureBackend implements Owned, Drop {
	state &FixtureState
}

fn (mut backend FixtureBackend) drop() {
	unsafe {
		mut state := backend.state
		state.backend_drops++
	}
}

fn (backend &FixtureBackend) record(name string) ! {
	unsafe {
		mut state := backend.state
		fail := state.fail_at == name
		state.calls << name
		if fail { return error('fixture failure') }
	}
}

fn (backend &FixtureBackend) canonicalize(path &string) !string {
	backend.record('canonicalize')!
	if !backend.state.canonical { return error('not yet created') }
	return '/canonical/${*path}'
}

fn (backend &FixtureBackend) create_temporary() !Resource {
	backend.record('temporary')!
	return fixture_resource(backend.state, -1)
}

fn (backend &FixtureBackend) copy_stream(input &Resource, output &Resource) ! {
	assert input.native_handle() != output.native_handle()
	backend.record('save_stream')!
}

fn (backend &FixtureBackend) open_seekable(input &Resource) !Resource {
	assert input.native_handle() != unsafe { nil }
	if 'save_stream' in backend.state.calls {
		assert backend.state.closes == 1
	}
	backend.record('open_seekable')!
	return fixture_resource(backend.state, -1)
}

fn (backend &FixtureBackend) open_stream(input &Resource) !Resource {
	assert input.native_handle() != unsafe { nil }
	backend.record('open_stream')!
	return fixture_resource(backend.state, -1)
}

fn (backend &FixtureBackend) entries(archive &Resource) ![]ZipEntry {
	assert archive.native_handle() != unsafe { nil }
	backend.record('entries')!
	return backend.state.entries.clone()
}

fn (backend &FixtureBackend) next_stream(archive &Resource) !StreamStep {
	assert archive.native_handle() != unsafe { nil }
	backend.record('next')!
	if backend.state.position >= backend.state.entries.len { return StreamStep{ done: true } }
	return StreamStep{ entry: backend.state.entries[backend.state.position].clone() }
}

fn (backend &FixtureBackend) skip_stream(archive &Resource) ! {
	assert archive.native_handle() != unsafe { nil }
	backend.record('skip')!
	unsafe {
		mut state := backend.state
		state.position++
	}
}

fn (backend &FixtureBackend) create_directory(path &string) ! {
	backend.record('mkdir:${*path}')!
	backend.record('mkdir')!
}

fn (backend &FixtureBackend) create_file(path &string) !Resource {
	backend.record('create_file')!
	resource := fixture_resource(backend.state, -1)
	unsafe {
		mut state := backend.state
		token := &NativeToken(resource.native_handle())
		state.paths[token.id] = path.clone()
	}
	return resource
}

fn (backend &FixtureBackend) entry_reader(archive &Resource, index int) !Resource {
	assert archive.native_handle() != unsafe { nil }
	backend.record('entry_reader')!
	return fixture_resource(backend.state, index)
}

fn (backend &FixtureBackend) copy_entry(input &Resource, output &Resource) ! {
	backend.record('copy_entry')!
	unsafe {
		reader := &NativeToken(input.native_handle())
		file := &NativeToken(output.native_handle())
		mut state := backend.state
		state.written[state.paths[file.id]] = state.contents[reader.index].clone()
	}
}

fn (backend &FixtureBackend) copy_stream_entry(archive &Resource, output &Resource) ! {
	assert archive.native_handle() != unsafe { nil }
	backend.record('copy_stream_entry')!
	unsafe {
		file := &NativeToken(output.native_handle())
		mut state := backend.state
		state.written[state.paths[file.id]] = state.contents[state.position].clone()
	}
}

fn (backend &FixtureBackend) set_permissions(file &Resource, mode u32) ! {
	assert file.native_handle() != unsafe { nil }
	backend.record('permissions')!
	unsafe {
		mut state := backend.state
		state.modes << mode
	}
}

fn test_path_validation_matches_unix_and_windows_components() {
	for path in ['', '.', './a', 'a//b', 'a/./b', 'foo你好/bar'] {
		assert archive_path_is_normal(&path, .unix)
		assert archive_path_is_normal(&path, .windows)
	}
	for path in ['../a', 'a/../b', '/a', '///root'] {
		assert !archive_path_is_normal(&path, .unix)
		assert !archive_path_is_normal(&path, .windows)
	}
	for path in ['C:relative', 'C:\\absolute', '\\root', '\\\\server\\share', '\\\\?\\C:\\file',
		'a\\..\\b'] {
		assert archive_path_is_normal(&path, .unix)
		assert !archive_path_is_normal(&path, .windows)
	}
	for path in ['a..b', '..hidden', 'dir/..file', 'foo:bar'] {
		assert archive_path_is_normal(&path, .windows)
	}
}

fn test_unix_stream_uses_temporary_seekable_storage_and_permissions() {
	state := FixtureState{
		entries:  [ZipEntry{ name: '../evil' }, ZipEntry{ name: 'dir', directory: true },
			ZipEntry{ name: 'dir/run', permissions: u16(0o755) },
			ZipEntry{ name: 'zero', permissions: u16(0) }, ZipEntry{ name: 'none' }]
		contents: [
			[],
			[],
			[u8(0), 255, 1],
			[u8(2)],
			[u8(3)],
		]
	}
	services := new_services(FixtureBackend{ state: &state })
	input := fixture_resource(&state, -1)
	destination := 'out'
	task := extract_zip(&destination, input, &services, .unix)
	run(task) or { panic(err) }
	assert state.opens == state.closes
	assert state.calls[..3] == ['temporary', 'save_stream', 'open_seekable']
	assert state.written['out/dir/run'] == [u8(0), 255, 1]
	assert state.written.len == 3
	assert state.modes == [u32(0o755)]
	assert 'open_stream' !in state.calls
	assert 'mkdir:out/dir' in state.calls
}

fn test_seekable_skips_temporary_file_and_canonicalizes_destination() {
	state := FixtureState{
		canonical: true
		entries:   [ZipEntry{ name: 'data' }]
		contents:  [[
			u8(4),
			5,
		]]
	}
	services := new_services(FixtureBackend{ state: &state })
	destination := 'out'
	task := extract_seekable_zip(&destination, fixture_resource(&state, -1), &services)
	run(task) or { panic(err) }
	assert state.opens == state.closes
	assert 'temporary' !in state.calls
	assert state.written['/canonical/out/data'] == [u8(4), 5]
}

fn test_windows_skips_every_entry_and_does_not_copy_permissions() {
	state := FixtureState{
		entries:  [ZipEntry{ name: '..\\evil' }, ZipEntry{ name: 'folder', directory: true },
			ZipEntry{ name: 'folder/file', permissions: u16(0o777) }]
		contents: [[], [], [
			u8(9),
			0,
		]]
	}
	services := new_services(FixtureBackend{ state: &state })
	destination := 'out'
	task := extract_zip(&destination, fixture_resource(&state, -1), &services, .windows)
	run(task) or { panic(err) }
	assert state.opens == state.closes
	assert state.position == 3
	assert state.calls.filter(it == 'skip').len == 3
	assert state.written['out\\folder/file'] == [u8(9), 0]
	assert state.modes.len == 0
	assert 'temporary' !in state.calls
	assert 'open_seekable' !in state.calls
}

fn drop_unstarted_task(state &FixtureState) {
	services := new_services(FixtureBackend{ state: state })
	destination := 'out'
	task := extract_zip(&destination, fixture_resource(state, -1), &services, .unix)
	_ = &task
}

fn test_dropping_unstarted_task_releases_reader_without_io() {
	state := FixtureState{}
	drop_unstarted_task(&state)
	assert state.opens == 1
	assert state.closes == 1
	assert state.calls.len == 0
}

fn test_unix_error_paths_release_every_acquired_native_handle() {
	for operation in ['temporary', 'save_stream', 'open_seekable', 'entries', 'mkdir', 'create_file',
		'entry_reader', 'copy_entry', 'permissions'] {
		state := FixtureState{ fail_at: operation.clone(), entries: [ZipEntry{ name: 'file', permissions: u16(0o700) }], contents: [[u8(1)]] }
		services := new_services(FixtureBackend{ state: &state })
		destination := 'out'
		task := extract_zip(&destination, fixture_resource(&state, -1), &services, .unix)
		run(task) or {
			assert err.msg().contains('fixture failure')
			assert state.opens == state.closes
			continue
		}
		assert false
	}
}

fn test_windows_error_paths_release_every_native_handle() {
	for operation in ['open_stream', 'next', 'mkdir', 'create_file', 'copy_stream_entry', 'skip'] {
		state := FixtureState{ fail_at: operation.clone(), entries: [ZipEntry{ name: 'file' }], contents: [[u8(1)]] }
		services := new_services(FixtureBackend{ state: &state })
		destination := 'out'
		task := extract_zip(&destination, fixture_resource(&state, -1), &services, .windows)
		run(task) or {
			assert err.msg().contains('fixture failure')
			assert state.opens == state.closes
			continue
		}
		assert false
	}
}

fn test_filename_and_metadata_errors_get_source_context() {
	for metadata in [false, true] {
		entry := if metadata {
			ZipEntry{ name: 'file', metadata_error: 'bad metadata' }
		} else {
			ZipEntry{ name: 'file', filename_error: 'invalid UTF-8' }
		}
		state := FixtureState{ entries: [entry], contents: [[]] }
		services := new_services(FixtureBackend{ state: &state })
		destination := 'out'
		task := extract_seekable_zip(&destination, fixture_resource(&state, -1), &services)
		run(task) or {
			assert err.msg().starts_with(if metadata {
				'reading zip entry metadata for path "out/file"'
			} else {
				'reading zip entry file name'
			})
			assert state.opens == state.closes
			continue
		}
		assert false
	}
}

fn test_parent_uses_normalized_components() {
	for path in ['/out/file/', '/out/file/.', '/out/file/././'] {
		assert parent_path(&path, .unix) or { panic('expected parent') } == '/out'
	}
	for path in ['file/', 'file/.', 'file', '.'] {
		assert parent_path(&path, .unix) or { panic('expected parent') } == ''
	}
	for path in ['./file/', './file/.'] {
		assert parent_path(&path, .unix) or { panic('expected parent') } == '.'
	}
	for path in ['', '/', '///', '/./'] {
		assert parent_path(&path, .unix) == none
	}
	for path in ['C:\\out\\file\\', 'C:\\out\\file\\.'] {
		assert parent_path(&path, .windows) or { panic('expected parent') } == 'C:\\out'
	}
	drive_relative := 'C:file/'
	assert parent_path(&drive_relative, .windows) or { panic('expected parent') } == 'C:'
	drive_root_file := 'C:\\file\\.'
	assert parent_path(&drive_root_file, .windows) or { panic('expected parent') } == 'C:\\'
}

fn test_extraction_uses_normalized_parent_for_trailing_separator_or_dot() {
	for filename in ['file/', 'file/.'] {
		state := FixtureState{ entries: [ZipEntry{ name: filename.clone() }], contents: [[u8(1)]] }
		services := new_services(FixtureBackend{ state: &state })
		destination := '/out'
		task := extract_seekable_zip(&destination, fixture_resource(&state, -1), &services)
		run(task) or { panic(err) }
		assert 'mkdir:/out' in state.calls
		assert 'mkdir:/out/file' !in state.calls
		assert state.opens == state.closes
	}
}

fn test_future_owns_independent_destination_copy() {
	state := FixtureState{ entries: [ZipEntry{ name: 'file' }], contents: [[u8(1)]] }
	services := new_services(FixtureBackend{ state: &state })
	mut destination := 'out'.to_owned()
	task := extract_seekable_zip(&destination, fixture_resource(&state, -1), &services)
	destination = 'changed'.to_owned()
	run(task) or { panic(err) }
	assert state.written['out/file'] == [u8(1)]
	assert 'changed/file' !in state.written
	assert destination == 'changed'
	assert state.opens == state.closes
}

fn test_windows_bare_disk_prefix_remains_drive_relative() {
	state := FixtureState{ entries: [ZipEntry{ name: 'file' }], contents: [[u8(2)]] }
	services := new_services(FixtureBackend{ state: &state })
	destination := 'C:'
	task := extract_zip(&destination, fixture_resource(&state, -1), &services, .windows)
	run(task) or { panic(err) }
	assert state.written['C:file'] == [u8(2)]
	assert 'C:\\file' !in state.written
	assert 'mkdir:C:' in state.calls
	assert state.opens == state.closes
}

fn backend_is_alive(weak &arc.Weak[ArchiveServices]) bool {
	if mut strong := weak.upgrade() {
		strong.drop()
		return true
	}
	return false
}

fn make_scoped_task(state &FixtureState) (ExtractionTask, arc.Weak[ArchiveServices]) {
	services := new_services(FixtureBackend{ state: state })
	weak := services.downgrade()
	destination := 'out'.to_owned()
	task := extract_seekable_zip(&destination, fixture_resource(state, -1), &services)
	assert services.strong_count() == 2
	return task, weak
}

fn test_task_retains_backend_after_original_owner_scope_and_releases_it() {
	state := FixtureState{ entries: [ZipEntry{ name: 'file' }], contents: [[u8(7)]] }
	task, weak := make_scoped_task(&state)
	assert backend_is_alive(&weak)
	assert state.backend_drops == 0
	run(task) or { panic(err) }
	assert !backend_is_alive(&weak)
	assert state.backend_drops == 1
	assert state.opens == state.closes
	assert state.written['out/file'] == [u8(7)]
}

fn cancel_scoped_task(state &FixtureState) arc.Weak[ArchiveServices] {
	task, weak := make_scoped_task(state)
	_ = &task
	return weak
}

fn test_cancelled_pending_task_releases_last_backend_owner() {
	state := FixtureState{}
	weak := cancel_scoped_task(&state)
	assert !backend_is_alive(&weak)
	assert state.backend_drops == 1
	assert state.opens == 1 && state.closes == 1
	assert state.calls.len == 0
}

fn test_replacing_caller_service_arc_keeps_captured_backend() {
	original := FixtureState{ entries: [ZipEntry{ name: 'file' }], contents: [[u8(8)]] }
	replacement := FixtureState{}
	mut services := new_services(FixtureBackend{ state: &original })
	weak := services.downgrade()
	destination := 'out'
	task := extract_seekable_zip(&destination, fixture_resource(&original, -1), &services)
	services = new_services(FixtureBackend{ state: &replacement })
	assert backend_is_alive(&weak)
	run(task) or { panic(err) }
	assert !backend_is_alive(&weak)
	assert original.backend_drops == 1
	assert original.written['out/file'] == [u8(8)]
	assert replacement.calls.len == 0
}
