# FIM edit prediction, rank 834

All five source functions are translated. Model-family inference, every prompt token format, stop lists and their four-token maximum, and the exact completion-cleanup token set are retained. Unknown names remain unsupported, except ASCII case-insensitive `sweep-next-edit` matches before the first colon as in the source.

`Ui2PredictionHost` names the missing editor/language/zeta/HTTP boundaries: provider settings, coordinate conversion, cursor/syntax excerpts, editable ranges, snapshot anchors, API-key loading, server requests, timing/logging, and result installation. No network requests are fabricated. Snapshot adapters retain this file's typed inputs; the surrounding language module supplies native entity identity and coordinate semantics.

`request_prediction` returns an owning `PredictionTask` in place of GPUI Task. A UI2 scheduler can move it to a worker. `run` consumes its Rust async-move captures, computes the same prompt, sends the same request arguments, builds insertion edits, retains prompt metadata, wraps background failures, and delegates final installation. Every successful source path returns `Some(result)`, so the V task returns that result directly; a surrounding API requiring an option can wrap it without losing any reachable branch. The host arranges its worker/UI handoff.

Buffer entities, client handles, excerpt text and paths use `sync.arc` for shared ownership. `&` parameters borrow snapshots/text; event arrays, responses, edits, task captures and final payloads move. Tests validate the complete request/result pipeline, empty responses, unsupported providers, and formatting. Imported fixtures verify owned snapshot moves and borrows.

The host supplies valid UTF-8 excerpt text and byte offsets. Before slicing the
prompt, the task checks the editable endpoints and cursor against character
boundaries. A split character returns a background error before any request is
sent. Tests use a cropped excerpt with multi-byte characters and verify both
excerpt-relative prompt offsets and snapshot-relative edit anchors.
