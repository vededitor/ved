// SPDX-License-Identifier: GPL-3.0-or-later
module agentserverstore

import sync

// Rust's LazyLock owns one async mutex per installation directory for process
// lifetime. The short map lock never spans the async installation-mutex await.
__global (
	npx_mutex_cache      = map[string]Native{}
	npx_mutex_cache_lock = sync.new_mutex()
)

// Hold this exclusive lock while opening/removing lease files, so a cleanup
// cannot unlink the file between another process opening and locking it.
// BEGIN agent_server_store comment L1182
// Serializes taking and removing the leases in `base_dir` until the returned lock is
// END agent_server_store comment
// BEGIN agent_server_store comment L1183
// dropped, so that a lease file is never removed between being opened and locked.
// END agent_server_store comment
pub fn lock_installation_leases(host &Host, filesystem &Native, base_dir &string) !Native {
	path := path_join(host, [base_dir.clone(), installation_leases_lock_file_name])
	return lock_file(host, filesystem, &path, .lock_exclusive)
}

// BEGIN agent_server_store comment L137
// Keeps an installed agent version from being removed while an agent is running from it.
// END agent_server_store comment
// BEGIN agent_server_store comment L138
//
// END agent_server_store comment
// BEGIN agent_server_store comment L139
// The lease is a shared lock on a file next to the version's directory, so it is
// END agent_server_store comment
// BEGIN agent_server_store comment L140
// honored by every Zed process and released by the operating system if Zed crashes.
// END agent_server_store comment
pub fn acquire_installation_lease(host &Host, filesystem &Native, version_dir &string) !AgentInstallationLease {
	base_dir := parent_path(host, version_dir)!
	path := installation_lease_path(host, version_dir)!
	mut guard := lock_installation_leases(host, filesystem, &base_dir)!
	defer { guard.drop() }
	lease_guard := lock_file(host, filesystem, &path, .lock_shared)!
	return AgentInstallationLease{ path: path, locks: [lease_guard] }
}

// BEGIN agent_server_store comment L1209
// These go first so that a version retired again doesn't collide with them.
// END agent_server_store comment
pub fn remove_stale_versioned_archive_cache_dirs(host &Host, filesystem &Native, base_dir &string, current &string) ! {
	stale := stale_archive_cache_entries(host, filesystem, base_dir, current)!
	// Remove old retired names first so newly retired versions cannot collide.
	remove_retired_archive_cache_dirs(host, filesystem, &stale.retired_dirs)
	remove_orphaned_installation_leases(host, filesystem, base_dir, &stale.orphaned_lease_paths)!
	remove_unleased_archive_cache_dirs(host, filesystem, base_dir, &stale.version_dirs)!
}

// BEGIN agent_server_store comment L1228
// A version that can't be retired must not keep the others on disk.
// END agent_server_store comment
// BEGIN agent_server_store comment L1238
// Launching an agent waits for the lock on the leases, and deleting a version can
// END agent_server_store comment
// BEGIN agent_server_store comment L1239
// take a while, so the versions are deleted only after the lock is released.
// END agent_server_store comment
pub fn remove_unleased_archive_cache_dirs(host &Host, filesystem &Native, base_dir &string, versions &[]string) ! {
	if versions.len == 0 { return }
	mut retired := []string{}
	{
		mut guard := lock_installation_leases(host, filesystem, base_dir)!
		defer { guard.drop() }
		for version in versions {
			result := retire_unleased_archive_cache_dir(host, filesystem, version) or {
				// One failure must not prevent other unused versions being retired.
				host.log(.log_error, err.msg())
				continue
			}
			if result.present { retired << result.value.clone() }
		}
	}
	// Starting an agent needs the leases lock. Slow recursive deletion happens
	// after releasing it, never while blocking all new agent launches.
	remove_retired_archive_cache_dirs(host, filesystem, &retired)
}

// The caller holds the common leases lock. An exclusive version lease succeeds
// only when no agent process still retains a shared lease for this installation.
// BEGIN agent_server_store comment L1244
// Moves `version_dir` aside unless an agent is still running from it, and returns where
// END agent_server_store comment
// BEGIN agent_server_store comment L1245
// it was moved to. The installation leases must be locked.
// END agent_server_store comment
// BEGIN agent_server_store comment L1263
// A lease file that stays behind is removed as an orphan by a later cleanup.
// END agent_server_store comment
pub fn retire_unleased_archive_cache_dir(host &Host, filesystem &Native, version &string) !OptionalString {
	lease_path := installation_lease_path(host, version)!
	mut guards := try_lock_file(host, filesystem, &lease_path)!
	if guards.len == 0 {
		host.log(.log_info, 'keeping ${rust_debug_path(host, version)}: an agent is still running from it')
		return OptionalString{}
	}
	defer { guards.clear() }
	retired := retired_archive_cache_dir(host, version)!
	host.call(&Call{ op: .rename, resource: filesystem.id(), path: version.clone(), other_path: retired.clone() }) or {
		return error('retiring stale archive cache directory ${rust_debug_path(host, version)}: ${err}')
	}
	// Failure leaves an orphan lease for a future cleanup; the version has
	// already been retired, so its deletion should still proceed.
	host.call(&Call{ op: .remove_file, resource: filesystem.id(), path: lease_path.clone() }) or {
		host.log(.log_error, 'removing ${rust_debug_path(host, &lease_path)}: ${err}')
	}
	return some_string(retired)
}

