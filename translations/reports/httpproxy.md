# httpproxy

This module translates `crates/http_proxy/src/proxy.rs` at `1ee5d079e0c70319134f3579db345be210b808bb`, rank 751 in `top800.txt`. The JSON translation map records every production function and comment.

## Native and sibling integration

Platform supplies OS socket, thread and filesystem calls and sibling connection::handle; its spawn methods consume the complete owned task even on failure. Native counters must be process-global atomics, event sends nonblocking, listeners blocking, and thread join must wait for the owned task.

Allowlist and UpstreamProxy are typed sibling integration boundaries. This module carries policy and upstream state unchanged to the external connection handler; it does not bypass or replace policy checks.

## Ownership

Listener and workers retain the same runtime allocation and atomic shutdown flag. Active connection accounting is an actual shared atomic, including spawn failure and handler failure.

Dropping the proxy signals shutdown, wakes accept, joins only the listener and removes owned paths. Each moved connection slot decrements once when its worker exits, without joining in-flight workers.

Request method and Unix socket accessors borrow the receiver with explicit lifetimes. Optional thread ownership uses a zero-or-one owned array to support taking the handle before joining.

Native owners use zero-or-one arrays to take opaque interface payloads during cleanup. Custom `Drop` methods release native handles and their retained interface storage explicitly; moved tasks retain resources through completion or cancellation.

## Validation

The focused batch validator compiles every declaration with unmodified upstream V in `-ownership` mode, runs behavior tests, checks a rejecting ownership fixture and a positive control, and records the actual compiler revision. Native tests use in-memory services and resource counters; the OS/GPUI adapters remain explicit integration boundaries.
