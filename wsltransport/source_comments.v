module wsltransport

// Original production comments retained for the source audit.
/// Best-effort detection of the remote OS version for telemetry. Failures
/// result in `None` rather than failing the connection.
// Build extraction script with proper error handling
// We don't quote the value here as it seems excessive and may result in invalid envs for the
// proxy server. For example, `RUST_LOG='debug'` will result in a warning "invalid logging spec 'debug'', ignoring it"
// in the proxy server. Therefore, we pass the env vars as is.
/// `wslpath` is a executable available in WSL, it's a linux binary.
/// So it doesn't support Windows style paths.
/// Converts a WSL/POSIX path to a Windows path using `wslpath -w`.
///
/// For example, `/home/user/project` becomes `\\wsl.localhost\Ubuntu\home\user\project`
/// Creates a new `wsl.exe` command that runs the given program with the given arguments.
///
/// If `exec` is true, the command will be executed in the WSL environment without spawning a new shell.
