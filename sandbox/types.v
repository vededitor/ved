// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of crates/sandbox/src/sandbox.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module sandbox

import sync.arc

pub enum Platform {
	linux
	macos
	windows
	unsupported
}

pub enum FilesystemMode {
	unrestricted
	restricted
}

pub enum NetworkMode {
	unrestricted
	blocked
	restricted
}

pub enum ErrorKind {
	unsupported_platform = 1
	bwrap_not_found
	bwrap_setuid_rejected
	sandbox_probe_failed
	bridge_executable_unavailable
	unsupported_policy
	invalid_request
	io
	other
}

pub struct SandboxError {
pub:
	kind   ErrorKind
	detail string
}

pub fn (e &SandboxError) code() int {
	return int(e.kind)
}

pub fn (e &SandboxError) msg() string {
	return match e.kind {
		.unsupported_platform { 'sandboxing is not supported on this platform' }
		.bwrap_not_found { 'no usable `bwrap` binary was found on PATH' }
		.bwrap_setuid_rejected {
			'the only available `bwrap` is setuid-root, which Zed refuses to run'
		}
		.sandbox_probe_failed { '`bwrap` is present but failed to create a sandbox' }
		.bridge_executable_unavailable {
			'failed to resolve sandbox bridge executable: ${e.detail}'
		}
		else { e.detail.clone() }
	}
}

pub fn (e &SandboxError) str() string {
	return e.msg()
}

fn failure(kind ErrorKind, detail string) IError {
	return SandboxError{ kind: kind, detail: detail }
}

// A sandbox-side name conveys no authority over the host filesystem.
pub struct SandboxFilesystemLocation implements IClone, Drop {
mut:
	path string
}

fn (mut location SandboxFilesystemLocation) drop() {
	location.path = ''
}

pub fn new_sandbox_filesystem_location(path string) SandboxFilesystemLocation {
	return SandboxFilesystemLocation{ path: path }
}

pub fn sandbox_filesystem_location_from(path string) SandboxFilesystemLocation {
	return new_sandbox_filesystem_location(path)
}

pub fn (location &'a SandboxFilesystemLocation) as_path['a]() &'a string {
	return &location.path
}

pub fn (location SandboxFilesystemLocation) into_path_buf() string {
	return location.path
}

pub struct ProtectedFileName implements IClone, Drop {
mut:
	name string
}

fn (mut name ProtectedFileName) drop() {
	name.name = ''
}

pub fn new_protected_file_name(name string) !ProtectedFileName {
	mut problem := ''
	if name.len == 0 {
		problem = 'must not be empty'
	} else if name == '.' || name == '..' {
		problem = 'must not be `.` or `..`'
	} else if name.contains('/') {
		problem = 'must not contain `/`'
	} else if name.contains('\x00') {
		problem = 'must not contain a NUL byte'
	}
	if problem != '' {
		return failure(.invalid_request, 'invalid protected file name "${name}": ${problem}')
	}
	return ProtectedFileName{ name: name }
}

pub fn (name &'a ProtectedFileName) as_str['a]() &'a string {
	return &name.name
}

pub struct FileIdentity {
pub:
	device u64
	inode  u64
}

// A unique OS resource. Native adapters supply the matching destructor.
// A scalar native identifier alone is never treated as ownership.
pub struct NativeResource implements Drop {
pub mut:
	id      i64      = -1
	release fn (i64) = missing_release
}

fn (mut resource NativeResource) drop() {
	if resource.id >= 0 {
		id := resource.id
		resource.id = -1
		resource.release(id)
	}
	resource.release = missing_release
}

// The util module must obtain these paths and the Linux fd at capture time.
// canonical_path is never resolved again by the enforcement layer.
pub struct CapturedLocation implements Drop {
pub mut:
	platform       Platform
	raw_path       string
	canonical_path string
	identity       FileIdentity
	fd             int                      = -1
	duplicate      fn (int) !NativeResource = missing_duplicate
	open_parent    fn (int) !NativeResource = missing_parent
	fd_identity    fn (int) !FileIdentity   = missing_identity
	close          fn (i64)                 = missing_release
}

