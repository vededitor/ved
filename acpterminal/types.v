// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/acp_thread/src/terminal.rs.
module acpterminal

import sync.arc
import json2

pub struct NativeLease implements Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

fn (mut lease NativeLease) drop() { lease.release(lease.id) }

pub struct Entity implements IClone {
mut:
	owner arc.Arc[NativeLease] @[required]
}

pub fn entity(id u64, release fn (u64)) Entity {
	return Entity{ owner: arc.new(NativeLease{ id: id, release: release }) }
}

pub fn (value &Entity) clone() Entity { return Entity{ owner: value.owner.clone() } }

pub fn (value &Entity) id() u64 { return value.owner.get().id }

pub fn (value &Entity) downgrade() WeakEntity {
	return WeakEntity{ id: value.id(), owner: value.owner.downgrade() }
}

pub struct WeakEntity implements IClone {
pub:
	id u64
mut:
	owner arc.Weak[NativeLease] @[required]
}

pub fn (value &WeakEntity) clone() WeakEntity {
	return WeakEntity{ id: value.id, owner: value.owner.clone() }
}

pub fn (value &WeakEntity) upgrade() ?Entity {
	return Entity{ owner: value.owner.upgrade() or { return none } }
}

pub enum Platform {
	unix
	windows
}

pub struct Metadata implements IClone {
pub:
	values map[string]json2.Any
}

pub enum PatchKind {
	undefined
	null_value
	value
}

// A zero-or-one value list preserves MaybeUndefined<T>'s distinct missing,
// explicit-null and owned-value cases without extracting an optional owner.
pub struct Patch[T] {
pub:
	kind   PatchKind
	values []T
}

pub struct TerminalExitStatus implements IClone {
pub:
	exit_code ?i64
	signal    ?string
	meta      []Metadata
}

pub struct V1ExitStatus implements IClone {
pub:
	exit_code ?u32
	signal    ?string
	meta      []Metadata
}

pub struct OsExitStatus {
pub:
	exit_code ?int
	signal    ?int
	success   bool
}

pub struct GrantedWritePath implements IClone {
pub:
	requested string
	resolved  ?string
}

/// Block all outbound network access.
/// Allow only hosts in this allowlist, enforced by routing HTTP/HTTPS
/// through an in-process proxy and confining the command to the proxy's
/// loopback port.
/// Allow unrestricted outbound network access.
pub enum NetworkAccessKind {
	none
	restricted
	all
}

pub struct SandboxNetworkAccess implements IClone {
pub:
	kind     NetworkAccessKind
	patterns []string
}

/// Request to run a terminal command inside an OS-level sandbox.
///
/// Passed to [`super::AcpThread::create_terminal`]. The actual sandboxing
/// mechanism is platform-specific (macOS Seatbelt; Linux Bubblewrap; Windows
/// Process Security Environment), so callers describe the *intent* with plain data
/// here rather than constructing platform-specific types directly.
///
/// Default is the fully-sandboxed run (no network, project-only writes).
/// Setting `network` / `allow_fs_write` requests a relaxation; the caller is
/// responsible for having obtained user approval before reaching this point.
pub struct SandboxWrap implements IClone {
pub:
	/// Directory subtrees the sandbox should allow writes to. Pass the
	/// project's worktree paths (and any per-command scratch directory)
	/// here — *not* the command's working directory, which is model-
	/// controlled and would let the model widen its own writable scope.
	writable_paths []string
	/// Additional write subtrees the user explicitly approved for this
	/// command (per-path write grants). Kept separate from `writable_paths`
	/// to make the trust boundary explicit: these originate from
	/// model-requested paths that passed a user-approval prompt. They are
	/// merged with `writable_paths` when generating the sandbox policy.
	///
	/// Each grant carries the canonical target it resolved to at approval
	/// time; enforcement rebuilds the location via a verifying reopen (see
	/// [`granted_write_path_to_location`]) rather than re-resolving the bare
	/// requested path, which closes a symlink TOCTOU.
	extra_write_paths []GrantedWritePath
	/// Outbound network access explicitly approved for this command.
	network SandboxNetworkAccess
	/// Additional paths that should remain readable but not writable, even when
	/// they fall under writable paths.
	protected_paths []string
	/// Allow unrestricted filesystem writes except for protected paths (ignores
	/// ordinary writable paths).
	allow_fs_write bool
}

pub enum SandboxErrorKind {
	bwrap_not_found
	bwrap_setuid_rejected
	sandbox_probe_failed
	other
}

pub struct SandboxError implements IError {
pub:
	kind   SandboxErrorKind
	detail string
}

pub fn (value &SandboxError) msg() string { return value.detail }

pub fn (_ &SandboxError) code() int { return 1 }

