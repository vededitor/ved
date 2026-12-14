// SPDX-License-Identifier: GPL-3.0-or-later
module extensionapi

// Complete source documentation, retained with original source line identities.
// Rust source line 1.
//! The Zed Rust Extension API allows you write extensions for [Zed](https://zed.dev/) in Rust.
// Rust source line 13.
// WIT re-exports.
// Rust source line 14.
//
// Rust source line 15.
// We explicitly enumerate the symbols we want to re-export, as there are some
// Rust source line 16.
// that we may want to shadow to provide a cleaner Rust API.
// Rust source line 42.
// Undocumented WIT re-exports.
// Rust source line 43.
//
// Rust source line 44.
// These are symbols that need to be public for the purposes of implementing
// Rust source line 45.
// the extension host, but aren't relevant to extension authors.
// Rust source line 49.
/// Constructs for interacting with language servers over the
// Rust source line 50.
/// Language Server Protocol (LSP).
// Rust source line 57.
/// A result returned from a Zed extension.
// Rust source line 60.
/// Updates the installation status for the given language server.
// Rust source line 68.
/// A Zed extension.
// Rust source line 70.
/// Returns a new instance of the extension.
// Rust source line 75.
/// Returns the command used to start the language server for the specified
// Rust source line 76.
/// language.
// Rust source line 85.
/// Returns the initialization options to pass to the specified language server.
// Rust source line 94.
/// Returns the workspace configuration options to pass to the language server.
// Rust source line 103.
/// Returns the JSON schema for the initialization options.
// Rust source line 104.
///
// Rust source line 105.
/// The schema must conform to the JSON Schema speification.
// Rust source line 114.
/// Returns the JSON schema for the workspace configuration.
// Rust source line 115.
///
// Rust source line 116.
/// The schema must conform to the JSON Schema specification.
// Rust source line 125.
/// Returns the initialization options to pass to the other language server.
// Rust source line 135.
/// Returns the workspace configuration options to pass to the other language server.
// Rust source line 145.
/// Returns the label for the given completion.
// Rust source line 154.
/// Returns the label for the given symbol.
// Rust source line 163.
/// Returns the completions that should be shown when completing the provided slash command with the given query.
// Rust source line 172.
/// Returns the output from running the provided slash command.
// Rust source line 182.
/// Returns the command used to start a context server.
// Rust source line 191.
/// Returns the configuration options for the specified context server.
// Rust source line 200.
/// Returns a list of package names as suggestions to be included in the
// Rust source line 201.
/// search results of the `/docs` slash command.
// Rust source line 202.
///
// Rust source line 203.
/// This can be used to provide completions for known packages (e.g., from the
// Rust source line 204.
/// local project or a registry) before a package has been indexed.
// Rust source line 209.
/// Indexes the docs for the specified package.
// Rust source line 219.
/// Returns the debug adapter binary for the specified adapter name and configuration.
// Rust source line 230.
/// Determines whether the specified adapter configuration should *launch* a new debuggee process
// Rust source line 231.
/// or *attach* to an existing one. This function should not perform any further validation (outside of determining the kind of a request).
// Rust source line 232.
/// This function should return an error when the kind cannot be determined (rather than fall back to a known default).
// Rust source line 240.
/// Converts a high-level definition of a debug scenario (originating in a new session UI) to a "low-level" configuration suitable for a particular adapter.
// Rust source line 241.
///
// Rust source line 242.
/// In layman's terms: given a program, list of arguments, current working directory and environment variables,
// Rust source line 243.
/// create a configuration that can be used to start a debug session.
// Rust source line 248.
/// Locators are entities that convert a Zed task into a debug scenario.
// Rust source line 249.
///
// Rust source line 250.
/// They can be provided even by extensions that don't provide a debug adapter.
// Rust source line 251.
/// For all tasks applicable to a given buffer, Zed will query all locators to find one that can turn the task into a debug scenario.
// Rust source line 252.
/// A converted debug scenario can include a build task (it shouldn't contain any configuration in such case); a build task result will later
// Rust source line 253.
/// be resolved with [`Extension::run_dap_locator`].
// Rust source line 254.
///
// Rust source line 255.
/// To work through a real-world example, take a `cargo run` task and a hypothetical `cargo` locator:
// Rust source line 256.
/// 1. We may need to modify the task; in this case, it is problematic that `cargo run` spawns a binary. We should turn `cargo run` into a debug scenario with
// Rust source line 257.
///    `cargo build` task. This is the decision we make at `dap_locator_create_scenario` scope.
// Rust source line 258.
/// 2. Then, after the build task finishes, we will run `run_dap_locator` of the locator that produced the build task to find the program to be debugged. This function
// Rust source line 259.
///    should give us a debugger-agnostic configuration for launching a debug target (that we end up resolving with [`Extension::dap_config_to_scenario`]). It's almost as if the user
// Rust source line 260.
///    found the artifact path by themselves.
// Rust source line 261.
///
// Rust source line 262.
/// Note that you're not obliged to use build tasks with locators. Specifically, it is sufficient to provide a debug configuration directly in the return value of
// Rust source line 263.
/// `dap_locator_create_scenario` if you're able to do that. Make sure to not fill out `build` field in that case, as that will prevent Zed from running second phase of resolution in such case.
// Rust source line 264.
/// This might be of particular relevance to interpreted languages.
// Rust source line 275.
/// Runs the second phase of locator resolution.
// Rust source line 276.
/// See [`Extension::dap_locator_create_scenario`] for a hefty comment on locators.
// Rust source line 286.
/// Registers the provided type as a Zed extension.
// Rust source line 287.
///
// Rust source line 288.
/// The type must implement the [`Extension`] trait.
// Rust source line 301.
// Ensure that our chdir function is linked, instead of the
// Rust source line 302.
// one from wasi-libc in the chdir.o translation unit. Otherwise
// Rust source line 303.
// we risk linking in `__wasilibc_find_relpath_alloc` which
// Rust source line 304.
// is a weak symbol and is being used by
// Rust source line 305.
// `__wasilibc_find_relpath`, which we do not want on
// Rust source line 306.
// Windows.
// Rust source line 318.
// Forbid extensions from changing CWD and so return an appropriate error code.
// Rust source line 319.
// NOTSUP
// Rust source line 564.
/// The ID of a language server.
// Rust source line 586.
/// The ID of a context server.
// Rust source line 609.
/// Returns a [`CodeLabelSpan::CodeRange`].
// Rust source line 614.
/// Returns a [`CodeLabelSpan::Literal`].
