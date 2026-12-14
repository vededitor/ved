# Cargo workspace loader

Translates the production portion of `tooling/xtask/src/workspace.rs` from the pinned Zed revision, rank 806. The one production function retains Cargo command execution and the exact `failed to load cargo metadata` error context. The upstream `#[cfg(test)]` block checks the Rust workspace's dependency graph and is excluded from the production inventory.

`Metadata` owns the entire Cargo JSON document, including fields unknown to this port. `MetadataCommand` provides the typed missing `cargo_metadata` boundary; the default reports that it is unavailable. An installed executor returns the owned document. This module does not claim to decode Cargo's external Metadata model or to run Cargo without that adapter.

`load_workspace_with` transfers the command, `into_json` consumes metadata, and `document` declares an immutable borrow tied to the metadata lifetime. Behavior checks cover success, error context, and the missing adapter. The imported ownership fixture rejects double consumption, with a positive repeated-borrow-then-move control. Current upstream V can heap-promote a returned reference to a non-Drop aggregate, so this module does not claim borrow-escape rejection for that compiler behavior. All checks use the current unmodified upstream V compiler with `-ownership`.
