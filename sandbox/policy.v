// SPDX-License-Identifier: GPL-3.0-or-later
module sandbox

// Ownership-taking equivalents of Rust's consuming policy builders.
pub fn (policy SandboxPolicy) merge(other SandboxPolicy) SandboxPolicy {
	return SandboxPolicy{
		fs:                   policy.fs.merge(other.fs)
		network:              policy.network.merge(other.network)
		allowed_unix_sockets: merge_unique_locations(policy.allowed_unix_sockets, other.allowed_unix_sockets)
	}
}

pub fn (policy SandboxPolicy) with_protected_paths(paths []HostFilesystemLocation) SandboxPolicy {
	mut result := policy
	result.fs.protected_paths = paths
	return result
}

pub fn (policy SandboxPolicy) with_protected_file_names(names []ProtectedFileName) SandboxPolicy {
	mut result := policy
	result.fs.protected_file_names = names
	return result
}

fn merge_unique[T](items []T, other []T) []T {
	mut result := items.clone()
	for item in other {
		if item !in result {
			result << item
		}
	}
	return result
}

// Equality of Linux locations is equality of captured inodes, not path text.
fn locations_equal(a &HostFilesystemLocation, b &HostFilesystemLocation) bool {
	x := a.captured.get()
	y := b.captured.get()
	if x.platform != y.platform {
		return false
	}
	if x.platform == .linux {
		return x.identity == y.identity
	}
	return x.canonical_path == y.canonical_path
}

fn merge_unique_locations(items []HostFilesystemLocation, other []HostFilesystemLocation) []HostFilesystemLocation {
	mut result := clone_locations(&items)
	for item in &other {
		mut found := false
		for old in &result {
			if locations_equal(item, old) {
				found = true
				break
			}
		}
		if !found {
			result << item.clone()
		}
	}
	return result
}

// Union and reduce to the minimal cover: nested locations are not bound twice.
// Like util::normalize_host_filesystem_locations, compare captured path names.
// Live inode ancestry is only used by overlap validation, never normalization.
pub fn normalize_host_filesystem_locations(locations []HostFilesystemLocation) []HostFilesystemLocation {
	mut result := []HostFilesystemLocation{}
	for location in &locations {
		mut covered := false
		for old in &result {
			if captured_path_is_within(location, old) {
				covered = true
				break
			}
		}
		if covered {
			continue
		}
		mut next := []HostFilesystemLocation{}
		for old in &result {
			if !captured_path_is_within(old, location) {
				next << old.clone()
			}
		}
		next << location.clone()
		result = clone_locations(&next)
	}
	return result
}

fn captured_path_is_within(location &HostFilesystemLocation, ancestor &HostFilesystemLocation) bool {
	value := location.captured.get()
	parent := ancestor.captured.get()
	if value.platform != parent.platform {
		return false
	}
	if value.platform == .unsupported {
		parts := raw_path_components(&value.raw_path)
		prefix := raw_path_components(&parent.raw_path)
		if prefix.len > parts.len {
			return false
		}
		for index, component in prefix {
			if parts[index] != component {
				return false
			}
		}
		return true
	}
	return component_prefix(&value.canonical_path, &parent.canonical_path,
		value.platform == .windows)
}

// Unsupported platforms retain raw POSIX paths. Rust Path::components ignores
// repeated separators and internal '.', preserves leading '.', and never folds '..'.
fn raw_path_components(path &string) []string {
	mut parts := []string{}
	if path.starts_with('/') {
		parts << '/'
	}
	for component in path.split('/') {
		if component.len == 0 || (component == '.' && parts.len > 0) {
			continue
		}
		parts << component.clone()
	}
	return parts
}

fn merge_locations(locations []HostFilesystemLocation, other []HostFilesystemLocation) []HostFilesystemLocation {
	mut all := clone_locations(&locations)
	for location in &other {
		all << location.clone()
	}
	return normalize_host_filesystem_locations(all)
}

pub fn validate_writable_paths_do_not_overlap_protected_paths(writable &[]HostFilesystemLocation, protected &[]HostFilesystemLocation) ! {
	for path in writable {
		for deny in protected {
			if location_is_within(path, deny) {
				return failure(.invalid_request, 'writable sandbox path `${*path.untrusted_raw_path()}` overlaps protected path `${*deny.untrusted_raw_path()}`')
			}
		}
	}
}

// Allowing wins; an ineffective deny entry must be rejected, never ignored.
pub fn validate_paths_disallowing_reads_have_effect(disallowing &[]HostFilesystemLocation, allowing &[]HostFilesystemLocation) ! {
	for deny in disallowing {
		for allow in allowing {
			if location_is_within(deny, allow) {
				return failure(.invalid_request, 'sandbox path disallowing reads `${*deny.untrusted_raw_path()}` lies inside path allowing reads `${*allow.untrusted_raw_path()}`')
			}
		}
	}
}

struct ReadRestrictions {
	denied  []HostFilesystemLocation
	allowed []HostFilesystemLocation
}