fn (mut location CapturedLocation) drop() {
	if location.platform == .linux && location.fd >= 0 {
		fd := location.fd
		location.fd = -1
		location.close(i64(fd))
	}
	location.raw_path = ''
	location.canonical_path = ''
	location.duplicate = missing_duplicate
	location.open_parent = missing_parent
	location.fd_identity = missing_identity
	location.close = missing_release
}

// Rust clones of HostFilesystemLocation share the pinned inode. Arc keeps that
// inode alive until the final clone dies; no re-resolution by raw path occurs.
pub struct HostFilesystemLocation {
	captured arc.Arc[CapturedLocation]
}

pub fn captured_location(location CapturedLocation) HostFilesystemLocation {
	return HostFilesystemLocation{ captured: arc.new(location) }
}

pub fn (location &HostFilesystemLocation) clone() HostFilesystemLocation {
	return HostFilesystemLocation{ captured: location.captured.clone() }
}

pub fn (location &'a HostFilesystemLocation) canonical_path['a]() &'a string {
	return &location.captured.get().canonical_path
}

pub fn (location &'a HostFilesystemLocation) untrusted_raw_path['a]() &'a string {
	return &location.captured.get().raw_path
}

fn clone_locations(locations &[]HostFilesystemLocation) []HostFilesystemLocation {
	mut result := []HostFilesystemLocation{cap: locations.len}
	for location in locations {
		result << location.clone()
	}
	return result
}

pub type ProtectedPaths = []HostFilesystemLocation

pub struct SandboxFsPolicy {
pub mut:
	mode                    FilesystemMode
	writable_paths          []HostFilesystemLocation
	protected_paths         []HostFilesystemLocation
	protected_file_names    []ProtectedFileName
	paths_disallowing_reads []HostFilesystemLocation
	paths_allowing_reads    []HostFilesystemLocation
}

pub fn (policy &SandboxFsPolicy) clone() SandboxFsPolicy {
	return SandboxFsPolicy{
		mode:                    policy.mode
		writable_paths:          clone_locations(&policy.writable_paths)
		protected_paths:         clone_locations(&policy.protected_paths)
		protected_file_names:    policy.protected_file_names.clone()
		paths_disallowing_reads: clone_locations(&policy.paths_disallowing_reads)
		paths_allowing_reads:    clone_locations(&policy.paths_allowing_reads)
	}
}

pub struct SandboxNetPolicy implements IClone {
pub:
	mode                          NetworkMode = .blocked
	allowed_domains               []string
	allowed_tcp_ports             []u16
	allow_system_network_services bool
}

pub struct SandboxPolicy {
pub mut:
	fs                   SandboxFsPolicy
	network              SandboxNetPolicy
	allowed_unix_sockets []HostFilesystemLocation
}

pub fn (policy &SandboxPolicy) clone() SandboxPolicy {
	return SandboxPolicy{
		fs:                   policy.fs.clone()
		network:              policy.network.clone()
		allowed_unix_sockets: clone_locations(&policy.allowed_unix_sockets)
	}
}

pub struct CommandAndArgs implements IClone {
pub:
	program string
	args    []string
	env     map[string]string
	cwd     ?string
}

// This is plain owning data. The Sandbox must outlive execution of the command.
pub struct WrappedCommand implements IClone {
pub:
	program string
	args    []string
	env     map[string]string
	cwd     ?string
}

pub struct FsSetup {
pub:
	allow_fs_write          bool
	writable_paths          []HostFilesystemLocation
	protected_paths         []HostFilesystemLocation
	protected_file_names    []ProtectedFileName
	paths_disallowing_reads []HostFilesystemLocation
	paths_allowing_reads    []HostFilesystemLocation
}

pub struct HostPattern implements IClone {
pub:
	canonical string
}

pub struct NetSetup implements IClone {
pub:
	mode                          NetworkMode
	allowlist                     []HostPattern
	allowed_tcp_ports             []u16
	allow_system_network_services bool
}

pub struct UpstreamProxy implements IClone {
pub:
	url      string
	no_proxy ?string
}

pub struct NetworkAccess {
pub:
	mode NetworkMode
	port u16
}

pub struct SandboxPermissions {
pub:
	network                       NetworkAccess
	allow_fs_write                bool
	allow_system_network_services bool
}

pub struct Invocation implements IClone {
pub:
	program string
	args    []string
}

pub struct CommandOutput implements IClone {
pub:
	exit_code int
	stdout    []u8
	stderr    []u8
}