pub fn remove_retired_archive_cache_dirs(host &Host, filesystem &Native, retired &[]string) {
	for path in retired {
		host.call(&Call{ op: .remove_dir, resource: filesystem.id(), path: path.clone(), recursive: true, ignore_if_not_exists: true }) or {
			host.log(.log_error, 'removing retired archive cache directory ${rust_debug_path(host, path)}: ${err}')
		}
	}
}

pub fn remove_orphaned_installation_leases(host &Host, filesystem &Native, base_dir &string, paths &[]string) ! {
	if paths.len == 0 { return }
	mut guard := lock_installation_leases(host, filesystem, base_dir)!
	defer { guard.drop() }
	for path in paths {
		remove_orphaned_installation_lease(host, filesystem, path) or { host.log(.log_error, err.msg()) }
	}
}

// The caller owns the common leases lock throughout this operation.
// BEGIN agent_server_store comment L1304
// The installation leases must be locked.
// END agent_server_store comment
// BEGIN agent_server_store comment L1310
// The version is being installed.
// END agent_server_store comment
// BEGIN agent_server_store comment L1313
// The version may have been installed since the lease files were listed.
// END agent_server_store comment
pub fn remove_orphaned_installation_lease(host &Host, filesystem &Native, path &string) ! {
	mut guards := try_lock_file(host, filesystem, path)!
	// An in-progress installation already holds a shared lease.
	if guards.len == 0 { return }
	defer { guards.clear() }
	version := leased_version_dir(host, path)
	// Recheck after locking: the version may have appeared since read_dir.
	if version.present && is_dir(host, filesystem, &version.value)! { return }
	host.call(&Call{ op: .remove_file, resource: filesystem.id(), path: path.clone() }) or {
		return error('removing ${rust_debug_path(host, path)}: ${err}')
	}
}

// BEGIN agent_server_store comment L1194
// Versions installed before the current one.
// END agent_server_store comment
// BEGIN agent_server_store comment L1196
// Lease files without a version. They are left by a failed installation, or by a
// END agent_server_store comment
// BEGIN agent_server_store comment L1197
// Zed build that removes versions without taking leases.
// END agent_server_store comment
// BEGIN agent_server_store comment L1199
// Versions that an interrupted cleanup retired but didn't finish deleting.
// END agent_server_store comment
// BEGIN agent_server_store comment L1377
// Only remove directories that predate the current version's directory.
// END agent_server_store comment
// BEGIN agent_server_store comment L1378
// This avoids racing with a concurrent extraction of a different version
// END agent_server_store comment
// BEGIN agent_server_store comment L1379
// that finished after we cached the current version's mtime.
// END agent_server_store comment
pub fn stale_archive_cache_entries(host &Host, filesystem &Native, base_dir &string, current &string) !StaleArchiveCacheEntries {
	mut stale := StaleArchiveCacheEntries{}
	current_name := file_name(host, current)
	if !current_name.present { return stale }
	current_metadata := metadata(host, filesystem, current) or { return error('reading metadata for ${rust_debug_path(host, current)}: ${err}') }
	if !current_metadata.present {
		return error('missing metadata for ${rust_debug_path(host, current)}')
	}
	mut entries := open_directory(host, filesystem, base_dir) or { return error('reading archive cache directory ${rust_debug_path(host, base_dir)}: ${err}') }
	defer { entries.drop() }
	for {
		next := next_directory_entry(host, &entries) or { return error('reading entry in ${rust_debug_path(host, base_dir)}: ${err}') }
		if !next.present { break }
		entry := next.value.clone()
		name := file_name(host, &entry)
		if !name.present || name.value == current_name.value { continue }
		retired := name.value.starts_with(retired_archive_cache_dir_prefix)
		if !retired && !name.value.starts_with(versioned_archive_cache_dir_prefix) { continue }
		data := metadata(host, filesystem, &entry) or {
			host.log(.log_error, err.msg())
			continue
		}
		if !data.present { continue }
		if retired {
			if data.is_dir { stale.retired_dirs << entry.clone() }
			continue
		}
		if !data.is_dir {
			version := leased_version_dir(host, &entry)
			if version.present && !is_dir(host, filesystem, &version.value)! {
				stale.orphaned_lease_paths << entry.clone()
			}
			continue
		}
		// A concurrent extraction can finish after current_mtime was read. Only
		// strictly older directories are eligible; equal and newer ones survive.
		if !mtime_bad_is_greater_than(current_metadata, data) { continue }
		stale.version_dirs << entry.clone()
	}
	return stale
}

