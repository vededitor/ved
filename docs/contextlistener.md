# contextlistener

This module translates `crates/context_server/src/listener.rs` at `1ee5d079e0c70319134f3579db345be210b808bb`, rank 747 in `top800.txt`. The JSON translation map records every production function and comment.

## Native and sibling integration

Executor supplies native Unix listener, temporary-directory ownership, GPUI task scheduling and queue wakeup. All request routing, JSON framing, error codes, registry state and task bodies are translated here.

McpServerTool and RequestHandler supply sibling serde/schema/type-specific input parsing and tool callbacks. Schema JSON, response content and structured output are owned values; a unit output supplies no output schema.

## Ownership

Server, accept task, dispatch task and active requests retain the same live registry. Registrations are synchronized and never copied into detached maps.

Executor receives moved task bodies. Native resource owners implement Drop; task cancellation owns native shutdown and directory lifetime.

socket_path retains a compiler checked receiver lifetime; request IDs and params preserve raw JSON text without float conversion.

Queue clones share messages and close state. The executor wakes consumers on producer activity; messages move to the receiver.

Native owners use zero-or-one arrays to take opaque interface payloads during cleanup. Custom `Drop` methods release native handles and their retained interface storage explicitly; moved tasks retain resources through completion or cancellation.

## Validation

The focused batch validator compiles every declaration with unmodified upstream V in `-ownership` mode, runs behavior tests, checks a rejecting ownership fixture and a positive control, and records the actual compiler revision. Native tests use in-memory services and resource counters; the OS/GPUI adapters remain explicit integration boundaries.
