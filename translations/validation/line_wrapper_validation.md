# GPUI line wrapper translation

Source: `crates/gpui/src/text_system/line_wrapper.rs` at `1ee5d079e0c70319134f3579db345be210b808bb`.

All 18 production functions, including cache defaults, candidates, and boundary construction, are mapped in the JSON inventory. Production comments are retained beside the corresponding logic and verbatim in the inventory.

## Validation

Compiler: latest unmodified upstream V `0.5.2 94e0969`, source `94e0969dbedad6922644123ceaf18ee55919e719`, built with `scripts/update_v.sh`.

- Full module compiled: `V_COMPILER -ownership -W -gc none -no-skip-unused -shared -o build/linewrapper.so linewrapper`.
- Eight focused behavior tests compiled and ran with `-ownership -W -gc none`: grapheme preservation, same/extra indentation, oversized carried suffixes, all whitespace, inline element boundaries, middle/start/end truncation, text-run splicing, borrowed unchanged runs, multiline newline behavior, cache extraction.
- The current compiler also passed a `sync.arc` runtime smoke and rejected use-after-move of an owned string.

External font measurement, ICU line breaking, and Unicode grapheme segmentation are injected callbacks whose default placeholders panic. Fixture tests supply deterministic services; they validate the translated local algorithms, not the external libraries. The Rust lazy wrapping iterator is materialized eagerly. SharedString is currently represented as owned UTF-8 in this standalone adapter.
