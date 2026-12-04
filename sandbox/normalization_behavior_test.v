// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership -enable-globals
module sandbox

__global normalization_duplicate_calls int

fn normalization_duplicate_fails(fd int) !NativeResource {
	normalization_duplicate_calls++
	return error('duplicating the captured fd is unavailable')
}

fn normalization_location(platform Platform, raw string, canonical string, inode u64) HostFilesystemLocation {
	return captured_location(CapturedLocation{
		platform:       platform
		raw_path:       raw
		canonical_path: canonical
		identity:       FileIdentity{ device: 91, inode: inode }
		duplicate:      normalization_duplicate_fails
	})
}

fn test_normalization_uses_captured_paths_without_duplicating_fds() {
	normalization_duplicate_calls = 0
	locations := [
		normalization_location(.linux, '/unrelated-first-name', '/approved', 1),
		normalization_location(.linux, '/unrelated-second-name', '/approved/child', 2),
	]
	result := normalize_host_filesystem_locations(locations)
	assert result.len == 1
	assert *result[0].canonical_path() == '/approved'
	assert *result[0].untrusted_raw_path() == '/unrelated-first-name'
	assert normalization_duplicate_calls == 0
}

fn test_normalization_evicts_children_in_place_and_keeps_unrelated_paths() {
	normalization_duplicate_calls = 0
	locations := [
		normalization_location(.linux, '/first-child', '/approved/one', 1),
		normalization_location(.linux, '/unrelated', '/approved-other', 2),
		normalization_location(.linux, '/second-child', '/approved/two', 3),
		normalization_location(.linux, '/parent', '/approved', 4),
		normalization_location(.linux, '/later-parent', '/approved', 5),
	]
	result := normalize_host_filesystem_locations(locations)
	assert result.len == 2
	assert *result[0].canonical_path() == '/approved-other'
	assert *result[1].canonical_path() == '/approved'
	assert *result[1].untrusted_raw_path() == '/parent'
	assert normalization_duplicate_calls == 0
}

fn test_normalization_uses_raw_components_only_without_captured_identity() {
	locations := [
		normalization_location(.unsupported, 'work/./nested//leaf', '/misleading/one', 1),
		normalization_location(.unsupported, 'work//nested', '/unrelated/two', 2),
		normalization_location(.unsupported, './work', '/unrelated/three', 3),
		normalization_location(.unsupported, 'work/../elsewhere', '/unrelated/four', 4),
	]
	result := normalize_host_filesystem_locations(locations)
	assert result.len == 3
	assert *result[0].untrusted_raw_path() == 'work//nested'
	assert *result[1].untrusted_raw_path() == './work'
	assert *result[2].untrusted_raw_path() == 'work/../elsewhere'
}
