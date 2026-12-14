// Original production comments from crates/language_core/src/grammar.rs.
module languagegrammar

// Rust source line 29
// /// A handle that can produce a parseable [`tree_sitter::Language`] on the

// Rust source line 30
// /// current thread.

// Rust source line 31
// ///

// Rust source line 32
// /// On native targets a language is process-global, so the handle simply

// Rust source line 33
// /// stores it. On WebAssembly, a dynamically linked grammar's functions live

// Rust source line 34
// /// in the function table of the wasm instance that linked it, and every

// Rust source line 35
// /// thread is a separate instance — so a parseable language is only valid on

// Rust source line 36
// /// the thread that produced it, and [`tree_sitter::Language`] is `!Send`

// Rust source line 37
// /// there. The handle instead stores a thread-safe resolver that links or

// Rust source line 38
// /// looks up a copy of the grammar for whichever thread asks.

// Rust source line 48
// /// A parseable language valid on the calling thread.

// Rust source line 198
// /// `@run` — marks the node that identifies the runnable (e.g. the test

// Rust source line 199
// /// function name, the subtest string literal).

// Rust source line 201
// /// `@run_item` — marks one candidate runnable inside a larger grammar

// Rust source line 202
// /// match. Used by the per-match dispatch pipeline so a single tree-sitter

// Rust source line 203
// /// match can produce multiple runnables (e.g. Go table-test rows).

// Rust source line 205
// /// Any other named capture, exposed by name to language resolvers and used

// Rust source line 206
// /// to populate `RunnableRange::extra_captures`.

// Rust source line 212
// /// A mapping from capture index to capture kind

// Rust source line 214
// /// `true` if the query uses `@run_item`, the marker for matches that

// Rust source line 215
// /// emit multiple runnables.

// Rust source line 348
// /// A parseable [`tree_sitter::Language`] valid on the calling thread.

// Rust source line 349
// ///

// Rust source line 350
// /// See [`ParseableLanguage`] for why this is a resolution rather than a

// Rust source line 351
// /// field access on WebAssembly.

// Rust source line 387
// /// Load all queries from `LanguageQueries` into this grammar, mutating the

// Rust source line 388
// /// associated `LanguageConfig` (the override query clears

// Rust source line 389
// /// `brackets.disabled_scopes_by_bracket_ix`).

