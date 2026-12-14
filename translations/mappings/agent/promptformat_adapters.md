# Edit prediction prompt formatting (rank 200)

Source: `crates/edit_prediction_cli/src/format_prompt.rs` at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. The V module translates all 18
production functions and retains 50 production comment lines in the source
ledger. The mapping is `promptformat_translation.json`; the trailing upstream
inline test module is excluded.

The implementation retains the provider-specific formatting flow: LSP context
retrieval, teacher-jumps cursor excerpt normalization, progress lifetime,
teacher/teacher-jumps prompt construction, and Zeta expected/rejected output
handling. Teacher response parsing preserves no-edit detection, nearest
editable-region matching, leading-newline normalization and cursor conversion.
Teacher-jumps parsing extracts marker-bounded code fences and delegates only
the imported marker-span assembly operation.

Related context selection retains the source's token estimate, stable priority
order, per-file header accounting, stop-on-budget-exhaustion rule, file-order
rendering, omitted-row markers and exclusion of the cursor file. That file is
rendered once in its own section. Fence extraction preserves shorter embedded
fences, exact backward matching for the last fence, empty blocks and trailing
newlines. Cursor excerpts keep UTF-8 byte offsets.

`Host` explicitly describes absent GPUI, context-retrieval, progress,
`zeta_prompt`, language diff, prompt-assets and cursor-conversion services. The
retrieval call receives the exact LSP-only selection and `false` flag from the
source. Host implementations complete asynchronous work at the call boundary;
shared app state and async-app handles are real `sync.arc` owners. Progress
steps use `Drop` to finish on every return path. Other inputs are borrowed and
returned prompt/patch text is owned. The small sibling-domain types retain the
fields this source reads; native wiring must populate them and provide the
callbacks. The port does not ship real teacher template assets or replace the
native editor/event loop.

Validation uses unmodified V 0.5.2 revision
`94e0969dbedad6922644123ceaf18ee55919e719` with ownership enabled, including
full production compilation and focused tests for fences, marker extraction,
UTF-8 excerpts, history limits, no-edit parsing, and context token budgets.
All six focused behavior tests pass, including AddressSanitizer with leak
detection disabled. Full production compilation with `-no-skip-unused -shared`
also passes.
