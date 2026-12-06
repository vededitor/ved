// SPDX-License-Identifier: GPL-3.0-or-later
module pathcomponents

import sync.arc

pub enum PathStyle { unix windows }
pub enum PrefixKind { verbatim verbatim_unc verbatim_disk unc device_ns disk }
pub enum ComponentKind { prefix root_dir cur_dir parent_dir normal }
enum State { prefix start_dir body done }

// Parsed prefix data are scalar offsets into the lifetime-bound source bytes.
pub struct Prefix implements Copy {
pub:
	kind PrefixKind
	first_start int
	first_end int
	second_start int
	second_end int
	drive u8
}

pub fn (prefix Prefix) len() int {
	first := prefix.first_end - prefix.first_start
	second := prefix.second_end - prefix.second_start
	return match prefix.kind {
		.verbatim, .device_ns { 4 + first }
		.verbatim_unc { 8 + first + if second > 0 { 1 + second } else { 0 } }
		.verbatim_disk { 6 }
		.unc { 2 + first + if second > 0 { 1 + second } else { 0 } }
		.disk { 2 }
	}
}
pub fn (prefix Prefix) is_drive() bool { return prefix.kind == .disk }
pub fn (prefix Prefix) has_implicit_root() bool { return !prefix.is_drive() }
pub fn (prefix Prefix) is_verbatim() bool { return prefix.kind in [.verbatim, .verbatim_unc, .verbatim_disk] }
pub fn os_str_len(value &string) int { return value.len }

pub struct Component implements Owned {
pub:
	kind ComponentKind
	source arc.Arc[string]
	start int
	end int
	parsed ?Prefix
}

pub fn (component &Component) as_os_str(style PathStyle) string {
	return match component.kind {
		.prefix, .normal { component.source.get()[component.start..component.end] }
		.root_dir { style.primary_separator() }
		.cur_dir { '.' }
		.parent_dir { '..' }
	}
}

pub fn (component &'a Component) borrow['a]() &'a string {
	text := component.source.get()
	return &text[component.start..component.end]
}

pub fn (component &Component) equal(other &Component) bool {
	if component.kind != other.kind { return false }
	if component.kind == .prefix {
		a := component.parsed or { return false }
		b := other.parsed or { return false }
		return a.kind == b.kind && a.drive == b.drive &&
			component.source.get()[a.first_start..a.first_end] == other.source.get()[b.first_start..b.first_end] &&
			component.source.get()[a.second_start..a.second_end] == other.source.get()[b.second_start..b.second_end]
	}
	return component.kind != .normal || component.source.get()[component.start..component.end] == other.source.get()[other.start..other.end]
}

pub struct Components implements Owned {
	path_style PathStyle
	source arc.Arc[string]
	parsed_prefix ?Prefix
	has_physical_root bool
mut:
	start int
	end int
	front State
	back State = .body
}

pub fn new_components(style PathStyle, path &string) Components {
	prefix := parse_prefix(style, path)
	length := if p := prefix { p.len() } else { 0 }
	return Components{
		path_style: style
		source: arc.new(path.clone())
		parsed_prefix: prefix
		has_physical_root: path.len > length && style.is_sep_byte((*path)[length])
		end: path.len
		front: if style == .windows { .prefix } else { .start_dir }
	}
}

