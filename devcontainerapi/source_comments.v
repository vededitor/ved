module devcontainerapi

// Original production documentation retained with the translated APIs.

// Rust source line 26.
/// Represents a discovered devcontainer configuration

// Rust source line 29.
/// Display name for the configuration (subfolder name or "default")

// Rust source line 31.
/// Relative path to the devcontainer.json file from the project root

// Rust source line 84.
/// Multiple existing containers match this project's identifying labels

// Rust source line 85.
/// (`devcontainer.local_folder` + `devcontainer.config_file`). The spec

// Rust source line 86.
/// expects those labels to be unique per project, so Zed can't choose

// Rust source line 87.
/// which one to connect to. The user must remove the duplicate(s).

// Rust source line 147.
/// Finds all available devcontainer configurations in the project.

// Rust source line 148.
///

// Rust source line 149.
/// See [`find_configs_in_snapshot`] for the locations that are scanned.

// Rust source line 166.
/// Scans a worktree snapshot for devcontainer configurations.

// Rust source line 167.
///

// Rust source line 168.
/// Scans for configurations in these locations:

// Rust source line 169.
/// 1. `.devcontainer/devcontainer.json` (the default location)

// Rust source line 170.
/// 2. `.devcontainer.json` in the project root

// Rust source line 171.
/// 3. `.devcontainer/<subfolder>/devcontainer.json` (named configurations)

// Rust source line 172.
///

// Rust source line 173.
/// All found configurations are returned so the user can pick between them.
