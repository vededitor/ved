# Mercury edit predictions

Port of rank 713, `crates/edit_prediction/src/mercury.rs`, from the revision and blob recorded in `mercuryprediction_translation.json`.

All 13 production functions are mapped. The module implements shared credential lookup, prediction task construction and execution, prompt delimiters and editable ranges, HTTP request/response handling, payment-required errors, debug events, edit/result construction, and accept/reject/ignore feedback decisions.

Credential state is a mutex-protected `sync.arc.Arc` allocation. Global lookup clones that allocation, so external credential updates remain visible. Owned tasks retain shared HTTP clients and model input; prediction completion updates the same atomic payment state. Debug events retain weak buffer handles. The mutable optional key uses a zero-or-one owned array to avoid copying an optional owner during extraction.

`Services`, `CredentialsProvider`, the HTTP client and `FeedbackExecutor` are typed integration boundaries for missing sibling algorithms, credentials, networking and scheduling. The task bodies, ordering, error decisions and result construction are implemented in this module. Tests use deterministic adapters and make no live model or credential requests.

Six behavior groups, a borrowed-key rejection fixture and an explicit shared-owner positive control passed normal and ASAN/UBSAN execution under `-ownership`. Exact compiler identity, flags, source audit and hashes are in `top800_after700_batch1_mercuryprediction_validation.json`; sanitizer leak detection was disabled.