pub fn (components &Components) clone() Components {
	return Components{path_style: components.path_style, source: components.source.clone(), parsed_prefix: components.parsed_prefix, has_physical_root: components.has_physical_root, start: components.start, end: components.end, front: components.front, back: components.back}
}
pub fn (components &Components) prefix() ?Prefix { return components.parsed_prefix }
pub fn (components &Components) has_prefixes() bool { return components.path_style == .windows }
pub fn (components &Components) prefix_len() int {
	if !components.has_prefixes() { return 0 }
	return if prefix := components.parsed_prefix { prefix.len() } else { 0 }
}
pub fn (components &Components) prefix_verbatim() bool {
	return components.has_prefixes() && if prefix := components.parsed_prefix { prefix.is_verbatim() } else { false }
}
pub fn (components &Components) prefix_remaining() int {
	return if components.has_prefixes() && components.front == .prefix { components.prefix_len() } else { 0 }
}
pub fn (components &Components) len_before_body() int {
	root := if int(components.front) <= int(State.start_dir) && components.has_physical_root { 1 } else { 0 }
	current := if int(components.front) <= int(State.start_dir) && components.include_cur_dir() { 1 } else { 0 }
	return components.prefix_remaining() + root + current
}
fn (components &Components) finished() bool { return components.front == .done || components.back == .done || int(components.front) > int(components.back) }
fn (components &Components) is_sep_byte(byte u8) bool {
	return if components.prefix_verbatim() { components.path_style.is_verbatim_sep(byte) } else { components.path_style.is_sep_byte(byte) }
}
pub fn (components &'a Components) as_path['a]() &'a string {
	mut trimmed := components.clone()
	if trimmed.front == .body { trimmed.trim_left() }
	if trimmed.back == .body { trimmed.trim_right() }
	text := components.source.get()
	return &text[trimmed.start..trimmed.end]
}
pub fn (components &Components) has_root() bool {
	if components.has_physical_root { return true }
	if components.has_prefixes() {
		if prefix := components.parsed_prefix { return prefix.has_implicit_root() }
	}
	return false
}
fn (components &Components) include_cur_dir() bool {
	if components.has_root() { return false }
	start := components.start + components.prefix_remaining()
	return start < components.end && (*components.source.get())[start] == `.` &&
		(start + 1 == components.end || components.is_sep_byte((*components.source.get())[start + 1]))
}
fn (components &Components) parse_single_component(start int, end int) ?Component {
	if start == end { return none }
	text := components.source.get()[start..end]
	kind := if text == '.' {
		if components.has_prefixes() && components.prefix_verbatim() { ComponentKind.cur_dir } else { return none }
	} else if text == '..' { ComponentKind.parent_dir } else { ComponentKind.normal }
	return Component{kind: kind, source: components.source.clone(), start: start, end: end}
}
fn (components &Components) parse_next_component() (int, ?Component) {
	assert components.front == .body
	mut end := components.start
	for end < components.end && !components.is_sep_byte((*components.source.get())[end]) { end++ }
	extra := if end < components.end { 1 } else { 0 }
	return end - components.start + extra, components.parse_single_component(components.start, end)
}
fn (components &Components) parse_next_component_back() (int, ?Component) {
	assert components.back == .body
	boundary := components.start + components.len_before_body()
	mut start := components.end
	for start > boundary && !components.is_sep_byte((*components.source.get())[start - 1]) { start-- }
	extra := if start > boundary { 1 } else { 0 }
	return components.end - start + extra, components.parse_single_component(start, components.end)
}
fn (mut components Components) trim_left() {
	for components.start < components.end {
		size, component := components.parse_next_component()
		if component != none { return }
		components.start += size
	}
}
fn (mut components Components) trim_right() {
	for components.end - components.start > components.len_before_body() {
		size, component := components.parse_next_component_back()
		if component != none { return }
		components.end -= size
	}
}

pub fn (mut components Components) next() ?Component {
	for !components.finished() {
		match components.front {
			.body {
				if components.start < components.end {
					size, component := components.parse_next_component()
					components.start += size
					if component != none { return component }
				} else { components.front = .done }
			}
			.start_dir {
				components.front = .body
				if components.has_physical_root {
					start := components.start
					components.start++
					return Component{kind: .root_dir, source: components.source.clone(), start: start, end: start + 1}
				} else if components.has_prefixes() && components.parsed_prefix != none {
					prefix := components.parsed_prefix or { panic('prefix disappeared') }
					if prefix.has_implicit_root() && !prefix.is_verbatim() { return Component{kind: .root_dir, source: components.source.clone()} }
				} else if components.include_cur_dir() {
					start := components.start
					components.start++
					return Component{kind: .cur_dir, source: components.source.clone(), start: start, end: start + 1}
				}
			}
			.prefix {
				components.front = .start_dir
				length := components.prefix_len()
				if length > 0 {
					start := components.start
					components.start += length
					return Component{kind: .prefix, source: components.source.clone(), start: start, end: start + length, parsed: components.parsed_prefix}
				}
			}
			.done { break }
		}
	}
	return none
}

pub fn (mut components Components) next_back() ?Component {
	for !components.finished() {
		match components.back {
			.body {
				if components.end - components.start > components.len_before_body() {
					size, component := components.parse_next_component_back()
					components.end -= size
					if component != none { return component }
				} else { components.back = .start_dir }
			}
			.start_dir {
				components.back = if components.has_prefixes() { .prefix } else { .done }
				if components.has_physical_root {
					components.end--
					return Component{kind: .root_dir, source: components.source.clone(), start: components.end, end: components.end + 1}
				} else if components.has_prefixes() && components.parsed_prefix != none {
					prefix := components.parsed_prefix or { panic('prefix disappeared') }
					if prefix.has_implicit_root() && !prefix.is_verbatim() { return Component{kind: .root_dir, source: components.source.clone()} }
				} else if components.include_cur_dir() {
					components.end--
					return Component{kind: .cur_dir, source: components.source.clone(), start: components.end, end: components.end + 1}
				}
			}
			.prefix {
				components.back = .done
				if components.prefix_len() > 0 { return Component{kind: .prefix, source: components.source.clone(), start: components.start, end: components.end, parsed: components.parsed_prefix} }
				return none
			}
			.done { break }
		}
	}
	return none
}

pub fn iter_after(iterator Components, prefix Components) ?Components {
	mut iter := iterator
	mut head := prefix
	for {
		mut next := iter.clone()
		a := next.next()
		b := head.next()
		if left := a {
			if right := b { if !left.equal(&right) { return none } } else { return iter.clone() }
		} else { return if b == none { iter.clone() } else { none } }
		iter = next
	}
	return none
}

pub fn rsplit_file_at_dot['a](file &'a string) (?&'a string, ?&'a string) {
	if *file == '..' { return file, none }
	mut index := file.len - 1
	for index >= 0 && (*file)[index] != `.` { index-- }
	if index == 0 { return file, none }
	if index < 0 { return none, file }
	return &file[..index], &file[index + 1..]
}
