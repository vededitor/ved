# Collaboration server state, rank 994

Error conversion, response status/body/headers and logging, cloud URL selection, service-mode predicates, database initialization, optional LiveKit setup, HTTP user-agent construction, optional AWS clients and user-service construction follow the source order. All three LiveKit credentials must be present. Blob configuration failures are logged without aborting initialization; Kinesis setup is only attempted when an access key is present. Missing credential errors preserve the source's order.

Config owns its strings and shares the environment through a real Arc. Application state, database, HTTP/LiveKit/AWS clients, executor and user service have Arc-owned resource handles with final-owner release callbacks. Host methods represent completion of the native async services; they must not return successful handles before the corresponding operation completes. BuildInfo supplies Cargo package version and optional GITHUB_SHA from the native build host, with the original unknown-revision fallback.

MissingHost returns explicit errors at unavailable native operations. AWS settings retain the latest behavior version and env credentials provider name. The source's test-support-only constructor is excluded with the inline tests. Production comments and every non-test source function are mapped.

Optional native clients use zero-or-one owning arrays. This preserves None/Some while avoiding the current compiler's borrowed optional-Arc extraction cleanup bug; indexed references stay attached to their owning application, and retained tasks explicitly clone the Arc.
