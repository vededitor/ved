// SPDX-License-Identifier: GPL-3.0-or-later
module googleaiclient

// Google's model catalog reports token limits and whether a model thinks, but not the facts
// below. Update these lists when Google releases or retires models.

/// Catalog entries Zed doesn't offer: models that produce media or serve specialized APIs,
/// and `-latest` aliases, which silently retarget to models already listed by version.
///
/// Matched by ID segment so that new versions of these families stay excluded.
pub fn is_excluded_model(model_id &string) bool {
	for segment in model_id.split('-') {
		if segment in ['latest', 'image', 'banana', 'tts', 'audio', 'live', 'transcribe',
			'customtools', 'computer', 'robotics', 'research', 'omni', 'embedding'] { return true }
	}
	return false
}

/// Models that budget thinking in tokens rather than accepting thinking levels.
pub fn uses_thinking_budget(model_id &string) bool {
	return *model_id in ['gemini-2.5-pro', 'gemini-2.5-flash', 'gemini-2.5-flash-lite']
}

/// Thinking-budget models whose thinking can be turned off with a zero budget.
pub fn supports_disabling_thinking(model_id &string) bool {
	return *model_id in ['gemini-2.5-flash', 'gemini-2.5-flash-lite']
}

/// Models that take tool result media as sibling parts of the function response.
///
/// Google documents media nested under `functionResponse.parts` for Gemini 3 and later, which
/// reject sibling media with "Requests ending with a model turn are not supported".
pub fn uses_sibling_function_response_media(model_id &string) bool { return uses_thinking_budget(model_id) }

/// Models that can keep generating past one response's output limit when the client resends the
/// request with the `continuationToken` the previous response ended with.
///
/// See <https://ai.google.dev/gemini-api/docs/long-decode>.
pub fn supports_long_decode(model_id &string) bool {
	return *model_id in ['gemini-4-carbon', 'gemini-4-argon', 'gemini-4-neon', 'gemini-4-hydrogen']
}

/// Level-based models that accept `MINIMAL`; the others reject it and start at `LOW`.
pub fn supports_minimal_thinking(model_id &string) bool {
	return *model_id in ['gemini-3-flash-preview', 'gemini-3.5-flash', 'gemini-3.5-flash-lite', 'gemini-3.6-flash']
}

/// The most thinking a level-based model accepts. Only some models go past `HIGH`.
pub fn highest_thinking_level(model_id &string) ThinkingLevel {
	return if *model_id in ['gemini-4-hydrogen', 'gemini-4-neon'] { .xhigh } else { .high }
}

/// The thinking level Zed selects for a level-based model until the user picks another.
pub fn default_thinking_level(model_id &string) ThinkingLevel {
	return match *model_id {
		'gemini-3.5-flash-lite' { .minimal }
		'gemini-3-flash-preview', 'gemini-3.1-pro-preview', 'gemini-4-hydrogen', 'gemini-4-neon' { .high }
		else { .medium }
	}
}

/// The least thinking a model accepts, sent when a request asks for none but the model can't
/// turn thinking off. `None` for thinking-budget models.
pub fn lowest_thinking_level(model_id &string) ?ThinkingLevel {
	if uses_thinking_budget(model_id) { return none }
	if supports_minimal_thinking(model_id) { return ThinkingLevel.minimal }
	return ThinkingLevel.low
}

/// Whether the ID has a version after `gemini-`, as in `gemini-3.1-pro-preview`.
///
/// Every Gemini text model is versioned. Unversioned IDs such as `gemini-flash-latest` or
/// `gemini-nano-banana-2.1` are aliases or other model families, so Zed doesn't offer them.
pub fn is_versioned_model(model_id &string) bool {
	if !model_id.starts_with('gemini-') { return false }
	rest := (*model_id)[7..]
	separator := rest.index('-') or { return false }
	for part in rest[..separator].split('.') {
		if part.len == 0 { return false }
		for byte in part.bytes() { if !byte.is_digit() { return false } }
	}
	return true
}

/// Builds a model from a catalog entry, or `None` if Zed doesn't offer it.
pub fn model_from_listed(entry ListModelEntry) ?Model {
	if !entry.name.starts_with('models/') { return none }
	id := entry.name[7..]
	if 'generateContent' !in entry.supported_generation_methods { return none }
	if !is_versioned_model(&id) || is_excluded_model(&id) { return none }
	input := entry.input_token_limit or { return none }
	output := entry.output_token_limit or { return none }
	if input == 0 || output == 0 { return none }
	mut levels := []ThinkingLevel{}
	mut default_level := ?ThinkingLevel(none)
	if entry.thinking && !uses_thinking_budget(&id) {
		lowest := lowest_thinking_level(&id) or { ThinkingLevel.low }
		highest := highest_thinking_level(&id)
		for level in [ThinkingLevel.minimal, .low, .medium, .high, .xhigh] {
			if int(level) >= int(lowest) && int(level) <= int(highest) { levels << level }
		}
		default_level = default_thinking_level(&id)
	}
	return Model{
		id: id.clone()
		display_name: if entry.display_name.present { entry.display_name.value.clone() } else { id.clone() }
		max_input_tokens: input
		max_output_tokens: output
		mode: GoogleModelMode{ kind: if entry.thinking { .thinking } else { .default_mode } }
		supported_thinking_levels: levels
		default_thinking_level: default_level
	}
}

pub fn (model &Model) supports_thinking() bool { return model.mode.kind == .thinking }

/// Whether the model accepts requests that turn off reasoning entirely.
pub fn (model &Model) supports_disabling_thinking() bool { return supports_disabling_thinking(&model.id) }

pub fn validate_generate_content_request(request &GenerateContentRequest) ! {
	if request.model.is_empty() { return error('Model must be specified') }
	if request.contents.len == 0 { return error('Request must contain at least one content item') }
	for content in request.contents {
		if content.role == .user {
			if content.parts.len == 0 { return error('User content must contain at least one part') }
			break
		}
	}
}
