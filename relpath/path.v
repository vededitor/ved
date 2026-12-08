// SPDX-License-Identifier: Apache-2.0
module relpath

import encoding.utf8
import json2
import sync.arc

pub enum PathStyle {
	unix
	windows
}

// RelPath borrows normalized UTF-8 bytes owned by the caller. Ranges never copy
// the backing allocation, and explicit lifetimes keep it alive for every view.
pub struct RelPath['a] {
	data  &'a string
	start int
	end   int
}

pub struct RelPathBuf implements Owned, IClone {
mut:
	data string
}

// A Cow keeps either a borrowed range or an independent normalized owner.
pub struct RelPathCow['a] implements Owned {
	source &'a string
	start  int
	end    int
	owned  ?RelPathBuf
}

const cached_empty = arc.new(RelPathBuf{})

pub fn empty() RelPathBuf { return RelPathBuf{} }

pub fn empty_arc() arc.Arc[RelPathBuf] { return cached_empty.clone() }

pub fn new_buffer() RelPathBuf { return RelPathBuf{} }

fn from_str['a](source &'a string) RelPath['a] {
	return RelPath['a]{ data: source, end: source.len }
}

pub fn new_path['a](source &'a string, style PathStyle) !RelPathCow['a] {
	if !utf8.validate_str(*source) { return error('non utf-8 path') }
	mut start := 0
	mut end := source.len
	for start + 1 < end && (*source)[start] == `.` && ((*source)[start + 1] == `/` || (style == .windows && (*source)[start + 1] == `\\`)) {
		start += 2
	}
	for end - start > 1 && ((*source)[end - 1] == `/` || (style == .windows && (*source)[end - 1] == `\\`)) {
		end--
	}
	text := (*source)[start..end]
	if has_root(&text, style) { return error('absolute path not allowed: ${text}') }
	mut normalized := if style == .windows { text.replace('\\', '/') } else { text.clone() }
	mut needs_normalization := false
	if normalized.len > 0 {
		for component in normalized.split('/') {
			if component in ['', '.', '..'] {
				needs_normalization = true
				break
			}
		}
	}
	if needs_normalization {
		mut components := []string{}
		for component in normalized.split('/') {
			match component {
				'', '.' {}
				'..' {
					if components.len == 0 { return error('path is not relative: ${text}') }
					components.pop()
				}
				else { components << component.clone() }
			}
		}
		normalized = components.join('/')
	}
	if needs_normalization || (style == .windows && text.contains('\\')) {
		return RelPathCow['a]{ source: source, start: start, end: end, owned: RelPathBuf{ data: normalized } }
	}
	return RelPathCow['a]{ source: source, start: start, end: end }
}

fn has_root(path &string, style PathStyle) bool {
	if path.len == 0 { return false }
	if (*path)[0] == `/` { return true }
	if style == .unix { return false }
	if (*path)[0] == `\\` { return true }
	return path.len >= 3 && (((*path)[0] >= `a` && (*path)[0] <= `z`) || ((*path)[0] >= `A` && (*path)[0] <= `Z`))
		&& (*path)[1] == `:` && (*path)[2] in [`/`, `\\`]
}

pub fn (cow &RelPathCow['a]) is_owned['a]() bool { return cow.owned != none }

pub fn (cow RelPathCow['a]) into_owned['a]() RelPathBuf {
	if owned := cow.owned { return owned }
	return RelPathBuf{ data: (*cow.source)[cow.start..cow.end] }
}

pub fn (cow &RelPathCow['a]) text['a]() string {
	if owned := cow.owned { return owned.data.clone() }
	return (*cow.source)[cow.start..cow.end]
}

pub fn from_unix_str['a](source &'a string) !RelPath['a] {
	parsed := new_path(source, .unix)!
	if parsed.is_owned() { return error('invalid relative path ${*source}') }
	return RelPath['a]{ data: source, start: parsed.start, end: parsed.end }
}

// new_test is a source production helper despite its name; it panics on invalid paths.
pub fn new_test['a](source &'a string) RelPathCow['a] {
	return new_path(source, .unix) or { panic(err.msg()) }
}

pub fn try_from_str['a](source &'a string) !RelPath['a] { return from_unix_str(source) }

pub fn buffer_from_str(source &string) !RelPathBuf { return new_path(source, .unix)!.into_owned() }

pub fn (path &'a RelPathBuf) as_rel_path['a]() RelPath['a] {
	return RelPath['a]{ data: &path.data, end: path.data.len }
}

pub fn (path &'a RelPathBuf) borrow['a]() RelPath['a] { return path.as_rel_path() }

pub fn (path &'a RelPathBuf) as_ref['a]() RelPath['a] { return path.as_rel_path() }

pub fn (path &'a RelPathBuf) deref['a]() RelPath['a] { return path.as_rel_path() }

pub fn (path &'a RelPathBuf) as_std_path['a]() &'a string { return &path.data }

pub fn (path &RelPathBuf) text() string { return path.data.clone() }

pub fn (path &RelPathBuf) str() string { return path.data.clone() }

pub fn (path &RelPathBuf) debug() string { return json2.encode(path.data) }

pub fn (path &RelPath['a]) text['a]() string { return (*path.data)[path.start..path.end] }

pub fn (path &RelPath['a]) as_unix_str['a]() &'a string {
	return &(*path.data)[path.start..path.end]
}

pub fn (path &RelPath['a]) as_std_path['a]() &'a string { return path.as_unix_str() }

pub fn (path RelPath['a]) as_ref['a]() RelPath['a] { return path }

pub fn (path &RelPath['a]) str['a]() string { return path.text() }

pub fn (path &RelPath['a]) debug['a]() string { return json2.encode(path.text()) }

pub fn (path &RelPath['a]) is_empty['a]() bool { return path.start == path.end }

pub fn (path &RelPath['a]) len['a]() int {
	if path.is_empty() { return 0 }
	mut count := 1
	for index in path.start .. path.end { if (*path.data)[index] == `/` { count++ } }
	return count
}

pub fn (path &RelPath['a]) file_name['a]() ?RelPath['a] {
	mut components := path.components()
	return components.next_back()
}

pub fn (path &RelPath['a]) file_stem['a]() ?RelPath['a] {
	filename := path.file_name()?
	for index := filename.end - 1; index > filename.start; index-- {
		if (*filename.data)[index] == `.` { return RelPath['a]{ ...filename, end: index } }
	}
	return filename
}

pub fn (path &RelPath['a]) extension['a]() ?RelPath['a] {
	filename := path.file_name()?
	for index := filename.end - 1; index > filename.start; index-- {
		if (*filename.data)[index] == `.` { return RelPath['a]{ ...filename, start: index + 1 } }
	}
	return none
}

pub fn (path &RelPath['a]) parent['a]() ?RelPath['a] {
	mut components := path.components()
	components.next_back()?
	return components.rest()
}

pub fn (path &RelPath['a]) starts_with['a, 'b](other &RelPath['b]) bool {
	if _ := path.strip_prefix(other) { return true }
	return false
}

pub fn (path &RelPath['a]) is_descendant_of['a, 'b](ancestor &RelPath['b]) bool {
	return !ancestor.is_empty() && !path.equals(ancestor) && path.starts_with(ancestor)
}

pub fn (path &RelPath['a]) ends_with['a, 'b](other &RelPath['b]) bool {
	if other.is_empty() { return true }
	length := other.end - other.start
	if length > path.end - path.start { return false }
	start := path.end - length
	for index in 0 .. length {
		if (*path.data)[start + index] != (*other.data)[other.start + index] { return false }
	}
	return start == path.start || (*path.data)[start - 1] == `/`
}

pub fn (path &RelPath['a]) strip_prefix['a, 'b](other &RelPath['b]) !RelPath['a] {
	if other.is_empty() { return *path }
	length := other.end - other.start
	if length > path.end - path.start { return error('prefix not found') }
	for index in 0 .. length {
		if (*path.data)[path.start + index] != (*other.data)[other.start + index] {
			return error('prefix not found')
		}
	}
	after := path.start + length
	if after == path.end { return RelPath['a]{ ...path, start: path.end } }
	if (*path.data)[after] == `/` { return RelPath['a]{ ...path, start: after + 1 } }
	return error('prefix not found')
}

pub fn (path &RelPath['a]) last_n_components['a](count int) ?RelPath['a] {
	length := path.len()
	if count < 0 || length < count { return none }
	mut components := path.components()
	for _ in 0 .. length - count { components.next()? }
	return components.rest()
}

pub fn (path &RelPath['a]) join['a, 'b](other &RelPath['b]) RelPathBuf {
	if path.is_empty() { return other.to_rel_path_buf() }
	if other.is_empty() { return path.to_rel_path_buf() }
	return RelPathBuf{ data: '${path.text()}/${other.text()}' }
}

pub fn (path &RelPath['a]) to_rel_path_buf['a]() RelPathBuf {
	return RelPathBuf{ data: path.text() }
}

pub fn (path &RelPath['a]) to_owned['a]() RelPathBuf { return path.to_rel_path_buf() }

pub fn (path &RelPath['a]) into_arc['a]() arc.Arc[RelPathBuf] {
	return arc.new(path.to_rel_path_buf())
}

pub fn arc_from_buffer(path RelPathBuf) arc.Arc[RelPathBuf] { return arc.new(path) }

pub fn arc_from_path['a](path &RelPath['a]) arc.Arc[RelPathBuf] { return path.into_arc() }

pub fn cow_from_path['a](path &RelPath['a]) RelPathCow['a] {
	return RelPathCow['a]{ source: path.data, start: path.start, end: path.end }
}

pub fn (path &RelPath['a]) display['a](style PathStyle) string {
	text := path.text()
	return if style == .windows { text.replace('/', '\\') } else { text }
}

// AbsPathBuf is the typed missing absolute-path module boundary.
pub struct AbsPathBuf implements Owned {
pub:
	path string
}

pub fn (path &RelPath['a]) absolutize['a](base &AbsPathBuf) AbsPathBuf {
	if path.is_empty() { return AbsPathBuf{base.path.clone()} }
	separator := if base.path.ends_with('/') || base.path.ends_with('\\') { '' } else { '/' }
	return AbsPathBuf{'${base.path}${separator}${path.text()}'}
}

pub fn (path &RelPath['a]) cmp['a, 'b](other &RelPath['b]) int {
	left_len := path.end - path.start
	right_len := other.end - other.start
	common := if left_len < right_len { left_len } else { right_len }
	for index in 0 .. common {
		left := (*path.data)[path.start + index]
		right := (*other.data)[other.start + index]
		if left != right {
			left_rank := if left == `/` { 0 } else { int(left) + 1 }
			right_rank := if right == `/` { 0 } else { int(right) + 1 }
			return if left_rank < right_rank { -1 } else { 1 }
		}
	}
	return if left_len < right_len {
		-1
	} else if left_len > right_len {
		1
	} else {
		0
	}
}

pub fn (path &RelPath['a]) partial_cmp['a, 'b](other &RelPath['b]) ?int { return path.cmp(other) }

pub fn (path &RelPathBuf) cmp(other &RelPathBuf) int {
	left := path.as_rel_path()
	right := other.as_rel_path()
	return left.cmp(&right)
}

pub fn (path &RelPathBuf) partial_cmp(other &RelPathBuf) ?int { return path.cmp(other) }

pub fn (path &RelPath['a]) equals['a, 'b](other &RelPath['b]) bool { return path.cmp(other) == 0 }

pub fn (path &RelPath['a]) equals_str['a](other &string) bool { return path.text() == *other }

pub fn (path &RelPathBuf) equals_path['a](other &RelPath['a]) bool {
	return path.as_rel_path().equals(other)
}

pub fn (path &RelPath['a]) equals_buffer['a](other &RelPathBuf) bool {
	return other.equals_path(path)
}

pub fn deserialize(source &string) !RelPathBuf {
	value := json2.decode[string](*source)!
	$if windows {
		return new_path(&value, .windows)!.into_owned()
	} $else {
		return new_path(&value, .unix)!.into_owned()
	}
}
