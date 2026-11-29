// SPDX-License-Identifier: GPL-3.0-or-later
module agentpanel

// The panel calls the external PathStyle::strip_prefix API. This adapter uses
// the component rules in crates/path (Unix and Windows), retaining byte spans
// so a successful result is the original suffix, not a rewritten path.
struct PanelPathComponent implements IClone {
	key   string
	start int
	end   int
}

struct PanelPathPrefix implements IClone {
pub mut:
	key           string
	length        int
	verbatim      bool
	implicit_root bool
}

fn path_separator(character u8, windows bool, verbatim bool) bool {
	return if verbatim {
		character == `\\`
	} else {
		character == `/` || (windows && character == `\\`)
	}
}

fn path_part_end(path string, start int, verbatim bool) int {
	mut index := start
	for index < path.len && !path_separator(path[index], true, verbatim) { index++ }
	return index
}

fn path_drive(path string, index int) ?string {
	if index + 1 >= path.len || path[index + 1] != `:` { return none }
	letter := path[index]
	if !((letter >= `A` && letter <= `Z`) || (letter >= `a` && letter <= `z`)) { return none }
	return path[index..index + 1].to_upper()
}

fn windows_path_prefix(path string) PanelPathPrefix {
	if path.len >= 2 && path_separator(path[0], true, false) && path_separator(path[1], true, false) {
		if path.starts_with('\\\\?\\') {
			if path.len >= 8 && path[4..7] == 'UNC' && path_separator(path[7], true, false) {
				server_end := path_part_end(path, 8, true)
				share_start := if server_end < path.len { server_end + 1 } else { server_end }
				share_end := path_part_end(path, share_start, true)
				length := if share_end > share_start { share_end } else { server_end }
				return PanelPathPrefix{ key: 'verbatim_unc:${server_end - 8}:' + path[8..server_end] + ':${share_end - share_start}:' + path[share_start..share_end], length: length, verbatim: true, implicit_root: true }
			}
			if drive := path_drive(path, 4) {
				if path.len == 6 || path[6] == `\\` {
					return PanelPathPrefix{ key: 'verbatim_drive:' + drive, length: 6, verbatim: true, implicit_root: true }
				}
			}
			end := path_part_end(path, 4, true)
			return PanelPathPrefix{ key: 'verbatim:' + path[4..end], length: end, verbatim: true, implicit_root: true }
		}
		if path.len >= 4 && path[2] == `.` && path_separator(path[3], true, false) {
			end := path_part_end(path, 4, false)
			return PanelPathPrefix{ key: 'device:' + path[4..end], length: end, implicit_root: true }
		}
		server_end := path_part_end(path, 2, false)
		share_start := if server_end < path.len { server_end + 1 } else { server_end }
		share_end := path_part_end(path, share_start, false)
		if server_end > 2 && share_end > share_start {
			return PanelPathPrefix{ key: 'unc:${server_end - 2}:' + path[2..server_end] + ':${share_end - share_start}:' + path[share_start..share_end], length: share_end, implicit_root: true }
		}
		return PanelPathPrefix{}
	}
	if drive := path_drive(path, 0) { return PanelPathPrefix{ key: 'drive:' + drive, length: 2 } }
	return PanelPathPrefix{}
}

fn panel_path_components(path string, windows bool) []PanelPathComponent {
	mut components := []PanelPathComponent{}
	prefix := if windows { windows_path_prefix(path.clone()) } else { PanelPathPrefix{} }
	mut index := prefix.length
	if prefix.length > 0 {
		components << PanelPathComponent{ key: prefix.key.clone(), start: 0, end: index }
	}
	physical_root := index < path.len && path_separator(path[index], windows, false)
	if physical_root {
		components << PanelPathComponent{ key: 'root', start: index, end: index + 1 }
		index++
	} else if prefix.implicit_root && !prefix.verbatim {
		components << PanelPathComponent{ key: 'root', start: index, end: index }
	} else if prefix.length == 0 && index < path.len && path[index] == `.` && (index + 1 == path.len || path_separator(path[index + 1], windows, prefix.verbatim)) {
		components << PanelPathComponent{ key: 'curdir', start: index, end: index + 1 }
		index++
	}
	for index < path.len {
		if path_separator(path[index], windows, prefix.verbatim) {
			index++
			continue
		}
		start := index
		for index < path.len && !path_separator(path[index], windows, prefix.verbatim) { index++ }
		part := path[start..index]
		if part == '.' && !prefix.verbatim { continue }
		key := if part == '.' {
			'curdir'
		} else if part == '..' {
			'parent'
		} else {
			'normal:' + part
		}
		components << PanelPathComponent{ key: key, start: start, end: index }
	}
	return components
}

fn path_strip_prefix(path string, prefix string, style string) ?string {
	target := panel_path_components(path.clone(), style == 'windows')
	base := panel_path_components(prefix, style == 'windows')
	if base.len > target.len { return none }
	for index, component in base { if component.key != target[index].key { return none } }
	if target.len == 0 { return '' }
	parsed_prefix := if style == 'windows' {
		windows_path_prefix(path.clone())
	} else {
		PanelPathPrefix{}
	}
	// After consuming only a Windows prefix, Rust's iterator is still at
	// StartDir. as_path therefore keeps the original leading dot/root bytes.
	matched_prefix_only := base.len == 1 && parsed_prefix.length > 0
	if base.len == target.len && !matched_prefix_only { return '' }
	start := if base.len == 0 {
		0
	} else if matched_prefix_only {
		parsed_prefix.length
	} else {
		target[base.len].start
	}
	mut end := target[target.len - 1].end
	// A drive-relative leading dot is not yielded as a component, but is
	// protected from as_path's trailing normalization until StartDir advances.
	dot := parsed_prefix.length
	if dot > 0 && !parsed_prefix.implicit_root && dot < path.len && path[dot] == `.`
		&& (dot + 1 == path.len || path_separator(path[dot + 1], true, false)) {
		if end < dot + 1 { end = dot + 1 }
	}
	return path[start..end].clone()
}
