# GPUI crate publication registry — rank 821

The selected Rust source's seven production functions are implemented in V. `RegistryClient` is the typed, fallible boundary for the sibling crates.io HTTP client. A missing crate is represented by `CrateLookup.found == false`; authentication, permission, and transport errors remain errors. `PublishPlanEntry.target_name` is the resolved name supplied by the sibling publish-plan repository mapping.

The translation retains team ownership lookup, required individual and team owners, prefixed-name fallback, normalized-name collision detection, exact trusted-publisher matching, and the ordered owner/workflow/trusted-only updates. Owner invitations are not treated as accepted ownership. These functions perform no network operation without an installed client implementation.

Rust borrowed clients, names, plans and update arrays are V reference or mutable parameters. Owned names, target records, checked states and result arrays move by value; independent retained fields are cloned. Production code requires `-ownership`. The test client is confined to the behavior test file. No UI dependency is introduced.
