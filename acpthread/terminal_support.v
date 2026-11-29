// SPDX-License-Identifier: GPL-3.0-or-later
// Explicit external terminal/task/sandbox boundaries. These data adapters never
// execute a command; hosts must supply backend completion of launch requests.
module acpthread

pub struct AcpTerminalExitStatus implements IClone {
pub mut:
	exit_code ?i64
	signal    ?string
	meta      ?Metadata
}

pub enum SandboxNetworkKind {
	none
	restricted
	all
}

pub struct SandboxWrap implements IClone {
pub mut:
	writable_paths    []string
	extra_write_paths []GrantedWritePath
	network           SandboxNetworkKind
	allowed_hosts     []string
	protected_paths   []string
	allow_fs_write    bool
}

pub struct DisplayTerminalOutput implements IClone {
pub mut:
	data []u8
	meta ?Metadata
}

pub struct DisplayTerminalPatch implements IClone {
pub mut:
	command      Patch[string]
	cwd          Patch[string]
	output       Patch[DisplayTerminalOutput]
	exit_status  Patch[AcpTerminalExitStatus]
	capabilities Patch[AcpToolCallCapabilities]
	meta         Patch[Metadata]
}

@[heap]
pub struct ProcessTerminal {
pub mut:
	id              string
	output          []u8
	breadcrumb_text string
	killed          bool
}

pub enum TerminalProviderEventKind {
	created
	output
	title_changed
	exit
}

pub struct TerminalProviderEvent implements IClone {
pub mut:
	kind              TerminalProviderEventKind
	terminal_id       string
	label             string
	cwd               ?string
	output_byte_limit ?u64
	terminal          &ProcessTerminal = &ProcessTerminal{}
	data              []u8
	title             string
	status            AcpTerminalExitStatus
}

pub struct EnvPair implements IClone {
pub mut:
	name  string
	value string
}

pub struct TerminalCreationTask implements IClone {
pub mut:
	task              Task
	terminal_id       string
	command           string
	args              []string
	extra_env         []EnvPair
	cwd               ?string
	output_byte_limit ?u64
	sandbox_wrap      ?SandboxWrap
	shell             string
	is_windows        bool
	headless          bool
}

pub struct TerminalLaunchRequest implements IClone {
pub mut:
	terminal_id                string
	command                    string
	args                       []string
	env                        map[string]string
	cwd                        ?string
	output_byte_limit          ?u64
	sandbox_wrap               ?SandboxWrap
	shell                      string
	non_interactive            bool
	redirect_stdin_to_dev_null bool
	is_windows                 bool
}

// ShellBuilder and prepare_sandbox_wrap are external adapters. This record keeps
// their complete inputs and the required stdin/interactive/sandbox order.
pub fn prepare_terminal_launch(task &TerminalCreationTask, directory_environment &map[string]string) TerminalLaunchRequest {
	mut env := map[string]string{}
	if task.cwd != none {
		for key, value in directory_environment { env[key.clone()] = value.clone() }
	}
	env['PAGER'] = ''
	// Override user core.pager (e.g. delta) which Git prefers over PAGER.
	env['GIT_PAGER'] = 'cat'
	for pair in task.extra_env { env[pair.name.clone()] = pair.value.clone() }
	mut non_interactive := task.headless
	$if linux || windows {
		if task.sandbox_wrap != none { non_interactive = true }
	}
	mut sandbox_wrap := ?SandboxWrap(none)
	if wrap := task.sandbox_wrap { sandbox_wrap = wrap.clone() }
	return TerminalLaunchRequest{
		terminal_id:                task.terminal_id.clone()
		command:                    task.command.clone()
		args:                       task.args.clone()
		env:                        env
		cwd:                        optional_string_clone(task.cwd)
		output_byte_limit:          task.output_byte_limit
		sandbox_wrap:               sandbox_wrap
		shell:                      task.shell.clone()
		non_interactive:            non_interactive
		redirect_stdin_to_dev_null: true
		is_windows:                 task.is_windows
	}
}

