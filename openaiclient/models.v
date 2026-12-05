// SPDX-License-Identifier: GPL-3.0-or-later
module openaiclient

pub enum ModelKind {
	four
	four_omni_mini
	o3
	five
	five_mini
	five_nano
	five_point_one
	five_point_two
	five_point_three_codex
	five_point_four_nano
	five_point_four_mini
	five_point_four
	five_point_four_pro
	five_point_five
	five_point_five_pro
	five_point_six_sol
	five_point_six_terra
	five_point_six_luna
	six_astra
	six_sol
	six_luna
	six_point_one_sol
	six_point_one_terra
	custom
}

pub struct CustomModel implements IClone {
pub:
	name                      string
	display_name              ?string
	max_tokens                u64
	max_output_tokens         ?u64
	max_completion_tokens     ?u64
	reasoning_effort          ?ReasoningEffort
	supports_chat_completions bool = true
	supports_images           bool = true
}

pub struct Model implements IClone {
pub:
	kind   ModelKind = .five_point_six_sol
	custom CustomModel
}

pub fn default_supports_chat_completions() bool { return true }

pub fn default_supports_images() bool { return true }

pub fn default_model() Model { return Model{} }

pub fn default_fast() Model { return Model{ kind: .five_point_six_luna } }

pub fn model_from_id(id &string) !Model {
	return match *id {
		'gpt-4' { Model{ kind: .four } }
		'gpt-4o-mini' { Model{ kind: .four_omni_mini } }
		'o3' { Model{ kind: .o3 } }
		'gpt-5' { Model{ kind: .five } }
		'gpt-5-mini' { Model{ kind: .five_mini } }
		'gpt-5-nano' { Model{ kind: .five_nano } }
		'gpt-5.1' { Model{ kind: .five_point_one } }
		'gpt-5.2' { Model{ kind: .five_point_two } }
		'gpt-5.3-codex' { Model{ kind: .five_point_three_codex } }
		'gpt-5.4-nano' { Model{ kind: .five_point_four_nano } }
		'gpt-5.4-mini' { Model{ kind: .five_point_four_mini } }
		'gpt-5.4' { Model{ kind: .five_point_four } }
		'gpt-5.4-pro' { Model{ kind: .five_point_four_pro } }
		'gpt-5.5' { Model{ kind: .five_point_five } }
		'gpt-5.5-pro' { Model{ kind: .five_point_five_pro } }
		'gpt-5.6-sol' { Model{ kind: .five_point_six_sol } }
		'gpt-5.6-terra' { Model{ kind: .five_point_six_terra } }
		'gpt-5.6-luna' { Model{ kind: .five_point_six_luna } }
		'gpt-6-astra' { Model{ kind: .six_astra } }
		'gpt-6-sol' { Model{ kind: .six_sol } }
		'gpt-6-luna' { Model{ kind: .six_luna } }
		'gpt-6.1-sol' { Model{ kind: .six_point_one_sol } }
		'gpt-6.1-terra' { Model{ kind: .six_point_one_terra } }
		else { return error("invalid model id '${*id}'") }
	}
}

pub fn builtin_models() []Model {
	return [
		Model{ kind: .four },
		Model{ kind: .four_omni_mini },
		Model{ kind: .o3 },
		Model{ kind: .five },
		Model{ kind: .five_mini },
		Model{ kind: .five_nano },
		Model{ kind: .five_point_one },
		Model{ kind: .five_point_two },
		Model{ kind: .five_point_three_codex },
		Model{ kind: .five_point_four_nano },
		Model{ kind: .five_point_four_mini },
		Model{ kind: .five_point_four },
		Model{ kind: .five_point_four_pro },
		Model{ kind: .five_point_five },
		Model{ kind: .five_point_five_pro },
		Model{ kind: .five_point_six_sol },
		Model{ kind: .five_point_six_terra },
		Model{ kind: .five_point_six_luna },
		Model{ kind: .six_astra },
		Model{ kind: .six_sol },
		Model{ kind: .six_luna },
		Model{ kind: .six_point_one_sol },
		Model{ kind: .six_point_one_terra },
	]
}

