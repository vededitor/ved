// Zed crates/git_ui_core/src/created_worktrees.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module createdworktrees

import json2

// A persistent registry of git worktrees that Zed itself created.
//
// Thread archival deletes a worktree's directory from disk, so it must be
// certain the worktree was created by Zed rather than by the user. This
// module records each Zed-created worktree in the local database, keyed by
// its path (and remote host, for remote projects), along with the creation
// time of the worktree's git metadata directory at the time Zed created it.
//
// Before deleting a worktree, callers re-stat that directory and compare
// against the recorded time. A mismatch means the worktree was removed and
// recreated outside Zed, so deletion must be skipped. Every failure mode
// (no record, unreadable creation time, mismatched time) fails safe by
// leaving the directory untouched.
//
// Because the registry lives in the local database, worktrees created by a
// different Zed install (e.g. another release channel, or another machine
// connecting to the same remote host) are treated as manually created and
// never archived. That is intentional: when in doubt, don't delete.
pub const namespace = 'created_git_worktrees'
pub struct CreatedWorktreeRecord {
pub:
	created_at_seconds u64 @[required]
	created_at_subsec_nanos u32 @[required]
}
pub struct Timestamp {
pub:
	seconds i64
	nanos u32
}
pub enum LookupKind {
	found
	missing
	failed
	cancelled
}
pub struct Lookup {
pub:
	kind LookupKind
	timestamp Timestamp
	detail string
}
pub struct ReadResult {
pub:
	value ?string
}
// Sibling database and repository metadata lookup. Remote host keys are
// supplied by the remote connection options implementation.
pub interface RegistryHost {
mut:
	read(namespace &string,key &string) !ReadResult
	write(namespace &string,key string,value string) !
	delete(namespace &string,key string) !
	worktree_created_at(repo u64,path &string) Lookup
	warn(message &string)
}
pub fn record_key(path &string,remote ?string) !string {
	host := remote or { 'local' }
	// Paths cannot contain newlines in practice, so this separator is
	// unambiguous.
	// Reject newline-containing inputs rather than permit ambiguous keys.
	if host.contains('\n') || path.contains('\n') { return error('ambiguous worktree registry key') }
	return '${host}\n${*path}'
}
// Records that Zed created the worktree at worktree_path, along with the
// creation time of its git metadata directory.
pub fn record_created_worktree(path &string,remote ?string,created_at Timestamp,mut host RegistryHost) ! {
	if created_at.seconds < 0 || created_at.nanos >= 1000000000 { return error('worktree creation time predates the unix epoch or is invalid') }
	key := record_key(path,remote)!
	record := CreatedWorktreeRecord{created_at_seconds:u64(created_at.seconds),created_at_subsec_nanos:created_at.nanos}
	value := json2.encode(record)
	ns := namespace
	host.write(&ns,key,value)!
}
// Returns the recorded creation time for a worktree Zed created, or None
// if Zed has no record of creating it.
pub fn recorded_created_at(path &string,remote ?string,mut host RegistryHost) ?Timestamp {
	key := record_key(path,remote) or { return none }
	ns := namespace
	result := host.read(&ns,&key) or { message := err.msg(); host.warn(&message); return none }
	value := result.value or { return none }
	record := json2.decode[CreatedWorktreeRecord](value) or { message := err.msg(); host.warn(&message); return none }
	if record.created_at_seconds > u64(0x7fffffffffffffff) || record.created_at_subsec_nanos >= 1000000000 { return none }
	return Timestamp{seconds:i64(record.created_at_seconds),nanos:record.created_at_subsec_nanos}
}
// Looks up the creation time of a freshly created worktree's git metadata
// directory through the repository and records it in the registry.
//
// Failures are logged and swallowed: the worktree just won't be eligible
// for automatic archival.
pub fn record_created_worktree_for_repo(repo u64,path &string,remote ?string,mut host RegistryHost) {
	result := host.worktree_created_at(repo,path)
	match result.kind {
		.found {
			record_created_worktree(path,remote,result.timestamp,mut host) or { message := 'Failed to record created worktree ${*path}: ${err.msg()}'; host.warn(&message) }
		}
		.missing { message := 'Newly created worktree ${*path} not found on disk; it won\'t be eligible for automatic archival'; host.warn(&message) }
		.failed { message := 'Couldn\'t determine creation time for worktree ${*path}; it won\'t be eligible for automatic archival: ${result.detail}'; host.warn(&message) }
		.cancelled { message := 'Worktree creation time lookup was canceled for ${*path}'; host.warn(&message) }
	}
}
// Removes the record for a worktree, either because Zed deleted it or
// because the directory on disk turned out not to be the one Zed created.
pub fn forget_created_worktree(path &string,remote ?string,mut host RegistryHost) ! {
	key := record_key(path,remote)!
	ns := namespace
	host.delete(&ns,key)!
}