pub fn execute_terminal_launch_external(_request &TerminalLaunchRequest) !&ProcessTerminal {
	return error('external ShellBuilder, sandbox preparation and Project.create_terminal_task are not connected')
}

pub fn (mut terminal Terminal) kill(mut cx App) {
	if !terminal.process_backed { return }
	terminal.killed = true
	terminal.backend.killed = true
	cx.queue_task('kill terminal ${terminal.id}')
}

pub fn (mut terminal Terminal) stop_by_user(mut cx App) {
	if !terminal.process_backed { return }
	terminal.user_stopped = true
	terminal.kill(mut cx)
}

pub fn (terminal &Terminal) is_complete() bool { return terminal.complete }

pub fn (terminal &Terminal) can_cancel() bool {
	return !terminal.complete && !terminal.process_backed && terminal.can_cancel_value
}

pub fn (mut terminal Terminal) refresh_display_output() {
	terminal.output = terminal.raw_output.bytestr()
	if limit := terminal.output_byte_limit {
		if u64(terminal.output.len) > limit {
			terminal.output = terminal.output[terminal.output.len - int(limit)..].clone()
		}
	}
}

pub fn (mut terminal Terminal) write_display_output(data &[]u8, mut cx App) {
	if terminal.process_backed { return }
	terminal.raw_output << (*data).clone()
	terminal.backend.output << (*data).clone()
	terminal.refresh_display_output()
}

pub fn (mut terminal Terminal) finish_display(status AcpTerminalExitStatus, mut cx App) {
	if terminal.process_backed || terminal.legacy_exited || terminal.complete { return }
	terminal.legacy_exited = true
	terminal.complete = true
	terminal.exit_status = status
	terminal.refresh_display_output()
	cx.notify()
}

pub fn (mut terminal Terminal) initialize_legacy_display(label string, cwd ?string, output_byte_limit ?u64, mut cx App) {
	if terminal.process_backed || terminal.legacy_created { return }
	terminal.legacy_created = true
	terminal.update_command_label(label, mut cx)
	terminal.cwd = cwd
	if terminal.output_byte_limit != output_byte_limit {
		terminal.output_byte_limit = output_byte_limit
		terminal.refresh_display_output()
	}
	cx.notify()
}

pub fn (mut terminal Terminal) append_display_bytes(data &[]u8, mut cx App) ! {
	if terminal.process_backed { return error('Cannot patch a client-owned terminal') }
	terminal.write_display_output(data, mut cx)
	cx.notify()
}

pub fn (mut terminal Terminal) apply_display_patch(patch &DisplayTerminalPatch, mut cx App) ! {
	if terminal.process_backed { return error('Cannot patch a client-owned terminal') }
	if patch.output.state != .undefined {
		terminal.raw_output = if patch.output.state == .value {
			patch.output.value.data.clone()
		} else {
			[]u8{}
		}
		terminal.output_meta = if patch.output.state == .value {
			metadata_clone(patch.output.value.meta)
		} else {
			none
		}
		terminal.refresh_display_output()
	}
	if patch.command.state != .undefined {
		terminal.command_label = if patch.command.state == .value {
			patch.command.value.clone()
		} else {
			'Terminal'
		}
	}
	update := MetadataUpdate{ version: .v2, patch: Patch[Metadata]{ state: patch.meta.state, value: patch.meta.value.clone() } }
	update.apply(mut terminal.meta)
	if patch.cwd.state != .undefined {
		terminal.cwd = if patch.cwd.state == .value {
			?string(patch.cwd.value.clone())
		} else {
			none
		}
	}
	if patch.capabilities.state != .undefined {
		terminal.can_cancel_value = patch.capabilities.state == .value && patch.capabilities.value.cancel != none
	}
	match patch.exit_status.state {
		.undefined {}
		.null {
			terminal.complete = false
			terminal.exit_status = none
		}
		.value {
			terminal.complete = true
			terminal.exit_status = patch.exit_status.value.clone()
		}
	}
	cx.notify()
}
