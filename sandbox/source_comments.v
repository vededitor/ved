// SPDX-License-Identifier: GPL-3.0-or-later
// Complete indexed production comment preservation; original text follows each marker.
// The following V documentation lines adapt Rust names and ownership terminology.
module sandbox

// sandbox.rs:L1:C001
// //! Cross-platform sandboxing for commands run on behalf of the agent.
// V documentation: Cross-platform sandboxing for commands run on behalf of the agent.

// sandbox.rs:L2:C002
// //!
// V documentation: 

// sandbox.rs:L3:C003
// //! The public API is intentionally platform-neutral. Internally, macOS uses
// V documentation: The public API is intentionally platform-neutral. Internally, macOS uses

// sandbox.rs:L4:C004
// //! Seatbelt (`sandbox-exec`), Linux uses Bubblewrap (`bwrap`), and Windows uses
// V documentation: Seatbelt (`sandbox-exec`), Linux uses Bubblewrap (`bwrap`), and Windows uses

// sandbox.rs:L5:C005
// //! a Process Security Environment (an AppContainer). Restricted-network policies are enforced by an
// V documentation: a Process Security Environment (an AppContainer). Restricted-network policies are enforced by an

// sandbox.rs:L6:C006
// //! in-process HTTP/HTTPS proxy (the `http_proxy` crate) that this crate
// V documentation: in-process HTTP/HTTPS proxy (the `http_proxy` crate) that this crate

// sandbox.rs:L7:C007
// //! constructs and owns; callers only describe intent via [`SandboxPolicy`].
// V documentation: constructs and owns; callers only describe intent via `SandboxPolicy`.

// sandbox.rs:L44:C008
// /// A path *inside the sandbox* — i.e. where a host location is exposed in the
// V documentation: A path *inside the sandbox* — i.e. where a host location is exposed in the

// sandbox.rs:L45:C009
// /// sandboxed process's view of the filesystem (for example, a bind-mount
// V documentation: sandboxed process's view of the filesystem (for example, a bind-mount

// sandbox.rs:L46:C010
// /// destination on Linux).
// V documentation: destination on Linux).

// sandbox.rs:L47:C011
// ///
// V documentation: 

// sandbox.rs:L48:C012
// /// Unlike [`HostFilesystemLocation`], this needs no hardening and is just a thin
// V documentation: Unlike `HostFilesystemLocation`, this needs no hardening and is just a thin

// sandbox.rs:L49:C013
// /// wrapper around a [`PathBuf`]. It only names a location within the sandbox's
// V documentation: wrapper around a `string`. It only names a location within the sandbox's

// sandbox.rs:L50:C014
// /// own namespace: the worst a tampered sandbox-side path can do is expose the
// V documentation: own namespace: the worst a tampered sandbox-side path can do is expose the

// sandbox.rs:L51:C015
// /// (already-granted) host files at a *different* path inside the sandbox — it can
// V documentation: (already-granted) host files at a *different* path inside the sandbox — it can

// sandbox.rs:L52:C016
// /// never widen which host files are reachable. It is therefore fine to build one
// V documentation: never widen which host files are reachable. It is therefore fine to build one

// sandbox.rs:L53:C017
// /// from an ordinary, even attacker-influenced, path.
// V documentation: from an ordinary, even attacker-influenced, path.

// sandbox.rs:L58:C018
// /// Name a location inside the sandbox's filesystem view.
// V documentation: Name a location inside the sandbox's filesystem view.

// sandbox.rs:L63:C019
// /// The in-sandbox path. Safe to read: this is not a trusted host identity.
// V documentation: The in-sandbox path. Safe to read: this is not a trusted host identity.

// sandbox.rs:L68:C020
// /// Consume this wrapper, yielding the underlying in-sandbox path.
// V documentation: Consume this wrapper, yielding the underlying in-sandbox path.

// sandbox.rs:L80:C021
// /// What a command is allowed to do, expressed as intent. This is the entire
// V documentation: What a command is allowed to do, expressed as intent. This is the entire

// sandbox.rs:L81:C022
// /// public configuration surface; how each policy is enforced (Seatbelt rules,
// V documentation: public configuration surface; how each policy is enforced (Seatbelt rules,

// sandbox.rs:L82:C023
// /// Bubblewrap flags, a loopback proxy, …) is an implementation detail.
// V documentation: Bubblewrap flags, a loopback proxy, …) is an implementation detail.

// sandbox.rs:L87:C024
// /// Unix domain sockets the command may connect to for local IPC even when
// V documentation: Unix domain sockets the command may connect to for local IPC even when

// sandbox.rs:L88:C025
// /// the network is blocked or restricted; connecting to any other Unix
// V documentation: the network is blocked or restricted; connecting to any other Unix

// sandbox.rs:L89:C026
// /// socket is denied unless the network is unrestricted. A socket grant
// V documentation: socket is denied unless the network is unrestricted. A socket grant

// sandbox.rs:L90:C027
// /// never permits sending packets to other machines.
// V documentation: never permits sending packets to other machines.

// sandbox.rs:L91:C028
// ///
// V documentation: 

// sandbox.rs:L92:C029
// /// Only the macOS backend can enforce this. The Linux and Windows backends
// V documentation: Only the macOS backend can enforce this. The Linux and Windows backends

// sandbox.rs:L93:C030
// /// reject any policy that lists a socket.
// V documentation: reject any policy that lists a socket.

// sandbox.rs:L97:C031
// /// Filesystem policy for a sandboxed command.
// V documentation: Filesystem policy for a sandboxed command.

// sandbox.rs:L98:C032
// ///
// V documentation: 

// sandbox.rs:L99:C033
// /// In both variants, `paths_disallowing_reads` are subtrees the command can
// V documentation: In both variants, `paths_disallowing_reads` are subtrees the command can

// sandbox.rs:L100:C034
// /// neither read (including listing and `stat`) nor write, even where a
// V documentation: neither read (including listing and `stat`) nor write, even where a

// sandbox.rs:L101:C035
// /// writable path covers them. Each of `paths_allowing_reads` is a subtree the
// V documentation: writable path covers them. Each of `paths_allowing_reads` is a subtree the

// sandbox.rs:L102:C036
// /// command can use as if no path disallowing reads covered it: it is readable,
// V documentation: command can use as if no path disallowing reads covered it: it is readable,

// sandbox.rs:L103:C037
// /// and writable wherever the rest of the policy makes it writable. Protected
// V documentation: and writable wherever the rest of the policy makes it writable. Protected

// sandbox.rs:L104:C038
// /// paths and protected file names still apply inside it.
// V documentation: paths and protected file names still apply inside it.

// sandbox.rs:L105:C039
// ///
// V documentation: 

// sandbox.rs:L106:C040
// /// Where the two overlap, allowing wins: a path under both a path disallowing
// V documentation: Where the two overlap, allowing wins: a path under both a path disallowing

// sandbox.rs:L107:C041
// /// reads and a path allowing reads is readable, however the two are nested.
// V documentation: reads and a path allowing reads is readable, however the two are nested.

// sandbox.rs:L108:C042
// /// Because a path disallowing reads would therefore have no effect at or
// V documentation: Because a path disallowing reads would therefore have no effect at or

