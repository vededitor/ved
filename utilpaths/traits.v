// SPDX-License-Identifier: Apache-2.0
module utilpaths

// Native std::path::Path Ord and Hash remain precise standard-library leaves.
// The hasher is uniquely owned, and writes require an exclusive mutable borrow.
pub struct PathOrderHooks {
pub:
	compare fn (&Path, &Path) int = missing_path_order
}

fn missing_path_order(_ &Path, _ &Path) int { panic('missing std::path::Path::cmp adapter') }

pub struct HashHooks {
pub:
	path       fn (&NativeLease, &Path) = missing_path_hash
	option_u32 fn (&NativeLease, ?u32)  = missing_option_hash
}

fn missing_path_hash(_ &NativeLease, _ &Path) { panic('missing std::path::Path::hash adapter') }

fn missing_option_hash(_ &NativeLease, _ ?u32) { panic('missing Option<u32>::hash adapter') }

pub struct Hasher implements Owned {
pub:
	owner NativeLease
	hooks HashHooks
}

pub fn sanitized_compare(a &SanitizedPath, b &SanitizedPath, hooks PathOrderHooks) int {
	return hooks.compare(&a.shared.storage.get().path, &b.shared.storage.get().path)
}

pub fn sanitized_partial_compare(a &SanitizedPath, b &SanitizedPath, hooks PathOrderHooks) ?int {
	return sanitized_compare(a, b, hooks)
}

pub fn sanitized_hash(value &SanitizedPath, mut hasher Hasher) {
	hasher.hooks.path(&hasher.owner, &value.shared.storage.get().path)
}

pub fn position_hash(value &PathWithPosition, mut hasher Hasher) {
	hasher.hooks.path(&hasher.owner, &value.path)
	hasher.hooks.option_u32(&hasher.owner, value.row)
	hasher.hooks.option_u32(&hasher.owner, value.column)
}

// Explicit derived surfaces retain Rust's field names, field order and compact
// Debug spelling. Copy enums retain their ordinary V value-copy/equality rules.
pub fn clone_position(value &PathWithPosition) PathWithPosition {
	return PathWithPosition{ path: clone_path(&value.path), row: value.row, column: value.column }
}

fn option_u32_debug(value ?u32) string {
	if number := value { return 'Some(${number})' }
	return 'None'.clone()
}

pub fn position_debug(value &PathWithPosition, unicode UnicodeHooks) string {
	name := debug_os_string(&value.path.raw, value.path.style, unicode)
	row := option_u32_debug(value.row)
	column := option_u32_debug(value.column)
	return 'PathWithPosition { path: ${name}, row: ${row}, column: ${column} }'
}

pub fn clone_remote_path(value &RemotePathBuf) RemotePathBuf {
	return RemotePathBuf{ style: value.style, text: value.text.clone() }
}

pub fn remote_path_debug(value &RemotePathBuf, unicode UnicodeHooks) string {
	style := if value.style == .unix { 'Unix' } else { 'Windows' }
	text := debug_os_string(&value.text, .unix, unicode)
	return 'RemotePathBuf { style: ${style}, string: ${text} }'
}

pub fn normalize_error_debug(_ &NormalizeError) string { return 'NormalizeError'.clone() }

pub fn normalize_error_equal(_ &NormalizeError, _ &NormalizeError) bool { return true }

pub fn sort_order_default() SortOrder { return .default_order }

pub fn sort_order_debug(value SortOrder) string {
	return match value {
		.default_order { 'Default'.clone() }
		.upper { 'Upper'.clone() }
		.lower { 'Lower'.clone() }
		.unicode { 'Unicode'.clone() }
		.extension { 'Extension'.clone() }
	}
}

pub fn sort_mode_default() SortMode { return .directories_first }

pub fn sort_mode_debug(value SortMode) string {
	return match value {
		.directories_first { 'DirectoriesFirst'.clone() }
		.mixed { 'Mixed'.clone() }
		.files_first { 'FilesFirst'.clone() }
	}
}

pub fn clone_wsl_path(value &WslPath) WslPath {
	return WslPath{ distro: value.distro.clone(), path: value.path.clone() }
}

pub fn wsl_path_equal(a &WslPath, b &WslPath) bool {
	// OsString equality compares encoded bytes, not normalized Path components.
	return a.distro == b.distro && a.path == b.path
}

pub fn wsl_path_debug(value &WslPath, style PathStyle, unicode UnicodeHooks) string {
	distro := debug_os_string(&value.distro, .unix, unicode)
	name := debug_os_string(&value.path, style, unicode)
	return 'WslPath { distro: ${distro}, path: ${name} }'
}
