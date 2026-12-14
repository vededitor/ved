// SPDX-License-Identifier: GPL-3.0-or-later
module gitrepository

pub struct GitBinary implements IClone {
pub:
	git_binary_path string
	working_directory string
	git_directory string
	host Host
	is_trusted bool
pub mut:
	index_file_path Text
	environment map[string]string
	executor Executor
}

pub fn GitBinary.new(binary string, directory string, git_directory string, host Host, trusted bool) GitBinary {
	return GitBinary{git_binary_path: binary, working_directory: directory,
		git_directory: git_directory, host: host, is_trusted: trusted}
}

pub fn (git GitBinary) envs(values map[string]string) GitBinary {
	mut result := git
	result.environment = values
	return result
}

// repository.rs adapted L3762-L3763
// Copy the default index file so that Git doesn't have to rebuild the
// whole index from scratch. This might fail if this is an empty repository.
// end repository.rs adapted L3762-L3763
pub fn (mut git GitBinary) with_temp_index[T](callback fn (&GitBinary) !T) !T {
	core := git.host.core.get()
	id := core.api.new_uuid(core.id)!
	path := git.path_for_index_id(&id)
	// The guard resets the option and removes the file even when the callback
	// fails. A failed copy is expected in an empty repository.
	defer {
		git.index_file_path = Text{}
		core.api.remove_file(core.id, &path) or {}
	}
	default_index := join_path(&git.git_directory, 'index')
	core.api.copy_file(core.id, &default_index, &path) or {}
	git.index_file_path = some_text(path.clone())
	result := callback(&git)!
	git.index_file_path = Text{}
	return result
}

pub fn (git &GitBinary) path_for_index_id(id &string) string {
	name := 'index-${*id}.tmp'
	return join_path(&git.git_directory, name.clone())
}

pub fn (git &GitBinary) run(args &[]string) !string {
	stdout := git.run_raw(args)!
	if stdout.ends_with('\n') { return stdout[..stdout.len - 1].clone() }
	return stdout
}

// repository.rs adapted L3794-L3794
// Returns the result of the command without trimming the trailing newline.
// end repository.rs adapted L3794-L3794
pub fn (git &GitBinary) run_raw(args &[]string) !string {
	command := git.build_command(args)
	output := git.host.execute(&command)!
	checked_output(&output)!
	return strict_utf8(&output.stdout)
}

pub fn (git &GitBinary) build_command(args &[]string) Command {
	return git.build_command_with_config(&[]ConfigEntry{}, args)
}

pub struct ConfigEntry implements IClone {
pub:
	key string
	value string
}

// repository.rs adapted L3830-L3830
// Disabled to stop malicious actors from running arbitrary commands via fsmonitor hooks
// end repository.rs adapted L3830-L3830
// repository.rs adapted L3832-L3832
// Prepended signature lines would corrupt our --format parsers.
// end repository.rs adapted L3832-L3832
// repository.rs adapted L3835-L3835
// Internal commands must be non-interactive so background tasks never block on user input.
// end repository.rs adapted L3835-L3835
// repository.rs adapted L3848-L3853
// If the `diff` command is being used, we'll want to add the
// `--no-ext-diff` flag when working on an untrusted repository,
// preventing any external diff programs from being invoked. It goes
// directly after the subcommand: callers end their revisions with `--`,
// and anything after that separator is read as a pathspec rather than as
// an option.
// end repository.rs adapted L3848-L3853
pub fn (git &GitBinary) build_command_with_config(config &[]ConfigEntry, args &[]string) Command {
	mut argv := ['-c', 'core.fsmonitor=false', '-c', 'log.showSignature=false', '--no-optional-locks', '--no-pager']
	// Disable repo-provided executable hooks and command overrides when untrusted.
	if !git.is_trusted {
		argv << ['-c', 'core.hooksPath=/dev/null', '-c', 'core.sshCommand=ssh',
			'-c', 'credential.helper=', '-c', 'protocol.ext.allow=never', '-c', 'diff.external=']
	}
	for pair in config { argv << ['-c', '${pair.key}=${pair.value}'] }
	if args.len > 0 {
		argv << args[0].clone()
		// This flag belongs after the diff subcommand and before the path separator.
		if !git.is_trusted && args[0] == 'diff' { argv << '--no-ext-diff' }
		for arg in args[1..] { argv << arg.clone() }
	}
	mut env := map[string]string{}
	if git.index_file_path.present { env['GIT_INDEX_FILE'] = git.index_file_path.value.clone() }
	for key, value in git.environment { env[key.clone()] = value.clone() }
	return Command{program: git.git_binary_path.clone(), directory: git.working_directory.clone(),
		args: argv, env: env, executor: git.executor}
}

