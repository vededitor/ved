# Git picker

All 26 production functions are translated, with lazy branch/stash construction,
cached child entities, filtered dismissal subscriptions, cycling and explicit
tab activation, focus routing, branch-filter and delete actions, stash actions,
modifier forwarding, context-sensitive action lists and popover dismissal rules.
The source's four workspace registrations are returned as typed registrations;
the embedding workspace mounts `open_with_tab` through its modal toggle API.

`Services` represents external BranchList/StashList/GPUI operations. Native
implementations create lists from the owned `ListRequest`, wire the subscription
callback to `child_dismissed`, and mount render models. Missing action/list
services fail explicitly. Render models include the tab labels/tooltips, focus
owners, source key contexts, dimensions, elevation and native active list.

Workspace handles are real `sync.arc.Weak` references; repository and list/focus
entities use `sync.arc.Arc` with required native release callbacks. List requests
retain the repository and weak workspace exactly as the source embedded lists
do. Subscriptions have unique Drop cleanup. Getters borrow receivers, retained
child views clone Arc ownership, and constructors consume their input owners.
The ownership tests verify that dropping a picker and its returned child handle
expires the child allocation without keeping the workspace strongly alive.
