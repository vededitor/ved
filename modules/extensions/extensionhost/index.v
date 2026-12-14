// SPDX-License-Identifier: GPL-3.0-or-later
module extensionhost

import encoding.utf8

pub fn remote_sync_retry_delay(attempts u64) u64 {
	power := if attempts > 30 { u64(30) } else { attempts }
	delay := remote_sync_retry_delay_ms * (u64(1) << power)
	return if delay > max_remote_sync_retry_delay_ms {
		max_remote_sync_retry_delay_ms
	} else {
		delay
	}
}

pub fn suppressed(id &string) bool {
	return *id in ['snippets', 'ruff', 'ty', 'basedpyright', 'basher', 'opencode', 'mistral-vibe',
		'auggie', 'stakpak', 'codebuddy', 'autohand-acp', 'corust-agent', 'factory-droid', 'qqcode']
}

pub fn schema_version_range() (int, int) { return 0, schema_current }

pub fn is_version_compatible(channel ReleaseChannel, extension &ExtensionMetadata, host &Host) !bool {
	version := extension.schema_version or { 0 }
	if schema_current < version { return false }
	if wasm := copy_option(extension.wasm_api_version) {
		if _ := parse_version(&wasm) {
			if !host.wasm_supported(channel, &wasm)! { return false }
		}
	}
	return true
}

pub struct Version implements IClone {
	major u64
	minor u64
	patch u64
	pre   []string
}

fn unsigned_decimal(text &string) !u64 {
	if text.len == 0 { return error('empty integer') }
	mut number := u64(0)
	for ch in text.bytes() {
		if ch < `0` || ch > `9` { return error('invalid integer') }
		digit := u64(ch - `0`)
		if number > (u64(18446744073709551615) - digit) / 10 { return error('integer overflow') }
		number = number * 10 + digit
	}
	return number
}

fn valid_identifiers(text &string, prerelease bool) ![]string {
	parts := text.split('.')
	for item in parts {
		if item.len == 0 { return error('empty semver identifier') }
		mut digits := true
		for ch in item.bytes() {
			if !(ch >= `0` && ch <= `9`) { digits = false }
			if !((ch >= `a` && ch <= `z`) || (ch >= `A` && ch <= `Z`) || (ch >= `0` && ch <= `9`) || ch == `-`) {
				return error('invalid semver identifier')
			}
		}
		if prerelease && digits && item.len > 1 && item[0] == `0` {
			return error('leading zero in numeric prerelease')
		}
	}
	return parts
}

pub fn parse_version(text &string) !Version {
	build_parts := text.split('+')
	if build_parts.len > 2 { return error('invalid semver build') }
	if build_parts.len == 2 { _ = valid_identifiers(&build_parts[1], false)! }
	core_and_pre := build_parts[0].split_nth('-', 2)
	parts := core_and_pre[0].split('.')
	if parts.len != 3 { return error('semver needs major.minor.patch') }
	mut numbers := []u64{}
	for item in parts {
		if item.len > 1 && item[0] == `0` { return error('semver leading zero') }
		numbers << unsigned_decimal(&item)!
	}
	pre := if core_and_pre.len == 2 {
		valid_identifiers(&core_and_pre[1], true)!
	} else {
		[]string{}
	}
	return Version{ major: numbers[0], minor: numbers[1], patch: numbers[2], pre: pre }
}

fn all_digits(text &string) bool {
	if text.len == 0 { return false }
	for ch in text.bytes() { if ch < `0` || ch > `9` { return false } }
	return true
}

pub fn compare_versions(a &Version, b &Version) int {
	if a.major != b.major { return if a.major < b.major { -1 } else { 1 } }
	if a.minor != b.minor { return if a.minor < b.minor { -1 } else { 1 } }
	if a.patch != b.patch { return if a.patch < b.patch { -1 } else { 1 } }
	if a.pre.len == 0 && b.pre.len == 0 { return 0 }
	if a.pre.len == 0 { return 1 }
	if b.pre.len == 0 { return -1 }
	for i in 0 .. if a.pre.len < b.pre.len { a.pre.len } else { b.pre.len } {
		left := &a.pre[i]
		right := &b.pre[i]
		if *left == *right { continue }
		ln := all_digits(left)
		rn := all_digits(right)
		if ln && rn && left.len != right.len { return if left.len < right.len { -1 } else { 1 } }
		if ln != rn { return if ln { -1 } else { 1 } }
		return if *left < *right { -1 } else { 1 }
	}
	return if a.pre.len == b.pre.len {
		0
	} else if a.pre.len < b.pre.len {
		-1
	} else {
		1
	}
}

