module installclibinary

// Source comments: crates/install_cli/src/install_cli_binary.rs @ 1ee5d079e0c70319134f3579db345be210b808bb
// L15: Installs the Zed CLI tool to the system PATH.
// L22: Attempts to install the CLI symlink. Returns the installed path on success,
// L23: or `None` if the user dismissed the macOS administrator authentication
// L24: prompt. Returns an error if the install could not be completed, most
// L25: commonly because the user is not an admin.
// L31: Don't re-create symlink if it points to the same CLI binary.
// L36: If the symlink is not there or is outdated, first try replacing it
// L37: without escalating.
// L47: The symlink could not be created without escalating, so use osascript
// L48: with admin privileges to create it.
// L69: osascript reports "User canceled." (error -128) when the administrator
// L70: prompt is dismissed. Treat that as a cancellation rather than a failure
// L71: so we don't show an error the user already chose to avoid.
// L77: The privileged write failed, most commonly because the user is not an
// L78: admin.
// L98: The user dismissed the administrator prompt; nothing to do.
