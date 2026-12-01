// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Exact production comments retained below.
module terminaltool

// terminal_tool.rs:L27:C001
// /// Executes a shell one-liner and returns the combined output.

// terminal_tool.rs:L28:C002
// ///

// terminal_tool.rs:L29:C003
// /// This tool spawns a process using the user's shell, reads from stdout and stderr (preserving the order of writes), and returns a string with the combined output result.

// terminal_tool.rs:L30:C004
// ///

// terminal_tool.rs:L31:C005
// /// The output results will be shown to the user already, only list it again if necessary, avoid being redundant.

// terminal_tool.rs:L32:C006
// ///

// terminal_tool.rs:L33:C007
// /// Always set the working directory with the `cd` parameter, never with `cd` inside `command`; otherwise it will error.

// terminal_tool.rs:L34:C008
// ///

// terminal_tool.rs:L35:C009
// /// Do not generate terminal commands that use shell substitutions or interpolations such as `$VAR`, `${VAR}`, `$(...)`, backticks, `$((...))`, `<(...)`, or `>(...)`. Resolve those values yourself before calling this tool, or ask the user for the literal value to use.

// terminal_tool.rs:L36:C010
// ///

// terminal_tool.rs:L37:C011
// /// Do not pipe output to `head`, `tail`, or similar output-filtering commands just to reduce what you receive. Instead, use `head_lines` and/or `tail_lines`; this keeps the terminal output visible to the user in real time while limiting only the final output sent back to you. When both are specified, the first `head_lines` lines are returned, then a blank line, then the last `tail_lines` lines. Avoid requesting too many lines, or the response may waste tokens or exceed the context window.

// terminal_tool.rs:L38:C012
// ///

// terminal_tool.rs:L39:C013
// /// Do not use this tool for commands that run indefinitely, such as servers (like `npm run start`, `npm run dev`, `python -m http.server`, etc) or file watchers that don't terminate on their own.

// terminal_tool.rs:L40:C014
// ///

// terminal_tool.rs:L41:C015
// /// For potentially long-running commands, prefer specifying `timeout_ms` to bound runtime and prevent indefinite hangs.

// terminal_tool.rs:L42:C016
// ///

// terminal_tool.rs:L43:C017
// /// Remember that each invocation of this tool will spawn a new shell process, so you can't rely on any state from previous invocations.

// terminal_tool.rs:L44:C018
// ///

// terminal_tool.rs:L45:C019
// /// The terminal is an interactive pty, so any command that blocks waiting for input will hang the tool until it times out. To avoid this:

// terminal_tool.rs:L46:C020
// ///

// terminal_tool.rs:L47:C021
// /// - Always insert `--no-pager` immediately after `git` for any read-only git command, including `git log`, `git diff`, `git show`, `git blame`, and `git stash show`. Example: `git --no-pager log -n 5` (NOT `git log -n 5`).

// terminal_tool.rs:L48:C022
// /// - Prefer Git flags that avoid optional metadata writes when possible, such as `git --no-optional-locks status` instead of `git status`.

// terminal_tool.rs:L49:C023
// /// - Always prepend `GIT_EDITOR=true ` to any git command that may invoke an editor, including `git rebase`, `git commit`, `git merge`, and `git tag`. Example: `GIT_EDITOR=true git rebase origin/main` (NOT `git rebase origin/main`).

// terminal_tool.rs:L50:C024
// /// - For other commands that may open a pager or editor, set `PAGER=cat` and/or `EDITOR=true` similarly.

// terminal_tool.rs:L53:C025
// /// The one-liner command to execute. Do not include shell substitutions or interpolations such as `$VAR`, `${VAR}`, `$(...)`, backticks, `$((...))`, `<(...)`, or `>(...)`; resolve those values first or ask the user for the literal value to use.

// terminal_tool.rs:L54:C026
// ///

