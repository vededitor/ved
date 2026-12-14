module modelcatalogcache

// Source-comment reference for rank 1072.
// Upstream: crates/language_models/src/provider/model_catalog_cache.rs
// Revision: 1ee5d079e0c70319134f3579db345be210b808bb
// Original prose retained as V comments for review. Rust examples, if present,
// are references, not executable V; implementation adaptations are in the port.

// L1: Fetches public model catalogs and keeps a copy of each on disk, so that a
// L2: provider has its models before the network answers.
// L40: Catalogs are public; completion credentials and custom headers must not be sent here.
// L85: The catalog stored at `path`, and whether it is recent enough to use
// L86: without fetching it again.
// L195: A valid JSON prefix must not hide an oversized response.