/// No usable `bwrap` binary was found on `PATH`.
/// The only `bwrap` found is setuid-root, which Zed refuses to run.
/// `bwrap` is present but couldn't set up the sandbox (typically because
/// unprivileged user namespaces are disabled).
/// Any other failure, with a human-readable description.
pub enum SandboxCreationErrorKind {
	bwrap_not_found
	setuid_rejected
	sandbox_probe_failed
	other
}

/// A structured, serializable reason the OS sandbox could not be created for a
/// command. Mirrors the Linux Bubblewrap failure modes (plus an `Other` catch-all,
/// which Windows uses); surfaced to the user
/// (and persisted in tool-call metadata) so the UI can
/// explain what went wrong.
pub struct SandboxCreationError implements IError, IClone {
pub:
	kind   SandboxCreationErrorKind
	detail string
}

pub fn (value &SandboxCreationError) msg() string { return value.user_facing_message() }

pub fn (_ &SandboxCreationError) code() int { return 1 }

/// The user disabled the sandbox for the rest of this thread, so the command
/// ran without one. This happens either when the user approved a
/// model-requested `unsandboxed: true` escape "for this thread", or when
/// they chose to run unsandboxed for the thread after a sandbox-creation
/// failure (in which case a preceding tool call's reason is
/// [`SandboxNotAppliedReason::CreationFailed`]).
pub enum SandboxNotAppliedKind {
	disabled_for_this_thread
	creation_failed
}

/// Why the OS sandbox was *not* applied to a terminal command, even though
/// sandboxing is active for the thread. Persisted in tool-call metadata so the
/// UI can explain the situation after the fact.
///
/// This is deliberately platform-agnostic — every variant exists on every
/// platform — so the serialized form stored in the thread database never
/// depends on which OS wrote it. Linux and Windows can fail to create a
/// sandbox (`CreationFailed`), and macOS can grow its own failure cases later
/// without a migration.
pub struct SandboxNotAppliedReason implements IClone {
pub:
	kind  SandboxNotAppliedKind
	error SandboxCreationError
}

// The original persisted variant is retained for compatibility with thread data.
/// The Linux or Windows sandbox could not be created for this command.
// Serialized under its original name so existing thread metadata still loads.
pub fn (reason &SandboxNotAppliedReason) serialized_variant() string {
	return if reason.kind == .creation_failed { 'ErrorLinuxWsl' } else { 'DisabledForThisThread' }
}

pub struct FilesystemLocation implements IClone {
pub:
	requested string
	canonical string
	pinned    Entity @[required]
}

pub struct FilesystemPolicy {
pub:
	unrestricted            bool
	writable_paths          []FilesystemLocation
	protected_paths         []FilesystemLocation
	protected_file_names    []string
	paths_disallowing_reads []string
	paths_allowing_reads    []string
}

pub enum NetworkPolicyKind {
	blocked
	restricted
	unrestricted
}

pub struct NetworkPolicy {
pub:
	kind                          NetworkPolicyKind
	allowed_domains               []string
	allowed_tcp_ports             []u16
	allow_system_network_services bool
}

pub struct SandboxPolicy {
pub:
	fs                   FilesystemPolicy
	network              NetworkPolicy
	allowed_unix_sockets []string
}

pub struct Invocation {
pub:
	program string
	args    []string
	env     map[string]string
	cwd     ?string
}

pub struct WrappedInvocationPoll {
pub:
	ready  bool
	values []Invocation
}

pub struct PreparedCommand {
pub:
	program string
	args    []string
	env     map[string]string
	/// The live sandbox kept alive for its per-command resources (the network proxy
	/// and, on macOS, the Seatbelt policy file) until the terminal exits.
	sandbox []Entity
}

pub struct PreparedCommandPoll {
pub:
	ready  bool
	values []PreparedCommand
}

pub enum DisplayCommandKind {
	unknown
	legacy_caption
	reported
}

pub struct DisplayTerminalState {
pub mut:
	command_kind DisplayCommandKind
	command_text []string
	meta         []Metadata
	output_meta  []Metadata
	/// Whether the agent accepts `terminal/cancel` for this terminal.
	can_cancel     bool
	legacy_created bool
	legacy_exited  bool
}

pub struct DisplayCapabilities {
pub:
	cancel_present bool
}

pub struct DisplayTerminalOutput {
pub:
	data []u8
	meta []Metadata
}

/// Terminal patches use decoded bytes; decoding and validating wire data belongs to the adapter.
pub struct DisplayTerminalPatch {
pub:
	command      Patch[string]
	cwd          Patch[string]
	output       Patch[DisplayTerminalOutput]
	exit_status  Patch[TerminalExitStatus]
	capabilities Patch[DisplayCapabilities]
	meta         Patch[Metadata]
}

/// Process snapshots are separate from agent-reported display output and wire response envelopes.
pub struct ProcessOutput implements IClone {
pub:
	output      string
	truncated   bool
	exit_status []TerminalExitStatus
}

pub struct TerminalOutput implements IClone {
pub:
	ended_at             i64
	exit_status          TerminalExitStatus
	content              string
	original_content_len int
	content_line_count   int
}

