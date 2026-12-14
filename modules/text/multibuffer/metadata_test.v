// SPDX-License-Identifier: GPL-3.0-or-later
module multibuffer

fn metadata_fixture(buffer &BufferSnapshot, request MetadataRequest) MetadataResponse {
	match request.kind {
		.classifier_at {
			return MetadataResponse{ classifier: CharClassifier{ scope: LanguageScope{ word_characters: [`-`], completion_query_characters: [`.`], linked_edit_characters: [`:`] } } }
		}
		.scope_at {
			return MetadataResponse{ scope: LanguageScope{ line_comment_prefixes: ['// '], documentation_prefix: '/// ', override_name: 'comment' } }
		}
		.settings, .settings_at {
			return MetadataResponse{ settings: LanguageSettings{ tab_size: 2, extend_comment_on_newline: true, indent_guides: IndentGuideSettings{ enabled: true } } }
		}
		.language_at { return MetadataResponse{ language: Language{ id: 7, name: 'fixture' } } }
		.language_indent_size { return MetadataResponse{ indent_size: IndentSize{ len: 2 } } }
		.indent_size_for_line {
			start := buffer.point_to_offset(Point{ row: request.row })
			end := start + buffer.line_len(request.row)
			chars := buffer.text[start..end].runes()
			mut indent := IndentSize{}
			if chars.len > 0 && chars[0] in [` `, `\t`] {
				indent.kind = if chars[0] == `\t` { .tab } else { .space }
				for c in chars {
					if c != chars[0] { break }
					indent.len++
				}
			}
			return MetadataResponse{ indent_size: indent }
		}
		.suggested_indents {
			assert request.indent_size.len == 2
			mut indents := []RowIndent{}
			for row in request.rows {
				indents << RowIndent{ row: row, indent: IndentSize{ len: row + 1 } }
			}
			return MetadataResponse{ indents: indents }
		}
		.innermost_brackets, .enclosing_brackets, .bracket_ranges {
			pairs := [
				BracketPair{ open: OffsetRange{ start: 0, end: 1 }, close: OffsetRange{ start: buffer.len() - 1, end: buffer.len() } },
				BracketPair{ open: OffsetRange{ start: 2, end: 3 }, close: OffsetRange{ start: 5, end: 6 } },
			]
			if request.kind == .innermost_brackets {
				for pair in pairs.reverse() {
					if request.bracket_filter(buffer, pair.open, pair.close) {
						return MetadataResponse{ brackets: [pair] }
					}
				}
				return MetadataResponse{}
			}
			return MetadataResponse{ brackets: pairs }
		}
		.text_objects {
			assert request.options.native_id == 3
			return MetadataResponse{
				text_objects: [
					Ranged[TextObject]{ range: OffsetRange{ start: 2, end: 6 }, value: TextObject{ native_id: 8, kind: 'function' } },
					Ranged[TextObject]{ range: OffsetRange{ end: buffer.len() }, value: TextObject{ native_id: 9 } },
				]
			}
		}
		.redacted_ranges {
			return MetadataResponse{ redacted_ranges: [OffsetRange{ start: 2, end: 4 }] }
		}
		.runnable_ranges {
			return MetadataResponse{
				runnables: [
					RunnableRange{ native_id: 1, run_range: OffsetRange{ start: request.range.start, end: request.range.end - 1 }, tags: ['test'] },
					RunnableRange{ native_id: 2, run_range: request.range },
				]
			}
		}
		.diagnostics {
			return MetadataResponse{ diagnostics: [DiagnosticEntry{ range: OffsetRange{ start: 2, end: 4 }, diagnostic: Diagnostic{ native_id: 3, group_id: 5, message: 'fixture' } }] }
		}
		.syntax_ancestor {
			return MetadataResponse{ syntax_node: SyntaxNode{ native_id: 9, range: OffsetRange{ start: 2, end: 6 } } }
		}
		.outline, .symbols {
			range := TextAnchorRange{ start: buffer.anchor_after(2), end: buffer.anchor_before(6) }
			return MetadataResponse{ outline_items: [NativeOutlineItem{ depth: 2, range: range, selection_range: range, source_range_for_text: range, text: 'symbol', highlight_ranges: [HighlightRange{ range: OffsetRange{ end: 6 }, highlight_id: 4 }], name_ranges: [OffsetRange{ end: 6 }], body_range: range, annotation_range: range }] }
		}
		.selections {
			assert request.include_local
			return MetadataResponse{ selections: [NativeSelectionSet{ replica_id: 7, line_mode: true, cursor_shape: .block, selections: [NativeSelection{ id: 9, start: buffer.anchor_before(0), end: buffer.anchor_after(buffer.len()), reversed: true, goal: SelectionGoal{ native_id: 11 } }] }] }
		}
	}
}

