// SPDX-License-Identifier: GPL-3.0-or-later
module shellutil

// Source line 7
/// Shell configuration to open the terminal with.
// Source line 11
/// Use the system's default terminal configuration in /etc/passwd
// Source line 14
/// Use a specific program with no arguments.
// Source line 16
/// Use a specific program with arguments.
// Source line 18
/// The program to run.
// Source line 20
/// The arguments to pass to the program.
// Source line 22
/// An optional string to override the title of the terminal tab
// Source line 61
/// Pre-installed "legacy" powershell for windows
// Source line 63
/// PowerShell 7.x
// Source line 87
/// Get the default system shell, preferring bash on Windows.
// Source line 165
/// Returns whether this shell's command chaining syntax can be parsed by brush-parser.
// Source line 166
///
// Source line 167
/// This is used to determine if we can safely parse shell commands to extract sub-commands
// Source line 168
/// for security purposes (e.g., preventing shell injection in "always allow" patterns).
// Source line 169
///
// Source line 170
/// The brush-parser handles `;` (sequential execution) and `|` (piping), which are
// Source line 171
/// supported by all common shells. It also handles `&&` and `||` for conditional
// Source line 172
/// execution, `$()` and backticks for command substitution, and process substitution.
// Source line 173
///
// Source line 174
/// # Shell Notes
// Source line 175
///
// Source line 176
/// - **Nushell**: Uses `;` for sequential execution. The `and`/`or` keywords are boolean
// Source line 177
///   operators on values (e.g., `$true and $false`), not command chaining operators.
// Source line 178
/// - **Elvish**: Uses `;` to separate pipelines, which brush-parser handles. Elvish does
// Source line 179
///   not have `&&` or `||` operators. Its `and`/`or` are special commands that operate
// Source line 180
///   on values, not command chaining (e.g., `and $true $false`).
// Source line 181
/// - **Rc (Plan 9)**: Uses `;` for sequential execution and `|` for piping. Does not
// Source line 182
///   have `&&`/`||` operators for conditional chaining.
// Source line 183
/// All current shell variants are listed here because brush-parser can handle
// Source line 184
/// their syntax. If a new `ShellKind` variant is added, evaluate whether
// Source line 185
/// brush-parser can safely parse its command chaining syntax before including
// Source line 186
/// it. Omitting a variant will cause `tool_permissions::from_input` to deny
// Source line 187
/// terminal commands that have `always_allow` patterns configured.
// Source line 230
// Some other shell detected, the user might install and use a
// Source line 231
// unix-like shell.
// Source line 257
// `${SOME_VAR:-SOME_DEFAULT}`, we currently do not handle this situation,
// Source line 258
// which will result in the task failing to run in such cases.
// Source line 262
// If the input starts with "$", directly append to "$env:"
// Source line 265
// If no prefix is found, return the input as is
// Source line 276
// `${SOME_VAR:-SOME_DEFAULT}`, we currently do not handle this situation,
// Source line 277
// which will result in the task failing to run in such cases.
// Source line 281
// If the input starts with "$", directly append to "$env:"
// Source line 284
// If no prefix is found, return the input as is
// Source line 484
// Backslashes followed by quote: double the backslashes and escape the quote
// Source line 491
// Trailing backslashes: double them (they precede the closing quote)
// Source line 496
// Backslashes not followed by quote: output as-is
// Source line 502
// Quote not preceded by backslash: escape it
// Source line 686
/// Quotes the given argument if necessary, taking into account the command prefix.
// Source line 687
///
// Source line 688
/// In other words, this will consider quoting arg without its command prefix to not break the command.
// Source line 689
/// You should use this over `try_quote` when you want to quote a shell command.
// Source line 693
// we have a command that is prefixed
// Source line 699
// and the command itself is wrapped as a literal, that
// Source line 700
// means the prefix exists to interpret a literal as a
// Source line 701
// command. So strip the quotes, quote the command, and
// Source line 702
// re-add the quotes if they are missing after requoting
// Source line 761
/// We do not want to escape arguments if we are using CMD as our shell.
// Source line 762
/// If we do we end up with too many quotes/escaped quotes for CMD to handle.
