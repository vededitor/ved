// SPDX-License-Identifier: GPL-3.0-or-later
// Original production documentation and rationale from crates/language_model/src/api_key.rs.
// V implementations and adapter contracts preserve the referenced behavior.
module apikeystate

// Original source line 14
/// Manages a single API key for a language model provider. API keys either come from environment

// Original source line 15
/// variables or the system keychain.

// Original source line 16
///

// Original source line 17
/// Keys from the system keychain are associated with a provider URL, and this ensures that they are

// Original source line 18
/// only used with that URL.

// Original source line 103
/// Get the stored API key, verifying that it is associated with the URL. Returns `None` if

// Original source line 104
/// there is no key or for URL mismatches, and the mismatch case is logged.

// Original source line 105
///

// Original source line 106
/// To avoid URL mismatches, expects that `load_if_needed` or `handle_url_change` has been

// Original source line 107
/// called with this URL.

// Original source line 124
// bug case because load_if_needed should be called whenever the url may have changed

// Original source line 134
/// Set or delete the API key in the system keychain.

// Original source line 182
/// Reloads the API key if the current API key is associated with a different URL.

// Original source line 183
///

// Original source line 184
/// Note that it is not efficient to use this or `load_if_needed` with multiple URLs

// Original source line 185
/// interchangeably - URL change should correspond to some user initiated change.

// Original source line 195
// loading will continue even though this result task is dropped

// Original source line 217
/// If needed, loads the API key associated with the given URL from the system keychain. When a

// Original source line 218
/// non-empty environment variable is provided, it will be used instead. If called when an API

// Original source line 219
/// key was already loaded for a different URL, that key will be cleared before loading.

// Original source line 220
///

// Original source line 221
/// Dropping the returned Task does not cancel key loading.
