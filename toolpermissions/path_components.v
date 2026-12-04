// SPDX-License-Identifier: GPL-3.0-or-later
module toolpermissions

// Native V adapter for std.path.Path.components: prefix recognition follows
// rust-lang/rust library/std/src/sys/path/windows_prefix.rs; root and separator
// behavior follows library/std/src/path.rs. Prefix and RootDir components are
// ignored by the source normalization loop but still determine rootedness.
struct PathComponents {
	rooted bool
	parts  []string
}

struct PathPrefix {
	length        int
	verbatim      bool
	implicit_root bool
}

fn path_separator(ch u8, windows bool, verbatim bool) bool {
	if verbatim { return ch == `\\` }
	return ch == `/` || (windows && ch == `\\`)
}

fn next_component_end(raw &string, start int, verbatim bool) int {
	mut end := start
	for end < raw.len && !path_separator((*raw)[end], true, verbatim) { end++ }
	return end
}

fn disk_prefix(raw &string, start int) bool {
	if start + 1 >= raw.len || (*raw)[start + 1] != `:` { return false }
	ch := (*raw)[start]
	return (ch >= `a` && ch <= `z`) || (ch >= `A` && ch <= `Z`)
}

fn windows_prefix(raw &string) PathPrefix {
	if raw.len >= 2 && path_separator((*raw)[0], true, false) && path_separator((*raw)[1], true, false) {
		// Verbatim spelling requires four literal backslashes/question-mark bytes;
		// alternate slashes in the first four bytes do not select verbatim mode.
		if raw.starts_with(r'\\?\') {
			if raw.len >= 8 && raw[4..7] == 'UNC' && path_separator((*raw)[7], true, false) {
				server_end := next_component_end(raw, 8, true)
				share_start := if server_end < raw.len { server_end + 1 } else { raw.len }
				share_end := next_component_end(raw, share_start, true)
				share_length := share_end - share_start
				return PathPrefix{ length: server_end + if share_length > 0 {
					1 + share_length
				} else {
					0
				}, verbatim: true, implicit_root: true }
			}
			if disk_prefix(raw, 4) && (raw.len == 6 || (*raw)[6] == `\\`) {
				return PathPrefix{ length: 6, verbatim: true, implicit_root: true }
			}
			return PathPrefix{ length: next_component_end(raw, 4, true), verbatim: true, implicit_root: true }
		}
		if raw.len >= 4 && (*raw)[2] == `.` && path_separator((*raw)[3], true, false) {
			return PathPrefix{ length: next_component_end(raw, 4, false), implicit_root: true }
		}
		server_end := next_component_end(raw, 2, false)
		share_start := if server_end < raw.len { server_end + 1 } else { raw.len }
		share_end := next_component_end(raw, share_start, false)
		if server_end > 2 && share_end > share_start {
			return PathPrefix{ length: share_end, implicit_root: true }
		}
		return PathPrefix{}
	}
	if disk_prefix(raw, 0) { return PathPrefix{ length: 2 } }
	return PathPrefix{}
}

fn path_components(raw &string, windows bool) PathComponents {
	prefix := if windows { windows_prefix(raw) } else { PathPrefix{} }
	// Rust checks physical roots using both Windows separators even for a
	// verbatim prefix. Once the root is consumed, verbatim bodies split only on \.
	physical_root := prefix.length < raw.len && path_separator((*raw)[prefix.length], windows, false)
	rooted := physical_root || prefix.implicit_root
	mut start := prefix.length + if physical_root { 1 } else { 0 }
	mut parts := []string{}
	for index := start; index <= raw.len; index++ {
		if index == raw.len || path_separator((*raw)[index], windows, prefix.verbatim) {
			if index > start { parts << raw[start..index] }
			start = index + 1
		}
	}
	return PathComponents{ rooted: rooted, parts: parts }
}
