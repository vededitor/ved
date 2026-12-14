module webcanvasfallback

import os

struct DefaultPolicyHolder { policy CanvasFontFallback }
fn test_policy_preserves_emoji_only_default() {
	assert DefaultPolicyHolder{}.policy == .emoji
	assert default_policy() == .emoji
	for text in ['😀','❤️','1️⃣','👨‍👩‍👧‍👦','🕸','©','❤︎','中','が','각'] {
		fallback := classify_canvas_fallback(&text) or { panic('expected eligible') }
		assert !CanvasFontFallback.disabled.allows(fallback.is_emoji)
		assert CanvasFontFallback.emoji.allows(fallback.is_emoji) == fallback.is_emoji
		assert CanvasFontFallback.emoji_and_cjk.allows(fallback.is_emoji)
	}
}
fn test_ascii_and_all_keycap_forms() {
	for byte in 0 .. 128 {
		text := rune(byte).str()
		assert classify_canvas_fallback(&text) == none
	}
	for base in '0123456789#*'.runes() {
		for suffix in ['⃣', '️⃣'] {
			text := base.str() + suffix
			result := classify_canvas_fallback(&text) or { panic('missing keycap') }
			assert result.is_emoji && result.emoji_presentation
		}
	}
}

fn test_ordinary_cjk_clusters() {
	for text in ['漢','𠀀','﨑','漢︀','葛󠄀','葛󠇯','あ','ガ','が','パ','가','각','가','각','각','ㄱ','、','。','「','」','（','！','ー','々'] {
		result := classify_canvas_fallback(&text) or { panic('missing CJK: ' + text) }
		assert !result.is_emoji && !result.emoji_presentation
	}
}

fn test_unsupported_scripts_and_cjk_forms_stay_on_cosmic() {
	for text in ['a','é','α','Ж','ش','ש','क','क्ष','ก','ក','ᠠ','ཀ','\x00','\n','\r\n','‮','‍','﷐','􏿿','𪛠','','゙','️','󠄀','漢́','漢︃','漢️','漢󠄀󠄁','あ゙','か゚','が゙','ᄀ','ᅡ','ᆨ','ᄓᅡ','ᄀᅶ','가ᇃ','각ᆨ','ᄀ가','ㅤ','ㅥ','⺀','⼀','㇀','㆐','ㄅ','㐀‍','𛀀','ｶ','！́'] {
		assert classify_canvas_fallback(&text) == none, text
	}
}

fn test_malformed_or_out_of_policy_emoji_stay_on_cosmic() {
	for text in ['0','#','*','1️','#︎','1︎⃣','a⃣','🏽','🇯','😀🏽','👍🏽🏽','👍︎🏽','👍🏽️','❤️️','😀́','🦰','😀‍😀','👩‍','👩‍💻‍🚀','👩︎‍💻','🏴󠁧','🏴󠁡󠁢󠁿','😀󠁧󠁿'] {
		assert classify_canvas_fallback(&text) == none, text
	}
}

fn test_accepts_only_one_whole_extended_grapheme() {
	for text in ['','漢字','あい','가나','😀😀','🇯🇵🇺','🇯🇵🇺🇸',' 漢','漢\n'] {
		assert classify_canvas_fallback(&text) == none, text
	}
}

struct PresentationCase { text string; presentation bool }
fn test_emoji_presentation_is_preserved() {
	for item in [
		PresentationCase{text:'😀',presentation:true},
		PresentationCase{text:'🕸',presentation:false},
		PresentationCase{text:'🕸︎',presentation:false},
		PresentationCase{text:'🕸️',presentation:true},
		PresentationCase{text:'©',presentation:false},
		PresentationCase{text:'©︎',presentation:false},
		PresentationCase{text:'©️',presentation:true},
		PresentationCase{text:'❤',presentation:false},
		PresentationCase{text:'❤︎',presentation:false},
		PresentationCase{text:'❤️',presentation:true},
		PresentationCase{text:'😀︎',presentation:false},
		PresentationCase{text:'👍🏽',presentation:true},
		PresentationCase{text:'☝🏽',presentation:true},
		PresentationCase{text:'👍️🏽',presentation:true},
		PresentationCase{text:'🇯🇵',presentation:true},
		PresentationCase{text:'1⃣',presentation:true},
		PresentationCase{text:'#️⃣',presentation:true},
		PresentationCase{text:'*️⃣',presentation:true},
		PresentationCase{text:'👩🏽‍💻',presentation:true},
		PresentationCase{text:'🧑‍⚕️',presentation:true},
		PresentationCase{text:'👨‍👩‍👧‍👦',presentation:true},
		PresentationCase{text:'🏳️‍🌈',presentation:true},
		PresentationCase{text:'🏴󠁧󠁢󠁥󠁮󠁧󠁿',presentation:true},
		PresentationCase{text:'🏴󠁧󠁢󠁳󠁣󠁴󠁿',presentation:true},
		PresentationCase{text:'🏴󠁧󠁢󠁷󠁬󠁳󠁿',presentation:true},
	] {
		result := classify_canvas_fallback(&item.text) or { panic('missing emoji: ' + item.text) }
		assert result.is_emoji && result.emoji_presentation == item.presentation
	}
}
fn test_segmentation_is_byte_exact_and_keeps_full_clusters() {
	text := 'aが👩🏽‍💻漢󠄀'.to_owned()
	boundaries := grapheme_boundaries(&text)
	mut eligible := []string{}
	for index in 0 .. boundaries.len - 1 {
		grapheme := text[boundaries[index]..boundaries[index + 1]]
		if _ := classify_canvas_fallback(&grapheme) { eligible << grapheme.clone() }
	}
	assert eligible == ['が','👩🏽‍💻','漢󠄀']
}
fn test_official_unicode_17_grapheme_corpus() {
	data := os.read_file(@VMODROOT + '/modules/platform/web/webcanvasfallback/unicode_data/grapheme_cases.txt') or { panic(err) }
	mut cases := 0
	for row in data.split_into_lines() {
		parts := row.split('|')
		mut characters := []rune{}
		for codepoint in parts[0].split(' ') { characters << rune(codepoint.parse_int(16, 32) or { panic(err) }) }
		text := characters.string()
		mut expected := [0]
		for offset in parts[1].split(' ') { expected << offset.int() }
		assert grapheme_boundaries(&text) == expected, row
		cases++
	}
	assert cases == 766
}
fn test_zwj_allowlist_and_person_profession_restrictions() {
	for text in ['👨‍👩‍👧','👩‍👩‍👧‍👦','👨‍👨‍👧‍👦','🏳️‍⚧️','🏴‍☠️','❤️‍🔥','❤️‍🩹','👁️‍🗨️','🐻‍❄️'] {
		assert classify_canvas_fallback(&text) != none
	}
	for person in ['👨','👩','🧑','👩🏿'] {
		for profession in ['⚕️','⚖️','✈️','🌾','🍳','🎓','🎤','🎨','🏫','🏭','💻','💼','🔧','🔬','🚀','🚒'] {
			text := person + '‍' + profession
			assert classify_canvas_fallback(&text) != none, text
		}
	}
}
