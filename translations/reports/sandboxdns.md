# Sandbox DNS server

Port of `crates/sandbox_linux/src/dns.rs` (rank 813) at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. The source map covers all 13 production functions and all 36 original comment tokens through the end of production code.

## Implemented behavior

Every sandbox name receives a stable fake IPv4 address in `198.18.0.0/15`. The base address is reserved; allocation stops before crossing that range, existing names remain usable after exhaustion, and reverse lookup returns an owned name. Policy is checked on every resolution. Deny yields NXDOMAIN, Ask allocates locally without exposing the name through a host lookup, and Allow requires a successful host lookup. Positive and negative host results expire at ten seconds. The host lookup runs outside the names mutex; expired entries are pruned when a result is inserted.

The DNS parser preserves the source behavior for short headers, responses received as queries, unsupported opcodes, question counts, classes, unsupported record types, and malformed labels. Compression pointers and dots embedded inside a label are rejected. Labels use a local implementation of Rust's lossy UTF-8 conversion, including one replacement character for a truncated valid prefix. Name normalization remains a typed call to the missing policy module. A and ANY queries return an A record with the source TTL of ten seconds; other existing-name types have no answers; PTR resolves the fake-address map. Response construction preserves the request ID, opcode and recursion-desired bit, advertises recursion availability, echoes the accepted question, and emits the original compressed answer name.

UDP receives retry EINTR and skip empty receives. Replies preserve both the request sender and the destination address originally queried. At most 32 successfully submitted queries are counted concurrently; excess work is answered inline. The source's behavior on thread-creation failure is retained: the increment is not undone in that branch. TCP duplicates its listener descriptor, retries interrupted accepts, owns each accepted connection, sets the ten-second read timeout, and reads/writes two-byte network-order length prefixes. EOF, malformed input, timeouts and I/O errors close the owned stream.

## Ownership and integration boundaries

`Sandbox` owns an `Arc` containing the host adapter, names and mutex. Cloning retains that state. Interior mutation is confined to the native mutex boundary, which covers every access to the maps. The mutex is destroyed only when the last sandbox owner drops. All API inputs that need no transfer are borrowed; returned names, query buffers and replies own their storage.

`Resource` represents one native release obligation. Descriptor sharing explicitly uses `sync.arc`. Each `Job` owns its execution, descriptor, query, and atomic counter. `Job.run` consumes the job and releases its captures after execution. A named-spawn adapter must consume the job and either execute it once or drop it if submission fails. Public `serve_tcp_connection` consumes the stream and drops it on every exit. Lifetime-annotated borrow accessors reject references that escape their owners.

The external supervisor policy, host lookup, monotonic clock, socket I/O, descriptor duplication, and native thread creation are typed `Host`/`Runtime` callbacks. Missing adapters report explicit errors or panic where the source interface has no error return; none fabricates a successful network operation. They are the boundaries for connecting this port to the existing sandbox supervisor and socket services. Tests supply deterministic adapters to exercise the complete local control flow. They do not create a Linux sandbox namespace or contact a DNS resolver.

## Validation

Eleven behavior groups cover the address range and exhaustion, wire headers and TTL, malformed and truncated packets, all policy decisions, positive and negative cache expiration, reverse lookups and lossy UTF-8, interrupted UDP receive, reply address preservation, send errors, the concurrency threshold, failed-spawn cleanup, TCP framing and timeout cleanup, listener duplication and accept interruption, final shared-state destruction, and missing-I/O errors. Release counters and Arc counts verify that sockets and callback captures are released exactly once at the exercised lifetime boundaries.

Public import fixtures include one positive ownership control and three required rejections: a moved descriptor, moved sandbox, and a borrow escaping a descriptor. The focused gate uses the current unmodified managed V compiler with `-ownership -gc none -no-skip-unused`, compiles every declaration, audits the source inventory, and reruns the behavior and positive fixture under address and undefined-behavior sanitizers.
