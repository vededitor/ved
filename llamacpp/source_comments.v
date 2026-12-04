// SPDX-License-Identifier: GPL-3.0-or-later
// Complete production comment ledger from crates/language_models/src/provider/llama_cpp.rs.
// Pinned source: 1ee5d079e0c70319134f3579db345be210b808bb.
// V methods, ownership guards, and coroutine frames are recorded in the translation map.
module llamacpp

// Source line 44
// How long to wait before reconnecting to `/models/sse` after the stream ends.
// Source line 47
// Context length assumed for an unloaded router model (it can't be probed
// Source line 48
// without loading it). Generous so early messages work; re-discovery refines
// Source line 49
// it once the model loads.
// Source line 64
// Live capabilities shared with [`State`] (see [`LiveCapabilities`]).
// Source line 66
// Live model-load progress shared with [`State`] (see [`LoadingProgress`]).
// Source line 78
// Router-mode task on `/models/sse`; re-runs discovery as models load/unload.
// Source line 80
// Same `Arc` as the provider's; re-discovery keeps these cells in sync.
// Source line 82
// Same `Arc` as the provider's; the event stream updates it as a model loads.
// Source line 103
// Drop the event stream so it reconnects with the new key (re-fetch
// Source line 104
// below restarts it).
// Source line 140
// A refused connection means the server isn't running yet, not an error.
// Source line 176
// Models the server reports as loading, used below to prune stale
// Source line 177
// progress labels by reconciling against the live listing (a preempted
// Source line 178
// load or missed SSE event can skip the terminal event).
// Source line 186
// Router mode: metadata comes from `/v1/models`. We probe
// Source line 187
// `/props` only for loaded models so listing never triggers a
// Source line 188
// load; unloaded models use the listing's hints and overrides.
// Source line 216
// Single-model mode: one `/props` call describes the loaded model.
// Source line 239
// Drop progress labels for models no longer loading, so a stale
// Source line 240
// "Loading …" can't stick after a preempted load or missed event.
// Source line 242
// Router mode loads models on demand: subscribe so capabilities
// Source line 243
// self-correct as they load/unload. Start it once (events trigger
// Source line 244
// re-discovery, not a re-spawn); single-model mode needs no stream.
// Source line 257
// Subscribes to `/models/sse` and re-runs discovery as models load, unload,
// Source line 258
// or the list changes, so capabilities stay current. Reconnects if the stream
// Source line 259
// drops; on builds without `/models/sse` the refresh is simply skipped.
// Source line 295
// Loading-progress tick: record it for the selector (no
// Source line 296
// re-discovery). `cx.notify()` drives `ProviderStateChanged`.
// Source line 314
// Terminal load/unload (or list change): drop the
// Source line 315
// progress label and re-discover to refresh capabilities.
// Source line 327
// Endpoint missing (older build) or connection failed; retry after a backoff.
// Source line 372
// Capabilities that only become known once a router model loads. Re-discovery
// Source line 373
// updates them in a shared map, which each request reads when it is bound, so
// Source line 374
// a request uses the model's real values as soon as it has loaded. Image
// Source line 375
// support is available from `/v1/models` hints, so it is not tracked here.
// Source line 393
// Live capabilities keyed by model name, shared by the provider and its state.
// Source line 396
// Model name → load-status label (e.g. `"Loading weights 42%"`) while a router
// Source line 397
// model loads, shared so the model selector can show progress. Absent once loaded.
// Source line 400
// Locks for reading, recovering instead of panicking on a poisoned lock. The
// Source line 401
// critical sections are infallible map ops, so poisoning is unreachable anyway.
// Source line 406
// Locks for writing; see [`read_recover`].
// Source line 412
// The exact set of models `provided_models` exposes: discovery merged with the
// Source line 413
// `available_models` and `context_window` overrides. Shared with re-discovery.
// Source line 436
// Updates the shared capability map from the effective models, so requests
// Source line 437
// for a model held by an open conversation observe the new values.
// Source line 445
// Builds a model from a `/v1/models` entry, refined by `/props` when the model
// Source line 446
// is loaded. An unloaded router model can't be probed, so we assume optimistic
// Source line 447
// capabilities and let re-discovery refine them on load.
// Source line 454
// Trust `/props` when present. Without it, assume tools for an unloaded model
// Source line 455
// (re-discovery corrects on load) but not for a loaded model whose probe failed.
// Source line 473
// Friendly display name from a model id, which is often a `.gguf` file path.
// Source line 516
// Drop the event stream so it reconnects against
// Source line 517
// the new URL (re-auth below restarts it).
// Source line 546
// Discover eagerly so a running server is picked up without opening settings.
// Source line 569
// Every model this provider offers, keyed by id; see [`compute_effective_models`].
// Source line 577
// The model's live capabilities, or `model`'s own if the map lacks it.
// Source line 592
// Surface load progress in the display name so it shows wherever the
// Source line 593
// model is named, without provider-agnostic UI changes. The agent
// Source line 594
// rebuilds the name on `ProviderStateChanged`, which our ticks emit.
// Source line 619
// The current configuration of `model` and its live capabilities, if
// Source line 620
// this provider still offers it.
// Source line 690
// No default model: in router mode it could trigger an expensive load of
// Source line 691
// an unloaded model on a constrained machine.
// Source line 696
// See explanation for default_model.
// Source line 703
// Refresh the shared capability map so open conversations pick up settings changes.
// Source line 918
// Only send `tool_choice` with actual tools; some OpenAI-compatible servers
// Source line 919
// reject it otherwise.
// Source line 934
// Without an explicit limit, preserve the server's `n_predict` default.
// Source line 941
// llama.cpp models often ship recommended sampler settings, so override
// Source line 942
// temperature only when the request sets one.
// Source line 1102
// A URL change can cause the editor to be shown again.
