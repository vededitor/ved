module noderuntime

// Retained production comments from crates/node_runtime/src/node_runtime.rs.
// Source line numbers refer to the pinned Rust revision.

// Rust L35
/// Use this when you need to launch npm as a long-lived process (for example, an agent server),

// Rust L36
/// so the invocation and environment stay consistent with the Node runtime's proxy and CA setup.

// Rust L42
/// Apply this working directory when spawning the command to avoid project-local npm settings.

// Rust L47
/// Install if current version doesn't match pinned version

// Rust L49
/// Install if current version is older than latest version

// Rust L98
// failure case not cached

// Rust L121
// failure case not cached, since it's cheap to check again

// Rust L172
// failure case is cached, since downloading + installing may be expensive. The

// Rust L173
// downside of this is that it may fail due to an intermittent network issue.

// Rust L174
//

// Rust L175
// TODO: Have `install_if_needed` indicate which failure cases are retryable

// Rust L176
// and/or have shared tracking of when internet is available.

// Rust L188
// failure case not cached, since it's cheap to check again

// Rust L189
//

// Rust L190
// TODO: When support is added for setting `options.allow_binary_download`, update this

// Rust L191
// error message.

// Rust L200
// failure case is cached because it will always happen with these options

// Rust L201
//

// Rust L202
// TODO: When support is added for setting `options.allow_binary_download`, update this

// Rust L203
// error message.

// Rust L341
// This is also wrong because the directory is wrong.

// Rust L352
// Let npm apply user config such as `before` and `min-release-age` during resolution.

// Rust L371
// In the case of the local system not having the package installed,

// Rust L372
// or in the instances where we fail to parse package.json data,

// Rust L373
// we attempt to install the package.

// Rust L433
/// Parse NpmInfo from npm info --json output, handling both v11 and >= v12 formats.

// Rust L437
// npm >= 12 returns an array with one object: [ { ... } ]

// Rust L444
// npm <= v11 returns a bare JSON object: { ... }

// Rust L453
// Some registries put non-string values in the `time` map: JFrog Artifactory emits

// Rust L454
// `"unpublished": null`, and npm itself reports `unpublished` as an object when a

// Rust L455
// package has had versions unpublished. Only version keys map to the RFC 3339 strings

// Rust L456
// we read, so keep the string entries and drop the rest rather than failing to parse

// Rust L457
// the entire `npm info` response (which would block language server installation).

// Rust L482
// `npm config get before` renders Date values for display. The JSON config output keeps the

// Rust L483
// computed cutoff in the same ISO format used by `npm info --json` release times.

// Rust L725
// Note: Not in the `if !valid {}` so we can populate these for existing installations

// Rust L854
/// A system Node.js executable whose version has been checked.

// Rust L855
///

// Rust L856
/// Discovery does not require npm, initialize a cache, or download a runtime.

// Rust L863
/// A failure to locate or validate a system Node.js executable.

// Rust L912
/// Finds and validates Node.js using an explicit executable or search path.

// Rust L913
///

// Rust L914
/// An explicit executable takes precedence and never falls back to another

// Rust L915
/// candidate on failure. Otherwise the first executable named `node` in

// Rust L916
/// `search_path` is checked, preserving PATH order even if it is too old.

// Rust L917
/// `None` disables PATH lookup; it does not read the process's PATH.

// Rust L918
///

// Rust L919
/// A configured basename is also looked up in `search_path`; use `./name`

// Rust L920
/// to select one in the current directory. Relative paths containing

// Rust L921
/// separators are resolved against that directory. On Windows, lookup

// Rust L922
/// honors PATHEXT, including batch-file wrappers.

// Rust L923
///

// Rust L924
/// The caller must finish loading its login-shell environment before calling

// Rust L925
/// this method. The version probe inherits that environment, with PATH

// Rust L926
/// replaced by `search_path` when supplied. Discovery does not launch a login

// Rust L927
/// shell to obtain the environment.

// Rust L928
///

// Rust L929
/// # Errors

// Rust L930
///

// Rust L931
/// Returns a typed failure if lookup or execution fails, the version cannot

// Rust L932
/// be parsed, or the executable reports a version older than 22.0.0.

// Rust L964
/// Returns the absolute executable path without resolving symlinks.

// Rust L969
/// Returns the version reported by the executable.

// Rust L987
// The cwd may have been deleted even when Node's absolute path still works.

// Rust L988
// Only relative results need it, but those must be anchored before launch

// Rust L989
// so the command cannot search PATH a second time.

// Rust L1055
// npm runs in a different working directory, so relative executable and PATH entries

// Rust L1056
// must be resolved before launch. Keep symlinks intact for executable shims.

// Rust L1150
// todo: allow returning a globally installed version (requires callers not to hard-code the path)

// Rust L1274
// Map proxy settings from `http://localhost:10809` to `http://127.0.0.1:10809`

// Rust L1275
// NodeRuntime without environment information can not parse `localhost`

// Rust L1276
// correctly.

// Rust L1277
// TODO: map to `[::1]` if we are using ipv6

// Rust L1280
// When localhost is a valid Host, so is `127.0.0.1`

// Rust L1295
// npm checks the local prefix's devEngines even for package queries in some versions.

// Rust L1296
// Pin both the prefix and cwd so Zed's tooling does not inherit a project's requirements.
