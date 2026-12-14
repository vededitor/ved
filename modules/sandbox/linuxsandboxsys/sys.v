// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/sandbox_linux/src/sys.rs.
module linuxsandboxsys

import os
import modules.sandbox.sandboxhelper
import time

#include "@VMODROOT/modules/sandbox/linuxsandboxsys/native.h"

fn C.openat(int, &char, int, ...int) int
fn C.fstat(int, &C.stat) int
fn C.fcntl(int, int, ...int) int
fn C.close(int) int
fn C.zss_mount(&char, &char, &char, u64, &char) int
fn C.zss_setattr(&char, u64, bool) int
fn C.zss_pidfd_open(int) int
fn C.zss_pidfd_getfd(int, int) int
fn C.zss_socket(int, int, int) int
fn C.zss_getopt(int, int, int, &int) int
fn C.zss_setopt(int, int, int, int) int
fn C.zss_poll(int, i16) int
fn C.zss_pdeathsig() int

pub const mount_attr_rdonly = u64(1)

pub fn errno(code int) IError {
	return error_with_code(os.posix_get_error_msg(code), code)
}

pub fn cvt(result int) !int {
	if result < 0 { return os.last_error() }
	return result
}

pub fn cstring(bytes &[]u8) !string {
	if u8(0) in *bytes { return errno(C.EINVAL) }
	return bytes.bytestr()
}

pub fn path_cstring(path &string) !string {
	if path.contains_u8(0) { return errno(C.EINVAL) }
	return path.clone()
}

fn close_fd(fd int) {
	C.close(fd)
}

fn own_syscall_fd(result int) !sandboxhelper.OwnedFd {
	fd := cvt(result)!
	return sandboxhelper.owned_fd(fd, close_fd)
}

pub fn openat(dirfd int, path &string, flags int, mode u32) !sandboxhelper.OwnedFd {
	name := path_cstring(path)!
	return own_syscall_fd(C.openat(dirfd, &char(name.str), flags | C.O_CLOEXEC, int(mode)))
}

pub fn open(path &string, flags int) !sandboxhelper.OwnedFd {
	return openat(C.AT_FDCWD, path, flags, 0)
}

pub fn proc_self_fd(fd &sandboxhelper.OwnedFd) string {
	return '/proc/self/fd/${fd.raw()}'
}

pub fn fd_path(fd &sandboxhelper.OwnedFd) !string {
	return os.readlink(proc_self_fd(fd))
}

pub fn fstat(fd &sandboxhelper.OwnedFd) !C.stat {
	mut info := C.stat{}
	cvt(C.fstat(fd.raw(), &info))!
	return info
}

// Keep absent arguments distinct from empty, NUL-terminated strings.
fn optional_string(value ?string) !string {
	if text := value { return path_cstring(&text) }
	return ''
}

pub fn mount(source ?string, target &string, filesystem ?string, flags u64, data ?string) ! {
	src := optional_string(source)!
	dst := path_cstring(target)!
	fs := optional_string(filesystem)!
	options := optional_string(data)!
	cvt(C.zss_mount(if source == none { unsafe { nil } } else { &char(src.str) },
		&char(dst.str), if filesystem == none { unsafe { nil } } else { &char(fs.str) },
		flags, if data == none { unsafe { nil } } else { &char(options.str) }))!
}

pub fn mount_setattr(target &string, attributes u64, recursive bool) ! {
	path := path_cstring(target)!
	cvt(C.zss_setattr(&char(path.str), attributes, recursive))!
}

pub fn duplicate_above(fd &sandboxhelper.OwnedFd, minimum int) !sandboxhelper.OwnedFd {
	return own_syscall_fd(C.fcntl(fd.raw(), C.F_DUPFD_CLOEXEC, minimum))
}

pub fn pidfd_getfd(pid int, fd int) !sandboxhelper.OwnedFd {
	pidfd := own_syscall_fd(C.zss_pidfd_open(pid))!
	return own_syscall_fd(C.zss_pidfd_getfd(pidfd.raw(), fd))
}

pub fn socket(domain int, kind int, protocol int) !sandboxhelper.OwnedFd {
	return own_syscall_fd(C.zss_socket(domain, kind, protocol))
}

pub fn socket_option(fd &sandboxhelper.OwnedFd, level int, name int) !int {
	mut value := 0
	cvt(C.zss_getopt(fd.raw(), level, name, &value))!
	return value
}

pub fn set_socket_option(fd &sandboxhelper.OwnedFd, level int, name int, value int) ! {
	cvt(C.zss_setopt(fd.raw(), level, name, value))!
}

pub fn wait_for(fd &sandboxhelper.OwnedFd, events i16, timeout time.Duration, keep_waiting fn () bool) ! {
	timer := time.new_stopwatch()
	for {
		ready := C.zss_poll(fd.raw(), events)
		if ready > 0 { return }
		if ready < 0 && C.errno != C.EINTR { return os.last_error() }
		if !keep_waiting() { return errno(C.ECONNABORTED) }
		if timer.elapsed() >= timeout { return errno(C.ETIMEDOUT) }
	}
}

pub fn set_parent_death_signal() ! {
	cvt(C.zss_pdeathsig())!
}

// The caller transfers exclusive ownership of an open descriptor on success.
@[unsafe]
pub fn inherited_fd(fd int) !sandboxhelper.OwnedFd {
	flags := cvt(C.fcntl(fd, C.F_GETFD))!
	cvt(C.fcntl(fd, C.F_SETFD, flags | C.FD_CLOEXEC))!
	return sandboxhelper.owned_fd(fd, close_fd)
}
