// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/sandbox/src/macos_seatbelt.rs, rank 154.
// Zed revision: 1ee5d079e0c70319134f3579db345be210b808bb.
// macOS Seatbelt sandbox integration.
//
// This module is specifically about Apple's Seatbelt sandbox API — the
// macOS-only kernel-level sandboxing framework, accessed via the
// `sandbox-exec(1)` command-line tool and a Seatbelt-specific config
// file (a Scheme-like policy language documented in Apple's
// `sandbox.h` and the `sandbox-exec` man page).
//
// The integration wraps a shell invocation by:
//
// 1. Generating a Seatbelt config file (a string of Scheme-like rules)
//    from the requested [`SandboxPermissions`].
// 2. Writing it to a temporary file on disk (a [`SeatbeltConfigFile`],
//    which cleans itself up when dropped).
// 3. Returning the program/args needed to launch the original command
//    under `sandbox-exec -f <config-path>`.
//
// Reads are permitted by default; writes are restricted to a caller-
// provided list of directories; IP network access and unrestricted writes
// must be opted into per command. Callers may separately allow specific
// Unix domain sockets for local IPC; those do not permit sending packets to
// other machines.
module macosseatbelt

import encoding.utf8.validate

// Per-command relaxations of the default Seatbelt sandbox.
//
// All-false is the default, fully-sandboxed run. Setting any field
// requires user approval before the command is launched.
//
// There are some baseline OS operations (e.g. arbitrary hardware access)
// that are disallowed by Seatbelt's baseline policy regardless of these
// flags; even with everything `true` here those operations stay denied.
// The only way to allow them is to skip the sandbox entirely (which this
// module deliberately doesn't expose).
pub struct SandboxPermissions {
pub:
// Network access policy for the command.
    network NetworkAccess
// With [`NetworkAccess::LocalhostPort`], whether the command may also
// reach the system services for network configuration and TLS trust
// evaluation. They run outside the sandbox, and `trustd` fetches URLs
// named in certificates it is given, so they are a way around the proxy.
// [`NetworkAccess::All`] always includes them, and
// [`NetworkAccess::None`] never does.
    allow_system_network_services bool
// Allow unrestricted filesystem writes.
    allow_fs_write bool
}

// Network-access setting for a sandboxed command.
//
// The default ([`NetworkAccess::None`]) blocks all outbound network at the
// Seatbelt layer. [`NetworkAccess::LocalhostPort`] confines the command to a
// single loopback port — used to force all egress through the in-process
// HTTP/HTTPS proxy that enforces a hostname allowlist (see the `http_proxy`
// crate). [`NetworkAccess::All`] lifts the restriction entirely.
// V represents Rust's scalar enum payload using a copyable tag and u16.
pub struct NetworkAccess {
pub:
    mode NetworkMode
    port u16
}

pub enum NetworkMode {
// All outbound network blocked.
    none
// Outbound TCP allowed only to `localhost:<port>`. Used to confine
// sandboxed commands to the in-process HTTP/HTTPS proxy.
    localhost_port
// All outbound network allowed.
    all
}

// The eight source parameters are grouped without changing their ownership.
// generate_seatbelt_config borrows this request; it retains no references to it.
pub struct ConfigRequest implements IClone {
pub:
    writable_directories []string
    protected_paths []string
    protected_file_names []ProtectedFileName
    paths_disallowing_reads []string
    paths_allowing_reads []string
    allowed_unix_socket_paths []string
    allowed_tcp_ports []u16
    permissions SandboxPermissions
}

// Sibling sandbox::ProtectedFileName boundary. This keeps the sibling's
// validated single-component invariant while its complete module is separate.
pub struct ProtectedFileName implements IClone {
    value string
}

pub fn new_protected_file_name(name string) !ProtectedFileName {
    if !validate.utf8_string(name) {
        return error('invalid protected file name: invalid UTF-8')
    }
    problem := if name.len == 0 { 'must not be empty' }
        else if name == '.' || name == '..' { 'must not be . or ..' }
        else if name.contains('/') { 'must not contain /' }
        else if name.contains('\x00') { 'must not contain a NUL byte' }
        else { '' }
    if problem.len > 0 {
        return error('invalid protected file name ' + name + ': ' + problem)
    }
    return ProtectedFileName{value: name}
}

pub fn (name &ProtectedFileName) as_str() &string {
    return &name.value
}
