# Example specification adapters

Source: `crates/edit_prediction/src/example_spec.rs`, pinned at `1ee5d079e0c70319134f3579db345be210b808bb`, rank 451.

The ten production functions, every production field/constant, and all 28 production comment records are represented. Rust test modules are excluded. `spec.v` retains the Markdown writer and event state machine, path-list handling, filename sanitization, cursor extraction, and expected-patch cursor transforms. `source_comments.v` preserves the complete comment inventory.

## Dependencies and behavior

`unifieddiff` supplies the already translated cursor markers and patch cursor encoding/decoding. `predictiondatacollection` supplies the already translated `format_cursor_excerpt`. These are executable sibling calls, not placeholder results.

The existing `markdownparser` module exposes pulldown-cmark raw events and itself requires a native parser backend. Its implementation currently fails a full declaration build with the refreshed V compiler, so `markdown_adapter.v` supplies a narrow local projection of those event data types without changing that sibling. `MarkdownBackend.parse` returns that projection; ignored event and tag kinds map to `other`. A host must connect **`Parser::new(input)` with no extension options enabled**, returning events in order with decoded `Text` payloads. The default reports a missing-adapter error. The complete local event dispatch remains in `from_markdown`; an adapter must not preassemble an example or replace that logic. Formatting events, inline code, soft breaks and other ignored events remain ignored exactly where the source ignores them. Reasoning is written but not reconstructed by the pinned reader.

V's TOML parser implements the external front-matter parse operation. The narrow encoder writes the same fields and omission rules; whitespace within a TOML tags array may differ from Rust's pretty printer. String values round-trip, unknown fields are ignored, missing/wrongly typed required values invalidate the entire front matter, and an invalid front matter is ignored by the Markdown reader as in Rust. The source's exact `+++\n` framing is retained.

`EditPredictionRating`, `TelemetrySource`, `HumanFeedback`, all example fields, and their defaults remain explicit data contracts. `cursor_path` and recent-file paths carry UTF-8 path representations at this portable boundary; an OS path adapter must perform the source's lossy display conversion for non-UTF-8 platform paths. General serde wire integration is owned by the embedding host and must preserve the source defaults and omit empty optional collections/fields.

## Ownership

Rust `Arc<Path>` becomes `sync.arc.Arc[string]`. Cloning a path retains the same immutable allocation. `ExampleSpec` strings, arrays and option payloads are owned; mutating setters replace their owned storage. Formatting and parsing helpers borrow inputs. `FrontMatterView['a]` has named borrowed lifetimes, while decoded front matter owns independent values. The accepted ownership fixture demonstrates retained Arc clones and a live borrowed front-matter view; rejected fixtures exercise moving an example twice and escaping an Arc-backed path borrow.

Methods with owned local values delegate to ordinary functions, preserving their public APIs. This makes scope cleanup visible to the pinned upstream compiler, whose checker and C backend use different module qualification for receiver-method cleanup keys. The helper functions preserve the same borrows, returns and setter transfers; they add no manual destruction or compiler changes.

Behavior tests cover Unicode/path parsing, unsigned position validation, sanitization, all emitted sections, TOML defaults/escaping, parser state transitions/errors, accepted-history markers, inline/caret/less-than cursor byte offsets, sibling formatting, shared-path ownership and patch cursor round-trips.

The cleanup distinction can be inspected in the pinned V [checker qualification](https://github.com/vlang/v/blob/2ca397c45647f94f834dc5397c6f2c1c253552e0/vlib/v/types/checker.v#L7233) and [C backend qualification](https://github.com/vlang/v/blob/2ca397c45647f94f834dc5397c6f2c1c253552e0/vlib/v/gen/c/fn.v#L2683).
