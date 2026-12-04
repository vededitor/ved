// SPDX-License-Identifier: GPL-3.0-or-later
module predictioncli

fn rust_whitespace_only(text &string) bool {
	for value in text.runes() {
		if value !in [rune(0x09), 0x0a, 0x0b, 0x0c, 0x0d, 0x20, 0x85, 0xa0, 0x1680, 0x2000, 0x2001,
			0x2002, 0x2003, 0x2004, 0x2005, 0x2006, 0x2007, 0x2008, 0x2009, 0x200a, 0x2028, 0x2029,
			0x202f, 0x205f, 0x3000] {
			return false
		}
	}
	return true
}

pub fn code_token_ngrams(host &Host, code &string, ngram_size int) []string {
	mut reply := host.request(Request{ op: .tokenize, text: code.clone() }) or { panic(err.msg()) }
	defer { reply.drop() }
	mut tokens := []string{}
	for i in 0 .. reply.strings.len {
		if !rust_whitespace_only(&reply.strings[i]) { tokens << reply.strings[i].clone() }
	}
	if tokens.len < ngram_size { return [join_text(&tokens, '\x00')] }
	if ngram_size <= 0 { panic('window size must be non-zero') }
	mut result := []string{}
	for i in 0 .. tokens.len - ngram_size + 1 {
		window := tokens[i..i + ngram_size].clone()
		result << join_text(&window, '\x00')
	}
	return result
}

fn (host &Host) similarity(a &[]u32, b &[]u32) f64 {
	mut reply := host.request(Request{ op: .minhash_similarity, signature: a.clone(), other_signature: b.clone() }) or { panic(err.msg()) }
	defer { reply.drop() }
	return reply.decimal
}

pub fn greedy_max_min_diverse(host &Host, members &[]int, signatures &[][]u32, k int) []int {
	if members.len <= k { return members.clone() }
	mut selected := [members[0]]
	mut distances := map[int]f64{}
	for i in 1 .. members.len {
		member := members[i]
		first_signature := signatures[selected[0]].clone()
		member_signature := signatures[member].clone()
		distances[member] = 1.0 - host.similarity(&first_signature, &member_signature)
	}
	for selected.len < k {
		mut best := -1
		mut greatest := -1.0
		for member, distance in distances {
			if best == -1 || distance >= greatest {
				best = member
				greatest = distance
			}
		}
		if best == -1 { panic('min_dist should not be empty when selected.len() < k') }
		selected << best
		distances.delete(best)
		remaining := distances.keys()
		for member in remaining {
			best_signature := signatures[best].clone()
			member_signature := signatures[member].clone()
			distance := 1.0 - host.similarity(&best_signature, &member_signature)
			if distance < distances[member] { distances[member] = distance }
		}
	}
	return selected
}

fn find_parent(mut parent []int, start int) int {
	mut x := start
	for parent[x] != x {
		parent[x] = parent[parent[x]]
		x = parent[x]
	}
	return x
}

pub fn deduplicate_examples(host &Host, input &[]Example, max_per_cluster int) []Example {
	total_before_exact := input.len
	mut seen_positions := map[string]bool{}
	mut examples := []Example{}
	for input_id in 0 .. input.len {
		example := input[input_id].clone()
		if example.spec.cursor_position in seen_positions { continue }
		seen_positions[example.spec.cursor_position.clone()] = true
		examples << example
	}
	host.output(.log_info, 'exact duplicate filter: ${total_before_exact} examples → ${examples.len} examples (${total_before_exact - examples.len} removed)')
	mut parameters := host.request(Request{ op: .minhash_params, decimal: 0.5, number: 128 }) or { panic(err.msg()) }
	defer { parameters.drop() }
	params := parameters.params
	mut hasher_reply := host.request(Request{ op: .new_minhasher, number: params.bands * params.width }) or { panic(err.msg()) }
	defer { hasher_reply.drop() }
	mut hasher := hasher_reply.object() or { panic(err.msg()) }
	defer { hasher.drop() }
	mut index_reply := host.request(Request{ op: .new_minhash_index, number: params.bands, second_number: params.width, decimal: 0.5 }) or { panic(err.msg()) }
	defer { index_reply.drop() }
	mut index := index_reply.object() or { panic(err.msg()) }
	defer { index.drop() }
	mut signatures := [][]u32{}
	for i in 0 .. examples.len {
		shingles := code_token_ngrams(host, &examples[i].spec.cursor_position, 5)
		mut reply := host.request(Request{ op: .minhash_signature, objects: [hasher.clone()], strings: shingles }) or { panic(err.msg()) }
		signatures << reply.signature.clone()
		reply.drop()
	}
	for id in 0 .. signatures.len {
		host.effect(Request{ op: .minhash_insert, objects: [index.clone()], number: id, signature: signatures[id].clone() }) or { panic(err.msg()) }
	}
	mut parent := []int{}
	for id in 0 .. examples.len { parent << id }
	for id in 0 .. signatures.len {
		mut candidates := host.request(Request{ op: .minhash_query, objects: [index.clone()], signature: signatures[id].clone() }) or { panic(err.msg()) }
		for candidate in candidates.numbers {
			a := find_parent(mut parent, id)
			b := find_parent(mut parent, candidate)
			if a != b { parent[a] = b }
		}
		candidates.drop()
	}
	mut clusters := map[int][]int{}
	for id in 0 .. examples.len {
		root := find_parent(mut parent, id)
		clusters[root] << id
	}
	mut keep := map[int]bool{}
	for _, members in clusters {
		selected := greedy_max_min_diverse(host, &members, &signatures, max_per_cluster)
		for id in selected { keep[id] = true }
	}
	total := examples.len
	mut retained := []Example{}
	for id in 0 .. examples.len { if id in keep { retained << examples[id].clone() } }
	host.output(.log_info, 'near-duplicate filter: ${total} examples → ${retained.len} examples (${total - retained.len} removed)')
	return retained
}
