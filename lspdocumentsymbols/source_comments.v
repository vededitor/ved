module lspdocumentsymbols

// Original Rust production comments, with exact source-line attribution.
// Rust line 93
/// Returns a task that resolves to the document symbol outline items for
// Rust line 94
/// the given buffer.
// Rust line 95
///
// Rust line 96
/// Caches results per buffer version so repeated calls for the same version
// Rust line 97
/// return immediately. Deduplicates concurrent in-flight requests.
// Rust line 98
///
// Rust line 99
/// The returned items contain text and ranges but no syntax highlights.
// Rust line 100
/// Callers (e.g. the editor) are responsible for applying highlights
// Rust line 101
/// via the buffer's tree-sitter data and the active theme.
// Rust line 374
/// Tries to build an enriched label by including buffer text from the symbol
// Rust line 375
/// range start to the selection range end (e.g., "struct Foo" instead of just "Foo").
// Rust line 376
/// Only uses same-line prefix to avoid pulling in attributes/decorators.
