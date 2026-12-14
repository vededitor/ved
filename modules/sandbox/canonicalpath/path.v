module canonicalpath

import os
import sync.arc

#include "@VMODROOT/modules/sandbox/canonicalpath/native.h"

fn C.zed_canonical_errno() int
fn C.zed_canonical_open(&char, int) int
fn C.zed_canonical_identity(int, &u64, &u64, &int) int
fn C.zed_canonical_duplicate(int) int
fn C.zed_canonical_close(int)
fn C.zed_canonical_descriptor_flags(int) int

pub struct OwnedFd implements Drop {
mut:
	value int = -1
}

fn (mut descriptor OwnedFd) drop() {
	if descriptor.value >= 0 {
		C.zed_canonical_close(descriptor.value)
		descriptor.value = -1
	}
}

pub fn (descriptor &OwnedFd) raw_fd() int { return descriptor.value }

pub struct FileIdentity {
pub:
	device u64
	inode  u64
}

// The descriptor is the object identity. Cloning shares that exact descriptor,
// while dup_fd creates an independently owned descriptor of the same inode.
pub struct CanonicalPathBuf implements IClone {
	path_value string
	descriptor arc.Arc[OwnedFd]
}

pub fn (path &CanonicalPathBuf) clone() CanonicalPathBuf {
	return CanonicalPathBuf{ path_value: path.path_value.clone(), descriptor: path.descriptor.clone() }
}

pub fn require_absolute(path &string) ! {
	if !path.starts_with('/') {
		return error_with_code('sandbox grant path ${*path} is not absolute', 22)
	}
}

// Preserve the source's drive-prefix check exactly (including drive-relative
// C: forms); it intentionally does not implement an additional policy here.
pub fn require_windows_grant_shape(path &string) ! {
	text := path.trim_string_left('\\\\?\\')
	if text.len < 2 || !text[0].is_letter() || text[1] != `:` {
		return error_with_code('sandbox grant path ${*path} is not a Windows drive path (`C:\\...`)', 22)
	}
}

fn open_path(path &string, nofollow bool) !OwnedFd {
	if path.contains('\x00') { return error_with_code('path contains a NUL byte', 22) }
	value := C.zed_canonical_open(path.str, int(nofollow))
	if value < 0 {
		code := C.zed_canonical_errno()
		return error_with_code('cannot open canonical path ${*path}', code)
	}
	return OwnedFd{ value: value }
}

fn descriptor_path(fd &OwnedFd) !string {
	$if linux {
		return os.readlink('/proc/self/fd/${fd.value}')
	} $else {
		return error('O_PATH descriptors are only available on Linux')
	}
}

// Typed placeholders for sibling path-normalization functions on other OSes.
// Linux uses the real native O_PATH operations directly, without an adapter.
pub struct PlatformServices {
pub:
	canonicalize_allowing_missing_leaf fn (&string) !string = missing_macos_canonicalize
	windows_canonicalize               fn (&string) !string = missing_windows_canonicalize
}

fn missing_macos_canonicalize(_ &string) !string {
	return error('macOS canonicalize_allowing_missing_leaf adapter is not connected')
}

fn missing_windows_canonicalize(_ &string) !string {
	return error('Windows dunce::canonicalize adapter is not connected')
}

pub fn resolve(path &string) !CanonicalPathBuf {
	return resolve_with_services(path, &PlatformServices{})
}

pub fn resolve_with_services(path &string, services &PlatformServices) !CanonicalPathBuf {
	$if linux {
		require_absolute(path)!
		fd := open_path(path, false)!
		resolved := descriptor_path(&fd)!
		return CanonicalPathBuf{ path_value: resolved, descriptor: arc.new(fd) }
	} $else $if macos {
		require_absolute(path)!
		resolved := services.canonicalize_allowing_missing_leaf(path)!
		return CanonicalPathBuf{ path_value: resolved, descriptor: arc.new(OwnedFd{}) }
	} $else $if windows {
		require_windows_grant_shape(path)!
		resolved := services.windows_canonicalize(path)!
		require_windows_grant_shape(&resolved)!
		return CanonicalPathBuf{ path_value: resolved, descriptor: arc.new(OwnedFd{}) }
	} $else {
		return CanonicalPathBuf{ path_value: path.clone(), descriptor: arc.new(OwnedFd{}) }
	}
}