pub fn (model &Model) id() string {
	return match model.kind {
		.four { 'gpt-4' }
		.four_omni_mini { 'gpt-4o-mini' }
		.o3 { 'o3' }
		.five { 'gpt-5' }
		.five_mini { 'gpt-5-mini' }
		.five_nano { 'gpt-5-nano' }
		.five_point_one { 'gpt-5.1' }
		.five_point_two { 'gpt-5.2' }
		.five_point_three_codex { 'gpt-5.3-codex' }
		.five_point_four_nano { 'gpt-5.4-nano' }
		.five_point_four_mini { 'gpt-5.4-mini' }
		.five_point_four { 'gpt-5.4' }
		.five_point_four_pro { 'gpt-5.4-pro' }
		.five_point_five { 'gpt-5.5' }
		.five_point_five_pro { 'gpt-5.5-pro' }
		.five_point_six_sol { 'gpt-5.6-sol' }
		.five_point_six_terra { 'gpt-5.6-terra' }
		.five_point_six_luna { 'gpt-5.6-luna' }
		.six_astra { 'gpt-6-astra' }
		.six_sol { 'gpt-6-sol' }
		.six_luna { 'gpt-6-luna' }
		.six_point_one_sol { 'gpt-6.1-sol' }
		.six_point_one_terra { 'gpt-6.1-terra' }
		.custom { model.custom.name.clone() }
	}
}

pub fn (model &Model) display_name() string {
	return match model.kind {
		.four { 'GPT-4' }
		.four_omni_mini { 'GPT-4o Mini' }
		.o3 { 'o3' }
		.five { 'GPT-5' }
		.five_mini { 'GPT-5 Mini' }
		.five_nano { 'GPT-5 Nano' }
		.five_point_one { 'GPT-5.1' }
		.five_point_two { 'GPT-5.2' }
		.five_point_three_codex { 'GPT-5.3 Codex' }
		.five_point_four_nano { 'GPT-5.4 Nano' }
		.five_point_four_mini { 'GPT-5.4 Mini' }
		.five_point_four { 'GPT-5.4' }
		.five_point_four_pro { 'GPT-5.4 Pro' }
		.five_point_five { 'GPT-5.5' }
		.five_point_five_pro { 'GPT-5.5 Pro' }
		.five_point_six_sol { 'GPT-5.6 Sol' }
		.five_point_six_terra { 'GPT-5.6 Terra' }
		.five_point_six_luna { 'GPT-5.6 Luna' }
		.six_astra { 'GPT-6 Astra' }
		.six_sol { 'GPT-6 Sol' }
		.six_luna { 'GPT-6 Luna' }
		.six_point_one_sol { 'GPT-6.1 Sol' }
		.six_point_one_terra { 'GPT-6.1 Terra' }
		.custom {
			if value := model.custom.display_name {
				value.clone()
			} else {
				model.custom.name.clone()
			}
		}
	}
}

pub fn (model &Model) max_token_count() u64 {
	return match model.kind {
		.four { 8_192 }
		.four_omni_mini { 128_000 }
		.o3 { 200_000 }
		.five { 272_000 }
		.five_mini { 400_000 }
		.five_nano { 400_000 }
		.five_point_one { 400_000 }
		.five_point_two { 400_000 }
		.five_point_three_codex { 400_000 }
		.five_point_four_nano { 400_000 }
		.five_point_four_mini { 400_000 }
		.five_point_four { 1_050_000 }
		.five_point_four_pro { 1_050_000 }
		.five_point_five { 1_050_000 }
		.five_point_five_pro { 1_050_000 }
		.five_point_six_sol { 1_050_000 }
		.five_point_six_terra { 1_050_000 }
		.five_point_six_luna { 1_050_000 }
		.six_astra { 1_050_000 }
		.six_sol { 1_050_000 }
		.six_luna { 1_050_000 }
		.six_point_one_sol { 1_050_000 }
		.six_point_one_terra { 1_050_000 }
		.custom { model.custom.max_tokens }
	}
}