fn metadata_snapshot(text string) MultiBufferSnapshot {
	return metadata_excerpt_snapshot(text, 0, text.len)
}

fn metadata_excerpt_snapshot(text string, start int, end int) MultiBufferSnapshot {
	buffer := BufferSnapshot{ id: 1, text: text, file: File{ id: 2, path: 'fixture.v', file_name: 'fixture.v' }, metadata: BufferMetadata{ has_diagnostics: true, native: metadata_fixture } }
	path := PathKey{ sort_key: 'fixture.v' }
	range := TextAnchorRange{ start: buffer.anchor_after(start), end: buffer.anchor_before(end) }
	excerpt := new_excerpt(path.clone(), 0, &buffer, ExcerptRange{ context: range, primary: range }, false)
	return MultiBufferSnapshot{
		singleton:               true
		show_headers:            true
		all_diff_hunks_expanded: true
		excerpts:                [excerpt.clone()]
		path_keys:               [path.clone()]
		buffers:                 BufferStateSnapshots{
			snapshots: {
				u64(1): BufferStateSnapshot{ path_key: path, buffer_snapshot: buffer }
			}
		}
		diff_transforms:         [DiffTransform{ kind: .buffer_content, text_summary: excerpt.text_summary }]
	}
}

fn test_metadata_words_use_scope_unicode_and_byte_ranges() {
	snapshot := metadata_snapshot('αβ-name.test\n次')
	assert snapshot.is_inside_word(2, none)
	word := snapshot.surrounding_word(5, none)
	assert word.range == OffsetRange{ end: 9 }
	assert (word.kind or { panic('missing kind') }) == .word
	completion := snapshot.surrounding_word(10, CharScopeContext.completion)
	assert completion.range == OffsetRange{ start: 5, end: 14 }
	assert snapshot.char_kind_before(0, none) == none
	assert (snapshot.char_kind_before(2, none) or { panic('missing kind') }) == .word
	assert !snapshot.is_inside_word(14, none)
	assert snapshot.surrounding_word(14, none).range.end == 14
}

fn test_metadata_whitespace_and_previous_nonblank_are_unicode_aware() {
	snapshot := metadata_snapshot('x\n\u2003\t\n \n')
	assert snapshot.is_line_whitespace_upto(6)
	assert !snapshot.is_line_whitespace_upto(1)
	assert (snapshot.prev_non_blank_row(3) or { panic('missing row') }) == 0
	assert snapshot.prev_non_blank_row(0) == none
}

fn test_metadata_partial_line_indent_clips_native_prefix_and_visible_text() {
	snapshot := metadata_excerpt_snapshot('xx  foo\n  bar\nzz', 2, 13)
	assert snapshot.line_indent_for_row(0).spaces == 2
	assert snapshot.indent_size_for_line(0).len == 0
	assert snapshot.line_len(0) == 5
	assert snapshot.indent_size_for_line(1).len == 2
	assert snapshot.max_row() == 1
	line := snapshot.buffer_line_for_row(0) or { panic('missing visible line') }
	assert line.range.start == Point{ column: 2 }
	assert line.range.end == Point{ column: 7 }
}