// sandbox.rs:L109:C043
// /// beneath a path allowing reads, [`Sandbox::new`] rejects such a policy
// V documentation: beneath a path allowing reads, `new_sandbox` rejects such a policy

// sandbox.rs:L110:C044
// /// rather than silently leaving the path readable.
// V documentation: rather than silently leaving the path readable.

// sandbox.rs:L111:C045
// ///
// V documentation: 

// sandbox.rs:L112:C046
// /// The macOS and Windows backends enforce both lists; the Linux backend
// V documentation: The macOS and Windows backends enforce both lists; the Linux backend

// sandbox.rs:L113:C047
// /// rejects any policy with an entry in one. Windows also rejects them on builds
// V documentation: rejects any policy with an entry in one. Windows also rejects them on builds

// sandbox.rs:L114:C048
// /// whose Process Security Environment can't deny access to paths.
// V documentation: whose Process Security Environment can't deny access to paths.

// sandbox.rs:L117:C049
// /// Allow unrestricted filesystem writes except for protected paths and
// V documentation: Allow unrestricted filesystem writes except for protected paths and

// sandbox.rs:L118:C050
// /// protected file names, which remain readable but not writable, and
// V documentation: protected file names, which remain readable but not writable, and

// sandbox.rs:L119:C051
// /// paths disallowing reads.
// V documentation: paths disallowing reads.

// sandbox.rs:L122:C052
// /// See [`ProtectedFileName`].
// V documentation: See `ProtectedFileName`.

// sandbox.rs:L127:C053
// /// Reads are allowed everywhere except paths disallowing reads; writes are
// V documentation: Reads are allowed everywhere except paths disallowing reads; writes are

// sandbox.rs:L128:C054
// /// confined to these locations (and the standard ephemeral locations the platform
// V documentation: confined to these locations (and the standard ephemeral locations the platform

// sandbox.rs:L129:C055
// /// provides). Each is a [`HostFilesystemLocation`] captured at validation
// V documentation: provides). Each is a `HostFilesystemLocation` captured at validation

// sandbox.rs:L130:C056
// /// time, never a bare path the enforcement layer would re-resolve.
// V documentation: time, never a bare path the enforcement layer would re-resolve.

// sandbox.rs:L134:C057
// /// See [`ProtectedFileName`].
// V documentation: See `ProtectedFileName`.

// sandbox.rs:L141:C058
// /// A file name whose writes are denied wherever it appears on the filesystem.
// V documentation: A file name whose writes are denied wherever it appears on the filesystem.

// sandbox.rs:L142:C059
// ///
// V documentation: 

// sandbox.rs:L143:C060
// /// Matching is on the final path component only, anywhere on the filesystem,
// V documentation: Matching is on the final path component only, anywhere on the filesystem,

// sandbox.rs:L144:C061
// /// including in directories that do not exist yet when the sandbox is built.
// V documentation: including in directories that do not exist yet when the sandbox is built.

// sandbox.rs:L145:C062
// /// The match is ASCII case-insensitive, because the default macOS filesystem
// V documentation: The match is ASCII case-insensitive, because the default macOS filesystem

// sandbox.rs:L146:C063
// /// is case-insensitive and would otherwise let `.ENVRC` stand in for `.envrc`.
// V documentation: is case-insensitive and would otherwise let `.ENVRC` stand in for `.envrc`.

// sandbox.rs:L147:C064
// /// Files of that name stay readable; the sandbox denies creating, writing,
// V documentation: Files of that name stay readable; the sandbox denies creating, writing,

// sandbox.rs:L148:C065
// /// truncating, deleting, renaming onto, and linking (hard or symbolic) to a
// V documentation: truncating, deleting, renaming onto, and linking (hard or symbolic) to a

// sandbox.rs:L149:C066
// /// path whose final component is the name.
// V documentation: path whose final component is the name.

// sandbox.rs:L150:C067
// ///
// V documentation: 

// sandbox.rs:L151:C068
// /// This complements path-based protected paths for files whose consumers look
// V documentation: This complements path-based protected paths for files whose consumers look

// sandbox.rs:L152:C069
// /// them up by name, such as direnv's `.envrc`, which is read from the working
// V documentation: them up by name, such as direnv's `.envrc`, which is read from the working

// sandbox.rs:L153:C070
// /// directory or any of its ancestors.
// V documentation: directory or any of its ancestors.

// sandbox.rs:L154:C071
// ///
// V documentation: 

// sandbox.rs:L155:C072
// /// Only the macOS backend can enforce this today. The Linux and Windows backends
// V documentation: Only the macOS backend can enforce this today. The Linux and Windows backends

// sandbox.rs:L156:C073
// /// reject any policy that contains protected file names, pending the planned
// V documentation: reject any policy that contains protected file names, pending the planned

// sandbox.rs:L157:C074
// /// Linux syscall-interception backend.
// V documentation: Linux syscall-interception backend.

// sandbox.rs:L162:C075
// /// Validate `name` as a single, non-empty path component.
// V documentation: Validate `name` as a single, non-empty path component.

// sandbox.rs:L163:C076
// ///
// V documentation: 

// sandbox.rs:L164:C077
// /// # Errors
// V documentation: # Errors

// sandbox.rs:L165:C078
// ///
// V documentation: 

// sandbox.rs:L166:C079
// /// Returns [`SandboxError::InvalidRequest`] if `name` is empty, is `.` or
// V documentation: Returns `SandboxError{kind: .invalid_request}` if `name` is empty, is `.` or

// sandbox.rs:L167:C080
// /// `..`, or contains `/` or a NUL byte.
// V documentation: `..`, or contains `/` or a NUL byte.

// sandbox.rs:L189:C081
// /// The validated file name.
// V documentation: The validated file name.

// sandbox.rs:L195:C082
// /// Outbound-network policy for a sandboxed command.
// V documentation: Outbound-network policy for a sandboxed command.

// sandbox.rs:L198:C083
// /// Allow unrestricted outbound network access.
// V documentation: Allow unrestricted outbound network access.

// sandbox.rs:L200:C084
// /// Block all outbound network access.
// V documentation: Block all outbound network access.

// sandbox.rs:L202:C085
// /// Allow outbound HTTP(S) to `allowed_domains` and raw outbound TCP to
// V documentation: Allow outbound HTTP(S) to `allowed_domains` and raw outbound TCP to

// sandbox.rs:L203:C086
// /// `allowed_tcp_ports`, and nothing else.
// V documentation: `allowed_tcp_ports`, and nothing else.

// sandbox.rs:L205:C087
// /// Hostnames the command may reach over HTTP(S), as exact hosts or
// V documentation: Hostnames the command may reach over HTTP(S), as exact hosts or

// sandbox.rs:L206:C088
// /// leading-`*.` subdomain wildcards, enforced by an in-process proxy.
// V documentation: leading-`*.` subdomain wildcards, enforced by an in-process proxy.

// sandbox.rs:L208:C089
// /// Destination ports the command may open raw TCP connections to,
// V documentation: Destination ports the command may open raw TCP connections to,

