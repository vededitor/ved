// SPDX-License-Identifier: GPL-3.0-or-later
module acpterminal

pub fn sandbox_creation_error(value &SandboxError) SandboxCreationError {
	return SandboxCreationError{
		kind:   match value.kind {
			.bwrap_not_found { SandboxCreationErrorKind.bwrap_not_found }
			.bwrap_setuid_rejected { SandboxCreationErrorKind.setuid_rejected }
			.sandbox_probe_failed { SandboxCreationErrorKind.sandbox_probe_failed }
			.other { SandboxCreationErrorKind.other }
		}
		detail: if value.kind == .other { value.msg() } else { '' }
	}
}

/// A short, user-facing explanation of why the sandbox couldn't be created,
/// suitable for display in the agent panel.
pub fn (value &SandboxCreationError) user_facing_message() string {
	return match value.kind {
		.bwrap_not_found {
			'No usable `bwrap` binary was found on your PATH. Install Bubblewrap to let the agent sandbox terminal commands.'
		}
		.setuid_rejected {
			'The only `bwrap` available is setuid-root, which Zed refuses to run. Install a non-setuid Bubblewrap to let the agent sandbox terminal commands.'
		}
		.sandbox_probe_failed {
			"`bwrap` is installed but couldn't create a sandbox, likely because unprivileged user namespaces are disabled on this system."
		}
		.other { value.detail.clone() }
	}
}

/// The slug of the sandboxing docs section that best explains how to resolve
/// this failure, for deep-linking from the UI. Pair with
/// `client::zed_urls::sandboxing_docs`.
pub fn (value &SandboxCreationError) docs_section(platform Platform) string {
	return match value.kind {
		// Both "no bwrap" and "only a setuid-root bwrap" are resolved by
		// installing a non-setuid Bubblewrap.
		.bwrap_not_found, .setuid_rejected { 'installing-bubblewrap' }
		// A failed probe on Linux is almost always disabled unprivileged
		// user namespaces, which the Ubuntu-specific section covers.
		.sandbox_probe_failed { 'installing-bubblewrap-ubuntu' }
		// Catch-all (includes Windows messages): point at the platform
		// overview for the current OS.
		.other {
			if platform == .windows { 'windows' } else { 'linux' }
		}
	}
}

/// Rebuild a user-approved write grant into an enforceable
/// [`sandbox::HostFilesystemLocation`].
///
/// When the grant carries a resolved canonical (the normal case, established at
/// approval time), the location is rebuilt via a verifying
/// [`sandbox::HostFilesystemLocation::reopen`] — the load-bearing step of the
/// TOCTOU fix. A legacy bare-string grant (no resolved canonical) falls back to
/// a fresh [`sandbox::HostFilesystemLocation::capture`].
pub fn granted_write_path_to_location(granted &GrantedWritePath, host Host) !FilesystemLocation {
	if canonical := granted.resolved {
		return host.reopen_location(granted.requested.clone(), canonical.clone())!
	}
	return host.capture_location(granted.requested.clone())!
}

/// Rebuild a grant for enforcement, or log and drop it (fail-closed) if it
/// can't be verified.
///
/// A failure here is frequently the symlink-TOCTOU defense firing: the grant's
/// canonical was redirected or replaced by a symlink since approval, so
/// [`sandbox::HostFilesystemLocation::reopen`] refuses it. That is a
/// security-relevant event, so it must be logged rather than silently
/// swallowed. The grant is dropped (the command runs without it) rather than
/// bound unverified.
///
/// Only for **display** policies (the sandbox-status UI), where a stale grant
/// should simply not be shown. Enforcement must not drop grants silently — a
/// command would run with less access than the user approved with no signal —
/// so [`SandboxWrap::to_policy`] uses the erroring
/// [`granted_write_path_to_location`] instead.
pub fn granted_write_path_to_location_or_log(granted &GrantedWritePath, host Host) ?FilesystemLocation {
	return granted_write_path_to_location(granted, host.clone()) or {
		host.log_warning('dropping sandbox write grant ${granted.requested}: ${err.msg()}')
		return none
	}
}

