// SPDX-License-Identifier: GPL-3.0-or-later
module remotessh

// Explicit placeholders for unported sibling/native APIs. No process, password,
// filesystem or RPC operation is performed by this type. Inject an implementation
// of NativeApi to connect the translated logic to those services.
pub struct UnlinkedApi {}

pub fn (_ &UnlinkedApi) release_context(context u64) {
	if context != 0 { panic('unlinked SSH NativeApi.release_context') }
}

pub fn (_ &UnlinkedApi) release_resource(context u64, kind ResourceKind, id u64) {
	if id != 0 { panic('unlinked SSH NativeApi.release_resource') }
}

pub fn (_ &UnlinkedApi) release_process(context u64, id u64, kill_on_drop bool) {
	if id != 0 { panic('unlinked SSH NativeApi.release_process') }
}

pub fn (_ &UnlinkedApi) parse_ip(value &string) ?SshConnectionHost {
	panic('unlinked SSH NativeApi.parse_ip')
}

pub fn (_ &UnlinkedApi) split_shell(value &string) ![]string {
	return error('unlinked SSH NativeApi.split_shell')
}

pub fn (_ &UnlinkedApi) quote(shell ShellKind, value &string) !string {
	return error('unlinked SSH NativeApi.quote')
}

pub fn (_ &UnlinkedApi) quote_program(shell ShellKind, value &string) !string {
	return error('unlinked SSH NativeApi.quote_program')
}

pub fn (_ &UnlinkedApi) prepend_program(shell ShellKind, value &string) string {
	panic('unlinked SSH NativeApi.prepend_program')
}

pub fn (_ &UnlinkedApi) shell_kind(value &string, windows bool) ShellKind {
	panic('unlinked SSH NativeApi.shell_kind')
}

pub fn (_ &UnlinkedApi) normalize_path(value &string, style PathStyle) string {
	panic('unlinked SSH NativeApi.normalize_path')
}

pub fn (_ &UnlinkedApi) home_relative(shell ShellKind, remainder &Text) !string {
	return error('unlinked SSH NativeApi.home_relative')
}

pub fn (_ &UnlinkedApi) stdio_launcher(shell ShellKind, home &Text, binary &string) !string {
	return error('unlinked SSH NativeApi.stdio_launcher')
}

pub fn (_ &UnlinkedApi) retain_valid_env(mut command RemoteCommand) {
	panic('unlinked SSH NativeApi.retain_valid_env')
}

pub fn (_ &UnlinkedApi) encode_command(command &RemoteCommand) ![]u8 {
	return error('unlinked SSH NativeApi.encode_command')
}

pub fn (_ &UnlinkedApi) parse_platform(value &string) !RemotePlatform {
	return error('unlinked SSH NativeApi.parse_platform')
}

pub fn (_ &UnlinkedApi) parse_os_version(os RemoteOs, value &string) Text {
	panic('unlinked SSH NativeApi.parse_os_version')
}

pub fn (_ &UnlinkedApi) parse_shell(value &string, fallback &string) string {
	panic('unlinked SSH NativeApi.parse_shell')
}

pub fn (_ &UnlinkedApi) parse_home_dir(value &string) Text {
	panic('unlinked SSH NativeApi.parse_home_dir')
}

pub fn (_ &UnlinkedApi) os_version_command(os RemoteOs) CommandTemplate {
	panic('unlinked SSH NativeApi.os_version_command')
}

pub fn (_ &UnlinkedApi) home_dir_command() CommandTemplate {
	panic('unlinked SSH NativeApi.home_dir_command')
}

pub fn (_ &UnlinkedApi) remote_server_dir() string {
	panic('unlinked SSH NativeApi.remote_server_dir')
}

pub fn (_ &UnlinkedApi) release_name(channel ReleaseChannel) string {
	panic('unlinked SSH NativeApi.release_name')
}

pub fn (_ &UnlinkedApi) execute(context u64, command &CommandTemplate, input &CommandInput) !ProcessOutput {
	return error('unlinked SSH NativeApi.execute')
}

pub fn (_ &UnlinkedApi) spawn_process(context u64, command CommandTemplate) !u64 {
	return unlinked_spawn_process(command)
}

fn unlinked_spawn_process(command CommandTemplate) !u64 {
	return error('unlinked SSH NativeApi.spawn_process')
}

pub fn (_ &UnlinkedApi) poll_stdout(context u64, process u64) !ReadPoll {
	return error('unlinked SSH NativeApi.poll_stdout')
}

