// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/sandbox/src/windows_psec.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module windowspsec

import modules.project.lsplogstore
import sync

pub const launcher_flag = '--windows-sandbox-launcher'
pub const fs_read_write = 12
pub const drive_fixed = u32(3)
pub const error_access_denied = 5
pub const sem_nogpfault_error_box = u32(2)
pub const job_limit_breakaway_ok = u32(0x800)
pub const load_library_search_system32 = u32(0x800)

pub enum NetworkKind {
	none
	localhost_port
	all
}

pub struct NetworkAccess implements Copy {
pub:
	kind NetworkKind
	port u16
}

// Windows OsString/PathBuf retains every UTF-16 code unit, including unpaired
// surrogates. Imported native operations supply exact component comparisons.
pub struct NativePath implements Owned, IClone {
pub:
	units []u16
}

pub struct HostFilesystemLocation implements Owned, IClone {
pub:
	windows_canonical_path NativePath
}

pub struct FsSetup implements Owned, IClone {
pub:
	allow_fs_write          bool
	writable_paths          []HostFilesystemLocation
	protected_paths         []HostFilesystemLocation
	paths_disallowing_reads []HostFilesystemLocation
	paths_allowing_reads    []HostFilesystemLocation
}

pub struct PolicyPaths implements Owned, IClone {
pub:
	read_write []NativePath
	read_only  []NativePath
	denied     []NativePath
}

pub struct Invocation implements Owned {
pub:
	program string
	args    []string
}

// Exclusive like Rust's OwnedHandle; the internal Arc is not cloneable through
// this API. Weak observations let tests verify actual native release.
pub struct OwnedHandle implements Owned, Drop {
mut:
	lease lsplogstore.Entity @[required]
}

pub fn owned_handle(id u64, release fn (u64)) OwnedHandle {
	return OwnedHandle{ lease: lsplogstore.new_entity(id, release) }
}

pub fn (value &OwnedHandle) id() u64 { return value.lease.id() }

pub fn (value &'a OwnedHandle) native['a]() &'a lsplogstore.NativeLease {
	return value.lease.lease()
}

pub fn (value &OwnedHandle) downgrade() lsplogstore.WeakEntity { return value.lease.downgrade() }

pub fn (mut value OwnedHandle) drop() { value.lease.release() }

// The host binds the resolved CloseProcessSecurityEnvironment export into the
// native destructor. The DLL remains loaded, as in the Rust OnceLock.
pub struct SecurityEnvironment implements Owned, Drop {
pub mut:
	handle OwnedHandle @[required]
}

pub fn (mut value SecurityEnvironment) drop() { value.handle.drop() }

pub struct Handles implements Owned, Drop {
pub mut:
	values []OwnedHandle
}

pub fn (mut handles Handles) drop() {
	for handles.values.len > 0 {
		mut handle := handles.values.pop()
		handle.drop()
	}
	handles.values = []OwnedHandle{}
}

// Explicit close reports FreeEnvironmentStringsW failure. Drop cleans earlier
// exits and is idempotent after a reported close, including a failed one.
pub struct EnvironmentBlock implements Owned, Drop {
pub:
	id u64
mut:
	release fn (u64) ! @[required]
	closed  bool
}

pub fn environment_block(id u64, release fn (u64) !) EnvironmentBlock {
	return EnvironmentBlock{ id: id, release: release }
}

pub fn (mut block EnvironmentBlock) close() ! {
	if block.closed { return }
	block.closed = true
	block.release(block.id)!
}

pub fn (mut block EnvironmentBlock) drop() { block.close() or {} }

pub struct ProcessInformation implements Owned, Drop {
pub mut:
	process       OwnedHandle @[required]
	thread_handle OwnedHandle @[required]
}

pub fn (mut process ProcessInformation) drop() {
	process.thread_handle.drop()
	process.process.drop()
}

// CreateProcessW's saved result stays owned across both native cleanup calls.
pub struct CreationResult implements Owned, Drop {
pub mut:
	processes []ProcessInformation
	errors    []string
}

pub fn creation_succeeded(process ProcessInformation) CreationResult {
	return CreationResult{ processes: [process] }
}

pub fn creation_failed(message string) CreationResult { return CreationResult{ errors: [message] } }

pub fn (mut result CreationResult) take() !ProcessInformation {
	if result.errors.len > 0 { return error(result.errors[0].clone()) }
	if result.processes.len != 1 { return error('CreateProcessW adapter returned no process') }
	return result.processes.pop()
}

