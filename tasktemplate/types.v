// SPDX-License-Identifier: GPL-3.0-or-later
module tasktemplate

// Local value adapters for task.rs, util::shell, and zed_actions. These carry
// resolved task data; executing a terminal is outside this source module.
pub enum RevealTarget {
	dock
	center
}

pub enum ShellKind {
	system
	program
	with_arguments
}

pub struct Shell implements IClone {
pub:
	kind           ShellKind
	program        string
	args           []string
	title_override ?string
}

pub struct AttachRequest {
pub:
	process_id ?u32
}

pub struct LaunchRequest {}

// Use to represent debug request type. Launch command and cwd live in TaskTemplate.
pub type DebugArgsRequest = LaunchRequest | AttachRequest

// What to do with the terminal pane and tab, after the command was started.
pub enum TaskHook {
	create_worktree
}

pub enum RevealStrategy {
	// Always show the task's pane, and focus the corresponding tab in it.
	always
	// Always show the task's pane and add its tab without focusing it.
	no_focus
	// Do not alter focus; still add/reuse the tab in the task's pane.
	never
}

// What to do with the terminal pane and tab after the command has finished.
pub enum HideStrategy {
	// Do nothing when the command finishes.
	never
	// Hide the tab, and hide the pane if it was its last tab.
	always
	// Hide on success only; otherwise retain the terminal output.
	on_success
}

// Which edited buffers to save before running a task.
pub enum SaveStrategy {
	all
	current
	none_
}

// A template definition of a Zed task to run. Its fields can reference task
// variables. A template must first resolve against the current TaskContext;
// one template can produce different tasks (or no task) for different contexts.
pub struct TaskTemplate implements IClone {
pub:
	// Human readable name of the task to display in the UI.
	label string
	// Executable command to spawn.
	command string
	// Arguments to the command.
	args []string
	// Overrides appended to the terminal's environment from settings.
	env map[string]string
	// Working directory; defaults to the context's project root.
	cwd ?string
	// Use a new tab instead of reusing an existing terminal.
	use_new_terminal bool
	// Permit multiple instances rather than waiting for earlier ones.
	allow_concurrent_runs bool
	// Always shows and focuses, no_focus shows without focus, never retains focus.
	reveal RevealStrategy
	// Dock means the regular terminal dock; center means the main editor area.
	reveal_target RevealTarget
	// Never, always, or only on successful completion hides the terminal tab.
	hide HideStrategy
	// Tags attach the task to runnable symbols and remove it from other task UI.
	tags []string
	// Shell to use when spawning the task.
	shell Shell
	// Rust Default derives false; deserialization defaults these two to true.
	show_summary bool
	show_command bool
	// Which edited buffers to save before running the task.
	save SaveStrategy = .none_
	// Hooks that this task runs when emitted.
	hooks []TaskHook
}

// A group of tasks defined in a JSON file.
pub struct TaskTemplates implements IClone {
pub:
	templates []TaskTemplate
}

pub const file_name = 'tasks.json'
pub const zed_variable_name_prefix = 'ZED_'
pub const max_display_variable_length = 15

// Names are already canonical strings in this local task.rs adapter. Values
// are owned, while substitution functions borrow their context and map fields.
pub struct TaskContext implements IClone {
pub:
	cwd            ?string
	task_variables map[string]string
	project_env    map[string]string
}

pub struct SpawnInTerminal implements IClone {
pub:
	id                    string
	full_label            string
	label                 string
	command               ?string
	args                  []string
	command_label         string
	cwd                   ?string
	env                   map[string]string
	use_new_terminal      bool
	allow_concurrent_runs bool
	reveal                RevealStrategy
	reveal_target         RevealTarget
	hide                  HideStrategy
	shell                 Shell
	show_summary          bool
	show_command          bool
	show_rerun            bool
	save                  SaveStrategy = .none_
}

pub struct ResolvedTask implements IClone {
pub:
	id                    string
	original_task         TaskTemplate
	resolved_label        string
	substituted_variables map[string]bool
	resolved              SpawnInTerminal
}

fn known_variable(name &string) bool {
	return *name in ['ZED_FILE', 'ZED_FILENAME', 'ZED_RELATIVE_FILE', 'ZED_RELATIVE_DIR', 'ZED_DIRNAME',
		'ZED_STEM', 'ZED_WORKTREE_ROOT', 'ZED_SYMBOL', 'ZED_RUNNABLE_SYMBOL', 'ZED_SELECTED_TEXT',
		'ZED_LANGUAGE', 'ZED_ROW', 'ZED_COLUMN', 'ZED_MAIN_GIT_WORKTREE', 'ZED_GIT_SHA',
		'ZED_GIT_SHA_SHORT', 'ZED_GIT_REPOSITORY_NAME', 'ZED_GIT_REPOSITORY_PATH', 'ZED_GIT_REF'] || name.starts_with('ZED_CUSTOM_')
}
