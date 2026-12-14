module bedrockmodels

// Source-comment reference for rank 1132.
// Upstream: crates/bedrock/src/models.rs
// Revision: 1ee5d079e0c70319134f3579db345be210b808bb
// Original prose retained as V comments for review. Rust examples, if present,
// are references, not executable V; implementation adaptations are in the port.

// L47: How a Converse model reasons, which decides the
// L48: `additionalModelRequestFields` sent with a request.
// L51: Anthropic extended thinking with a token budget.
// L53: Anthropic adaptive thinking steered by an effort level. When
// L54: `always_on`, the model rejects requests that turn thinking off.
// L60: Reasoning steered through `reasoning.effort`.
// L77: Adaptive thinking with the `low`, `medium`, `high` and `max` efforts,
// L78: and `xhigh` for the models that accept it.
// L96: Whether every response from the model carries reasoning.
// L128: A model served by the Converse API on `bedrock-runtime`.
// L131: The id Zed stores for the model. For a model discovered through its
// L132: inference profiles this is the foundation model id, which stays the
// L133: same whichever profile requests are routed through.
// L135: The model id, inference profile id or ARN sent with each request.
// L137: The foundation model that `request_id` resolves to, as far as it is
// L138: known. Model-specific request handling is keyed on this.
// L140: Established by the listing or public catalog, never inferred from an id's shape.
// L145: The output limit, when known. Without one, requests leave the limit to
// L146: Bedrock, which applies its own default.
// L149: Whether the model accepts a `temperature` at all.
// L155: A settings entry may disable optional thinking while retaining the
// L156: model's wire mode so the request can send its explicit off value.
// L160: The wire protocol used to talk to a [`MantleModel`] on the `bedrock-mantle` endpoint.
// L164: The OpenAI Chat Completions API (`/chat/completions`).
// L167: The OpenAI Responses API (`/responses`).
// L171: A model served by the `bedrock-mantle` endpoint's OpenAI-compatible APIs.
// L186: The model id Zed uses internally (also used as the `name` in settings).
// L191: The model id as expected in Bedrock Mantle request bodies, e.g. `openai.gpt-5.5`.
// L200: Which OpenAI-compatible API this model must be called through.
