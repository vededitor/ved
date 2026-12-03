# Rank 105: elicitation forms and request cards

`elicitation` translates all 48 production bodies from
`crates/agent_ui/src/conversation_view/elicitation.rs` at Zed commit
`1ee5d079e0c70319134f3579db345be210b808bb`. Production code occurs both before
and after the inline tests: lines 1–409 and 1395–2537. The inventory excludes
the inline test module and its one standalone test-support helper. All four
production comments have original ledgers and adapted implementation comments;
the source map also records all 48 macros, 82 closures, and six derives.

## Source-local behavior

The form constructor preserves property order, required names, supported field
kinds, schema defaults, enum/one-of precedence, and the omission of unsupported
optional fields. Text fields retain shared editor entities; boolean and selection
fields retain their own state. Snapshots copy all field values and share immutable
v1 pattern metadata. Submission guards prevent duplicate submission, compare the
full current snapshot before accepting validation, and clear errors when values
change. Equality uses set semantics for multi-selection and compares pattern
map values.

Validation collects all errors in schema order and returns no partial content
when any field fails. String whitespace is preserved. Numeric and integer
inputs use Unicode White_Space trimming, matching Rust `str::trim`; integer
parsing rejects overflow instead of saturating. Numbers must be finite, and
shortest decimal formatting preserves Rust's defaults and bound messages,
including negative zero. Optional empty values, explicit false defaults, enum
membership, sorted multi-selection, required empty arrays, length limits, and
minimum/maximum bounds follow the source branches.

The card renderer returns an owning `Element` tree containing the original
layout, text, IDs, statuses, enabled states, errors, focus actions, and callback
bindings. Pending forms, URL consent and summary, and accepted/declined/canceled
states preserve their render decisions. URL display retains complete text,
splits only at the source's rune-count/boundary rules, and passes host warnings
through unchanged. Opening a URL calls the open handler before submission;
accepted URLs do not submit again. The preview catalogue includes all five
source cards and the complete example schema.

## Typed boundaries for other modules

| Dependency | Contract |
| --- | --- |
| ACP schema and request data | `ElicitationSchema`, `PropertySchema`, `Elicitation`, and `Status` are typed owning representations. The caller converts the protocol's non-exhaustive variants and supplies the upstream renderability decision. Optional defaults remain distinct from absent defaults. |
| GPUI editor entities | `EditorFactory.single_line` creates an owning `EditorApi`; its text, mutation, focus ID, and close operations are supplied by the native editor. `TextEditor` keeps that entity alive through a real `sync.arc.Arc`. |
| jsonschema and fancy-regex | `PatternValidator.validate` receives the pattern, its presence flag, format, input, and exact resource limits. It returns distinct valid, invalid, build-error, and backtrack-limit results. Local code preserves schema construction decisions and user-facing error selection. |
| URL parsing and confusable hosts | `UrlServices.parse_host` and `scan_host` supply the missing `url::Url` and `unicode_confusables` operations. The translated code decides whether/how to display the returned host information. |
| GPUI elements and event dispatch | Native integration materializes the typed `Element` tree, applies its style tokens, mounts editor identities, and calls `Binding.invoke` for the corresponding UI events. Window/App handles are borrowed only for that invocation. |
| Component registry | `component_scope`, `component_description`, and `component_preview` provide the registration metadata and example catalogue. Native registry insertion is outside this source translation. |

The pattern adapter receives 10,000 allowed backtracks, 1 MiB compiled-regex and
DFA limits, and the source's pattern/input limits. The local implementation
rejects patterns over 16 KiB and patterned inputs over 1 MiB before invoking
the adapter. Unconstrained strings do not call the missing validator.

Missing editor construction returns an explicit unavailable-service error.
The missing pattern adapter returns the existing build-error branch. Missing
URL/confusable operations fail explicitly. The supplied no-op handlers are the
source's preview callbacks; they are not a silent replacement for live handlers.

## Ownership and compiler adaptations

The module requires unmodified V with `-ownership`. Immutable calls borrow
`&` values, mutation uses `mut`, and returned schema content and render trees
own their arrays and strings. Form submissions move uniquely. Explicit clones
retain independent snapshots or shared native identities.

The pinned compiler accepted references to local owners when returned inside
some aggregate shapes. `ElicitationCard` therefore owns cloned request and form
snapshots instead of exposing an unchecked retained borrow. Its text editors
and immutable pattern map retain real Arc owners, so interior text edits remain
visible. The original Rust shared borrow disallows mutation of the source's
ordinary fields while the card exists; the V snapshot preserves those legal
values and can also safely survive the source scope. Direct synchronous borrows
remain borrowed. `docs/elicitation_compiler_gaps/return_local_descriptor.v.txt`
records an accepted compiler probe rather than presenting it as a successful
rejection test.

Each retained handler owns an Arc containing its native interface payload.
Callbacks clone captured IDs and editor/handler owners. `HandlerApi.call`
borrows its event for the invocation; an adapter that retains event data must
clone it. No callback stores Window/App references. Optional editor owners use
zero-or-one-element owning arrays to avoid the compiler's unsafe optional-Arc
projection behavior. Explicit `Drop` implementations release editor resources
and their interface payloads; the only unsafe blocks free those private owning
arrays. Runtime counters check native close and payload destruction exactly
once after the last rendered owner disappears.

Consumed card rendering and event dispatch forward owning arguments into
ordinary functions because the pinned compiler can omit cleanup in method
bodies. Numeric validation and pending-form previews also use function-scope
owners: branch-local promoted owners otherwise received duplicate cleanup.
These are source-level adaptations, with no compiler patches, diagnostic
suppression, or escaping raw pointers.

`pending_status` preserves the preview's unique oneshot sender. Upstream drops
the receiver immediately, so `DisconnectedResponseSender` models that exact
closed-receiver state with an `Owned`, consuming sender. Its send operation
returns the closed-channel error; no live queue or executor is needed for the
preview. Reusing its owning `PreviewStatus` is a checked move error.

## Reproducible validation

```sh
V_COMPILER=/path/to/v TMPDIR=/path/to/tmp bash scripts/test_elicitation.sh
V_COMPILER=/path/to/v TMPDIR=/path/to/tmp bash scripts/sanitize_elicitation.sh
python3 scripts/record_elicitation_translation.py /path/to/zed/crates/agent_ui/src/conversation_view/elicitation.rs
python3 scripts/audit_ranks_102_106.py /path/to/zed --module elicitation
```

The production shared-library build uses `-ownership -W -gc none -nocache
-no-parallel -no-skip-unused`, compiling all declarations. Seven behavior groups
cover defaults/order/whitespace, submission/stale-state handling, aggregate and
numeric errors, Unicode and pattern limits, URL segmentation/event ordering,
retained card/editor/handler lifetimes, and every preview catalogue branch.
Five negative fixtures require only the intended error at its exact line; the
positive control compiles and executes. AddressSanitizer checks invalid memory
access and frees with leak detection disabled. Native lifecycle counters provide
separate release checks. These results do not claim complete native-editor
integration or allocator-wide leak freedom for V's standard library.
