# Remote transport ownership translation

Rank 501 translates all twelve production functions in `remote/transport.rs` and
preserves all 28 production comments. Inline Rust tests are excluded from the
production mapping.

The parser functions retain final-line platform/shell detection, supported
architectures, Linux/macOS/Windows version handling, localized Windows version
scanning and exact home-directory framing. Linux version parsing reuses the
already translated `utilcore` implementation.

The stdio task consumes its child owner. It buffers partial headers and frames,
reassembles stderr lines, distinguishes structured and raw logs, applies the remote
prefix and Rust-compatible lossy UTF-8 replacement to raw stderr, sends connection
activity, stops when the first stream task finishes and awaits process status even
after a stream error. The child release hook runs when the owning task leaves
scope. Native exit codes and signal/default fallbacks are represented explicitly.

Remote-server builds preserve copy-path precedence, opt-out/disabled settings,
musl flags, native/Zig/xwin selection, prerequisite checks, command failure
propagation, target paths, compression and Windows archive member renaming.
`BuildHost` supplies environment lookup, command execution, filesystem operations
and status callbacks. Source diagnostics use V's global log facade, preserving
shell fallback errors, build-option warnings and progress info messages. `StdioHost` supplies asynchronous readiness, the sibling
protocol's frame codec, channels, logging and child status. These typed boundaries
do not execute remote commands or connect a native process until implemented by
the embedding application. The scheduler may run the consuming stdio task using
its existing executor.
