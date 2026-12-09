// SPDX-License-Identifier: GPL-3.0-or-later
module collabcli

// Original production comment tokens retained for source auditing.
// Rust source line 149
// todo(windows):
// Rust source line 150
// `ctrl_close` does not work well, because tokio's signal handler always returns soon,
// Rust source line 151
// but system terminates the application soon after returning CTRL+CLOSE handler.
// Rust source line 152
// So we should implement blocking handler to treat CTRL+CLOSE signal.
