// SPDX-License-Identifier: GPL-3.0-or-later
module sandbox

// Preparation owns its canonical/raw paths and the exact directories it made.
// Discard consumes it; merely dropping it does not remove an approved grant.
pub struct GrantableWriteDir {
	canonical string
	raw string
	eagerly_created []string
	platform Platform
	host NativeHost
}

pub fn prepare_write_dir(path &string, platform Platform, host NativeHost) !GrantableWriteDir {
	raw := path.clone()
	match platform {
		.linux, .windows {
			mut created := []string{}
			create_missing_dirs(path, platform, &host, mut created) or {
				// Roll back partial creation so a failure leaves no litter.
				for i := created.len - 1; i >= 0; i-- {
					host.remove_dir(&created[i]) or {}
				}
				return err
			}
			canonical := pinned_canonical_path(path, &host)!
			return GrantableWriteDir{
				canonical: canonical
				raw: raw
				eagerly_created: created
				platform: platform
				host: host
			}
		}
		.macos {
			return GrantableWriteDir{
				canonical: host.canonicalize_missing_leaf(path)
				raw: raw
				platform: platform
				host: host
			}
		}
		.unsupported {
			return failure(.unsupported_platform, 'granting a not-yet-existing write directory is not supported on this platform')
		}
	}
}

pub fn (grant &'a GrantableWriteDir) canonical_path['a]() &'a string {
	return &grant.canonical
}

pub fn (grant &'a GrantableWriteDir) untrusted_raw_path['a]() &'a string {
	return &grant.raw
}

pub fn (grant &GrantableWriteDir) finalize() ! {
	if grant.platform == .macos {
		grant.host.create_dir_all(&grant.canonical)!
	}
}

pub fn (grant GrantableWriteDir) discard() {
	// Only rmdir is permitted: nonempty directories and swapped-in symlinks
	// survive. Reverse order removes children before their created parents.
	for i := grant.eagerly_created.len - 1; i >= 0; i-- {
		grant.host.remove_dir(&grant.eagerly_created[i]) or {}
	}
}

struct PathComponent implements IClone {
	path string
	normal bool
}

// std::path::Component is a dependency. This adapter preserves lexical prefix,
// root, '.' and '..' components instead of canonicalizing an untrusted path.
fn path_components(path &string, windows bool) []PathComponent {
	text := if windows { path.replace('\\', '/') } else { path.clone() }
	mut result := []PathComponent{}
	mut current := ''
	mut rest := text.clone()
	if windows && rest.starts_with('//') {
		parts := rest[2..].split('/')
		if parts.len >= 2 {
			current = '//' + parts[0] + '/' + parts[1]
			result << PathComponent{path: current.clone(), normal: false}
			rest = parts[2..].join('/')
		}
	} else if windows && rest.len >= 2 && rest[1] == `:` {
		current = rest[..2]
		result << PathComponent{path: current.clone(), normal: false}
		rest = rest[2..]
		if rest.starts_with('/') {
			current += '/'
			rest = rest.trim_left('/')
		}
	} else if rest.starts_with('/') {
		current = '/'
		result << PathComponent{path: current.clone(), normal: false}
		rest = rest.trim_left('/')
	}
	for part in rest.split('/') {
		if part.len == 0 { continue }
		// Rust normalizes internal CurDir components but preserves leading '.'.
		if part == '.' && current.len > 0 { continue }
		if current.len > 0 && !current.ends_with('/') && !(windows && current.ends_with(':')) {
			current += '/'
		}
		current += part
		result << PathComponent{path: current.clone(), normal: part != '.' && part != '..'}
	}
	return result
}

pub fn create_missing_dirs(path &string, platform Platform, host &NativeHost, mut created []string) ! {
	for component in path_components(path, platform == .windows) {
		if !component.normal {
			continue
		}
		match host.create_dir(&component.path)! {
			.created { created << component.path.clone() }
			.already_exists {}
		}
	}
}

pub fn pinned_canonical_path(path &string, host &NativeHost) !string {
	// Linux adapters read the path through an O_PATH fd; Windows resolves
	// junctions and strips the extended-length prefix exactly as util does.
	return host.pinned_canonical_path(path)
}
