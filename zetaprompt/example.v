// SPDX-License-Identifier: GPL-3.0-or-later
module zetaprompt

pub fn example_summary() string {
	text := 'fn main() {\n    println("hello")\n}\n'
	limit := ByteRange{0, text.len}
	input := Zeta2PromptInput{
		cursor_path:              shared_text('src/main.v')
		cursor_excerpt:           shared_text(text.clone())
		cursor_offset_in_excerpt: 16
		excerpt_start_row:        u32(0)
		excerpt_ranges:           ExcerptRanges{ editable_350: limit, editable_350_context_150: limit }
	}
	adapters := Adapters{}
	formatted := format_zeta_prompt(&input, .v0211_seed_coder, &adapters) or { return err.msg() }
	prompt := formatted.value or { return 'Zeta prompt exceeded its token budget' }
	return 'Zeta prompt: ${all_formats().len} formats; ${prompt.len} bytes; ${estimate_tokens(prompt.len)} estimated tokens'
}
