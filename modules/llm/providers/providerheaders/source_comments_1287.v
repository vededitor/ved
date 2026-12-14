module providerheaders

// Source comments: crates/language_models/src/provider.rs @ 1ee5d079e0c70319134f3579db345be210b808bb
// L30: Validate the user-supplied custom-headers map once at settings load time,
// L31: dropping reserved or malformed entries (each with a `log::warn!`) and
// L32: returning a typed `CustomHeaders` ready to be appended to outgoing requests.
