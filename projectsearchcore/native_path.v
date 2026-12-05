// SPDX-License-Identifier: GPL-3.0-or-later
module projectsearchcore

import sync.arc

// Imported std::Path/PathBuf operations preserve native OS path components,
// including Unix non-UTF-8 bytes and Windows drive, UNC, and verbatim prefixes.
// Relative strings at this boundary are validated, canonical RelPath values;
// their push, starts_with, and pop operations belong to the imported RelPath.
// No display string is used to reconstruct or compare a native path owner.
pub interface NativePath {
	is_absolute() bool
	join(relative &string) PathHandle
	starts_with(prefix &PathHandle) bool
	to_relative(style PathStyle) ?string
	compare(other &PathHandle) int
	relative_join(root &string, path &string) string
	relative_starts_with(path &string, prefix &string) bool
	relative_parent(path &string) ?string
}

pub struct PathOwner implements Drop {
mut:
	native []NativePath
}

@[markused]
fn (mut owner PathOwner) drop() {
	for owner.native.len > 0 { drop_owned(owner.native.pop()) }
	unsafe { owner.native.free() }
}

// Clones retain the same native PathBuf/Arc<Path> owner; borrowing the payload
// never outlives this handle. File-open futures consume their own strong owner.
pub struct PathHandle implements Owned, IClone, Drop {
	owner arc.Arc[PathOwner] @[required]
}

pub fn path_handle(native NativePath) PathHandle {
	return PathHandle{ owner: arc.new(PathOwner{ native: [native] }) }
}

pub fn (path &PathHandle) clone() PathHandle { return PathHandle{ owner: path.owner.clone() } }

pub fn (path &'a PathHandle) native['a]() &'a NativePath { return &path.owner.get().native[0] }

pub fn (path &PathHandle) is_absolute() bool { return path.native().is_absolute() }

pub fn (path &PathHandle) join(relative &string) PathHandle { return path.native().join(relative) }

pub fn (path &PathHandle) starts_with(prefix &PathHandle) bool {
	return path.native().starts_with(prefix)
}

pub fn (path &PathHandle) to_relative(style PathStyle) ?string {
	return path.native().to_relative(style)
}

pub fn (path &PathHandle) compare(other &PathHandle) int { return path.native().compare(other) }

pub fn (path &PathHandle) relative_join(root &string, relative &string) string {
	return path.native().relative_join(root, relative)
}

pub fn (path &PathHandle) relative_starts_with(relative &string, prefix &string) bool {
	return path.native().relative_starts_with(relative, prefix)
}

pub fn (path &PathHandle) relative_parent(relative &string) ?string {
	return path.native().relative_parent(relative)
}

@[markused]
pub fn (mut path PathHandle) drop() { path.owner.drop() }
