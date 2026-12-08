// SPDX-License-Identifier: GPL-3.0-or-later
module llamacppclient

/// A model exposed to the rest of Zed, after merging API discovery with
/// user-configured overrides.
/// Asks the server to include a final `usage` chunk in the stream.
/// Response of `GET /v1/models`.
///
/// In single-model mode `data` has exactly one entry describing the loaded
/// model; in router mode it lists every model the server knows about.
/// Present in single-model mode; carries context information.
/// Present in router mode; reports the modalities the model accepts.
/// Present in router mode; reports whether the model is currently loaded.
/// Whether this entry came from a server running in router mode.
/// Whether the model is loaded and can be probed for capabilities without
/// triggering a (potentially expensive) load.
/// Whether the model is currently loading, so a progress label applies.
/// The runtime per-slot context size.
/// The context size the model was trained with.
/// One of `loaded`, `loading`, `unloaded`, `downloading`, `downloaded`, `sleeping`.
/// Response of `GET /props`, describing the loaded model.
/// The runtime context length the loaded model was configured with.
/// llama.cpp's `/props` reports both of these keys, so we read them into
/// separate fields (aliasing one to the other would be a serde duplicate-field
/// error) and treat either being true as tool support. `supports_tools` is the
/// older name; some builds report only one of the two.
/// An event from the router's `/models/sse` feed, which the provider subscribes
/// to so model capabilities stay current as models load and unload. `model` is
/// `*` for events that aren't about a single model (e.g. the list reloading).
/// Present on an `unloaded` status; non-zero means the model failed to load.
/// Present on a `loading` status, reporting per-stage load progress.
/// Per-stage load progress carried by a `loading` event. A model loads its
/// stages in order (the text model, plus an optional draft and/or multimodal
/// projector), each reporting a `0.0..=1.0` fraction.
/// A human label for the stage currently loading, matching the llama.cpp
/// WebUI's labels. We report the current stage's own `value` rather than a
/// blended overall percentage (as the WebUI does), so each stage runs
/// `0→100%` and the label says which stage it is.
/// The full load-status label shown in the model selector, e.g.
/// `"Loading weights 42%"`: the current stage plus its own progress rounded
/// to a percentage.
/// Whether this event means the set of models or their loaded state changed,
/// so the provider should re-run discovery. Intermediate `loading` progress
/// ticks return `false` — only terminal load/unload and list changes matter.
/// The non-zero exit code of a failed load, if this event reports one.
/// This event's load progress if it is a loading event carrying usable stage
/// data, else `None`.
// The server also emits bare stage-transition markers (e.g.
// `{"stage": "mmproj_model"}`) with no `stages`/`current`/`value`. Skip
// them so the indicator holds its last value rather than dropping to 0%.
/// Lists the models the server is serving via `GET /v1/models`.
/// Fetches `GET /props` to discover the loaded model's capabilities.
///
/// In router mode `model` selects which model instance to query; passing
/// `None` queries the single loaded model in single-model mode.
// Router-mode `/props` takes a `model` query parameter selecting which
// instance to describe. Model ids contain `/` and `:` (e.g.
// `unsloth/Qwen3.5-2B-GGUF:Q4_1`), so the value is URL-encoded.
/// Opens the router's `GET /models/sse` event stream. Each item is one parsed
/// event; the stream ends when the connection closes. Only available on builds
/// that expose `/models/sse` (router mode).
// Each event is a single `data:` line carrying the JSON envelope;
// other SSE lines (comments, blank separators) are ignored.
