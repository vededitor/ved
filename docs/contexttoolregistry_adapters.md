# Context-server tool registry ownership translation

Rank 560 translates all 23 production functions and preserves all ten original
production comments from `context_server_registry.rs`.

The registry owns the server store, subscription and per-server sorted tools and
prompts. Tools retain shared store owners; load tickets capture weak registry
liveness and generation identifiers. Replacing or dropping a registered load
cancels its native lease once, even while a caller retains a shared ticket.
Custom server destruction then releases cached tool owners, load owners and
subscriptions. Initialization and notification callbacks consume the temporary
load owner returned to them after the registry retains its shared task.
Duplicate tool and prompt names keep the last response value before name sorting.
Stale or removed-server completions cannot
repopulate the registry. Successful loads emit the appropriate event; failed
loads clear cached values without emitting a success event. Server-stop events
remove registrations and notify consumers.

Tool execution begins third-party authorization before receiving input, awaits
authorization before dispatch, handles cancellation, reports error text, preserves
text/image call content, converts model images and skips unsupported content.
Collapsed titles inline only a single string argument, truncate Unicode scalar
values at 120 characters and use the existing markdown escaping implementation.
Prompt requests omit an empty argument map.

`RegistryHost` declares server lookup, subscription and native task creation.
Completion/failure methods and handle_tools_changed_notification are the event-loop
entry points for the missing GPUI executor; failures and content warnings retain
the source diagnostics.
`ToolHost` defines one-shot input/authorization, cancellable MCP requests, image
conversion, prompt retrieval and the native trace-level logger. Schema normalization delegates through the typed
`NormalizeSchema` boundary after installing the source's empty-object defaults.
Unavailable normalization fails explicitly. Public registry enumeration produces
an owning `ServerSnapshot` with an `entries` array and cloned Arc handles, so callers cannot retain raw references
into a subsequently changed registry.

Tests cover sorted reloads, duplicate replacement, native cancellation, stale and
failed replies, removal, exact shared-owner counts, native store release on scope
exit after automatic initialization/event reloads, and weak-registry expiry,
Unicode titles, authorization order, cancellation, response filtering and schema
defaults. Imported ownership fixtures exercise owning tool definitions.
