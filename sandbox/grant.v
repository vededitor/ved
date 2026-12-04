// SPDX-License-Identifier: GPL-3.0-or-later
module sandbox

// Preparation owns its canonical/raw paths and the exact directories it made.
// Discard consumes it; merely dropping it does not remove an approved grant.
pub struct GrantableWriteDir implements Drop {
mut:
	canonical       string
	raw             string
	eagerly_created []string
	platform        Platform
	host            NativeHost
}

fn (mut grant GrantableWriteDir) drop() {
	grant.canonical = ''
	grant.raw = ''
	grant.eagerly_created = []string{}
	grant.host = NativeHost{}
}

pub fn prepare_write_dir(path &string, platform Platform, host NativeHost) !GrantableWriteDir {
	raw := path.clone()
	match platform {
		.linux, .windows {
			mut created := []string{}
			create_missing_dirs(path, platform, &host, mut created) or {
				// Roll back partial creation so a failure leaves no litter.
				for i := created.len - 1; i >= 0; i-- {
					path_to_remove := created[i].clone()
					host.remove_dir(&path_to_remove) or {}
				}
				return err
			}
			canonical := pinned_canonical_path(path, &host)!
			return GrantableWriteDir{
				canonical:       canonical
				raw:             raw
				eagerly_created: created
				platform:        platform
				host:            host
			}
		}
		.macos {
			return GrantableWriteDir{
				canonical: host.canonicalize_missing_leaf(path)
				raw:       raw
				platform:  platform
				host:      host
			}
		}
		.unsupported {
			return error('granting a not-yet-existing write directory is not supported on this platform')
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
	mut owner := grant
	// Only rmdir is permitted: nonempty directories and swapped-in symlinks
	// survive. Reverse order removes children before their created parents.
	for i := owner.eagerly_created.len - 1; i >= 0; i-- {
		owner.host.remove_dir(&owner.eagerly_created[i]) or {}
	}
	owner.drop()
}

// The native path adapter supplies the accumulated PathBuf after each component
// and whether that component is Normal. Prefix/root/CurDir/ParentDir retain the
// exact host semantics, including Windows verbatim and UNC paths.
pub struct PathComponent implements IClone {
pub:
	path   string
	normal bool
}

pub fn create_missing_dirs(path &string, platform Platform, host &NativeHost, mut created []string) ! {
	for component in host.path_components(path, platform)! {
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