pub fn npx_install_lock(host &Host, install_dir &string) !Native {
	npx_mutex_cache_lock.lock()
	defer { npx_mutex_cache_lock.unlock() }
	if *install_dir in npx_mutex_cache { return npx_mutex_cache[*install_dir].clone() }
	reply := host.call(&Call{ op: .new_async_mutex })!
	owner := adopt_native(host, .async_mutex, reply.id)
	npx_mutex_cache[install_dir.clone()] = owner.clone()
	return owner
}

pub fn lock_npx_install_mutex(mutex &Native) !Native {
	owner := mutex.core.get()
	reply := owner.host.call(&Call{ op: .lock_async_mutex, resource: owner.id })!
	return adopt_native(&owner.host, .npx_install_mutex, reply.id)
}

// Borrow the whole array so its element remains an immutable loan throughout
// acquisition. Taking an address directly from a mutable V array is disallowed.
fn lock_retained_npx_install_mutex(owners &[]Native) !Native {
	for owner in owners { return lock_npx_install_mutex(owner) }
	return error('missing retained npm installation mutex')
}

pub fn install_npx_package(host &Host, node &Native, install_dir &string, package_spec &string) ! {
	host.call(&Call{
		op:       .run_npm
		resource: node.id()
		path:     install_dir.clone()
		text:     'install'
		strings:  [
			package_spec.clone(),
			'--save-exact',
		]
	})!
}

// BEGIN agent_server_store comment L1771
// npm keeps metadata and in-progress extractions in dot-prefixed entries.
// END agent_server_store comment
pub fn npm_package_dir_entries(host &Host, filesystem &Native, dir &string) ![]string {
	mut entries := open_directory(host, filesystem, dir) or { return error('reading ${rust_debug_path(host, dir)}: ${err}') }
	defer { entries.drop() }
	mut directories := []string{}
	for {
		next := next_directory_entry(host, &entries) or { return error('reading entry in ${rust_debug_path(host, dir)}: ${err}') }
		if !next.present { break }
		entry := next.value.clone()
		name := file_name(host, &entry)
		// npm's hidden metadata and in-progress extractions are not packages.
		if name.present && !name.value.starts_with('.') && is_dir(host, filesystem, &entry)! {
			directories << entry.clone()
		}
	}
	return directories
}

// Node falls back to index.js without package.json. npm may trust its hidden
// lockfile and leave such partial extractions untouched, so repair them locally.
// BEGIN agent_server_store comment L1734
// Returns the first top-level package directory in `node_modules` that has no package.json.
// END agent_server_store comment
// BEGIN agent_server_store comment L1735
//
// END agent_server_store comment
// BEGIN agent_server_store comment L1736
// Node resolves such a package to `index.js`, so the agent fails to start with
// END agent_server_store comment
// BEGIN agent_server_store comment L1737
// `ERR_MODULE_NOT_FOUND`. `npm install` doesn't repair this on its own when it trusts its
// END agent_server_store comment
// BEGIN agent_server_store comment L1738
// hidden lockfile (`node_modules/.package-lock.json`) over the package folders.
// END agent_server_store comment
pub fn find_incomplete_npm_package(host &Host, filesystem &Native, modules_dir &string) !OptionalString {
	mut directories := []string{}
	for entry in npm_package_dir_entries(host, filesystem, modules_dir)! {
		name := file_name(host, &entry)
		if name.present && name.value.starts_with('@') {
			directories << npm_package_dir_entries(host, filesystem, &entry)!
		} else {
			directories << entry.clone()
		}
	}
	for directory in directories {
		manifest := path_join(host, [directory.clone(), 'package.json'])
		if !is_file(host, filesystem, &manifest)! { return some_string(directory.clone()) }
	}
	return OptionalString{}
}

// Mirrors the existing zedfs.MTime comparison without truncating native epoch
// seconds/nanoseconds into a signed nanosecond count.
pub fn mtime_bad_is_greater_than(first Metadata, second Metadata) bool {
	if first.mtime_before_epoch != second.mtime_before_epoch { return !first.mtime_before_epoch }
	comparison := if first.mtime_seconds < second.mtime_seconds {
		-1
	} else if first.mtime_seconds > second.mtime_seconds {
		1
	} else if first.mtime_nanos < second.mtime_nanos {
		-1
	} else if first.mtime_nanos > second.mtime_nanos {
		1
	} else {
		0
	}
	return if first.mtime_before_epoch { comparison < 0 } else { comparison > 0 }
}
