# Notification store translation adapters

## Source and behavior

`crates/notifications/src/notification_store.rs` at `1ee5d079e0c70319134f3579db345be210b808bb`, rank 879. All 19 production functions and the production comment are mapped.

The port preserves newest-first indexing, before-ID pagination, reconnect clearing/notification, disconnect notification, the response.done assignment before hydration, invalid message filtering, ordered user hydration, clear_old/includes_first behavior, exact splice ranges and event order, and summary dimensions. In particular, an insertion before an existing cursor item does not emit NewNotification; an append after the cursor is exhausted does. An empty decoded batch leaves old content and options untouched, matching the early source return.

## Ownership and lifetime

StoreHandle clones share the actual locked NotificationStore in sync.arc.Arc[StoreCore]. Replacing the App global releases only that owner; external handles keep data and subscriptions alive. Watchers and message handlers receive Weak references. Registration drop signals cancellation and drops its shared atomic gate. StoreCore drop explicitly clears resources under its lock. LoadTask owns its client and weak target, upgrades a strong store lease for execution, and is consumed through a by-value helper. notification_at returns an independent owned snapshot instead of a reference that could escape a shared-state lock.

The mutable store uses a shared lock inside Arc, following the existing gpuiapp ownership pattern. The host never receives a raw mutable reference. Native callbacks should first call upgrade on their Weak target and then invoke the corresponding handle method. The snapshot returned by notification_at may outlive the store; unlike the Rust borrowed projection it does not prevent later mutations.

## Missing sibling and native services

Host supplies connection watching, new/delete message subscriptions, GetNotifications transport, and UserStore hydration. Registration.active is a shared cancellation gate: a native adapter retains a clone, must stop delivering when false, and unregisters the native resource. Weak targets independently prevent delivery to a destroyed store. The host must schedule owned LoadTask values and call their run method; transport invocation occurs at task execution in this standalone adapter, rather than constructing a native RPC future at task creation. Failures propagate as V results.

WireNotification is a typed protobuf adapter: malformed/unknown RPC payloads are represented by none. Timestamp conversion preserves the u64-to-i64 cast and the standard time 0.3 year range (-9999 through 9999); the pinned workspace enables no large-dates feature. Native protobuf and timestamp decoding can replace this leaf adapter.

SumTree storage is represented by a sorted array and forward cursor. The same ordered input precondition, splice result, range/count values and event rules are preserved; tree balancing and logarithmic lookup performance are not provided by this adapter. Context records owned events and notify calls for the GPUI host to deliver.

## Validation

Unmodified V 0.5.3 `cd4d5e103842111e1f0c6f21e4f653c71c4e7b2d` passes production `-ownership -gc none -no-skip-unused -W -shared`, five behavior groups, an imported positive control and an expected moved-owner rejection. Behavioral checks cover splice/event edge cases, pagination, invalid entries, user hydration failures, global replacement retaining old state, final-release cancellation, Weak expiry, dropped load tasks and all summary dimensions. Native network/desktop integration remains an adapter responsibility.
