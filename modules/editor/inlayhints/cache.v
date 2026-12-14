// SPDX-License-Identifier: GPL-3.0-or-later
module inlayhints

// At each buffer offset, differing biases choose Right. Re-bias fetched hints
// in place; return displayed hints in their existing order for reinsertion
// before new hints at the same position.
// inlay_hints.rs adapted L1590-L1595
// At each buffer offset all hints share one bias: right on conflict, otherwise the common bias.
// Modify fetched anchors in place. Return displayed inlays at offsets that switched to right in their current display order.
// Remove and reinsert those displayed inlays before fetched hints to retain their relative display order.
// end inlay_hints.rs adapted
pub fn normalize_hint_biases(mut fetched []FetchedHint, displayed &[]DisplayedHint, snapshot &Snapshot, host &Host) []Inlay {
	mut biases := map[u64]Bias{}
	for item in fetched {
		if old := biases[item.offset] {
			if old != item.hint.position.bias { biases[item.offset] = .right }
		} else {
			biases[item.offset] = item.hint.position.bias
		}
	}
	for item in displayed {
		if old := biases[item.offset] {
			if old != item.bias { biases[item.offset] = .right }
		} else {
			biases[item.offset] = item.bias
		}
	}
	for i in 0 .. fetched.len {
		if biases[fetched[i].offset] == .right {
			fetched[i].hint.position = host.bias_right(snapshot, fetched[i].hint.position)
		}
	}
	mut changed := map[u64]bool{}
	for item in displayed {
		if item.bias == .left && biases[item.offset] == .right { changed[item.offset] = true }
	}
	mut result := []Inlay{}
	for item in displayed {
		if changed[item.offset] {
			result << Inlay{ id: item.inlay.id, is_hint: item.inlay.is_hint, text: item.inlay.text.clone(), position: host.bias_right(snapshot, item.inlay.position) }
		}
	}
	return result
}

struct KindEntry {
	id   u64
	kind HintKind
}

struct DedupEntry {
	offset u64
	server u64
	text   string
}

fn inlay_from_hint(id u64, position Anchor, hint &InlayHint) Inlay {
	mut text := hint.text()
	if hint.padding_left && !text.starts_with(' ') { text = ' ' + text }
	if hint.padding_right && !text.ends_with(' ') { text += ' ' }
	return Inlay{ id: id, position: position, text: text }
}

