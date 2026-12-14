# Prediction runner adapters

`Runner` retains actual Arc ownership of application service callbacks and caches
client initialization/authentication once for its host lifetime. The host keeps
one runner for the application and serializes its mutable calls, matching the
source global caches. Native async scheduling is at the adapter boundary.

Typed services provide project loading, LSP retrieval, prompt formatting, edit
prediction store calls, debug events, parsing, HTTP, file writes/symlink updates,
batch cache operations and progress. Missing services return errors. Debug
events accompany each store response; the host orders them before resolving
that request. This keeps repetition attribution deterministic without copying
mutable example ownership across threads.

The implementation retains existing-result/provider selection, teacher routing,
first-client batching mode, seeds, cache-only requests, raw response filtering,
per-prediction parser failures, Baseten HTTP construction/status checking/prefill,
batch waiting and selective reprocessing. Provider models are typed local counterparts. `Format` is an opaque, copyable
native format identifier (zero is the host default), matching the existing
`predictioncli` adapter convention. The host supplies the exact native
`ZetaFormat` display spelling through `Services.format_name`; Baseten lowercases
that spelling to build its environment URL, without guessing format names. `prepare_run` must create the run directory,
remove only an existing latest symlink and create the platform-specific new link.
