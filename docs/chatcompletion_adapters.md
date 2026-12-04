# Chat completion streams (rank 184)

`chatcompletion` translates the production section (lines 1–690) of
`crates/language_model_core/src/chat_completion.rs` at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. All 17 source functions and all
99 production comment lines are indexed in `chatcompletion_translation.json`.
The source's inline test module is excluded by `top 200.txt`; the focused V
tests exercise the translated behavior separately.

The port includes the generic provider error envelope, lenient wire decoding,
wire serialization, cache-aware token usage, structured reasoning accumulation,
parallel tool-call identity tracking, and the provider-neutral event mapper.
Non-null error envelopes take priority. Unknown envelopes and malformed fields
remain errors. Missing/null choice arrays and choice indices take their defaults;
negative tool indices are absent. The mapper preserves usage-before-content order,
reasoning-field precedence, refusal state, final tool parsing, and stop reasons.
It refuses ambiguous tool identities and suppresses subsequent tool results after
an attribution failure, as the Rust source does.

## Ownership

The mapper, stream, and accumulators are single owners. `map_event` consumes its
wire event; `map_stream` consumes both the mapper and its stream. Read APIs borrow
with `&T`, while mutation uses `mut`. Retained JSON values and event payloads own
their bytes. Snapshot clones retain independent storage. `owned_option` is an
explicit call boundary for extracting an independent optional payload through a
borrowed parent; it leaves the parent intact under V ownership inference.

`JsonValue` stores validated serialized JSON. Its accessors borrow the owner and
return independent fields or arrays; this avoids sharing mutable tree storage.
The representation preserves JSON values, rather than preserving insignificant
whitespace or object member order. Numeric tokens retain their exact bytes:
large integers remain exact, float/exponent indices are rejected, and ordinary
`_type` object keys stay provider data. Rust's `Result<Option<T>>` is lowered to a
result containing an optional payload because V does not accept `!?T` syntax.

The source's `entry` method returns an exclusive reference into its call array.
The V implementation returns an index and borrows the slot after insertion, so
array growth cannot invalidate a retained pointer. The tool accumulator's drain
transfers calls in their original appearance order.

## Missing dependencies

`CompletionAdapters.fix_streamed_json` is the typed boundary for the sibling
`language_model_core::util` helper and its `partial_json_fixer` dependency.
The default accepts complete valid JSON and explicitly rejects incomplete
prefixes. Consequently, partial tool-use events requiring JSON repair need a
host adapter. Final JSON parsing is implemented locally, including the upstream
empty-string-to-empty-object rule. No source-local mapper logic is stubbed.

`ResponseStream.next` is the native executor boundary for the upstream async
`Stream`. `MappedStream.next` maps lazily, drains all mapped events before reading
the next input, forwards transport errors, and continues with later inputs. A
host implementation must wait for its next chunk and return `none` only at EOF.
The error envelope's generic decoder/encoder callbacks preserve provider-specific
error metadata. The local completion event types provide the sibling core data
contracts without a GUI or network dependency.

## Structured reasoning example

```v
mut accumulator := chatcompletion.ReasoningDetailsAccumulator{}
first := '[{"index":0,"text":"first "}]'
second := '[{"index":0,"text":"second"}]'
_ := accumulator.push(chatcompletion.parse_json(&first)!)
details := accumulator.push(chatcompletion.parse_json(&second)!) or {
    panic('expected non-empty reasoning details')
}
assert details.text == '[{"index":0,"text":"first second"}]'
```

The example consumes each new JSON value and retains an independent accumulator
snapshot. Native provider transport and incomplete-JSON repair remain adapter
responsibilities, so this module alone is not an editor or a provider client.

## Validation

Initial validation used unmodified V `0.5.2 94e0969` (source
`94e0969dbedad6922644123ceaf18ee55919e719`) to compile every production
declaration with `-ownership -W -gc none -no-skip-unused -shared`. All 14
focused behavior groups pass both normally and under AddressSanitizer plus
UndefinedBehaviorSanitizer. Leak detection is disabled because upstream V
standard-library allocations are outside this module's cleanup contract.
