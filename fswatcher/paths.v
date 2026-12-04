// SPDX-License-Identifier: GPL-3.0-or-later
module fswatcher

pub enum Platform {
	linux
	macos
	windows
	other
}

pub fn current_platform() Platform {
	$if linux {
		return .linux
	}
	$if macos {
		return .macos
	}
	$if windows {
		return .windows
	}
	return .other
}

pub enum UnicodeOperation {
	lowercase
	nfc_lowercase
}

pub struct PathRules implements Copy {
pub:
	platform         Platform = current_platform()
	unicode          fn (&string, UnicodeOperation) !string = missing_unicode
	simplify_windows fn (&string) !string                   = missing_windows_simplify
}

fn missing_windows_simplify(_ &string) !string {
	return error('fswatcher: connect util.paths/dunce Windows verbatim path simplification')
}

fn (rules &PathRules) sanitized(path &string, from_arc bool) !string {
	if rules.platform != .windows || !path.starts_with(r'\\?\') { return path.clone() }
	if from_arc && path.starts_with(r'\\?\UNC\') { return r'\\' + path[8..] }
	return rules.simplify_windows(path)
}

fn missing_unicode(_ &string, _ UnicodeOperation) !string {
	return error('fswatcher: connect Unicode full lowercase/NFC service for non-ASCII folded paths')
}

fn (rules &PathRules) lowercase(path &string, normalize bool) !string {
	if path.is_pure_ascii() { return path.to_lower_ascii() }
	return rules.unicode(path, if normalize { .nfc_lowercase } else { .lowercase })
}

fn (rules &PathRules) components(path &string) NativePathComponents {
	return native_path_components(path, rules.platform == .windows)
}

fn (rules &PathRules) normalized(path &string) string {
	components := rules.components(path)
	mut result := ''
	mut need_separator := false
	separator := if rules.platform == .windows { '\\' } else { '/' }
	for part in components.parts {
		if need_separator && part.kind != .root_dir { result += separator }
		if part.kind == .prefix && rules.platform == .windows {
			prefix := &components.prefix
			result += match prefix.kind {
				0 { r'\\?\' + prefix.first }
				1 { r'\\?\UNC\' + prefix.first + '\\' + prefix.second }
				2 { r'\\?\' + prefix.first + ':' }
				3 { r'\\.\' + prefix.first }
				4 { r'\\' + prefix.first + '\\' + prefix.second }
				5 { prefix.first + ':' }
				else { part.text.clone() }
			}
		} else if part.kind == .root_dir {
			result += separator
		} else {
			result += part.text
		}
		need_separator = match part.kind {
			.root_dir { false }
			.prefix { !components.prefix.drive }
			else { true }
		}
	}
	return result
}

fn (rules &PathRules) equal(left &string, right &string) bool {
	return path_compare_for_platform(left, right, rules.platform == .windows) == 0
}

fn (rules &PathRules) under(path &string, root &string) bool {
	left := rules.components(path)
	right := rules.components(root)
	if left.parts.len < right.parts.len { return false }
	for index in 0 .. right.parts.len {
		if left.parts[index].kind != right.parts[index].kind { return false }
		if left.parts[index].kind == .prefix {
			if native_prefix_compare(&left.prefix, &right.prefix) != 0 { return false }
		} else if left.parts[index].text != right.parts[index].text {
			return false
		}
	}
	return true
}

fn (rules &PathRules) ancestors(path &string) []string {
	mut result := []string{}
	mut current := path.clone()
	for {
		result << current.clone()
		parent := parent_path_for_platform(&current, rules.platform == .windows) or { break }
		current = parent
	}
	return result
}

pub fn path_depth(path &string, rules &PathRules) int { return rules.components(path).parts.len }

pub fn path_is_under(path &string, root &string, case_insensitive bool, rules &PathRules) !bool {
	if case_insensitive {
		lossy_path := lossy_utf8(path)
		lossy_root := lossy_utf8(root)
		lower_path := rules.lowercase(&lossy_path, false)!
		lower_root := rules.lowercase(&lossy_root, false)!
		return rules.under(&lower_path, &lower_root)
	}
	return rules.under(path, root)
}

pub enum WatchKeyKind {
	exact
	folded
}

pub struct WatchKey implements IClone {
pub:
	kind WatchKeyKind
	path string
}

pub fn exact(path &string, rules &PathRules) WatchKey {
	return WatchKey{ path: rules.normalized(path) }
}

pub fn folded_path(path &string, rules &PathRules) !string {
	normalized := rules.normalized(path)
	lossy := lossy_utf8(&normalized)
	return rules.lowercase(&lossy, rules.platform == .macos)
}

pub fn folded(path &string, rules &PathRules) !WatchKey {
	return WatchKey{ kind: .folded, path: folded_path(path, rules)! }
}

pub fn for_registration(path &string, case_insensitive bool, rules &PathRules) !WatchKey {
	return if case_insensitive { folded(path, rules)! } else { exact(path, rules) }
}

fn key_equal(left &WatchKey, right &WatchKey) bool {
	return left.kind == right.kind && left.path == right.path
}

fn key_less(left &WatchKey, right &WatchKey, rules &PathRules) bool {
	if left.kind != right.kind { return left.kind == .exact }
	return if left.kind == .exact {
		path_compare_for_platform(&left.path, &right.path, rules.platform == .windows) < 0
	} else {
		left.path < right.path
	}
}

pub fn ancestors_at_depths(path &string, depths &map[int]int, rules &PathRules) []string {
	mut output := []string{}
	for ancestor in rules.ancestors(path) {
		if path_depth(&ancestor, rules) in depths { output << ancestor.clone() }
	}
	return output
}
