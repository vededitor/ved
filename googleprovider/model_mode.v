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
	check_mode_fields(text, wire.kind == 'thinking')!
	return match wire.kind {
		'default' { ModelMode{} }
		'thinking' {
			budget := json2.decode[BudgetWire](*text, strict: true)!
			ModelMode{ kind: .thinking, budget_tokens: budget.budget_tokens }
		}
		else { return error('unknown ModelMode variant: ${wire.kind}') }
	}
}

// json2 validates the structure but collapses repeated fields. Serde checks
// the tag and the selected variant's fields only at the outer object level.
fn check_mode_fields(text &string, thinking bool) ! {
	mut depth := 0
	mut seen_type := false
	mut seen_budget := false
	mut i := 0
	for i < text.len {
		ch := (*text)[i]
		i++
		if ch in [`{`, `[`] { depth++ }
		if ch in [`}`, `]`] { depth-- }
		if ch != `"` { continue }
		start := i - 1
		for i < text.len {
			byte := (*text)[i]
			i++
			if byte == `\\` { i++; continue }
			if byte == `"` { break }
		}
		if depth != 1 { continue }
		end := i
		for i < text.len && (*text)[i] in [` `, `\t`, `\r`, `\n`] { i++ }
		if i >= text.len || (*text)[i] != `:` { continue }
		key := json2.decode[string]((*text)[start..end], strict: true)!
		if key == 'type' {
			if seen_type { return error('duplicate field `type`') }
			seen_type = true
		} else if thinking && key == 'budget_tokens' {
			if seen_budget { return error('duplicate field `budget_tokens`') }
			seen_budget = true
		}
	}
}
