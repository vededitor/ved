module taskcore

// Original production comments, keyed by pinned Rust source line.

// Rust line 1
// //! Baseline interface of Tasks in Zed: all tasks in Zed are intended to use those for implementing their own logic.

// Rust line 34
// /// Task identifier, unique within the application.

// Rust line 35
// /// Based on it, task reruns and terminal tabs are managed.

// Rust line 39
// /// Contains all information needed by Zed to spawn a new terminal tab for the given task.

// Rust line 42
// /// Id of the task to use when determining task tab affinity.

// Rust line 44
// /// Full unshortened form of `label` field.

// Rust line 46
// /// Human readable name of the terminal tab.

// Rust line 48
// /// Executable command to spawn.

// Rust line 50
// /// Arguments to the command, potentially unsubstituted,

// Rust line 51
// /// to let the shell that spawns the command to do the substitution, if needed.

// Rust line 53
// /// A human-readable label, containing command and all of its arguments, joined and substituted.

// Rust line 55
// /// Current working directory to spawn the command into.

// Rust line 57
// /// Env overrides for the command, will be appended to the terminal's environment from the settings.

// Rust line 59
// /// Whether to use a new terminal tab or reuse the existing one to spawn the process.

// Rust line 61
// /// Whether to allow multiple instances of the same task to be run, or rather wait for the existing ones to finish.

// Rust line 63
// /// What to do with the terminal pane and tab, after the command was started.

// Rust line 65
// /// Where to show tasks' terminal output.

// Rust line 67
// /// What to do with the terminal pane and tab, after the command had finished.

// Rust line 69
// /// Which shell to use when spawning the task.

// Rust line 71
// /// Whether to show the task summary line in the task output (success/failure).

// Rust line 73
// /// Whether to show the command line in the task output.

// Rust line 75
// /// Whether to show the rerun button in the terminal tab.

// Rust line 77
// /// Which edited buffers to save before running the task.

// Rust line 111
// /// A final form of the [`TaskTemplate`], that got resolved with a particular [`TaskContext`] and now is ready to spawn the actual task.

// Rust line 114
// /// A way to distinguish tasks produced by the same template, but different contexts.

// Rust line 115
// /// NOTE: Resolved tasks may have the same labels, commands and do the same things,

// Rust line 116
// /// but still may have different ids if the context was different during the resolution.

// Rust line 117
// /// Since the template has `env` field, for a generic task that may be a bash command,

// Rust line 118
// /// so it's impossible to determine the id equality without more context in a generic case.

// Rust line 120
// /// A template the task got resolved from.

// Rust line 122
// /// Full, unshortened label of the task after all resolutions are made.

// Rust line 124
// /// Variables that were substituted during the task template resolution.

// Rust line 126
// /// Further actions that need to take place after the resolved task is spawned,

// Rust line 127
// /// with all task variables resolved.

// Rust line 132
// /// A task template before the resolution.

// Rust line 137
// /// Variables that were substituted during the task template resolution.

// Rust line 142
// /// A human-readable label to display in the UI.

// Rust line 148
// /// Variables, available for use in [`TaskContext`] when a Zed's [`TaskTemplate`] gets resolved into a [`ResolvedTask`].

// Rust line 149
// /// Name of the variable must be a valid shell variable identifier, which generally means that it is

// Rust line 150
// /// a word  consisting only  of alphanumeric characters and underscores,

// Rust line 151
// /// and beginning with an alphabetic character or an  underscore.

// Rust line 154
// /// An absolute path of the currently opened file.

// Rust line 156
// /// A path of the currently opened file (relative to worktree root).

// Rust line 158
// /// A path of the currently opened file's directory (relative to worktree root).

// Rust line 160
// /// The currently opened filename.

// Rust line 162
// /// The path to a parent directory of a currently opened file.

// Rust line 164
// /// Stem (filename without extension) of the currently opened file.

