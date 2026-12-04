// SPDX-License-Identifier: GPL-3.0-or-later
// Lexical std::path operations used by the translated ESLint adapter.
module eslintadapter

enum PathFlavor { unix windows }
enum PathPartKind { prefix root current parent normal }
enum PathPrefixKind { absent disk unc verbatim_disk verbatim_unc verbatim device }

struct PathPart {
	kind PathPartKind
	value string
	end int
}

struct LexicalPath {
	parts []PathPart
	prefix PathPrefixKind
	prefix_end int
	prefix_identity string
	rooted bool
	verbatim bool
	parent_floor int
}

fn native_path_flavor() PathFlavor {
	$if windows { return .windows } $else { return .unix }
}

fn path_separator_for(flavor PathFlavor) string {
	return if flavor == .windows { '\\' } else { '/' }
}

fn path_separator(byte u8, flavor PathFlavor, verbatim bool) bool {
	return if flavor == .windows { byte == `\\` || (!verbatim && byte == `/`) } else { byte == `/` }
}

fn drive_letter(byte u8) bool { return (byte >= `a` && byte <= `z`) || (byte >= `A` && byte <= `Z`) }

fn drive_identity(byte u8) string {
	upper := if byte >= `a` && byte <= `z` { byte - 32 } else { byte }
	return [upper].bytestr()
}

fn component_end(path &string, start int, flavor PathFlavor, verbatim bool) int {
	mut end := start
	for end < path.len && !path_separator((*path)[end], flavor, verbatim) { end++ }
	return end
}

// Keep roots/prefixes as components instead of comparing is_absolute flags.
// Rust normalizes only a disk-prefix letter's case; normal components, UNC
// server/share names, and verbatim identities retain their exact spelling.
fn lexical_path(path &string, flavor PathFlavor) LexicalPath {
	mut prefix := PathPrefixKind.absent
	mut prefix_end := 0
	mut identity := ''.to_owned()
	mut verbatim := false
	if flavor == .windows {
		if path.len >= 4 && path.starts_with('\\\\?\\') {
			verbatim = true
			if path.len >= 8 && (*path)[4..7] == 'UNC' && path_separator((*path)[7], flavor, false) {
				server_end := component_end(path, 8, flavor, true)
				share_start := if server_end < path.len { server_end + 1 } else { server_end }
				share_end := component_end(path, share_start, flavor, true)
				prefix_end = if share_end > share_start { share_end } else { server_end }
				prefix = .verbatim_unc
				server := (*path)[8..server_end]
				share := (*path)[share_start..share_end]
				identity = '${server.len}:${server}${share.len}:${share}'
			} else if path.len >= 6 && drive_letter((*path)[4]) && (*path)[5] == `:` && (path.len == 6 || (*path)[6] == `\\`) {
				prefix = .verbatim_disk
				prefix_end = 6
				identity = drive_identity((*path)[4])
			} else {
				prefix = .verbatim
				prefix_end = component_end(path, 4, flavor, true)
				identity = (*path)[4..prefix_end]
			}
		} else if path.len >= 2 && path_separator((*path)[0], flavor, false) && path_separator((*path)[1], flavor, false) {
			if path.len >= 4 && (*path)[2] == `.` && path_separator((*path)[3], flavor, false) {
				prefix = .device
				prefix_end = component_end(path, 4, flavor, false)
				identity = (*path)[4..prefix_end]
			} else {
				server_end := component_end(path, 2, flavor, false)
				share_start := if server_end < path.len { server_end + 1 } else { server_end }
				share_end := component_end(path, share_start, flavor, false)
				if server_end > 2 && share_end > share_start {
					prefix = .unc
					prefix_end = share_end
					server := (*path)[2..server_end]
					share := (*path)[share_start..share_end]
					identity = '${server.len}:${server}${share.len}:${share}'
				}
			}
		} else if path.len >= 2 && drive_letter((*path)[0]) && (*path)[1] == `:` {
			prefix = .disk
			prefix_end = 2
			identity = drive_identity((*path)[0])
		}
	}
	physical_root := prefix_end < path.len && path_separator((*path)[prefix_end], flavor, verbatim)
	implicit_root := prefix != .absent && prefix != .disk
	rooted := physical_root || implicit_root
	leading_current := !rooted && prefix_end < path.len && (*path)[prefix_end] == `.`
		&& (prefix_end + 1 == path.len || path_separator((*path)[prefix_end + 1], flavor, verbatim))
	parent_floor := prefix_end + if physical_root || leading_current { 1 } else { 0 }
	mut parts := []PathPart{}
	if prefix != .absent { parts << PathPart{ kind: .prefix, value: (*path)[..prefix_end], end: prefix_end } }
	mut index := prefix_end
	if physical_root { index++ }
	// Verbatim prefixes imply has_root even without a trailing separator, but
	// Components emits their RootDir only when that separator is physical.
	if physical_root || (implicit_root && !verbatim) {
		parts << PathPart{ kind: .root, value: path_separator_for(flavor), end: index }
	}
	for index < path.len {
		if path_separator((*path)[index], flavor, verbatim) { index++; continue }
		start := index
		index = component_end(path, start, flavor, verbatim)
		value := (*path)[start..index]
		if value == '.' {
			if verbatim || (prefix == .absent && !rooted && start == 0) { parts << PathPart{ kind: .current, value: value, end: index } }
		} else {
			parts << PathPart{ kind: if value == '..' { PathPartKind.parent } else { PathPartKind.normal }, value: value, end: index }
		}
	}
	return LexicalPath{ parts: parts, prefix: prefix, prefix_end: prefix_end, prefix_identity: identity, rooted: rooted, verbatim: verbatim, parent_floor: parent_floor }
}

