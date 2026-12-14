# Legacy agent-thread serialization translation

This module translates rank 820, `crates/agent/src/legacy_thread.rs`, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. The source map covers all four production functions, both comment tokens and all twelve local data models. Production ends at line 226; the original inline tests are outside that inventory.

## Version dispatch and upgrades

`from_json` borrows the input bytes. It first parses a canonical JSON value, preserving unsigned integers and serde's last-value-wins handling of duplicate object keys. A string version selects `0.1.0` or `0.2.0`; an absent version selects the original legacy record. Unknown strings and non-string versions are rejected before any foreign field codec runs.

The `0.1.0` upgrade consumes its wrapper. A user message containing tool results replaces the immediately preceding output message's result list and is removed, provided a preceding message exists. It does not append results. The preceding output message must be an assistant in non-production builds, matching the Rust debug assertion. A leading user result message is retained, a user message without results is retained, and consecutive result messages repeatedly replace the same assistant's results. Every other thread field is preserved, and the version becomes `0.2.0`.

The unversioned legacy upgrade follows its separate source path: it converts every legacy message into one text segment, even for empty text, and keeps its tool uses and results. It does not perform the `0.1.0` result-message fold. Context, creases and hidden state receive their defaults; new thread metadata receives the original empty/false/absent defaults.

## Serialized model

The V records include every original field. Explicit encoding and decoding expands the Rust serde attributes, including positional record forms that serde also accepts. Unknown object fields are ignored; required fields, types and sequence length are checked. Message identifiers and crease offsets use unsigned 64-bit values for the source's 64-bit `usize` target. Integer tokens are parsed without a floating-point round trip.

| Wire detail | Preserved behavior |
| --- | --- |
| Message role | Lowercase `user`, `assistant`, `system` |
| Message segments | Internally tagged `text`, `thinking`, `RedactedThinking` |
| Thinking signature | Missing/null means absent; absent signatures are omitted during serialization |
| Detailed summary | `NotGenerated`, `Generating`, or externally tagged `Generated` with text |
| Missing defaulted fields | Empty arrays, empty context, false booleans or the declared default variant |
| Explicit null in nonoptional fields | Rejected rather than treated as a missing default |
| Token usage | Missing counters default to zero; zero counters are omitted when serialized |
| Optional thread metadata | Missing/null decodes as absent; absent values serialize as null |
| Tool-result output | `None` and `Some(JSON null)` remain distinct in memory and during upgrades; both serialize as null, which decodes as `None` |

`SerializedThread.equals` and `SerializedMessage.equals` compare shared strings by their contents and JSON values structurally, preserving the source's value equality rather than comparing Arc allocation addresses.

The existing `languagemodelcore` shared-string, tool-use-ID and token-usage types and `openaiclient` JSON values are reused. Strict JSON validation/canonicalization comes from `openaiclient`; the existing `settingsjson` syntax tree retains exact numeric tokens for local record decoding. The lowercase role and token-counter serde rules were verified against the pinned `language_model_core` definitions.

## Ownership and foreign codecs

Shared strings and optional project snapshots retain real `sync.arc.Arc` ownership. Value-receiver upgrades consume their source; internal copies clone shared owners and owned collections explicitly. `drop_owned(old)` releases the consumed input at the end of each upgrade, so the result does not retain an extra source owner. Tests check the resulting reference counts. Borrowed JSON readers and codecs do not consume the caller's input or codec state.

Zero-or-one owned containers represent optional model/profile/snapshot/output payloads. Their wire encoding remains serde-compatible; this representation avoids relying on partial moves from resource-bearing options. Generated summaries similarly carry one shared text payload. Serialization rejects invalid container cardinality.

`Codecs` has six explicit boundaries for the foreign `chrono::DateTime<Utc>`, project snapshot and language-model tool-result-content serde implementations. Their local wrapper values retain decoded timestamps or canonical native JSON data. `MissingCodecs` returns a descriptive error whenever one of these foreign operations is needed. It never substitutes an invented timestamp, accepts a project schema without a codec, or claims native tool-content decoding succeeded. The source-local version selection, record/tag/default logic and both upgrades are fully implemented.

## Validation

Nine behavior groups cover both upgrades, result replacement and leading messages, metadata preservation and Arc counts, all version-dispatch branches, strict fields/defaults, duplicate keys, complete wire round trips, every segment tag, optional signatures, maximum unsigned IDs, null-output distinctions, detailed-summary variants, positional records and explicit missing-codec failure. Two imported public-API fixtures reject repeated consumption of a message and a versioned thread; the positive control verifies shared ownership after a legacy upgrade.

Run `scripts/validate_after800_batch1.py build/upstream --module agentlegacythread --sanitizers` with the latest managed V compiler. The receipt records actual production, behavior, ownership and sanitizer results and the compiler revision. Foreign codec integration remains explicit and separate from those source-local checks.
