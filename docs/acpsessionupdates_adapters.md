# ACP session updates

This module translates `crates/agent_servers/src/acp/session_updates.rs` at the ranking's pinned revision. It implements generation tracking, count/byte overflow handling, session/subagent association in arrival order, pruning, complete supported-variant conversion, rejection with the original unsupported notification, and thread-operation dispatch.

`SdkPayload` is the typed boundary to the ACP v2 schema. It owns the complete serialized SDK payload and the plan/session IDs inspected by this source. The schema adapter must decode those IDs consistently with the payload; no JSON parsing is simulated here. Unknown plan kinds replace the identified plan with an empty items plan, while unknown schema variants return the entire original notification.

`ThreadHost` maps each distinct source method/event to `ThreadOperation` and receives the owned payload. The production `MissingThreadHost` returns an explicit unavailable error. `terminalupdates` supplies the existing decoded terminal types. Only terminal delivery receives envelope metadata; plan metadata remains separate from envelope metadata.

The queue consumes notifications, transfers them to callers when applicable, and destroys discarded payloads. Borrowed request/session IDs remain caller-owned. Request IDs distinguish integer and textual values. All production comments are retained inline or in the compiling `source_comments.v` archive.

Behavior tests cover generation ordering, integer/string request identity, ordered nested subagents, pruning, byte/count/generation limits, unsupported variants, plan replacement, dispatch routing, metadata scope and session validation. Ownership fixtures verify consumed notification rejection and positive queue transfers. This validates source-local behavior and adapter contracts; it does not connect a native ACP thread or protocol decoder.
