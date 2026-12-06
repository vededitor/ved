module webcanvasfallback

pub enum CanvasFontFallback {
	emoji
	disabled
	emoji_and_cjk
}

pub fn default_policy() CanvasFontFallback { return .emoji }

pub fn (policy CanvasFontFallback) allows(is_emoji bool) bool {
	return match policy { .disabled { false } .emoji { is_emoji } .emoji_and_cjk { true } }
}

pub struct CanvasFallback implements Copy {
pub:
	is_emoji bool
	emoji_presentation bool
}

// Returns a presentation only when `grapheme` is exactly one supported extended
// grapheme cluster. No normalization, splitting, or font-coverage decision occurs.
pub fn classify_canvas_fallback(grapheme &string) ?CanvasFallback {
	mut ascii := true
	for byte in *grapheme { if byte >= 128 { ascii = false; break } }
	if ascii { return none }
	boundaries := grapheme_boundaries(grapheme)
	if boundaries.len != 2 { return none }
	if is_cjk(grapheme) { return CanvasFallback{} }
	if presentation := classify_emoji(grapheme) { return CanvasFallback{is_emoji: true, emoji_presentation: presentation} }
	return none
}

fn in_range(value rune, first rune, last rune) bool { return value >= first && value <= last }
fn rune_in(value rune, text string) bool { for character in text.runes() { if character == value { return true } }; return false }

fn is_cjk(grapheme &string) bool {
	characters := grapheme.runes()
	if characters.len == 0 { return false }
	base := characters[0]
	// The script/category checks exclude unassigned holes; the ranges exclude
	// Han radicals, iteration marks, and other non-ideographic Han characters.
	if han_other_letter(base) && (in_range(base, 0x3400, 0x9fff) || in_range(base, 0xf900, 0xfaff) || in_range(base, 0x20000, 0x323af)) {
		return characters.len == 1 || (characters.len == 2 && (in_range(characters[1], 0xfe00, 0xfe02) || in_range(characters[1], 0xe0100, 0xe01ef)))
	}
	if in_range(base, 0x3041, 0x3096) || in_range(base, 0x30a1, 0x30fa) {
		if characters.len == 1 { return true }
		if characters.len != 2 { return false }
		if characters[1] == 0x3099 { return rune_in(base, 'うかきくけこさしすせそたちつてとはひふへほウカキクケコサシスセソタチツテトハヒフヘホワヰヱヲ') }
		if characters[1] == 0x309a { return rune_in(base, 'はひふへほハヒフヘホ') }
		return false
	}
	if in_range(base, 0xac00, 0xd7a3) {
		return characters.len == 1 || ((u32(base) - 0xac00) % 28 == 0 && characters.len == 2 && in_range(characters[1], 0x11a8, 0x11c2))
	}
	if in_range(base, 0x1100, 0x1112) {
		return characters.len >= 2 && in_range(characters[1], 0x1161, 0x1175) && (characters.len == 2 || (characters.len == 3 && in_range(characters[2], 0x11a8, 0x11c2)))
	}
	return characters.len == 1 && (in_range(base, 0x3131, 0x3163) || rune_in(base, '、。〈〉《》「」『』【】〔〕（）［］｛｝，．！？：；・ー々〆'))
}

fn is_single_modern_trailing_jamo(text &string) bool {
	characters := text.runes()
	return characters.len == 1 && in_range(characters[0], 0x11a8, 0x11c2)
}

fn classify_emoji(grapheme &string) ?bool {
	characters := grapheme.runes()
	if characters.len == 0 { return none }
	base := characters[0]
	if in_range(base, `0`, `9`) || base in [`#`, `*`] {
		if (characters.len == 2 && characters[1] == 0x20e3) || (characters.len == 3 && characters[1] == 0xfe0f && characters[2] == 0x20e3) { return true }
		return none
	}
	if in_range(base, 0x1f1e6, 0x1f1ff) {
		if characters.len == 2 && in_range(characters[1], 0x1f1e6, 0x1f1ff) { return true }
		return none
	}
	if *grapheme in ['🏴\U000e0067\U000e0062\U000e0065\U000e006e\U000e0067\U000e007f','🏴\U000e0067\U000e0062\U000e0073\U000e0063\U000e0074\U000e007f','🏴\U000e0067\U000e0062\U000e0077\U000e006c\U000e0073\U000e007f'] { return true }
	if grapheme.contains('\u200d') {
		if is_supported_zwj_sequence(grapheme) { return true }
		return none
	}
	return classify_emoji_unit(grapheme)
}

fn classify_emoji_unit(text &string) ?bool {
	characters := text.runes()
	if characters.len == 0 { return none }
	status := emoji_status(characters[0])
	if status in [.non_emoji, .non_emoji_but_emoji_component, .emoji_presentation_and_emoji_component, .emoji_presentation_and_modifier_and_emoji_component, .emoji_other_and_emoji_component] { return none }
	mut presentation := status in [.emoji_presentation, .emoji_presentation_and_modifier_base]
	mut next := 1
	explicit_text := next < characters.len && characters[next] == 0xfe0e
	if next < characters.len && characters[next] in [rune(0xfe0e), 0xfe0f] { presentation = !explicit_text; next++ }
	if next < characters.len {
		if explicit_text || status !in [.emoji_modifier_base, .emoji_presentation_and_modifier_base] || emoji_status(characters[next]) != .emoji_presentation_and_modifier_and_emoji_component { return none }
		presentation = true
		next++
	}
	if next == characters.len { return presentation }
	return none
}

fn is_supported_zwj_sequence(grapheme &string) bool {
	if *grapheme in ['👨‍👩‍👧','👨‍👩‍👧‍👦','👩‍👩‍👧‍👦','👨‍👨‍👧‍👦','🏳️‍🌈','🏳️‍⚧️','🏴‍☠️','❤️‍🔥','❤️‍🩹','👁️‍🗨️','🐻‍❄️'] { return true }
	index := grapheme.index('\u200d') or { return false }
	person := (*grapheme)[..index]
	profession := (*grapheme)[index + 3..]
	first := person.runes()
	if first.len == 0 || first[0] !in [`👨`,`👩`,`🧑`] { return false }
	if classify_emoji_unit(&person) != ?bool(true) { return false }
	return profession in ['⚕️','⚖️','✈️','🌾','🍳','🎓','🎤','🎨','🏫','🏭','💻','💼','🔧','🔬','🚀','🚒']
}
