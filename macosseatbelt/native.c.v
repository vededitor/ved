// SPDX-License-Identifier: GPL-3.0-or-later
module macosseatbelt

import encoding.utf8.validate
import os

$if !windows {
    #include <stdlib.h>
    #include <unistd.h>
    #include <fcntl.h>
    #include <errno.h>
    fn C.mkstemp(&char) int
    fn C.fcntl(int, int, ...int) int
}

// A Seatbelt config file written to a temporary path on disk, suitable
// for `sandbox-exec -f <path>`. The file is deleted when this is dropped.
//
// The config-file content is the Scheme-like Seatbelt policy language
// (see `sandbox-exec(1)` and the comments in macOS's `sandbox.h`); it's
// generated from a [`SandboxPermissions`] by [`generate_seatbelt_config`].
pub struct SeatbeltConfigFile implements Drop {
mut:
// The temporary file containing the Seatbelt config.
// Kept alive so the file exists for the duration of the command.
    fd int = -1
// Path to the temporary config file on disk.
    path string
}

// Owned foreign file descriptor: no clone operation is exposed. Ownership
// checking moves the handle; the destructor closes and unlinks it once.
fn (mut file SeatbeltConfigFile) drop() {
    if file.fd >= 0 {
        os.fd_close(file.fd)
        file.fd = -1
        os.rm(file.path) or {}
    }
}

pub fn (file &SeatbeltConfigFile) path() &string {
    return &file.path
}

// Generate a Seatbelt config from `permissions` and write it to a
// fresh temporary file.
//
// `writable_directories` lists every directory subtree where the
// command is allowed to write when `permissions.allow_fs_write` is
// false. Pass the project's worktree paths here — not the working
// directory of the command, since that is model-controlled and would
// let the model widen its own writable scope.
//
// `protected_paths` lists paths whose writes should be blocked even if they
// fall under a writable directory. Contents remain readable.
//
// `protected_file_names` lists file names whose writes are blocked
// wherever they appear (see [`ProtectedFileName`]).
//
// `paths_disallowing_reads` lists subtrees the command may neither read
// nor write; `paths_allowing_reads` lists subtrees that behave as if none
// of those covered them. Where the two overlap, allowing wins.
//
// `allowed_unix_socket_paths` lists Unix domain sockets the command may
// connect to for local IPC even when IP network access is otherwise
// disabled. This does not permit sending packets to other machines.
//
// `allowed_tcp_ports` lists destination ports the command may open raw
// outbound TCP connections to, on any host, when `permissions.network` is
// [`NetworkAccess::LocalhostPort`]. It is ignored for the other modes.
pub fn new_config_file(request &ConfigRequest) !SeatbeltConfigFile {
    mut file := create_named_temp_file() or {
        return error('failed to create temporary Seatbelt config file: ' + err.msg())
    }
    config := generate_seatbelt_config(request)!
    file.write_all(&config) or {
        return error('failed to write Seatbelt config: ' + err.msg())
    }
    file.flush() or {
        return error('failed to flush Seatbelt config: ' + err.msg())
    }
    return file
}

// tempfile::NamedTempFile adapter: an exclusive, mode-0600 creation followed
// by close-on-exec. The path buffer is copied before its local storage dies.
fn create_named_temp_file() !SeatbeltConfigFile {
    $if windows {
        return error('macOS Seatbelt temporary files require a POSIX host')
    } $else {
        mut pattern := os.join_path(os.temp_dir(), '.zed-seatbelt-XXXXXX').bytes()
        pattern << u8(0)
        fd := C.mkstemp(unsafe { &char(pattern.data) })
        if fd < 0 { return error('mkstemp failed') }
        path := pattern[..pattern.len - 1].bytestr()
        if C.fcntl(fd, C.F_SETFD, C.FD_CLOEXEC) < 0 {
            os.fd_close(fd)
            os.rm(path) or {}
            return error('setting close-on-exec failed')
        }
        return SeatbeltConfigFile{fd: fd, path: path}
    }
}

// std::io::Write::write_all: retain the descriptor owner through all partial
// writes and interruptions. The borrowed content never escapes into libc.
fn (file &SeatbeltConfigFile) write_all(content &string) ! {
    $if windows {
        return error('macOS Seatbelt temporary files require a POSIX host')
    } $else {
        mut written := 0
        for written < content.len {
            count := unsafe {
                int(C.write(file.fd, content.str + written, usize(content.len - written)))
            }
            if count < 0 {
                if C.errno == C.EINTR { continue }
                return error('write failed')
            }
            if count == 0 { return error('write returned zero bytes') }
            written += count
        }
    }
}

// Rust std::fs::File is unbuffered: its Write::flush does not call fsync.
// All bytes have already reached the descriptor through write_all.
fn (file &SeatbeltConfigFile) flush() ! {
    if file.fd < 0 { return error('file is closed') }
}

pub struct WrappedInvocation implements Owned {
pub:
    program string
    args []string
    config_file SeatbeltConfigFile
}

// Wrap a process invocation so it runs under macOS's `sandbox-exec(1)`
// with a Seatbelt config built from `permissions`.
//
// Returns the new program and arguments to execute, along with a
// [`SeatbeltConfigFile`] that **must** be kept alive for the duration of
// the command (the file is deleted when dropped, and `sandbox-exec` reads
// it lazily when the child process starts up).
//
// # Arguments
// * `program` - The program to invoke (typically a shell, e.g. `"/bin/sh"`,
//   but anything that takes its arguments via `argv` works).
// * `args` - The full argument list that would have been passed to
//   `program`.
// * `writable_directories` - Directory subtrees where the command is
//   allowed to write when `permissions.allow_fs_write` is false. Pass
//   the project's worktree paths here, not the working directory of the
//   command (the working directory is model-controlled, and using it as
//   the writable scope would let the model write outside the project).
// * `protected_paths` - Paths whose writes should be denied even if they fall
//   under a writable directory. Contents remain readable.
// * `protected_file_names` - File names whose writes should be denied wherever
//   they appear (see [`ProtectedFileName`]). Contents remain readable.
// * `paths_disallowing_reads` - Subtrees the command may neither read nor write.
// * `paths_allowing_reads` - Subtrees that behave as if no path disallowing
//   reads covered them: readable, and writable where the write rules would
//   otherwise allow it.
// * `allowed_unix_socket_paths` - Unix domain sockets the command may
//   connect to for local IPC even when IP network access is otherwise
//   disabled. This does not permit sending packets to other machines.
// * `allowed_tcp_ports` - Destination ports the command may open raw outbound
//   TCP connections to, on any host, when `permissions.network` is
//   [`NetworkAccess::LocalhostPort`]. Ignored for the other modes.
// * `permissions` - Sandbox relaxations requested for this command.
//
// # Returns
// A tuple of `(program, args, config_file)` where `config_file` must be
// kept alive.
pub fn wrap_invocation(program &string, args &[]string, request &ConfigRequest) !WrappedInvocation {
    config_file := new_config_file(request)!
    if !validate.utf8_string(*config_file.path()) {
        return error('Seatbelt config file path contains invalid UTF-8: ' + *config_file.path())
    }
    mut wrapped_args := ['-f'.to_owned(), config_file.path().clone(), program.clone()]
    for i in 0 .. args.len { wrapped_args << args[i].clone() }
    return WrappedInvocation{
        program: '/usr/bin/sandbox-exec'.to_owned()
        args: wrapped_args
        config_file: config_file
    }
}
