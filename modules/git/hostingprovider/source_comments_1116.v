module hostingprovider

// Source-comment reference for rank 1116.
// Upstream: crates/git/src/hosting_provider.rs
// Revision: 1ee5d079e0c70319134f3579db345be210b808bb
// Original prose retained as V comments for review. Rust examples, if present,
// are references, not executable V; implementation adaptations are in the port.

// L62: URL-escaped path using unescaped `/` as the directory separator.
// L77: A Git hosting provider.
// L80: Returns the name of the provider.
// L83: Returns the base URL of the provider.
// L86: Returns a permalink to a Git commit on this hosting provider.
// L93: Returns a permalink to a file and/or selection on this hosting provider.
// L96: Returns a URL to create a pull request on this hosting provider.
// L105: Returns whether this provider supports avatars.
// L108: Returns a URL fragment to the given line selection.
// L122: Returns a formatted line number to be placed in a permalink URL.
// L125: Returns a formatted range of line numbers to be placed in a permalink URL.
// L167: Returns the global [`GitHostingProviderRegistry`].
// L173: Returns the global [`GitHostingProviderRegistry`], if one is set.
// L179: Returns the global [`GitHostingProviderRegistry`].
// L180:
// L181: Inserts a default [`GitHostingProviderRegistry`] if one does not yet exist.
// L188: Sets the global [`GitHostingProviderRegistry`].
// L193: Returns a new [`GitHostingProviderRegistry`].
// L203: Returns the list of all [`GitHostingProvider`]s in the registry.
// L225: Adds the provided [`GitHostingProvider`] to the registry.