pub fn (mut e Editor) apply_fetched_hints(buffer_id u64, query_version &Version, invalidation InvalidationStrategy, results &[]ChunkResult) {
	mut host := e.host.clone()
	defer { host.drop() }
	c := host.core.get()
	s := host.snapshot(e.id)
	// Keep displayed inlays, including their text and bias, for normalization.
	// inlay_hints.rs adapted L1365-L1366
	// Retain complete displayed inlays, including their text and anchor bias, because they participate in normalization.
	// end inlay_hints.rs adapted
	mut visible := []DisplayedHint{}
	for inlay in s.inlays {
		if !inlay.is_hint { continue }
		if anchor := host.resolve_anchor(&s, inlay.position) {
			if anchor.buffer_id == buffer_id {
				visible << DisplayedHint{ inlay: inlay.clone(), bias: inlay.position.bias, offset: anchor.offset }
			}
		}
	}
	if !e.has_cache { return }
	should_show := e.cache.should_show()
	_ := s.buffer(buffer_id) or { return }
	mut remove := []u64{}
	invalidating := invalidation.should_invalidate()
	// Cache invalidation can remove IDs needed to resolve hovering hints, and
	// editing one buffer may invalidate siblings. Remove stale displayed IDs;
	// subsequent requests restore still-valid hints from the shared LSP cache.
	// inlay_hints.rs adapted L1388-L1394
	// The cache has already invalidated IDs covered by this request, so stale displayed IDs may no longer resolve on hover.
	// Editing one buffer can also invalidate another buffer. Clear affected excerpts; subsequent LSP queries restore invalidated data and the cache restores unaffected data.
	// end inlay_hints.rs adapted
	if invalidating {
		for item in visible {
			e.cache.added_hints.delete(item.inlay.id)
			remove << item.inlay.id
		}
		// A concurrent scroll task may have finished first. Retain only ranges
		// answered by this task, so it cannot leave removed hints marked fetched.
		// inlay_hints.rs adapted L1403-L1408
		// An invalidating task removes all visible hints in the buffer but restores only its own chunks.
		// A concurrent scroll task may have completed first; its hints are removed too.
		// Retain fetched markers only for ranges answered by this task so new_lines_shown can request the missing chunks again.
		// end inlay_hints.rs adapted
		index := e.cache.chunk_index(buffer_id)
		if index >= 0 {
			mut retain := []RowRange{}
			for chunk in e.cache.hint_chunk_fetching[index].chunks {
				for result in results {
					if result.range == chunk {
						retain << chunk
						break
					}
				}
			}
			e.cache.hint_chunk_fetching[index].chunks = retain
		}
	}
	// Tracked displayed hints will not be inserted again, but their biases still
	// participate unless this buffer is being invalidated.
	// inlay_hints.rs adapted L1416-L1417
	// Surviving displayed hints remain in added_hints and will not be inserted again; include them explicitly in the shared-bias decision.
	// end inlay_hints.rs adapted
	mut surviving := []DisplayedHint{}
	if !invalidating && buffer_id !in e.cache.invalidate_hints_for_buffers {
		surviving = visible.clone()
	}
	// A chunk contains all servers' cached hints; colocated hints share a chunk.
	// inlay_hints.rs adapted L1434-L1435
	// Flatten cached hints from every server in each fetched chunk. Colocated hints always share a chunk.
	// end inlay_hints.rs adapted
	mut fetched := []FetchedHint{}
	for result in results {
		index := e.cache.chunk_index(buffer_id)
		if result.failed {
			message := 'Failed to query inlays for buffer row range ${result.range.start}..${result.range.end}, ${result.error_message}'
			host.log(&message)
			if index >= 0 && e.cache.hint_chunk_fetching[index].version.counters == query_version.counters {
				remove_chunk(mut e.cache.hint_chunk_fetching[index].chunks, result.range)
			}
			continue
		}
		if result.servers.len == 0 && index >= 0 {
			remove_chunk(mut e.cache.hint_chunk_fetching[index].chunks, result.range)
		}
		for server in result.servers {
			for item in server.hints {
				anchor := host.resolve_anchor(&s, item.hint.position) or { panic('cached hint must resolve in its buffer snapshot') }
				fetched << FetchedHint{ server_id: server.server_id, id: item.id, hint: item.hint.clone(), offset: anchor.offset }
			}
		}
	}
	rebiased := normalize_hint_biases(mut fetched, &surviving, &s, &host)
	// Splicing removes tracking IDs, including a reinserted ID. Save its kind,
	// with the fetched hint as fallback, so registration can happen afterward.
	// inlay_hints.rs adapted L1480-L1481
	// splice_inlays removes IDs from added_hints. Save each re-biased hint kind, using the fetched copy when it was not tracked, and restore it after splicing.
	// end inlay_hints.rs adapted
	mut rebiased_kinds := []KindEntry{}
	for inlay in rebiased {
		if kind := e.cache.added_hints[inlay.id] {
			rebiased_kinds << KindEntry{ id: inlay.id, kind: kind }
		} else {
			for item in fetched {
				if item.id == inlay.id {
					rebiased_kinds << KindEntry{ id: inlay.id, kind: item.hint.kind }
					break
				}
			}
		}
		remove << inlay.id
	}
	// Re-biased IDs are inserted separately. Every other ID enters at most once.
	// inlay_hints.rs adapted L1500-L1501
	// Re-biased displayed IDs are inserted separately. Every remaining fetched ID may be inserted only once in the batch.
	// end inlay_hints.rs adapted
	mut seen := map[u64]bool{}
	for hint in rebiased { seen[hint.id] = true }
	// Stable partition: displayed hints claim their dedup slots first, regardless
	// of server iteration order, while all remaining relative order is preserved.
	// inlay_hints.rs adapted L1507-L1509
	// Stable-partition already displayed hints first: they claim (offset, text) deduplication slots regardless of server iteration order.
	// Preserve relative order within both groups.
	// end inlay_hints.rs adapted
	mut ordered := []FetchedHint{}
	for item in fetched {
		if item.id in e.cache.added_hints || seen[item.id] { ordered << item.clone() }
	}
	for item in fetched {
		if item.id !in e.cache.added_hints && !seen[item.id] { ordered << item.clone() }
	}
	mut dedup := []DedupEntry{}
	mut accepted := []FetchedHint{}
	for item in ordered {
		// Hidden kinds must never consume another server's visible dedup slot.
		// inlay_hints.rs adapted L1518-L1519
		// Filter hidden kinds before reserving deduplication slots, or a hidden hint could suppress another server's identical visible hint.
		// end inlay_hints.rs adapted
		if !should_show || item.hint.kind !in e.cache.allowed_hint_kinds { continue }
		text := item.hint.text()
		mut found := false
		mut same_server := true
		// Match (offset, unpadded text), independently of anchor bias. Preserve
		// duplicates from the same server exactly as the Rust implementation does.
		// inlay_hints.rs adapted L1523-L1524
		// Deduplicate equal (buffer offset, unpadded text) across different servers, independently of anchor bias.
		// Identical hints from the same server are retained.
		// end inlay_hints.rs adapted
		for entry in dedup {
			if entry.offset == item.offset && entry.text == text {
				found = true
				same_server = entry.server == item.server_id
				break
			}
		}
		if !same_server { continue }
		if !found {
			dedup << DedupEntry{ offset: item.offset, server: item.server_id, text: text.clone() }
		}
		// inlay_hints.rs adapted L1538-L1538
		// Skip hints already displayed after they have claimed their deduplication slot; update added_hints after the splice.
		// end inlay_hints.rs adapted
		// Do this after dedup: a displayed hint still claims its slot.
		if item.id in e.cache.added_hints || seen[item.id] { continue }
		seen[item.id] = true
		accepted << item.clone()
	}
	// Stable insertion ordering uses the snapshot's CRDT positions and biases.
	mut order := []int{}
	for i, item in accepted {
		mut at := order.len
		for j, index in order {
			if host.compare(&s, item.hint.position, accepted[index].hint.position) < 0 {
				at = j
				break
			}
		}
		order.insert(at, i)
	}
	mut sorted := []FetchedHint{}
	mut anchors := []Anchor{}
	for index in order {
		sorted << accepted[index].clone()
		anchors << accepted[index].hint.position
	}
	positions := c.api.visible_anchors(c.id, &s, &anchors)
	if positions.len != sorted.len {
		panic('visible anchor adapter must preserve input cardinality')
	}
	// Re-biased displayed hints precede newly fetched hints at equal positions.
	// inlay_hints.rs adapted L1546-L1547
	// Insert re-biased displayed hints before fetched hints. The external inlay map puts later equal-position insertions after earlier ones.
	// end inlay_hints.rs adapted
	mut insert := rebiased.clone()
	for i, item in sorted {
		if positions[i].valid {
			insert << inlay_from_hint(item.id, positions[i].anchor, &item.hint)
		}
	}
	invalidate_buffers := e.cache.invalidate_hints_for_buffers.clone()
	e.cache.invalidate_hints_for_buffers.clear()
	if invalidate_buffers.len > 0 {
		for inlay in s.inlays {
			if !inlay.is_hint { continue }
			if anchor := host.resolve_anchor(&s, inlay.position) {
				if anchor.buffer_id in invalidate_buffers { remove << inlay.id }
			} else {
				remove << inlay.id
			}
		}
	}
	e.splice_inlays(&remove, &insert)
	// Register after splice: removal clears IDs even when they are reinserted.
	if e.has_cache {
		// inlay_hints.rs adapted L1579-L1580
		// Register fetched and re-biased IDs after splice_inlays, which removes tracking even for IDs reinserted by the same splice.
		// end inlay_hints.rs adapted
		for kind in rebiased_kinds { e.cache.added_hints[kind.id] = kind.kind }
		for item in sorted { e.cache.added_hints[item.id] = item.hint.kind }
	}
}