pub fn (model &Model) max_output_tokens() ?u64 {
	return match model.kind {
		.four { ?u64(8_192) }
		.four_omni_mini { ?u64(16_384) }
		.o3 { ?u64(100_000) }
		.five { ?u64(128_000) }
		.five_mini { ?u64(128_000) }
		.five_nano { ?u64(128_000) }
		.five_point_one { ?u64(128_000) }
		.five_point_two { ?u64(128_000) }
		.five_point_three_codex { ?u64(128_000) }
		.five_point_four_nano { ?u64(128_000) }
		.five_point_four_mini { ?u64(128_000) }
		.five_point_four { ?u64(128_000) }
		.five_point_four_pro { ?u64(128_000) }
		.five_point_five { ?u64(128_000) }
		.five_point_five_pro { ?u64(128_000) }
		.five_point_six_sol { ?u64(128_000) }
		.five_point_six_terra { ?u64(128_000) }
		.five_point_six_luna { ?u64(128_000) }
		.six_astra { ?u64(128_000) }
		.six_sol { ?u64(128_000) }
		.six_luna { ?u64(128_000) }
		.six_point_one_sol { ?u64(128_000) }
		.six_point_one_terra { ?u64(128_000) }
		.custom { model.custom.max_output_tokens }
	}
}

pub fn (model &Model) reasoning_effort() ?ReasoningEffort {
	return match model.kind {
		.four { none }
		.four_omni_mini { none }
		.o3 { ?ReasoningEffort(.medium) }
		.five { ?ReasoningEffort(.medium) }
		.five_mini { ?ReasoningEffort(.medium) }
		.five_nano { ?ReasoningEffort(.medium) }
		.five_point_one { ?ReasoningEffort(.none) }
		.five_point_two { ?ReasoningEffort(.none) }
		.five_point_three_codex { ?ReasoningEffort(.medium) }
		.five_point_four_nano { ?ReasoningEffort(.none) }
		.five_point_four_mini { ?ReasoningEffort(.none) }
		.five_point_four { ?ReasoningEffort(.none) }
		.five_point_four_pro { ?ReasoningEffort(.medium) }
		.five_point_five { ?ReasoningEffort(.medium) }
		.five_point_five_pro { ?ReasoningEffort(.medium) }
		.five_point_six_sol { ?ReasoningEffort(.low) }
		.five_point_six_terra { ?ReasoningEffort(.medium) }
		.five_point_six_luna { ?ReasoningEffort(.medium) }
		.six_astra { ?ReasoningEffort(.medium) }
		.six_sol { ?ReasoningEffort(.medium) }
		.six_luna { ?ReasoningEffort(.medium) }
		.six_point_one_sol { ?ReasoningEffort(.medium) }
		.six_point_one_terra { ?ReasoningEffort(.medium) }
		.custom { model.custom.reasoning_effort }
	}
}