fn test_metadata_line_length_retains_utf8_utf16_units() {
	snapshot := metadata_snapshot('a😀β\nq')
	assert snapshot.line_len(0) == 7
	assert snapshot.line_len_utf16(0) == 4
	assert snapshot.max_point() == Point{ row: 1, column: 1 }
}

fn test_metadata_comment_extension_handles_line_and_documentation_prefixes() {
	snapshot := metadata_snapshot('  // text\n  /// doc\n  code')
	context := MetadataContext{}
	assert snapshot.indent_and_comment_for_line(0, &context) == '  // '
	assert snapshot.indent_and_comment_for_line(1, &context) == '  /// '
	assert snapshot.indent_and_comment_for_line(2, &context) == '  '
}

fn test_metadata_suggested_indent_maps_excerpt_rows_and_stops_callback() {
	snapshot := metadata_excerpt_snapshot('unused\nfirst\nsecond\nthird', 7, 25)
	context := MetadataContext{}
	result := snapshot.suggested_indents([0, 1], &context)
	assert result[0].len == 2
	assert result[1].len == 3
	mut collector := &IndentCollector{}
	snapshot.suggested_indents_callback([0, 1], fn [mut collector] (row int, indent IndentSize) ControlFlow {
		collector.entries << RowIndent{ row: row, indent: indent }
		return .break_
	}, &context)
	assert collector.entries.len == 1
}

fn test_metadata_brackets_filter_before_choosing_innermost() {
	snapshot := metadata_excerpt_snapshot('xx(ab)yz', 2, 6)
	pairs := snapshot.enclosing_bracket_ranges(OffsetRange{ end: 4 }) or { panic('missing excerpt') }
	assert pairs.len == 1
	assert pairs[0] == BracketPair{ open: OffsetRange{ end: 1 }, close: OffsetRange{ start: 3, end: 4 } }
	pair := snapshot.innermost_enclosing_bracket_ranges(OffsetRange{ start: 1, end: 2 }, fn (_ &BufferSnapshot, outer OffsetRange, close OffsetRange) bool {
		assert outer == OffsetRange{ start: 2, end: 6 }
		assert close == OffsetRange{ start: 5, end: 6 }
		return true
	}) or { panic('missing brackets') }
	assert pair == pairs[0]
	assert (snapshot.bracket_ranges(OffsetRange{ end: 4 }) or { panic('missing') }).len == 1
}

fn test_metadata_text_objects_and_syntax_stay_within_excerpt() {
	snapshot := metadata_excerpt_snapshot('xx(ab)yz', 2, 6)
	objects := snapshot.text_object_ranges(OffsetRange{ end: 4 }, TreeSitterOptions{ native_id: 3 })
	assert objects.len == 1
	assert objects[0].range == OffsetRange{ end: 4 }
	assert objects[0].value.kind == 'function'
	ancestor := snapshot.syntax_ancestor(OffsetRange{ start: 1, end: 2 }) or { panic('missing ancestor') }
	assert ancestor.range == OffsetRange{ end: 4 }
	assert ancestor.node.native_id == 9
}

fn test_metadata_redaction_predicate_controls_native_query() {
	snapshot := metadata_snapshot('abcdefgh')
	assert snapshot.redacted_ranges(OffsetRange{ end: 8 }, fn (file ?File) bool {
		return file != none
	}) == [OffsetRange{ start: 2, end: 4 }]
	assert snapshot.redacted_ranges(OffsetRange{ end: 8 }, fn (_ ?File) bool { return false }).len == 0
}

fn test_metadata_runnable_end_is_strict_and_anchor_biases_survive() {
	snapshot := metadata_snapshot('abcdefgh')
	items := snapshot.runnable_ranges(AnchorRange{ start: snapshot.anchor_before(0), end: snapshot.anchor_after(8) })
	assert items.len == 1
	assert items[0].runnable.native_id == 1
	assert items[0].range.start.bias() == .right
	assert items[0].range.end.bias() == .left
	assert items[0].range.end.to_offset(&snapshot) == 7
}

