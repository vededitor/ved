// vtest vflags: -ownership
module keptrate

// Explicit fixture for the sibling tokenizer boundary. Splitting runes lets
// these tests verify that adjacent identifier tokens are merged by kept_rate.
fn character_tokens(text &string) []string {
	mut out := []string{}
	for character in text.runes() { out << character.str() }
	return out
}

fn rate(base string, candidate string, reference string) KeptRateResult {
	engine := Engine{tokenize: character_tokens}
	return engine.compute_kept_rate(&base, &candidate, &reference)
}

fn test_lcs_prefix_suffix_empty_and_generic_values() {
	a := ['a', 'b', 'c', 'd', 'e']
	b := ['a', 'c', 'e']
	left, right := lcs_keep_masks(&a, &b)
	assert left == [true, false, true, false, true]
	assert right == [true, true, true]
	assert lcs_keep_mask(&a, &a) == [true, true, true, true, true]
	empty := []string{}
	assert lcs_keep_mask(&empty, &a).len == 0
	assert lcs_keep_mask(&a, &empty) == [false, false, false, false, false]
	ints := [1, 2, 1, 3]
	other := [2, 1, 3, 1]
	x, y := lcs_keep_masks(&ints, &other)
	assert x == lcs_keep_mask(&ints, &other)
	assert y == lcs_keep_mask(&other, &ints)
}

fn sequence(bits int, length int) []int {
	mut result := []int{}
	for i in 0 .. length { result << ((bits >> i) & 1) }
	return result
}

fn test_lcs_tie_breaking_exhaustive_small_alphabet() {
	for alen in 0 .. 5 {
		for blen in 0 .. 5 {
			for abits in 0 .. (1 << alen) {
				for bbits in 0 .. (1 << blen) {
					a := sequence(abits, alen)
					b := sequence(bbits, blen)
					am, bm := lcs_keep_masks(&a, &b)
					assert am == lcs_keep_mask(&a, &b)
					assert bm == lcs_keep_mask(&b, &a)
					mut acount := 0
					mut bcount := 0
					for keep in am { if keep { acount++ } }
					for keep in bm { if keep { bcount++ } }
					assert acount == bcount
				}
			}
		}
	}
}

fn test_identifier_groups_and_borrowed_masked_units() {
	tokens := ['foo', '_', 'Bar', ' ', 'é', '\u0345', '!']
	units := build_comparison_units(&tokens)
	assert units.len == 4
	assert units[0].text == 'foo_Bar'
	assert units[0].token_start == 0 && units[0].token_end == 3
	assert units[2].text == 'é\u0345'
	mask := [true, false, false, true]
	view := analyze_masked_units(&units, &mask)
	assert view.masked_chars == 8
	assert view.unmasked_chars == 5
	assert *view.text(1) == 'é\u0345'
	assert view.texts() == [' ', 'é\u0345']
	assert count_unmasked_unit_chars(&units, &mask) == 5
	assert tokens[0] == 'foo'
}

fn test_identical_and_deleted_content() {
	unchanged := rate('a b', 'a b', 'a b')
	assert unchanged.context_chars == 3
	assert unchanged.kept_rate == 1 && unchanged.recall_rate == 1
	assert unchanged.token_annotations == [.context, .context, .context]
	deleted := rate('a b', 'a', 'a')
	assert deleted.candidate_deleted_chars == 2
	assert deleted.reference_deleted_chars == 2
	assert deleted.correctly_deleted_chars == 2
	assert deleted.kept_chars == 0 && deleted.candidate_new_chars == 0
	assert deleted.context_chars == 1
	assert deleted.kept_rate == 1 && deleted.recall_rate == 1
	assert rate('', '', '').kept_rate == 1
}

fn test_substitutions_and_identifier_atomicity() {
	matched := rate('x', 'y', 'y')
	assert matched.candidate_new_chars == 1 && matched.candidate_deleted_chars == 1
	assert matched.kept_chars == 1 && matched.correctly_deleted_chars == 1
	assert matched.kept_rate == 1 && matched.recall_rate == 1
	different := rate('x', 'y', 'z')
	assert different.discarded_chars == 1 && different.kept_chars == 0
	assert different.correctly_deleted_chars == 1
	assert different.kept_rate == 0.5 && different.recall_rate == 0.5
	identifier := rate('a', 'aa', 'aa')
	assert identifier.candidate_new_chars == 2
	assert identifier.candidate_deleted_chars == 1
	assert identifier.token_annotations == [.kept, .kept]
	unicode := rate('', 'é', 'é')
	assert unicode.candidate_new_chars == 2 && unicode.kept_chars == 2
}

fn test_dirty_final_threshold_and_zero_edits() {
	base := ''
	candidate := 'a'
	boundary := 'b'.repeat(513)
	outside := 'b'.repeat(514)
	assert !should_bail_for_dirty_final(&base, &candidate, &boundary)
	assert should_bail_for_dirty_final(&base, &candidate, &outside)
	dirty := rate('', 'a', 'b'.repeat(514))
	assert dirty.kept_rate == 0 && dirty.recall_rate == 0
	assert dirty.discarded_chars == 1 && dirty.reference_new_chars == 514
	assert dirty.token_annotations == [.discarded]
	assert rate('x', 'x', 'y').kept_rate == 0
	assert rate('x', 'y', 'x').recall_rate == 0
}

fn test_annotated_output_owns_tokens() {
	engine := Engine{tokenize: character_tokens}
	base := 'x'
	candidate := 'aa'
	reference := 'aa'
	annotated := engine.annotate_kept_rate_tokens(&base, &candidate, &reference)
	assert annotated.len == 2
	assert annotated[0].token == 'a' && annotated[1].token == 'a'
	assert annotated[0].annotation == .kept
	assert candidate == 'aa'
}
