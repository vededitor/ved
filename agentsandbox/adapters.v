// SPDX-License-Identifier: GPL-3.0-or-later
// Typed boundaries for the sibling modules imported by agent/src/sandboxing.rs.
module agentsandbox

import sync.arc

pub enum Platform {
	macos
	linux
	windows
	other
}

pub struct Worktree implements IClone {
pub:
	abs_path             string
	root_repo_common_dir ?string
}

pub struct Repository implements IClone {
pub:
	dot_git_abs_path        string
	repository_dir_abs_path string
	common_dir_abs_path     string
}

// Native adapters take these snapshots under the source entity's read borrow.
pub struct Project implements IClone {
pub:
	worktrees            []Worktree
	repositories         []Repository
	is_local             bool
	windows_paths        bool
	remote_default_shell ?string
}

pub struct App {
pub:
	platform        Platform
	sandboxing_flag bool
	permissions     SandboxPermissions
}

pub struct GrantedWritePath implements IClone {
pub:
	requested     string
	canonical     string
	has_canonical bool
}

pub fn (path &'a GrantedWritePath) canonical_or_requested['a]() &'a string {
	if path.has_canonical { return &path.canonical }
	return &path.requested
}

// Services.parse_host supplies a validated, canonical imported HostPattern.
@[noinit]
pub struct HostPattern implements IClone {
pub:
	canonical string
}

// Only the imported parser implementation constructs parsed host patterns.
pub fn parsed_host_pattern(canonical string) HostPattern {
	return HostPattern{ canonical: canonical }
}

pub struct SandboxPermissions implements IClone {
pub:
	allow_unsandboxed  bool
	allow_fs_write_all bool
	allow_all_hosts    bool
	write_paths        []GrantedWritePath
	network_hosts      []string
}

pub struct DbSandboxGrants implements IClone {
pub:
	write_paths        []GrantedWritePath
	network_hosts      []string
	network_any_host   bool
	allow_fs_write_all bool
	unsandboxed        bool
	sandbox_fallback   bool
}

// Captured native identity stays pinned until the last Arc owner drops.
@[noinit]
pub struct NativeLocation implements Drop {
pub:
	canonical string
	token     u64
	release   fn (u64) @[required]
}

@[markused]
fn (mut native NativeLocation) drop() { native.release(native.token) }

@[noinit]
pub struct HostFilesystemLocation {
	native arc.Arc[NativeLocation]
}

pub fn captured_location(canonical string, token u64, release fn (u64)) HostFilesystemLocation {
	return HostFilesystemLocation{ native: arc.new(NativeLocation{ canonical: canonical, token: token, release: release }) }
}

pub fn (location &HostFilesystemLocation) clone() HostFilesystemLocation {
	return HostFilesystemLocation{ native: location.native.clone() }
}

pub fn (location &'a HostFilesystemLocation) canonical_path['a]() &'a string {
	return &location.native.get().canonical
}

pub fn (location &HostFilesystemLocation) weak_identity() arc.Weak[NativeLocation] {
	return location.native.downgrade()
}

pub enum NetworkPolicyKind {
	blocked
	restricted
	unrestricted
}

pub struct SandboxFsPolicy {
pub:
	unrestricted            bool
	writable_paths          []HostFilesystemLocation
	protected_paths         []HostFilesystemLocation
	protected_file_names    []string
	paths_disallowing_reads []HostFilesystemLocation
	paths_allowing_reads    []HostFilesystemLocation
}

pub struct SandboxNetPolicy implements IClone {
pub:
	kind                          NetworkPolicyKind
	allowed_domains               []string
	allowed_tcp_ports             []u16
	allow_system_network_services bool
}

pub struct SandboxPolicy {
pub:
	fs                   SandboxFsPolicy
	network              SandboxNetPolicy
	allowed_unix_sockets []string
}

// Required placeholders for imported sandbox/http_proxy/util/OS operations.
// No production implementation silently succeeds or grants access.
pub interface Services {
	capture(path string) !HostFilesystemLocation
	reopen(grant &GrantedWritePath) !HostFilesystemLocation
	normalize_locations(locations []HostFilesystemLocation) []HostFilesystemLocation
	merge_policies(first SandboxPolicy, second SandboxPolicy) SandboxPolicy
	attach_protected(policy SandboxPolicy, paths []HostFilesystemLocation) SandboxPolicy
	parse_host(raw &string) !HostPattern
	host_covers(granted &HostPattern, requested &HostPattern) bool
	path_is_within(path &string, root &string) bool
	join_path(root &string, child &string) string
	windows_system_shell() string
	default_system_shell_preferring_bash() string
	system_root() ?string
	shell_kind(shell &string, windows_paths bool) string
mut:
	warn(message string)
}
