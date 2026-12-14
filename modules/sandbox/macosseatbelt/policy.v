// SPDX-License-Identifier: GPL-3.0-or-later
module macosseatbelt

import encoding.utf8.validate
import strings

// Exact Seatbelt policy text from Rust line 284, including policy comments.
const base_profile = '(version 1)

; Start by denying everything
(deny default)

; Allow reading from the entire filesystem
(allow file-read*)

; Allow process execution
(allow process-exec*)
(allow process-fork)

; Allow signal handling
(allow signal)

; Allow sysctl reads (needed for many system calls)
(allow sysctl-read)

; Mach service lookups. This is an ALLOWLIST, not a blanket `(allow mach-lookup)`.
; An unrestricted mach-lookup lets a sandboxed command reach LaunchServices /
; launchd and have a process spawned *outside* the sandbox (e.g. `open -a
; Terminal`, or opening a crafted `.app`) — the launched process does not inherit
; this profile, so that is a full sandbox escape. So we allow only the services
; ordinary dev tooling needs and deliberately EXCLUDE the LaunchServices/launchd
; endpoints (closing that escape), the pasteboard (silent clipboard theft), and
; audio (mic/privacy). Curated from Codex\'s and Chromium\'s Seatbelt policies; add
; an entry here (with a comment) if a legitimate toolchain needs another service.
; A non-existent name is simply never matched, so erring toward including
; plausible infrastructure services is safe.
(allow mach-lookup
    ; identity: user & group resolution (getpwuid, id, whoami, perm checks)
    (global-name "com.apple.system.opendirectoryd.libinfo")
    (global-name "com.apple.system.opendirectoryd.membership")
    (global-name "com.apple.system.DirectoryService.libinfo_v1")
    ; per-user temp/cache dir resolution (\$TMPDIR, /var/folders/...)
    (global-name "com.apple.bsd.dirhelper")
    ; CFPreferences (pervasive in Apple frameworks linked by dev tools).
    ; Chromium denies cfprefsd.daemon to force in-process prefs; we follow Codex
    ; and allow it since dev commands legitimately use many prefs domains — it\'s
    ; a prefs read/write, not an escape.
    (global-name "com.apple.cfprefsd.daemon")
    (global-name "com.apple.cfprefsd.agent")
    (local-name "com.apple.cfprefsd.agent")
    ; logging / diagnostics (os_log, ASL, Darwin notifications)
    (global-name "com.apple.logd")
    (global-name "com.apple.logd.events")
    (global-name "com.apple.system.logger")
    (global-name "com.apple.diagnosticd")
    (global-name "com.apple.system.notification_center")
    ; Apple telemetry (data goes to Apple only; harmless, avoids init latency)
    (global-name "com.apple.analyticsd")
    (global-name "com.apple.analyticsd.messagetracer")
    ; power assertions (caffeinate / prevent idle sleep during long builds)
    (global-name "com.apple.PowerManagement.control")
    ; developer-tools automation-mode flag (our workload is dev tooling)
    (global-name "com.apple.dt.automationmode.reader"))

; Allow pseudo-terminal operations
(allow pseudo-tty)
(allow file-read* file-write* file-ioctl
    (literal "/dev/ptmx"))
