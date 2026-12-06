# Subagent card adapters

Port of rank 635, pinned source `crates/agent_ui/src/conversation_view/subagent_card.rs`.

The complete local card selection, status, title, retry, cancellation and preview-range logic lives in `subagentcard/card.v`. Native `Entity<AcpThread>` values use `sync.arc.Arc[Thread]`; returned cards retain the same snapshot, not a numeric imitation of reference counts. All inspection functions borrow inputs. Returned text and value snapshots own independent storage; shared cards move on transfer.

`Thread`, `SessionMessage`, `ToolCall` and `ReportedState` are typed snapshots of sibling ACP APIs. A host supplies transcript entries, message-side identities, linked message indices, state updates in chronological order, entry counts, and the parent-side label. The `lookup` callback resolves a parent's own subagent; returning `none` is the missing-subagent boundary. `linked_messages` is the result of the sibling `linked_session_message` operation, not an independently guessed link algorithm. Outcome selection follows the inspected sibling implementation: first entry count greater than a start for ACP cards, last entry count in `(start, end + 1]` for native retry cards.

The API uses integer indexes and validated transcript snapshots. Native window rendering, event registration and mutation of a live ACP thread remain outside this source file. Native optional subagent absence is represented by a snapshot with `has_association=false`; the unchanged tool-call card is returned. Unknown state and stop reasons stay unknown/idle instead of being guessed successful.

Behavior tests cover explicit completion, cancellation precedence, trimmed errors, title priority, bounded previews, retry state, outcome ordering and linked-message card bounds. Imported ownership probes exercise moved card rejection and valid borrowed/clone use.