fn test_metadata_diagnostics_lift_and_preserve_buffer_and_group() {
	snapshot := metadata_excerpt_snapshot('xxabcdef', 2, 8)
	assert snapshot.has_diagnostics()
	items := snapshot.diagnostics_with_buffer_ids_in_range(OffsetRange{ end: 6 })
	assert items.len == 1
	assert items[0].buffer_id == 1
	assert items[0].range == OffsetRange{ end: 2 }
	assert snapshot.diagnostics_in_range(OffsetRange{ end: 6 })[0].diagnostic.message == 'fixture'
	assert snapshot.diagnostic_group(2, 5).len == 0
	assert snapshot.diagnostic_group(1, 6).len == 0
	assert snapshot.diagnostic_group(1, 5)[0].range == PointRange{ end: Point{ column: 2 } }
}

fn test_metadata_outline_maps_every_anchor_range_and_payload() {
	snapshot := metadata_snapshot('abcdefgh')
	outline := snapshot.outline(none) or { panic('missing outline') }
	assert outline.items.len == 1
	item := outline.items[0]
	assert item.text == 'symbol'
	assert item.depth == 2
	assert item.range.start.path == 0
	assert item.selection_range == item.range
	assert item.source_range_for_text == item.range
	assert (item.body_range or { panic('missing body') }) == item.range
	assert (item.annotation_range or { panic('missing annotation') }) == item.range
	assert item.highlight_ranges[0].highlight_id == 4
	symbols := snapshot.symbols_containing(3, none) or { panic('missing symbols') }
	assert symbols.buffer_id == 1
	assert symbols.items[0] == item
}

fn test_metadata_selections_clip_without_losing_replica_or_goal() {
	snapshot := metadata_snapshot('abcdefgh')
	query := AnchorRange{ start: snapshot.anchor_after(2), end: snapshot.anchor_before(6) }
	items := snapshot.selections_in_range(query, true)
	assert items.len == 1
	assert items[0].replica_id == 7
	assert items[0].line_mode
	assert items[0].cursor_shape == .block
	assert items[0].selection.start == query.start
	assert items[0].selection.end == query.end
	assert items[0].selection.reversed
	assert items[0].selection.goal.native_id == 11
}

fn test_metadata_immutable_getters_do_not_consume_snapshots() {
	snapshot := metadata_snapshot('abcdefgh')
	for _ in 0 .. 3 {
		assert (snapshot.buffer_for_id(1) or { panic('lost buffer') }).text == 'abcdefgh'
		assert (snapshot.file_at(2) or { panic('lost file') }).path == 'fixture.v'
		assert (snapshot.language_at(2) or { panic('lost language') }).id == 7
		assert (snapshot.path_for_buffer(1) or { panic('lost path') }).sort_key == 'fixture.v'
		assert (snapshot.path_key_index_for_buffer(1) or { panic('missing index') }) == 0
	}
	assert snapshot.show_headers()
	assert snapshot.all_diff_hunks_expanded()
	assert snapshot.buffer_for_id(2) == none
	assert snapshot.excerpt_containing(OffsetRange{ end: 8 }) != none
}

fn test_metadata_line_indents_are_lazy_bidirectional_and_keep_blank_kind() {
	snapshot := metadata_snapshot('root\n \titem\n\nend')
	mut forward := snapshot.line_indents(0, accept_buffer)
	first := forward.next() or { panic('missing row') }
	assert first.row == 0 && !first.indent.line_blank
	second := forward.next() or { panic('missing row') }
	assert second.row == 1 && second.indent.tabs == 1 && second.indent.spaces == 1
	blank := forward.next() or { panic('missing row') }
	assert blank.row == 2 && blank.indent.is_line_empty()
	mut backward := snapshot.reversed_line_indents(3, accept_buffer)
	assert (backward.next() or { panic('missing') }).row == 3
	assert (backward.next() or { panic('missing') }).row == 2
	mut rejected := snapshot.line_indents(0, fn (_ &BufferSnapshot) bool { return false })
	assert rejected.next() == none
}

