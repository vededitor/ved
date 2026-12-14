// SPDX-License-Identifier: GPL-3.0-or-later
module windowspsec

const base64_alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_'

pub fn encode_base64(spec &[]u8) string {
	mut bytes := []u8{cap: (spec.len * 4 + 2) / 3}
	mut accumulator := u32(0)
	mut bits := 0
	for byte in spec {
		accumulator = (accumulator << 8) | u32(byte)
		bits += 8
		for bits >= 6 {
			bits -= 6
			bytes << base64_alphabet[(accumulator >> bits) & 63]
		}
	}
	if bits > 0 { bytes << base64_alphabet[(accumulator << (6 - bits)) & 63] }
	return bytes.bytestr().clone()
}

pub fn decode_base64(text &string) ![]u8 {
	if text.len % 4 == 1 { return error('invalid URL_SAFE_NO_PAD base64 length') }
	mut bytes := []u8{cap: text.len * 3 / 4}
	mut accumulator := u32(0)
	mut bits := 0
	for byte in text.bytes() {
		mut digit := -1
		for index, candidate in base64_alphabet.bytes() {
			if byte == candidate {
				digit = index
				break
			}
		}
		if digit < 0 { return error('invalid URL_SAFE_NO_PAD base64 character') }
		accumulator = (accumulator << 6) | u32(digit)
		bits += 6
		if bits >= 8 {
			bits -= 8
			bytes << u8(accumulator >> bits)
		}
	}
	if bits > 0 && accumulator & ((u32(1) << bits) - 1) != 0 {
		return error('noncanonical base64 trailing bits')
	}
	return bytes
}

// Wrap `program args` so it runs through the launcher under `spec`.
pub fn wrap_invocation(spec &[]u8, program string, args []string, mut state ProcessState, mut host Host) !Invocation {
	launcher := launcher_path(mut state, mut host)!
	path := launcher.to_utf8() or { return error('Zed CLI path is not valid UTF-8: ${launcher.display()}') }
	mut launcher_args := []string{cap: args.len + 4}
	launcher_args << launcher_flag.clone()
	launcher_args << encode_base64(spec)
	launcher_args << program
	for arg in &args { launcher_args << arg.clone() }
	return Invocation{ program: path, args: launcher_args }
}

fn rust_whitespace(point rune) bool {
	return point in [rune(0x09), 0x0a, 0x0b, 0x0c, 0x0d, 0x20, 0x85, 0xa0, 0x1680, 0x2028, 0x2029,
		0x202f, 0x205f, 0x3000] || (point >= 0x2000 && point <= 0x200a)
}

fn trim_start(text &string) string {
	mut start := 0
	for point in text.runes() {
		if !rust_whitespace(point) { break }
		start += point.str().len
	}
	return text[start..].clone()
}

// Ctrl+C reaches every process attached to the console.
// The launcher shouldn't exit on Ctrl+C so that it can report its exit code to Zed.
pub fn ignore_console_control(_ u32) bool { return true }

// If this process was started as the launcher, run the sandboxed command and
// exit with its exit code. Returns normally otherwise.
// The real Host.exit_process never returns; a mock can return for observation.
pub fn run_launcher_if_invoked(mut state ProcessState, mut host Host) ?i32 {
	args := host.args_os()
	flag := launcher_flag
	flag_path := native_path(&flag)
	if args.len < 2 || args[1].units != flag_path.units { return none }
	units := host.command_line_utf16()
	code := launcher_exit_code(&units, mut state, mut host)
	host.exit_process(code)
	return code
}

fn launcher_exit_code(units &[]u16, mut state ProcessState, mut host Host) i32 {
	command_line := decode_utf16(units, false) or {
		host.write_stderr('zed: failed to start the sandboxed command: the command line is not valid UTF-16: ${err}')
		return 126
	}
	exit_code := run_launcher(&command_line, mut state, mut host) or {
		host.write_stderr('zed: failed to start the sandboxed command: ${err}')
		return 126
	}
	return i32(exit_code)
}

// Run the command after `<launcher> <flag> <spec> ` under the encoded spec.
pub fn run_launcher(command_line &string, mut state ProcessState, mut host Host) !u32 {
	index := command_line.index(launcher_flag) or { return error('missing launcher flag') }
	rest := command_line[index + launcher_flag.len..]
	trimmed := trim_start(&rest)
	space := trimmed.index(' ') or { return error('missing sandboxed command') }
	encoded := trimmed[..space]
	command := trimmed[space + 1..]
	spec := decode_base64(&encoded) or { return error('malformed sandbox policy: ${err}') }
	host.set_console_control_handler(ignore_console_control, true) or {
		return error('failed to install the console control handler: ${err}')
	}
	// Disable Windows Error Reporting inside the sandbox, since it doesn't complete properly there.
	host.set_error_mode(host.get_error_mode() | sem_nogpfault_error_box)
	mut environment := create_pinned_environment(&spec, mut state, mut host)!
	defer { environment.drop() }
	return run_child(&command, &environment, mut host)
}

