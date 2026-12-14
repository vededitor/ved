// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Original production comments retained verbatim.
module remotessh

// ssh.rs:L42:C001
// /// How long to wait for SSH to connect when no askpass prompt has opened.

// ssh.rs:L48:C002
// /// Whether `kill()` has been called. Separate from `master_process` because

// ssh.rs:L49:C003
// /// reused ControlMaster sessions start with `master_process` as `None`.

// ssh.rs:L123:C004
// // Quote paths for sftp batch parsing and double backslashes for POSIX glob();

// ssh.rs:L124:C005
// // Win32-OpenSSH accepts the same encoding.

// ssh.rs:L178:C006
// /// Extra environment variables needed for the ssh process

// ssh.rs:L202:C007
// // Remove extra whitespaces

// ssh.rs:L235:C008
// // Remove extra whitespaces

// ssh.rs:L363:C009
// // On Windows, `ControlMaster` and `ControlPath` are not supported:

// ssh.rs:L364:C010
// // https://github.com/PowerShell/Win32-OpenSSH/issues/405

// ssh.rs:L365:C011
// // https://github.com/PowerShell/Win32-OpenSSH/wiki/Project-Scope

// ssh.rs:L366:C012
// //

// ssh.rs:L367:C013
// // Using an ugly workaround to detect connection establishment

// ssh.rs:L368:C014
// // -N doesn't work with JumpHosts as windows openssh never closes stdin in that case

// ssh.rs:L587:C015
// // We will try SFTP first, and if that fails, we will fall back to SCP.

// ssh.rs:L588:C016
// // If SCP fails also, we give up and return an error.

// ssh.rs:L589:C017
// // The reason we allow a fallback from SFTP to SCP is that if the user has to specify a password,

// ssh.rs:L590:C018
// // depending on the implementation of SSH stack, SFTP may disable interactive password prompts in batch mode.

// ssh.rs:L591:C019
// // This is for example the case on Windows as evidenced by this implementation snippet:

// ssh.rs:L592:C020
// // https://github.com/PowerShell/openssh-portable/blob/b8c08ef9da9450a94a9c5ef717d96a7bd83f3332/sshconnect2.c#L417

// ssh.rs:L649:C021
// // TODO: Set the `VARS` environment variables, we do not have `env` on windows

// ssh.rs:L650:C022
// // so this needs a different approach

// ssh.rs:L685:C023
// // IMPORTANT: we kill this process when we drop the task that uses it.

// ssh.rs:L723:C024
// /// Check if the user already has an active SSH ControlMaster session for the

// ssh.rs:L724:C025
// /// given destination. See: https://github.com/zed-industries/zed/issues/45271

// ssh.rs:L731:C026
// // Use `ssh -G` to resolve the user's effective SSH config for this host.

// ssh.rs:L732:C027
// // This expands ControlPath tokens (%h, %p, %r, %C, etc.) into actual paths.

// ssh.rs:L768:C028
// // Verify the master is actually alive by sending a control command.

// ssh.rs:L816:C029
// // On non-Windows, check if the user already has an active ControlMaster

// ssh.rs:L817:C030
// // session for this host. If so, reuse it instead of prompting for auth.

// ssh.rs:L841:C031
// // Start the master SSH process, which does not do anything except

// ssh.rs:L842:C032
// // for establish the connection and keep it open, allowing other ssh

// ssh.rs:L843:C033
// // commands to reuse it via a control socket.

// ssh.rs:L1169:C034
// // mkdir fails on windows if the path already exists ...

// ssh.rs:L1269:C035
// // mkdir fails on windows if the path already exists ...

// ssh.rs:L1386:C036
// /// These arguments exist for `ssh` but don't exist / don't have the same semantic for `scp`.

// ssh.rs:L1402:C037
// // scp and sftp have no option for the username, so `--` keeps a destination beginning

// ssh.rs:L1403:C038
// // with `-` from being parsed as an option. They pass the username on to ssh via `-l`.

// ssh.rs:L1413:C039
// // these arguments exist for "ssh" but don't exist / don't have the same semantic for "sftp"

// ssh.rs:L1440:C040
// // We will try SFTP first, and if that fails, we will fall back to SCP.

// ssh.rs:L1441:C041
// // If SCP fails also, we give up and return an error.

// ssh.rs:L1442:C042
// // The reason we allow a fallback from SFTP to SCP is that if the user has to specify a password,

// ssh.rs:L1443:C043
// // depending on the implementation of SSH stack, SFTP may disable interactive password prompts in batch mode.

// ssh.rs:L1444:C044
// // This is for example the case on Windows as evidenced by this implementation snippet:

// ssh.rs:L1445:C045
// // https://github.com/PowerShell/openssh-portable/blob/b8c08ef9da9450a94a9c5ef717d96a7bd83f3332/sshconnect2.c#L417

// ssh.rs:L1532:C046
// // :WARNING: ssh unquotes arguments when executing on the remote :WARNING:

// ssh.rs:L1533:C047
// // e.g. $ ssh host sh -c 'ls -l' is equivalent to $ ssh host sh -c ls -l

// ssh.rs:L1534:C048
// // and passes -l as an argument to sh, not to ls.

// ssh.rs:L1535:C049
// // Furthermore, some setups (e.g. Coder) will change directory when SSH'ing

// ssh.rs:L1536:C050
// // into a machine. You must use `cd` to get back to $HOME.

// ssh.rs:L1537:C051
// // You need to do it like this: $ ssh host "cd; sh -c 'ls -l /tmp'"

