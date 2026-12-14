// SPDX-License-Identifier: GPL-3.0-or-later
module sandboxendtoend

// Safe partial port. The source map records unported isolation probes;
// this module is not a complete primary translation of rank 128.
/// A delayed `Ask` answer takes this long, so scenarios that block on it
/// can assert the syscall was genuinely held, not failed straight away.
pub const ask_delay_ms = i64(600)
/// Slack when asserting a syscall was blocked, so scheduler jitter under a
/// loaded machine can't flake the timing check.
pub const timing_slack_ms = i64(150)
/// This harness's single test, as `cargo nextest` lists and runs it.
pub const test_name = 'end_to_end'

// Fixtures are confined to a fresh scenario directory. Adapters preserve this
// contract; no operation accepts arbitrary shell command text.
pub struct RelativePath implements Owned, IClone, Drop {
mut:
	value string
}

pub fn relative_path(value string) !RelativePath {
	if value.len == 0 || value.starts_with('/') || value.contains('\x00') {
		return error('expected a nonempty relative fixture path')
	}
	for component in value.split('/') {
		if component.len == 0 || component == '.' || component == '..' {
			return error('fixture path contains an empty, dot or parent component')
		}
	}
	return RelativePath{ value: value }
}
pub fn (path &'a RelativePath) text['a]() &'a string { return &path.value }
pub fn (path &RelativePath) str() string { return path.value.clone() }
pub fn (path &RelativePath) clone() RelativePath { return RelativePath{ value: path.value.clone() } }
@[markused]
pub fn (mut path RelativePath) drop() { path.value = '' }

/// What exists on the host before the sandbox runs.
pub enum FixtureKind { file directory symlink }
pub struct Fixture implements IClone {
pub:
	kind FixtureKind
	path RelativePath
	contents string
	target RelativePath
}
pub fn file(path string, contents string) !Fixture {
	return Fixture{ kind: .file, path: relative_path(path)!, contents: contents }
}
pub fn directory(path string) !Fixture {
	return Fixture{ kind: .directory, path: relative_path(path)! }
}
pub fn symlink(target string, link string) !Fixture {
	return Fixture{ kind: .symlink, path: relative_path(link)!, target: relative_path(target)! }
}

pub enum ActionKind {
	read write append create_directory delete rename copy symlink list stat open_denied
	write_temp own_proc no_capabilities namespaces ordinary_file_sequence devices
	remembered_writes connect_unix bind_unix unix_server abstract_unix_server
	socket_pair datagram_unix connect connect_nonblocking connect_by_name
	local_server udp dns resolve outward_address ping
}
pub enum OpenMode { read write create_write }
pub struct Action implements IClone {
pub:
	kind ActionKind
	path RelativePath
	other RelativePath
	host string
	port u16
	connected bool
	open_mode OpenMode
	socket_kind int
}
pub fn local_action(kind ActionKind, path string) !Action {
	return Action{ kind: kind, path: relative_path(path)! }
}
pub fn denied_open(path string, mode OpenMode) !Action {
	return Action{ kind: .open_denied, path: relative_path(path)!, open_mode: mode }
}

/// What must happen.
pub enum ExpectedKind {
	/// The command exits 0.
	allowed
	/// The command exits non-zero, any way it likes.
	denied
	errno reset fake_address nx_domain empty_record
}
pub struct Expected implements IClone {
pub:
	kind ExpectedKind
	errnos []int
}
pub struct Output implements IClone {
pub:
	exit_code int
	stdout string
	stderr string
}
pub fn (expected &Expected) holds(output &Output) bool {
	return if expected.kind == .denied { output.exit_code != 0 } else { output.exit_code == 0 }
}
pub enum Permission { read write connect }
pub enum Protocol { tcp udp }
pub struct RequestedAccess implements IClone {
pub:
	permission Permission
	path string
	network bool
	domain bool
	host string
	port u16
	protocol Protocol
}
pub fn (request &RequestedAccess) equals(other &RequestedAccess) bool {
	return request.permission == other.permission && request.path == other.path
		&& request.network == other.network && request.domain == other.domain && request.host == other.host
		&& request.port == other.port && request.protocol == other.protocol
}

/// What must hold on the host after a scenario ran.
pub enum HostCheckKind { contents absent socket }
pub struct HostCheck implements IClone {
pub:
	kind HostCheckKind
	path RelativePath
	equals string
}
pub fn contents(path string, equals string) !HostCheck {
	return HostCheck{ kind: .contents, path: relative_path(path)!, equals: equals }
}
pub fn absent(path string) !HostCheck {
	return HostCheck{ kind: .absent, path: relative_path(path)! }
}
pub fn check_path(check &HostCheck) RelativePath { return check.path.clone() }

pub enum Access { allow deny ask }
pub enum PolicyKind { read_all writable protected ask_write loader_only unix net asked_name }
pub struct FsRule implements IClone {
pub:
	path string
	// Unset permissions preserve native inheritance/default semantics.
	read ?Access
	write ?Access
	connect ?Access
}
pub enum NetTargetKind { ip domain loopback }
pub struct NetRule implements IClone {
pub:
	kind NetTargetKind
	target string
	access Access
	ports []u16
	tcp_only bool
	udp_only bool
}
pub struct Policy implements IClone {
pub:
	rules []FsRule
	net []NetRule
}

/// How an `Ask` handler answers.
pub enum AnswerKind { allow deny remember panic_handler }
pub struct Answer implements IClone {
pub:
	kind AnswerKind
	pattern string
}
pub struct Ask implements IClone {
pub:
	// Answer after a delay, from another thread, so the syscall (and
	// with it the command) is genuinely blocked meanwhile.
	delay_ms i64
	answer Answer
}
pub struct Decision implements IClone {
pub:
	allow bool
	remember []FsRule
}
pub struct Options {
pub:
	list bool
	ignored bool
	require_sandbox bool
	expect_userns_disabled bool
}
pub fn parse_options(arguments &[]string) !Options {
	if '--list' in *arguments { return Options{ list: true, ignored: '--ignored' in *arguments } }
	mut require_sandbox := false
	mut expect_userns_disabled := false
	for argument in arguments {
		match *argument {
			'--require-sandbox' { require_sandbox = true }
			'--expect-userns-disabled' { expect_userns_disabled = true }
			test_name, '--nocapture', '--exact', '--bench' {}
			else { return error('unexpected argument ${argument}') }
		}
	}
	return Options{ require_sandbox: require_sandbox, expect_userns_disabled: expect_userns_disabled }
}
pub enum ProbeVerdict { run skip expected_unavailable }
pub fn evaluate_probe(options Options, output &Output) !ProbeVerdict {
	namespace_failed := output.stderr.contains('creating sandbox namespaces failed')
	if options.expect_userns_disabled {
		if output.exit_code == 0 { return error('sandbox unexpectedly started') }
		if !namespace_failed { return error('expected namespace setup failure') }
		return .expected_unavailable
	}
	if output.exit_code != 0 {
		if !options.require_sandbox && namespace_failed { return .skip }
		return error('sandbox probe failed: ${output.stderr}')
	}
	return .run
}
