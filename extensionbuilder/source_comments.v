module extensionbuilder

/// Currently, we compile with Rust's `wasm32-wasip2` target, which works with WASI `preview2` and the component model.
/// Compiling Tree-sitter parsers from C to WebAssembly requires a compiler,
/// a WASI sysroot, and compiler runtime libraries, provided by `wasi-sdk`.
// WASI builds do not work with sccache and just stuck, so disable it.
// The wasm32-wasip2 target normalizes `-` in package names to `_` in the resulting `.wasm` file.
// Skip recompiling if the WASM object is already newer than the source files
// An explicit maximum lets a browser loader make this imported memory
// shared by changing only its flags, without altering its limits.
// Write the response to a temporary file
// Shell out to tar to extract the archive
// Clean up the temporary tar.gz file
// This was adapted from:
// https://github.com/bytecodealliance/wasm-tools/blob/e8809bb17fcf69aa8c85cd5e6db7cff5cf36b1de/src/bin/wasm-tools/strip.rs
// Default strip everything but:
// * the `name` section
// * any `component-type` sections
// * the `dylink.0` section
// * our custom version section
// Track nesting depth, so that we don't mess with inner producer sections:
/// Returns `true` if the target exists and its last modified time is greater than that
/// of each dependency which exists (i.e., dependency paths which do not exist are ignored).
///
/// # Errors
///
/// Returns `Err` if any of the underlying file I/O operations fail.
