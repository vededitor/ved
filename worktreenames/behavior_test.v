// vtest vflags: -ownership
module worktreenames

fn check_words(words &[]string) {
	for i, word in words {
		assert word.len > 0
		if i > 0 { assert (*words)[i - 1] < *word }
		for c in *word {
			assert c >= `a` && c <= `z`
		}
	}
}

fn test_word_lists_are_sorted_unique_and_lowercase() {
	assert adjectives.len == 235
	assert nouns.len == 228
	check_words(&adjectives)
	check_words(&nouns)
}

fn test_random_worktree_name_format_and_exclusions() {
	existing := ['swift-falcon', 'calm-river', 'bold-cedar']
	for _ in 0 .. 100 {
		name := random_name(&existing)?
		assert name !in existing
		words := name.split('-')
		assert words.len == 2
		assert words[0] in adjectives && words[1] in nouns
	}
}

// Draw the first pair until the selected attempt, then the last pair.
struct Sequence {
	last_pair_at int
mut:
	draws int
}

fn (mut rng Sequence) index(upper int) int {
	if rng.draws % 2 == 0 {
		assert upper == adjectives.len
	} else {
		assert upper == nouns.len
	}
	rng.draws++
	return if rng.draws > (rng.last_pair_at - 1) * 2 { upper - 1 } else { 0 }
}

fn test_tenth_attempt_and_exhaustion() {
	existing := ['able-acorn', 'able-acorn', 'Zinc-Zenith']
	mut success := Sequence{ last_pair_at: 10 }
	assert generate_worktree_name(&existing, mut success)? == 'zinc-zenith'
	assert success.draws == 20
	mut exhausted := Sequence{ last_pair_at: 11 }
	assert generate_worktree_name(&existing, mut exhausted) == none
	assert exhausted.draws == 20
	mut first := Sequence{ last_pair_at: 2 }
	empty := []string{}
	assert generate_worktree_name(&empty, mut first)? == 'able-acorn'
	assert first.draws == 2
}

fn test_all_combinations_in_use() {
	mut all := []string{cap: adjectives.len * nouns.len}
	for adjective in adjectives {
		for noun in nouns {
			all << '${adjective}-${noun}'
		}
	}
	assert random_name(&all) == none
}
