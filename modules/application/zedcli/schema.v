module zedcli

pub enum ValueHint {
	none
	any_path
	directory_path
}

pub struct ArgumentSpec implements IClone {
pub:
	name       string
	short      string
	long       string
	help       string
	hidden     bool
	values     []string
	choices    []string
	value_hint ValueHint
	append     bool
	trailing   bool
	overrides  []string
}

pub struct CommandSpec implements IClone {
pub:
	name                 string = 'zed'
	bin_name             string = 'zed'
	disable_version_flag bool   = true
	before_help          string
	after_help           string
	arguments            []ArgumentSpec
}

pub fn command_spec(platform Platform, uninstall_enabled bool, binary_name string) CommandSpec {
	behaviors := ['add', 'new', 'reuse', 'existing', 'classic']
	data_directory := match platform {
		.macos { '`~/Library/Application Support/Zed`.' }
		.windows { '`%LOCALAPPDATA%\\Zed`.' }
		else { '`$XDG_DATA_HOME/zed`.' }
	}
	mut arguments := [
		ArgumentSpec{ name: 'wait', short: 'w', long: 'wait', help: 'Wait for all of the given paths to be opened/closed before exiting.\n\nWhen opening a directory, waits until the created window is closed.' },
		ArgumentSpec{ name: 'add', short: 'a', long: 'add', help: 'Add files to the currently open workspace', overrides: behaviors.filter(it != 'add') },
		ArgumentSpec{ name: 'new', short: 'n', long: 'new', help: 'Create a new workspace', overrides: behaviors.filter(it != 'new') },
		ArgumentSpec{ name: 'reuse', short: 'r', long: 'reuse', help: 'Reuse an existing window, replacing its workspace', hidden: true, overrides: behaviors.filter(it != 'reuse') },
		ArgumentSpec{ name: 'existing', short: 'e', long: 'existing', help: 'Open in existing Zed window', overrides: behaviors.filter(it != 'existing') },
		ArgumentSpec{ name: 'classic', long: 'classic', help: 'Use the classic open behavior: new window for directories, reuse for files', hidden: true, overrides: behaviors.filter(it != 'classic') },
		ArgumentSpec{ name: 'user_data_dir', long: 'user-data-dir', help: 'Sets a custom directory for all user data (e.g., database, extensions, logs).\nThis overrides the default platform-specific data directory location:\n' + data_directory, values: ['DIR'], value_hint: .directory_path },
		ArgumentSpec{ name: 'paths_with_position', help: 'The paths to open in Zed (space-separated).\n\nUse `path:line:column` syntax to open a file at the given line and column.', values: ['PATHS_WITH_POSITION'], value_hint: .any_path, trailing: true },
		ArgumentSpec{ name: 'version', short: 'v', long: 'version', help: "Print Zed's version and the app path." },
		ArgumentSpec{ name: 'foreground', long: 'foreground', help: 'Run zed in the foreground (useful for debugging)' },
		ArgumentSpec{ name: 'zed', long: 'zed', help: 'Custom path to Zed.app or the zed binary', values: ['ZED'] },
		ArgumentSpec{ name: 'dev_server_token', long: 'dev-server-token', help: 'Run zed in dev-server mode', values: ['DEV_SERVER_TOKEN'] },
	]
	if platform == .windows {
		arguments << ArgumentSpec{ name: 'wsl', long: 'wsl', help: 'The username and WSL distribution to use when opening paths. If not specified,\nZed will attempt to open the paths directly.\n\nThe username is optional, and if not specified, the default user for the distribution\nwill be used.\n\nExample: `me@Ubuntu` or `Ubuntu`.\n\nWARN: You should not fill in this field by hand.', values: ['USER@DISTRO'] }
	}
	arguments << [
		ArgumentSpec{ name: 'system_specs', long: 'system-specs', help: 'Not supported in Zed CLI, only supported on Zed binary\nWill attempt to give the correct command to run' },
		ArgumentSpec{ name: 'debug_state', long: 'debug-state', help: "Print a JSON snapshot of the running Zed's GPUI and platform state\n(windows, displays, frame scheduling, cursor), for debugging." },
		ArgumentSpec{ name: 'dev_container', long: 'dev-container', help: 'Open the project in a dev container.\n\nAutomatically triggers "Reopen in Dev Container" if a `.devcontainer/`\nconfiguration is found in the project directory.' },
		ArgumentSpec{
			name:       'diff'
			long:       'diff'
			help:       'Pairs of file paths to diff. Can be specified multiple times.\nWhen directories are provided, recurses into them and shows all changed files in a single multi-diff view.'
			values:     [
				'OLD_PATH',
				'NEW_PATH',
			]
			value_hint: .any_path
			append:     true
		},
		ArgumentSpec{
			name:    'completions'
			long:    'completions'
			help:    'Generate shell completions for Zed'
			values:  ['SHELL']
			choices: [
				'bash',
				'fish',
				'zsh',
				'powershell',
				'elvish',
			]
		},
	]
	if uninstall_enabled && platform in [.linux, .macos] {
		arguments << ArgumentSpec{ name: 'uninstall', long: 'uninstall', help: 'Uninstall Zed from user system' }
	}
	arguments << [
		ArgumentSpec{ name: 'askpass', long: 'askpass', help: 'Used for SSH/Git password authentication, to remove the need for netcat as a dependency,\nby having Zed act like netcat communicating over a Unix socket.', hidden: true, values: ['ASKPASS'] },
		ArgumentSpec{ name: 'help', short: 'h', long: 'help', help: 'Print help' },
	]
	return CommandSpec{ bin_name: binary_name, before_help: before_help(), after_help: "To read from stdin, append '-', e.g. 'ps axf | zed -'", arguments: arguments }
}

fn before_help() string {
	return 'The Zed CLI binary.\nThis CLI is a separate binary that invokes Zed.\n\nExamples:\n    `zed`\n          Simply opens Zed\n    `zed --foreground`\n          Runs in foreground (shows all logs)\n    `zed path-to-your-project`\n          Open your project in Zed\n    `zed -n path-to-file `\n          Open file/folder in a new window'
}

pub fn (command &CommandSpec) help_text() string {
	mut text := command.before_help + '\n\nUsage: ' + command.bin_name + ' [OPTIONS] [PATHS_WITH_POSITION]...\n\nArguments:\n'
	for argument in command.arguments {
		if argument.trailing {
			text += '  [PATHS_WITH_POSITION]...\n          ' + argument.help + '\n'
		}
	}
	text += '\nOptions:\n'
	for argument in command.arguments {
		if argument.hidden || argument.trailing { continue }
		text += '  ' + if argument.short.len > 0 { '-${argument.short}, ' } else { '    ' }
		text += '--' + argument.long
		for value in argument.values { text += ' <${value}>' }
		text += '\n          ' + argument.help + '\n'
		if argument.choices.len > 0 {
			text += '          [possible values: ${argument.choices.join(', ')}]\n'
		}
	}
	return text + '\n' + command.after_help
}
