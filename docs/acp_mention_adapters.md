# ACP mention translation

Rank 192, `crates/acp_thread/src/mention.rs`, is translated in `acpmention`.
All 28 production functions and all 47 source comments are represented.
The port covers every mention variant, strict URI parsing, hyperlink and literal
fallback paths, percent decoding, Windows path normalization, labels, icons,
tooltips, borrowed Markdown links, URL formatting and serde-compatible JSON.

`MentionUri` owns each active payload. Its discriminator plus owned fields
replace the Rust enum; `IClone` provides an independent explicit clone. It is
an explicit `Drop` owner: its destructor releases all seven owned string
fields exactly once. This destructor is necessary because a custom V `Drop`
replaces automatic field destruction, and the current compiler uses this real
owner boundary to enforce returned-reference lifetimes.
`as_link['a]` and `abs_path['a]` return checked borrows of their mention owner.
Strings returned by parsing, labeling, and serialization are independently owned.
The `Cow<str>` helper returns an owned string; comparing it to the input retains
the source's distinction between a changed spelling and a literal fallback.

`IconHost` exposes file/folder lookup and icon paths. The default lookup has no
custom icon, so the original standard-icon fallback applies. `PathHost` exposes
the project path-suffix function used for disambiguation. Native UI services
can replace these callbacks without changing mention logic.

The JSON encoder preserves externally tagged variant names and opaque legacy
rule ids. Missing old rule ids receive the original nil UUID shape; diagnostics
defaults and omitted selection fields follow the Rust serde attributes.

The V URL standard library treats empty-authority `file:///` and `zed:///`
paths differently from Rust's URL crate. The adapter removes exactly the two
authority slashes before mention interpretation. Standard path escapes retain
their URL meaning; bare hyperlink decoding deliberately keeps `%2F` and `%5C`
encoded so normalization cannot introduce path traversal separators.

Production compilation uses `-ownership -W -gc none -no-skip-unused -shared`.
The current upstream compiler emitted duplicate cleanup for nested early-return
branches containing owned locals. The file-URI, Zed-URI and Windows normalization paths
use a single result owner through those branches; no compiler source was changed.
Behavior and sanitizer outcomes are recorded in `acp_mention_validation.json`.
