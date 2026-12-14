# Lint registration and diagnostics

The port retains all production functions in `tooling/lints/src/lib.rs`, including
constructor resolution, literal scanning, diagnostic severity and replacement
text, and the nesting-aware await visitor. The source's Rust-only UI test module
is excluded; V behavior tests exercise the translated rules.

`Context` is an owned snapshot of rustc HIR, resolved types/definitions and source
text. Native rustc/dylint must populate the snapshot and publish the returned
diagnostics. Expression IDs are valid only in their owning context. Algorithms
borrow `&Context`; returned diagnostics and literal tokens own independent text.
No raw pointers or reference-count simulations stand in for retained ownership.

`register_lints` records all seven registrations and the initialized configuration
state. Five passes are external sibling implementations, explicitly marked by
`LintRegistration.external`; this module implements the two local passes. A host
must connect the registration model to dylint's native ABI and configuration API.

The await visitor uses the ordered `children` list when populated. Otherwise it
follows the named call, receiver, argument and closure body fields. Blocks and
other expressions without dedicated operand fields need explicit children.

The raw token scanner preserves the original literal syntax, including raw hash
delimiters, byte-string prefixes and escaped quotes. If no token is available,
the suggestion formats the decoded text using Rust debug escapes. The local
Unicode 18 escape table comes from the repository's generated Rust 1.100 table
in `gpuiprofiler/debug_unicode.v`.
