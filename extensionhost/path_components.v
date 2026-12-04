// SPDX-License-Identifier: GPL-3.0-or-later
module extensionhost

// Rust Path comparisons use components, not the raw separator-containing bytes.
// Keep '..' and a leading '.', ignore repeated separators/internal '.', and
// preserve verbatim Windows components. No filesystem canonicalization occurs.
// Prefix recognition follows std/sys/path/windows_prefix.rs; component ordering
// and joining follow std/path.rs. Components own their text without retaining
// borrowed input storage.
enum NativePathPartKind {
	prefix
	root_dir
	cur_dir
	parent_dir
	normal
}

struct NativePathPart implements IClone {
	kind  NativePathPartKind
	text  string
	start int
	end   int
}

struct NativePathPrefix {
	length        int
	verbatim      bool
	implicit_root bool
	drive         bool
	// Rust Prefix's declaration order: Verbatim, VerbatimUNC, VerbatimDisk,
	// DeviceNS, UNC, Disk. Only drive letters are ASCII case-normalized.
	kind   int = -1
	first  string
	second string
}

struct NativePathComponents {
	prefix        NativePathPrefix
	physical_root bool
	rooted        bool
	parts         []NativePathPart
}

fn native_windows_paths() bool {
	$if windows {
		return true
	}
	return false
}

fn native_path_separator(ch u8, windows bool, verbatim bool) bool {
	if verbatim { return ch == `\\` }
	return ch == `/` || (windows && ch == `\\`)
}

fn native_component_end(raw &string, start int, verbatim bool) int {
	mut end := start
	for end < raw.len && !native_path_separator((*raw)[end], true, verbatim) { end++ }
	return end
}

fn native_disk_prefix(raw &string, start int) bool {
	if start + 1 >= raw.len || (*raw)[start + 1] != `:` { return false }
	ch := (*raw)[start]
	return (ch >= `a` && ch <= `z`) || (ch >= `A` && ch <= `Z`)
}

fn native_drive_letter(ch u8) string {
	return [if ch >= `a` && ch <= `z` { ch - u8(32) } else { ch }].bytestr()
}

fn native_windows_prefix(raw &string) NativePathPrefix {
	if raw.len >= 2 && native_path_separator((*raw)[0], true, false)
		&& native_path_separator((*raw)[1], true, false) {
		if raw.starts_with(r'\\?\') {
			if raw.len >= 8 && raw[4..7] == 'UNC' && native_path_separator((*raw)[7], true, false) {
				server_end := native_component_end(raw, 8, true)
				share_start := if server_end < raw.len { server_end + 1 } else { raw.len }
				share_end := native_component_end(raw, share_start, true)
				share_length := share_end - share_start
				return NativePathPrefix{
					length:        server_end + if share_length > 0 { 1 + share_length } else { 0 }
					verbatim:      true
					implicit_root: true
					kind:          1
					first:         raw[8..server_end]
					second:        raw[share_start..share_end]
				}
			}
			if native_disk_prefix(raw, 4) && (raw.len == 6 || (*raw)[6] == `\\`) {
				return NativePathPrefix{
					length:        6
					verbatim:      true
					implicit_root: true
					drive:         true
					kind:          2
					first:         native_drive_letter((*raw)[4])
				}
			}
			end := native_component_end(raw, 4, true)
			return NativePathPrefix{
				length:        end
				verbatim:      true
				implicit_root: true
				kind:          0
				first:         raw[4..end]
			}
		}
		if raw.len >= 4 && (*raw)[2] == `.` && native_path_separator((*raw)[3], true, false) {
			end := native_component_end(raw, 4, false)
			return NativePathPrefix{ length: end, implicit_root: true, kind: 3, first: raw[4..end] }
		}
		server_end := native_component_end(raw, 2, false)
		share_start := if server_end < raw.len { server_end + 1 } else { raw.len }
		share_end := native_component_end(raw, share_start, false)
		if server_end > 2 && share_end > share_start {
			return NativePathPrefix{
				length:        share_end
				implicit_root: true
				kind:          4
				first:         raw[2..server_end]
				second:        raw[share_start..share_end]
			}
		}
		return NativePathPrefix{}
	}
	if native_disk_prefix(raw, 0) {
		return NativePathPrefix{ length: 2, drive: true, kind: 5, first: native_drive_letter((*raw)[0]) }
	}
	return NativePathPrefix{}
}

