// SPDX-License-Identifier: Apache-2.0
module askpasscore

// Exact source comments, indexed to corresponding translated functions.
// Rust line 30
/// Path to the program used for askpass
// Rust line 31
///
// Rust line 32
/// On Unix and remote servers, this defaults to the current executable.
// Rust line 33
/// On Windows, this must be set to the CLI variant of zed via set_askpass_program(),
// Rust line 34
/// because SSH_ASKPASS must point to a directly executable binary. The CLI binary
// Rust line 35
/// handles the ZED_ASKPASS_SOCKET env var to communicate with Zed over a Unix socket
// Rust line 36
/// without needing a wrapper script.
// Rust line 125
/// This will create a new AskPassSession.
// Rust line 126
/// You must retain this session until the master process exits.
// Rust line 182
// This will run the askpass task forever, resolving as many authentication requests as needed.
// Rust line 183
// The caller is responsible for examining the result of their own commands and cancelling this
// Rust line 184
// future when this is no longer needed. Note that this can only be called once, but due to the
// Rust line 185
// drop order this takes an &mut, so you can `drop()` it after you're done with the master process.
// Rust line 186
//
// Rust line 187
// When `timeout` is provided, this resolves with `AskPassResult::Timedout` if no askpass prompt
// Rust line 188
// has been opened within that duration. This is intended for connection establishment (e.g.
// Rust line 189
// SSH), where "no prompt and no connection" indicates an unreachable host. Callers wrapping
// Rust line 190
// commands that may legitimately run for a long time without prompting (e.g. git) should pass
// Rust line 191
// `None` and rely on the command's own completion instead.
// Rust line 208
// Note: this await can only resolve after we are dropped.
// Rust line 219
/// This will return the password that was last set by the askpass script.
// Rust line 225
/// Returns the value to set as SSH_ASKPASS.
// Rust line 226
/// On Unix this is the path to the generated shell script.
// Rust line 227
/// On Windows this is the path to cli.exe directly — no script needed.
// Rust line 232
/// Path to a script suitable for git's `gpg.program`, routing GnuPG
// Rust line 233
/// passphrase prompts through Zed's askpass UI. `None` if unavailable.
// Rust line 241
/// Returns the socket path to set as ZED_ASKPASS_SOCKET.
// Rust line 242
///
// Rust line 243
/// On Windows, SSH_ASKPASS points directly to cli.exe. SSH passes only
// Rust line 244
/// the prompt string as argv[1] with no mechanism for extra arguments,
// Rust line 245
/// so the socket path is communicated via this environment variable instead.
// Rust line 246
/// cli.exe must check ZED_ASKPASS_SOCKET before clap parses args.
// Rust line 255
/// On Unix: path to the generated .sh askpass script (set as SSH_ASKPASS).
// Rust line 256
/// On Windows: path to cli.exe (set as SSH_ASKPASS directly — no script needed).
// Rust line 260
/// On Windows only: path to the Unix socket, passed as ZED_ASKPASS_SOCKET
// Rust line 261
/// so cli.exe can find it without --askpass argument parsing.
// Rust line 283
// Unix: SSH_ASKPASS = path to generated .sh script in temp dir.
// Rust line 284
// Windows: SSH_ASKPASS = path to cli.exe directly. No script is written.
// Rust line 292
// Create a gpg wrapper script that routes GnuPG passphrase prompts through
// Rust line 293
// the same socket (and thus through Zed's askpass UI). This only works on
// Rust line 294
// Unix where we control the pinentry via loopback mode. We compute the path
// Rust line 295
// before the socket task takes ownership of `temp_dir`, and write the file
// Rust line 296
// afterwards.
// Rust line 334
// note: we expect the caller to drop this task when it's done.
// Rust line 335
// We need to keep the stream open until the caller is done to avoid
// Rust line 336
// spurious errors from ssh.
// Rust line 349
// Unix only: write the shell script and mark it executable.
// Rust line 350
// On Windows cli.exe is invoked directly, so no script is needed.
// Rust line 364
// Write the gpg wrapper script (computed above) and mark it executable.
// Rust line 414
/// Runs Zed in netcat mode for use in askpass.
// Rust line 428
/// Runs Zed in askpass mode using prompts passed as arguments.
// Rust line 478
/// Generates the Unix shell askpass script.
// Rust line 479
/// Not used on Windows — cli.exe is invoked directly as SSH_ASKPASS.
// Rust line 537
// The wrapper only intervenes when git asks gpg to *sign* (e.g. `gpg -bsau
// Rust line 538
// <key>`); other invocations like `--verify` run unchanged. Signing runs in
// Rust line 539
// three stages, most silent first, so every pinentry configuration works
// Rust line 540
// without Zed getting in the way:
// Rust line 541
//   1. `--pinentry-mode error`: succeeds only via gpg-agent's passphrase
// Rust line 542
//      cache or an unprotected key; guaranteed to never prompt anywhere.
// Rust line 543
//   2. Default pinentry mode: lets the configured pinentry run. GUI
// Rust line 544
//      pinentries (e.g. pinentry-mac reading the macOS Keychain) need no
// Rust line 545
//      TTY and can sign silently or show their native dialog, exactly like
// Rust line 546
//      terminal git; TTY pinentries fail fast ("Inappropriate ioctl for
// Rust line 547
//      device") because git spawns gpg without a TTY.
// Rust line 548
//   3. Loopback mode with the passphrase from Zed's askpass modal (fd 3),
// Rust line 549
//      for setups where gpg cannot prompt at all.
// Rust line 550
//      (e.g. when gpg agent's `pinentry-program` is not configured)
// Rust line 551
//
// Rust line 552
// git streams the payload on stdin (readable once) and reads the signature
// Rust line 553
// from stdout, so we buffer stdin to replay it into each attempt and buffer
// Rust line 554
// each attempt's output, forwarding it only if it succeeds. The
// Rust line 555
// passphrase goes to fd 3 via a pipe.
// Rust line 612
/// Finds the real `gpg` (or `gpg2`) executable on `PATH`.