pub fn (model &Model) supported_reasoning_efforts() []ReasoningEffort {
	return match model.kind {
		.four { []ReasoningEffort{} }
		.four_omni_mini { []ReasoningEffort{} }
		.o3 { [ReasoningEffort.low, ReasoningEffort.medium, ReasoningEffort.high] }
		.five {
			[ReasoningEffort.minimal, ReasoningEffort.low, ReasoningEffort.medium,
				ReasoningEffort.high]
		}
		.five_mini {
			[ReasoningEffort.minimal, ReasoningEffort.low, ReasoningEffort.medium,
				ReasoningEffort.high]
		}
		.five_nano {
			[ReasoningEffort.minimal, ReasoningEffort.low, ReasoningEffort.medium,
				ReasoningEffort.high]
		}
		.five_point_one {
			[ReasoningEffort.none, ReasoningEffort.low, ReasoningEffort.medium, ReasoningEffort.high]
		}
		.five_point_two {
			[ReasoningEffort.none, ReasoningEffort.low, ReasoningEffort.medium, ReasoningEffort.high,
				ReasoningEffort.xhigh]
		}
		.five_point_three_codex {
			[ReasoningEffort.low, ReasoningEffort.medium, ReasoningEffort.high, ReasoningEffort.xhigh]
		}
		.five_point_four_nano {
			[ReasoningEffort.none, ReasoningEffort.low, ReasoningEffort.medium, ReasoningEffort.high,
				ReasoningEffort.xhigh]
		}
		.five_point_four_mini {
			[ReasoningEffort.none, ReasoningEffort.low, ReasoningEffort.medium, ReasoningEffort.high,
				ReasoningEffort.xhigh]
		}
		.five_point_four {
			[ReasoningEffort.none, ReasoningEffort.low, ReasoningEffort.medium, ReasoningEffort.high,
				ReasoningEffort.xhigh]
		}
		.five_point_four_pro { [ReasoningEffort.medium, ReasoningEffort.high, ReasoningEffort.xhigh] }
		.five_point_five {
			[ReasoningEffort.none, ReasoningEffort.low, ReasoningEffort.medium, ReasoningEffort.high,
				ReasoningEffort.xhigh]
		}
		.five_point_five_pro { [ReasoningEffort.medium, ReasoningEffort.high, ReasoningEffort.xhigh] }
		.five_point_six_sol {
			[ReasoningEffort.none, ReasoningEffort.low, ReasoningEffort.medium, ReasoningEffort.high,
				ReasoningEffort.xhigh, ReasoningEffort.max]
		}
		.five_point_six_terra {
			[ReasoningEffort.none, ReasoningEffort.low, ReasoningEffort.medium, ReasoningEffort.high,
				ReasoningEffort.xhigh, ReasoningEffort.max]
		}
		.five_point_six_luna {
			[ReasoningEffort.none, ReasoningEffort.low, ReasoningEffort.medium, ReasoningEffort.high,
				ReasoningEffort.xhigh, ReasoningEffort.max]
		}
		.six_astra {
			[ReasoningEffort.low, ReasoningEffort.medium, ReasoningEffort.high, ReasoningEffort.xhigh,
				ReasoningEffort.max]
		}
		.six_sol {
			[ReasoningEffort.none, ReasoningEffort.low, ReasoningEffort.medium, ReasoningEffort.high,
				ReasoningEffort.xhigh, ReasoningEffort.max]
		}
		.six_luna {
			[ReasoningEffort.none, ReasoningEffort.low, ReasoningEffort.medium, ReasoningEffort.high,
				ReasoningEffort.xhigh, ReasoningEffort.max]
		}
		.six_point_one_sol {
			[ReasoningEffort.low, ReasoningEffort.medium, ReasoningEffort.high, ReasoningEffort.xhigh,
				ReasoningEffort.max]
		}
		.six_point_one_terra {
			[ReasoningEffort.none, ReasoningEffort.low, ReasoningEffort.medium, ReasoningEffort.high,
				ReasoningEffort.xhigh, ReasoningEffort.max]
		}
		.custom {
			if effort := model.custom.reasoning_effort { [effort] } else { []ReasoningEffort{} }
		}
	}
}

pub fn (model &Model) uses_responses_api() bool {
	return model.kind != .custom || !model.custom.supports_chat_completions
}

pub fn (model &Model) supports_parallel_tool_calls() bool {
	return model.kind !in [.o3, .custom]
}

pub fn (model &Model) supports_prompt_cache_key() bool { return true }

pub fn (model &Model) supports_compaction() bool {
	return model.kind !in [.four, .four_omni_mini, .o3, .five, .five_mini, .five_nano, .five_point_one,
		.five_point_two, .custom]
}

pub fn (model &Model) supports_ultrafast() bool {
	return model.uses_responses_api() && model.id() in ['gpt-6.2-astra', 'gpt-6.2-sol', 'gpt-6-astra',
		'gpt-6.1-sol']
}

pub fn (model &Model) supports_priority() bool {
	return model.kind !in [.four, .five_nano, .five_point_four_nano, .five_point_four_pro,
		.five_point_five_pro, .custom]
}