pub fn from_canonical(path string) !CanonicalPathBuf {
	return from_canonical_with_services(path, &PlatformServices{})
}

pub fn from_canonical_with_services(path string, services &PlatformServices) !CanonicalPathBuf {
	$if linux {
		require_absolute(&path)!
		fd := open_path(&path, true)!
		mut device := u64(0)
		mut inode := u64(0)
		mut is_link := 0
		if C.zed_canonical_identity(fd.value, &device, &inode, &is_link) != 0 {
			code := C.zed_canonical_errno()
			return error_with_code('cannot stat canonical path ${path}', code)
		}
		if is_link != 0 {
			return error_with_code('sandbox write grant ${path} is a symlink, not a directory', 13)
		}
		current := descriptor_path(&fd)!
		if current != path {
			return error_with_code('sandbox write grant ${path} was redirected to ${current}', 13)
		}
		return CanonicalPathBuf{ path_value: path, descriptor: arc.new(fd) }
	} $else $if macos {
		require_absolute(&path)!
		return CanonicalPathBuf{ path_value: path, descriptor: arc.new(OwnedFd{}) }
	} $else $if windows {
		require_windows_grant_shape(&path)!
		current := services.windows_canonicalize(&path)!
		if current != path {
			return error_with_code('sandbox write grant ${path} was redirected to ${current}', 13)
		}
		return CanonicalPathBuf{ path_value: path, descriptor: arc.new(OwnedFd{}) }
	} $else {
		return CanonicalPathBuf{ path_value: path, descriptor: arc.new(OwnedFd{}) }
	}
}

// The returned string is independent storage: current V does not enforce all
// escaped string-reference fields, so a retained path view must own its bytes.
pub fn (path &CanonicalPathBuf) path() string { return path.path_value.clone() }

pub fn (path CanonicalPathBuf) into_path() string {
	result := path.path_value
	release_descriptor(path.descriptor)
	return result
}

// Explicitly transfer the remaining field so consuming only the string cannot
// bypass Arc destruction after a partial aggregate move in the current compiler.
fn release_descriptor(owner arc.Arc[OwnedFd]) {
	assert owner.strong_count() > 0
}

// Borrowing the Arc payload preserves its real Drop-backed lifetime.
pub fn (path &'a CanonicalPathBuf) fd['a]() &'a OwnedFd { return path.descriptor.get() }

pub fn (path &CanonicalPathBuf) dup_fd() !OwnedFd {
	$if linux {
		value := C.zed_canonical_duplicate(path.descriptor.get().value)
		if value < 0 {
			code := C.zed_canonical_errno()
			return error_with_code('cannot duplicate O_PATH descriptor', code)
		}
		return OwnedFd{ value: value }
	} $else {
		return error('O_PATH descriptors are only available on Linux')
	}
}

pub fn linux_fd_identity(fd &OwnedFd) ?FileIdentity {
	mut device := u64(0)
	mut inode := u64(0)
	mut is_link := 0
	if C.zed_canonical_identity(fd.value, &device, &inode, &is_link) != 0 { return none }
	return FileIdentity{ device: device, inode: inode }
}

pub fn (path &CanonicalPathBuf) equals(other &CanonicalPathBuf) bool {
	$if linux {
		left := linux_fd_identity(path.fd()) or {
			eprintln('failed to fstat an O_PATH descriptor while comparing sandbox locations')
			return false
		}
		right := linux_fd_identity(other.fd()) or {
			eprintln('failed to fstat an O_PATH descriptor while comparing sandbox locations')
			return false
		}
		return left == right
	} $else {
		return path.path_value == other.path_value
	}
}
