# Bash language adapter boundaries

All ten production functions of rank 935 are translated. The source's inline Bash
indentation tests concern the sibling grammar and are excluded by the ranking
policy; there are no original production comments to preserve.

The two task templates retain the selected-text and file variables. Node binary
lookup, user-installed detection, version-based installation decisions, npm latest
version lookup, latest-package installation and configuration defaults execute in
V in the source order. Installation deliberately ignores the supplied latest
version, matching the source's `npm_install_latest_packages` call.

`Host` is a typed boundary for NodeRuntime, LSP delegate environment/path lookup,
filesystem existence, npm and the language-server settings service. `MissingHost`
returns explicit errors or panics for nonfallible absent contracts. It never
manufactures successful installation or a usable server binary. Settings are
owned JSON wire values; the absent default is JSON null.

The adapter owns `arc.Arc[NodeRuntime]`; task construction clones that shared owner
and copies the borrowed version/path as Rust's escaping async closures do. Task
`run` consumes the task. Native scheduling can await the typed host operations;
this module's continuations preserve operation order and error propagation.
NodeRuntime's destructor releases its external resource through a typed callback.

Focused tests exercise every decision branch, cache and binary failures, install
failure propagation, environment/arguments and configured/default settings.
Imported controls exercise a retained shared Node owner and reject a moved binary.
