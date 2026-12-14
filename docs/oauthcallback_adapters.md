# OAuth callback server ownership port

All ten source-local functions are translated, including the complete HTML page,
five-character HTML escaping, form query parsing, callback response handling,
one-shot completion, receiver cancellation, timeout, binding retries and fallback,
and the cancellation request. Empty duplicates do not overwrite parameters;
the last nonempty duplicate wins and OAuth errors take precedence over missing
code/state. Form decoding preserves malformed percent escapes, maps plus to space,
and uses Rust-compatible replacement of invalid UTF-8.

`Host` is the typed boundary for the missing tiny_http server, WHATWG URL parser,
DNS/TCP operations, thread executor, one-shot runtime, monotonic clock and logger.
It must schedule the consumed `CallbackTask`, supply monotonically increasing
milliseconds, classify bind address-in-use errors as `BindError`, and resolve
the first socket address. It must honor the requested connect/read/write timeouts.
The retry path checks both the `BindError` type and its address-in-use kind;
other error implementations are returned immediately even if their numeric code
matches the address-in-use enum value.
The URL parser must return the normalized path and optional query of the supplied
absolute URL; the local handler performs the path and query validation. No native
listener is installed by this standalone module.

Native handles have one owner and a required release callback. Closing a listener
releases its port; dropping a completion sender disconnects the one-shot receiver;
dropping a receiver makes `sender_is_cancelled` true. The host owns descriptors
transferred into its methods or task queue. Receiver cancellation and deadline
expiry disconnect without fabricating an OAuth error, matching upstream. Failure
to write the browser response is logged but does not discard callback completion.

Rust's immutable static configuration strings become owned snapshots, permitting
safe runtime configuration in V. Startup borrows that configuration and retains
only an independent callback path in the task. Query/page functions borrow input
strings and return independent owners. Callback results and HTTP responses move
into their host operations. Single-element channel/request slots use `pop()` to
transfer unique descriptors explicitly, avoiding the current upstream compiler's
premature parent-field cleanup on partial aggregate moves. Native resource tests
verify exactly-once release rather than relying on compilation alone. Error text
is constructed outside option-binding return scopes to avoid duplicate generated
cleanup; the compiler itself is unchanged.

The two-minute timeout uses unsigned elapsed milliseconds so a wrapping clock
counter cannot cause immediate expiry. Each receive waits at most 500 ms and
the final wait accounts for time spent outside the receive call. The success
test clones the optional parameters after unwrapping them so the host and the
test each release independent strings under V 0.5.3 revision 1f98332c.

The test native host is deterministic and opens no network socket. It verifies
response data, retry/cancel order and timeouts, and counts native release calls.
Actual native HTTP execution remains dependent on an implementation of `Host`.
