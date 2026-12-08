# Devcontainer API ownership translation

This module translates rank 518, `crates/dev_container/src/devcontainer_api.rs`,
at Rust revision `1ee5d079e0c70319134f3579db345be210b808bb`.

Configuration discovery preserves the first visible directory worktree, the two
primary locations, one level of named configurations, and primary-first sorting.
Container creation checks the selected Docker/Podman executable before checking
the optional project configuration. Duplicate-container errors remain distinct;
other spawn failures become creation failures. Configuration names override the
remote-workspace basename, with the container identifier as the final fallback.

Template application preserves token/manifest error categories, the first OCI
layer, timestamped extraction, ignored walk failures, relative-path checking,
option substitution, feature replacement, and ordered worktree writes. Returned
paths are actual `sync.arc.Arc` owners. Owned context, environment, and config
arguments move into startup; temporary inspection and external calls borrow.

`ContainerHost` and `TemplateHost` define missing command, manifest, OCI,
filesystem and worktree functions. Their unavailable implementations fail
explicitly. `SettingsJsonEdit` is the missing settings module's JSONC edit
operation: it receives the original text and complete replacement feature JSON,
so an embedding editor preserves comments and its indentation convention. Native
async scheduling runs these operations through the embedding host; these module
tests exercise deterministic implementations of those contracts.