pub fn (_ &UnlinkedApi) wait_readiness(context u64, process u64, askpass u64) ! {
	return error('unlinked SSH NativeApi.wait_readiness')
}

pub fn (_ &UnlinkedApi) take_stdout(context u64, process u64) ! {
	return error('unlinked SSH NativeApi.take_stdout')
}

pub fn (_ &UnlinkedApi) read_stderr(context u64, process u64) !string {
	return error('unlinked SSH NativeApi.read_stderr')
}

pub fn (_ &UnlinkedApi) kill_process(context u64, process u64) ! {
	return error('unlinked SSH NativeApi.kill_process')
}

pub fn (_ &UnlinkedApi) try_status(context u64, process u64) !ExitState {
	return error('unlinked SSH NativeApi.try_status')
}

pub fn (_ &UnlinkedApi) wait_status(context u64, process u64) !int {
	return error('unlinked SSH NativeApi.wait_status')
}

pub fn (_ &UnlinkedApi) create_master_slot(context u64, process u64) u64 {
	panic('unlinked SSH NativeApi.create_master_slot')
}

pub fn (_ &UnlinkedApi) take_master(context u64, slot u64) u64 {
	panic('unlinked SSH NativeApi.take_master')
}

pub fn (_ &UnlinkedApi) create_temp_dir(context u64, prefix &string) !TempDirInfo {
	return error('unlinked SSH NativeApi.create_temp_dir')
}

pub fn (_ &UnlinkedApi) create_askpass(context u64) !AskpassInfo {
	return error('unlinked SSH NativeApi.create_askpass')
}

pub fn (_ &UnlinkedApi) poll_askpass(context u64, askpass u64, timeout_ms u64) AskpassOutcome {
	panic('unlinked SSH NativeApi.poll_askpass')
}

pub fn (_ &UnlinkedApi) askpass_password(context u64, askpass u64) Text {
	panic('unlinked SSH NativeApi.askpass_password')
}

pub fn (_ &UnlinkedApi) encrypt_empty_password(context u64) Text {
	panic('unlinked SSH NativeApi.encrypt_empty_password')
}

pub fn (_ &UnlinkedApi) create_password_proxy(context u64, encrypted_password Text) !PasswordProxyInfo {
	return unlinked_create_password_proxy(encrypted_password)
}

fn unlinked_create_password_proxy(encrypted_password Text) !PasswordProxyInfo {
	return error('unlinked SSH NativeApi.create_password_proxy')
}

pub fn (_ &UnlinkedApi) set_status(context u64, status &string) {
	// Optional diagnostic sink is not connected.
}

pub fn (_ &UnlinkedApi) log(context u64, level &string, message &string) {
	// Optional diagnostic sink is not connected.
}

pub fn (_ &UnlinkedApi) executable_available(context u64, program &string) bool {
	panic('unlinked SSH NativeApi.executable_available')
}

pub fn (_ &UnlinkedApi) environment_variable(context u64, name &string) Text {
	panic('unlinked SSH NativeApi.environment_variable')
}

pub fn (_ &UnlinkedApi) metadata_size(context u64, path &string) !u64 {
	return error('unlinked SSH NativeApi.metadata_size')
}

pub fn (_ &UnlinkedApi) now_millis(context u64) u64 {
	panic('unlinked SSH NativeApi.now_millis')
}

pub fn (_ &UnlinkedApi) build_remote_server(context u64, platform RemotePlatform, exists bool) !Text {
	return error('unlinked SSH NativeApi.build_remote_server')
}

pub fn (_ &UnlinkedApi) download_url(context u64, platform RemotePlatform, channel ReleaseChannel, version &Text) !Text {
	return error('unlinked SSH NativeApi.download_url')
}

pub fn (_ &UnlinkedApi) download_local(context u64, platform RemotePlatform, channel ReleaseChannel, version &Text) !string {
	return error('unlinked SSH NativeApi.download_local')
}

pub fn (_ &UnlinkedApi) start_rpc(context u64, process MasterProcess, channels RpcChannels) !u64 {
	return unlinked_start_rpc(process, channels)
}

fn unlinked_start_rpc(process MasterProcess, channels RpcChannels) !u64 {
	// A partial adapter can inherit this missing-RPC path after starting a real
	// child. Each consumed owner retains its own backend and context, so this
	// error scope drops the child and channels through their correct providers.
	return error('unlinked SSH NativeApi.start_rpc')
}

pub fn (_ &UnlinkedApi) wait_rpc(context u64, task u64) !int {
	return error('unlinked SSH NativeApi.wait_rpc')
}
