module languagerunnable

import sync.arc

pub struct Range {
pub:
	start int
	end int
}
pub enum CaptureKind { run run_item named }
pub struct RunnableCapture {
pub:
	kind CaptureKind
	name string
}

// Tree-sitter query captures and property settings are the typed sibling edge.
pub struct QueryCapture {
pub:
	index int
	byte_range Range
}
pub struct QueryProperty {
pub:
	key string
	value ?string
}
pub struct Query {
pub:
	properties [][]QueryProperty
}
pub struct RunnableConfig {
pub:
	supports_grouped_runnables bool
	extra_captures []RunnableCapture
	query Query
}
pub struct RunnableTag implements IClone {
pub:
	value string
}

pub struct RunnableMatchCapture implements IClone {
pub:
	capture_range Range
	kind CaptureKind
	capture_name string
}
pub fn (capture &RunnableMatchCapture) range() Range { return capture.capture_range }
pub fn (capture &RunnableMatchCapture) is_run() bool { return capture.kind == .run }
pub fn (capture &'a RunnableMatchCapture) name['a]() ?&'a string {
	if capture.kind == .named { return &capture.capture_name }
	return none
}

pub struct ExtraCapture {
pub:
	name string
	value string
}
pub struct ResolvedRunnable {
pub:
	run_range Range
	extra_captures []ExtraCapture
}

// Resolving language-specific captures is supplied by Language.context_provider.
pub type ResolveFn = fn (local &[]RunnableMatchCapture, shared_captures &[]RunnableMatchCapture, buffer &BufferSnapshot) ?ResolvedRunnable
pub struct RunnableResolver {
pub:
	@[required]
	callback ResolveFn
}
pub fn (resolver &RunnableResolver) resolve(local &[]RunnableMatchCapture, shared_captures &[]RunnableMatchCapture, buffer &BufferSnapshot) ?ResolvedRunnable {
	return resolver.callback(local, shared_captures, buffer)
}
pub struct Language {
pub:
	name string
	resolver ?RunnableResolver
}
pub struct Runnable {
pub:
	tags []RunnableTag
	language arc.Arc[Language]
	buffer int
}
pub struct RunnableRange {
pub:
	buffer_id int
	run_range Range
	full_range Range
	runnable Runnable
	extra_captures map[string]string
}

pub struct SyntaxMatch {
pub:
	grammar_index int
	pattern_index int
	captures []QueryCapture
	language arc.Arc[Language]
}
@[heap]
pub struct BufferSnapshot {
pub:
	remote_id int
	text string
	configs []?RunnableConfig
	syntax_matches []SyntaxMatch
}
fn (buffer &BufferSnapshot) text_for_range(range Range) string {
	return buffer.text[range.start..range.end]
}

