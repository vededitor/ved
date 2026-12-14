# Bedrock model capability catalog

The port implements every production function in the pinned `crates/bedrock/src/capability_catalog.rs`: validated JSON parsing and lossless provider cache, inference-profile/ARN normalization, deterministic model/profile preference, regional routing, per-vendor reasoning controls, streaming tool restrictions and cache-point detection.

Sorted owned entries preserve Rust `BTreeMap` iteration order. String/profile slices have explicit borrowed lifetimes tied to the input, and capability references borrow the catalog. Generated request models own their names, identifiers and effort lists. The small `models.rs` types are typed sibling placeholders with the original enum/default semantics; no HTTP service is required by this source. Unknown JSON fields remain in the raw Bedrock provider cache, and malformed models are skipped while an entirely unusable catalog returns an error.

Behavior tests cover ARN handling, invalid limits/cache contents, profile preference, global versus geographic routing including GovCloud, reasoning defaults, forced budget thinking, unknown-model fallback and streaming tool exclusions. Ownership controls exercise moved catalogs and retained string borrows.