/// Whether the OS sandbox for this request can actually be created right now,
/// returning a structured [`SandboxCreationError`] when it can't.
///
/// The sandbox implementation never runs a command unsandboxed on its own —
/// it aborts if it can't create the sandbox. This lets a caller decide, up
/// front, whether to run sandboxed, fall back to an unsandboxed run
/// (fail-open), or refuse (fail-closed). It runs a brief probe subprocess on
/// Linux, so call it off the main thread. On platforms whose sandbox can't
/// fail to set up this way it always returns `Ok`.
pub fn (wrap &SandboxWrap) can_create_sandbox(host Host) ! {
	policy := wrap.to_policy(host.clone()) or {
		return SandboxCreationError{ kind: .other, detail: err.msg() }
	}
	host.can_create_sandbox(policy) or {
		if err is SandboxError { return sandbox_creation_error(&err) }
		return SandboxCreationError{ kind: .other, detail: err.msg() }
	}
}

/// Translate this request into the cross-platform [`sandbox::SandboxPolicy`].
///
/// This is the enforcement-policy construction point, so it **captures** each
/// grant as a [`sandbox::HostFilesystemLocation`] (pinning the inode / canonical
/// path) rather than passing a re-resolvable path.
///
/// This function has **no filesystem side effects**: it never creates paths,
/// and it **fails** (rather than silently narrowing the policy) when a
/// writable path or approved grant can't be captured — running anyway would
/// give the command silently less access than the model and user were told
/// it has. On Linux a writable grant that doesn't exist can't be captured
/// (bwrap can't bind a missing path); the sanctioned way to get a grant to a
/// new directory is the `create_directory` tool, which creates it (pinning
/// the inode) before the grant is recorded. On macOS a missing leaf still
/// canonicalizes, so such grants are captured directly.
///
/// It is used both by the side-effect-free [`Self::can_create_sandbox`] probe
/// and by real sandbox construction, and must behave identically.
///
/// A grant failure here can also be the symlink-TOCTOU defense firing: the
/// grant's canonical was redirected or replaced by a symlink since approval,
/// so the verifying reopen refuses it. Failing the command surfaces that
/// security-relevant event instead of running with the grant quietly
/// missing.
///
/// Protected paths, by contrast, are **best-effort**: we protect only the
/// ones that exist at creation time (`capture` succeeding *is* the existence
/// check), and silently drop the rest. Unlike a writable grant, a protection
/// can't be materialized — you can't pin the inode of a path that isn't
/// there — and there is an inherent, *accepted* loophole regardless: a
/// command in a non-git directory can `git init` and write hooks into a
/// `.git` that didn't exist when the sandbox was built. Since the protection
/// is defeatable that way no matter what, failing sandbox creation over a
/// currently-absent (or otherwise uncapturable) `.git` would only break
/// legitimate cases — non-git projects, single-file worktrees whose
/// synthesized `settings.json/.git` routes through a file — without closing
/// the hole. So we drop and move on.
pub fn (wrap &SandboxWrap) to_policy(host Host) !SandboxPolicy {
	mut protected := []FilesystemLocation{}
	for path in wrap.protected_paths {
		location := host.capture_location(path.clone()) or { continue }
		protected << location
	}
	mut writable := []FilesystemLocation{}
	if !wrap.allow_fs_write {
		// Project worktree paths are captured fresh; user-approved grants are
		// rebuilt via the verifying reopen (or captured when legacy bare
		// strings) through `granted_write_path_to_location`. A path that
		// can't be captured fails the whole construction (never created).
		for path in wrap.writable_paths {
			location := host.capture_location(path.clone()) or {
				return error('cannot capture writable sandbox path `${path}`: ${err.msg()}')
			}
			writable << location
		}
		for granted in wrap.extra_write_paths {
			location := granted_write_path_to_location(&granted, host.clone()) or {
				return error('cannot re-verify approved sandbox write grant `${granted.requested}` (if the directory was removed, remove the grant or recreate the directory): ${err.msg()}')
			}
			writable << location
		}
		// Dedupe to a minimal cover on the captured canonical paths, so a
		// grant nested under a worktree root (or another grant) is dropped
		// rather than bound redundantly.
		writable = host.normalize_locations(writable)
	}
	mut network := NetworkPolicy{}
	match wrap.network.kind {
		.none { network = NetworkPolicy{ kind: .blocked } }
		.all { network = NetworkPolicy{ kind: .unrestricted } }
		.restricted {
			network = NetworkPolicy{ kind: .restricted, allowed_domains: wrap.network.patterns.clone(), allow_system_network_services: true }
		}
	}
	return SandboxPolicy{
		fs:      FilesystemPolicy{ unrestricted: wrap.allow_fs_write, writable_paths: writable, protected_paths: protected }
		network: network
	}
}

