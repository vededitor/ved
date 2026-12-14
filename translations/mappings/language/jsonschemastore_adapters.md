# JSON schema store adapters

Source: `crates/json_schema_store/src/json_schema_store.rs` at
`1ee5d079e0c70319134f3579db345be210b808bb`, rank 551.

All sixteen production functions, production comments, URI constants and
branches are translated. The pinned `tsconfig.json` and `package.json` assets
are included byte for byte and embedded in the V module. JSON construction and
serialization reuse the existing `settingsjson.JsonValue` implementation.

## Ownership and scheduling

The app owns one `SchemaCaches` aggregate. Exclusive mutable V borrows represent
the Rust cache write guards; the native host must resume cache operations on the
app executor. Static schema generation stays lazy and action schemas have a
separate cache. `SchemaRequest` is an owned continuation: an immediately resolved
or failed request retains its result, while a dynamic request retains the LSP
entity using `arc.Arc` until `resolve` finishes generation and cache insertion.
Its URI accessor has an explicit apostrophe lifetime.

`SchemaStore` retains only `arc.Weak[LspStore]` observers. Invalidations preserve
the original URI selection, return early for an empty invalidation set, notify
live stores, and prune expired weak handles. LSP registries, adapters and delegate
entities use `arc.Arc`; each delegate keeps its store alive.

The request-completion and notification methods forward to ordinary owning
helpers, so the pinned compiler emits cleanup for consumed continuations and
temporary weak upgrades. Completed requests and notifications therefore release
their temporary entity owners, allowing the observer list to prune a store after
its last caller owner is dropped. The external LSP fixture explicitly releases
the adapter and delegate it consumes.

## External interfaces

`Runtime` is the typed boundary for existing GPUI registration/notification,
language adapter initialization, settings/task/snippet/keymap/DAP generation,
theme/font/action discovery and feature-flag schemas. These are external calls
from the selected source; their native implementations are not invented here.
The host routes newly observed LSP stores and extension/DAP events to the public
observer methods, and resolves the owned request continuation when native work
can run. The `debug_assertions` value mirrors the host build configuration.

The local implementation retains settings versus project settings parameters,
installed/available adapter search, first-local-worktree delegate selection,
unknown-LSP errors, permissive missing-LSP schemas, action normalization,
schema metadata/definitions merge precedence, optional false action schemas,
JSONC generation, development-only inspector schemas and all file associations.
The `$defs` feature-flag replacement and path handling run in this module.

## Validation

Behavior groups cover caches, invalidation and notifications, embedded assets,
LSP kinds/loading/errors, project parameter restrictions, file associations,
schema merge precedence, unsupported requests and release-mode inspector
behavior. Ownership fixtures cover consumed request owners, escaping URI
borrows, and a positive shared-registry/borrow control. Results are recorded by
the batch gate; this document alone does not claim compiler or sanitizer success.

Lifetime regressions check entity owner counts after generation, cache hits and
errors, including an LSP delegate path, and verify that a notified store's weak
identity expires and is pruned after its final owner is released.