// sandbox.rs:L209:C090
// /// bypassing the proxy, for protocols an HTTP proxy cannot carry (SSH
// V documentation: bypassing the proxy, for protocols an HTTP proxy cannot carry (SSH

// sandbox.rs:L210:C091
// /// on port 22, for example).
// V documentation: on port 22, for example).

// sandbox.rs:L211:C092
// ///
// V documentation: 

// sandbox.rs:L212:C093
// /// A port grant applies to every host: the sandbox cannot filter raw
// V documentation: A port grant applies to every host: the sandbox cannot filter raw

// sandbox.rs:L213:C094
// /// TCP by hostname, so granting port 22 allows SSH to any host. Port 0
// V documentation: TCP by hostname, so granting port 22 allows SSH to any host. Port 0

// sandbox.rs:L214:C095
// /// is rejected. Only the macOS backend can enforce this; the Linux and
// V documentation: is rejected. Only the macOS backend can enforce this; the Linux and

// sandbox.rs:L215:C096
// /// Windows backends reject any policy that lists a port.
// V documentation: Windows backends reject any policy that lists a port.

// sandbox.rs:L217:C097
// /// Whether the command may also talk to the macOS system services that
// V documentation: Whether the command may also talk to the macOS system services that

// sandbox.rs:L218:C098
// /// programs use for network configuration and TLS trust evaluation
// V documentation: programs use for network configuration and TLS trust evaluation

// sandbox.rs:L219:C099
// /// (`configd`, `networkd`, `SecurityServer`, `trustd`, and `ocspd`).
// V documentation: (`configd`, `networkd`, `SecurityServer`, `trustd`, and `ocspd`).

// sandbox.rs:L220:C100
// ///
// V documentation: 

// sandbox.rs:L221:C101
// /// Programs that verify certificates through the system's Security
// V documentation: Programs that verify certificates through the system's Security

// sandbox.rs:L222:C102
// /// framework need them. But these services run outside the sandbox
// V documentation: framework need them. But these services run outside the sandbox

// sandbox.rs:L223:C103
// /// with unrestricted network access, and `trustd` fetches the URLs
// V documentation: with unrestricted network access, and `trustd` fetches the URLs

// sandbox.rs:L224:C104
// /// named in a certificate it is asked to evaluate, so a command that
// V documentation: named in a certificate it is asked to evaluate, so a command that

// sandbox.rs:L225:C105
// /// can reach it can send data to any host, whatever `allowed_domains`
// V documentation: can reach it can send data to any host, whatever `allowed_domains`

// sandbox.rs:L226:C106
// /// says. Pass `false` when nothing the command does may leave the
// V documentation: says. Pass `false` when nothing the command does may leave the

// sandbox.rs:L227:C107
// /// allowlist, for example when the allowlist is empty and the proxy
// V documentation: allowlist, for example when the allowlist is empty and the proxy

// sandbox.rs:L228:C108
// /// exists only to report what the command attempted.
// V documentation: exists only to report what the command attempted.

// sandbox.rs:L229:C109
// ///
// V documentation: 

// sandbox.rs:L230:C110
// /// Only macOS has these services; other platforms ignore this.
// V documentation: Only macOS has these services; other platforms ignore this.

// sandbox.rs:L235:C111
// /// Host paths that should remain readable but not writable, even when they fall
// V documentation: Host paths that should remain readable but not writable, even when they fall

// sandbox.rs:L236:C112
// /// under a writable subtree.
// V documentation: under a writable subtree.

// sandbox.rs:L237:C113
// ///
// V documentation: 

// sandbox.rs:L238:C114
// /// The caller computes this list because the sandbox layer does not know which
// V documentation: The caller computes this list because the sandbox layer does not know which

// sandbox.rs:L239:C115
// /// application-specific paths need stronger protection.
// V documentation: application-specific paths need stronger protection.

// sandbox.rs:L243:C116
// /// Combine two policy layers. Filesystem/network grants are unioned into the
// V documentation: Combine two policy layers. Filesystem/network grants are unioned into the

// sandbox.rs:L244:C117
// /// least-restrictive policy that satisfies both layers, while protected paths
// V documentation: least-restrictive policy that satisfies both layers, while protected paths

// sandbox.rs:L245:C118
// /// within restricted filesystem policies are unioned so every layer's
// V documentation: within restricted filesystem policies are unioned so every layer's

// sandbox.rs:L246:C119
// /// protected subtrees remain protected.
// V documentation: protected subtrees remain protected.

// sandbox.rs:L258:C120
// /// Replace the protected paths in the filesystem policy, keeping writable
// V documentation: Replace the protected paths in the filesystem policy, keeping writable

// sandbox.rs:L259:C121
// /// paths and network policy unchanged.
// V documentation: paths and network policy unchanged.

// sandbox.rs:L274:C122
// /// Replace the protected file names in the filesystem policy, keeping
// V documentation: Replace the protected file names in the filesystem policy, keeping

// sandbox.rs:L275:C123
// /// every other part of the policy unchanged.
// V documentation: every other part of the policy unchanged.

// sandbox.rs:L307:C124
// // Union the two sets and reduce to a minimal cover, so a location nested
// V documentation: Union the two sets and reduce to a minimal cover, so a location nested

// sandbox.rs:L308:C125
// // under another (in either input) is dropped rather than bound redundantly.
// V documentation: under another (in either input) is dropped rather than bound redundantly.

// sandbox.rs:L330:C126
// /// Rejects a path disallowing reads at or beneath a path allowing reads.
// V documentation: Rejects a path disallowing reads at or beneath a path allowing reads.

// sandbox.rs:L331:C127
// /// Allowing wins where the two overlap, so such an entry would have no effect
// V documentation: Allowing wins where the two overlap, so such an entry would have no effect

// sandbox.rs:L332:C128
// /// and the path the caller meant to hide would stay readable.
// V documentation: and the path the caller meant to hide would stay readable.

// sandbox.rs:L351:C129
// /// Unions two layers' paths disallowing reads. A path allowing reads from one
// V documentation: Unions two layers' paths disallowing reads. A path allowing reads from one

// sandbox.rs:L352:C130
// /// layer is kept only where the other layer leaves its whole subtree readable
// V documentation: layer is kept only where the other layer leaves its whole subtree readable

// sandbox.rs:L353:C131
// /// too, so merging can never make readable a subtree that either layer
// V documentation: too, so merging can never make readable a subtree that either layer

// sandbox.rs:L354:C132
// /// disallows.
// V documentation: disallows.

// sandbox.rs:L377:C133
// /// Whether a layer with these paths disallowing and allowing reads leaves the
// V documentation: Whether a layer with these paths disallowing and allowing reads leaves the

// sandbox.rs:L378:C134
// /// whole subtree at `location` readable.
// V documentation: whole subtree at `location` readable.

// sandbox.rs:L397:C135
// /// Whether `location` is the same file or directory as `ancestor`, or lies
// V documentation: Whether `location` is the same file or directory as `ancestor`, or lies

// sandbox.rs:L398:C136
// /// beneath it. Compares what each location resolved to when it was captured
// V documentation: beneath it. Compares what each location resolved to when it was captured

