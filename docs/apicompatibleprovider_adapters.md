# API-compatible provider state/configuration (rank 922)

Provider IDs and credentials retain shared identity through Arc; view/state
clones share one state allocation. Settings are generic cloneable values with
`api_url`, compared before updates; stored replacements are consumed. The
existing `apikeystate` translation implements credential storage/loading and
URL-change behavior, including environment-variable keys and pending task
ownership. This module does not duplicate or mock that state machine.

`Runtime[S]` connects unresolved GPUI global/entity subscriptions, settings
resolution, environment lookup, detached store-task scheduling, error logging,
and persisted provider removal. Settings observers retain Weak state; destroyed
entities cannot be revived. A host must invoke `SettingsObserver.changed` on
settings updates, forward state notifications to its observed views, drive
credential hosts until completion, and persist removal from both compatible
provider maps. `remove_provider_entries` supplies the concrete map mutation.
`authentication_result` bridges the existing API-key adapter's completion handle
to its host error result (including CredentialsNotFound).

The configuration view implements loading lifetime, empty/trimmed input rules,
editor clearing, save/reset/remove commands, environment-specific text/tooltips,
and the complete render tree. The `Element` tree retains concrete style/layout,
labels/icons and event actions; a native renderer must attach these to the view
and dispatch actions. `poll_loading` drives completion and clears loading state.
The optional native UI/window attachment is a typed adapter, not an assertion of
full desktop integration. No source logic is replaced by successful no-op calls.
