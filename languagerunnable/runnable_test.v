module languagerunnable

import sync.arc

fn resolve_first(local &[]RunnableMatchCapture, shared_captures &[]RunnableMatchCapture, buffer &BufferSnapshot) ?ResolvedRunnable {
	for capture in local {
		if capture.is_run() {
			return ResolvedRunnable{run_range: capture.range(), extra_captures: [ExtraCapture{'suite', 'local'}]}
		}
	}
	return none
}

fn make_config() RunnableConfig {
	return RunnableConfig{
		supports_grouped_runnables: true
		extra_captures: [RunnableCapture{kind: .named, name: 'suite'}, RunnableCapture{kind: .run_item}, RunnableCapture{kind: .run}]
		query: Query{properties: [[QueryProperty{key: 'tag', value: 'test'}, QueryProperty{key: 'tag', value: 'run'}, QueryProperty{key: 'other', value: 'ignored'}, QueryProperty{key: 'tag'}]]}
	}
}

fn test_grouping_sorted_ranges_shared_captures_and_cursor_end() {
	configuration := make_config()
	captures := [QueryCapture{2, Range{14, 17}}, QueryCapture{1, Range{13, 19}}, QueryCapture{2, Range{8, 10}}, QueryCapture{0, Range{0, 6}}, QueryCapture{1, Range{7, 12}}]
	grouped := group_runnable_matches(&captures, &configuration, Range{0, 30})
	assert grouped.groups.len == 2
	assert grouped.groups[0].range == Range{7, 12}
	assert grouped.groups[0].captures[0].range() == Range{8, 10}
	assert grouped.shared_captures.len == 1
	assert *(grouped.shared_captures[0].name()?) == 'suite'
	assert group_runnable_matches(&captures, &configuration, Range{12, 12}).groups.len == 0
	assert group_runnable_matches(&captures, &configuration, Range{13, 13}).groups.len == 1
	assert !range_overlaps_or_contains(Range{1, 1}, Range{0, 5})
}

fn test_group_resolver_local_overrides_shared_and_arc_is_shared() {
	buffer := BufferSnapshot{remote_id: 7, text: 'shared first second'}
	configuration := make_config()
	captures := [QueryCapture{0, Range{0, 6}}, QueryCapture{1, Range{7, 12}}, QueryCapture{2, Range{8, 10}}, QueryCapture{1, Range{13, 19}}, QueryCapture{2, Range{14, 17}}]
	language := arc.new(Language{name: 'Test', resolver: RunnableResolver{callback: resolve_first}})
	results := runnable_ranges_from_grouped_matches(&buffer, &captures, &configuration, 0, language.clone(), Range{0, 30})
	assert results.len == 2
	assert results[0].run_range == Range{8, 10}
	assert results[1].full_range == Range{13, 19}
	assert results[0].extra_captures['suite'] == 'local'
	assert results[0].runnable.tags.len == 2
	assert language.strong_count() == 3
	assert arc.ptr_eq(&language, &results[0].runnable.language)
	unresolved := arc.new(Language{name: 'No resolver'})
	assert runnable_ranges_from_grouped_matches(&buffer, &captures, &configuration, 0, unresolved, Range{0, 30}).len == 0
}

fn test_non_grouped_last_run_full_union_and_single_multi_tag_result() {
	buffer := BufferSnapshot{remote_id: 3, text: 'shared first second'}
	configuration := make_config()
	captures := [QueryCapture{0, Range{0, 6}}, QueryCapture{2, Range{8, 10}}, QueryCapture{2, Range{14, 17}}, QueryCapture{99, Range{0, 19}}]
	language := arc.new(Language{name: 'Test'})
	result := runnable_range_from_captures(&buffer, &captures, &configuration, 0, language.clone())?
	assert result.run_range == Range{14, 17}
	assert result.full_range == Range{0, 19}
	assert result.extra_captures['suite'] == 'shared'
	assert result.runnable.tags.len == 2
	assert result.buffer_id == 3
	assert result.runnable.language.get().name == 'Test'
	assert language.strong_count() == 2
	empty := []QueryCapture{}
	assert runnable_range_from_captures(&buffer, &empty, &configuration, 0, language.clone()) == none
}

fn test_lazy_iterator_skips_missing_config_and_flattens_groups() {
	language := arc.new(Language{name: 'Test', resolver: RunnableResolver{callback: resolve_first}})
	buffer := BufferSnapshot{
		remote_id: 7
		text: 'shared first second'
		configs: [?RunnableConfig(none), ?RunnableConfig(make_config())]
		syntax_matches: [SyntaxMatch{grammar_index: 0, language: language.clone()}, SyntaxMatch{
			grammar_index: 1
			language: language.clone()
			captures: [QueryCapture{1, Range{7, 12}}, QueryCapture{2, Range{8, 10}}, QueryCapture{1, Range{13, 19}}, QueryCapture{2, Range{14, 17}}]
		}]
	}
	mut iterator := runnable_ranges(&buffer, Range{0, 30})
	first := iterator.next()?
	second := iterator.next()?
	assert first.run_range == Range{8, 10}
	assert second.run_range == Range{14, 17}
	assert iterator.next() == none
	assert buffer.text == 'shared first second'
}
