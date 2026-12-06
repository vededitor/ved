module excerptranges

// Typed sibling boundary for zeta_prompt::estimate_tokens. This is identical
// to the existing zetaprompt/formats.v implementation (three bytes per token),
// and keeps this small source independently compilable.
fn estimate_tokens(bytes int) int { return bytes / 3 }

fn saturating_sub(value int, amount int) int {
	return if value > amount { value - amount } else { 0 }
}

fn min_int(a int, b int) int { return if a < b { a } else { b } }

fn max_int(a int, b int) int { return if a > b { a } else { b } }
