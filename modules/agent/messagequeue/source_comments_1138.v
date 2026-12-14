module messagequeue

// Source-comment reference for rank 1138.
// Upstream: crates/agent_ui/src/conversation_view/message_queue.rs
// Revision: 1ee5d079e0c70319134f3579db345be210b808bb
// Original prose retained as V comments for review. Rust examples, if present,
// are references, not executable V; implementation adaptations are in the port.

// L12: When true, this message interrupts the agent at the next turn boundary
// L13: instead of waiting for generation to fully complete. Only the front
// L14: entry's value matters, since messages are delivered in FIFO order.
// L24: Sending a message out of turn cancelled the current generation; we must
// L25: absorb the Stopped event from that cancellation before resuming
// L26: auto-processing, otherwise the queue would double-send.
// L30: Holds follow-up messages typed while the agent is generating, along with
// L31: the state machine that decides when they're auto-sent.
// L71: Whether the next message should interrupt the agent at the next turn
// L72: boundary. Drives the native thread's boundary flag.
// L99: Allocates a stable ID for a new entry. This is separate from `enqueue`
// L100: because the editor event subscription must capture the ID before the
// L101: `QueueEntry` (which owns that subscription) can be constructed.
// L108: Queuing a message is active engagement, so it also resumes
// L109: auto-processing if the queue was paused.
// L136: Pops the front entry if a fast-track send is allowed (the user just
// L137: queued a message and pressed Enter on an empty main editor).
// L138:
// L139: This works even when paused — pressing Enter is an explicit user
// L140: action, distinct from auto-processing. If a generation is in flight,
// L141: the dispatch will cancel it, so we must absorb that cancellation's
// L142: Stopped event to avoid double-sending the next entry.
// L157: Handles a generation Stopped event, returning the entry to auto-send,
// L158: if any.
// L171: This Stopped event came from a cancellation we initiated
// L172: ourselves (e.g. "Send Now"); swallow it and resume.
// L178: Don't auto-send while the user is editing the next message.
// L188: Removes an entry for an explicit "Send Now". If a generation is in
// L189: flight, the dispatch will cancel it, so we must absorb that
// L190: cancellation's Stopped event.
// L199: Called when the user stops generation; queued messages stay put until
// L200: the user re-engages.
// L205: Called when the user sends a new message, re-enabling auto-processing.
// L206: This is what un-freezes the queue after a manual stop.
