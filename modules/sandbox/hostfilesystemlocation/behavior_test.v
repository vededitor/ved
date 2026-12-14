// vtest vflags: -ownership
module hostfilesystemlocation

import os
import modules.foundation.pathcore
import modules.sandbox.canonicalpath

fn directory(label &string) string {
	path := os.join_path(os.temp_dir(), 'host-location-${os.getpid()}-${*label}')
	os.mkdir_all(path) or { panic(err) }
	return os.real_path(path)
}

fn test_capture_reopen_and_display_provenance() {
	$if linux {
		label := 'display'
		root := directory(&label)
		defer { os.rmdir_all(root) or {} }
		target := os.join_path(root, 'real')
		link := os.join_path(root, 'alias')
		os.mkdir(target) or { panic(err) }
		os.symlink(target, link) or { panic(err) }
		location := capture(&link) or { panic(err) }
		disclosure := location.display()
		assert disclosure.untrusted_raw_path.str() == link
		assert disclosure.canonical_path.str() == target
		assert disclosure.is_redirected
		assert location.untrusted_path_display().str() == link
		assert location.str().contains(link) && !location.str().contains('canonical')
		canonical := location.linux_canonical_path()
		rebuilt := reopen(&link, &canonical) or { panic(err) }
		assert rebuilt.equals(&location)
		plain := capture(&target) or { panic(err) }
		assert !plain.display().is_redirected && plain.equals(&location)
		dotted := '${root}/./real/../real//'
		lexical := capture(&dotted) or { panic(err) }
		assert !lexical.display().is_redirected
		untrusted := 'a relative display-only name'
		relative := reopen(&untrusted, &canonical) or { panic(err) }
		assert relative.untrusted_path_display().str() == untrusted
		assert !relative.display().is_redirected
		assert relative.equals(&location)
	}
}

fn test_reopen_verifies_canonical_instead_of_raw() {
	$if linux {
		label := 'verification'
		root := directory(&label)
		defer { os.rmdir_all(root) or {} }
		target := os.join_path(root, 'real')
		link := os.join_path(root, 'alias')
		os.mkdir(target) or { panic(err) }
		os.symlink(target, link) or { panic(err) }
		raw := '/display/not/used'
		verified := reopen(&raw, &target) or { panic(err) }
		assert verified.linux_canonical_path() == target
		if _ := reopen(&raw, &link) {
			assert false
		} else {
			assert err.code() == 13
		}
		for invalid in ['', 'relative', '/bad\x00path'] {
			if _ := capture(&invalid) {
				assert false
			}
		}
	}
}

fn test_captured_identity_and_paths_survive_rename() {
	$if linux {
		label := 'identity'
		root := directory(&label)
		defer { os.rmdir_all(root) or {} }
		path := os.join_path(root, 'entry')
		moved := os.join_path(root, 'moved')
		os.mkdir(path) or { panic(err) }
		captured := capture(&path) or { panic(err) }
		copy := captured.clone()
		os.rename(path, moved) or { panic(err) }
		os.mkdir(path) or { panic(err) }
		replacement := capture(&path) or { panic(err) }
		assert captured.equals(&copy) && !captured.equals(&replacement)
		assert captured.linux_canonical_path() == path
		assert captured.macos_canonical_path() == path
		assert captured.windows_canonical_path() == path
		assert captured.untrusted_raw_path() == path
	}
}

fn retained_fd_after_location(path &string) BorrowedFd {
	location := capture(path) or { panic(err) }
	return location.linux_fd()
}

fn released_fd(path &string) int {
	location := capture(path) or { panic(err) }
	view := location.linux_fd()
	return view.raw_fd()
}

fn dropped_duplicate(path &string) int {
	location := capture(path) or { panic(err) }
	duplicate := location.linux_dup_fd() or { panic(err) }
	return duplicate.raw_fd()
}

fn test_retained_descriptor_and_independent_duplicate_cleanup() {
	$if linux {
		label := 'lifetime'
		root := directory(&label)
		defer { os.rmdir_all(root) or {} }
		mut borrowed := retained_fd_after_location(&root)
		fd := borrowed.raw_fd()
		assert os.exists('/proc/self/fd/${fd}')
		identity := borrowed.identity() or { panic('identity') }
		assert identity.inode != 0
		borrowed.drop()
		assert !os.exists('/proc/self/fd/${fd}')
		closed := released_fd(&root)
		assert !os.exists('/proc/self/fd/${closed}')
		duplicate_closed := dropped_duplicate(&root)
		assert !os.exists('/proc/self/fd/${duplicate_closed}')
		mut owner := capture(&root) or { panic(err) }
		original_view := owner.linux_fd()
		duplicate := owner.linux_dup_fd() or { panic(err) }
		assert duplicate.raw_fd() != original_view.raw_fd()
		assert (canonicalpath.linux_fd_identity(&duplicate) or { panic('duplicate') }) == (original_view.identity() or { panic('original') })
		owner.drop()
		assert os.exists('/proc/self/fd/${duplicate.raw_fd()}')
	}
}

