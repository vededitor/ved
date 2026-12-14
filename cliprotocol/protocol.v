// Zed crates/cli/src/cli.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module cliprotocol

// The actual OS IPC sender and receiver are host-retained endpoint IDs.
pub struct IpcHandshake {
pub:
	requests u64
	responses u64
}

// Controls how CLI paths are opened — whether to reuse existing windows,
// create new ones, or add to the sidebar.
pub enum OpenBehavior {
	// Consult the user's cli_default_open_behavior setting.
	default_mode
	// Always create a new window. No matching against existing worktrees.
	// Corresponds to zed -n.
	always_new
	// Create a new window unless opening a subpath of an existing project.
	prefer_new_window
	// Match broadly including subdirectories, and fall back to any existing
	// window if no worktree matched. Corresponds to zed -a.
	add
	// Open directories as a new workspace in the current Zed window's sidebar.
	// Reuse existing windows for files in open worktrees.
	// Corresponds to zed -e.
	existing_window
	// New window for directories, reuse existing window for files in open
	// worktrees. The classic pre-sidebar behavior.
	// Corresponds to zed --classic.
	classic
	// Replace the content of an existing window with a new workspace.
	// Corresponds to zed -r.
	reuse
}
pub fn (behavior OpenBehavior) wire_name() string {
	return if behavior == .default_mode { 'default' } else { behavior.str() }
}
pub fn open_behavior_from_wire(value &string) !OpenBehavior {
	return match *value {
		'default' { OpenBehavior.default_mode }
		'always_new' { OpenBehavior.always_new }
		'prefer_new_window' { OpenBehavior.prefer_new_window }
		'add' { OpenBehavior.add }
		'existing_window' { OpenBehavior.existing_window }
		'classic' { OpenBehavior.classic }
		'reuse' { OpenBehavior.reuse }
		else { return error('unknown CLI open behavior') }
	}
}
// The setting-level enum for configuring default behavior. This only has
// two values because the other modes are always explicitly requested via
// CLI flags.
pub enum CliBehaviorSetting {
	// Open directories as a new workspace in the current Zed window's sidebar.
	existing_window
	// Open paths in a new window unless they are subpaths of an existing project.
	new_window
}
pub struct OpenRequest {
pub:
	paths []string
	urls []string
	diff_paths [][2]string
	diff_all bool
	wsl ?string
	wait bool
	open_behavior OpenBehavior
	env ?map[string]string
	user_data_dir ?string
	dev_container bool
	cwd ?string
}
pub struct SetOpenBehavior {
pub:
	behavior CliBehaviorSetting
}
// Print a diagnostic snapshot of the app's GPUI and platform state.
pub struct DebugState {}
pub type CliRequest = DebugState | OpenRequest | SetOpenBehavior

pub struct Ping {}
pub struct Stdout {
pub:
	message string
}
pub struct Stderr {
pub:
	message string
}
pub struct Exit {
pub:
	status i32
}
pub struct PromptOpenBehavior {}
pub type CliResponse = Exit | Ping | PromptOpenBehavior | Stderr | Stdout

// When Zed started not as an *.app but as a binary (e.g. local development),
// there's a possibility to tell it to behave "regularly".
//
// Note that in the main zed binary, this variable is unset after it's read for the first time,
// therefore it should always be accessed through the FORCE_CLI_MODE static.
pub const force_cli_mode_env_var_name = 'ZED_FORCE_CLI_MODE'

// Abstracts the transport for sending CLI responses (Zed → CLI).
//
// Production code uses IpcSender<CliResponse>. Tests can provide in-memory
// implementations to avoid OS-level IPC.
pub interface CliResponseSink {
mut:
	send(response CliResponse) !
}
// The native codec must preserve Rust's externally tagged enum wire shape.
pub interface IpcHost {
mut:
	send_response(sender u64, response CliResponse) !
}
pub fn send(sender u64, response CliResponse, mut host IpcHost) ! {
	host.send_response(sender, response)!
}
