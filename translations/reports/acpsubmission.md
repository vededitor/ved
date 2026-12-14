# ACP submissions and foreground activity

Port of rank 766, `crates/acp_thread/src/submission.rs`, from the source revision recorded in `acpsubmission_translation.json`.

The module implements submission IDs, response and receipt polling, ordered pending records, acknowledgement and echo settlement, transport-loss races, pruning and cancellation. Foreground activity preserves generation and elapsed monotonic time through unknown states, and distinguishes completing cancellation waiters from abandoning an observation.

V ownership is enabled throughout. One-shot senders and receivers own their endpoint; sending consumes the sender, and dropping an unsent sender abandons its signal. Shared content and receipt services use `sync.arc.Arc`, and task guards cancel the external task on drop. Custom destructors explicitly release their atomic owners after the cancellation/abandonment side effects. State and record access uses named borrowed lifetimes. Optional borrowed activity state and receipt transport use zero-or-one arrays, so getters borrow the actual storage. Receipt comparisons read through immutable helpers and preserve unmatched acceptance evidence. Compile-fail fixtures exercise moves of real submission and sender APIs, including a second send after consumption, with a positive ownership control.

Missing executor, transport and observer integrations are typed interfaces. Their adapters supply external scheduling and I/O; the local state machines and race decisions are implemented here. The default clock uses V's monotonic clock.

Validation covers all 42 production functions and production comment tokens, ten behavior groups, three ownership rejection fixtures and a positive control. See `top800_after700_batch1_acpsubmission_validation.json` for the final results, exact compiler revision, flags and hashes. Gates use unmodified upstream V with `-ownership`, `-gc none`, ASAN and UBSAN. Leak detection is disabled; this is not a leak-freedom claim.