(allow file-read* file-write*
    (require-all
        (regex #"^/dev/ttys[0-9]+\$")
        (extension "com.apple.sandbox.pty")))

; The command\'s PTY is allocated after this profile is generated, so its slave
; TTY path isn\'t known here and may lack the `com.apple.sandbox.pty` extension.
; Allow ioctls on slave TTYs so interactive shells and signing prompts can
; manipulate terminal state. Seatbelt can\'t filter by ioctl request number, so
; this can\'t exclude input-injection ioctls (e.g. TIOCSTI) specifically. The
; residual risk is bounded by the kernel, not by this profile: XNU\'s TIOCSTI
; handler (bsd/kern/tty.c) rejects a non-root caller unless the target TTY is
; the caller\'s own controlling terminal (EACCES otherwise). Each agent command
; runs in its own dedicated PTY, so the only TTY it can inject into is that
; throwaway PTY, not the user\'s interactive terminal. The regex is also anchored
; so it matches only `/dev/ttysNNN` device nodes.
(allow file-ioctl
    (regex #"^/dev/ttys[0-9]+\$"))
'

// Exact Seatbelt policy text from Rust line 371, including policy comments.
const profile_1 = '
; Block reads of a path disallowing reads
(deny file-read*
    (subpath "{escaped_path}"))
'

// Exact Seatbelt policy text from Rust line 381, including policy comments.
const profile_2 = '
; Allow reads of a path allowing reads
(allow file-read*
    (subpath "{escaped_path}"))
'

// Exact Seatbelt policy text from Rust line 391, including policy comments.
const profile_3 = '
; Allow unrestricted filesystem writes
(allow file-write*)
'

// Exact Seatbelt policy text from Rust line 400, including policy comments.
const profile_4 = '
; Allow writing to a permitted directory
(allow file-write*
    (subpath "{escaped_path}"))
'

// Exact Seatbelt policy text from Rust line 409, including policy comments.
const profile_5 = '
; Allow writing to common /dev paths (needed for redirections like 2>/dev/null)
(allow file-write*
    (literal "/dev/null")
    (literal "/dev/zero")
    (literal "/dev/tty")
    (literal "/dev/stdin")
    (literal "/dev/stdout")
    (literal "/dev/stderr")
    (subpath "/dev/fd"))
'

// Exact Seatbelt policy text from Rust line 426, including policy comments.
const profile_6 = '
; Block writes to a path disallowing reads
(deny file-write*
    (subpath "{escaped_path}"))
'

// Exact Seatbelt policy text from Rust line 458, including policy comments.
const profile_7 = '
; Allow writes to a path allowing reads
(allow file-write*
    (subpath "{escaped_path}"))
'

// Exact Seatbelt policy text from Rust line 471, including policy comments.
const profile_8 = '
; Block protected path writes
(deny file-write*
    (subpath "{escaped_path}"))
'

// Exact Seatbelt policy text from Rust line 505, including policy comments.
const profile_9 = '
; Block renaming or removing directories that contain restricted paths
(deny file-write-unlink{pinned_directories})
'

// Exact Seatbelt policy text from Rust line 521, including policy comments.
const profile_10 = '
; Block supplying missing directories that contain protected paths
(deny file-write-create{directories_above_protected_paths})
'

// Exact Seatbelt policy text from Rust line 535, including policy comments.
const profile_11 = '
; Block writes to every file with a protected name
(deny file-write*
    (regex "{escaped_regex}"))
'

// Exact Seatbelt policy text from Rust line 547, including policy comments.
const profile_12 = '
; Allow network access
(allow network*)
'

// Exact Seatbelt policy text from Rust line 560, including policy comments.
const profile_13 = '
; Allow outbound network only to the in-process proxy on localhost
(allow network-outbound (remote tcp "localhost:{port}"))
; Network binds (sandboxed process picking its own ephemeral source port)
(allow network-bind (local ip "localhost:*"))
'

// Exact Seatbelt policy text from Rust line 569, including policy comments.
const profile_14 = '
; Allow raw outbound TCP to a granted destination port, on any host
(allow network-outbound (remote tcp "*:{allowed_tcp_port}"))
'

// Exact Seatbelt policy text from Rust line 577, including policy comments.
const profile_15 = '
; A raw TCP grant means the command resolves hostnames itself (the proxy
; resolves them for proxied requests), and getaddrinfo on macOS asks
; mDNSResponder over this Unix socket rather than sending DNS packets.
(allow system-socket
    (socket-domain AF_UNIX))
(allow network-outbound
    (remote unix-socket
        (literal "/private/var/run/mDNSResponder")))
'

// Exact Seatbelt policy text from Rust line 610, including policy comments.
const profile_16 = '
; Extra Mach services for DNS / TLS-trust / network configuration, needed only
; when outbound network is permitted. Still an allowlist that excludes
; LaunchServices/launchd. If hostname resolution fails, add
; `com.apple.mDNSResponder`; if offline code-signature verification of loaded
; dylibs/plugins fails, move the trust services into the base block above.
(allow mach-lookup
    ; network / DNS configuration
    (global-name "com.apple.SystemConfiguration.configd")
    (global-name "com.apple.SystemConfiguration.DNSConfiguration")
    (global-name "com.apple.networkd")
    ; TLS certificate trust / keychain / revocation
    (global-name "com.apple.SecurityServer")
    (global-name "com.apple.trustd")
    (global-name "com.apple.trustd.agent")
    (global-name "com.apple.ocspd"))
'

// Exact Seatbelt policy text from Rust line 632, including policy comments.
const profile_17 = '
; Allow local IPC to inherited Unix domain sockets. Seatbelt models this as
; network-outbound, but this does not permit IP networking or sending packets
; to other machines.
;
; `system-socket` only governs the `socket()` syscall (creating an AF_UNIX
; socket), which is harmless on its own. The capability that matters,
; `connect()`, stays gated by the per-path `network-outbound (remote
; unix-socket ...)` rules below, so `(deny default)` still blocks connecting to
; any socket not explicitly allow-listed.
(allow system-socket
    (socket-domain AF_UNIX))
'

// Exact Seatbelt policy text from Rust line 650, including policy comments.
const profile_18 = '(allow network-outbound
    (remote unix-socket
        (literal "{escaped_path}")))
'


// Generate a Seatbelt config string that reads everywhere by default.
// Writes to each entry in `writable_directories` (typically the project's
// worktree paths plus any per-command scratch directory the caller wants
// allowed) and the standard `/dev/*` write targets are also allowed by
// default. Writes to paths in `protected_paths` are denied even when they
// would otherwise be writable; contents remain readable. The same holds for
// any path whose final component matches one of `protected_file_names`.
// Paths in `paths_disallowing_reads` can be neither read nor written, except
// inside `paths_allowing_reads`, which behave as if none of those covered
// them. The directories above a protected path or a path disallowing reads
// can't be renamed or removed, and a missing directory above a protected path
// can't be created. Unix
// domain socket paths in `allowed_unix_socket_paths` are reachable for local
// IPC even when IP network access is otherwise blocked. This does not permit
// sending packets to other machines. With [`NetworkAccess::LocalhostPort`],
// raw outbound TCP to each of `allowed_tcp_ports` is also allowed, on any host.
//
// Network access and unrestricted filesystem writes must be requested via
// [`SandboxPermissions`].
//
// The returned string is the textual content to write to the
// [`SeatbeltConfigFile`] passed to `sandbox-exec -f`.
pub fn generate_seatbelt_config(request &ConfigRequest) !string {
// These paths are already the canonical identities captured once, at
// validation time, inside each `HostFilesystemLocation` (resolving symlinks
// and, for a not-yet-created leaf, its existing parent). We deliberately do
// NOT re-canonicalize here: re-resolving a path at profile-generation time
// is the time-of-check-to-time-of-use hole this design closes. Use them
// verbatim as Seatbelt rule literals.
    // The source's PathBuf copies are unnecessary here: the immutable request
    // borrow preserves the same captured path identities until generation ends.
// Unix socket literals are emitted verbatim too. Seatbelt matches a
// `remote unix-socket` literal against the resolved socket path, so only a
// canonical path ever matches.
    mut config := strings.new_builder(base_profile.len + 1024)
    config.write_string(base_profile)
// Seatbelt applies the last matching rule, so each allow must follow the
// denies for allowing to win.
    for i in 0 .. request.paths_disallowing_reads.len {
        path := request.paths_disallowing_reads[i].clone()
        escaped := escape_sandbox_path(&path)!
        config.write_string(profile_1.replace('{escaped_path}', escaped))
    }
    for i in 0 .. request.paths_allowing_reads.len {
        path := request.paths_allowing_reads[i].clone()
        escaped := escape_sandbox_path(&path)!
        config.write_string(profile_2.replace('{escaped_path}', escaped))
    }
    if request.permissions.allow_fs_write {
        config.write_string(profile_3)
    } else {
        for i in 0 .. request.writable_directories.len {
            path := request.writable_directories[i].clone()
        escaped := escape_sandbox_path(&path)!
            config.write_string(profile_4.replace('{escaped_path}', escaped))
        }
        config.write_string(profile_5)
    }
    for i in 0 .. request.paths_disallowing_reads.len {
        path := request.paths_disallowing_reads[i].clone()
        escaped := escape_sandbox_path(&path)!
        config.write_string(profile_6.replace('{escaped_path}', escaped))
    }
// A path allowing reads is writable exactly where it would be if no path
// disallowing reads covered it: everywhere with unrestricted writes, otherwise where it overlaps a
// writable directory (whichever of the two is nested in the other).
    mut writable_allowing_paths := []string{}
    for i in 0 .. request.paths_allowing_reads.len {
        allowing := request.paths_allowing_reads[i].clone()
        if request.permissions.allow_fs_write {
            writable_allowing_paths << allowing.clone()
            continue
        }
        for j in 0 .. request.writable_directories.len {
            writable := request.writable_directories[j].clone()
            overlap := if path_starts_with(&allowing, &writable) {
                allowing.clone()
            } else if path_starts_with(&writable, &allowing) {
                writable.clone()
            } else {
                continue
            }
            mut contains := false
            for k in 0 .. writable_allowing_paths.len {
                candidate := writable_allowing_paths[k].clone()
                if compare_paths(&candidate, &overlap) == 0 {
                    contains = true
                    break
                }
            }
            if !contains { writable_allowing_paths << overlap }
        }
    }
    for i in 0 .. writable_allowing_paths.len {
        path := writable_allowing_paths[i].clone()
        escaped := escape_sandbox_path(&path)!
        config.write_string(profile_7.replace('{escaped_path}', escaped))
    }
    for i in 0 .. request.protected_paths.len {
        path := request.protected_paths[i].clone()
        escaped := escape_sandbox_path(&path)!
// `subpath` already matches the path itself plus everything beneath it,
// so no redundant `literal` rule is needed.
        config.write_string(profile_8.replace('{escaped_path}', escaped))
    }
// Seatbelt checks the path at each access, so a rule for a path stops
// applying once a directory above it is renamed away: the content can be
// changed or read at its new location and the directory renamed back.
// Renaming a directory away, removing it, and renaming another directory
// over it all check `file-write-unlink` on its path, so denying that pins
// every directory above a protected path or a path disallowing reads.
// `literal` matches only the directory itself, so entries inside it stay
// creatable, renamable, and removable.
    mut pinned_paths := []string{}
    for i in 0 .. request.protected_paths.len {
        pinned_paths << request.protected_paths[i].clone()
    }
    for i in 0 .. request.paths_disallowing_reads.len {
        pinned_paths << request.paths_disallowing_reads[i].clone()
    }
    pinned_directories := directories_above(&pinned_paths)!
    if pinned_directories.len > 0 {
        config.write_string(profile_9.replace('{pinned_directories}', pinned_directories))
    }
// Where a directory above a protected path is missing, the command could
// supply it as a symlink, or as a directory prepared elsewhere and renamed
// into place, with content of its own choosing already at the protected
// path. `file-write-create` can't tell those from a new empty directory,
// so such a directory can't be created at all. A path disallowing reads
// needs no such rule: content supplied that way is the command's own.
    protected_directories := directories_above(&request.protected_paths)!
    if protected_directories.len > 0 {
        config.write_string(profile_10.replace('{directories_above_protected_paths}', protected_directories))
    }
// Seatbelt applies the last matching rule, so these denies must follow the
// writable-path allows above. `file-write*` covers creating, writing,
// truncating, unlinking, renaming (source and destination), and creating
// hard or symbolic links.
    for i in 0 .. request.protected_file_names.len {
        name := request.protected_file_names[i].clone()
        expression := protected_file_name_regex(&name)
        escaped := escape_sandbox_string(&expression)
        config.write_string(profile_11.replace('{escaped_regex}', escaped))
    }
    match request.permissions.network.mode {
        .none {}
        .all {
            config.write_string(profile_12)
        }
        .localhost_port {
// Seatbelt rejects IP literals in `(remote tcp ...)` rules — it
// only accepts `*` or `localhost` as the host part. The runtime
// resolves correctly when the sandboxed process connects to
// `127.0.0.1:<port>`, so this is a syntactic constraint, not a
// routing one.
            config.write_string(profile_13.replace('{port}', request.permissions.network.port.str()))
            for port in request.allowed_tcp_ports {
                config.write_string(profile_14.replace('{allowed_tcp_port}', port.str()))
            }
            if request.allowed_tcp_ports.len > 0 {
                config.write_string(profile_15)
            }
        }
    }
// When outbound network is permitted at all, tools that do their own DNS
// resolution, TLS trust evaluation, and network-configuration lookups need a
// few more Mach services. Kept out of the base allowlist so a no-network
// command can't reach them. Still an allowlist (mirrors Codex's Seatbelt
// network policy) that excludes LaunchServices/launchd.
//
// These services run outside the sandbox with unrestricted network access.
// `trustd` fetches the issuer and revocation URLs named in a certificate it
// is asked to evaluate, so a command confined to the proxy can still use it
// to send data to any host. A caller that needs the proxy's allowlist to
// hold therefore leaves them out.
    system_network_services := match request.permissions.network.mode {
        .none { false }
        .localhost_port { request.permissions.allow_system_network_services }
        .all { true }
    }
    if system_network_services {
        config.write_string(profile_16)
    }
    if request.allowed_unix_socket_paths.len > 0 {
        config.write_string(profile_17)
        for i in 0 .. request.allowed_unix_socket_paths.len {
            path := request.allowed_unix_socket_paths[i].clone()
        escaped := escape_sandbox_path(&path)!
            config.write_string(profile_18.replace('{escaped_path}', escaped))
        }
    }
    return config.str()
}

// Escape a path for use in a Seatbelt config string.
//
// Seatbelt configs use a Scheme-like syntax where certain characters need
// to be handled carefully.
pub fn escape_sandbox_path(path &string) !string {
    if !validate.utf8_string(*path) {
        return error('path contains invalid UTF-8: ' + display_path(path))
    }
    return escape_sandbox_string(path)
}

// Escape text for use inside a double-quoted Seatbelt string literal.
pub fn escape_sandbox_string(text &string) string {
    return text.replace('\\', '\\\\').replace('"', '\\"')
}

// Build a regex matching any absolute path whose final component is `name`.
//
// Every regex metacharacter is backslash-escaped so the name matches
// literally. ASCII letters become classes such as `[eE]` because APFS is
// case-insensitive by default and Seatbelt's regex has no case-insensitive
// flag. Non-ASCII characters are not case-folded.
pub fn protected_file_name_regex(name &ProtectedFileName) string {
    mut expression := strings.new_builder(name.value.len * 4 + 2)
    expression.write_u8(47)
    // UTF-8 continuation bytes cannot overlap ASCII metacharacters. Copying
    // non-ASCII bytes unchanged is identical to iterating Rust Unicode chars.
    for character in name.value {
        if (character >= 97 && character <= 122) || (character >= 65 && character <= 90) {
            lower := if character >= 65 && character <= 90 { character + 32 } else { character }
            expression.write_u8(91)
            expression.write_u8(lower)
            expression.write_u8(lower - 32)
            expression.write_u8(93)
        } else {
            if character in [u8(92), 46, 94, 36, 124, 63, 42, 43, 40, 41, 91, 93, 123, 125] {
                expression.write_u8(92)
            }
            expression.write_u8(character)
        }
    }
    expression.write_u8(36)
    return expression.str()
}

// Rust Path::components on macOS/POSIX: repeated separators and internal '.'
// are skipped, '..' is retained, and a leading relative '.' is significant.
// These are lexical operations. Never resolve symlinks or re-canonicalize.
fn path_components(path &string) []string {
    mut result := []string{}
    if path.starts_with('/') { result << '/' }
    parts := path.split('/')
    for i in 0 .. parts.len {
        part := &parts[i]
        if part.len == 0 { continue }
        if *part == '.' {
            if i == 0 && !path.starts_with('/') { result << '.' }
            continue
        }
        result << part.clone()
    }
    return result
}

fn path_starts_with(path &string, base &string) bool {
    parts := path_components(path)
    prefix := path_components(base)
    if prefix.len > parts.len { return false }
    for i in 0 .. prefix.len {
        if parts[i] != prefix[i] { return false }
    }
    return true
}

fn compare_paths(a &string, b &string) int {
    aa := path_components(a)
    bb := path_components(b)
    limit := if aa.len < bb.len { aa.len } else { bb.len }
    for i in 0 .. limit {
        a_rank := component_rank(&aa[i])
        b_rank := component_rank(&bb[i])
        if a_rank < b_rank { return -1 }
        if a_rank > b_rank { return 1 }
        if aa[i] < bb[i] { return -1 }
        if aa[i] > bb[i] { return 1 }
    }
    return if aa.len < bb.len { -1 } else if aa.len > bb.len { 1 } else { 0 }
}

// Rust Component's derived Ord compares variant tags before Normal bytes.
fn component_rank(value &string) int {
    return match *value {
        '/' { 0 }
        '.' { 1 }
        '..' { 2 }
        else { 3 }
    }
}

// Ancestors preserve the original spelling up to their last real component,
// as Rust Components::as_path does. Empty relative parents are included.
fn parent_path(path &string) ?string {
    mut end := path.len
    for end > 0 {
        for end > 1 && (*path)[end - 1] == 47 { end-- }
        if end == 1 && (*path)[0] == 47 { return none }
        mut start := end
        for start > 0 && (*path)[start - 1] != 47 { start-- }
        if path[start..end] == '.' && start > 0 {
            end = start
            continue
        }
        end = start
        break
    }
    if path.len == 0 { return none }
    for end > 1 && (*path)[end - 1] == 47 { end-- }
    // Strip trailing internal '.' from the parent, but keep a leading '.'.
    for end > 1 {
        mut start := end
        for start > 0 && (*path)[start - 1] != 47 { start-- }
        if path[start..end] != '.' { break }
        end = start
        for end > 1 && (*path)[end - 1] == 47 { end-- }
    }
    return path[..end]
}

// Source-local directories_above closure: a sorted unique set of all parents,
// including '/', emitted as escaped literals in component order.
fn directories_above(paths &[]string) !string {
    mut directories := []string{}
    for i in 0 .. paths.len {
        mut current := paths[i].clone()
        for {
            parent := parent_path(&current) or { break }
            mut present := false
            for j in 0 .. directories.len {
                candidate := directories[j].clone()
                if compare_paths(&candidate, &parent) == 0 {
                    present = true
                    break
                }
            }
            if !present { directories << parent.clone() }
            current = parent
        }
    }
    directories.sort_with_compare(compare_paths)
    mut literals := strings.new_builder(directories.len * 32)
    for i in 0 .. directories.len {
        directory := directories[i].clone()
        escaped := escape_sandbox_path(&directory)!
        literals.write_string('\n    (literal "')
        literals.write_string(escaped)
        literals.write_string('")')
    }
    return literals.str()
}

// Path::display adapter: Rust renders invalid Unix path bytes lossily. Consume
// one maximal invalid UTF-8 prefix per replacement character; keep ASCII and
// valid multibyte sequences unchanged.
fn display_path(path &string) string {
    if validate.utf8_string(*path) { return path.clone() }
    mut result := strings.new_builder(path.len)
    mut i := 0
    for i < path.len {
        lead := (*path)[i]
        if lead < 128 {
            result.write_u8(lead)
            i++
            continue
        }
        width := if lead >= 194 && lead <= 223 { 2 }
            else if lead >= 224 && lead <= 239 { 3 }
            else if lead >= 240 && lead <= 244 { 4 }
            else { 0 }
        if width == 0 {
            result.write_string('�')
            i++
            continue
        }
        mut prefix := 1
        for prefix < width && i + prefix < path.len {
            byte := (*path)[i + prefix]
            if byte < 128 || byte > 191 { break }
            if prefix == 1 {
                if (lead == 224 && byte < 160) || (lead == 237 && byte > 159)
                    || (lead == 240 && byte < 144) || (lead == 244 && byte > 143) {
                    break
                }
            }
            prefix++
        }
        if prefix == width {
            result.write_string(path[i..i + width])
            i += width
        } else {
            result.write_string('�')
            i += prefix
        }
    }
    return result.str()
}
