module linuxseccomp

import sync.arc

pub struct NativeResult implements Copy {
pub:
	value        i64
	error_number int
}

pub struct NativeError {
	error_number int
}

pub fn (failure NativeError) code() int { return failure.error_number }

pub fn (failure NativeError) msg() string {
	return 'seccomp native operation failed (errno ${failure.error_number})'
}

// Native prctl/seccomp/close form an explicit integration boundary. No module
// initialization installs a filter, and tests supply a recording implementation.
pub interface InstallApi {
	no_new_privs() NativeResult
	install_filter(filter &[]Instruction, length u16, flags u64) NativeResult
	close_descriptor(fd int)
}

pub struct Installer {
	api InstallApi @[required]
}

// The current ownership checker cannot prove that an erased interface payload
// owns all of its captures. The adapter must own those captures, retain valid
// native resources for the returned owner's lifetime, and implement the syscall
// boundary only in the intended child. It must not borrow local caller storage.
@[unsafe]
pub fn new_installer(api InstallApi) arc.Arc[Installer] {
	return arc.new(Installer{ api: api })
}

pub struct Listener implements Drop {
	installer arc.Arc[Installer]
mut:
	fd   int
	live bool = true
}

pub fn (listener &Listener) raw_fd() int { return listener.fd }

pub fn (mut listener Listener) drop() {
	if listener.live {
		listener.live = false
		listener.installer.get().api.close_descriptor(listener.fd)
	}
	listener.installer.drop()
}

pub fn into_raw_fd(listener Listener) int {
	mut owned := listener
	fd := owned.fd
	owned.live = false
	drop_owned(owned)
	return fd
}

pub fn install(filter &FilterProgram, installer arc.Arc[Installer]) !Listener {
	// SAFETY: plain prctl.
	privileges := installer.get().api.no_new_privs()
	if privileges.value < 0 {
		drop_owned(installer)
		return NativeError{ error_number: privileges.error_number }
	}
	// SAFETY: `program` points at `filter`, which outlives the call.
	length := u16(filter.instructions.len)
	// WAIT_KILLABLE_RECV (5.19): once the supervisor has picked up a
	// notification, only a fatal signal can interrupt it. Otherwise a signal
	// (e.g. Go's SIGURG preemption) arriving while we perform a mkdir or
	// rename, or while a prompt is open, makes the target retry it.
	mut result := installer.get().api.install_filter(&filter.instructions, length, new_listener | wait_killable_recv)
	if result.value < 0 && result.error_number == 22 {
		result = installer.get().api.install_filter(&filter.instructions, length, new_listener)
	}
	if result.value < 0 {
		drop_owned(installer)
		return NativeError{ error_number: result.error_number }
	}
	// SAFETY: a freshly returned descriptor that nothing else owns.
	return Listener{ installer: installer, fd: int(result.value) }
}