fn create_pinned_environment(spec &[]u8, mut state ProcessState, mut host Host) !SecurityEnvironment {
	// PSEC resolves each read-write path when the environment is created.
	// To make sure a path approved by the user hasn't since become a junction to somewhere else,
	// we open each folder (without sharing DELETE access, so it can't be renamed) and check it still
	// resolves to the same path. The handles stay open until the environment exists.
	mut pinned := pin_read_write_folders(spec, mut host)!
	defer { pinned.drop() }
	return create_environment(spec, mut state, mut host)
}

fn run_child(command &string, environment &SecurityEnvironment, mut host Host) !u32 {
	// PSEC launch doesn't copy standard handles into the child by default, so pass them explicitly.
	mut std_handles := [3]u64{}
	for kind in 0 .. 3 { std_handles[kind] = host.std_handle(kind) or { u64(0) } }
	mut inherited := []u64{}
	for handle in std_handles {
		if handle == 0 || handle == ~u64(0) || handle in inherited { continue }
		host.set_handle_inheritable(handle) or { return error('failed to make a std handle inheritable: ${err}') }
		inherited << handle
	}
	count := u32(1 + int(inherited.len > 0))
	// The sizing call always fails with `ERROR_INSUFFICIENT_BUFFER`; it only reports `size`.
	size := host.attribute_list_size(count)
	word_size := host.native_word_size()
	assert word_size > 0
	mut storage := []uint{len: int(size / word_size + uint(size % word_size != 0))}
	mut attributes := host.initialize_attributes(mut storage, count) or {
		return error('failed to initialize the process attribute list: ${err}')
	}
	defer { attributes.drop() }
	// `ProcThreadAttributeSecurityEnvironment` (35).
	host.attach_security_environment(&attributes, environment) or {
		return error('failed to attach the process security environment: ${err}')
	}
	if inherited.len > 0 {
		host.set_inherited_handles(&attributes, &inherited) or {
			return error('failed to set the inherited handle list: ${err}')
		}
	}
	startup := StartupInfo{ std_handles: std_handles }
	mut command_line := wide(command)
	mut flags := ProcessFlags{ no_window: host.console_window_is_invalid() }
	// To launch a packaged (MSIX) app with PSEC, the child process needs to break away from any job that's present.
	// The job might not allow breakaway; we'll only try if it's allowed.
	// https://github.com/microsoft/mxc/issues/1754
	if limits := current_job_limits(mut host) {
		flags.breakaway_from_job = limits & job_limit_breakaway_ok != 0
	}
	// A PSEC launch builds a fresh environment unless it's given one, which would
	// drop everything Zed set for the command, such as the proxy variables. PSEC
	// still replaces `TEMP`, `TMP` and `LOCALAPPDATA` with the sandbox's own.
	mut block := host.environment_strings()
	defer { block.drop() }
	mut created := host.create_process(mut command_line, inherited.len > 0, flags, &block, startup, &attributes)
	defer { created.drop() }
	attributes.drop()
	block.close() or { return error('failed to free the environment block: ${err}') }
	mut process := created.take() or { return error('failed to start `${*command}` in the sandbox: ${err}') }
	defer { process.drop() }
	host.wait_for_process(&process.process)
	return host.process_exit_code(&process.process) or {
		return error("failed to read the sandboxed command's exit code: ${err}")
	}
}

fn first_handle['a](handles &'a Handles) &'a OwnedHandle { return &handles.values[0] }

fn take_handles(mut handles Handles) Handles {
	mut result := []OwnedHandle{cap: handles.values.len}
	for handles.values.len > 0 { result << handles.values.pop_left() }
	return Handles{ values: result }
}

pub fn pin_read_write_folders(spec &[]u8, mut host Host) !Handles {
	root := verified_root(spec) or { return error('malformed sandbox policy: ${err}') }
	paths := root.read_write_paths() or { return error('malformed sandbox policy: ${err}') }
	mut pinned := Handles{}
	defer { pinned.drop() }
	for path in &paths {
		mut one := pin_folder(path, mut host)!
		for one.values.len > 0 { pinned.values << one.values.pop() }
	}
	return take_handles(mut pinned)
}

// Open `path` so that neither it nor any folder above it can be renamed or
// deleted while the handle is open, then check that it still names itself.
// A zero-or-one owner collection represents Result<Option<OwnedHandle>>.
pub fn pin_folder(path &string, mut host Host) !Handles {
	mut result := Handles{}
	defer { result.drop() }
	encoded := wide(path)
	handle := host.open_folder(&encoded, OpenFolderOptions{}) or {
		if err.code() == error_access_denied { return Handles{} }
		return error('failed to open the write grant `${*path}`: ${err}')
	}
	result.values << handle
	mut buffer := []u16{len: 32768}
	length := host.final_path_name(first_handle(&result), mut buffer)
	if length == 0 || length >= u32(buffer.len) {
		return error('failed to resolve the write grant `${*path}`')
	}
	resolved := NativePath{ units: buffer[..int(length)].clone() }
	final_path := host.simplified(&resolved)
	original := native_path(path)
	if !host.path_equal(&final_path, &original) {
		return error('the write grant `${*path}` was redirected to `${final_path.display()}`')
	}
	return take_handles(mut result)
}