pub struct StringBorrow['a] implements Owned, Drop {
	source &'a ProcessOutput
mut:
	slots []&'a string
}

pub fn (view &StringBorrow['a]) value['a]() &'a string { return view.slots[0] }

fn (mut view StringBorrow['a]) drop['a]() { view.slots = []&'a string{} }

pub struct TerminalStringBorrow['a] implements Owned, Drop {
	source &'a Terminal
mut:
	slots []&'a string
}

pub fn (view &TerminalStringBorrow['a]) value['a]() &'a string { return view.slots[0] }

fn (mut view TerminalStringBorrow['a]) drop['a]() { view.slots = []&'a string{} }

pub struct DisplayCommandBorrow['a] implements Owned, Drop {
	source &'a DisplayTerminalState
mut:
	slots []&'a string
}

pub fn (view &DisplayCommandBorrow['a]) value['a]() &'a string { return view.slots[0] }

fn (mut view DisplayCommandBorrow['a]) drop['a]() { view.slots = []&'a string{} }

pub struct EntityBorrow['a] implements Owned, Drop {
	source &'a Terminal
mut:
	slots []&'a Entity
}

pub fn (view &EntityBorrow['a]) value['a]() &'a Entity { return view.slots[0] }

fn (mut view EntityBorrow['a]) drop['a]() { view.slots = []&'a Entity{} }

pub struct OutputBorrow['a] implements Owned, Drop {
	source &'a Terminal
mut:
	slots []&'a TerminalOutput
}

pub fn (view &OutputBorrow['a]) value['a]() &'a TerminalOutput { return view.slots[0] }

fn (mut view OutputBorrow['a]) drop['a]() { view.slots = []&'a TerminalOutput{} }

pub struct DisplayBorrow['a] implements Owned, Drop {
	source &'a Terminal
mut:
	slots []&'a DisplayTerminalState
}

pub fn (view &DisplayBorrow['a]) value['a]() &'a DisplayTerminalState { return view.slots[0] }

fn (mut view DisplayBorrow['a]) drop['a]() { view.slots = []&'a DisplayTerminalState{} }

pub struct EnvironmentPoll {
pub:
	ready  bool
	values []map[string]string
}

pub struct EntityPoll {
pub:
	ready  bool
	values []Entity
}

pub struct ProcessExitPoll {
pub:
	ready  bool
	values []OsExitStatus
}

pub struct EnvVar {
pub:
	key   string
	value string
}

pub struct ShellInvocation {
pub:
	program string
	args    []string
}

pub struct SpawnInTerminal {
pub:
	command string
	args    []string
	cwd     ?string
	env     map[string]string
}

// Native leases retain GPUI entities, captured filesystem locations, sandbox
// resources and cancellable tasks. Adapters own all by-value inputs and must
// release/cancel them when their returned lease is dropped. They may not retain
// a borrowed argument. The missing imported-module functions are this typed API.
pub interface Host {
	clone() Host
	platform() Platform
	now() i64
	capture_location(path string) !FilesystemLocation
	reopen_location(requested string, canonical string) !FilesystemLocation
	normalize_locations(locations []FilesystemLocation) []FilesystemLocation
	can_create_sandbox(policy SandboxPolicy) !
	new_sandbox(policy SandboxPolicy) !Entity
	begin_sandbox_wrap(sandbox Entity, invocation Invocation) !Entity
	poll_sandbox_wrap(request &Entity) !WrappedInvocationPoll
	drop_sandbox_background(sandbox Entity)
	new_markdown(text string, registry Entity) Entity
	replace_markdown(markdown &Entity, text string)
	wait_completed(terminal &Entity) Entity
	poll_completed(request &Entity) !ProcessExitPoll
	spawn_completion(task CompletionTask) Entity
	register_release(owner &Entity, handler ReleaseHandler)
	update_terminal(owner &WeakEntity, update CompletionUpdate) bool
	kill_active_task(terminal &Entity)
	terminal_content(terminal &Entity) string
	terminal_lines(terminal &Entity) int
	write_output(terminal &Entity, data &[]u8)
	replace_output(terminal &Entity, data &[]u8) !
	shrink_to_used(terminal &Entity)
	release_pty_resources(terminal &Entity)
	update_metadata(current &[]Metadata, patch Patch[Metadata]) []Metadata
	notify(owner &WeakEntity)
	signal_name(signal int) ?string
	begin_directory_environment(project &Entity, directory string) !Entity
	poll_environment(request &Entity) !EnvironmentPoll
	remote_system_shell(project &Entity) ?string
	default_system_shell_preferring_bash() string
	project_is_windows(project &Entity) bool
	build_shell(shell string, windows bool, redirect_stdin_to_null bool, command string, args []string) ShellInvocation
	begin_terminal(project &Entity, specification SpawnInTerminal) !Entity
	poll_terminal(request &Entity) !EntityPoll
	log_warning(message string)
}
