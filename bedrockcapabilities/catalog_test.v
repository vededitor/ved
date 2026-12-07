module bedrockcapabilities

fn fixture_catalog(body string) CapabilityCatalog {
	wire := '{"amazon-bedrock":{"models":${body}}}'
	return parse(&wire) or { panic(err) }
}

fn test_profile_ids_and_borrowed_parts() {
	arn := 'arn:aws:bedrock:us-east-1:123:inference-profile/us.anthropic.claude-sonnet-4:0'.to_owned()
	assert *base_model_id(&arn) == 'anthropic.claude-sonnet-4:0'
	assert *profile_id(&arn) == 'us.anthropic.claude-sonnet-4:0'
	assert arn.starts_with('arn:')
	application := 'arn:aws:bedrock:x:y:application-inference-profile/abc'
	assert *base_model_id(&application) == application
	region := 'ca-central-1'
	assert geographies(&region) == ['ca', 'us']
	unknown := 'local.foo'
	assert split_profile_id(&unknown) == none
}

fn test_parse_validation_and_preserving_raw_cache() {
	body := '{"amazon-bedrock":{"models":{"bad":{"name":"Missing context"},"good":{"name":"Good","limit":{"context":100,"output":100},"custom":{"x":true}}}},"unrelated":{"models":{}}}'
	catalog, cache := parse_with_cache(&body) or { panic(err) }
	assert !catalog.is_empty()
	assert cache.contains('custom')
	assert !cache.contains('unrelated')
	good := 'good'
	model := catalog.describe(&good, &good)
	assert model.max_tokens == 100
	assert model.max_output_tokens == none
	assert model.supports_temperature
	invalid := '{"amazon-bedrock":{"models":{"a":{"name":"A","limit":{"context":0}}}}}'
	if _ := parse(&invalid) {
		assert false
	}
}

fn test_profile_priority_and_region_selection() {
	catalog := fixture_catalog('{"global.x":{"name":"Global","tool_call":true,"modalities":{"output":["text"]},"limit":{"context":100}},"us.x":{"name":"US","modalities":{"output":["text"]},"limit":{"context":200}},"ca.x":{"name":"Canada","modalities":{"output":["text"]},"limit":{"context":300}},"global.old":{"name":"Old","status":"deprecated","modalities":{"output":["text"]},"limit":{"context":50}}}')
	region := 'ca-central-1'
	local := catalog.models_for_region(&region, false)
	global := catalog.models_for_region(&region, true)
	assert local.len == 1 && local[0].request_id == 'ca.x'
	assert global.len == 1 && global[0].request_id == 'global.x'
	gov := 'us-gov-east-1'
	assert catalog.models_for_region(&gov, true).len == 0
	base := 'x'
	missing := 'xx.x'
	assert catalog.describe(&base, &missing).display_name == 'Canada'
	request := 'arn:aws:bedrock:a:b:inference-profile/us.x'
	model := catalog.model_for_request_id(&request) or { panic('missing') }
	assert model.id == request && model.base_model_id == 'x' && model.display_name == 'US'
}

fn test_thinking_effort_defaults_and_temperature() {
	catalog := fixture_catalog('{"anthropic.claude-sonnet-4:0":{"name":"Sonnet","reasoning":true,"reasoning_options":[{"type":"effort","values":["low","high","alien"]}],"limit":{"context":200}},"openai.gpt":{"name":"GPT","reasoning":true,"reasoning_options":[{"type":"effort","values":["none","low","high"]}],"limit":{"context":300}}}')
	id := 'anthropic.claude-sonnet-4:0'
	model := catalog.describe(&id, &id)
	thinking := model.thinking or { panic('thinking') }
	assert thinking.kind == .adaptive && thinking.default_effort == .high
	assert thinking.efforts == [.low, .high]
	assert !model.supports_temperature && model.supports_caching
	other := 'openai.gpt'
	other_model := catalog.describe(&other, &other)
	mode := other_model.thinking or { panic('thinking') }
	assert mode.kind == .reasoning && mode.default_effort == .low && mode.supports_none
	assert other_model.supports_temperature
	caps := catalog.capabilities(&other, &other) or { panic('caps') }
	assert caps.options().len == 1
}

fn test_budget_exception_and_unknown_fallback() {
	catalog := fixture_catalog('{"anthropic.claude-opus-4-5:0":{"name":"Opus","reasoning":true,"reasoning_options":[{"type":"effort","values":["high"]}],"tool_call":true,"limit":{"context":200000,"output":4096},"modalities":{"input":["image"]}}}')
	id := 'anthropic.claude-opus-4-5:0'
	model := catalog.describe(&id, &id)
	mode := model.thinking or { panic('thinking') }
	assert mode.kind == .budget && mode.budget_tokens == 4096
	assert model.supports_temperature && model.supports_images && model.supports_tool_use
	unknown := 'unknown.new'
	fallback := catalog.describe(&unknown, &unknown)
	assert fallback.max_tokens == 128000 && !fallback.foundation_model_known
	assert fallback.supports_tool_use && !fallback.supports_temperature
	llama := 'meta.llama3'
	assert !catalog.describe(&llama, &llama).supports_tool_use
}
