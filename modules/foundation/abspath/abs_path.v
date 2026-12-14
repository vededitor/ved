// SPDX-License-Identifier: Apache-2.0
// Port of crates/path/src/abs_path.rs at 1ee5d079.
module abspath

import encoding.utf8
import os
import sync.arc
import modules.foundation.pathcore
import modules.foundation.relpath

// An absolute path on the user's local filesystem.
// Requires paths to be valid UTF-8.
pub struct AbsPath['a] {
    data &'a string
}

// An absolute path on the user's local filesystem.
pub struct AbsPathBuf implements IClone {
mut:
    data string
}

pub fn new_path['a](path &'a string) !AbsPath['a] {
    if !pathcore.local().is_absolute(path) {
        return error('Path is not absolute: ${*path}')
    }
    if !utf8.validate_str(*path) {
        return error('Path is not valid utf-8: ${*path}')
    }
    return new_unchecked(path)
}

fn new_unchecked['a](path &'a string) AbsPath['a] {
    // Rust uses a repr(transparent) cast around Path. V represents the
    // same borrowing relationship without reinterpreting a fat pointer.
    return AbsPath['a]{data: path}
}

pub fn (path &AbsPath['a]) to_abs_path_buf['a]() AbsPathBuf {
    return AbsPathBuf{data: path.data.clone()}
}

pub fn (path &AbsPath['a]) to_owned['a]() AbsPathBuf {
    return path.to_abs_path_buf()
}

pub fn (path &AbsPath['a]) join['a](name &string) AbsPathBuf {
    return AbsPathBuf{data: pathcore.local().join(path.data, name)}
}

// The pathcore range retains its source. Here an independent parent buffer
// replaces Rust's borrowed Path slice; the result cannot alias mutable storage.
pub fn (path &AbsPath['a]) parent['a]() ?AbsPathBuf {
    buffer := pathcore.new_path(path.data.clone())
    parent := buffer.parent(pathcore.local()) or { return none }
    return AbsPathBuf{data: parent.text()}
}

pub fn (path &AbsPath['a]) starts_with['a, 'b](other &AbsPath['b]) bool {
    return pathcore.local().starts_with(path.data, other.data)
}

pub fn (path &AbsPath['a]) ends_with['a, 'b](other &relpath.RelPath['b]) bool {
    style := pathcore.local()
    text := other.text()
    mut a := style.components(path.data)
    mut b := style.components(&text)
    for {
        right := b.next_back() or { return true }
        left := a.next_back() or { return false }
        if left.kind != right.kind || left.text() != right.text() {
            return false
        }
    }
    return true
}

pub fn (path &AbsPath['a]) is_descendant_of['a, 'b](ancestor &AbsPath['b]) bool {
    return *path.data != *ancestor.data && path.starts_with(ancestor)
}

pub fn (path &AbsPath['a]) file_name['a]() ?string {
    buffer := pathcore.new_path(path.data.clone())
    name := buffer.file_name(pathcore.local()) or { return none }
    return name.text()
}

pub fn (path &AbsPath['a]) display['a]() string {
    return path.data.clone()
}

pub fn (path &AbsPath['a]) as_std_path['a]() &'a string {
    return path.data
}

pub fn (path &AbsPath['a]) as_str['a]() &'a string {
    return path.data
}

pub fn (path &AbsPath['a]) as_ref['a]() AbsPath['a] {
    return new_unchecked(path.data)
}

pub fn (path &AbsPath['a]) ancestors['a]() []AbsPathBuf {
    mut result := []AbsPathBuf{}
    mut current := path.to_abs_path_buf()
    for {
        parent := current.as_abs_path().parent()
        result << current
        current = parent or { break }
    }
    return result
}

pub fn (path &AbsPath['a]) strip_prefix['a, 'b](prefix &AbsPath['b]) ?relpath.RelPathBuf {
    buffer := pathcore.new_path(path.data.clone())
    suffix := buffer.strip_prefix(pathcore.local(), prefix.data) or { return none }
    text := suffix.text()
    style := if pathcore.local() == .windows { relpath.PathStyle.windows } else { relpath.PathStyle.unix }
    parsed := relpath.new_path(&text, style) or { return none }
    return parsed.into_owned()
}

// Rust's Arc<Path> and Rc<Path> use repr(transparent) casts to Arc<AbsPath>
// and Rc<AbsPath>. A shared V owner stores the validated buffer directly.
// V's standard ownership-mode Arc is also used for the single-threaded
// Rc API until an equivalent non-atomic standard owner is available.
pub fn (path &AbsPath['a]) to_arc['a]() arc.Arc[AbsPathBuf] {
    return arc.new(path.to_abs_path_buf())
}

pub fn (path &AbsPath['a]) to_rc['a]() arc.Arc[AbsPathBuf] {
    return path.to_arc()
}

pub fn new_buffer(path string) !AbsPathBuf {
    _ := new_path(&path)!
    return AbsPathBuf{data: path}
}

pub fn home_dir() !AbsPathBuf {
    home := os.home_dir()
    if home.len == 0 { return error('no home dir available') }
    return new_buffer(home)
}

// Resolves path to its canonical on-disk spelling: symlinks and ..
// are resolved, relative input is anchored on the current directory, and
// on case-insensitive filesystems each component takes the casing stored
// on disk. Unlike std::fs::canonicalize, the result never uses Windows
// extended-length syntax, which chokes tools the path is later handed to
// (e.g. git).
//
// Paths act as identity in several places (lock keys, watch-target
// comparisons, persisted repository records), so canonicalize a path
// where it enters the system whenever it may have been spelled by a user
// or an external tool.
//
// Native canonicalization errors/casing are a host boundary: os.real_path
// is used on existing paths, and the Windows extended-length prefix is removed.
pub fn canonicalize(path &string) !AbsPathBuf {
    if !os.exists(*path) { return error('Path does not exist: ${*path}') }
    mut canonical := os.real_path(*path)
    $if windows {
        if canonical.starts_with(r'\\?\UNC\') {
            canonical = r'\\' + canonical[8..]
        } else if canonical.starts_with(r'\\?\') {
            canonical = canonical[4..]
        }
    }
    return new_buffer(canonical)
}

pub fn (mut path AbsPathBuf) push(name &string) {
    path.data = pathcore.local().join(&path.data, name)
}

pub fn (path &'a AbsPathBuf) as_abs_path['a]() AbsPath['a] {
    return new_unchecked(&path.data)
}

pub fn (path &'a AbsPathBuf) borrow['a]() AbsPath['a] {
    return path.as_abs_path()
}

pub fn (path &'a AbsPathBuf) as_ref['a]() AbsPath['a] {
    return path.as_abs_path()
}

pub fn (path &'a AbsPathBuf) as_std_path['a]() &'a string {
    return &path.data
}

pub fn (path AbsPathBuf) into_path() string {
    return path.data
}

pub fn (path &AbsPathBuf) str() string {
    return path.data.clone()
}

pub fn (path &AbsPathBuf) eq_path['a](other &AbsPath['a]) bool {
    return path.data == *other.data
}

pub fn (path &AbsPath['a]) eq_buffer['a](other &AbsPathBuf) bool {
    return *path.data == other.data
}
