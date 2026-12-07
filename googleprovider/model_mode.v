// SPDX-License-Identifier: GPL-3.0-or-later
module googleprovider

import x.json2

// Public provider-local serde tagged enum. The settings-model adapter separately
// uses googleaiclient.GoogleModelMode, just as the Rust settings type does.
pub enum ModelModeKind {
	default_mode
	thinking
}

pub struct ModelMode implements Copy {
pub:
	kind ModelModeKind
	// The maximum number of tokens to use for reasoning. Must be lower than the model's `max_output_tokens`.
	budget_tokens ?u32
}

pub fn (mode &ModelMode) encode() string {
	if mode.kind == .default_mode { return '{"type":"default"}' }
	budget := if value := mode.budget_tokens { value.str() } else { 'null' }
	return '{"type":"thinking","budget_tokens":${budget}}'
}

struct ModeWire {
	kind string @[json: 'type'; required]
}

struct BudgetWire {
	budget_tokens ?u32
}

pub fn decode_model_mode(text &string) !ModelMode {
	wire := json2.decode[ModeWire](*text, strict: true)!
	return match wire.kind {
		'default' { ModelMode{} }
		'thinking' {
			budget := json2.decode[BudgetWire](*text, strict: true)!
			ModelMode{ kind: .thinking, budget_tokens: budget.budget_tokens }
		}
		else { return error('unknown ModelMode variant: ${wire.kind}') }
	}
}
