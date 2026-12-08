# crates.io client boundaries

The rank 853 port implements all nineteen production functions and retains eight
comments. The client owns its API token and shares the HTTP transport through an
Arc. Its mutex-protected throttle reserves each monotonic send deadline before
waiting, retaining the one-second interval across concurrent requests.

The V code constructs URLs, headers and JSON bodies, paginates crate lists,
handles all owner and trusted-publishing endpoints, parses owner-addition messages
and propagates status, body-read and JSON errors. The response model distinguishes
a failed send from a failed body read; successful deletion intentionally does not
read its response body. Wire adapters retain required fields, optional/null
semantics, exact integer tokens, versions and timestamps.

Transport supplies the asynchronous runtime's monotonic clock, timer, tracing and
completed HTTP send. The host must wait until the reserved deadline and own the
request it accepts. MissingTransport returns an error. Tests use a deterministic
transport and concurrent reservations, and check release of both the shared
transport and nested native state. Live crates.io requests are not made by these
tests.