pub fn untrusted_git_command(binary &string, directory &string, host Host, args &[]string) Command {
	git := GitBinary.new(binary.clone(), directory.clone(), directory.clone(), host, false)
	defer { drop_owned(git) }
	return git.build_command(args)
}

pub struct CommandConfig implements IClone {
pub:
	extra_args []string
	stdin StreamMode
}

// repository.rs adapted L3871-L3872
// Git, credential helpers, and SSH have separate prompting mechanisms, so
// omitting an askpass delegate must configure more than Zed's prompt path.
// end repository.rs adapted L3871-L3872
// repository.rs adapted L3885-L3888
// Narrower than clearing `credential.helper`, which would also disable
// helpers that answer from a keychain without prompting — exactly what
// makes an unattended fetch useful. Only prompting is forbidden, and
// this covers git's own prompt as well as helpers that honor it.
// end repository.rs adapted L3885-L3888
// repository.rs adapted L3890-L3892
// Auto-maintenance can repack the entire repository, far outweighing
// the fetch that triggered it. A background caller should not start
// that work on the user's behalf.
// end repository.rs adapted L3890-L3892
// repository.rs adapted L3904-L3905
// These are set after the project environment has been applied
// above, so that environment cannot override them.
// end repository.rs adapted L3904-L3905
// repository.rs adapted L3907-L3911
// `credential.interactive` says nothing about ssh, which prompts
// for key passphrases and host key confirmation on its own. Batch
// mode is composed onto the ssh command git would use anyway
// rather than replacing it, so a custom `core.sshCommand` keeps
// working.
// end repository.rs adapted L3907-L3911
// repository.rs adapted L3915-L3916
// Neither of these should be able to route back to a prompt via a
// value inherited from the environment Zed was launched with.
// end repository.rs adapted L3915-L3916
pub fn (git &GitBinary) run_remote_command(askpass AskPassChoice, env &map[string]string, args &[]string, config &CommandConfig) !RemoteCommandOutput {
	mut settings := []ConfigEntry{}
	if askpass.value == none {
		// Keep non-interactive keychain helpers working, but prevent prompting and
		// expensive auto-maintenance during an unattended fetch.
		settings << ConfigEntry{key: 'credential.interactive', value: 'false'}
		settings << ConfigEntry{key: 'gc.auto', value: '0'}
		settings << ConfigEntry{key: 'core.askPass', value: ''}
	}
	mut command := git.build_command_with_config(&settings, args)
	for key, value in env { command.env[key.clone()] = value.clone() }
	for arg in config.extra_args { command.args << arg.clone() }
	command.stdin = config.stdin
	command.executor = .main
	if delegate := askpass.value { return git.run_with_askpass(delegate, env, command) }
	// Applied after project variables so they cannot re-enable prompts.
	command.env['GIT_TERMINAL_PROMPT'] = '0'
	ssh := git.batch_mode_ssh_command(env)
	if ssh.present { command.env['GIT_SSH_COMMAND'] = ssh.value.clone() }
	command.env.delete('GIT_ASKPASS')
	command.env.delete('SSH_ASKPASS')
	command.remove_env << ['GIT_ASKPASS', 'SSH_ASKPASS']
	output := git.host.execute(&command)!
	return remote_command_output(output)
}

fn (git &GitBinary) inherited_environment(env &map[string]string, key string) Text {
	if key in env { return some_text(env[key].clone()) }
	if key in git.environment { return some_text(git.environment[key].clone()) }
	core := git.host.core.get()
	return core.api.environment(core.id, &key)
}

