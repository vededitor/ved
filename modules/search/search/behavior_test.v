module search

import modules.editor.editorsettingscore
import modules.project.projectsearchquery as query

fn test_settings_query_round_trip_and_transient_flags() {
	options := from_settings(editorsettingscore.SearchSettings{
		whole_word: true
		case_sensitive: true
		include_ignored: true
	})
	assert options.bits == 7
	literal := options.build_query('a.b'.to_owned(), query.PathMatcher{}, query.PathMatcher{}, false, none)!
	input := 'a.b axb A.b a.bz'.to_owned()
	assert literal.search_str(&input).len == 1
	assert !literal.inner.opened_only
	assert from_query(&literal) == options
	all := SearchOptions{bits: all_bits}
	regex := all.build_query('a.b'.to_owned(), query.PathMatcher{}, query.PathMatcher{}, true, [query.BufferHandle{id: 7}])!
	assert regex.one_match_per_line && regex.inner.full_paths && regex.inner.opened_only
	assert regex.inner.opened_buffers[0].id == 7
	assert from_query(&regex).bits == 15
	assert all.contains(.backwards)
}

fn test_regex_validation_and_literal_brackets() {
	literal := SearchOptions{bits: 16}.build_query('['.to_owned(), query.PathMatcher{}, query.PathMatcher{}, false, []query.BufferHandle{})!
	assert !literal.one_match_per_line && literal.inner.opened_only
	assert from_query(&literal) == no_options()
	SearchOptions{bits: 8}.build_query('['.to_owned(), query.PathMatcher{}, query.PathMatcher{}, false, none) or {
		assert err.msg().len > 0
		return
	}
	assert false
}

struct Recorder {
mut:
	events []string
	pending DeferredToast
	alive bool
}

fn (mut r Recorder) focus(handle u64) { r.events << 'focus ${handle}' }
fn (mut r Recorder) dispatch(action Action) { r.events << action.str() }
fn (mut r Recorder) toggle_buffer(bits u8) { r.events << 'buffer ${bits}' }
fn (mut r Recorder) toggle_project(bits u8) { r.events << 'project ${bits}' }

fn test_toolbar_targets_and_option_identity() {
	mut r := Recorder{}
	option := SearchOption.regex
	buffer := option.as_button(8, .buffer, 17)
	assert buffer.id() == 'Use Regular Expressions:0'
	assert buffer.icon == 'regex' && buffer.toggled
	buffer.click(mut r)
	bar := SearchOption.whole_word.as_button(8, .buffer_search_bar, 18)
	assert !bar.toggled
	bar.click(mut r)
	project := SearchOption.include_ignored.as_button(4, .project, 19)
	project.click(mut r)
	assert r.events == ['focus 17', 'toggle_regex', 'focus 18', 'buffer 1', 'project 4']
	assert SearchOption.case_sensitive.to_toggle_action() == .toggle_case_sensitive
	assert SearchOption.one_match_per_line.label() == 'One Match Per Line'
	assert SearchOption.backwards.label() == 'Search Backwards'
}

fn (mut r Recorder) defer_to_window(window u64, callback DeferredToast) {
	assert window == callback.window
	r.pending = callback
}

fn (mut r Recorder) workspace_for_window(window u64) ?u64 {
	assert window == 42
	if !r.alive { return none }
	return 7
}

fn (mut r Recorder) show_toast(workspace u64, id string, message string, autohide bool) {
	assert workspace == 7 && id == 'search.no_more_matches' && autohide
	r.events << message
}

fn test_deferred_notification_resolves_live_workspace() {
	mut r := Recorder{}
	show_no_more_matches(42, mut r)
	assert r.events.len == 0
	first := r.pending
	r.alive = true
	first.run(mut r)
	show_no_more_matches(42, mut r)
	second := r.pending
	r.alive = false
	second.run(mut r)
	assert r.events == ['No more matches']
}