// sandbox.rs:L399:C137
// /// rather than looking the paths up again.
// V documentation: rather than looking the paths up again.

// sandbox.rs:L491:C138
// /// Unrestricted access dominates; otherwise the writable subtrees union.
// V documentation: Unrestricted access dominates; otherwise the writable subtrees union.

// sandbox.rs:L492:C139
// /// Protected paths, protected file names, and paths disallowing reads
// V documentation: Protected paths, protected file names, and paths disallowing reads

// sandbox.rs:L493:C140
// /// always union. A path allowing reads survives only where the other layer
// V documentation: always union. A path allowing reads survives only where the other layer

// sandbox.rs:L494:C141
// /// leaves its whole subtree readable too, so merging never makes readable
// V documentation: leaves its whole subtree readable too, so merging never makes readable

// sandbox.rs:L495:C142
// /// what either layer disallows.
// V documentation: what either layer disallows.

// sandbox.rs:L582:C143
// /// Unrestricted access dominates and `Blocked` is the identity; otherwise the
// V documentation: Unrestricted access dominates and `Blocked` is the identity; otherwise the

// sandbox.rs:L583:C144
// /// allowed domains and TCP ports each union.
// V documentation: allowed domains and TCP ports each union.

// sandbox.rs:L610:C145
// /// A command and its execution environment, before sandbox wrapping.
// V documentation: A command and its execution environment, before sandbox wrapping.

// sandbox.rs:L613:C146
// /// Program to execute.
// V documentation: Program to execute.

// sandbox.rs:L615:C147
// /// Arguments passed to `program`.
// V documentation: Arguments passed to `program`.

// sandbox.rs:L617:C148
// /// Environment variables for the spawned process.
// V documentation: Environment variables for the spawned process.

// sandbox.rs:L619:C149
// /// Working directory for the spawned process.
// V documentation: Working directory for the spawned process.

// sandbox.rs:L623:C150
// /// A command transformed to run inside the platform sandbox. Plain data: spawn
// V documentation: A command transformed to run inside the platform sandbox. Plain data: spawn

// sandbox.rs:L624:C151
// /// it however you like (PTY, `std::process`, …). The resources that must
// V documentation: it however you like (PTY, the process adapter, …). The resources that must

// sandbox.rs:L625:C152
// /// outlive the spawned process live in the [`Sandbox`] that produced this, not
// V documentation: outlive the spawned process live in the `Sandbox` that produced this, not

// sandbox.rs:L626:C153
// /// here — keep the `Sandbox` alive for the command's duration.
// V documentation: here — keep the `Sandbox` alive for the command's duration.

// sandbox.rs:L635:C154
// /// Errors returned by the sandbox abstraction.
// V documentation: Errors returned by the sandbox abstraction.

// sandbox.rs:L638:C155
// /// No sandbox implementation is available for this platform.
// V documentation: No sandbox implementation is available for this platform.

// sandbox.rs:L640:C156
// /// No usable Bubblewrap executable was found.
// V documentation: No usable Bubblewrap executable was found.

// sandbox.rs:L642:C157
// /// The only Bubblewrap executable found is setuid-root, which is refused.
// V documentation: The only Bubblewrap executable found is setuid-root, which is refused.

// sandbox.rs:L644:C158
// /// Bubblewrap was found but failed to create the sandbox.
// V documentation: Bubblewrap was found but failed to create the sandbox.

// sandbox.rs:L646:C159
// /// The sandbox bridge executable path could not be resolved.
// V documentation: The sandbox bridge executable path could not be resolved.

// sandbox.rs:L648:C160
// /// The requested sandbox policy is not supported on this platform.
// V documentation: The requested sandbox policy is not supported on this platform.

// sandbox.rs:L650:C161
// /// The sandbox request is invalid (e.g. a malformed allowed-domain).
// V documentation: The sandbox request is invalid (e.g. a malformed allowed-domain).

// sandbox.rs:L652:C162
// /// An I/O error occurred (e.g. spawning the network proxy).
// V documentation: An I/O error occurred (e.g. spawning the network proxy).

// sandbox.rs:L654:C163
// /// Any other sandbox setup failure.
// V documentation: Any other sandbox setup failure.

// sandbox.rs:L691:C164
// /// Resolved filesystem setup derived from [`SandboxFsPolicy`].
// V documentation: Resolved filesystem setup derived from `SandboxFsPolicy`.

// sandbox.rs:L696:C165
// /// Only the Seatbelt backend can enforce these; other platforms reject a
// V documentation: Only the Seatbelt backend can enforce these; other platforms reject a

// sandbox.rs:L697:C166
// /// non-empty list in [`Sandbox::new`].
// V documentation: non-empty list in `new_sandbox`.

// sandbox.rs:L706:C167
// /// Resolved network plan derived from [`SandboxNetPolicy`]. For the restricted
// V documentation: Resolved network plan derived from `SandboxNetPolicy`. For the restricted

// sandbox.rs:L707:C168
// /// case the allowlist is parsed up front; the proxy itself is spawned lazily on
// V documentation: case the allowlist is parsed up front; the proxy itself is spawned lazily on

// sandbox.rs:L708:C169
// /// the first [`Sandbox::wrap`] so its upstream-proxy chaining can read the
// V documentation: the first `Sandbox.wrap` so its upstream-proxy chaining can read the

// sandbox.rs:L709:C170
// /// command's environment.
// V documentation: command's environment.

// sandbox.rs:L715:C171
// /// Only the Seatbelt backend can enforce these; other platforms reject
// V documentation: Only the Seatbelt backend can enforce these; other platforms reject

// sandbox.rs:L716:C172
// /// a non-empty list in [`Sandbox::new`].
// V documentation: a non-empty list in `new_sandbox`.

// sandbox.rs:L724:C173
// /// A live sandbox: it owns the per-policy resources (the network proxy, and on
// V documentation: A live sandbox: it owns the per-policy resources (the network proxy, and on

// sandbox.rs:L725:C174
// /// macOS the temporary Seatbelt policy file) and produces sandboxed command
// V documentation: macOS the temporary Seatbelt policy file) and produces sandboxed command

// sandbox.rs:L726:C175
// /// invocations via [`Sandbox::wrap`] / [`Sandbox::execute`].
// V documentation: invocations via `Sandbox.wrap` / `Sandbox.execute`.

// sandbox.rs:L727:C176
// ///
// V documentation: 

// sandbox.rs:L728:C177
// /// Keep it alive for as long as commands wrapped by it are running; dropping it
// V documentation: Keep it alive for as long as commands wrapped by it are running; dropping it

// sandbox.rs:L729:C178
// /// tears down the proxy.
// V documentation: tears down the proxy.

// sandbox.rs:L735:C179
// /// In-process network proxy for the restricted-network case, spawned on the
// V documentation: In-process network proxy for the restricted-network case, spawned on the

// sandbox.rs:L736:C180
// /// first `wrap`. Dropped on a background thread (the join blocks).
// V documentation: first `wrap`. Dropped on a background thread (the join blocks).

// sandbox.rs:L738:C181
// /// Where proxy events are forwarded, in addition to being logged.
// V documentation: Where proxy events are forwarded, in addition to being logged.

