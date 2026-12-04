// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership -enable-globals
module sandbox

__global (
	grant_test_events  []string
	grant_test_failure string
)

fn grant_test_create(path &string) !CreateDirectoryResult {
	grant_test_events << 'mkdir ${*path}'
	if *path == '/existing' {
		return .already_exists
	}
	if *path == grant_test_failure {
		return error('injected mkdir failure')
	}
	return .created
}

fn grant_test_remove(path &string) ! {
	grant_test_events << 'rmdir ${*path}'
}

fn grant_test_canonical(path &string) !string {
	grant_test_events << 'canonical ${*path}'
	return '/resolved/approved'
}

fn grant_test_missing_leaf(path &string) string {
	grant_test_events << 'missing-leaf ${*path}'
	return '/resolved/approved'
}

fn grant_test_create_all(path &string) ! {
	grant_test_events << 'mkdir-all ${*path}'
}

fn grant_test_components(path &string, platform Platform) ![]PathComponent {
	if *path == '/existing/a/b' {
		return [
			PathComponent{ path: '/', normal: false },
			PathComponent{ path: '/existing', normal: true },
			PathComponent{ path: '/existing/a', normal: true },
			PathComponent{ path: '/existing/a/b', normal: true },
		]
	}
	if *path == r'\\?\UNC\server\share\child' {
		assert platform == .windows
		return [
			PathComponent{ path: r'\\?\UNC\server\share', normal: false },
			PathComponent{ path: r'\\?\UNC\server\share\', normal: false },
			PathComponent{ path: r'\\?\UNC\server\share\child', normal: true },
		]
	}
	return error('test path components not supplied')
}

fn grant_test_host() NativeHost {
	return NativeHost{
		path_components:           grant_test_components
		create_dir:                grant_test_create
		remove_dir:                grant_test_remove
		pinned_canonical_path:     grant_test_canonical
		canonicalize_missing_leaf: grant_test_missing_leaf
		create_dir_all:            grant_test_create_all
	}
}

fn test_verbatim_unc_prefix_components_are_not_created_as_directories() {
	grant_test_events = []string{}
	grant_test_failure = ''
	path := r'\\?\UNC\server\share\child'
	grant := prepare_write_dir(&path, .windows, grant_test_host()) or { panic(err) }
	assert grant_test_events == ['mkdir ${path}', 'canonical ${path}']
	grant.discard()
	assert grant_test_events == ['mkdir ${path}', 'canonical ${path}', 'rmdir ${path}']
}

fn test_eager_grant_discard_removes_only_created_components_deepest_first() {
	grant_test_events = []string{}
	grant_test_failure = ''
	path := '/existing/a/b'
	grant := prepare_write_dir(&path, .linux, grant_test_host()) or { panic(err) }
	assert *grant.canonical_path() == '/resolved/approved'
	assert *grant.untrusted_raw_path() == '/existing/a/b'
	grant.finalize() or { panic(err) }
	assert grant_test_events == [
		'mkdir /existing',
		'mkdir /existing/a',
		'mkdir /existing/a/b',
		'canonical /existing/a/b',
	]
	grant.discard()
	assert grant_test_events == [
		'mkdir /existing',
		'mkdir /existing/a',
		'mkdir /existing/a/b',
		'canonical /existing/a/b',
		'rmdir /existing/a/b',
		'rmdir /existing/a',
	]
}

fn test_failed_partial_grant_rolls_back_before_propagating_error() {
	grant_test_events = []string{}
	grant_test_failure = '/existing/a/b'
	path := '/existing/a/b'
	prepare_write_dir(&path, .linux, grant_test_host()) or {
		assert err.msg() == 'injected mkdir failure'
		assert grant_test_events == [
			'mkdir /existing',
			'mkdir /existing/a',
			'mkdir /existing/a/b',
			'rmdir /existing/a',
		]
		return
	}
	assert false
}

fn test_macos_grant_defers_creation_until_finalize() {
	grant_test_events = []string{}
	grant_test_failure = ''
	path := '/alias/not-created'
	grant := prepare_write_dir(&path, .macos, grant_test_host()) or { panic(err) }
	assert grant_test_events == ['missing-leaf /alias/not-created']
	grant.finalize() or { panic(err) }
	assert grant_test_events == ['missing-leaf /alias/not-created', 'mkdir-all /resolved/approved']
	grant.discard()
	assert grant_test_events.len == 2
}