fn native_path_components(raw &string, windows bool) NativePathComponents {
	prefix := if windows { native_windows_prefix(raw) } else { NativePathPrefix{} }
	physical_root := prefix.length < raw.len
		&& native_path_separator((*raw)[prefix.length], windows, false)
	rooted := physical_root || prefix.implicit_root
	mut parts := []NativePathPart{}
	if prefix.length > 0 {
		parts << NativePathPart{ kind: .prefix, text: raw[..prefix.length], end: prefix.length }
	}
	mut start := prefix.length
	if physical_root {
		parts << NativePathPart{
			kind:  .root_dir
			text:  if windows { '\\' } else { '/' }
			start: start
			end:   start + 1
		}
		start++
	} else if prefix.implicit_root && !prefix.verbatim {
		parts << NativePathPart{ kind: .root_dir, text: '\\', start: start, end: start }
	} else if prefix.length == 0 && !rooted && raw.len > 0 && (*raw)[0] == `.`
		&& (raw.len == 1 || native_path_separator((*raw)[1], windows, false)) {
		parts << NativePathPart{ kind: .cur_dir, text: '.', end: 1 }
		start = 1
	}
	for index := start; index <= raw.len; index++ {
		if index != raw.len && !native_path_separator((*raw)[index], windows, prefix.verbatim) {
			continue
		}
		if index > start {
			text := raw[start..index]
			if text != '.' || prefix.verbatim {
				kind := if text == '.' {
					NativePathPartKind.cur_dir
				} else if text == '..' {
					NativePathPartKind.parent_dir
				} else {
					NativePathPartKind.normal
				}
				parts << NativePathPart{ kind: kind, text: text, start: start, end: index }
			}
		}
		start = index + 1
	}
	return NativePathComponents{ prefix: prefix, physical_root: physical_root, rooted: rooted, parts: parts }
}

fn native_string_compare(left &string, right &string) int {
	if *left < *right { return -1 }
	if *left > *right { return 1 }
	return 0
}

fn native_prefix_compare(left &NativePathPrefix, right &NativePathPrefix) int {
	if left.kind < right.kind { return -1 }
	if left.kind > right.kind { return 1 }
	first := native_string_compare(&left.first, &right.first)
	if first != 0 { return first }
	return native_string_compare(&left.second, &right.second)
}

fn path_compare_for_platform(left &string, right &string, windows bool) int {
	a := native_path_components(left, windows)
	b := native_path_components(right, windows)
	count := if a.parts.len < b.parts.len { a.parts.len } else { b.parts.len }
	for index in 0 .. count {
		if int(a.parts[index].kind) < int(b.parts[index].kind) { return -1 }
		if int(a.parts[index].kind) > int(b.parts[index].kind) { return 1 }
		if a.parts[index].kind == .prefix {
			compared := native_prefix_compare(&a.prefix, &b.prefix)
			if compared != 0 { return compared }
		} else if a.parts[index].kind == .normal {
			compared := native_string_compare(&a.parts[index].text, &b.parts[index].text)
			if compared != 0 { return compared }
		}
	}
	if a.parts.len < b.parts.len { return -1 }
	if a.parts.len > b.parts.len { return 1 }
	return 0
}

fn path_compare(left &string, right &string) int {
	return path_compare_for_platform(left, right, native_windows_paths())
}

fn path_equal(left &string, right &string) bool {
	return path_compare(left, right) == 0
}

fn parent_path_for_platform(raw &string, windows bool) ?string {
	components := native_path_components(raw, windows)
	if components.parts.len == 0 { return none }
	last := &components.parts[components.parts.len - 1]
	if last.kind in [.prefix, .root_dir] { return none }
	mut end := last.start
	mut minimum := components.prefix.length + if components.physical_root { 1 } else { 0 }
	// Components::as_path preserves a leading current-directory spelling, even
	// for the drive-relative spelling C:./name on Windows.
	if !components.rooted && components.prefix.length < raw.len
		&& (*raw)[components.prefix.length] == `.`
		&& (components.prefix.length + 1 == raw.len
			|| native_path_separator((*raw)[components.prefix.length + 1], windows, components.prefix.verbatim)) {
		minimum++
	}
	if end < minimum { end = if last.kind == .cur_dir { last.start } else { minimum } }
	for end > minimum {
		if native_path_separator((*raw)[end - 1], windows, components.prefix.verbatim) {
			end--
			continue
		}
		mut start := end
		for start > minimum && !native_path_separator((*raw)[start - 1], windows, components.prefix.verbatim) {
			start--
		}
		if !components.prefix.verbatim && raw[start..end] == '.' {
			end = start
			continue
		}
		break
	}
	return raw[..end]
}

fn parent_path(path &string) ?string {
	return parent_path_for_platform(path, native_windows_paths())
}

fn join_path_for_platform(base &string, child &string, windows bool) string {
	left := native_path_components(base, windows)
	right := native_path_components(child, windows)
	if right.prefix.length > 0 || (!windows && right.rooted) { return child.clone() }
	if left.prefix.verbatim && child.len > 0 {
		mut parts := left.parts.clone()
		for part in right.parts {
			match part.kind {
				.root_dir {
					parts.trim(1)
					parts << part.clone()
				}
				.cur_dir {}
				.parent_dir {
					if parts.len > 0 && parts[parts.len - 1].kind == .normal { parts.delete_last() }
				}
				else { parts << part.clone() }
			}
		}
		mut result := ''
		mut need_separator := false
		for part in parts {
			if need_separator && part.kind != .root_dir { result += '\\' }
			result += part.text
			need_separator = match part.kind {
				.root_dir { false }
				.prefix { !left.prefix.drive && left.prefix.length > 0 }
				else { true }
			}
		}
		return result
	}
	if windows && right.rooted { return base[..left.prefix.length] + *child }
	need_separator := base.len > 0 && !native_path_separator((*base)[base.len - 1], windows, false)
		&& !(left.prefix.length == base.len && left.prefix.drive)
	if need_separator { return *base + if windows { '\\' } else { '/' } + *child }
	return *base + *child
}

fn join_path(base &string, child &string) string {
	return join_path_for_platform(base, child, native_windows_paths())
}