// terminal_tool.rs:L55:C027
// /// REMINDER: read-only git commands (`git log`, `git diff`, `git show`, `git blame`) MUST include `--no-pager` (e.g. `git --no-pager log`). Prefer `git --no-optional-locks status` over `git status` to avoid optional metadata writes. Git commands that may open an editor (`git rebase`, `git commit`, `git merge`, `git tag`) MUST be prefixed with `GIT_EDITOR=true ` (e.g. `GIT_EDITOR=true git rebase origin/main`). Otherwise the terminal will hang.

// terminal_tool.rs:L57:C028
// /// Working directory: a project root directory or any subdirectory of one, given by name or absolute path. E.g. `my-project/src`, `/home/user/my-project`, or on Windows `my-project\src` or `C:\Users\me\my-project`.

// terminal_tool.rs:L59:C029
// /// Optional maximum runtime (in milliseconds). If exceeded, the running terminal task is killed.

// terminal_tool.rs:L61:C030
// /// Return only the first N lines of terminal output to the model after the command finishes. Do not pipe output to `head`; use this parameter instead so the user can still see live output. Avoid requesting too many lines, or the response may waste tokens or exceed the context window.

// terminal_tool.rs:L64:C031
// /// Return only the last N lines of terminal output to the model after the command finishes. Do not pipe output to `tail`; use this parameter instead so the user can still see live output. Avoid requesting too many lines, or the response may waste tokens or exceed the context window.

// terminal_tool.rs:L69:C032
// /// Executes a shell one-liner and returns the combined output.

// terminal_tool.rs:L70:C033
// ///

// terminal_tool.rs:L71:C034
// /// This tool spawns a process using the user's shell, reads from stdout and stderr (preserving the order of writes), and returns a string with the combined output result.

// terminal_tool.rs:L72:C035
// ///

// terminal_tool.rs:L73:C036
// /// The output results will be shown to the user already, only list it again if necessary, avoid being redundant.

// terminal_tool.rs:L74:C037
// ///

// terminal_tool.rs:L75:C038
// /// Always set the working directory with the `cd` parameter, never with `cd` inside `command`; otherwise it will error.

// terminal_tool.rs:L76:C039
// ///

// terminal_tool.rs:L77:C040
// /// Do not generate terminal commands that use shell substitutions or interpolations such as `$VAR`, `${VAR}`, `$(...)`, backticks, `$((...))`, `<(...)`, or `>(...)`. Resolve those values first or ask the user for the literal value to use.

// terminal_tool.rs:L78:C041
// ///

// terminal_tool.rs:L79:C042
// /// Do not pipe output to `head`, `tail`, or similar output-filtering commands just to reduce what you receive. Instead, use `head_lines` and/or `tail_lines`; this keeps the terminal output visible to the user in real time while limiting only the final output sent back to you. When both are specified, the first `head_lines` lines are returned, then a blank line, then the last `tail_lines` lines. Avoid requesting too many lines, or the response may waste tokens or exceed the context window.

// terminal_tool.rs:L80:C043
// ///

// terminal_tool.rs:L81:C044
// /// Do not use this tool for commands that run indefinitely, such as servers (like `npm run start`, `npm run dev`, `python -m http.server`, etc) or file watchers that don't terminate on their own.

// terminal_tool.rs:L82:C045
// ///

// terminal_tool.rs:L83:C046
// /// For potentially long-running commands, prefer specifying `timeout_ms` to bound runtime and prevent indefinite hangs.

// terminal_tool.rs:L84:C047
// ///

// terminal_tool.rs:L85:C048
// /// Remember that each invocation of this tool will spawn a new shell process, so you can't rely on any state from previous invocations.

// terminal_tool.rs:L86:C049
// ///

// terminal_tool.rs:L87:C050
// /// The terminal is an interactive pty, so any command that blocks waiting for input will hang the tool until it times out. To avoid this:

// terminal_tool.rs:L88:C051
// ///

// terminal_tool.rs:L89:C052
// /// - Always insert `--no-pager` immediately after `git` for any read-only git command, including `git log`, `git diff`, `git show`, `git blame`, and `git stash show`. Example: `git --no-pager log -n 5` (NOT `git log -n 5`).

// terminal_tool.rs:L90:C053
// /// - Prefer Git flags that avoid optional metadata writes when possible, such as `git --no-optional-locks status` instead of `git status`.

