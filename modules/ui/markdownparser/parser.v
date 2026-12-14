// SPDX-License-Identifier: GPL-3.0-or-later
module markdownparser

import math

fn validate_range(source &string, range SourceRange) ! {
	if range.start < 0 || range.end < range.start || range.end > source.len {
		return error('parser adapter returned an invalid source range')
	}
	if (range.start < source.len && (*source)[range.start] & 0xc0 == 0x80)
		|| (range.end < source.len && (*source)[range.end] & 0xc0 == 0x80) {
		return error('parser adapter returned a range inside a UTF-8 character')
	}
}

fn validate_raw_parse(source &string, parsed &RawParse) ! {
	for index in 0 .. parsed.events.len { validate_range(source, parsed.events[index].range)! }
	for range in parsed.reference_definitions { validate_range(source, range)! }
}

fn convert_raw_tag(raw &RawTag) MarkdownTag {
	mut tag := MarkdownTag{
		kind: raw.kind
		level: raw.level
		quote_kind: raw.quote_kind
		list_start: raw.list_start
		metadata_kind: raw.metadata_kind
		link_type: raw.link_type
	}
	match raw.kind {
		.heading {
			if identifier := raw.identifier { tag.identifier = shared_text(identifier.clone()) }
			for index in 0 .. raw.classes.len { tag.classes << shared_text(raw.classes[index].clone()) }
			for index in 0 .. raw.attrs.len {
				attribute := &raw.attrs[index]
				mut value := ?SharedText(none)
				if present := attribute.value { value = shared_text(present.clone()) }
				tag.attrs << HeadingAttribute{key: shared_text(attribute.key.clone()), value: value}
			}
		}
		.link, .image {
			tag.dest_url = shared_text(raw.dest_url.clone())
			tag.title = shared_text(raw.title.clone())
			tag.link_id = shared_text(raw.link_id.clone())
		}
		.footnote_definition { tag.label = shared_text(raw.label.clone()) }
		.table { tag.alignments = raw.alignments.clone() }
		else {}
	}
	result := tag
	return result
}

fn push_spanned(mut state ParseState, item SpannedEvent) {
	state.push_event(item.range, item.event)
}

fn autolink_tag(url string) MarkdownTag {
	return MarkdownTag{
		kind: .link
		link_type: .autolink
		dest_url: shared_text(url)
		title: shared_text('')
		link_id: shared_text('')
	}
}

struct TextRange {
mut:
	source_range SourceRange
	merged_range SourceRange
	parsed string
}

fn take_text_prefix(text &string, mut range TextRange, prefix_len int) SpannedEvent {
	head := range.parsed[..prefix_len]
	tail := range.parsed[prefix_len..]
	event := event_for(text, SourceRange{
		start: range.source_range.start
		end: range.source_range.start + prefix_len
	}, &head)
	range.parsed = tail
	range.merged_range.start += prefix_len
	range.source_range.start += prefix_len
	return event
}

fn validate_links(text &string, links &[]SourceRange) ! {
	mut previous_end := 0
	for link in links {
		validate_range(text, link)!
		if link.is_empty() || link.start < previous_end {
			return error('linkify adapter returned unordered, overlapping, or empty URL ranges')
		}
		previous_end = link.end
	}
}

fn (event &RawSpannedEvent) merged_text() string {
	if event.kind == .text { return event.text.clone() }
	return ''
}