fn test_metadata_enclosing_indent_shifts_block_start_and_closes_boundary() {
	snapshot := metadata_snapshot('root\n  child\n    nested\n  sibling\nend')
	mut task := snapshot.enclosing_indent(1)
	poll := task.poll()
	assert !poll.pending
	result := poll.result or { panic('missing enclosing indent') }
	assert result.range == OffsetRange{ start: 1, end: 2 }
	assert result.indent.spaces == 2
	mut end_task := snapshot.enclosing_indent(4)
	assert end_task.poll().result == none
}

fn test_metadata_enclosing_indent_yields_and_resumes_blank_scan() {
	snapshot := metadata_snapshot('root\n  child\n' + '\n'.repeat(250) + 'end\n')
	mut task := snapshot.enclosing_indent(150)
	mut yields := 0
	mut result := ?EnclosingIndentResult(none)
	for _ in 0 .. 30 {
		poll := task.poll()
		if poll.pending {
			yields++
			continue
		}
		result = poll.result
		break
	}
	assert yields >= 4
	value := result or { panic('missing result after yields') }
	assert value.range == OffsetRange{ start: 0, end: 251 }
	assert value.indent.raw_len() == 0
	assert (task.poll().result or { panic('lost result') }) == value
}

fn test_metadata_indent_guides_close_before_blank_dedent() {
	snapshot := metadata_snapshot('root\n  one\n    two\n\nend')
	context := MetadataContext{}
	guides := snapshot.indent_guides_in_range(PointRange{ end: Point{ row: 4 } }, false, &context)
	assert guides.len == 2
	assert guides[0].depth == 1 && guides[0].start_row == 2 && guides[0].end_row == 2
	assert guides[1].depth == 0 && guides[1].start_row == 1 && guides[1].end_row == 2
	assert guides[0].tab_size == 2
	assert guides[0].buffer_id == 1
}

fn metadata_base_fixture(buffer &BufferSnapshot, request MetadataRequest) MetadataResponse {
	assert buffer.id == 2
	return metadata_fixture(buffer, request)
}

fn test_metadata_deleted_hunk_uses_borrowed_base_snapshot() {
	mut snapshot := metadata_snapshot('after')
	base := BufferSnapshot{ id: 2, text: 'old', file: File{ id: 3, path: 'before.v', file_name: 'before.v' }, metadata: BufferMetadata{ native: metadata_base_fixture } }
	snapshot.diffs = [DiffStateSnapshot{ buffer_id: 1, diff: BufferDiffSnapshot{ id: 5, buffer_id: 1, base_text: base.clone(), removed_rows: 1 } }]
	snapshot.diff_transforms = [
		DiffTransform{ kind: .deleted_hunk, buffer_id: 1, text_summary: text_summary('old'), base_text_byte_range: OffsetRange{ end: 3 }, deleted_hunk_info: DiffTransformHunkInfo{ buffer_id: 1, hunk_start_anchor: snapshot.excerpts[0].range.context.start, excerpt_end: snapshot.excerpts[0].end_anchor() } },
		DiffTransform{ kind: .buffer_content, text_summary: text_summary('after') },
	]
	assert snapshot.buffer_for_id(2) == none
	assert (snapshot.file_at(1) or { panic('missing base file') }).path == 'before.v'
	assert (snapshot.file_at(3) or { panic('missing main file') }).path == 'fixture.v'
	assert (snapshot.language_at(1) or { panic('missing base language') }).id == 7
	assert snapshot.char_classifier_at(1).kind(`-`) == .word
	assert snapshot.language_scope_at(1) != none
	context := MetadataContext{}
	assert snapshot.language_settings_at(1, &context).tab_size == 2
	assert (snapshot.language_indent_size_at(1, &context) or { panic('missing base indent') }).len == 2
	added, removed := snapshot.total_changed_lines()
	assert added == 0 && removed == 1
	assert (snapshot.diff_for_buffer_id(1) or { panic('missing diff') }).id == 5
}
