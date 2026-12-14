// SPDX-License-Identifier: GPL-3.0-or-later
module windowspsec

// Turn the crate's filesystem/network intent into a PSEC 1.0 policy.
pub fn build_spec(fs &FsSetup, network NetworkAccess, mut host Host) ![]u8 {
	paths := policy_paths(fs, mut host)
	host.log_debug('[sandbox] PSEC policy: ${paths}, network ${network}')
	return encode_spec(&paths, network)
}

fn canonical_paths(locations &[]HostFilesystemLocation) []NativePath {
	mut result := []NativePath{cap: locations.len}
	for location in locations { result << location.windows_canonical_path.clone() }
	return result
}

fn is_within(path &NativePath, ancestors &[]NativePath, mut host Host) bool {
	for ancestor in ancestors { if host.path_starts_with(path, ancestor) { return true } }
	return false
}

fn retain_visible(paths &[]NativePath, denied &[]NativePath, allowing &[]NativePath, mut host Host) []NativePath {
	mut result := []NativePath{cap: paths.len}
	for path in paths {
		if !is_within(path, denied, mut host) || is_within(path, allowing, mut host) {
			result << path.clone()
		}
	}
	return result
}

// The paths that enforce `fs`. In PSEC the most specific path wins.
pub fn policy_paths(fs &FsSetup, mut host Host) PolicyPaths {
	writable := canonical_paths(&fs.writable_paths)
	protected := canonical_paths(&fs.protected_paths)
	denied := canonical_paths(&fs.paths_disallowing_reads)
	allowing := canonical_paths(&fs.paths_allowing_reads)
	roots := fixed_drive_roots(mut host)
	mut read_write := []NativePath{}
	if fs.allow_fs_write {
		// A read-write grant on a volume root doesn't apply to anything inside it.
		for root in &roots {
			directories := top_level_directories(root, mut host)
			for directory in &directories { read_write << directory.clone() }
		}
	} else {
		read_write = writable.clone()
	}
	// Reads are allowed everywhere. Like Bubblewrap, PSEC can only protect a path
	// that exists when the environment is created.
	mut read_only := roots.clone()
	for path in &protected {
		exists := host.try_exists(path) or { true }
		if exists { read_only << path.clone() }
	}
	// A path allowing reads gets the access the rest of the policy gives it.
	for path in &allowing {
		if (fs.allow_fs_write || is_within(path, &writable, mut host)) && !is_within(path, &protected, mut host) {
			read_write << path.clone()
		} else {
			read_only << path.clone()
		}
	}
	// A grant inside a denied path would override the deny, unless a path allowing
	// reads covers it.
	return PolicyPaths{
		read_write: retain_visible(&read_write, &denied, &allowing, mut host)
		read_only:  retain_visible(&read_only, &denied, &allowing, mut host)
		denied:     denied
	}
}

pub fn fixed_drive_roots(mut host Host) []NativePath {
	drives := host.logical_drives()
	mut roots := []NativePath{}
	for index in 0 .. 26 {
		if drives & (u32(1) << index) == 0 { continue }
		root := '${rune(`A` + index)}:\\'
		encoded := wide(&root)
		if host.drive_type(&encoded) == drive_fixed { roots << native_path(&root) }
	}
	return roots
}

pub fn top_level_directories(root &NativePath, mut host Host) []NativePath {
	entries := host.read_directory(root) or {
		host.log_warn('[sandbox] failed to list ${root.display()} for writable grants: ${err}')
		return []NativePath{}
	}
	mut directories := []NativePath{}
	for entry in &entries {
		if !entry.valid { continue }
		// Junctions such as `C:\Documents and Settings` report as symlinks and
		// are skipped; their targets are granted directly.
		kind := host.entry_file_type(entry) or { continue }
		if kind != .directory { continue }
		directory := host.canonicalize(&entry.path) or {
			host.log_warn('[sandbox] failed to resolve ${entry.path.display()} for writable grants: ${err}')
			continue
		}
		directories << directory
	}
	return directories
}

// The limit flags of the job containing this process, or `None` outside a job.
pub fn current_job_limits(mut host Host) ?u32 {
	return host.query_job_limits() or { return none }
}

pub fn wide(text &string) []u16 {
	mut units := []u16{cap: text.len + 1}
	for point in text.runes() {
		if point <= 0xffff {
			units << u16(point)
		} else {
			value := u32(point) - 0x10000
			units << u16(0xd800 | (value >> 10))
			units << u16(0xdc00 | (value & 0x3ff))
		}
	}
	units << u16(0)
	return units
}

pub fn native_path(text &string) NativePath {
	mut units := wide(text)
	units.pop()
	return NativePath{ units: units }
}

fn decode_utf16(units &[]u16, lossy bool) !string {
	mut points := []rune{cap: units.len}
	mut index := 0
	for index < units.len {
		unit := units[index]
		if unit >= 0xd800 && unit <= 0xdbff {
			if index + 1 < units.len && units[index + 1] >= 0xdc00 && units[index + 1] <= 0xdfff {
				points << rune(0x10000 + ((u32(unit) - 0xd800) << 10) + (u32(units[index + 1]) - 0xdc00))
				index += 2
				continue
			}
			if !lossy { return error('unpaired UTF-16 surrogate') }
			points << rune(0xfffd)
		} else if unit >= 0xdc00 && unit <= 0xdfff {
			if !lossy { return error('unpaired UTF-16 surrogate') }
			points << rune(0xfffd)
		} else {
			points << rune(unit)
		}
		index++
	}
	return points.string()
}

pub fn (path &NativePath) display() string {
	return decode_utf16(&path.units, true) or { panic(err) }
}

pub fn (path &NativePath) to_utf8() !string { return decode_utf16(&path.units, false) }