// ssh.rs:L1552:C052
// // We're trying to work with: sh, bash, zsh, fish, tcsh, ...?

// ssh.rs:L1561:C053
// // 'cd' prints the current directory in CMD

// ssh.rs:L1600:C054
// // draining all arguments that are explicitly denied

// ssh.rs:L1622:C055
// // Returns the SSH command-line options (without the destination) for building commands.

// ssh.rs:L1623:C056
// // On Linux, this includes the ControlPath option to reuse the existing connection.

// ssh.rs:L1624:C057
// // Note: The destination must be added separately after all options to ensure proper

// ssh.rs:L1625:C058
// // SSH command structure: ssh [options] destination [command]

// ssh.rs:L1660:C059
// /// Best-effort detection of the remote OS version. Failures are logged and

// ssh.rs:L1661:C060
// /// result in `None` rather than failing the connection, since this is only

// ssh.rs:L1662:C061
// /// used for telemetry.

// ssh.rs:L1718:C062
// /// Probes whether the remote host is running Windows.

// ssh.rs:L1719:C063
// ///

// ssh.rs:L1720:C064
// /// This is done by attempting to run a simple Windows-specific command.

// ssh.rs:L1721:C065
// /// If it succeeds and returns Windows-like output, we assume it's Windows.

// ssh.rs:L1727:C066
// // Windows 'ver' command outputs something like "Microsoft Windows [Version 10.0.19045.5011]"

// ssh.rs:L1737:C067
// // The SSH shell is still unknown, encode the script to avoid quoting issues.

// ssh.rs:L1899:C068
// // disallowed: -E, -e, -F, -f, -G, -g, -M, -N, -n, -O, -q, -S, -s, -T, -t, -V, -v, -W

// ssh.rs:L1909:C069
// // The input may be a full command such as `ssh -p 2222 host`, possibly with

// ssh.rs:L1910:C070
// // shell-quoted tokens. Strip the executable after tokenizing so that `'ssh'`

// ssh.rs:L1911:C071
// // is recognized too, while a lone `ssh` is still treated as a hostname.

// ssh.rs:L1966:C072
// // Destination might be: username1@username2@ip2@ip1

// ssh.rs:L1972:C073
// // Handle port parsing, accounting for IPv6 addresses

// ssh.rs:L1973:C074
// // IPv6 addresses can be: 2001:db8::1 or [2001:db8::1]:22

// ssh.rs:L2013:C075
// /// Arguments identifying the remote for `ssh`, which must come after all other options.

// ssh.rs:L2014:C076
// ///

// ssh.rs:L2015:C077
// /// The username is passed via `-l` and the host after `--` so that neither is parsed as

// ssh.rs:L2016:C078
// /// an option when it begins with `-`.

// ssh.rs:L2151:C079
// // For paths starting with ~/, we need $HOME to expand, but the remainder

// ssh.rs:L2152:C080
// // must be properly quoted to prevent command injection.

// ssh.rs:L2153:C081
// // Pattern: cd "$HOME"/'quoted/remainder' - $HOME expands, rest is single-quoted

// ssh.rs:L2204:C082
// // LogLevel=ERROR suppresses the "Connection to ... closed." message while

// ssh.rs:L2205:C083
// // preserving SSH errors.

// ssh.rs:L2208:C084
// // -t forces pseudo-TTY allocation (for interactive use)

// ssh.rs:L2210:C085
// // -T disables pseudo-TTY allocation (for non-interactive piped stdio)

// ssh.rs:L2213:C086
// // The destination must come after all options but before the command

// ssh.rs:L2257:C087
// // Windows OpenSSH has an 8K character limit for command lines. Sending a lot of environment variables easily puts us over the limit.

// ssh.rs:L2258:C088
// // Until we have a better solution for this, we just won't set environment variables for now.

// ssh.rs:L2259:C089
// // for (k, v) in input_env.iter() {

// ssh.rs:L2260:C090
// //     write!(

// ssh.rs:L2261:C091
// //         exec,

// ssh.rs:L2262:C092
// //         "$env:{}={} {} ",

// ssh.rs:L2263:C093
// //         k,

// ssh.rs:L2264:C094
// //         shell_kind.try_quote(v).context("shell quoting")?,

// ssh.rs:L2265:C095
// //         shell_kind.sequential_and_commands_separator()

// ssh.rs:L2266:C096
// //     )?;

// ssh.rs:L2267:C097
// // }

// ssh.rs:L2282:C098
// // Launch an interactive shell session

// ssh.rs:L2299:C099
// // LogLevel=ERROR suppresses the "Connection to ... closed." message while

// ssh.rs:L2300:C100
// // preserving SSH errors.

// ssh.rs:L2303:C101
// // -t forces pseudo-TTY allocation (for interactive use)

// ssh.rs:L2305:C102
// // -T disables pseudo-TTY allocation (for non-interactive piped stdio)

// ssh.rs:L2309:C103
// // The destination must come after all options but before the command

// ssh.rs:L2312:C104
// // Windows OpenSSH server incorrectly escapes the command string when the PTY is used.

// ssh.rs:L2313:C105
// // The simplest way to work around this is to use a base64 encoded command, which doesn't require escaping.

// ssh.rs:L2318:C106
// // Windows OpenSSH server automatically quotes the command for `ssh -T` (non-PTY),

// ssh.rs:L2319:C107
// // but leaves it unquoted for `ssh -t` (PTY).

// ssh.rs:L2320:C108
// // Related issue: https://github.com/PowerShell/Win32-OpenSSH/issues/2478