// sandbox.rs:L740:C182
// /// Linux only: the host endpoint that hands the in-sandbox validator the
// V documentation: Linux only: the host endpoint that hands the in-sandbox validator the

// sandbox.rs:L741:C183
// /// captured `O_PATH` fds over a unix socket. Runs entirely in-process (a
// V documentation: captured `O_PATH` fds over a unix socket. Runs entirely in-process (a

// sandbox.rs:L742:C184
// /// short-lived background thread, never a separate process) and is owned by
// V documentation: short-lived background thread, never a separate process) and is owned by

// sandbox.rs:L743:C185
// /// this `Sandbox` — which is created per command — so it comes up when the
// V documentation: this `Sandbox` — which is created per command — so it comes up when the

// sandbox.rs:L744:C186
// /// command is wrapped and is torn down (thread stopped, socket removed) when
// V documentation: command is wrapped and is torn down (thread stopped, socket removed) when

// sandbox.rs:L745:C187
// /// the command finishes. Holds the fds, keeping their inodes pinned until
// V documentation: the command finishes. Holds the fds, keeping their inodes pinned until

// sandbox.rs:L746:C188
// /// then. Created lazily on the wrap that first needs it (a restricted-fs run
// V documentation: then. Created lazily on the wrap that first needs it (a restricted-fs run

// sandbox.rs:L747:C189
// /// with writable binds); a `Sandbox` normally wraps a single command.
// V documentation: with writable binds); a `Sandbox` normally wraps a single command.

// sandbox.rs:L755:C190
// /// Create a sandbox for `policy`, validating it for the current platform.
// V documentation: Create a sandbox for `policy`, validating it for the current platform.

// sandbox.rs:L756:C191
// ///
// V documentation: 

// sandbox.rs:L757:C192
// /// This does not spawn the network proxy or probe `bwrap`; the proxy is
// V documentation: This does not spawn the network proxy or probe `bwrap`; the proxy is

// sandbox.rs:L758:C193
// /// created lazily on the first [`Sandbox::wrap`] (so it can chain through an
// V documentation: created lazily on the first `Sandbox.wrap` (so it can chain through an

// sandbox.rs:L759:C194
// /// upstream proxy named in the command's environment), and `bwrap`
// V documentation: upstream proxy named in the command's environment), and `bwrap`

// sandbox.rs:L760:C195
// /// availability is checked separately via [`Sandbox::can_create`].
// V documentation: availability is checked separately via `can_create`.

// sandbox.rs:L761:C196
// ///
// V documentation: 

// sandbox.rs:L762:C197
// /// # Errors
// V documentation: # Errors

// sandbox.rs:L763:C198
// ///
// V documentation: 

// sandbox.rs:L764:C199
// /// Returns [`SandboxError::UnsupportedPolicy`] on Linux and Windows when the
// V documentation: Returns `SandboxError{kind: .unsupported_policy}` on Linux and Windows when the

// sandbox.rs:L765:C200
// /// policy has any [`ProtectedFileName`]s, paths disallowing or allowing
// V documentation: policy has any `ProtectedFileName`s, paths disallowing or allowing

// sandbox.rs:L766:C201
// /// reads, Unix socket grants,
// V documentation: reads, Unix socket grants,

// sandbox.rs:L767:C202
// /// or TCP port grants, because those backends cannot enforce them yet.
// V documentation: or TCP port grants, because those backends cannot enforce them yet.

// sandbox.rs:L768:C203
// /// Returns [`SandboxError::InvalidRequest`] for a malformed policy, such as
// V documentation: Returns `SandboxError{kind: .invalid_request}` for a malformed policy, such as

// sandbox.rs:L769:C204
// /// a writable path inside a protected path, a path disallowing reads that
// V documentation: a writable path inside a protected path, a path disallowing reads that

// sandbox.rs:L770:C205
// /// is also, or lies inside, a path allowing reads, or TCP port 0.
// V documentation: is also, or lies inside, a path allowing reads, or TCP port 0.

// sandbox.rs:L819:C206
// // Bubblewrap can only protect inodes that exist when the sandbox is
// V documentation: Bubblewrap can only protect inodes that exist when the sandbox is

// sandbox.rs:L820:C207
// // built, so it cannot deny a name in a directory created later. Fail
// V documentation: built, so it cannot deny a name in a directory created later. Fail

// sandbox.rs:L821:C208
// // closed until the planned Linux syscall-interception backend lands.
// V documentation: closed until the planned Linux syscall-interception backend lands.

// sandbox.rs:L828:C209
// // Bubblewrap can only hide paths by mounting over them, which neither
// V documentation: Bubblewrap can only hide paths by mounting over them, which neither

// sandbox.rs:L829:C210
// // covers paths created later nor allows reads of paths underneath.
// V documentation: covers paths created later nor allows reads of paths underneath.

// sandbox.rs:L844:C211
// // Bubblewrap's seccomp filter denies every `AF_UNIX` socket, and its
// V documentation: Bubblewrap's seccomp filter denies every `AF_UNIX` socket, and its

// sandbox.rs:L845:C212
// // network namespace only reaches the proxy, so neither grant can be
// V documentation: network namespace only reaches the proxy, so neither grant can be

// sandbox.rs:L846:C213
// // honoured there.
// V documentation: honoured there.

// sandbox.rs:L904:C214
// /// Like [`Sandbox::new`], but also forward every event of the network
// V documentation: Like `new_sandbox`, but also forward every event of the network

// sandbox.rs:L905:C215
// /// proxy to `network_events`: its `Ready` port, then each request it allows
// V documentation: proxy to `network_events`: its `Ready` port, then each request it allows

// sandbox.rs:L906:C216
// /// or denies (with the host and [`DenyReason`]), and each allowed request's
// V documentation: or denies (with the host and `DenyReason`), and each allowed request's

// sandbox.rs:L907:C217
// /// completion. Events are still logged as with [`Sandbox::new`].
// V documentation: completion. Events are still logged as with `new_sandbox`.

// sandbox.rs:L908:C218
// ///
// V documentation: 

// sandbox.rs:L909:C219
// /// Only a [`SandboxNetPolicy::Restricted`] policy runs a proxy; for any other
// V documentation: Only a `SandboxNetPolicy{mode: .restricted}` policy runs a proxy; for any other

// sandbox.rs:L910:C220
// /// network policy no events are sent.
// V documentation: network policy no events are sent.

// sandbox.rs:L911:C221
// ///
// V documentation: 

// sandbox.rs:L912:C222
// /// # Errors
// V documentation: # Errors

// sandbox.rs:L913:C223
// ///
// V documentation: 

// sandbox.rs:L914:C224
// /// The same as [`Sandbox::new`].
// V documentation: The same as `new_sandbox`.

// sandbox.rs:L924:C225
// /// Check whether the platform sandbox can be created on this host without
// V documentation: Check whether the platform sandbox can be created on this host without

// sandbox.rs:L925:C226
// /// actually building a command or spawning the proxy. On Linux this runs a
// V documentation: actually building a command or spawning the proxy. On Linux this runs a