fn merge_read_restrictions(denied_a []HostFilesystemLocation, allowed_a []HostFilesystemLocation, denied_b []HostFilesystemLocation, allowed_b []HostFilesystemLocation) ReadRestrictions {
	mut kept_a := []HostFilesystemLocation{}
	mut kept_b := []HostFilesystemLocation{}
	for allow in allowed_a {
		if subtree_is_readable(&allow, &denied_b, &allowed_b) {
			kept_a << allow.clone()
		}
	}
	for allow in allowed_b {
		if subtree_is_readable(&allow, &denied_a, &allowed_a) {
			kept_b << allow.clone()
		}
	}
	return ReadRestrictions{
		denied:  merge_locations(denied_a, denied_b)
		allowed: merge_locations(kept_a, kept_b)
	}
}

pub fn subtree_is_readable(location &HostFilesystemLocation, denied &[]HostFilesystemLocation, allowed &[]HostFilesystemLocation) bool {
	for deny in denied {
		if location_is_within(deny, location) {
			return false
		}
		if location_is_within(location, deny) {
			mut visible := false
			for allow in allowed {
				if location_is_within(location, allow) {
					visible = true
					break
				}
			}
			if !visible {
				return false
			}
		}
	}
	return true
}

fn component_prefix(path &string, ancestor &string, windows bool) bool {
	p := if windows { path.replace('\\', '/') } else { path.clone() }
	a := if windows { ancestor.replace('\\', '/') } else { ancestor.clone() }
	root := a.trim_right('/')
	if root.len == 0 {
		return a.len == 0 || p.starts_with('/')
	}
	return p == root || p.starts_with(root + '/')
}

// All four cfg variants are represented explicitly so their semantics can be
// exercised on one host. The Linux variant never compares untrusted path text.
pub fn location_is_within(location &HostFilesystemLocation, ancestor &HostFilesystemLocation) bool {
	value := location.captured.get()
	parent := ancestor.captured.get()
	if value.platform != parent.platform {
		return false
	}
	return match value.platform {
		.linux { linux_location_is_equal_or_descendant(location, ancestor) }
		.macos { component_prefix(&value.canonical_path, &parent.canonical_path, false) }
		.windows { component_prefix(&value.canonical_path, &parent.canonical_path, true) }
		.unsupported { component_prefix(&value.raw_path, &parent.raw_path, false) }
	}
}

fn linux_location_is_equal_or_descendant(location &HostFilesystemLocation, ancestor &HostFilesystemLocation) bool {
	if locations_equal(location, ancestor) {
		return true
	}
	value := location.captured.get()
	parent_location := ancestor.captured.get()
	mut current := value.duplicate(value.fd) or {
		eprintln('failed to duplicate sandbox location fd while checking protected path overlap')
		return false
	}
	for {
		parent := value.open_parent(int(current.id)) or { return false }
		parent_identity := value.fd_identity(int(parent.id)) or {
			eprintln('failed to fstat parent fd while checking protected path overlap')
			return false
		}
		current_identity := value.fd_identity(int(current.id)) or {
			eprintln('failed to fstat current fd while checking protected path overlap')
			return false
		}
		ancestor_identity := parent_location.fd_identity(parent_location.fd) or {
			eprintln('failed to fstat protected fd while checking protected path overlap')
			return false
		}
		if parent_identity == ancestor_identity {
			return true
		}
		if parent_identity == current_identity {
			return false
		}
		current = parent
	}
	return false
}

// Unrestricted dominates only write grants. Protections still accumulate and
// readable exceptions survive only if both layers leave the subtree visible.
pub fn (policy SandboxFsPolicy) merge(other SandboxFsPolicy) SandboxFsPolicy {
	reads := merge_read_restrictions(policy.paths_disallowing_reads, policy.paths_allowing_reads,
		other.paths_disallowing_reads, other.paths_allowing_reads)
	restricted := policy.mode == .restricted && other.mode == .restricted
	writable := if restricted {
		merge_locations(policy.writable_paths, other.writable_paths)
	} else {
		[]HostFilesystemLocation{}
	}
	return SandboxFsPolicy{
		mode:                    if restricted { .restricted } else { .unrestricted }
		writable_paths:          writable
		protected_paths:         merge_locations(policy.protected_paths, other.protected_paths)
		protected_file_names:    merge_unique(policy.protected_file_names, other.protected_file_names)
		paths_disallowing_reads: reads.denied
		paths_allowing_reads:    reads.allowed
	}
}

// Blocked is the identity, unrestricted dominates, restricted grants union.
pub fn (policy SandboxNetPolicy) merge(other SandboxNetPolicy) SandboxNetPolicy {
	if policy.mode == .unrestricted || other.mode == .unrestricted {
		return SandboxNetPolicy{ mode: .unrestricted }
	}
	if policy.mode == .blocked {
		return other
	}
	if other.mode == .blocked {
		return policy
	}
	return SandboxNetPolicy{
		mode:                          .restricted
		allowed_domains:               merge_unique(policy.allowed_domains, other.allowed_domains)
		allowed_tcp_ports:             merge_unique(policy.allowed_tcp_ports, other.allowed_tcp_ports)
		allow_system_network_services: policy.allow_system_network_services || other.allow_system_network_services
	}
}