fn path_components(path &string) []string {
	parsed := lexical_path(path, native_path_flavor())
	mut parts := []string{cap: parsed.parts.len}
	for part in parsed.parts { parts << part.value.clone() }
	return parts
}

fn path_starts_with(path &string, prefix &string) bool {
	return path_starts_with_for(path, prefix, native_path_flavor())
}

fn path_starts_with_for(path &string, prefix &string, flavor PathFlavor) bool {
	actual := lexical_path(path, flavor)
	expected := lexical_path(prefix, flavor)
	if expected.parts.len > actual.parts.len { return false }
	for index in 0 .. expected.parts.len {
		if actual.parts[index].kind != expected.parts[index].kind { return false }
		if expected.parts[index].kind == .prefix {
			if actual.prefix != expected.prefix || actual.prefix_identity != expected.prefix_identity { return false }
		} else if actual.parts[index].value != expected.parts[index].value { return false }
	}
	return true
}

// Unlike V os.is_abs_path, Rust requires a Windows prefix as well as a root.
// A root-only path such as \packages is joined onto the workspace's drive.
fn path_is_absolute_for(path &string, flavor PathFlavor) bool {
	parsed := lexical_path(path, flavor)
	return parsed.rooted && (flavor == .unix || parsed.prefix != .absent)
}

fn parent_path(path &string) ?string {
	return parent_path_for(path, native_path_flavor())
}

fn parent_path_for(path &string, flavor PathFlavor) ?string {
	parsed := lexical_path(path, flavor)
	if parsed.parts.len == 0 { return none }
	kind := parsed.parts[parsed.parts.len - 1].kind
	if kind == .root || kind == .prefix { return none }
	if parsed.parts.len == 1 { return ''.to_owned() }
	end := parsed.parts[parsed.parts.len - 2].end
	// Components::as_path keeps the leading drive-relative dot in its raw
	// remainder even though it is normalized away by forward iteration.
	return (*path)[..if end > parsed.parent_floor { end } else { parsed.parent_floor }]
}

// Rust PathBuf.push preserves lexical .. components except for verbatim paths.
fn path_join(base &string, components ...string) string {
	mut joined := base.clone()
	for component in components { joined = path_join_for(&joined, &component, native_path_flavor()) }
	return joined
}

fn path_join_for(base &string, component &string, flavor PathFlavor) string {
	left := lexical_path(base, flavor)
	right := lexical_path(component, flavor)
	if right.prefix != .absent || (flavor == .unix && right.rooted) { return component.clone() }
	if left.verbatim && component.len > 0 { return join_verbatim(&left, &right, flavor) }
	if right.rooted { return (*base)[..left.prefix_end] + *component }
	bare_drive := left.prefix == .disk && left.prefix_end == base.len
	needs_separator := base.len > 0 && !path_separator((*base)[base.len - 1], flavor, false) && !bare_drive
	return if needs_separator { *base + path_separator_for(flavor) + *component } else { *base + *component }
}

fn join_verbatim(left &LexicalPath, right &LexicalPath, flavor PathFlavor) string {
	mut parts := left.parts.clone()
	for part in right.parts {
		match part.kind {
			.root { parts.trim(1); parts << part }
			.current {}
			.parent {
				if parts.len > 0 && parts[parts.len - 1].kind == .normal {
					removed := parts.pop()
					drop_owned(removed)
				}
			}
			else { parts << part }
		}
	}
	mut result := ''.to_owned()
	mut needs_separator := false
	for part in parts {
		if needs_separator && part.kind != .root { result += path_separator_for(flavor) }
		result += part.value
		needs_separator = part.kind != .root
	}
	return result
}

fn path_file_name(path &string) string {
	parsed := lexical_path(path, native_path_flavor())
	if parsed.parts.len > 0 && parsed.parts[parsed.parts.len - 1].kind == .normal {
		return parsed.parts[parsed.parts.len - 1].value.clone()
	}
	return path.clone()
}

fn normalize_separators_for(path &string, flavor PathFlavor) string {
	return if flavor == .windows { path.replace('/', '\\') } else { path.clone() }
}
