module replkernels

// Original production comments from crates/repl/src/kernels/mod.rs.
// Build a POSIX shell script that attempts to find and exec the best Python binary to run with the given arguments.
/// Build a POSIX shell script that outputs the best Python binary.
/// Display label for the environment type: "venv", "Conda", "Pyenv", etc.
// For remote projects, we assume python is available assuming toolchain is reported.
// We can skip the `ipykernel` check or run it remotely.
// For MVP, lets trust the toolchain existence or do the check if it's cheap.
// `new_smol_command` runs locally. We need to run remotely if `is_remote`.
