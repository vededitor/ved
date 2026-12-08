# Grammar query configuration translation

Source: `crates/language_core/src/grammar.rs`, top800 entry **479**, pinned to Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. All 28 production functions and all 28 production comment tokens are mapped in `languagegrammar_translation.json`. Original comments remain verbatim in `source_comments.v` alongside the translated V implementation.

## Implemented behavior

Grammar IDs use a C11 sequentially consistent atomic fetch-add, matching the source's process-local counter. Native language handles retain an actual `sync.arc.Arc` allocation. Parseable handles can either retain a native language or retain a resolver context and call the resolver on the calling thread. This second mode represents the source's WebAssembly thread-local grammar resolution without making a native handle transferable between WebAssembly instances.

Grammar construction attempts the optional `(ERROR) @error` query, then initializes all query configuration as absent. The highlight map uses a shared read/write lock. Snapshot cloning, identity/content matching, capture-name lookup, and highlight-ID lookup are implemented. Query builders consume the previous `Grammar` owner and return the updated owner; they borrow the query source and language name. The all-query builder preserves the Rust order, contextual errors, and changes made to the mutable language configuration before a later query fails.

Capture validation computes the actual indices, reports unmatched names, suppresses the underscore and configured-prefix cases, and reports all missing required captures in declaration order. All ten configuration builders are present: highlights, runnable captures, outline, text objects, debugger objects, brackets, indentation, injections, overrides, and redaction. Their capture aliases, property precedence, unknown-capture diagnostics, and preservation of earlier valid configuration after missing required captures match the source.

Injection configuration rejects ambiguous legacy/new aliases, accepts either content spelling, processes language properties in source order, clears a language when a later property has no value, and treats either combined property as a presence flag. Override configuration handles inclusive suffixes and ignored private captures; clones configured overrides; validates opt-in server declarations; checks all referenced scope names before clearing the bracket inputs; and derives disabled bracket indices. Invalid opt-in servers retain the source's debug-panic behavior in debug builds and produce a diagnostic in production builds.

## Typed external adapters

| External dependency | V boundary | Required integration |
| --- | --- | --- |
| Tree-sitter language allocation | `Language`, `NativeLanguage`, `new_language` | Supply the native opaque ID and release callback. Explicit cloning retains the Arc. `placeholder_language` creates a deliberately non-native test/integration handle. |
| WebAssembly grammar resolution | `ParseableLanguage`, `from_resolver`, `ResolveFn` | Supply a thread-safe resolver context and a callback that returns a language valid on the current thread, or an error. |
| Tree-sitter query compilation | `Compiler`, `CompileFn`, `new_query`, `QueryDefinition` | The callback must compile the supplied query and language, return native ownership plus ordered capture names and per-pattern property settings, or return the original compilation error. The translation performs no substitute query parsing. |
| Absent query compiler | `missing_compiler` | Returns an explicit adapter-not-attached error. It does not fabricate a successful query. |
| Deterministic query fixtures | `fixture_query_compiler`, `CompilerContext.fixtures` | Explicitly injected fixture definitions support unit tests and the compileable example. Unknown source text fails. This adapter is not a Tree-sitter implementation. |
| Sibling language configuration | `LanguageConfig`, `LanguageConfigOverride`, `BracketPairConfig` | The fields read or changed by this source are typed directly. Unexamined override settings pass through a string map; a complete sibling-module integration can replace that payload while preserving the clone/override behavior. |
| Sibling highlight data/cache | `HighlightMap`, `HighlightsConfig.text_highlight_cache` | Captures map to numeric highlight IDs; map identity and entries support matching. The text-highlight cache starts empty, as in the source, and is not operated on by this file. |
| Logging and debug-panic integration | `Diagnostic`, `Severity` | Diagnostics retain the source message content and order for delivery to the host logger. Invalid server opt-ins panic in debug builds, as in the source. |

The native query release callback runs when its last owner is dropped. Borrowed query capture names and property arrays carry explicit apostrophe lifetimes tied to their query. The debugger configuration getter likewise returns a borrow tied to the grammar. Its private zero-or-one owned array represents the source's optional configuration and permits a direct, allocation-free borrowed element reference with the current V compiler.

Public configuration options are owned values. Callers inspecting them should borrow the grammar first, for example `config := (&grammar).highlights_config or { ... }`, rather than extracting an owned option payload and retaining the original owner. Tests explicitly exercise repeated borrowing and subsequent moves.

## Validation

The behavior suite covers 12 groups: native/shared lifetime and resolvers; atomic IDs and optional error queries; required and optional capture validation; highlight ordering and independent locked snapshots; outline replacement; bracket properties and indentation suffixes; text/debug objects; grouped runnables; injection alias/property behavior; ambiguity errors; override reference validation and bracket mutation; and the full ordered query pipeline with early/late errors.

Two imported compile-fail fixtures reject reuse after consuming a grammar and after moving a language into a parseable handle. The imported positive control combines explicit Arc cloning, a consuming query builder, immutable lookup, and locked highlight snapshots. The batch17 validator builds every production declaration with the unmodified current compiler and `-ownership -gc none -no-skip-unused -W`, then executes the behavior suite and positive fixture normally and with AddressSanitizer/UndefinedBehaviorSanitizer.