pub fn (mut result CreationResult) drop() {
	for result.processes.len > 0 {
		mut process := result.processes.pop()
		process.drop()
	}
	result.processes = []ProcessInformation{}
	result.errors = []string{}
}

pub struct VersionSupport implements Copy {
pub:
	available u8
	minor     u32
}

pub struct Exports implements Copy {
pub:
	create            u64
	close             u64
	version_supported ?u64
	query_support     ?u64
}

// Native integration owns one process-wide instance for the two Rust static
// OnceLocks. Separate instances allow deterministic tests. Load failure is
// cached too; only the first launcher path is accepted.
pub struct ProcessState implements Owned, Drop {
mut:
	lock                sync.Mutex
	launchers           []NativePath
	exports_initialized bool
	loaded_exports      []Exports
	released            bool
}

pub fn (mut state ProcessState) drop() {
	if state.released { return }
	state.released = true
	state.launchers = []NativePath{}
	state.loaded_exports = []Exports{}
	state.lock.destroy()
}

pub enum FileType {
	error
	regular
	directory
	symlink
}

pub struct DirectoryEntry implements Owned, IClone {
pub:
	valid     bool
	path      NativePath
	file_type FileType
}

// Symbolic flags preserve the Win32 call independently of host pointer size.
pub struct OpenFolderOptions implements Copy {
pub:
	list_directory   bool = true
	share_read       bool = true
	share_write      bool = true
	share_delete     bool
	open_existing    bool = true
	backup_semantics bool = true
}

pub struct ProcessFlags implements Copy {
pub mut:
	extended_startup_info bool = true
	no_window             bool
	breakaway_from_job    bool
	unicode_environment   bool = true
}

pub struct StartupInfo implements Copy {
pub:
	// cb is sizeof(STARTUPINFOEXW), not sizeof(STARTUPINFOW).
	extended_struct_size bool = true
	use_std_handles      bool = true
	std_handles          [3]u64
}

// Typed missing imports: Windows, std::fs/Path, dunce, util and logging. No
// method has a successful default. Real bindings preserve native errors and
// attribute-buffer/handle-list borrows through CreateProcessW.
pub type ConsoleHandler = fn (u32) bool

pub interface Host {
mut:
	path_starts_with(path &NativePath, ancestor &NativePath) bool
	path_equal(left &NativePath, right &NativePath) bool
	simplified(path &NativePath) NativePath
	try_exists(path &NativePath) !bool
	logical_drives() u32
	drive_type(root &[]u16) u32
	read_directory(root &NativePath) ![]DirectoryEntry
	entry_file_type(entry &DirectoryEntry) !FileType
	canonicalize(path &NativePath) !NativePath
	log_debug(message string)
	log_warn(message string)
	zed_cli_path() !NativePath
	load_library(name &[]u16, search_flags u32) !u64
	get_proc_address(module_id u64, name &string) ?u64
	query_version(function u64, major u32) !VersionSupport
	query_support_flags(function u64) !u64
	create_security_environment(create_function u64, close_function u64, spec &[]u8, size u32, flags u32) !OwnedHandle
	args_os() []NativePath
	command_line_utf16() []u16
	write_stderr(message string)
	exit_process(code i32)
	set_console_control_handler(handler ConsoleHandler, add bool) !
	get_error_mode() u32
	set_error_mode(flags u32)
	open_folder(path &[]u16, options OpenFolderOptions) !OwnedHandle
	final_path_name(handle &OwnedHandle, mut buffer []u16) u32
	std_handle(kind int) !u64
	set_handle_inheritable(handle u64) !
	attribute_list_size(count u32) uint
	native_word_size() uint
	initialize_attributes(mut storage []uint, count u32) !OwnedHandle
	// UpdateProcThreadAttribute: 35 | PROC_THREAD_ATTRIBUTE_INPUT, HANDLE size.
	attach_security_environment(attributes &OwnedHandle, environment &SecurityEnvironment) !
	// PROC_THREAD_ATTRIBUTE_HANDLE_LIST, native byte size of the handle slice.
	set_inherited_handles(attributes &OwnedHandle, handles &[]u64) !
	console_window_is_invalid() bool
	query_job_limits() !u32
	environment_strings() EnvironmentBlock
	// Null app/cwd/security attributes; the environment block may be null.
	create_process(mut command []u16, inherit bool, flags ProcessFlags, block &EnvironmentBlock, startup StartupInfo, attributes &OwnedHandle) CreationResult
	wait_for_process(process &OwnedHandle)
	process_exit_code(process &OwnedHandle) !u32
}