// Rust line 166
// /// An absolute path of the currently opened worktree, that contains the file.

// Rust line 168
// /// A symbol text, that contains latest cursor/selection position.

// Rust line 170
// /// A row with the latest cursor/selection position.

// Rust line 172
// /// A column with the latest cursor/selection position.

// Rust line 174
// /// Text from the latest selection.

// Rust line 176
// /// The language of the currently opened buffer (e.g., "Rust", "Python").

// Rust line 178
// /// The symbol selected by the symbol tagging system, specifically the @run capture in a runnables.scm

// Rust line 180
// /// Open a Picker to select a process ID to use in place

// Rust line 181
// /// Can only be used to debug configurations

// Rust line 183
// /// An absolute path of the main (original) git worktree for the current repository.

// Rust line 184
// /// For normal checkouts, this equals the worktree root. For linked worktrees,

// Rust line 185
// /// this is the original repo's working directory.

// Rust line 187
// /// Full SHA for the Git commit associated with the task context.

// Rust line 189
// /// Short SHA for the Git commit associated with the task context.

// Rust line 191
// /// Name of the Git repository associated with the task context.

// Rust line 193
// /// Absolute path of the Git repository associated with the task context.

// Rust line 195
// /// Name of the Git ref (branch, remote ref, or tag) associated with the task context.

// Rust line 197
// /// Custom variable, provided by the plugin or other external source.

// Rust line 198
// /// Will be printed with `CUSTOM_` prefix to avoid potential conflicts with other variables.

// Rust line 203
// /// Generates a `$VARIABLE`-like string value to be used in templates.

// Rust line 207
// /// Generates a `"$VARIABLE"`-like string, to be used instead of `Self::template_value` when expanded value could contain spaces or special characters.

// Rust line 252
// /// A prefix that all [`VariableName`] variants are prefixed with when used in environment variables and similar template contexts.

// Rust line 287
// /// Container for predefined environment variables that describe state of Zed at the time the task was spawned.

// Rust line 292
// /// Inserts another variable into the container, overwriting the existing one if it already exists — in this case, the old value is returned.

// Rust line 297
// /// Extends the container with another one, overwriting the existing variables on collision.

// Rust line 301
// /// Get the value associated with given variable name, if there is one.

// Rust line 305
// /// Removes the variable from the container, returning its value if it was present.

// Rust line 309
// /// Clear out variables obtained from tree-sitter queries, which are prefixed with '_' character

// Rust line 341
// /// Keeps track of the file associated with a task and context of tasks execution (i.e. current file or current function).

// Rust line 342
// /// Keeps all Zed-related state inside, used to produce a resolved task out of its template.

// Rust line 345
// /// A path to a directory in which the task should be executed.

// Rust line 347
// /// Additional environment variables associated with a given task.

// Rust line 349
// /// Environment variables obtained when loading the project into Zed.

// Rust line 350
// /// This is the environment one would get when `cd`ing in a terminal

// Rust line 351
// /// into the project's root directory.

// Rust line 355
// /// A shared reference to a [`TaskContext`], used to avoid cloning the context multiple times.

// Rust line 373
// /// This is a new type representing a 'tag' on a 'runnable symbol', typically a test of main() function, found via treesitter.

// Rust line 445
// // Replaces occurrences of VsCode-specific environment variables with Zed equivalents.

// Rust line 448
// // Colons denote a default value in case the variable is not set. We want to preserve that default, as otherwise shellexpand will substitute it for us.

// Rust line 464
// // Got a VSCode->Zed hit, perform a substitution

// Rust line 470
// // This is an unknown variable.

// Rust line 471
// // We should not error out, as they may come from user environment (e.g. $PATH). That means that the variable substitution might not be perfect.

// Rust line 472
// // If there's a default, we need to return the string verbatim as otherwise shellexpand will apply that default for us.

// Rust line 476
// // Else we can just return None and that variable will be left as is.
