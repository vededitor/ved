# User store translation

The complete production section of `crates/client/src/user.rs` is translated in
`userstore`. `Host` is the required integration contract for missing GPUI, client
RPC, cloud HTTP, telemetry, channels and watch primitives. The native handle type
comes from `lsplogstore` and uses real Arc/Weak ownership and a final release
callback. Host implementations must cancel native requests and workers when their
final task handle is released.

`UserTask.poll`, `ContactTask.poll` and `Worker.poll` retain native requests,
strong client captures, weak store handles and payloads across pending polls.
The three maintenance workers preserve contact-update ordering, authenticated
user refresh/sign-out behavior and explicit sign-out requests. Contact updates
preload missing users before any list mutation. Clear-contact barriers are
released only after the lists have been cleared. Contact request refcounts
decrease after RPC completion, including RPC failures; a client that cannot be
upgraded follows the source's earlier error branch.

`UserRef`, `ContactRef` and `OrganizationRef` share actual Arc allocations. Public
getters borrow or clone according to the Rust API. V indexed entries represent
organization configuration maps so borrowed configuration values can be returned
without unsafe map addressing. Configuration and permission payloads are typed
opaque serialized values owned by the external API boundary.

The source's username ordering, duplicate-name replacement, cancellation events,
cache behavior, plan fallback, organization selection, staff flags, usage limits
and strict signed-i32 HTTP parsing are implemented locally. The default build
has no simulated plan; V debug builds enable the source's `ZED_SIMULATE_PLAN`
override. Native networking and GUI integration require a Host implementation.
