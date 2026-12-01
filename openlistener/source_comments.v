// SPDX-License-Identifier: GPL-3.0-or-later
// Original Zed production comments, retained verbatim and source-indexed.
module openlistener

// open_listener.rs:L64:C001
// /// Full `SKILL.md` contents embedded in a `zed://skill` share link.

// open_listener.rs:L74:C002
// /// `None` opens settings without navigating to a specific path.

// open_listener.rs:L231:C003
// // Format: "" or "?prompt=<text>".

// open_listener.rs:L244:C004
// // Format: zed://skill?data=<base64url of SKILL.md contents>

// open_listener.rs:L251:C005
// // Format: /?repo=<url> or ?repo=<url>

// open_listener.rs:L271:C006
// // Format: <sha>?repo=<path>

// open_listener.rs:L308:C007
// // Refuse earlier local paths; earlier ssh paths are left to the connection check below.

// open_listener.rs:L336:C008
// // SCP/git style urls use ':' to separate from Authority and Path.

// open_listener.rs:L337:C009
// // They are unsupported by Url::parse, but can be normalized into a Url.

// open_listener.rs:L338:C010
// //   SCPUrl("ssh://user@host:~/relpath") => Url("ssh://user@host/~/relpath")

// open_listener.rs:L339:C011
// //   SCPUrl("ssh://user@host:/abs/path") => Url("ssh://user@host/abs/path")

// open_listener.rs:L340:C012
// //   SCPUrl("ssh://[2600::]:~/foo") => Url("ssh://[2600::]/~/foo")

// open_listener.rs:L422:C013
// // remove the socket if the process listening on it has died

// open_listener.rs:L693:C014
// // We handle this case in a situation-specific way in

// open_listener.rs:L694:C015
// // resolve_open_behavior

// open_listener.rs:L698:C016
// // Deliberately does not activate the app: activation redraws

// open_listener.rs:L699:C017
// // windows and would disturb the state being inspected.

// open_listener.rs:L717:C018
// /// Resolves the CLI open behavior when no explicit open behavior flag was given.

// open_listener.rs:L718:C019
// /// May prompt the user interactively on first run.

// open_listener.rs:L719:C020
// ///

// open_listener.rs:L720:C021
// /// Returns `Some(behavior)` to override the default, or `None` if no override

// open_listener.rs:L721:C022
// /// is needed (e.g. no existing windows, paths already in a workspace, or the

// open_listener.rs:L722:C023
// /// user has already configured `cli_default_open_behavior` in settings).

// open_listener.rs:L831:C024
// // If reuse flag is passed, open a new workspace in an existing window.

// open_listener.rs:L893:C025
// // If we have no paths to open, show the welcome screen if this is the first launch

// open_listener.rs:L898:C026
// // If not the first launch, show an empty window with empty editor

// open_listener.rs:L913:C027
// // If there are paths to open, open a workspace for each grouping of paths

// open_listener.rs:L991:C028
// // When only diff paths are provided (no regular paths), add the CLI's

// open_listener.rs:L992:C029
// // working directory so the workspace opens with the right context.

// open_listener.rs:L993:C030
// // Note: must use the CLI process's cwd (forwarded via `cli_cwd`), not

// open_listener.rs:L994:C031
// // `std::env::current_dir()`, since the Zed app process's cwd is typically

// open_listener.rs:L995:C032
// // `/` on macOS bundles or the launch dir of an already-running instance.

// open_listener.rs:L1000:C033
// // Avoid adding cwd as a root to the focused window with `--add`.

// open_listener.rs:L1001:C034
// // Without a focused local window, retain cwd for workspace matching.

// open_listener.rs:L1047:C035
// // If --wait flag is used with no paths, or a directory, then wait until

// open_listener.rs:L1048:C036
// // the entire workspace is closed.

// open_listener.rs:L1110:C037
// // Repeatedly check if CLI is still open to avoid wasting resources

// open_listener.rs:L1111:C038
// // waiting for files or workspaces to close.

// open_listener.rs:L1137:C039
// // If the unparsed path string actually points to an existing file or directory, use it

// open_listener.rs:L1138:C040
// // instead of parsing out the line/col number. This matters for paths whose final

// open_listener.rs:L1139:C041
// // component looks like a position suffix, e.g. a folder named `Test (3)` would

// open_listener.rs:L1140:C042
// // otherwise be parsed as `Test ` at row 3.

// open_listener.rs:L1141:C043
// // Colon : is not valid in NTFS file names, so skip this logic if colon on windows.