// terminal_tool.rs:L91:C054
// /// - Always prepend `GIT_EDITOR=true ` to any git command that may invoke an editor, including `git rebase`, `git commit`, `git merge`, and `git tag`. Example: `GIT_EDITOR=true git rebase origin/main` (NOT `git rebase origin/main`).

// terminal_tool.rs:L92:C055
// /// - For other commands that may open a pager or editor, set `PAGER=cat` and/or `EDITOR=true` similarly.

// terminal_tool.rs:L95:C056
// /// The one-liner command to execute. Do not include shell substitutions or interpolations such as `$VAR`, `${VAR}`, `$(...)`, backticks, `$((...))`, `<(...)`, or `>(...)`; resolve those values first or ask the user for the literal value to use.

// terminal_tool.rs:L96:C057
// ///

// terminal_tool.rs:L97:C058
// /// REMINDER: read-only git commands (`git log`, `git diff`, `git show`, `git blame`) MUST include `--no-pager` (e.g. `git --no-pager log`). Prefer `git --no-optional-locks status` over `git status` to avoid optional metadata writes. Git commands that may open an editor (`git rebase`, `git commit`, `git merge`, `git tag`) MUST be prefixed with `GIT_EDITOR=true ` (e.g. `GIT_EDITOR=true git rebase origin/main`). Otherwise the terminal will hang.

// terminal_tool.rs:L99:C059
// /// Working directory: a project root directory or any subdirectory of one, given by name or absolute path. E.g. `my-project/src`, `/home/user/my-project`, or on Windows `my-project\src` or `C:\Users\me\my-project`.

// terminal_tool.rs:L101:C060
// /// Optional maximum runtime (in milliseconds). If exceeded, the running terminal task is killed.

// terminal_tool.rs:L103:C061
// /// Return only the first N lines of terminal output to the model after the command finishes. Do not pipe output to `head`; use this parameter instead so the user can still see live output. Avoid requesting too many lines, or the response may waste tokens or exceed the context window.

// terminal_tool.rs:L106:C062
// /// Return only the last N lines of terminal output to the model after the command finishes. Do not pipe output to `tail`; use this parameter instead so the user can still see live output. Avoid requesting too many lines, or the response may waste tokens or exceed the context window.

// terminal_tool.rs:L109:C063
// /// Hosts the command needs outbound network access to.

// terminal_tool.rs:L110:C064
// ///

// terminal_tool.rs:L111:C065
// /// Sandboxed commands cannot reach the network by default. List the hosts

// terminal_tool.rs:L112:C066
// /// the command needs (e.g. `["github.com", "*.npmjs.org"]`) when running

// terminal_tool.rs:L113:C067
// /// commands that fetch or upload (installing dependencies, cloning,

// terminal_tool.rs:L114:C068
// /// pushing, downloading, etc.). Each entry must be a hostname or a

// terminal_tool.rs:L115:C069
// /// leading-`*.` subdomain wildcard; IP literals and other wildcards are

// terminal_tool.rs:L116:C070
// /// rejected. Requesting network access triggers a user approval prompt, so

// terminal_tool.rs:L117:C071
// /// only list hosts you expect the command to need.

// terminal_tool.rs:L125:C072
// /// Set to `true` only if the command needs outbound network access to

// terminal_tool.rs:L126:C073
// /// hosts you can't enumerate up front.

// terminal_tool.rs:L127:C074
// ///

// terminal_tool.rs:L128:C075
// /// This grants unrestricted outbound network access. On platforms that

// terminal_tool.rs:L129:C076
// /// support host-specific grants, prefer `allow_hosts` with specific

// terminal_tool.rs:L130:C077
// /// hostnames whenever possible, so the user knows what's being approved.

// terminal_tool.rs:L131:C078
// /// Requesting it triggers a user approval prompt.

// terminal_tool.rs:L134:C079
// /// Paths the command needs to write to outside the default-writable

// terminal_tool.rs:L135:C080
// /// locations.

// terminal_tool.rs:L136:C081
// ///

// terminal_tool.rs:L143:C082
// /// Provide absolute or worktree-relative paths; each