fn emit_merged_text(text &string, mut state ParseState, mut ranges []TextRange,
	within_link bool, host &ParserHost) ! {
	mut merged_text := ''
	for index in 0 .. ranges.len { merged_text += ranges[index].parsed }
	mut cursor := 0
	if !within_link {
		links := host.links(&merged_text)!
		validate_links(&merged_text, &links)!
		// Find links in the merged text
		for link in links {
			for cursor < ranges.len && ranges[cursor].merged_range.end <= link.start {
				push_spanned(mut state, event_for(text, ranges[cursor].source_range, &ranges[cursor].parsed))
				cursor++
			}
			if cursor >= ranges.len { continue }
			prefix_len := link.start - ranges[cursor].merged_range.start
			if prefix_len > 0 {
				push_spanned(mut state, take_text_prefix(text, mut ranges[cursor], prefix_len))
			}
			link_start_in_source := ranges[cursor].source_range.start
			mut link_end_in_source := ranges[cursor].source_range.end
			mut link_events := []SpannedEvent{}
			for cursor < ranges.len && ranges[cursor].merged_range.end <= link.end {
				link_end_in_source = ranges[cursor].source_range.end
				link_events << event_for(text, ranges[cursor].source_range, &ranges[cursor].parsed)
				cursor++
			}
			if cursor < ranges.len {
				suffix_prefix_len := link.end - ranges[cursor].merged_range.start
				if suffix_prefix_len > 0 {
					link_events << take_text_prefix(text, mut ranges[cursor], suffix_prefix_len)
					link_end_in_source = ranges[cursor].source_range.start
				}
			}
			link_range := SourceRange{start: link_start_in_source, end: link_end_in_source}
			state.push_event(link_range, MarkdownEvent{
				kind: .start
				tag: autolink_tag(merged_text[link.start..link.end])
			})
			for item in link_events {
				state.push_event(item.range, item.event.clone())
			}
			state.push_event(link_range, MarkdownEvent{
				kind: .end
				end_tag: MarkdownTagEnd{kind: .link}
			})
		}
	}
	for cursor < ranges.len {
		push_spanned(mut state, event_for(text, ranges[cursor].source_range, &ranges[cursor].parsed))
		cursor++
	}
}

fn (state ParseState) finish() ([]SpannedEvent, []int) {
	return state.events, state.root_block_starts
}

