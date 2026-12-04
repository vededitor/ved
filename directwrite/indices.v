module directwrite

pub struct StringIndexConverter['a] {
	text &'a string
pub mut:
	utf8_ix  int
	utf16_ix int
}

pub fn new_string_index_converter['a](text &'a string) StringIndexConverter['a] {
	return StringIndexConverter{ text: text }
}

pub fn (mut converter StringIndexConverter) advance_to_utf8_ix(target int) {
	base := converter.utf8_ix
	mut relative := 0
	for character in converter.text[base..].runes() {
		if base + relative >= target {
			converter.utf8_ix = base + relative
			return
		}
		converter.utf16_ix += if u32(character) > 0xffff { 2 } else { 1 }
		relative += utf8_length(character)
	}
	converter.utf8_ix = converter.text.len
}

pub fn (mut converter StringIndexConverter) advance_to_utf16_ix(target int) {
	base := converter.utf8_ix
	mut relative := 0
	for character in converter.text[base..].runes() {
		if converter.utf16_ix >= target {
			converter.utf8_ix = base + relative
			return
		}
		converter.utf16_ix += if u32(character) > 0xffff { 2 } else { 1 }
		relative += utf8_length(character)
	}
	converter.utf8_ix = converter.text.len
}

pub struct Cluster {
pub:
	utf16_len   int
	glyph_count int
}

pub struct ClusterAnalyzer['a] {
	cluster_map &'a []u16
	glyph_count int
mut:
	utf16_idx int
	glyph_idx int
}

pub fn new_cluster_analyzer['a](cluster_map &'a []u16, glyph_count int) ClusterAnalyzer['a] {
	return ClusterAnalyzer{ cluster_map: cluster_map, glyph_count: glyph_count }
}

pub fn (mut analyzer ClusterAnalyzer) next() ?Cluster {
	if analyzer.utf16_idx >= analyzer.cluster_map.len { return none }
	start := analyzer.utf16_idx
	current := int((*analyzer.cluster_map)[start])
	mut end := start + 1
	for end < analyzer.cluster_map.len && int((*analyzer.cluster_map)[end]) == current { end++ }
	next_glyph := if end < analyzer.cluster_map.len {
		int((*analyzer.cluster_map)[end])
	} else {
		analyzer.glyph_count
	}
	analyzer.utf16_idx = end
	analyzer.glyph_idx = next_glyph
	return Cluster{ utf16_len: end - start, glyph_count: next_glyph - current }
}