// terminal_tool.rs:L144:C083
// /// directory grants write access to its whole subtree. Prefer this over

// terminal_tool.rs:L145:C084
// /// `allow_fs_write_all` whenever you can enumerate the paths. Requesting

// terminal_tool.rs:L146:C085
// /// paths triggers a user approval prompt. Git metadata paths cannot be

// terminal_tool.rs:L147:C086
// /// requested and will never be made writable while sandboxed.

// terminal_tool.rs:L162:C087
// /// Set to `true` only when the command needs to write outside the

// terminal_tool.rs:L163:C088
// /// default-writable locations but the specific paths cannot be

// terminal_tool.rs:L164:C089
// /// enumerated up front.

// terminal_tool.rs:L165:C090
// ///

// terminal_tool.rs:L166:C091
// /// This is a broad escape hatch — prefer `fs_write_paths` whenever the

// terminal_tool.rs:L167:C092
// /// set of paths is known. Protected Git metadata remains read-only.

// terminal_tool.rs:L168:C093
// /// Requesting it triggers a user approval prompt.

// terminal_tool.rs:L172:C094
// /// Set to `true` only as a last resort, to run the command fully outside

// terminal_tool.rs:L173:C095
// /// the sandbox.

// terminal_tool.rs:L174:C096
// ///

// terminal_tool.rs:L175:C097
// /// First try the narrower options (`allow_hosts`, `fs_write_paths`, or

// terminal_tool.rs:L176:C098
// /// `allow_fs_write_all`); use this only when the command

// terminal_tool.rs:L177:C099
// /// needs behavior the sandbox can't grant on a per-permission basis,

// terminal_tool.rs:L178:C100
// /// including commands that must write Git metadata.

// terminal_tool.rs:L179:C101
// /// Requesting it triggers a user approval prompt.

// terminal_tool.rs:L182:C102
// /// A short justification for why this command needs the sandbox

// terminal_tool.rs:L183:C103
// /// permission(s) it requests (`allow_hosts`, `allow_all_hosts`,

// terminal_tool.rs:L184:C104
// /// `fs_write_paths`, `allow_fs_write_all`, or `unsandboxed`).

// terminal_tool.rs:L185:C105
// ///

// terminal_tool.rs:L186:C106
// /// Required whenever you request any of those permissions; omit it for

// terminal_tool.rs:L187:C107
// /// ordinary commands that request none. Write it in your own voice — it

// terminal_tool.rs:L188:C108
// /// is shown to the user, attributed to you, when they're asked to approve

// terminal_tool.rs:L189:C109
// /// the request.

// terminal_tool.rs:L403:C110
// // Standing permissions the user already approved — in settings or "for this

// terminal_tool.rs:L404:C111
// // thread" — that every command in the thread inherits and that the model

// terminal_tool.rs:L405:C112
// // cannot narrow. The actually-enforced policy is always at least this

// terminal_tool.rs:L406:C113
// // permissive, so a request asking for something *more* restrictive would be

// terminal_tool.rs:L407:C114
// // silently widened to the floor and mislead the model about its real access.

// terminal_tool.rs:L408:C115
// // Reject such requests with an explanation instead of running them.

// terminal_tool.rs:L419:C116
// // The user turned the sandbox off for this thread, so every command

// terminal_tool.rs:L420:C117
// // runs without one and no sandbox-scoping field can take effect.

// terminal_tool.rs:L421:C118
// // Name exactly which ones the model set so it can drop them.

// terminal_tool.rs:L466:C119
// // Validate the model-supplied host patterns up front. Malformed input is

// terminal_tool.rs:L467:C120
// // the model's responsibility, so surface it back as a tool-call error

// terminal_tool.rs:L468:C121
// // (the model retries) rather than letting the user approve a request that

// terminal_tool.rs:L469:C122
// // then fails.

// terminal_tool.rs:L476:C123
// // Host-specific network access is enforced by a loopback proxy that

// terminal_tool.rs:L477:C124
// // confines the sandbox to its port. A non-local project's terminal can't

// terminal_tool.rs:L478:C125
// // reach the proxy. Reject the narrower request rather than silently