// sandbox.rs:L926:C227
// /// brief `bwrap` probe (call it off the main thread).
// V documentation: brief `bwrap` probe (call it off the main thread).

// sandbox.rs:L927:C228
// ///
// V documentation: 

// sandbox.rs:L928:C229
// /// This answers a purely *environmental* question — is a bwrap sandbox
// V documentation: This answers a purely *environmental* question — is a bwrap sandbox

// sandbox.rs:L929:C230
// /// possible here at all (a usable `bwrap`, plus the unprivileged user
// V documentation: possible here at all (a usable `bwrap`, plus the unprivileged user

// sandbox.rs:L930:C231
// /// namespace and mount scaffolding we rely on)? It deliberately does **not**
// V documentation: namespace and mount scaffolding we rely on)? It deliberately does **not**

// sandbox.rs:L931:C232
// /// depend on any command's writable grants or working directory: the probe
// V documentation: depend on any command's writable grants or working directory: the probe

// sandbox.rs:L932:C233
// /// runs a bare, representative sandbox and runs `true` in it. (Unlike the
// V documentation: runs a bare, representative sandbox and runs `true` in it. (Unlike the

// sandbox.rs:L933:C234
// /// former Landlock probe, bwrap needs no ABI-matching against the real
// V documentation: former Landlock probe, bwrap needs no ABI-matching against the real

// sandbox.rs:L934:C235
// /// ruleset, so there's no reason to mirror the real command's mounts.)
// V documentation: ruleset, so there's no reason to mirror the real command's mounts.)

// sandbox.rs:L956:C236
// /// Transform `command` into the invocation that runs it inside this sandbox.
// V documentation: Transform `command` into the invocation that runs it inside this sandbox.

// sandbox.rs:L957:C237
// /// The returned [`WrappedCommand`] is plain data; keep `self` alive while it
// V documentation: The returned `WrappedCommand` is plain data; keep `self` alive while it

// sandbox.rs:L958:C238
// /// runs (it owns the proxy and any per-command policy file).
// V documentation: runs (it owns the proxy and any per-command policy file).

// sandbox.rs:L979:C239
// /// Run `command` inside the sandbox to completion and collect its output.
// V documentation: Run `command` inside the sandbox to completion and collect its output.

// sandbox.rs:L980:C240
// /// Convenience for non-interactive callers; interactive callers (PTYs) use
// V documentation: Convenience for non-interactive callers; interactive callers (PTYs) use

// sandbox.rs:L981:C241
// /// [`Sandbox::wrap`].
// V documentation: `Sandbox.wrap`.

// sandbox.rs:L998:C242
// /// Drop this sandbox on the *current* thread, tearing down the network proxy
// V documentation: Drop this sandbox on the *current* thread, tearing down the network proxy

// sandbox.rs:L999:C243
// /// inline (its `Drop` joins a listener thread after a loopback wakeup
// V documentation: inline (its `drop()` joins a listener thread after a loopback wakeup

// sandbox.rs:L1000:C244
// /// connect).
// V documentation: connect).

// sandbox.rs:L1001:C245
// ///
// V documentation: 

// sandbox.rs:L1002:C246
// /// The blanket [`Drop`] impl instead offloads that join to a fresh thread,
// V documentation: The blanket `drop()` impl instead offloads that join to a fresh thread,

// sandbox.rs:L1003:C247
// /// so an accidental drop on a latency-sensitive thread (e.g. the UI thread)
// V documentation: so an accidental drop on a latency-sensitive thread (e.g. the UI thread)

// sandbox.rs:L1004:C248
// /// can never block. Call this only when you are *already* on a background
// V documentation: can never block. Call this only when you are *already* on a background

// sandbox.rs:L1005:C249
// /// thread or executor and want the teardown to finish before the surrounding
// V documentation: thread or executor and want the teardown to finish before the surrounding

// sandbox.rs:L1006:C250
// /// task completes — it avoids spawning a throwaway thread to do work the
// V documentation: task completes — it avoids spawning a throwaway thread to do work the

// sandbox.rs:L1007:C251
// /// current one can do.
// V documentation: current one can do.

// sandbox.rs:L1009:C252
// // Drop the proxy here, synchronously, so the `Drop` impl below sees
// V documentation: Drop the proxy here, synchronously, so the `drop()` impl below sees

// sandbox.rs:L1010:C253
// // `None` and doesn't spawn a thread to repeat the work.
// V documentation: `none` and doesn't spawn a thread to repeat the work.

// sandbox.rs:L1014:C254
// /// Spawn the restricted-network proxy if it isn't running yet, point the
// V documentation: Spawn the restricted-network proxy if it isn't running yet, point the

// sandbox.rs:L1015:C255
// /// command env at it, and return its `(port, host socket path)`. Returns
// V documentation: command env at it, and return its `(port, host socket path)`. Returns

// sandbox.rs:L1016:C256
// /// `None` for non-restricted network policies.
// V documentation: `none` for non-restricted network policies.

// sandbox.rs:L1053:C257
// /// Return the protected paths for the enforcement layer. Even with broad
// V documentation: Return the protected paths for the enforcement layer. Even with broad

// sandbox.rs:L1054:C258
// /// filesystem writes, protected paths remain readable but not writable.
// V documentation: filesystem writes, protected paths remain readable but not writable.

// sandbox.rs:L1079:C259
// // Build the writable binds as (captured fd, bind path) pairs in lockstep.
// V documentation: Build the writable binds as (captured fd, bind path) pairs in lockstep.

// sandbox.rs:L1080:C260
// // The bind *path* is the verified canonical path of each location — for a
// V documentation: The bind *path* is the verified canonical path of each location — for a

// sandbox.rs:L1081:C261
// // persisted grant, `HostFilesystemLocation::reopen` already proved this
// V documentation: persisted grant, `the native capture/reopen adapter` already proved this

// sandbox.rs:L1082:C262
// // path's current inode is the approved one (`readlink(fd) == canonical`)
// V documentation: path's current inode is the approved one (`readlink(fd) == canonical`)

// sandbox.rs:L1083:C263
// // and holds the fd open pinning it. The *fd* is what the in-sandbox
// V documentation: and holds the fd open pinning it. The *fd* is what the in-sandbox

// sandbox.rs:L1084:C264
// // validator compares the mounted inode against, catching any swap between
// V documentation: validator compares the mounted inode against, catching any swap between

// sandbox.rs:L1085:C265
// // that host-side check and the mount. The two lists stay in the same
// V documentation: that host-side check and the mount. The two lists stay in the same

// sandbox.rs:L1086:C266
// // order so each fd lines up with its path on the validator side.
// V documentation: order so each fd lines up with its path on the validator side.

// sandbox.rs:L1097:C267
// // Fail closed: a bind we can't pin a verifiable fd for is
// V documentation: Fail closed: a bind we can't pin a verifiable fd for is

// sandbox.rs:L1098:C268
// // dropped rather than bound unverified.
// V documentation: dropped rather than bound unverified.

// sandbox.rs:L1113:C269
// // Stand up the host endpoint that sends the captured fds to the
// V documentation: Stand up the host endpoint that sends the captured fds to the