pub fn parse_markdown_with_options(text &string, parse_html bool, parse_heading_slugs bool,
	parse_metadata_blocks bool, host &ParserHost) !ParsedMarkdownData {
	mut state := ParseState{}
	mut language_names := map[string]SharedText{}
	mut language_paths := map[string]SharedText{}
	mut has_untagged_code_block := false
	mut html_blocks := map[int]ParsedHtmlBlock{}
	mut metadata_blocks := map[int]ParsedMetadataBlock{}
	mut within_link := false
	mut within_code_block := false
	mut within_metadata := false
	mut within_table := false
	mut current_metadata_block_start := ?int(none)
	mut metadata_block_content_range := ?SourceRange(none)
	mut parser := []RawSpannedEvent{}
	if parse_metadata_blocks {
		if candidate := yaml_frontmatter_candidate(text) {
			candidate_text := text[candidate.start..candidate.end]
			frontmatter := host.parse(&candidate_text, ParserOptions{yaml_style_metadata_blocks: true})!
			validate_raw_parse(&candidate_text, &frontmatter)!
			if frontmatter.events.len > 0 {
				first := &frontmatter.events[0]
				if first.kind == .start && first.tag.kind == .metadata_block
					&& first.tag.metadata_kind == .yaml_style {
					frontmatter_end := first.range.end
					for index in 0 .. frontmatter.events.len {
						if frontmatter.events[index].range.start >= frontmatter_end { break }
						parser << frontmatter.events[index].clone()
					}
				}
			}
		}
	}
	body_start := if parser.len == 0 { 0 } else { parser[parser.len - 1].range.end }
	body_text := text[body_start..]
	body := host.parse(&body_text, ParserOptions{})!
	validate_raw_parse(&body_text, &body)!
	mut link_definition_spans := []SourceRange{}
	for range in body.reference_definitions {
		link_definition_spans << SourceRange{start: range.start + body_start, end: range.end + body_start}
	}
	link_definition_spans.sort(a.start < b.start)
	for index in 0 .. body.events.len {
		mut shifted := body.events[index].clone()
		shifted.range.start += body_start
		shifted.range.end += body_start
		parser << shifted
	}
	events := parser
	mut parser_index := 0
	for parser_index < events.len {
		raw := &events[parser_index]
		range := events[parser_index].range
		parser_index++
		if within_metadata && !parse_metadata_blocks {
			if raw.kind == .end && raw.end_tag.kind == .metadata_block {
				within_metadata = false
				current_metadata_block_start = none
				metadata_block_content_range = none
			}
			continue
		}
		match raw.kind {
			.start {
				if raw.tag.kind == .html_block {
					state.push_event(range, MarkdownEvent{kind: .start, tag: MarkdownTag{kind: .html_block}})
					if parse_html {
						html_source := text[range.start..range.end]
						result := host.parse_html_block(&html_source, range)!
						if block := result.block {
							html_blocks[range.start] = block.clone()
							for parser_index < events.len {
								next := &events[parser_index]
								parser_index++
								if next.kind == .end && next.end_tag.kind == .html_block {
									state.push_event(next.range, MarkdownEvent{kind: .end, end_tag: next.end_tag})
									break
								}
							}
						}
					}
					continue
				}
				mut tag := convert_raw_tag(&raw.tag)
				match raw.tag.kind {
					.link { within_link = true }
					.metadata_block {
						within_metadata = true
						current_metadata_block_start = range.start
						metadata_block_content_range = none
						if !parse_metadata_blocks { continue }
					}
					.code_block {
						within_code_block = true
						if !raw.tag.code_fenced {
							tag.code_kind = .indented
							tag.code_metadata = CodeBlockMetadata{content_range: range, line_count: 1}
						} else {
							code_block_source := text[range.start..range.end]
							relative := extract_code_block_content_range(&code_block_source)
							content_range := SourceRange{start: relative.start + range.start, end: relative.end + range.start}
							is_fenced_closed := relative.end < code_block_source.len
							// Valid to use bytes since multi-byte UTF-8 doesn't use ASCII chars.
							mut line_count := 0
							for index in content_range.start .. content_range.end {
								if (*text)[index] == 10 { line_count++ }
							}
							tag.code_metadata = CodeBlockMetadata{
								content_range: content_range
								line_count: line_count
								is_fenced_closed: is_fenced_closed
							}
							trimmed := trim_metadata_range(&raw.tag.code_info, SourceRange{end: raw.tag.code_info.len})
							info := raw.tag.code_info[trimmed.start..trimmed.end]
							if info.len == 0 {
								has_untagged_code_block = true
								tag.code_kind = .fenced
							// Languages should never contain a slash, and PathRanges always should.
							// (Models are told to specify them relative to a workspace root.)
							} else if info.contains('/') {
								path_range := path_with_range(&info)
								language_paths[path_range.path.copy_text()] = path_range.path.clone()
								tag.code_kind = .fenced_src
								tag.code_path = path_range
							} else {
								language := shared_text(info)
								language_names[language.copy_text()] = language.clone()
								tag.code_kind = .fenced_lang
								tag.code_language = language
							}
						}
					}
					.table { within_table = true }
					// this is handled above separately
					.html_block {}
					else {}
				}
				state.push_event(range, MarkdownEvent{kind: .start, tag: tag})
			}
			.end {
				match raw.end_tag.kind {
					.link { within_link = false }
					.code_block { within_code_block = false }
					.metadata_block {
						within_metadata = false
						if parse_metadata_blocks {
							if block_start := current_metadata_block_start {
								if content_range := metadata_block_content_range {
									metadata_blocks[block_start] = ParsedMetadataBlock{
										rows: parse_metadata_table_rows(text, content_range)
										content_range: content_range
									}
								}
							}
						}
						current_metadata_block_start = none
						metadata_block_content_range = none
						if !parse_metadata_blocks { continue }
					}
					.table { within_table = false }
					else {}
				}
				state.push_event(range, MarkdownEvent{kind: .end, end_tag: raw.end_tag})
			}
			.text {
				if within_metadata {
					if content_range := metadata_block_content_range {
						metadata_block_content_range = SourceRange{
							start: math.min(content_range.start, range.start)
							end: math.max(content_range.end, range.end)
						}
					} else { metadata_block_content_range = range }
					state.push_event(range, MarkdownEvent{kind: .text})
					continue
				}
				if within_code_block {
					push_spanned(mut state, event_for(text, range, &raw.text))
					continue
				}
				mut last_len := raw.text.len
				mut ranges := [TextRange{
					source_range: range
					merged_range: SourceRange{end: last_len}
					parsed: raw.text.clone()
				}]
				for parser_index < events.len {
					next := &events[parser_index]
					merge_next := next.kind == .text
						|| (next.kind == .inline_html && parse_html && !is_br_tag(&next.text))
					if !merge_next { break }
					parser_index++
					next_text := next.merged_text()
					next_len := last_len + next_text.len
					ranges << TextRange{
						source_range: next.range
						merged_range: SourceRange{start: last_len, end: next_len}
						parsed: next_text
					}
					last_len = next_len
				}
				emit_merged_text(text, mut state, mut ranges, within_link, host)!
			}
			.code {
				code_source := text[range.start..range.end]
				relative := extract_code_content_range(&code_source)
				content_range := SourceRange{start: relative.start + range.start, end: relative.end + range.start}
				source := text[content_range.start..content_range.end]
				if within_table && source.contains(r'\|') {
					state.push_event(content_range, MarkdownEvent{kind: .substituted_code, text: raw.text.clone()})
				} else { state.push_event(content_range, MarkdownEvent{kind: .code}) }
			}
			.html { state.push_event(range, MarkdownEvent{kind: .html}) }
			.inline_html {
				state.push_event(range, MarkdownEvent{kind: if parse_html && is_br_tag(&raw.text) { EventKind.hard_break } else { EventKind.inline_html }})
			}
			.footnote_reference {
				state.push_event(range, MarkdownEvent{kind: .footnote_reference, label: shared_text(raw.text.clone())})
			}
			.soft_break { state.push_event(range, MarkdownEvent{kind: .soft_break}) }
			.hard_break { state.push_event(range, MarkdownEvent{kind: .hard_break}) }
			.rule { state.push_event(range, MarkdownEvent{kind: .rule}) }
			.task_list_marker { state.push_event(range, MarkdownEvent{kind: .task_list_marker, checked: raw.checked}) }
			.inline_math, .display_math {}
		}
	}
	parsed_events, starts := state.finish()
	heading_slugs := if parse_heading_slugs { build_heading_slugs(text, &parsed_events, host)! } else { map[string]int{} }
	footnote_definitions := build_footnote_definitions(&parsed_events)
	return ParsedMarkdownData{
		events: parsed_events
		language_names: language_names
		language_paths: language_paths
		root_block_starts: starts
		html_blocks: html_blocks
		metadata_blocks: metadata_blocks
		heading_slugs: heading_slugs
		footnote_definitions: footnote_definitions
		link_definition_spans: link_definition_spans
		has_untagged_code_block: has_untagged_code_block
	}
}

pub fn parse_links_only(text &string, host &ParserHost) ![]SpannedEvent {
	mut events := []SpannedEvent{}
	links := host.links(text)!
	validate_links(text, &links)!
	mut text_start := 0
	for link in links {
		if link.start > text_start {
			events << SpannedEvent{range: SourceRange{start: text_start, end: link.start}, event: MarkdownEvent{kind: .text}}
		}
		events << SpannedEvent{range: link, event: MarkdownEvent{kind: .start, tag: autolink_tag(text[link.start..link.end])}}
		events << SpannedEvent{range: link, event: MarkdownEvent{kind: .text}}
		events << SpannedEvent{range: link, event: MarkdownEvent{kind: .end, end_tag: MarkdownTagEnd{kind: .link}}}
		text_start = link.end
	}
	if text.len > text_start {
		events << SpannedEvent{range: SourceRange{start: text_start, end: text.len}, event: MarkdownEvent{kind: .text}}
	}
	result := events
	return result
}
