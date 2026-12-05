// SPDX-License-Identifier: GPL-3.0-or-later
module ollamaprovider

// Exact source comments retained from the pinned Rust production sections.

// Upstream line 107
// Always try to fetch models - if no API key is needed (local Ollama), it will work

// Upstream line 108
// If API key is needed and provided, it will work

// Upstream line 109
// If API key is needed and not provided, it will fail gracefully

// Upstream line 125
// As a proxy for the server being "authenticated", we'll check if its up by fetching the models

// Upstream line 137
// Since there is no metadata from the Ollama API

// Upstream line 138
// indicating which models are embedding models,

// Upstream line 139
// simply filter out models with "-embed" in their name

// Upstream line 178
// Rate-limit capability fetches

// Upstream line 179
// since there is an arbitrary number of models available

// Upstream line 258
/// Every model this provider offers, keyed by id: the fetched list when

// Upstream line 259
/// auto-discovery is on, with settings entries merged over it.

// Upstream line 283
/// The current configuration of `model`, if this provider still offers it.

// Upstream line 413
// Only send stop tokens if explicitly provided. When empty/None,

// Upstream line 414
// Ollama will use the model's default stop tokens from its Modelfile.

// Upstream line 415
// Sending an empty array would override and disable the defaults.

// Upstream line 477
// We shouldn't try to select default model, because it might lead to a load call for an unloaded model.

// Upstream line 478
// In a constrained environment where user might not have enough resources it'll be a bad UX to select something

// Upstream line 479
// to load by default.

// Upstream line 484
// See explanation for default_model.

// Upstream line 596
// We need to create a ToolUse and Stop event from a single

// Upstream line 597
// response from the original stream

// Upstream line 742
// url changes can cause the editor to be displayed again

// Upstream line 1164
// Models whose advertised values can't turn thinking on (e.g. only `"none"`)

// Upstream line 1165
// are treated as non-thinking

// Upstream line 1217
// A "none" level disables thinking, so the picker shouldn't offer it while thinking is on.

// Upstream line 1218
// Ollama still accepts it, so requests pass it through unchanged.
