# Active call adapters

The active-call state machine owns room/incoming-call snapshots and retains the
native client services through `sync.arc.Arc`. Project location uses actual
`arc.Weak`, and owned `OneAtATime` cancellation guards use reference-counted
atomic flags. A dropped guard or replacement operation cancels the task before
its callback executes; the task also checks cancellation after completion.

Native GPUI entities, room/network operations, user loading, subscriptions,
telemetry and audio are typed services. `window_activation`,
`active_workspace_changed`, `room_observed` and `SharedScreen.observe` are the
callbacks the host wires into those subscriptions. Native task scheduling is
outside this module; `begin_join_channel`/`finish_join` let a host keep tasks
pending and cancel superseded joins. Convenience join/accept methods run the
adapter to completion. The host retains one active call and supplies the
borrowed `Registry` for global access; global references carry explicit V
lifetimes. `room()` returns an owned snapshot because V cannot borrow the
payload of an optional value as a stable public reference.

`begin_invite` returns an owned task while releasing the mutable active-call
borrow. The first task creates the room; concurrent invite tasks retain Arc
clones of one single-assignment creation result. The host resolves the first
task, calls `finish_invite` to install the room and its location, and then the
shared result releases all waiters. Every waiter shares its initial project
and calls its own user against that same native room ID. Creation and setup
errors are cached and reach every waiter. The host calls
`finish_invite_failure` for failed resolutions to clear pending invite state.
The `invite` convenience function executes those stages synchronously.