pub struct RemoteSyncExtensions implements Owned, Drop {
mut:
	entries map[string]ExtensionIndexEntry
}

pub fn (index &ExtensionIndex) extensions_to_sync_to_remote() RemoteSyncExtensions {
	mut result := RemoteSyncExtensions{}
	mut ids := index.extensions.keys()
	ids.sort()
	for id in ids {
		if index.extensions[id].manifest.get().remote_load {
			result.insert_extension_and_language_dependencies(index, &id)
		}
	}
	return result
}

pub fn (mut result RemoteSyncExtensions) insert_extension_and_language_dependencies(index &ExtensionIndex, id &string) {
	if *id in result.entries { return }
	if *id !in index.extensions { return }
	result.entries[id.clone()] = index.extensions[*id].clone()
	manifest := index.extensions[*id].manifest.get()
	if !manifest.remote_load { return }
	for language in manifest.language_dependencies {
		if value := index.languages[language] {
			result.insert_extension_and_language_dependencies(index, &value.extension)
		}
	}
}

pub fn (result RemoteSyncExtensions) into_entries() map[string]ExtensionIndexEntry {
	mut owned := result
	defer { owned.drop() }
	return owned.entries.clone()
}

pub fn (result &RemoteSyncExtensions) contains(id &string) bool { return *id in result.entries }

fn sorted_extension_ids(index &ExtensionIndex) []string {
	mut ids := index.extensions.keys()
	ids.sort()
	return ids
}

fn sorted_strings[T](values &map[string]T) []string {
	mut keys := values.keys()
	keys.sort()
	return keys
}

fn extension_entry_equal(a &ExtensionIndexEntry, b &ExtensionIndexEntry) bool {
	return a.dev == b.dev && *a.manifest.get() == *b.manifest.get()
}

fn joined(style PathStyle, base &string, child &string) string {
	return join_path_for_platform(base, child, style == .windows)
}

fn filename(path &string, style PathStyle) ?string {
	parsed := native_path_components(path, style == .windows)
	if parsed.parts.len == 0 { return none }
	last := &parsed.parts[parsed.parts.len - 1]
	return if last.kind == .normal { ?string(last.text.clone()) } else { none }
}

fn strip_prefix(path &string, base &string, style PathStyle) ?string {
	left := native_path_components(base, style == .windows)
	right := native_path_components(path, style == .windows)
	if left.parts.len > right.parts.len { return none }
	for i in 0 .. left.parts.len {
		if left.parts[i].kind != right.parts[i].kind { return none }
		if left.parts[i].kind == .prefix {
			if native_prefix_compare(&left.prefix, &right.prefix) != 0 { return none }
		} else if left.parts[i].text != right.parts[i].text {
			return none
		}
	}
	if left.parts.len == right.parts.len { return '' }
	return path[right.parts[left.parts.len].start..].clone()
}

fn with_extension(path &string, extension &string, style PathStyle) string {
	name := filename(path, style) or { return path.clone() }
	mut stem := name.clone()
	if dot := name.last_index('.') {
		if dot > 0 { stem = name[..dot].clone() }
	}
	newname := stem + '.' + *extension
	if parent := parent_path_for_platform(path, style == .windows) {
		return joined(style, &parent, &newname)
	}
	return newname
}

fn relative_path(path &string, style PathStyle) !string {
	if !utf8.validate_str(*path) { return error('non utf-8 path') }
	if native_path_components(path, style == .windows).rooted {
		return error('absolute path not allowed: ${debug_string(path)}')
	}
	normalized := if style == .windows { path.replace('\\', '/') } else { path.clone() }
	mut parts := []string{}
	for part in normalized.split('/') {
		if part.len == 0 || part == '.' { continue }
		if part == '..' {
			if parts.len == 0 { return error('path is not relative: ${debug_string(path)}') }
			parts.delete_last()
			continue
		}
		parts << part.clone()
	}
	return parts.join('/')
}

fn debug_schema_path(name &string, meta &DebugAdapter, style PathStyle) !string {
	if path := copy_option(meta.schema_path) { return relative_path(&path, style) }
	root := 'debug_adapter_schemas'
	ext := 'json'
	file := with_extension(name, &ext, style)
	path := joined(style, &root, &file)
	return relative_path(&path, style)
}

@[markused]
pub fn (mut result RemoteSyncExtensions) drop() {
	result.entries = map[string]ExtensionIndexEntry{}
}
