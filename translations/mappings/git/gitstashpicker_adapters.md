# Stash picker translation boundaries

All 27 production functions and both action documentation comments are translated. Construction preserves initial loading, repository change observation, modal versus embedded behavior, footer configuration, focus sharing, and picker-dismiss forwarding. InitialLoad and MatchTask own their snapshots and query text, retain only weak target identities, and apply results only to the matching live picker.

Fuzzy searching uses the existing translated fuzzymatcher implementation with smart-case disabled, length penalization enabled, empty prefixes, descending candidate IDs for equal nonempty-query scores and a maximum of 10,000 results. Empty queries preserve stash order. Selection is clamped after asynchronous completion, and last_query changes only when the source would apply a completed search. Missing data returns an inactive task.

Repository operations are typed queued OperationTask values carrying a real repository Arc. The native repository adapter executes drop/pop/apply. OperationResult retains the source's error layers: drop propagates both awaited layers; pop/apply use the single awaited error layer. The host must place each operation's native result at the corresponding layer. Prompt titles and details, dismissal order, captured row indexes, selected-index dispatch for Pop, and footer propagation behavior are implemented locally.

Rendered rows and footers preserve IDs, highlights, icon roles, branch/date formatting, tooltips, button order, key bindings, spacing and hover visibility. Timestamp/date formatting is an explicit external hook. Git commit opening receives the stash OID, stash index, weak repository, and weak workspace.

Subscription leases call host-supplied release hooks and hold weak callback identities. Runtime queues are the native scheduling/event boundary, not an already-completed simulation of Git or GPUI. The host drains initial/search/operation tasks, discards superseded searches according to the external Picker task-cancellation contract, routes picker-dismiss bindings, and unregisters native subscriptions on lease release. Dropping an owned MatchTask releases its snapshot without applying it. Any native hook closure environment remains host-managed through its last invocation.

Tests cover asynchronous snapshots, missing repositories, fuzzy index mapping, selection clamping, callback/index distinctions, operation errors, embedded configuration, repository refresh and weak expiry. Ownership fixtures exercise a genuine repository Arc transfer through the list constructor.
