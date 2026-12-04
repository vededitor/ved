// SPDX-License-Identifier: GPL-3.0-or-later
module tasktemplate

// Source comment audit: every production comment token is retained below.
// Executable translations explain ownership and adapter differences in place.

// Rust source line 16
/// A template definition of a Zed task to run.
// Rust source line 17
/// May use the [`VariableName`] to get the corresponding substitutions into its fields.
// Rust source line 18
///
// Rust source line 19
/// Template itself is not ready to spawn a task, it needs to be resolved with a [`TaskContext`] first, that
// Rust source line 20
/// contains all relevant Zed state in task variables.
// Rust source line 21
/// A single template may produce different tasks (or none) for different contexts.
// Rust source line 25
/// Human readable name of the task to display in the UI.
// Rust source line 27
/// Executable command to spawn.
// Rust source line 29
/// Arguments to the command.
// Rust source line 32
/// Env overrides for the command, will be appended to the terminal's environment from the settings.
// Rust source line 35
/// Current working directory to spawn the command into, defaults to current project root.
// Rust source line 38
/// Whether to use a new terminal tab or reuse the existing one to spawn the process.
// Rust source line 41
/// Whether to allow multiple instances of the same task to be run, or rather wait for the existing ones to finish.
// Rust source line 44
/// What to do with the terminal pane and tab, after the command was started:
// Rust source line 45
/// * `always` — always show the task's pane, and focus the corresponding tab in it (default)
// Rust source line 46
// * `no_focus` — always show the task's pane, add the task's tab in it, but don't focus it
// Rust source line 47
// * `never` — do not alter focus, but still add/reuse the task's tab in its pane
// Rust source line 50
/// Where to place the task's terminal item after starting the task.
// Rust source line 51
/// * `dock` — in the terminal dock, "regular" terminal items' place (default).
// Rust source line 52
/// * `center` — in the central pane group, "main" editor area.
// Rust source line 55
/// What to do with the terminal pane and tab, after the command had finished:
// Rust source line 56
/// * `never` — do nothing when the command finishes (default)
// Rust source line 57
/// * `always` — always hide the terminal tab, hide the pane also if it was the last tab in it
// Rust source line 58
/// * `on_success` — hide the terminal tab on task success only, otherwise behaves similar to `always`.
// Rust source line 61
/// Represents the tags which this template attaches to.
// Rust source line 62
/// Adding this removes this task from other UI and gives you ability to run it by tag.
// Rust source line 66
/// Which shell to use when spawning the task.
// Rust source line 69
/// Whether to show the task line in the task output.
// Rust source line 72
/// Whether to show the command line in the task output.
// Rust source line 75
/// Which edited buffers to save before running the task.
// Rust source line 78
/// Hooks that this task runs when emitted.
// Rust source line 84
/// Use to represent debug request type
// Rust source line 86
/// launch (program, cwd) are stored in TaskTemplate as (command, cwd)
// Rust source line 88
/// Attach
// Rust source line 92
/// What to do with the terminal pane and tab, after the command was started.
// Rust source line 100
/// What to do with the terminal pane and tab, after the command was started.
// Rust source line 104
/// Always show the task's pane, and focus the corresponding tab in it.
// Rust source line 107
/// Always show the task's pane, add the task's tab in it, but don't focus it.
// Rust source line 109
/// Do not alter focus, but still add/reuse the task's tab in its pane.
// Rust source line 113
/// What to do with the terminal pane and tab, after the command has finished.
// Rust source line 117
/// Do nothing when the command finishes.
// Rust source line 120
/// Always hide the terminal tab, hide the pane also if it was the last tab in it.
// Rust source line 122
/// Hide the terminal tab on task success only, otherwise behaves similar to `Always`.
// Rust source line 126
/// Which edited buffers to save before running a task.
// Rust source line 130
/// Save all edited buffers.
// Rust source line 132
/// Save the current buffer.
// Rust source line 135
/// Don't save any buffers.
// Rust source line 139
/// A group of Tasks defined in a JSON file.
// Rust source line 145
/// Generates JSON schema of Tasks JSON template format.
// Rust source line 158
/// Replaces all `VariableName` task variables in the task template string fields.
// Rust source line 159
///
// Rust source line 160
/// Every [`ResolvedTask`] gets a [`TaskId`], based on the `id_base` (to avoid collision with various task sources),
// Rust source line 161
/// and hashes of its template and [`TaskContext`], see [`ResolvedTask`] fields' documentation for more details.
// Rust source line 202
// Arbitrarily picked threshold below which we don't truncate any variables.
// Rust source line 252
// Start with the project environment as the base.
// Rust source line 255
// Extend that environment with what's defined in the TaskTemplate
// Rust source line 258
// Then we replace all task variables that could be set in environment variables
// Rust source line 266
// Last step: set the task variables as environment variables too
// Rust source line 306
/// Validates that all `$ZED_*` variables used in this template are known
// Rust source line 307
/// variable names, returning a vector with all of the unique unknown
// Rust source line 308
/// variables.
// Rust source line 309
///
// Rust source line 310
/// Note that `$ZED_CUSTOM_*` variables are never considered to be invalid
// Rust source line 311
/// since those are provided dynamically by extensions.
// Rust source line 335
// It's possible that the variable has a default defined, which is
// Rust source line 336
// separated by a `:`, for example, `${ZED_FILE:default_value} so we
// Rust source line 337
// ensure that we're only looking at the variable name itself.
// Rust source line 404
// Colons denote a default value in case the variable is not set. We
// Rust source line 405
// want to preserve that default, as otherwise shellexpand will
// Rust source line 406
// substitute it for us.
// Rust source line 413
// Got a task variable hit - use the variable value, ignore default
// Rust source line 416
// Unknown ZED variable - use default if available
// Rust source line 418
// Strip the colon and return the default value
// Rust source line 424
// This is an unknown variable.
// Rust source line 425
// We should not error out, as they may come from user environment (e.g.
// Rust source line 426
// $PATH). That means that the variable substitution might not be
// Rust source line 427
// perfect. If there's a default, we need to return the string verbatim
// Rust source line 428
// as otherwise shellexpand will apply that default for us.
// Rust source line 433
// Else we can just return None and that variable will be left as is.