// repository.rs adapted L3924-L3925
// The ssh command git should use for background work, if one can be
// composed. See [`compose_batch_mode_ssh_command`].
// end repository.rs adapted L3924-L3925
// repository.rs adapted L3927-L3929
// Same precedence the spawned command ends up with: the project
// environment is applied over `git.environment`, and both over the environment
// Zed itself was launched with, which the child inherits.
// end repository.rs adapted L3927-L3929
// repository.rs adapted L3940-L3940
// Absent from config, git exits non-zero rather than printing nothing.
// end repository.rs adapted L3940-L3940
// repository.rs adapted L3943-L3945
// Pinned by `GitBinary.build_command`. Reading the repository's own value back
// here would hand it to git through an environment variable that
// outranks the pin.
// end repository.rs adapted L3943-L3945
pub fn (git &GitBinary) batch_mode_ssh_command(env &map[string]string) Text {
	ssh_env := git.inherited_environment(env, 'GIT_SSH_COMMAND')
	mut core_ssh := Text{}
	if !ssh_env.present {
		if git.is_trusted {
			if value := git.run(&['config', '--get', 'core.sshCommand']) { core_ssh = some_text(value) }
		} else { core_ssh = some_text('ssh'.to_owned()) }
	}
	git_ssh := git.inherited_environment(env, 'GIT_SSH')
	return compose_batch_mode_ssh_command(&ssh_env, &core_ssh, &git_ssh)
}

struct AskPassSession implements Drop {
	host Host
	info AskPassInfo
	delegate AskPassDelegate
mut:
	closed bool
}

@[markused]
fn (mut session AskPassSession) drop() {
	if session.closed { return }
	session.closed = true
	core := session.host.core.get()
	core.api.close_askpass(core.id, session.info.id)
	session.delegate.drop()
	session.host.drop()
	drop_owned(session.info)
}

pub fn (git &GitBinary) run_with_askpass(delegate AskPassDelegate, env &map[string]string, command Command) !RemoteCommandOutput {
	defer { drop_owned(delegate) }
	mut cmd := command.clone()
	if 'GIT_ASKPASS' in env {
		mut process := spawn_process(&git.host, &cmd)!
		defer { drop_owned(process) }
		process.close_input()
		return remote_command_output(process.wait()!)
	}
	core := git.host.core.get()
	info := core.api.start_askpass(core.id, &delegate)!
	cmd.env['GIT_ASKPASS'] = info.script_path.clone()
	cmd.env['SSH_ASKPASS'] = info.script_path.clone()
	cmd.env['SSH_ASKPASS_REQUIRE'] = 'force'
	if 'GIT_CONFIG_COUNT' !in env && info.gpg_wrapper.present {
		cmd.env['GIT_CONFIG_COUNT'] = '1'
		cmd.env['GIT_CONFIG_KEY_0'] = 'gpg.program'
		cmd.env['GIT_CONFIG_VALUE_0'] = info.gpg_wrapper.value.clone()
	}
	$if windows { cmd.env['ZED_ASKPASS_SOCKET'] = info.socket_path.clone() }
	session := AskPassSession{host: git.host.clone(), info: info, delegate: delegate.clone()}
	return run_askpass_session(session, &cmd)
}

fn run_askpass_session(session AskPassSession, command &Command) !RemoteCommandOutput {
	defer { drop_owned(session) }
	process := spawn_process(&session.host, command)!
	defer { drop_owned(process) }
	return run_askpass_command(&session, &process)
}

// repository.rs adapted L4039-L4040
// Git can legitimately run long without prompting (e.g. large fetches,
// hooks), so completion is determined by the process itself.
// end repository.rs adapted L4039-L4040
// repository.rs adapted L4047-L4047
// Unreachable since no timeout is passed to run()
// end repository.rs adapted L4047-L4047
fn run_askpass_command(session &AskPassSession, process &Process) !RemoteCommandOutput {
	core := session.host.core.get()
	for {
		// Preserve select_biased!: a ready prompt cancellation wins over a
		// simultaneously ready process result. No arbitrary timeout is imposed.
		event := core.api.poll_askpass(core.id, session.info.id)!
		match event {
			.cancelled { return error(remote_cancelled_by_user) }
			.timed_out { return error('Connecting to host timed out') }
			.pending {}
		}
		poll := core.api.poll_process(core.id, process.id)!
		if poll.kind == .complete { return remote_command_output(poll.output.clone()) }
		core.api.wait_activity(core.id, session.info.id, process.id)!
	}
	return error('unreachable askpass polling state')
}

pub fn remote_command_output(output Output) !RemoteCommandOutput {
	if output.status != 0 { return error(lossy_utf8(&output.stderr)) }
	return RemoteCommandOutput{stdout: lossy_utf8(&output.stdout), stderr: lossy_utf8(&output.stderr)}
}
