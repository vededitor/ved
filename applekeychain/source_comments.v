// Original logic and API comments retained with exact source provenance.
// V-specific ownership and boundary explanations are next to the implementation.
module applekeychain

// SAFETY: Reading immutable constants exported by the Security framework.
// SAFETY: Both dictionaries map Security attribute keys to CF values.
/// Atomically adds a Keychain item unless one with this server and account exists.
///
/// Returns `false` if the item exists, leaving its secret unchanged. Items for the
/// same server under a different account are not conflicts.
// SAFETY: Reading immutable constants exported by the Security framework.
// SAFETY: The dictionary maps Security attribute keys to CF values, and a
// null result pointer asks Security not to return the new item.
/// Reads credentials by server, returning `None` when no item exists.
// SAFETY: Reading immutable constants exported by Core Foundation and Security.
// SAFETY: The query maps Security attribute keys to CF values, and `result`
// is a valid out-pointer.
// SAFETY: SecItemCopyMatching follows the Create rule, so we own this reference.
// SAFETY: Security returns CFType keys and values; each value is downcast below.
// SAFETY: Reading immutable constants exported by the Security framework.
// SAFETY: Reading immutable constants exported by the Security framework.
// SAFETY: The query maps Security attribute keys to CF values.
