// vtest vflags: -ownership
module canonicalpath

import os

fn fixture_directory(suffix &string) string {
	path := os.join_path(os.temp_dir(), 'canonicalpath-${os.getpid()}-${*suffix}')
	os.mkdir_all(path) or { panic(err) }
	return os.real_path(path)
}

fn test_constructors_reject_relative_and_nul_paths() {
	for input in ['relative/dir', '', './path'] {
		if _ := resolve(&input) {
			assert false
		}
		if _ := from_canonical(input.clone()) {
			assert false
		}
	}
	nul := '/tmp/a\x00b'
	if _ := resolve(&nul) {
		assert false
	}
}

fn test_windows_shape_keeps_original_drive_prefix_rule() {
	for input in ['C:\\projects', 'c:/projects', 'C:', '\\\\?\\C:\\projects'] {
		require_windows_grant_shape(&input) or { panic(err) }
	}
	for input in ['relative', '\\\\server\\share', '\\\\wsl.localhost\\Ubuntu', '/tmp/path', '1:\\bad'] {
		if _ := require_windows_grant_shape(&input) {
			assert false
		}
	}
}

fn test_resolve_and_claimed_canonical_path_identity() {
	$if linux {
		suffix := 'identity'
		directory := fixture_directory(&suffix)
		defer { os.rmdir_all(directory) or {} }
		resolved := resolve(&directory) or { panic(err) }
		claimed := from_canonical(directory.clone()) or { panic(err) }
		assert resolved.path() == directory
		assert resolved.equals(&claimed)
		identity := linux_fd_identity(resolved.fd()) or { panic('identity') }
		assert identity.inode != 0
		assert C.zed_canonical_descriptor_flags(resolved.fd().raw_fd()) & 1 == 1
	}
}

fn test_symlink_resolution_and_claimed_path_rejection() {
	$if linux {
		suffix := 'symlink'
		directory := fixture_directory(&suffix)
		defer { os.rmdir_all(directory) or {} }
		target := os.join_path(directory, 'target')
		link := os.join_path(directory, 'link')
		os.mkdir(target) or { panic(err) }
		os.symlink(target, link) or { panic(err) }
		resolved := resolve(&link) or { panic(err) }
		assert resolved.path() == target
		if _ := from_canonical(link.clone()) {
			assert false
		} else {
			assert err.code() == 13
		}
		child := os.join_path(target, 'child')
		os.mkdir(child) or { panic(err) }
		through_link := os.join_path(link, 'child')
		if _ := from_canonical(through_link) {
			assert false
		} else {
			assert err.code() == 13
		}
	}
}

fn clone_after_original_drops(path &string) CanonicalPathBuf {
	original := resolve(path) or { panic(err) }
	copy := original.clone()
	assert original.descriptor.strong_count() == 2
	return copy
}

fn duplicate_after_original_drops(path &string) OwnedFd {
	original := resolve(path) or { panic(err) }
	return original.dup_fd() or { panic(err) }
}

fn consumed_descriptor(path &string) int {
	original := resolve(path) or { panic(err) }
	fd := original.fd().raw_fd()
	value := original.into_path()
	assert value == *path
	return fd
}

fn dropped_duplicate(path &string) int {
	duplicate := duplicate_after_original_drops(path)
	return duplicate.raw_fd()
}

fn test_clones_duplicates_and_consumption_close_exactly_once() {
	$if linux {
		suffix := 'ownership'
		directory := fixture_directory(&suffix)
		defer { os.rmdir_all(directory) or {} }
		duplicate := duplicate_after_original_drops(&directory)
		copy := clone_after_original_drops(&directory)
		assert copy.descriptor.strong_count() == 1
		assert linux_fd_identity(copy.fd()) != none
		assert linux_fd_identity(&duplicate) == linux_fd_identity(copy.fd())
		assert C.zed_canonical_descriptor_flags(duplicate.raw_fd()) & 1 == 1
		fd := consumed_descriptor(&directory)
		assert C.zed_canonical_descriptor_flags(fd) == -1
		closed_duplicate := dropped_duplicate(&directory)
		assert C.zed_canonical_descriptor_flags(closed_duplicate) == -1
	}
}

fn test_same_path_text_can_name_different_pinned_objects() {
	$if linux {
		suffix := 'renamed'
		directory := fixture_directory(&suffix)
		defer { os.rmdir_all(directory) or {} }
		original_path := os.join_path(directory, 'original')
		moved_path := os.join_path(directory, 'moved')
		os.mkdir(original_path) or { panic(err) }
		original := resolve(&original_path) or { panic(err) }
		os.mv(original_path, moved_path) or { panic(err) }
		os.mkdir(original_path) or { panic(err) }
		replacement := resolve(&original_path) or { panic(err) }
		assert original.path() == replacement.path()
		assert !original.equals(&replacement)
		moved := resolve(&moved_path) or { panic(err) }
		assert original.equals(&moved)
	}
}