enum PreparePhase {
	start
	wrapping
	complete
}

pub struct PrepareSandboxTask {
	host Host
mut:
	phase       PreparePhase
	invocations []Invocation
	wraps       []SandboxWrap
	sandbox     []Entity
	request     []Entity
}

/// Wrap `(program, args)` for sandboxed execution, returning the wrapped
/// invocation (program, argv, env) plus the live [`sandbox::Sandbox`] that must
/// be kept alive for the command's duration. When `sandbox_wrap` is `None` the
/// command is returned unchanged.
///
/// The sandbox owns the network proxy (for restricted-network policies) and any
/// per-command policy file; the env it returns already routes through that
/// proxy when applicable.
pub fn prepare_sandbox_wrap(program string, args []string, cwd ?string, wraps []SandboxWrap, env map[string]string, host Host) PrepareSandboxTask {
	assert wraps.len <= 1
	return PrepareSandboxTask{ host: host, invocations: [Invocation{ program: program, args: args, cwd: cwd, env: env }], wraps: wraps }
}

pub fn (mut task PrepareSandboxTask) cancel() {
	task.request = []Entity{}
	task.sandbox = []Entity{}
	task.invocations = []Invocation{}
	task.wraps = []SandboxWrap{}
	task.phase = .complete
}

pub fn (mut task PrepareSandboxTask) poll() !PreparedCommandPoll {
	return task.poll_inner() or {
		task.cancel()
		return err
	}
}

fn unwrapped_command(invocation Invocation) PreparedCommand {
	return PreparedCommand{ program: invocation.program, args: invocation.args, env: invocation.env }
}

fn take_wrapped_command(mut response WrappedInvocationPoll, sandbox []Entity) !PreparedCommand {
	if !response.ready || response.values.len != 1 {
		return error('sandbox wrap completed without an invocation')
	}
	invocation := response.values.pop()
	return PreparedCommand{ program: invocation.program, args: invocation.args, env: invocation.env, sandbox: sandbox }
}

fn (mut task PrepareSandboxTask) poll_inner() !PreparedCommandPoll {
	if task.phase == .complete { return PreparedCommandPoll{ ready: true } }
	if task.phase == .start {
		if task.wraps.len == 0 {
			invocation := task.invocations.pop()
			task.phase = .complete
			return PreparedCommandPoll{ ready: true, values: [unwrapped_command(invocation)] }
		}
		policy := task.wraps[0].to_policy(task.host.clone())!
		task.sandbox = [task.host.new_sandbox(policy)!]
		invocation := task.invocations.pop()
		task.request = [task.host.begin_sandbox_wrap(task.sandbox[0].clone(), invocation)!]
		task.wraps = []SandboxWrap{}
		task.phase = .wrapping
	}
	mut response := task.host.poll_sandbox_wrap(&task.request[0])!
	if !response.ready { return PreparedCommandPoll{} }
	owners := task.sandbox
	task.sandbox = []Entity{}
	command := take_wrapped_command(mut response, owners)!
	task.request = []Entity{}
	task.phase = .complete
	return PreparedCommandPoll{ ready: true, values: [command] }
}