// terminal_tool.rs:L479:C126
// // widening it to all-host access.

// terminal_tool.rs:L505:C127
// // On Linux the sandbox (bwrap) can only bind a path that already exists,

// terminal_tool.rs:L506:C128
// // and granting a not-yet-existing path would silently widen the grant to

// terminal_tool.rs:L507:C129
// // its nearest existing ancestor directory. Reject anything that

// terminal_tool.rs:L508:C130
// // isn't an already-existing directory so the user is only ever asked to

// terminal_tool.rs:L509:C131
// // approve — and only ever grants — exactly the paths shown to them.

// terminal_tool.rs:L525:C132
// // Resolve each requested path to its canonical target now, at approval

// terminal_tool.rs:L526:C133
// // intake, and carry the pair forward. Persisting the resolved canonical is

// terminal_tool.rs:L527:C134
// // what lets enforcement rebuild the grant via a verifying reopen rather than

// terminal_tool.rs:L528:C135
// // re-resolving the requested path by string (closing a symlink TOCTOU). A

// terminal_tool.rs:L529:C136
// // path that can't be resolved is dropped — fail-closed.

// terminal_tool.rs:L580:C137
// // Build the sandbox request, then decide whether we can actually sandbox.

// terminal_tool.rs:L581:C138
// // The sandbox itself never silently runs a command unsandboxed: if it can't

// terminal_tool.rs:L582:C139
// // create the sandbox it aborts. As the consumer we may still run the command

// terminal_tool.rs:L583:C140
// // without a sandbox (when the user has opted into that), but we record

// terminal_tool.rs:L584:C141
// // *why* in `sandbox_not_applied` so we can warn the user and tell the agent.

// terminal_tool.rs:L585:C142
// // A standing "run unsandboxed for this thread" grant (any platform) and the

// terminal_tool.rs:L586:C143
// // Linux/Windows sandbox-creation fallbacks reassign this; on platforms

// terminal_tool.rs:L587:C144
// // without a sandbox integration the binding stays `None` and wouldn't need

// terminal_tool.rs:L588:C145
// // `mut`.

// terminal_tool.rs:L597:C146
// // Every command in this thread runs unsandboxed because the user

// terminal_tool.rs:L598:C147
// // approved it — a model-requested "run unsandboxed" escape granted

// terminal_tool.rs:L599:C148
// // for the thread, or the sandbox-creation fallback after a failure.

// terminal_tool.rs:L600:C149
// // Record why so the model is told it ran without isolation.

// terminal_tool.rs:L625:C150
// // The viability check runs a brief probe subprocess, so do it off

// terminal_tool.rs:L626:C151
// // the main thread. On Linux and Windows the sandbox can genuinely be

// terminal_tool.rs:L627:C152
// // unavailable (missing `bwrap`, disabled user namespaces, a Windows

// terminal_tool.rs:L628:C153
// // build without Process Security Environment support, …); rather

// terminal_tool.rs:L629:C154
// // than silently failing open, we ask the user how to proceed and let

// terminal_tool.rs:L630:C155
// // them retry after fixing their environment. (On macOS the probe

// terminal_tool.rs:L631:C156
// // never fails, so this prompt isn't offered there.)

// terminal_tool.rs:L632:C157
// // Each retry re-probes from scratch, so the failure reason shown to

// terminal_tool.rs:L633:C158
// // the user reflects the *current* environment (e.g. it can change

// terminal_tool.rs:L634:C159
// // from "no bwrap" to "bwrap is setuid" after they install one).

// terminal_tool.rs:L649:C160
// // Distinct from the intentional skips above (settings / thread

// terminal_tool.rs:L650:C161
// // grant): the sandbox was requested but couldn't be created.

// terminal_tool.rs:L696:C162
// // On macOS the probe only fails when the policy itself

// terminal_tool.rs:L697:C163
// // can't be built (e.g. a required write grant or `.git`

// terminal_tool.rs:L698:C164
// // protection no longer exists or fails its verifying

// terminal_tool.rs:L699:C165
// // reopen). Running the command anyway would silently

