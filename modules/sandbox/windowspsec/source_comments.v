// SPDX-License-Identifier: GPL-3.0-or-later
// Exact source-comment inventory, including Rust links and imported ABI notes.
module windowspsec

// Rust source line 1
//! Native Windows sandbox built on the Process Security Environment (PSEC) API.
// Rust source line 51
/// Argv flag that makes the Zed CLI act as the PSEC launcher.
// Rust source line 54
/// Vtable offset of the spec's `fs_read_write` field, which the launcher also
// Rust source line 55
/// reads back to pin the granted folders.
// Rust source line 58
/// The network access a PSEC-sandboxed command gets.
// Rust source line 61
/// All network access blocked.
// Rust source line 63
/// Only `127.0.0.1:<port>`, the in-process HTTP/HTTPS proxy.
// Rust source line 65
/// All outbound network access allowed.
// Rust source line 69
/// Turn the crate's filesystem/network intent into a PSEC 1.0 policy.
// Rust source line 76
/// The paths a PSEC policy grants or denies.
// Rust source line 84
/// The paths that enforce `fs`. In PSEC the most specific path wins.
// Rust source line 102
// A read-write grant on a volume root doesn't apply to anything inside it.
// Rust source line 110
// Reads are allowed everywhere. Like Bubblewrap, PSEC can only protect a path
// Rust source line 111
// that exists when the environment is created.
// Rust source line 122
// A path allowing reads gets the access the rest of the policy gives it.
// Rust source line 131
// A grant inside a denied path would override the deny, unless a path allowing
// Rust source line 132
// reads covers it.
// Rust source line 143
/// Encode a PSEC 1.0 policy FlatBuffer.
// Rust source line 144
///
// Rust source line 145
/// The layout follows the PSEC FlatBuffers schema:
// Rust source line 146
/// <https://github.com/microsoft/mxc/blob/main/external/windows-sdk/ProcessSecurityEnvironment.fbs>.
// Rust source line 148
// Vtable offsets (`4 + 2 * field index`) and enum values from the schema.
// Rust source line 164
// Child objects must be finished before the table that refers to them is started.
// Rust source line 179
// Reaching a loopback listener in another process needs both of these.
// Rust source line 181
// Without `networkLoopback`, PSEC blocks every loopback connection,
// Rust source line 182
// whatever the egress policy says.
// Rust source line 189
// With a proxy set, PSEC only allows connections to the proxy's address and
// Rust source line 190
// port. A proxy without a package identity also needs a peer name, which can
// Rust source line 191
// be anything.
// Rust source line 224
// The inline `SchemaVersion { major: 1, minor: 0 }` struct: two
// Rust source line 225
// little-endian `uint16`s, written as one `u32`.
// Rust source line 230
// Block access to the clipboard, which can hold secrets.
// Rust source line 252
/// Wrap `program args` so it runs through the launcher under `spec`.
// Rust source line 271
/// The launcher an embedding application named with [`set_launcher_path`].
// Rust source line 274
/// Use `path` as the launcher instead of the Zed CLI, for an application that
// Rust source line 275
/// embeds this crate and ships its own console program. That program must call
// Rust source line 276
/// [`run_launcher_if_invoked`] first thing in `main`. Only the first call has
// Rust source line 277
/// any effect.
// Rust source line 286
// The launcher has to itself be a console-subsystem program, so it's implemented
// Rust source line 287
// in the CLI executable.
// Rust source line 308
/// If this process was started as the launcher, run the sandboxed command and
// Rust source line 309
/// exit with its exit code. Returns normally otherwise.
// Rust source line 327
/// Run the command after `<launcher> <flag> <spec> ` under the encoded spec.
// Rust source line 340
// Ctrl+C reaches every process attached to the console.
// Rust source line 341
// The launcher shouldn't exit on Ctrl+C so that it can report its exit code to Zed.
// Rust source line 348
// Disable Windows Error Reporting inside the sandbox, since it doesn't complete properly there.
// Rust source line 351
// PSEC resolves each read-write path when the environment is created.
// Rust source line 352
// To make sure a path approved by the user hasn't since become a junction to somewhere else,
// Rust source line 353
// we open each folder (without sharing DELETE access, so it can't be renamed) and check it still
// Rust source line 354
// resolves to the same path. The handles stay open until the environment exists.
// Rust source line 359
// PSEC launch doesn't copy standard handles into the child by default, so pass them explicitly.
// Rust source line 374
// The sizing call always fails with `ERROR_INSUFFICIENT_BUFFER`; it only reports `size`.
// Rust source line 386
// `ProcThreadAttributeSecurityEnvironment` (35).
// Rust source line 428
// To launch a packaged (MSIX) app with PSEC, the child process needs to break away from any job that's present.
// Rust source line 429
// The job might not allow breakaway; we'll only try if it's allowed.
// Rust source line 430
// https://github.com/microsoft/mxc/issues/1754
// Rust source line 436
// A PSEC launch builds a fresh environment unless it's given one, which would
// Rust source line 437
// drop everything Zed set for the command, such as the proxy variables. PSEC
// Rust source line 438
// still replaces `TEMP`, `TMP` and `LOCALAPPDATA` with the sandbox's own.
// Rust source line 470
/// The spec's root table, which [`flatbuffers::root`] verifies before reading.
// Rust source line 504
/// Open `path` so that neither it nor any folder above it can be renamed or
// Rust source line 505
/// deleted while the handle is open, then check that it still names itself.
// Rust source line 548
/// The limit flags of the job containing this process, or `None` outside a job.
// Rust source line 590
// Junctions such as `C:\Documents and Settings` report as symlinks and
// Rust source line 591
// are skipped; their targets are granted directly.
// Rust source line 624
/// The `processmodel.dll` exports, which only exist on recent Windows builds.
// Rust source line 669
// Builds that predate the version query only implement 1.0.
// Rust source line 693
/// Whether this Windows build can deny access to paths (`fs_deny`).
// Rust source line 701
/// An open `HPROCESS_SECURITY_ENVIRONMENT`, closed on drop.
