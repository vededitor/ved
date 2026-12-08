# Language-model API translation

Rank 502 maps 69 production functions and retains all 95 source comment tokens. `LanguageModel` implements the source identity, capability, effort, token-limit and compaction defaults. Strings are owning values; model cloning retains the same Arc allocation for effort levels. Getter methods borrow the model and copy only returned owning data.

`Client` and `Provider` expose typed function slots for missing provider implementations, native scheduler context and UI creation. Slots that correspond to default Rust trait methods preserve those defaults, including unsupported token counting, explicit-compaction errors, empty recommended models, credential messages and absent API keys. An absent completion implementation produces an error. Imported callbacks await their native async operation and keep native tasks alive while awaiting; returned streams retain their native futures/provider through a release lease. Required release callbacks cancel pending work.

The text adapter waits for the first stream event before returning the text stream. Its first-event behavior matches the source, including discarding a first non-text/error event, retaining a first text item, and recording a first message ID. The tail filters all non-text events while updating Arc-shared mutex-protected token usage; errors in the tail propagate. Tool completion returns the first complete tool invocation and reports exhaustion.

`stream_in_background` specializes the relay for model completion events. `stream_values_in_background[T]` preserves the source's generic output form without altering items. Both require the imported executor to create a bounded channel of capacity 32 and keep the producer task attached to the returned receiver. Relay code is translated here, including termination after receiver send failure. The `BackgroundExecutor` and `ValueExecutor[T]` interfaces are explicit placeholders for native scheduling, not a simulated thread pool.

UI view factories, subscriptions and providers retain native handles with Arc semantics and explicit release hooks. The small unsafe reborrow in `UsageCell` implements Rust mutex interior mutability: reads and writes remain locked, and no mutable pointer escapes.

The fresh batch receipt includes seven behavior groups, ASAN/UBSAN, one ownership rejection and an imported positive control. Specific regressions verify first-event/error filtering, last usage, native cancellation exactly once, and shared effort-array Weak expiration.