// terminal_tool.rs:L700:C166
// // drop access the user approved — or a safety-critical

// terminal_tool.rs:L701:C167
// // protection — so fail closed with the reason instead.

// terminal_tool.rs:L735:C168
// // When sandboxing was active but the command ran without a sandbox (a

// terminal_tool.rs:L736:C169
// // settings opt-out, a thread grant, or a sandbox-creation failure the user

// terminal_tool.rs:L737:C170
// // chose to run through), tell the agent so it can account for the weaker

// terminal_tool.rs:L738:C171
// // isolation. Computed here — after the Windows fallback above may have set

// terminal_tool.rs:L739:C172
// // the reason — so every affected command communicates the state.

// terminal_tool.rs:L813:C173
// /// Resolve model-requested write paths into absolute paths.

// terminal_tool.rs:L814:C174
// ///

// terminal_tool.rs:L815:C175
// /// Relative paths are resolved against the command's working directory when

// terminal_tool.rs:L816:C176
// /// known, otherwise against the project's first worktree root. Paths that

// terminal_tool.rs:L817:C177
// /// can't be made absolute (relative paths with no base) are dropped. The

// terminal_tool.rs:L818:C178
// /// resulting paths are shown to the user for approval, so resolving against

// terminal_tool.rs:L819:C179
// /// model-controlled inputs is safe — nothing is granted without that prompt.

// terminal_tool.rs:L839:C180
// /// Pure path-joining step of [`resolve_write_paths`], split out so it can be

// terminal_tool.rs:L840:C181
// /// unit-tested without a `Project`/`App`.

// terminal_tool.rs:L841:C182
// ///

// terminal_tool.rs:L842:C183
// /// Each path is lexically normalized (resolving `.`/`..`) so that later

// terminal_tool.rs:L843:C184
// /// subtree-containment checks and the user-facing approval prompt operate on

// terminal_tool.rs:L844:C185
// /// the same path the sandbox will ultimately enforce. Relative paths with no

// terminal_tool.rs:L845:C186
// /// base, and paths that traverse above the filesystem root, are dropped.

// terminal_tool.rs:L861:C187
// /// Convert a (validated) network request into the access mode enforced by the

// terminal_tool.rs:L862:C188
// /// terminal sandbox.

// terminal_tool.rs:L885:C189
// /// Parse and validate the model's network escalation request. `allow_all_hosts`

// terminal_tool.rs:L886:C190
// /// subsumes any specific `allow_hosts` list. Returns an error string suitable

// terminal_tool.rs:L887:C191
// /// for showing back to the model when a host pattern is malformed.

// terminal_tool.rs:L1051:C192
// // Skip single-file worktrees: a file can't be a working directory.

// terminal_tool.rs:L1065:C193
// /// Resolves a `cd` argument to an absolute worktree directory. `cd` may be a

// terminal_tool.rs:L1066:C194
// /// worktree's root name or an absolute path to a worktree or a subdirectory

// terminal_tool.rs:L1067:C195
// /// therein.

// terminal_tool.rs:L1068:C196
// ///

// terminal_tool.rs:L1069:C197
// /// Absolute paths are classified with the project's [`PathStyle`] rather than

// terminal_tool.rs:L1070:C198
// /// the host's, so an absolute POSIX path resolves correctly on a Windows host

// terminal_tool.rs:L1071:C199
// /// driving a WSL/SSH project (#60040).

// terminal_tool.rs:L1072:C200
// ///

// terminal_tool.rs:L1073:C201
// /// Both `cd` and the worktree roots are lexically normalized before prefix

// terminal_tool.rs:L1074:C202
// /// matching. This resolves `.` and `..` components up front, so a path that

// terminal_tool.rs:L1075:C203
// /// escapes a worktree does not have that worktree's root as a prefix and is

// terminal_tool.rs:L1076:C204
// /// rejected (#60014). On Windows-style projects it also unifies `/` and `\`

// terminal_tool.rs:L1077:C205
// /// separators, since models frequently write `C:/foo/bar` for a root stored

// terminal_tool.rs:L1078:C206
// /// as `C:\foo\bar`.
