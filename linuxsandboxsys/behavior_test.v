// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module linuxsandboxsys

import time

fn C.getpid() int

fn test_bytes_and_errno() {
	bytes := [u8(255), 65]
	assert cstring(&bytes)!.bytes() == bytes
	assert cvt(0)! == 0
	bad := [u8(0)]
	if _ := cstring(&bad) { assert false } else { assert err.code() == C.EINVAL }
	path := '/dev/null\x00more'
	if _ := open(&path, C.O_RDONLY) { assert false } else { assert err.code() == C.EINVAL }
	unsafe { if _ := inherited_fd(-1) { assert false } else { assert err.code() == C.EBADF } }
}

fn check_cloexec(fd int) {
	flags := C.fcntl(fd, C.F_GETFD)
	assert flags >= 0 && flags & C.FD_CLOEXEC != 0
}

fn test_openat_duplicate_and_close() {
	dev := '/dev'
	name := 'null'
	dir := open(&dev, C.O_RDONLY)!
	fd := openat(dir.raw(), &name, C.O_RDONLY, 0)!
	check_cloexec(fd.raw())
	assert proc_self_fd(&fd) == '/proc/self/fd/' + fd.raw().str()
	$if linux {
		assert fd_path(&fd)! == '/dev/null'
	}
	mut raw := -1
	{
		copy := duplicate_above(&fd, 64)!
		raw = copy.raw()
		assert raw >= 64 && raw != fd.raw()
		check_cloexec(raw)
		assert fstat(&copy)!.st_ino == fstat(&fd)!.st_ino
	}
	assert C.fcntl(raw, C.F_GETFD) == -1
	assert C.errno == C.EBADF
	assert C.fcntl(fd.raw(), C.F_GETFD) >= 0
}

fn test_inherited_fd() {
	path := '/dev/null'
	fd := open(&path, C.O_RDONLY)!
	raw := cvt(C.fcntl(fd.raw(), C.F_DUPFD, 32))!
	assert C.fcntl(raw, C.F_GETFD) == 0
	{
		owner := unsafe { inherited_fd(raw)! }
		check_cloexec(owner.raw())
	}
	assert C.fcntl(raw, C.F_GETFD) == -1
}

fn test_socket_options_and_wait_order() {
	fd := socket(C.AF_INET, C.SOCK_DGRAM, 0)!
	check_cloexec(fd.raw())
	set_socket_option(&fd, C.SOL_SOCKET, C.SO_REUSEADDR, 1)!
	assert socket_option(&fd, C.SOL_SOCKET, C.SO_REUSEADDR)! != 0
	set_socket_option(&fd, C.SOL_SOCKET, C.SO_REUSEADDR, 0)!
	assert socket_option(&fd, C.SOL_SOCKET, C.SO_REUSEADDR)! == 0
	wait_for(&fd, C.POLLOUT, 0 * time.second, fn () bool { return false })!
	mut code := 0
	wait_for(&fd, C.POLLIN, 0 * time.second, fn () bool { return false }) or { code = err.code() }
	assert code == C.ECONNABORTED
	code = 0
	wait_for(&fd, C.POLLIN, time.millisecond, fn () bool { return true }) or { code = err.code() }
	assert code == C.ETIMEDOUT
}

fn test_linux_calls_validate_inputs() {
	empty := ''
	bad := 'bad\x00path'
	mut code := 0
	mount(bad, &empty, none, 0, none) or { code = err.code() }
	assert code == C.EINVAL
	code = 0
	mount(none, &empty, bad, 0, none) or { code = err.code() }
	assert code == C.EINVAL
	code = 0
	mount(none, &empty, none, 0, bad) or { code = err.code() }
	assert code == C.EINVAL
	code = 0
	mount(none, &empty, none, 0, none) or { code = err.code() }
	assert code != 0
	code = 0
	mount_setattr(&empty, mount_attr_rdonly, true) or { code = err.code() }
	assert code != 0
	if _ := pidfd_getfd(-1, -1) { assert false } else { assert err.code() != 0 }
	$if !linux {
		code = 0
		set_parent_death_signal() or { code = err.code() }
		assert code == C.ENOSYS
	}
}

fn test_pidfd_cleanup_after_invalid_descriptor() {
	$if linux {
		// Use only this process and an invalid descriptor. A failed second
		// syscall must still release the temporary process descriptor.
		path := '/dev/null'
		fd := open(&path, C.O_RDONLY)!
		first_free := cvt(C.fcntl(fd.raw(), C.F_DUPFD, 0))!
		assert C.close(first_free) == 0
		if _ := pidfd_getfd(C.getpid(), -1) {
			assert false
		} else {
			assert err.code() in [C.EBADF, C.EPERM, C.ENOSYS, C.EACCES]
		}
		assert C.fcntl(first_free, C.F_GETFD) == -1
		assert C.errno == C.EBADF
	}
}
