// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of crates/sandbox/src/util/host_filesystem_location.rs.
module hostfilesystemlocation

import modules.sandbox.canonicalpath
import modules.foundation.pathcore
import sync.arc

// Keep the captured native identity opaque. Explicit clones retain that same
// identity; no enforcement operation resolves the untrusted display string.
pub struct HostFilesystemLocation implements IClone, Drop {
	canonical                arc.Arc[canonicalpath.CanonicalPathBuf]
	untrusted_raw_path_value string
	within                   fn (&HostFilesystemLocation, &HostFilesystemLocation) bool = missing_location_is_within
}

// Owned display snapshots conservatively replace Rust's borrowed Display values.
// Neither snapshot carries the authority of the captured canonical identity.
pub struct DisplayPath implements IClone {
	text string
}

pub fn (path &DisplayPath) str() string { return rust_path_display(&path.text) }

pub struct HostFilesystemLocationDisplay {
pub:
	untrusted_raw_path DisplayPath
	canonical_path     DisplayPath
	is_redirected      bool
}

pub struct Services {
pub:
	canonical          canonicalpath.PlatformServices
	location_is_within fn (&HostFilesystemLocation, &HostFilesystemLocation) bool = missing_location_is_within
}

fn missing_location_is_within(_ &HostFilesystemLocation, _ &HostFilesystemLocation) bool {
	panic('sandbox location_is_within integration is not connected')
}

pub fn capture(raw &string) !HostFilesystemLocation {
	return capture_with_services(raw, &Services{})
}

pub fn capture_with_services(raw &string, services &Services) !HostFilesystemLocation {
	canonical := canonicalpath.resolve_with_services(raw, &services.canonical)!
	return HostFilesystemLocation{arc.new(canonical), raw.clone(), services.location_is_within}
}

pub fn reopen(raw &string, canonical &string) !HostFilesystemLocation {
	return reopen_with_services(raw, canonical, &Services{})
}

pub fn reopen_with_services(raw &string, canonical &string, services &Services) !HostFilesystemLocation {
	captured := canonicalpath.from_canonical_with_services(canonical.clone(), &services.canonical)!
	return HostFilesystemLocation{arc.new(captured), raw.clone(), services.location_is_within}
}

pub fn (location &HostFilesystemLocation) clone() HostFilesystemLocation {
	return HostFilesystemLocation{location.canonical.clone(), location.untrusted_raw_path_value.clone(), location.within}
}

pub fn (mut location HostFilesystemLocation) drop() {
	location.canonical.drop()
	unsafe { location.untrusted_raw_path_value.free() }
}

pub fn (location &HostFilesystemLocation) untrusted_path_display() DisplayPath {
	return DisplayPath{location.untrusted_raw_path_value.clone()}
}

pub fn (location &HostFilesystemLocation) display() HostFilesystemLocationDisplay {
	return HostFilesystemLocationDisplay{
		untrusted_raw_path: location.untrusted_path_display()
		canonical_path:     DisplayPath{location.canonical_or_raw_path()}
		is_redirected:      location.is_redirected()
	}
}

pub fn (location &HostFilesystemLocation) is_within(ancestor &HostFilesystemLocation) bool {
	return location.within(location, ancestor)
}

fn (location &HostFilesystemLocation) canonical_or_raw_path() string {
	return location.canonical.get().path()
}

fn lexically_normalized_absolute(path &string) ?string {
	style := pathcore.local()
	if !style.is_absolute(path) { return none }
	return style.normalize_lexically(path)
}

fn (location &HostFilesystemLocation) is_redirected() bool {
	$if linux || macos {
		normalized := lexically_normalized_absolute(&location.untrusted_raw_path_value) or { return false }
		return normalized != location.canonical_or_raw_path()
	} $else {
		return false
	}
}

// The platform-specific accessors return independently owned path snapshots.
// They never consult or resolve the current filesystem.
pub fn (location &HostFilesystemLocation) untrusted_raw_path() string {
	return location.untrusted_raw_path_value.clone()
}

pub fn (location &HostFilesystemLocation) macos_canonical_path() string {
	return location.canonical_or_raw_path()
}

pub fn (location &HostFilesystemLocation) linux_canonical_path() string {
	return location.canonical_or_raw_path()
}

pub fn (location &HostFilesystemLocation) windows_canonical_path() string {
	return location.canonical_or_raw_path()
}

// Retaining the canonical owner keeps the descriptor live without creating a
// second native descriptor. A raw fd is borrowed only while this view lives.
pub struct BorrowedFd implements Drop {
	owner arc.Arc[canonicalpath.CanonicalPathBuf]
}

pub fn (mut view BorrowedFd) drop() { view.owner.drop() }

pub fn (view &BorrowedFd) raw_fd() int { return view.owner.get().fd().raw_fd() }

pub fn (view &BorrowedFd) identity() ?canonicalpath.FileIdentity {
	return canonicalpath.linux_fd_identity(view.owner.get().fd())
}

pub fn (location &HostFilesystemLocation) linux_fd() BorrowedFd {
	return BorrowedFd{location.canonical.clone()}
}

pub fn (location &HostFilesystemLocation) linux_dup_fd() !canonicalpath.OwnedFd {
	return location.canonical.get().dup_fd()
}

struct LocationsOwner implements Drop {
mut:
	values []HostFilesystemLocation
}

fn (mut owner LocationsOwner) drop() {
	unsafe { owner.values.free() }
}

// Retained clones let the checker see each consumed input's destruction even
// while the normalization algorithm borrows its fields. No new identity is made.
pub fn normalize_host_filesystem_locations(locations []HostFilesystemLocation) []HostFilesystemLocation {
	mut owner := LocationsOwner{locations}
	defer { owner.drop() }
	return normalize_borrowed(&owner.values)
}

fn normalize_borrowed(locations &[]HostFilesystemLocation) []HostFilesystemLocation {
	style := pathcore.local()
	mut result := []HostFilesystemLocation{}
	for index in 0 .. locations.len {
		location := &(*locations)[index]
		path := location.canonical_or_raw_path()
		mut covered := false
		for kept in &result {
			ancestor := kept.canonical_or_raw_path()
			if style.starts_with(&path, &ancestor) {
				covered = true
				break
			}
		}
		if covered { continue }
		mut index_to_keep := 0
		for index_to_keep < result.len {
			kept_path := result[index_to_keep].canonical_or_raw_path()
			if style.starts_with(&kept_path, &path) {
				result.delete(index_to_keep)
			} else {
				index_to_keep++
			}
		}
		result << location.clone()
	}
	return result
}

pub fn (location &HostFilesystemLocation) str() string {
	// Only the display path is shown; the trusted identity stays opaque.
	path := rust_path_debug(&location.untrusted_raw_path_value)
	return 'HostFilesystemLocation { untrusted_raw_path: ${path}, .. }'
}

pub fn (location &HostFilesystemLocation) equals(other &HostFilesystemLocation) bool {
	return location.canonical.get().equals(other.canonical.get())
}
