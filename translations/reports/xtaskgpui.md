# GPUI release task

Translated rank 707, `tooling/xtask/src/tasks/gpui.rs`, at
`1ee5d079e0c70319134f3579db345be210b808bb`.

The port includes plan/why command dispatch, registry configuration, runtime error
context, validation and update/recheck ordering, dependency-path output, the legacy
publish sequence, all eleven dependency mappings, skip-to matching by package or
crate name, Cargo package/workspace/profile updates, workspace/git guards, dry-run
confirmation followed by real publishing, and child spawn/wait error contexts.

Owned Rust CLI arguments, command values, process handles and documents are V
owning values. Read-only data and services are borrowed with `&`; state changes
use `mut`. The retained source comments and every production function are listed
in the translation inventory. Inline Rust tests are excluded and their important
behaviors are covered by V tests.

`Host` is the explicit typed boundary for sibling crate graph, release planning,
validation, registry/client/runtime, console, filesystem and process services.
No network or publishing operation runs during tests. A TOML text adapter uses
V's parser for validation and edits ordinary Cargo tables, inline dependency
tables and package profile entries while retaining unrelated comments. Exotic
dotted/inline table layouts remain an explicit `toml_edit` adapter placeholder;
that missing external-library integration is reported as an error, not silently
rewritten or discarded.

Tests cover package/dependency/profile updates and comment retention, dry-run
confirmation ordering, registry update/recheck, dev-edge exclusion, missing skip
targets and failed child status. Fixtures verify borrowed input reuse and rejection
of reusing consumed CLI argument values.
