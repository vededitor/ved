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

The raw token scanner follows Rust byte offsets, including raw hash delimiters,
byte-string prefixes and escaped quotes. A Rust-compatible string escaper supplies the
fallback for source-less string literals, including braces around Unicode escape
code points and the Rust null escape and the scanner preserves exact original syntax when present.
