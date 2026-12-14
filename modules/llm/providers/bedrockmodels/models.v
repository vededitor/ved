// SPDX-License-Identifier: Apache-2.0
// Port of crates/bedrock/src/models.rs at 1ee5d079.
module bedrockmodels

pub enum BedrockAdaptiveThinkingEffort {
    high
    low
    medium
    xhigh
    max
}

pub fn (effort BedrockAdaptiveThinkingEffort) as_str() string {
    return match effort {
        .low { 'low' }
        .medium { 'medium' }
        .high { 'high' }
        .xhigh { 'xhigh' }
        .max { 'max' }
    }
}

pub fn (effort BedrockAdaptiveThinkingEffort) label() string {
    return match effort {
        .low { 'Low' }
        .medium { 'Medium' }
        .high { 'High' }
        .xhigh { 'XHigh' }
        .max { 'Max' }
    }
}

pub fn effort_from_value(value &string) ?BedrockAdaptiveThinkingEffort {
    return match *value {
        'low' { BedrockAdaptiveThinkingEffort.low }
        'medium' { BedrockAdaptiveThinkingEffort.medium }
        'high' { BedrockAdaptiveThinkingEffort.high }
        'xhigh' { BedrockAdaptiveThinkingEffort.xhigh }
        'max' { BedrockAdaptiveThinkingEffort.max }
        else { none }
    }
}

// Anthropic extended thinking with a token budget.
pub struct Budget {
pub:
    budget_tokens u64
}

// Anthropic adaptive thinking steered by an effort level. When
// always_on, the model rejects requests that turn thinking off.
pub struct Adaptive implements IClone {
pub:
    efforts []BedrockAdaptiveThinkingEffort
    default_effort BedrockAdaptiveThinkingEffort
    always_on bool
}

// Reasoning steered through reasoning.effort.
pub struct Reasoning implements IClone {
pub:
    efforts []BedrockAdaptiveThinkingEffort
    default_effort BedrockAdaptiveThinkingEffort
    supports_none bool
}

// How a Converse model reasons, which decides the
// additionalModelRequestFields sent with a request.
pub type ConverseThinking = Adaptive | Budget | Reasoning

const default_thinking_budget_tokens = u64(4096)

pub fn budget(budget_tokens ?u64) ConverseThinking {
    return Budget{budget_tokens: budget_tokens or { default_thinking_budget_tokens }}
}

// Adaptive thinking with the low, medium, high and max efforts,
// and xhigh for the models that accept it.
pub fn adaptive(supports_xhigh bool, always_on bool) ConverseThinking {
    mut efforts := [BedrockAdaptiveThinkingEffort.low, .medium, .high]
    if supports_xhigh { efforts << .xhigh }
    efforts << .max
    return Adaptive{efforts: efforts, default_effort: .high, always_on: always_on}
}

// Whether every response from the model carries reasoning.
pub fn (thinking &ConverseThinking) is_always_on() bool {
    return match thinking {
        Budget { false }
        Adaptive { thinking.always_on }
        Reasoning { !thinking.supports_none }
    }
}

// Rust borrows a slice; V exposes an independent copy of the scalar efforts.
pub fn (thinking &ConverseThinking) efforts() []BedrockAdaptiveThinkingEffort {
    return match thinking {
        Budget { []BedrockAdaptiveThinkingEffort{} }
        Adaptive { thinking.efforts.clone() }
        Reasoning { thinking.efforts.clone() }
    }
}

pub fn (thinking &ConverseThinking) default_effort() ?BedrockAdaptiveThinkingEffort {
    return match thinking {
        Budget { none }
        Adaptive { thinking.default_effort }
        Reasoning { thinking.default_effort }
    }
}

pub enum ConverseModelRoute {
    automatic
    pinned
}

// A model served by the Converse API on bedrock-runtime.
pub struct ConverseModel {
pub:
    // The id Zed stores for the model. For a model discovered through its
    // inference profiles this is the foundation model id, which stays the
    // same whichever profile requests are routed through.
    id string
    // The model id, inference profile id or ARN sent with each request.
    request_id string
    // The foundation model that request_id resolves to, as far as it is
    // known. Model-specific request handling is keyed on this.
    base_model_id string
    // Established by the listing or public catalog, never inferred from an id's shape.
    foundation_model_known bool
    route ConverseModelRoute
    display_name string
    max_tokens u64
    // The output limit, when known. Without one, requests leave the limit to
    // Bedrock, which applies its own default.
    max_output_tokens ?u64
    default_temperature ?f32
    // Whether the model accepts a temperature at all.
    supports_temperature bool
    supports_tool_use bool
    supports_images bool
    supports_caching bool
    thinking ?ConverseThinking
    // A settings entry may disable optional thinking while retaining the
    // model's wire mode so the request can send its explicit off value.
    thinking_disabled bool
}

// The wire protocol used to talk to a MantleModel on the bedrock-mantle endpoint.
pub enum MantleProtocol {
    // The OpenAI Chat Completions API (/chat/completions).
    chat_completions
    // The OpenAI Responses API (/responses).
    responses
}

// A model served by the bedrock-mantle endpoint's OpenAI-compatible APIs.
pub struct MantleModel implements IClone {
pub:
    name string
    known_foundation_model_id ?string
    display_name_value ?string
    max_tokens u64
    max_output_tokens_value ?u64
    protocol_value MantleProtocol
    supports_tools_value bool
    supports_images_value bool
    supports_thinking_value bool
}

// The model id Zed uses internally (also used as the name in settings).
pub fn (model &'a MantleModel) id['a]() &'a string { return &model.name }

// The model id as expected in Bedrock Mantle request bodies, e.g. openai.gpt-5.5.
pub fn (model &'a MantleModel) request_id['a]() &'a string { return &model.name }

pub fn (model &MantleModel) display_name() string {
    return model.display_name_value or { model.name.clone() }
}

// Which OpenAI-compatible API this model must be called through.
pub fn (model &MantleModel) protocol() MantleProtocol { return model.protocol_value }
pub fn (model &MantleModel) max_token_count() u64 { return model.max_tokens }
pub fn (model &MantleModel) max_output_tokens() u64 { return model.max_output_tokens_value or { u64(4096) } }
pub fn (model &MantleModel) supports_tools() bool { return model.supports_tools_value }
pub fn (model &MantleModel) supports_images() bool { return model.supports_images_value }
pub fn (model &MantleModel) supports_thinking() bool { return model.supports_thinking_value }