// sandbox.rs:L1114:C270
// // in-sandbox validator, when this run has writable binds to verify. It's
// V documentation: in-sandbox validator, when this run has writable binds to verify. It's

// sandbox.rs:L1115:C271
// // an in-process background thread owned by this (per-command) `Sandbox`,
// V documentation: an in-process background thread owned by this (per-command) `Sandbox`,

// sandbox.rs:L1116:C272
// // so it lives only for the command's duration. The sender serves its
// V documentation: so it lives only for the command's duration. The sender serves its

// sandbox.rs:L1117:C273
// // descriptors to exactly one client and then tears itself down, so each
// V documentation: descriptors to exactly one client and then tears itself down, so each

// sandbox.rs:L1118:C274
// // wrap creates a fresh one (replacing any from a prior wrap); a
// V documentation: wrap creates a fresh one (replacing any from a prior wrap); a

// sandbox.rs:L1119:C275
// // `Sandbox` normally wraps a single command.
// V documentation: `Sandbox` normally wraps a single command.

// sandbox.rs:L1193:C276
// // Each location's canonical path was resolved exactly once at capture
// V documentation: Each location's canonical path was resolved exactly once at capture

// sandbox.rs:L1194:C277
// // time; pass it straight through as the Seatbelt rule literal. The
// V documentation: time; pass it straight through as the Seatbelt rule literal. The

// sandbox.rs:L1195:C278
// // profile generator must NOT re-canonicalize (that reopened the
// V documentation: profile generator must NOT re-canonicalize (that reopened the

// sandbox.rs:L1196:C279
// // verify-vs-enforce gap); see `generate_seatbelt_config`.
// V documentation: verify-vs-enforce gap); see `generate_seatbelt_config`.

// sandbox.rs:L1238:C280
// // Keep the temporary Seatbelt policy file alive for the command's life.
// V documentation: Keep the temporary Seatbelt policy file alive for the command's life.

// sandbox.rs:L1281:C281
// // Dropping a `ProxyHandle` joins its listener thread after a loopback
// V documentation: Dropping a `ProxyHandle` joins its listener thread after a loopback

// sandbox.rs:L1282:C282
// // wakeup connect; do that off whatever (possibly UI) thread is dropping
// V documentation: wakeup connect; do that off whatever (possibly UI) thread is dropping

// sandbox.rs:L1283:C283
// // the sandbox so a slow shutdown can't stall it. Callers already on a
// V documentation: the sandbox so a slow shutdown can't stall it. Callers already on a

// sandbox.rs:L1284:C284
// // background executor should prefer `drop_on_current_thread` to avoid
// V documentation: background executor should prefer `drop_on_current_thread` to avoid

// sandbox.rs:L1285:C285
// // this throwaway thread.
// V documentation: this throwaway thread.

// sandbox.rs:L1292:C286
// /// Handle a possible re-exec of Zed as the Linux in-sandbox launcher (bind
// V documentation: Handle a possible re-exec of Zed as the Linux in-sandbox launcher (bind

// sandbox.rs:L1293:C287
// /// validator + restricted-network bridge), which bwrap runs before the real
// V documentation: validator + restricted-network bridge), which bwrap runs before the real

// sandbox.rs:L1294:C288
// /// command. Does not return if it matches.
// V documentation: command. Does not return if it matches.

// sandbox.rs:L1295:C289
// ///
// V documentation: 

// sandbox.rs:L1296:C290
// /// Call this at the top of `main`, before normal argument parsing.
// V documentation: Call this at the top of `main`, before normal argument parsing.

// sandbox.rs:L1305:C291
// /// Handle a possible invocation of the Zed CLI as the Windows launcher, which
// V documentation: Handle a possible invocation of the Zed CLI as the Windows launcher, which

// sandbox.rs:L1306:C292
// /// starts the command in a Process Security Environment. Does not return if it
// V documentation: starts the command in a Process Security Environment. Does not return if it

// sandbox.rs:L1307:C293
// /// matches.
// V documentation: matches.

// sandbox.rs:L1314:C294
// // The createability probe only needs to know whether a sandbox *can* be built
// V documentation: The createability probe only needs to know whether a sandbox *can* be built

// sandbox.rs:L1315:C295
// // (namespaces, `bwrap` availability); it does not enforce any grant, so it runs
// V documentation: (namespaces, `bwrap` availability); it does not enforce any grant, so it runs

// sandbox.rs:L1316:C296
// // with no writable binds rather than re-deriving paths from the opaque
// V documentation: with no writable binds rather than re-deriving paths from the opaque

// sandbox.rs:L1317:C297
// // locations.
// V documentation: locations.

// sandbox.rs:L1352:C298
// // The probe only needs the network namespace flag, not a real port.
// V documentation: The probe only needs the network namespace flag, not a real port.

// sandbox.rs:L1393:C299
// /// Point the child's proxy env vars at the in-process proxy and strip any
// V documentation: Point the child's proxy env vars at the in-process proxy and strip any

// sandbox.rs:L1394:C300
// /// inherited `NO_PROXY`.
// V documentation: inherited `NO_PROXY`.

// sandbox.rs:L1395:C301
// ///
// V documentation: 

// sandbox.rs:L1396:C302
// /// Both upper- and lower-case forms are set because some clients (notably curl
// V documentation: Both upper- and lower-case forms are set because some clients (notably curl

// sandbox.rs:L1397:C303
// /// on macOS) only honor the lowercase variant. Windows variable names are
// V documentation: on macOS) only honor the lowercase variant. Windows variable names are

// sandbox.rs:L1398:C304
// /// case-insensitive, so there any existing spelling is replaced by a single
// V documentation: case-insensitive, so there any existing spelling is replaced by a single

// sandbox.rs:L1399:C305
// /// entry instead; otherwise an inherited `https_proxy` could win over ours when
// V documentation: entry instead; otherwise an inherited `https_proxy` could win over ours when

// sandbox.rs:L1400:C306
// /// the environment block is built. `NO_PROXY` is blanked so all
// V documentation: the environment block is built. `NO_PROXY` is blanked so all

// sandbox.rs:L1401:C307
// /// egress goes through our proxy unconditionally: an inherited `NO_PROXY`
// V documentation: egress goes through our proxy unconditionally: an inherited `NO_PROXY`

// sandbox.rs:L1402:C308
// /// matching an allowlisted host would make the client attempt a direct
// V documentation: matching an allowlisted host would make the client attempt a direct

// sandbox.rs:L1403:C309
// /// connection, which the sandbox blocks — surfacing as a confusing "connection
// V documentation: connection, which the sandbox blocks — surfacing as a confusing "connection

// sandbox.rs:L1404:C310
// /// refused" instead of a clean policy decision.
// V documentation: refused" instead of a clean policy decision.

// sandbox.rs:L1421:C311
// /// Drain the proxy's event channel on a background thread, logging each event
// V documentation: Drain the proxy's event channel on a background thread, logging each event

// sandbox.rs:L1422:C312
// /// and forwarding it to `forward_to` until that receiver is dropped. The thread
// V documentation: and forwarding it to `forward_to` until that receiver is dropped. The thread

