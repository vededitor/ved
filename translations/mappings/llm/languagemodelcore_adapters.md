# Language model core translation

The complete production section of rank 296, `crates/language_model_core/src/language_model_core.rs`, is translated in `languagemodelcore` at pinned Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. Inline Rust tests are excluded; every production function and comment is mapped in `languagemodelcore_translation.json`.

## Ownership and types

Owned Rust strings, structured errors, JSON values, tool inputs and completion events move through V value parameters. SharedString and Arc<str> identifiers use real `sync.arc.Arc[string]` owners; cloning retains the allocation and Weak handles expire when its last owner drops. `SharedString.borrow` and `LanguageModelToolUseInput.as_json` carry explicit apostrophe lifetimes. `into_json` consumes the tool input. Token counts and enum discriminants remain copyable.

V represents payload enums with a discriminator and typed optional payload fields. `Result<Option<Event>, Error>` is a result containing `CompletionEventOption`, because V does not directly support nested result-option return syntax. Error status, raw provider code, message, retry delay and classification remain independent fields. Duration is seconds as `f64`, retaining provider fractional retry delays; backoff uses bounded integer powers before converting to seconds.

## Imported boundaries

The existing `openaiclient.JsonValue` supplies validated, exact-integer JSON storage, canonicalization and equality. Generic typed decoding uses V's `json2`. The two tiny imported utility classifiers retain their upstream prefix/substr matching rules locally. The futures stream is a typed `LanguageModelCompletionStream` contract; a native executor/transport must implement `next`. `CompactedContext` retains an owned JSON payload until the sibling request module's native representation is connected. Provider/request/rate-limiter/role/tool-schema re-exports are module boundaries, not additional locally defined behavior.

The JSON tool input codec handles both tagged formats and legacy arbitrary JSON, requiring exactly two fields for tagged interpretation. Unknown tags remain JSON objects. A text tag containing a non-string produces the upstream error. Object inspection retains numeric tokens without conversion through a float, including u64::MAX.

## Verification

Behavior tests exercise HTTP and cloud classification, raw error preservation, retryability/provider distinctions, all backoff boundaries, queued/ignored/failed status conversion, tagged and legacy tool JSON including exact large integers, text errors, Arc clone counts/Weak expiry, token arithmetic and reasoning labels. Ownership fixtures check consumed input rejection and borrowed string escape, with a positive imported API control. Run `python3 scripts/validate_top400_batch5.py --module languagemodelcore` with `V_COMPILER` set to the managed latest upstream compiler.
