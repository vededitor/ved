# Google completion translation (rank 324)

Source: `crates/google_ai/src/completion.rs` at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`.

All ten production functions and all ten production comment tokens are represented.
The inline Rust test module is excluded from production scope. The V behavior suite
covers request conversion, model thinking settings, JSON Schema transport, nested
and sibling image results, custom-tool errors, signatures, continuation usage,
refusal categories, tool precedence and stream termination.

## Ownership and execution

`LanguageModelRequest`, Google wire requests, mapper state and mapped streams are
owned values. Conversion consumes the request. Read-only helpers use `&` receivers
or parameters. Owned snapshots of array entries are explicitly cloned where V's
array iteration borrows them; the source request still moves into the conversion.
Tool names preserve Rust `Arc<str>` through `sync.arc.Arc[string]`, with cloning
sharing the original allocation. The stream adapter is moved into the mapper and
retained until the mapped stream drops.

`ResponseStream.next()` is the typed boundary for the missing futures executor and
Google HTTP stream. A production implementation must wait/poll its underlying
asynchronous source and own cancellation cleanup. The mapper yields one event at a
time, preserves response order, stops after an upstream failure, and reports an
unexpected EOF unless a stop event has occurred. It does not contact a network
from tests. `IdGenerator` allows deterministic UUID tests; production uses UUIDv4
without separators.

## Missing sibling contracts

The types in `types.v` represent the subset of `language_model_core` and
`google_ai` wire types this source uses. These are explicit compilation adapters,
not a claim that those full modules have been translated. The exact pinned model
capability predicates and `ThinkingLevel::from_effort` are supplied locally;
`into_google_with_support` also accepts an explicit capability snapshot from a
future integrated Google model module. Request JSON preserves camelCase fields,
`models/` names, embedded schemas and optional-field omission. Response parsing
belongs to the Google wire adapter; mapper inputs are already typed responses.

`GenerationConfig` represents precisely the values this file constructs: one
candidate, stop sequences, optional output limit/temperature/thinking settings;
`top_p`, `top_k`, safety settings and continuation token are absent here.

## Validation

Validated with unmodified V 0.5.2 `929a437`, source revision
`929a437f0278ec29a60348bfc04f629b09c28b30`, using the explicitly built
`v_ownership` executable. Production builds include every declaration with
`-ownership -gc none -cc gcc -no-parallel -W -no-skip-unused -shared`.
The behavior suite has eleven groups. Ownership controls reject reuse of a moved
request and mapper; a native positive control exercises borrowing, moving and
real Arc clone counts. See the batch validation report for executed results.