// sandbox.rs:L1423:C313
// /// exits when the proxy is dropped and the channel closes.
// V documentation: exits when the proxy is dropped and the channel closes.

// sandbox.rs:L2218:C314
// /// A directory that is about to be granted as a sandbox write path but may not
// V documentation: A directory that is about to be granted as a sandbox write path but may not

// sandbox.rs:L2219:C315
// /// exist yet. Preparing one resolves the platform difference in how a
// V documentation: exist yet. Preparing one resolves the platform difference in how a

// sandbox.rs:L2220:C316
// /// not-yet-existing write grant is materialized, while keeping the same security
// V documentation: not-yet-existing write grant is materialized, while keeping the same security

// sandbox.rs:L2221:C317
// /// property: the caller shows [`Self::canonical_path`] to the user and records
// V documentation: property: the caller shows `GrantableWriteDir.canonical_path` to the user and records

// sandbox.rs:L2222:C318
// /// *that* as the grant, so approval is always against the real, symlink-resolved
// V documentation: *that* as the grant, so approval is always against the real, symlink-resolved

// sandbox.rs:L2223:C319
// /// target.
// V documentation: target.

// sandbox.rs:L2224:C320
// ///
// V documentation: 

// sandbox.rs:L2225:C321
// /// - **Linux and Windows**: bubblewrap can only bind an existing inode, and a
// V documentation: - **Linux and Windows**: bubblewrap can only bind an existing inode, and a

// sandbox.rs:L2226:C322
// ///   Process Security Environment can only grant an existing directory, so the
// V documentation:   Process Security Environment can only grant an existing directory, so the

// sandbox.rs:L2227:C323
// ///   missing directory (and any missing parents) is created **eagerly**, per
// V documentation:   missing directory (and any missing parents) is created **eagerly**, per

// sandbox.rs:L2228:C324
// ///   component, and its canonical path is read back. If the grant is denied,
// V documentation:   component, and its canonical path is read back. If the grant is denied,

// sandbox.rs:L2229:C325
// ///   [`Self::discard`] removes exactly the directories that were created,
// V documentation:   `GrantableWriteDir.discard` removes exactly the directories that were created,

// sandbox.rs:L2230:C326
// ///   deepest-first, following no symlinks (`rmdir` only removes empty dirs and
// V documentation:   deepest-first, following no symlinks (the native remove_dir adapter (rmdir) only removes empty dirs and

// sandbox.rs:L2231:C327
// ///   never traverses a swapped-in symlink).
// V documentation:   never traverses a swapped-in symlink).

// sandbox.rs:L2232:C328
// /// - **macOS**: Seatbelt resolves paths at syscall time and can grant a missing
// V documentation: - **macOS**: Seatbelt resolves paths at syscall time and can grant a missing

// sandbox.rs:L2233:C329
// ///   path, so nothing is created here; the directory is materialized only after
// V documentation:   path, so nothing is created here; the directory is materialized only after

// sandbox.rs:L2234:C330
// ///   approval via [`Self::finalize`].
// V documentation:   approval via `GrantableWriteDir.finalize`.

// sandbox.rs:L2235:C331
// ///
// V documentation: 

// sandbox.rs:L2236:C332
// /// The eventual bind is still protected by the usual capture-and-revalidate path
// V documentation: The eventual bind is still protected by the usual capture-and-revalidate path

// sandbox.rs:L2237:C333
// /// (`HostFilesystemLocation`), which re-pins the inode when the command runs.
// V documentation: (`HostFilesystemLocation`), which re-pins the inode when the command runs.

// sandbox.rs:L2240:C334
// /// The path exactly as requested, carried so the caller can persist and
// V documentation: The path exactly as requested, carried so the caller can persist and

// sandbox.rs:L2241:C335
// /// display the `(raw, canonical)` pair (see [`HostFilesystemLocation`]).
// V documentation: display the `(raw, canonical)` pair (see `HostFilesystemLocation`).

// sandbox.rs:L2243:C336
// /// Directories created eagerly to pin the inode, shallowest-first. Empty on
// V documentation: Directories created eagerly to pin the inode, shallowest-first. Empty on

// sandbox.rs:L2244:C337
// /// platforms that defer creation to [`Self::finalize`].
// V documentation: platforms that defer creation to `GrantableWriteDir.finalize`.

// sandbox.rs:L2249:C338
// /// Prepare `path` for use as a sandbox write grant. `path` must be absolute.
// V documentation: Prepare `path` for use as a sandbox write grant. `path` must be absolute.

// sandbox.rs:L2256:C339
// // Roll back any partial creation so a failure leaves no litter.
// V documentation: Roll back any partial creation so a failure leaves no litter.

// sandbox.rs:L2287:C340
// /// The canonical, symlink-resolved path to show the user and record as the
// V documentation: The canonical, symlink-resolved path to show the user and record as the

// sandbox.rs:L2288:C341
// /// grant.
// V documentation: grant.

// sandbox.rs:L2293:C342
// /// The path exactly as requested, for persisting alongside the canonical
// V documentation: The path exactly as requested, for persisting alongside the canonical

// sandbox.rs:L2294:C343
// /// path and for the "requested → granted" approval disclosure.
// V documentation: path and for the "requested → granted" approval disclosure.

// sandbox.rs:L2299:C344
// /// Materialize the directory once the grant is approved. A no-op on platforms
// V documentation: Materialize the directory once the grant is approved. A no-op on platforms

// sandbox.rs:L2300:C345
// /// that already created it eagerly.
// V documentation: that already created it eagerly.

// sandbox.rs:L2309:C346
// /// Remove exactly the directories we created (deepest-first) when the grant
// V documentation: Remove exactly the directories we created (deepest-first) when the grant

// sandbox.rs:L2310:C347
// /// is denied. Best-effort; `rmdir` leaves non-empty dirs and swapped-in
// V documentation: is denied. Best-effort; the native remove_dir adapter (rmdir) leaves non-empty dirs and swapped-in

// sandbox.rs:L2311:C348
// /// symlinks untouched.
// V documentation: symlinks untouched.

// sandbox.rs:L2319:C349
// /// Create each missing component of `path` with `create_dir` (never
// V documentation: Create each missing component of `path` with `create_dir` (never

// sandbox.rs:L2320:C350
// /// `create_dir_all`), recording exactly the directories created so they can be
// V documentation: `create_dir_all`), recording exactly the directories created so they can be

// sandbox.rs:L2321:C351
// /// removed again if the grant is denied. Components that already exist are left
// V documentation: removed again if the grant is denied. Components that already exist are left

// sandbox.rs:L2322:C352
// /// alone.
// V documentation: alone.

// sandbox.rs:L2340:C353
// /// Read back the canonical path of `path` (on Linux, through an `O_PATH` handle
// V documentation: Read back the canonical path of `path` (on Linux, through an `O_PATH` handle

// sandbox.rs:L2341:C354
// /// to the inode), so the value shown to the user reflects the real target even
// V documentation: to the inode), so the value shown to the user reflects the real target even

// sandbox.rs:L2342:C355
// /// when a component is a symlink or junction.
// V documentation: when a component is a symlink or junction.