fn verify_cover(inputs &[]HostFilesystemLocation, result &[]HostFilesystemLocation) {
	assert result.len == 3
	for i, kept in result {
		mut found := false
		for input in inputs { if kept.equals(input) { found = true } }
		assert found
		path := kept.linux_canonical_path()
		for j, other in result {
			if i != j {
				ancestor := other.linux_canonical_path()
				assert !pathcore.local().starts_with(&path, &ancestor)
			}
		}
	}
	for input in inputs {
		path := input.linux_canonical_path()
		mut covered := false
		for kept in result {
			ancestor := kept.linux_canonical_path()
			if pathcore.local().starts_with(&path, &ancestor) { covered = true }
		}
		assert covered
	}
}

fn verify_rotations(inputs &[]HostFilesystemLocation) {
	for rotation in 0 .. inputs.len {
		mut consumed := []HostFilesystemLocation{}
		for offset in 0 .. inputs.len {
			consumed << (*inputs)[(rotation + offset) % inputs.len].clone()
		}
		mut result := LocationsOwner{normalize_host_filesystem_locations(consumed)}
		defer { result.drop() }
		verify_cover(inputs, &result.values)
		mut copied := []HostFilesystemLocation{}
		for kept in &result.values { copied << kept.clone() }
		mut again := LocationsOwner{normalize_host_filesystem_locations(copied)}
		defer { again.drop() }
		assert again.values.len == result.values.len
		for i, kept in &again.values {
			assert kept.equals(&result.values[i])
		}
	}
}

fn test_normalize_preserves_subset_cover_order_and_components() {
	$if linux {
		label := 'normalize'
		root := directory(&label)
		defer { os.rmdir_all(root) or {} }
		names := ['a/b', 'a/c', 'ab', 'a', 'z', 'a/b']
		mut inputs := LocationsOwner{}
		defer { inputs.drop() }
		for name in names {
			path := os.join_path(root, name)
			os.mkdir_all(path) or { panic(err) }
			inputs.values << capture(&path) or { panic(err) }
		}
		verify_rotations(&inputs.values)
		mut original_order := []HostFilesystemLocation{}
		for input in &inputs.values { original_order << input.clone() }
		mut ordered := LocationsOwner{normalize_host_filesystem_locations(original_order)}
		defer { ordered.drop() }
		assert ordered.values[0].linux_canonical_path() == os.join_path(root, 'ab')
		assert ordered.values[1].linux_canonical_path() == os.join_path(root, 'a')
		assert ordered.values[2].linux_canonical_path() == os.join_path(root, 'z')
	}
}

fn test_normalize_releases_covered_and_evicted_owners() {
	$if linux {
		label := 'released'
		root := directory(&label)
		defer { os.rmdir_all(root) or {} }
		child_path := os.join_path(root, 'child')
		os.mkdir(child_path) or { panic(err) }
		child := capture(&child_path) or { panic(err) }
		child_weak := child.canonical.downgrade()
		mut child_view := child.linux_fd()
		child_fd := child_view.raw_fd()
		child_view.drop()
		parent := capture(&root) or { panic(err) }
		parent_weak := parent.canonical.downgrade()
		mut result := LocationsOwner{normalize_host_filesystem_locations([child, parent])}
		assert result.values.len == 1
		assert child_weak.upgrade() == none
		assert !os.exists('/proc/self/fd/${child_fd}')
		result.drop()
		assert parent_weak.upgrade() == none
	}
}

fn test_normalize_releases_already_covered_owner() {
	$if linux {
		label := 'covered'
		root := directory(&label)
		defer { os.rmdir_all(root) or {} }
		child_path := os.join_path(root, 'child')
		os.mkdir(child_path) or { panic(err) }
		parent_first := capture(&root) or { panic(err) }
		covered := capture(&child_path) or { panic(err) }
		covered_weak := covered.canonical.downgrade()
		result := normalize_host_filesystem_locations([parent_first, covered])
		assert result.len == 1 && covered_weak.upgrade() == none
	}
}

fn identity_overlap(location &HostFilesystemLocation, ancestor &HostFilesystemLocation) bool {
	return location.equals(ancestor)
}

fn test_sibling_overlap_adapter_receives_captured_locations() {
	$if linux {
		label := 'adapter'
		root := directory(&label)
		defer { os.rmdir_all(root) or {} }
		services := Services{ location_is_within: identity_overlap }
		first := capture_with_services(&root, &services) or { panic(err) }
		second := reopen_with_services(&root, &root, &services) or { panic(err) }
		assert first.is_within(&second)
	}
}
