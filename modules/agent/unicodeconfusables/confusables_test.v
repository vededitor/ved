// vtest vflags: -ownership
module unicodeconfusables

fn test_plain_ascii_is_ignored() ! {
	for input in ['github.com', '*.npmjs.org', '/home/user/project/src/main.rs', '', '\t\n\x7f'] {
		assert scan(&input).len == 0
	}
	for host in ['', 'github.com', '*.github.com'] {
		decoded, findings := scan_host(&host)!
		assert decoded == host
		assert findings.len == 0
	}
}

fn test_characters_are_distinct_in_encounter_order() {
	text := 'g\u0456thub.com/\u0430bc\u0430/\u0456/é/漢/😀'
	findings := scan(&text)
	assert findings.len == 5
	assert findings[0].kind == .confusable
	assert findings[0].description() == '‘і’ (U+0456 Cyrillic)'
	assert findings[1].description() == '‘а’ (U+0430 Cyrillic)'
	assert findings[2].description() == '‘é’ (U+00E9 Latin)'
	assert findings[3].description() == '‘漢’ (U+6F22 Han)'
	assert findings[4].description() == '‘😀’ (U+1F600 Common)'
}

fn test_controls_have_no_glyph_in_descriptions() {
	text := 'safe\u202etxt.exe\u200b\u200b\u00a0\u2064\u0085'
	findings := scan(&text)
	assert findings.len == 5
	assert findings[0].kind == .bidi_control
	assert findings[0].description() == 'U+202E right-to-left override'
	assert findings[1].kind == .invisible
	assert findings[1].description() == 'U+200B zero-width space'
	assert findings[2].description() == 'U+00A0 no-break space'
	assert findings[3].description() == 'U+2064'
	assert findings[4].description() == 'U+0085'
	for finding in findings {
		assert !finding.description().contains(finding.character.str())
	}
}

fn test_classification_boundaries() {
	for cp in [0x61c, 0x200e, 0x200f, 0x202a, 0x202e, 0x2066, 0x2069] {
		assert classify(rune(cp)) == .bidi_control
	}
	for cp in [0x80, 0x9f, 0xa0, 0xad, 0x1680, 0x180e, 0x2000, 0x200a, 0x200c,
		0x200d, 0x202f, 0x205f, 0x2060, 0x2061, 0x2064, 0x3000, 0xfeff] {
		assert classify(rune(cp)) == .invisible
	}
	for cp in [0xa1, 0x2000 - 1, 0x2010, 0x2065, 0x206a, 0x3001] {
		assert classify(rune(cp)) == .confusable
	}
}

fn test_idna_decoding_is_limited_to_hosts() ! {
	for host in ['xn--pple-43d.com', '*.xn--pple-43d.com', '*.XN--PPLE-43D.COM'] {
		assert scan(&host).len == 0
		decoded, findings := scan_host(&host)!
		assert decoded == if host.starts_with('*.') { '*.аpple.com' } else { 'аpple.com' }
		assert findings.len == 1
		assert findings[0].character == rune(0x0430)
	}
}

fn test_best_effort_and_expanded_idna_results() ! {
	invalid := 'xn--.xn--pple-43d.com'
	decoded, findings := scan_host(&invalid)!
	assert decoded.ends_with('.аpple.com')
	assert findings.any(it.character == rune(0x0430))
	expanded := '㍿.test'
	longer, characters := scan_host(&expanded)!
	assert longer == '株式会社.test'
	assert characters.len == 4
}
