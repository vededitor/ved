// vtest vflags: -ownership
module patchmetrics

fn test_classification_counts_precision_recall() {
	expected := Counts{ entries: {
		'a': 2
		'b': 1
	} }
	actual := Counts{ entries: {
		'a': 1
		'c': 2
	} }
	metrics := from_counts(&expected, &actual)
	assert metrics == ClassificationMetrics{ true_positives: 1, false_positives: 2, false_negatives: 2 }
	assert metrics.precision() == f64(1) / 3
	assert metrics.recall() == f64(1) / 3
	assert metrics.f1() == f64(1) / 3
}

fn test_delta_chrf_perfect_and_partial_matches() {
	original := 'one two three'
	expected := 'one three'
	actual := 'one two four'
	perfect := delta_chr_f(&original, &expected, &expected)
	assert perfect.score > 99.99
	partial := delta_chr_f(&original, &expected, &actual)
	assert partial.score > 20 && partial.score < 40
	unchanged := delta_chr_f(&original, &original, &original)
	assert unchanged.score == 100 && unchanged.precision == 1
}

fn test_unicode_and_whitespace_ngrams() {
	text := '猫\t\t犬\n\n鳥'
	chars := filter_whitespace_chars(&text)
	assert chars.string() == '猫 犬\n鳥'
	counts := count_ngrams_from_chars(&chars, 2)
	assert counts.entries['猫 '] == 1
	assert counts.entries['犬\n'] == 1
	balanced := '{a(b[c])}'
	assert braces_disbalance(&balanced) == 0
}

fn test_changed_regions_include_boundary_context() {
	original := '0123456789abcdefghij'.runes()
	modified := '0123456789Xbcdefghij'.runes()
	old, new := extract_changed_regions(&original, &modified)
	assert old.string() == '56789abcdef'
	assert new.string() == '56789Xbcdef'
	delta := CountsDelta{ entries: {
		'same': 0
		'old':  -2
		'new':  1
	} }
	counts := ngram_delta_to_counts(&delta)
	assert counts.entries == {
		'¬old': 2
		'new':  1
	}
}

fn test_exact_lines_multiset_and_reconstruction() {
	patch := '--- a/f\n+++ b/f\n@@ -1,2 +1,2 @@\n same\n-old\n+new\n'
	metrics := exact_lines_match(&patch, &patch)
	assert metrics.true_positives == 2
	old, new := reconstruct_texts_from_diff(&patch)
	assert old == 'same\nold'
	assert new == 'same\nnew'
}

fn test_isolated_whitespace_and_cursor_exemption() {
	isolated := '--- a/f\n+++ b/f\n@@ -1,1 +1,2 @@\n x\n+  \n'
	assert has_isolated_whitespace_changes(&isolated, none)
	assert !has_isolated_whitespace_changes(&isolated, u32(1))
	adjacent := '--- a/f\n+++ b/f\n@@ -1,1 +1,3 @@\n x\n+\n+y\n'
	assert !has_isolated_whitespace_changes(&adjacent, none)
}

fn test_region_deletion_threshold() {
	patch := '--- a/f\n+++ b/f\n@@ -1,3 +1,0 @@\n-a\n-b\n-c\n'
	assert !is_editable_region_correct(&patch)
}

fn test_tokenization_and_lcs_token_changes() {
	text := 'myHTTPServer __private_value a::b -> c'
	assert tokenize(&text) == ['my', 'HTTP', 'Server', ' ', '__', 'private', '_', 'value', ' ',
		'a', '::', 'b', ' ', '->', ' ', 'c']
	patch := '@@ -1 +1 @@\n-hello world\n+hello there\n'
	counts := count_patch_token_changes(&patch)
	assert counts == TokenChangeCounts{ inserted_tokens: 1, deleted_tokens: 1 }
	old := ['a', 'b']
	new := ['a', 'c', 'b']
	ops := diff_tokens(&old, &new)
	assert ops.len == 3
	assert ops[1].tag == .insert && ops[1].new_start == 1 && ops[1].new_end == 2
}

fn test_unicode_whitespace_isolation_and_cursor() {
	patch := '--- a/f\n+++ b/f\n@@ -1 +1,2 @@\n x\n+  \n'
	assert has_isolated_whitespace_changes(&patch, none)
	assert !has_isolated_whitespace_changes(&patch, u32(1))
}
