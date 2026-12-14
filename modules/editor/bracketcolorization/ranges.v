// SPDX-License-Identifier: GPL-3.0-or-later
module bracketcolorization

pub fn (mut editor Editor) colorize_brackets(invalidate bool, host &Host) {
	job := editor.prepare_colorize_brackets(invalidate, host) or { return }
	// Replacing the Drop owner cancels the previous GPUI task.
	editor.colorize_task = host.schedule(job, host)
}

pub fn (mut editor Editor) prepare_colorize_brackets(invalidate bool, host &Host) ?ColorizeJob {
	if !editor.full_mode { return none }
	if invalidate { editor.fetched_chunks.clear() }
	if editor.accent_data.len == 0 { return none }
	data := &editor.accent_data[0]
	accents := data.get().colors.clone()
	snapshot := host.snapshot(editor)
	visible := host.visible_excerpts(editor)
	mut excerpts := []VisibleExcerpt{}
	mut fetched := map[string][]RowRange{}
	for excerpt in visible {
		if !host.eligible_buffer(&excerpt.buffer) { continue }
		key := context_key(excerpt.excerpt.context)
		if chunks := editor.fetched_chunks[key] { fetched[key] = chunks.clone() }
		excerpts << excerpt.clone()
	}
	if !invalidate && (accents.len == 0 || excerpts.len == 0) { return none }
	return ColorizeJob{ invalidate: invalidate, accents: accents, snapshot: snapshot, excerpts: excerpts, fetched_chunks: fetched }
}


// This is the body of the source's background_spawn closure. A scheduler calls
// it off the UI thread, then transfers the result to apply_colorize_result.
pub fn run_colorize_job(mut job ColorizeJob, host &Host) ColorizeResult {
	mut matches := map[int][]AnchorRange{}
	if job.accents.len > 0 {
		for excerpt in job.excerpts {
			key := context_key(excerpt.excerpt.context)
			mut chunks := (job.fetched_chunks[key] or { []RowRange{} }).clone()
			groups := compute_bracket_ranges(&job.snapshot, &excerpt.buffer, excerpt.range, excerpt.excerpt, mut chunks, job.accents.len, host)
			job.fetched_chunks[key] = chunks
			for group in groups {
				mut ranges := (matches[group.accent] or { []AnchorRange{} }).clone()
				for range in group.ranges {
					mut low := 0
					mut high := ranges.len
					for low < high {
						middle := low + (high - low) / 2
						comparison := host.compare_anchor(&job.snapshot, ranges[middle].start, range.start)
						if comparison < 0 {
							low = middle + 1
						} else if comparison > 0 {
							high = middle
						} else {
							low = middle
							break
						}
					}
					ranges.insert(low, range)
				}
				matches[group.accent] = ranges
			}
		}
	}
	return ColorizeResult{ invalidate: job.invalidate, accents: job.accents.clone(), ranges: matches, fetched_chunks: clone_chunks(&job.fetched_chunks) }
}

fn clone_chunks(chunks &map[string][]RowRange) map[string][]RowRange {
	mut result := map[string][]RowRange{}
	for key, rows in chunks { result[key.clone()] = rows.clone() }
	return result
}

pub fn (mut editor Editor) apply_colorize_result(result ColorizeResult, host &Host) {
	if result.invalidate { host.clear_highlights(mut editor) }
	for key, chunks in result.fetched_chunks { editor.fetched_chunks[key.clone()] = chunks.clone() }
	for accent, ranges in result.ranges {
		if accent < 0 || accent >= result.accents.len { continue }
		host.highlight(mut editor, accent, ranges.clone(), result.accents[accent])
	}
}

pub fn compute_bracket_ranges(snapshot &MultiBufferSnapshot, buffer &BufferSnapshot, buffer_range OffsetRange, excerpt ExcerptRange, mut fetched []RowRange, accents_count int, host &Host) []AccentedRanges {
	context := host.context_offsets(buffer, excerpt.context)
	chunks := host.fetch_brackets(buffer, buffer_range, &fetched)
	mut result := []AccentedRanges{}
	for chunk in chunks {
		if chunk.range in fetched { continue }
		fetched << chunk.range
		for pair in chunk.pairs {
			color := pair.color_index or { continue }
			mut ranges := []AnchorRange{}
			mut valid := true
			for range in [pair.open_range, pair.close_range] {
				if context.start > range.start || range.end > context.end { continue }
				anchors := host.anchor_range_inside(buffer, range)
				start := host.anchor_in_buffer(snapshot, anchors.start) or {
					valid = false
					break
				}
				end := host.anchor_in_buffer(snapshot, anchors.end) or {
					valid = false
					break
				}
				ranges << AnchorRange{ start: start, end: end }
			}
			if valid {
				result << AccentedRanges{ accent: int(color % u64(accents_count)), ranges: ranges }
			}
		}
	}
	return result
}
