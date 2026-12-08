module remotetransport

// Original production documentation retained with the translated APIs.

// Rust source line 23.
/// Parses the output of `uname -sm` to determine the remote platform.

// Rust source line 24.
/// Takes the last line to skip possible shell initialization output.

// Rust source line 58.
/// The command (program + args) used to read a remote host's OS version, given

// Rust source line 59.
/// its detected OS.

// Rust source line 60.
///

// Rust source line 61.
/// The output is parsed by [`parse_os_version`].

// Rust source line 72.
/// Parses the output of [`os_version_command`] into a human-readable version

// Rust source line 73.
/// string, matching the conventions used by `client::telemetry::os_version`.

// Rust source line 74.
///

// Rust source line 75.
/// For Linux this is `"{ID} {VERSION_ID}"` (e.g. `"ubuntu 24.04"`); for macOS it

// Rust source line 76.
/// is the product version (e.g. `"15.6.1"`); for Windows it is the

// Rust source line 77.
/// `major.minor.build` version (e.g. `"10.0.19045"`). Returns `None` if nothing

// Rust source line 78.
/// usable could be parsed.

// Rust source line 98.
/// Extracts a `major.minor.build` version from the output of `cmd.exe /c ver`,

// Rust source line 99.
/// e.g. `"Microsoft Windows [Version 10.0.19045.5011]"` -> `"10.0.19045"`.

// Rust source line 100.
///

// Rust source line 101.
/// Scans for the first dotted run of integers (rather than relying on the

// Rust source line 102.
/// surrounding, potentially localized, text) and drops the trailing revision so

// Rust source line 103.
/// the format matches `client::telemetry::os_version` on Windows.

// Rust source line 115.
/// Parses the output of `echo $SHELL` to determine the remote shell.

// Rust source line 116.
/// Takes the last line to skip possible shell initialization output.