// A lazy iterator retains a borrow of the supplied tree-sitter snapshot, like
// Rust's impl Iterator + '_; yielded ranges independently own their metadata.
pub struct RunnableRanges['a] {
	buffer &'a BufferSnapshot
	offset_range Range
mut:
	index int
	pending []RunnableRange
}
pub fn runnable_ranges['a](buffer &'a BufferSnapshot, offset_range Range) RunnableRanges['a] {
	return RunnableRanges['a]{buffer: buffer, offset_range: offset_range}
}
pub fn (mut iterator RunnableRanges['a]) next['a]() ?RunnableRange {
	for {
		if iterator.pending.len > 0 {
			// The pending queue transfers one owned result at a time.
			return iterator.pending.pop_left()
		}
		if iterator.index >= iterator.buffer.syntax_matches.len { return none }
		mat := &iterator.buffer.syntax_matches[iterator.index]
		iterator.index++
		if mat.grammar_index < 0 || mat.grammar_index >= iterator.buffer.configs.len { continue }
		config := iterator.buffer.configs[mat.grammar_index] or { continue }
		mut grouped := false
		if config.supports_grouped_runnables {
			for capture in mat.captures {
				if capture.index >= 0 && capture.index < config.extra_captures.len && config.extra_captures[capture.index].kind == .run_item {
					grouped = true
					break
				}
			}
		}
		if grouped {
			iterator.pending = runnable_ranges_from_grouped_matches(iterator.buffer, &mat.captures,
				&config, mat.pattern_index, mat.language.clone(), iterator.offset_range)
		} else if result := runnable_range_from_captures(iterator.buffer, &mat.captures, &config, mat.pattern_index, mat.language.clone()) {
			iterator.pending << result
		}
	}
	return none
}

pub struct RunnableMatchGroup {
pub:
	range Range
pub mut:
	captures []RunnableMatchCapture
}
pub struct GroupedRunnableMatches {
pub:
	groups []RunnableMatchGroup
	shared_captures []RunnableMatchCapture
}

pub fn runnable_tags_from_pattern(query &Query, pattern_index int) []RunnableTag {
	mut tags := []RunnableTag{}
	if pattern_index < 0 || pattern_index >= query.properties.len { return tags }
	for property in query.properties[pattern_index] {
		if property.key == 'tag' {
			if value := property.value { tags << RunnableTag{value.clone()} }
		}
	}
	return tags
}

pub fn range_overlaps_or_contains(range Range, offset_range Range) bool {
	if offset_range.start >= offset_range.end {
		return range.start <= offset_range.start && offset_range.start < range.end
	}
	return range.start < range.end && range.start < offset_range.end && offset_range.start < range.end
}

pub fn group_runnable_matches(captures &[]QueryCapture, config &RunnableConfig, offset_range Range) GroupedRunnableMatches {
	mut sorted := captures.clone()
	sorted.sort_with_compare(fn (a &QueryCapture, b &QueryCapture) int {
		if a.byte_range.start < b.byte_range.start { return -1 }
		if a.byte_range.start > b.byte_range.start { return 1 }
		if a.byte_range.end > b.byte_range.end { return -1 }
		if a.byte_range.end < b.byte_range.end { return 1 }
		return 0
	})
	mut groups := []RunnableMatchGroup{}
	mut shared := []RunnableMatchCapture{}
	mut current_range := Range{}
	mut has_current := false
	mut in_offset := false
	for capture in sorted {
		if capture.index < 0 || capture.index >= config.extra_captures.len { continue }
		range := capture.byte_range
		kind := &config.extra_captures[capture.index]
		if kind.kind == .run_item {
			in_offset = range_overlaps_or_contains(range, offset_range)
			current_range = range
			// Allocate the selected group directly in its final owning slot.
			// The Rust Option::take flush is equivalent because subsequent
			// captures only append to this group; no group can be removed.
			if in_offset { groups << RunnableMatchGroup{range: range} }
			has_current = true
			continue
		}
		resolved := RunnableMatchCapture{capture_range: range, kind: kind.kind,
			capture_name: if kind.kind == .named { kind.name.clone() } else { '' }}
		if has_current && current_range.start <= range.start && range.end <= current_range.end {
			if in_offset { groups[groups.len - 1].captures << resolved }
		} else {
			has_current = false
			shared << resolved
		}
	}
	return GroupedRunnableMatches{groups, shared}
}

pub fn runnable_ranges_from_grouped_matches(buffer &BufferSnapshot, captures &[]QueryCapture,
	config &RunnableConfig, pattern_index int, language arc.Arc[Language], offset_range Range) []RunnableRange {
	grouped := group_runnable_matches(captures, config, offset_range)
	mut shared_extras := map[string]string{}
	for capture in grouped.shared_captures {
		if name := capture.name() { shared_extras[name.clone()] = buffer.text_for_range(capture.range()) }
	}
	resolver := language.get().resolver or { return []RunnableRange{} }
	mut ranges := []RunnableRange{cap: grouped.groups.len}
	tags := runnable_tags_from_pattern(&config.query, pattern_index)
	for group in grouped.groups {
		resolved := resolver.resolve(&group.captures, &grouped.shared_captures, buffer) or { continue }
		mut extras := shared_extras.clone()
		for extra in resolved.extra_captures { extras[extra.name] = extra.value }
		ranges << RunnableRange{buffer_id: buffer.remote_id, run_range: resolved.run_range,
			full_range: group.range, runnable: Runnable{tags: tags.clone(), language: language.clone(), buffer: buffer.remote_id},
			extra_captures: extras}
	}
	return ranges
}

pub fn runnable_range_from_captures(buffer &BufferSnapshot, captures &[]QueryCapture,
	config &RunnableConfig, pattern_index int, language arc.Arc[Language]) ?RunnableRange {
	if captures.len == 0 { return none }
	mut full := captures[0].byte_range
	for capture in captures[1..] {
		if full.start > capture.byte_range.start { full = Range{capture.byte_range.start, full.end} }
		if full.end < capture.byte_range.end { full = Range{full.start, capture.byte_range.end} }
	}
	mut run := Range{}
	mut has_run := false
	mut extras := map[string]string{}
	for capture in captures {
		if capture.index < 0 || capture.index >= config.extra_captures.len { continue }
		kind := &config.extra_captures[capture.index]
		match kind.kind {
			.run { run = capture.byte_range; has_run = true }
			.run_item {}
			.named { extras[kind.name.clone()] = buffer.text_for_range(capture.byte_range) }
		}
	}
	if !has_run { return none }
	tags := runnable_tags_from_pattern(&config.query, pattern_index)
	return RunnableRange{buffer_id: buffer.remote_id, run_range: run, full_range: full,
		runnable: Runnable{tags: tags, language: language, buffer: buffer.remote_id}, extra_captures: extras}
}
