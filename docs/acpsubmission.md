# ACP submissions and foreground activity

Port of rank 766, `crates/acp_thread/src/submission.rs`, from the source revision recorded in `acpsubmission_translation.json`.

The module implements submission IDs, response and receipt polling, ordered pending records, acknowledgement and echo settlement, transport-loss races, pruning and cancellation. Foreground activity preserves generation and elapsed monotonic time through unknown states, and distinguishes completing cancellation waiters from abandoning an observation.

V ownership is enabled throughout. One-shot senders and receivers own their endpoint; dropping a sender abandons its signal. Shared content and receipt services use `sync.arc.Arc`, and task guards cancel the external task on drop. State and record access uses named borrowed lifetimes. Compile-fail fixtures exercise moves of real submission and sender APIs, with a positive ownership control.

Missing executor, transport and observer integrations are typed interfaces. Their adapters supply external scheduling and I/O; the local state machines and race decisions are implemented here. The default clock uses V's monotonic clock.

Validation: all 42 production functions and production comment tokens were audited against the pinned source. Six behavior groups, two ownership rejection fixtures and a positive control passed using unmodified V 0.5.3 at `6e6cd114a0c0e26da3b296a75299bcf7b47a3fef`, with `-ownership`, `-gc none`, ASAN and UBSAN. Leak detection was disabled; this is not a leak-freedom claim. See `top800_after700_batch1_acpsubmission_validation.json` for exact flags and hashes.
