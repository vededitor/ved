// SPDX-License-Identifier: GPL-3.0-or-later
module utilshellenv

// Source comment inventory retained alongside the translated implementation.

// Rust source line 29:
/// Capture all environment variables from the login shell in the given directory.

// Rust source line 41:
/// Try to parse the environment output before checking the exit status.

// Rust source line 42:
/// The user's shell rc files may contain commands that fail (e.g. editor

// Rust source line 43:
/// integrations that call posix_spawnp outside a real PTY), causing a

// Rust source line 44:
/// non-zero exit status even though `zed --printenv` ran successfully and

// Rust source line 45:
/// produced valid output on its separate fd.

// Rust source line 94:
// For csh/tcsh, login shell requires passing `-` as 0th argument (instead of `-l`)

// Rust source line 98:
// in fish, asdf, direnv attach to the `fish_prompt` event

// Rust source line 108:
// Nushell does not allow non-interactive login shells.

// Rust source line 109:
// Instead of doing "-l -i -c '<command>'"

// Rust source line 110:
// use "-l -e '<command>; exit'" instead

// Rust source line 115:
// Prefix with "./" if the path starts with "-" to prevent cd from interpreting it as a flag

// Rust source line 126:
// cd into the directory, triggering directory specific side-effects (asdf, direnv, etc)

// Rust source line 167:
// In some shells, file descriptors greater than 2 cannot be used in interactive mode,

// Rust source line 168:
// so file descriptor 0 (stdin) is used instead. This impacts zsh, old bash; perhaps others.

// Rust source line 169:
// See: https://github.com/zed-industries/zed/pull/32136#issuecomment-2999645482

// Rust source line 175:
// `[1=0]`

// Rust source line 177:
// xonsh doesn't support redirecting to stdin, and control sequences are printed to

// Rust source line 178:
// stdout on startup

// Rust source line 181:
// `>&0`

// Rust source line 224:
// Prefix with "./" if the path starts with "-" to prevent cd from interpreting it as a flag
