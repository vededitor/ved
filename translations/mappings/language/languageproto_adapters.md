# Language protocol adapters

Source: `crates/language/src/proto.rs`, pinned at `1ee5d079e0c70319134f3579db345be210b808bb`, rank 503.

All 33 production functions and all 30 production comments are represented. Serialization/deserialization for every operation variant, edit/undo payloads, selections, diagnostics, anchors, timestamps, vector clocks, transactions, full-offset ranges and LSP UTF-16 edits is executable. The iterator's final empty chunk is preserved before its first `none`; production chunks contain 100 operations while normal test builds and `-d test_support` select the source's five-operation branch. The behavior suite exercises test chunks, and the imported positive ownership fixture checks the production chunk size.

## Value boundaries

The module supplies typed projections of text/clock/LSP values and generated protobuf messages. The broad existing `textbuffer` module has separate data contracts and unrefreshed compiler syntax; importing it merely for types would require changing unrelated sources. `languagediagnostic` is imported directly for the existing executable message/markup implementation, preserving its Arc-backed text and untrimmed server markup.

Wire enum discriminants were checked against `crates/proto/proto/buffer.proto` at the pinned revision. `BufferState` retains its known fields; the re-exported `File` is an opaque generated-protocol payload because no function in this source inspects it. Protobuf byte encoding and decoding remain the generated protocol layer's responsibility; this source converts value objects, as in Rust.

`Adapters.parse_uri` is the one missing external parser boundary. It must call the pinned lsp-types `Uri::from_str`, which wraps `url::Url::parse`, and return the canonical display URL. Invalid URLs become `none` and remove only the code description. The default reports the missing adapter. This is not a generic relative-URI parser. Numeric/string diagnostic codes implement the pinned lsp-types signed-i32 parse: valid signed decimal text becomes a number; overflow, whitespace and other text remain strings.

JSON diagnostic data is decoded with V's JSON parser and a custom numeric-token decoder, then retained as an owned normalized representation. Signed/unsigned 64-bit integers keep their exact values; fractional/exponential values and overflowing integers become finite f64 values. Duplicate object keys keep their last value in their original insertion slot, matching the pinned workspace's `serde_json` `preserve_order` feature. Serialization removes insignificant whitespace, decodes/re-encodes string escapes, and uses shortest float digits with the fixed/scientific formatting thresholds of the pinned `serde_json` 1.0.154 / `zmij` 1.0.23. Invalid JSON filters out the diagnostic, matching the source.

## Source semantics

Replica IDs truncate to u16, anchor offsets truncate to u32, and full offsets retain u64 values. Anchors reject absent/zero buffer IDs and invalid biases. Missing/invalid selection anchors filter individual selections. Invalid required operation cursor/line-ending enums return the source errors. Diagnostics reject missing anchors, invalid data, unknown source kinds and unknown/None severity while unknown markup kinds fall back to plain/adapter Markdown.

The pinned clock implementation was inspected: `Global::iter` includes zero timestamps for every replica below its dense length. `Version` preserves that length and serialization emits those zero entries; observation ignores zero values and keeps maxima. The pinned text implementation uses a HashMap for `UndoOperation.counts`, so duplicate decoded timestamps keep the last count. Undo-map history entries remain ordered vectors and retain duplicates.

Rust Arc-owned edit strings, selection arrays and diagnostic arrays use `sync.arc`. Wire strings/arrays are independent owners, and serializers borrow native values. Deserializers consume their wire input. Diagnostic message clones retain shared allocations. Ownership fixtures reject reusing a consumed wire operation and returning a borrow from a local shared selection array, paired with a retained-clone positive control.

Behavior tests cover schema discriminants, integer boundaries, dense clocks, Arc ownership, all six operation variants, invalid fields and filtering, final-empty chunk behavior, undo-map distinctions, markup/code/data round-trips, transactions and UTF-16 positions.

JSON ordering and numeric formatting follow the pinned [workspace feature declaration](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/Cargo.toml), [serde_json serializer](https://github.com/serde-rs/json/blob/v1.0.154/src/ser.rs), and [zmij formatter](https://github.com/dtolnay/zmij/blob/1.0.23/src/lib.rs).
