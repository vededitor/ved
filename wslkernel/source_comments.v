module wslkernel

// Find a set of open ports. This creates a listener with port set to 0. The listener will be closed at the end when it goes out of scope.
// There's a race condition between closing the ports and usage by a kernel, but it's inherent to the Jupyter protocol.
// For WSL2, we need to get the WSL VM's IP address to connect to it
// because WSL2 runs in a lightweight VM with its own network namespace.
// The kernel will bind to 127.0.0.1 inside WSL, and we connect to localhost.
// WSL2 localhost forwarding handles the rest.
// Use 127.0.0.1 and rely on WSL 2 localhost forwarding.
// This avoids issues where the VM IP is unreachable or binding fails on Windows.
// Convert connection_path to WSL path
// yeah we can't assume this is available on WSL.
// running `wsl -d <distro> wslpath -u <windows_path>`
// On Windows, passing paths with backslashes to wsl.exe can sometimes cause
// escaping issues or be misinterpreted. Converting to forward slashes is safer
// and often accepted by wslpath.
// Construct the kernel command
// The kernel spec argv might have absolute paths valid INSIDE WSL.
// We need to run inside WSL.
// `wsl -d <distro> --exec <argv0> <argv1> ...`
// But we need to replace {connection_file} with wsl_connection_path.
// If path starts with /, assume it is already a WSL path (e.g. /home/user)
// If we couldn't convert the working directory or it's a temp directory,
// and the kernel spec uses a relative path (like .venv/bin/python),
// we need to handle this better. For now, let's use the converted path
// if available, otherwise we'll rely on WSL's default home directory.
// Set CWD for the host process to a safe location to avoid "Directory name is invalid"
// if the project root is a path not supported by Windows CWD (e.g. UNC path for some tools).
// Build the command to run inside WSL
// We use bash -lc to run in a login shell for proper environment setup
// Give the kernel a moment to start and bind to ports.
// WSL kernel startup can be slow, I am not sure if this is because of my testing environment
// or inherent to WSL. We can improve this later with better readiness checks.
// wsl output is often UTF-16LE, but -l -q might be simpler or just ASCII compatible if not using weird charsets.
// However, on Windows, wsl often outputs UTF-16LE.
// We can try to detect or use from_utf16 if valid, or just use String::from_utf8_lossy and see.
// Actually, `smol::process` on Windows might receive bytes that are UTF-16LE if wsl writes that.
// But typically terminal output for wsl is UTF-16.
// Let's try to parse as UTF-16LE if it looks like it (BOM or just 00 bytes).
// likely UTF-16LE
// Use local permissive struct instead of strict KernelSpecsResponse from jupyter-protocol
