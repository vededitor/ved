# Auto-update UI boundaries

The rank 861 translation implements thirteen production functions and retains
three comments. An owning Application holds subscriptions, pending work and
notification presentations. Workspaces are weak callback targets; update and
release-note tasks retain their required clients, requests and native leases.

V implements release-channel routing, version normalization, announcement gates,
notification text and actions, dismissal persistence, size constraints, and
notification-flag read/show/clear sequencing. A retained notification template
serves future workspaces, and dismissal clears presentations across workspaces.
The release-note path preserves Markdown lookup, HTTP and body handling,
including ignored partial-read errors, buffer/editor/preview creation and every
failure-notification branch.

The Host provides GPUI scheduling, window operations, native updater state,
HTTP, language lookup, buffers, Markdown preview, settings persistence, telemetry
and URLs. Missing operations fail explicitly. Fourteen behavior groups exercise
channels, failure stages, workspace loss between waits, global presentation
semantics, flag ordering, cancellation and final focus/presentation release.
Temporary workspace lists and callback upgrades are explicitly released where
the current backend omitted implicit cleanup. Tests do not contact a release
server or launch a native editor window.
