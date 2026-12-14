// SPDX-License-Identifier: GPL-3.0-or-later
module vimsearch

import sync.arc

fn parsed_replacement(text string) Replacement {
	return parse_replacement(&text) or { panic('expected replacement') }
}

fn rejected_replacement(text string) {
	assert parse_replacement(&text) == none
}

fn test_replacement_parser_delimiters_escapes_phases_and_flags() {
	a := parsed_replacement('/a\\(b\\)\\+\\{2\\}/\\1-$-\\$-\\9/gciIngg')
	assert a.search == 'a(b)+{2}'
	assert a.replacement == '$1-$$-$$-$9'
	assert a.case_sensitive or { false }
	assert a.flag_c && a.flag_n && a.flag_g
	drop_owned(a)
	b := parsed_replacement('#(x)\\#y#z\\#\\q#gg#ignored')
	assert b.search == '\\(x\\)#y'
	assert b.replacement == 'z#\\q'
	assert !b.flag_g
	drop_owned(b)
	c := parsed_replacement('/unterminated\\')
	assert c.search == 'unterminated' && c.replacement == ''
	drop_owned(c)
	d := parsed_replacement('/x/y/gi/IGNORED')
	assert d.case_sensitive or { true } == false
	drop_owned(d)
	for text in ['', 'axay', '7x7y', '"x"y', '|x|y', "'x'y", 'éxéy', 'ⅧxⅧy', '\u0345x\u0345y'] {
		rejected_replacement(text)
	}
	e := parsed_replacement('😀x😀y😀g')
	assert e.search == 'x' && e.replacement == 'y' && e.flag_g
	drop_owned(e)
	escaped_input := 'a+b.c#d&x-y~z(λ)'
	assert escape_regex(&escaped_input) == 'a\\+b\\.c\\#d\\&x\\-y\\~z\\(λ\\)'
}

fn reject_action(kind ActionKind, text string) {
	if value := decode_action(kind, &text) {
		drop_owned(value)
		assert false
	}
}

fn test_action_serde_defaults_required_values_and_unknown_field_rejection() {
	assert int(no_search_options()) == 0
	assert int(SearchOptions.whole_word) == 1
	assert int(SearchOptions.case_sensitive) == 2
	assert int(SearchOptions.include_ignored) == 4
	assert int(SearchOptions.regex) == 8
	assert int(SearchOptions.one_match_per_line) == 16
	assert int(SearchOptions.backwards) == 32
	for kind in [ActionKind.move_to_next, .move_to_previous, .search_under_cursor,
		.search_under_cursor_previous] {
		empty := '{}'
		action := decode_action(kind, &empty) or { panic(err.msg()) }
		match action {
			MoveToNext {
				assert action.case_sensitive && action.regex && !action.partial_word
			}
			MoveToPrevious {
				assert action.case_sensitive && action.regex && !action.partial_word
			}
			SearchUnderCursor {
				assert action.case_sensitive && action.regex && !action.partial_word
			}
			SearchUnderCursorPrevious {
				assert action.case_sensitive && action.regex && !action.partial_word
			}
			else {
				assert false
			}
		}
		drop_owned(action)
		reject_action(kind, '{"unknown":true}')
		reject_action(kind, '{"case_sensitive":null}')
		reject_action(kind, '{"regex":1}')
	}
	search_json := '{"backwards":true,"regex":false}'
	action := decode_action(.search, &search_json) or { panic(err.msg()) }
	if action is Search {
		assert action.backwards && !action.regex
	} else {
		assert false
	}
	drop_owned(action)
	find_json := '{"query":"λ","backwards":false}'
	find := decode_action(.find_command, &find_json) or { panic(err.msg()) }
	if find is FindCommand {
		assert find.query == 'λ' && !find.backwards
	} else {
		assert false
	}
	drop_owned(find)
	for text in ['{}', '{"query":"q"}', '{"backwards":true}', '{"query":null,"backwards":false}',
		'{"query":"q","backwards":false,"extra":1}'] {
		reject_action(.find_command, text)
	}
	for text in ['null', '[]', 'false', '{"regex":null}'] { reject_action(.search, text) }
	reject_action(.replace_command, '{}')
}

struct SubscriptionRecord implements Owned {
	id u64
mut:
	handlers []DismissHandler
}

struct SearchRecord implements Owned {
	query        string
	options      ?SearchOptions
	select_match bool
	id           u64
}

struct SelectRecord implements Copy {
	direction Direction
	count     u64
}

struct FixtureStrings implements Owned {
mut:
	query       string
	replacement string
	register    string
	text        string
}

__global (
	f_strings             FixtureStrings
	f_next                int
	f_created             [512]int
	f_dropped             [512]int
	f_kind                [512]int
	f_entities            []arc.Arc[vimsearch.Entity]
	f_subscriptions       []SubscriptionRecord
	f_jobs                []Job
	f_trace               []string
	f_searches            []SearchRecord
	f_selects             []SelectRecord
	f_motions             []SearchMotion
	f_operators           []Operator
	f_restored            []AnchorRange
	f_current             []AnchorRange
	f_after               []AnchorRange
	f_has_after           bool
	f_missing             [4]bool
	f_bar_present         bool
	f_show                bool
	f_active              bool
	f_smartcase           bool
	f_suggestion          ?string
	f_settings            Settings
	f_count               ?u64
	f_count_calls         int
	f_forced_calls        int
	f_query_snapshot      bool
	f_snapshot_selection  OffsetRange
	f_characters          []Character
	f_word_range          OffsetRange
	f_word_offset         int
	f_valid               ?bool
	f_restore_calls       int
	f_last_options        SearchOptions
	f_replacement_present bool
	f_bindings            []ActionKind
	f_poll_pending        int
	f_poll_error          bool
	f_range_error         bool
	f_range_available     bool
	f_range               RowRange
	f_ranges              []AnchorRange
	f_line_row            u32
	f_notify_count        int
)

fn fixture_release(id u64) {
	i := int(id)
	assert f_created[i] == 1 && f_dropped[i] == 0
	f_dropped[i]++
	if f_kind[i] == 8 {
		for j in 0 .. f_subscriptions.len {
			if f_subscriptions[j].id == id {
				for f_subscriptions[j].handlers.len > 0 {
					drop_owned(f_subscriptions[j].handlers.pop())
				}
			}
		}
	}
}

fn fixture_resource(kind int) Resource {
	f_next++
	assert f_next < 512
	f_created[f_next] = 1
	f_kind[f_next] = kind
	return resource(u64(f_next), fixture_release)
}

fn alive(value &Resource) {
	assert value.id() != 0 && f_dropped[int(value.id())] == 0
}

fn trace(text string) { f_trace << text }

struct NativeError implements Owned, Drop {
mut:
	native Resource
}

fn (_ &NativeError) msg() string { return 'native search error' }

fn (_ &NativeError) code() int { return 0 }

@[markused]
fn (mut value NativeError) drop() { value.native.drop() }

fn fixture_error() IError { return NativeError{ native: fixture_resource(9) } }

fn fixture_entity(native &Resource, kind EntityKind) ?arc.Arc[vimsearch.Entity] {
	alive(native)
	trace('find:${kind}')
	if f_missing[int(kind)] { return none }
	for i in 0 .. f_entities.len {
		if f_entities[i].get().kind == kind { return f_entities[i].clone() }
	}
	return none
}

fn fixture_bar(pane &Entity) ?arc.Arc[vimsearch.Entity] {
	alive(&pane.native)
	trace('bar')
	if !f_bar_present { return none }
	for i in 0 .. f_entities.len {
		if f_entities[i].get().kind == .search_bar { return f_entities[i].clone() }
	}
	return none
}

fn fixture_count() ?u64 {
	f_count_calls++
	value := f_count
	f_count = none
	return value
}

fn fixture_forced() { f_forced_calls++ }

fn fixture_settings() Settings { return f_settings }

fn fixture_selections(native &Resource) []AnchorRange {
	alive(native)
	return f_current.clone()
}

fn fixture_valid(native &Resource, _ Anchor) ?bool {
	alive(native)
	return f_valid
}

fn fixture_restore(native &Resource, values []AnchorRange) {
	alive(native)
	f_restore_calls++
	f_restored = values.clone()
}

fn fixture_query_snapshot(native &Resource) ?Snapshot {
	alive(native)
	if !f_query_snapshot { return none }
	return Snapshot{ native: fixture_resource(6), selection: f_snapshot_selection, characters: f_characters.clone() }
}

fn fixture_classify(snapshot &Snapshot, c rune) CharKind {
	alive(&snapshot.native)
	if c in [` `, `\t`, `\r`, `\n`] { return .whitespace }
	if c == `_` || is_unicode_alphanumeric(c) { return .word }
	return .punctuation
}

fn fixture_word(snapshot &Snapshot, offset int) OffsetRange {
	alive(&snapshot.native)
	f_word_offset = offset
	return f_word_range
}

fn fixture_text(snapshot &Snapshot, _ OffsetRange) string {
	alive(&snapshot.native)
	return f_strings.text.clone()
}

fn fixture_offset(native &Resource, offset int) {
	alive(native)
	trace('offset:${offset}')
	f_current = [anchor_range(offset)]
}

fn fixture_vim_command(native &Resource, command VimCommand) {
	alive(native)
	trace('vim:${command}')
}

fn fixture_mode(native &Resource, mode Mode, preserve bool) {
	alive(native)
	trace('mode:${mode}:${preserve}')
}

fn fixture_operator(native &Resource, value &Operator) {
	alive(native)
	f_operators << value.clone()
}

fn fixture_motion(native &Resource, motion SearchMotion) {
	alive(native)
	f_motions << motion
}

fn fixture_register(name rune, value string) {
	assert name == `/`
	f_strings.register = value
}

fn fixture_bind(native &Resource, action ActionKind) {
	alive(native)
	f_bindings << action
}

fn fixture_show(bar &Entity) bool {
	alive(&bar.native)
	trace('show')
	return f_show
}

fn fixture_bar_command(bar &Entity, command BarCommand) {
	alive(&bar.native)
	trace('bar:${command}')
}

fn fixture_replacement(bar &Entity, present bool, text &string) {
	alive(&bar.native)
	f_replacement_present = present
	f_strings.replacement = text.clone()
}

fn fixture_options(bar &Entity, options SearchOptions) {
	alive(&bar.native)
	f_last_options = options
	trace('options')
}

fn fixture_active(bar &Entity) bool {
	alive(&bar.native)
	trace('active')
	return f_active
}

fn fixture_select(bar &Entity, direction Direction, count u64) {
	alive(&bar.native)
	f_selects << SelectRecord{ direction: direction, count: count }
	trace('select:${direction}:${count}')
	if f_has_after { f_current = f_after.clone() }
}

fn fixture_query(bar &Entity) string {
	alive(&bar.native)
	return f_strings.query.clone()
}

fn fixture_suggestion(bar &Entity) ?string {
	alive(&bar.native)
	if value := f_suggestion { return value.clone() }
	return none
}

fn fixture_smartcase(bar &Entity) bool {
	alive(&bar.native)
	return f_smartcase
}

fn fixture_uppercase(bar &Entity, value &string) bool {
	alive(&bar.native)
	return value.contains('A') || value.contains('Ω')
}

fn fixture_search(bar &Entity, query &string, options ?SearchOptions, select_match bool) Resource {
	alive(&bar.native)
	value := fixture_resource(7)
	f_searches << SearchRecord{ query: query.clone(), options: options, select_match: select_match, id: value.id() }
	f_strings.query = query.clone()
	trace('search')
	return value
}

fn fixture_subscribe(bar &Entity, handler DismissHandler) Resource {
	alive(&bar.native)
	value := fixture_resource(8)
	f_subscriptions << SubscriptionRecord{ id: value.id(), handlers: [handler] }
	return value
}

fn fixture_resolve(native &Resource, editor &Entity, _ &CommandRange) !RangeResolution {
	alive(native)
	alive(&editor.native)
	trace('range')
	if f_range_error { return fixture_error() }
	return RangeResolution{ available: f_range_available, range: f_range }
}

fn fixture_snapshot(editor &Entity) Snapshot {
	alive(&editor.native)
	return Snapshot{ native: fixture_resource(6) }
}

fn fixture_line_len(snapshot &Snapshot, row u32) u32 {
	alive(&snapshot.native)
	f_line_row = row
	return 17
}

fn fixture_anchor(snapshot &Snapshot, point Point, bias Bias) Anchor {
	alive(&snapshot.native)
	return Anchor{ offset: int(point.row) * 100 + int(point.column), revision: 7, bias: bias }
}

fn fixture_ranges(editor &Entity, values &[]AnchorRange) {
	alive(&editor.native)
	f_ranges = values.clone()
	trace('ranges')
}

fn fixture_clear_ranges(editor &Entity) {
	alive(&editor.native)
	f_ranges.clear()
	trace('clear_ranges')
}

fn fixture_notify(workspace &Entity, text &string) {
	alive(&workspace.native)
	assert text.contains('native')
	f_notify_count++
	trace('notify')
}

fn fixture_poll(future &Resource) !bool {
	alive(future)
	if f_poll_error { return fixture_error() }
	if f_poll_pending > 0 {
		f_poll_pending--
		return false
	}
	return true
}

fn fixture_schedule(job Job) { f_jobs << job }

fn fixture_log(text &string) { trace('error:${*text}') }

fn fixture_host() Host {
	return Host{ find_entity: fixture_entity, search_bar: fixture_bar, take_count: fixture_count, take_forced_motion: fixture_forced, settings: fixture_settings, selections: fixture_selections, anchor_valid: fixture_valid, restore_selections: fixture_restore, query_snapshot: fixture_query_snapshot, classify: fixture_classify, surrounding_word: fixture_word, text_for_range: fixture_text, select_offset_no_scroll: fixture_offset, vim_command: fixture_vim_command, switch_mode: fixture_mode, push_operator: fixture_operator, search_motion: fixture_motion, set_register: fixture_register, bind_action: fixture_bind, bar_show: fixture_show, bar_command: fixture_bar_command, bar_replacement: fixture_replacement, bar_options: fixture_options, bar_active: fixture_active, bar_select: fixture_select, bar_query: fixture_query, bar_suggestion: fixture_suggestion, bar_smartcase: fixture_smartcase, bar_uppercase: fixture_uppercase, bar_search: fixture_search, subscribe_dismissed: fixture_subscribe, resolve_range: fixture_resolve, snapshot: fixture_snapshot, line_len: fixture_line_len, anchor: fixture_anchor, set_search_ranges: fixture_ranges, clear_search_ranges: fixture_clear_ranges, notify_error: fixture_notify, poll_search: fixture_poll, schedule: fixture_schedule, log_error: fixture_log }
}

fn anchor_range(offset int) AnchorRange {
	return AnchorRange{ start: Anchor{ offset: offset, revision: 7 }, end: Anchor{ offset: offset, revision: 7 } }
}

fn fixture_reset() {
	for i in 1 .. f_next + 1 {
		assert f_created[i] == f_dropped[i], 'retained native ${i}, kind ${f_kind[i]}'
	}
	assert f_entities.len == 0 && f_jobs.len == 0 && f_subscriptions.len == 0
	f_next = 0
	f_created = [512]int{}
	f_dropped = [512]int{}
	f_kind = [512]int{}
	f_trace.clear()
	f_selects.clear()
	f_bindings.clear()
	f_restored.clear()
	f_ranges.clear()
	f_current = [anchor_range(0)]
	f_after = [anchor_range(20)]
	f_has_after = true
	f_missing = [4]bool{}
	f_bar_present = true
	f_show = true
	f_active = true
	f_smartcase = false
	f_strings.query = 'old query'
	f_suggestion = none
	f_settings = Settings{}
	f_count = none
	f_count_calls = 0
	f_forced_calls = 0
	f_query_snapshot = true
	f_snapshot_selection = OffsetRange{}
	f_characters = [Character{ value: `x`, offset: 0 }]
	f_word_range = OffsetRange{ start: 0, end: 1 }
	f_word_offset = -1
	f_strings.text = 'x'
	f_valid = true
	f_restore_calls = 0
	f_last_options = no_search_options()
	f_strings.replacement = ''
	f_replacement_present = false
	f_strings.register = ''
	f_poll_pending = 0
	f_poll_error = false
	f_range_error = false
	f_range_available = true
	f_range = RowRange{ start: 2, end: 4 }
	f_line_row = 0
	f_notify_count = 0
	f_entities << entity(.pane, fixture_resource(2))
	f_entities << entity(.workspace, fixture_resource(3))
	f_entities << entity(.editor, fixture_resource(4))
	f_entities << entity(.search_bar, fixture_resource(5))
}

fn fixture_vim(init VimInit) arc.Arc[vimsearch.VimCell] {
	return new_vim(fixture_resource(1), fixture_host(), init)
}

fn fixture_cleanup() {
	for f_jobs.len > 0 { drop_owned(f_jobs.pop()) }
	for f_entities.len > 0 {
		mut value := f_entities.pop()
		value.drop()
	}
	for f_subscriptions.len > 0 {
		value := f_subscriptions.pop()
		assert value.handlers.len == 0
		drop_owned(value)
	}
	for f_searches.len > 0 { drop_owned(f_searches.pop()) }
	for f_motions.len > 0 { drop_owned(f_motions.pop()) }
	for f_operators.len > 0 { drop_owned(f_operators.pop()) }
	for i in 1 .. f_next + 1 {
		assert f_created[i] == 1 && f_dropped[i] == 1, 'native ${i}, kind ${f_kind[i]}, released ${f_dropped[i]} times'
	}
}

fn fixture_finish(owner arc.Arc[vimsearch.VimCell]) {
	drop_owned(owner)
	fixture_cleanup()
}

fn run_once() bool {
	mut job := f_jobs.pop()
	ready := poll_job(mut job)
	if ready { drop_owned(job) } else { f_jobs << job }
	return ready
}

fn dispatch_dismissal() {
	assert f_subscriptions.len > 0
	last := f_subscriptions.len - 1
	dismissed(&f_subscriptions[last].handlers[0])
}

fn release_bar() {
	mut value := f_entities.pop()
	assert value.get().kind == .search_bar
	value.drop()
	f_bar_present = false
}

fn test_search_registration_setup_dismissal_reset_and_subscription_ownership() {
	fixture_reset()
	f_current = [anchor_range(5), anchor_range(9)]
	f_count = 3
	f_settings = Settings{ use_regex_search: true, case_sensitive: true }
	owner := fixture_vim(VimInit{ mode: .visual, temp_mode: true, operator_stack: [Operator{ name: 'delete'.to_owned(), data: 'saved'.to_owned() }] })
	register(&owner)
	assert f_bindings.len == 10 && f_bindings[0] == .move_to_next && f_bindings[9] == .replace_command
	search(&owner, &Search{ backwards: true })
	state := inspect(&owner)
	assert state.direction == .previous && state.count == 3 && state.prior_mode == .insert
	assert state.prior_selections.len == 2 && state.prior_operator_count == 1 && state.subscription_count == 1
	assert !state.cmd_f_search && !state.helix_select
	drop_owned(state)
	assert f_last_options.has(.regex) && f_last_options.has(.backwards) && f_last_options.has(.case_sensitive)
	assert !f_replacement_present && f_count_calls == 1 && f_forced_calls == 1
	first_subscription := f_subscriptions[0].id
	dispatch_dismissal()
	assert f_restore_calls == 1 && f_restored.len == 2 && f_restored[1].start.offset == 9
	dispatch_dismissal()
	assert f_restore_calls == 1
	search(&owner, &Search{ regex: false })
	assert f_dropped[int(first_subscription)] == 1
	search_deploy(&owner)
	after := inspect(&owner)
	assert after.cmd_f_search && after.prior_mode == .visual && after.prior_selections.len == 0 && after.subscription_count == 0
	drop_owned(after)
	assert f_trace.last() == 'vim:propagate'
	fixture_finish(owner)
}

fn test_search_early_returns_and_regex_setting_gate() {
	for branch in 0 .. 4 {
		fixture_reset()
		owner := fixture_vim(VimInit{})
		f_missing[0] = branch == 0
		f_bar_present = branch != 1
		f_show = branch != 2
		f_settings = Settings{ use_regex_search: false }
		search(&owner, &Search{})
		assert f_count_calls == if branch == 0 { 0 } else { 1 }
		state := inspect(&owner)
		assert state.subscription_count == if branch == 3 { 1 } else { 0 }
		drop_owned(state)
		assert !f_last_options.has(.regex)
		fixture_finish(owner)
	}
}

fn test_search_submit_counts_modes_operators_register_and_invalid_editor_anchors() {
	for invalid in 0 .. 3 {
		fixture_reset()
		f_current = [anchor_range(12)]
		f_after = [anchor_range(30)]
		f_strings.query = 'remembered'
		f_valid = if invalid == 2 { ?bool(none) } else { ?bool(invalid == 0) }
		owner := fixture_vim(VimInit{})
		set_search_state(&owner, SearchState{ direction: .previous, count: 3, prior_selections: [anchor_range(10)], prior_mode: .insert, prior_operator: [Operator{ name: 'delete', data: 'operator' }] })
		search_submit(&owner)
		assert f_selects.len == 1 && f_selects[0].direction == .previous && f_selects[0].count == 2
		assert f_strings.register == 'remembered' && f_operators.len == 1
		assert f_motions.len == 1 && f_motions[0].new_selections[0].start.offset == 30
		assert f_motions[0].prior_selections.len == if invalid == 0 { 1 } else { 0 }
		state := inspect(&owner)
		assert state.count == 1 && state.prior_selections.len == 0 && state.prior_operator_count == 0 && state.mode == .insert
		drop_owned(state)
		assert 'mode:insert:true' in f_trace
		fixture_finish(owner)
	}
}

fn test_search_submit_helix_empty_selections_and_saturating_count() {
	for branch in 0 .. 4 {
		fixture_reset()
		owner := fixture_vim(VimInit{})
		f_current = if branch == 1 { []AnchorRange{} } else { [anchor_range(9)] }
		prior := if branch == 3 { [anchor_range(9)] } else { []AnchorRange{} }
		set_search_state(&owner, SearchState{ count: if branch == 3 { 4 } else { 0 }, prior_selections: prior, helix_select: branch == 0 })
		search_submit(&owner)
		if branch == 0 {
			assert 'bar:select_all_matches' in f_trace && 'active' !in f_trace && f_motions.len == 0
		}
		if branch == 1 {
			assert 'active' in f_trace && f_selects.len == 0
		}
		if branch >= 2 {
			assert f_selects[0].count == if branch == 3 { 4 } else { 0 }
		}
		fixture_finish(owner)
	}
}

fn test_next_previous_matches_command_find_reset_and_short_circuit() {
	fixture_reset()
	owner := fixture_vim(VimInit{ mode: .visual })
	set_search_state(&owner, SearchState{ cmd_f_search: true, direction: .previous })
	f_count = 2
	move_to_next_match(&owner, &MoveToNextMatch{})
	move_to_previous_match(&owner, &MoveToPreviousMatch{})
	assert f_selects.len == 2 && f_selects[0].direction == .previous && f_selects[0].count == 2
	assert f_selects[1].direction == .next && f_selects[1].count == 1
	assert 'mode:normal:false' in f_trace && 'vim:sync_settings' in f_trace
	f_trace.clear()
	f_active = false
	move_to_match_internal(&owner, .next)
	assert 'active' in f_trace && 'show' !in f_trace && f_selects.len == 2
	state := inspect(&owner)
	assert !state.cmd_f_search && state.mode == .normal
	drop_owned(state)
	fixture_finish(owner)
}

fn test_cursor_scan_unicode_word_priority_owned_capture_and_async_motion() {
	fixture_reset()
	f_characters = [Character{ value: `(`, offset: 0 }, Character{ value: ` `, offset: 1 },
		Character{ value: `é`, offset: 2 }, Character{ value: `)`, offset: 4 }]
	f_word_range = OffsetRange{ start: 2, end: 5 }
	f_strings.text = 'A+B'
	f_count = 4
	f_poll_pending = 1
	owner := fixture_vim(VimInit{ mode: .visual })
	weak := owner.downgrade()
	move_to_next(&owner, &MoveToNext{ regex: false })
	assert f_word_offset == 4 && 'offset:2' in f_trace
	assert f_searches[0].query == 'A\\+B'
	options := f_searches[0].options or { no_search_options() }
	assert options.has(.case_sensitive) && options.has(.whole_word) && !options.has(.regex)
	assert f_jobs.len == 1 && owner.strong_count() == 2
	drop_owned(owner)
	assert !run_once()
	if retained := weak.upgrade() {
		assert retained.strong_count() == 2
		drop_owned(retained)
	} else {
		assert false
	}
	assert run_once()
	assert weak.upgrade() == none
	assert f_motions.len == 1 && f_motions[0].prior_selections[0].start.offset == 0
	assert f_selects[0].count == 4 && f_motions[0].new_selections[0].start.offset == 20
	drop_owned(weak)
	fixture_cleanup()
}

fn test_under_cursor_punctuation_newline_selection_fallback_and_cleared_operator() {
	for branch in 0 .. 4 {
		fixture_reset()
		owner := fixture_vim(VimInit{ mode: .visual, operator_stack: [Operator{ name: 'delete' }] })
		if branch == 0 {
			f_characters = [Character{ value: `(`, offset: 0 }, Character{ value: `)`, offset: 1 },
				Character{ value: `\n`, offset: 2 }, Character{ value: `w`, offset: 3 }]
			f_word_range = OffsetRange{ start: 0, end: 2 }
			f_strings.text = '()'
		} else if branch == 1 {
			f_snapshot_selection = OffsetRange{ start: 1, end: 4 }
			f_suggestion = 'selection*'
		} else {
			f_query_snapshot = false
			if branch == 3 { f_show = false }
		}
		search_under_cursor_previous(&owner, &SearchUnderCursorPrevious{ partial_word: true })
		assert f_jobs.len == 0
		state := inspect(&owner)
		assert state.mode == .normal && state.direction == .previous
		assert state.operator_count == if branch >= 2 { 0 } else { 1 }
		drop_owned(state)
		if branch == 0 {
			assert f_word_offset == 1 && f_searches[0].query == '\\(\\)'
		}
		if branch == 1 {
			assert f_word_offset == -1 && f_searches[0].query == 'selection\\*'
		}
		if branch == 2 {
			assert f_searches[0].query == '' && !f_searches[0].select_match && f_searches[0].options == none
		}
		if branch == 3 {
			assert f_searches.len == 0
		}
		for i in 0 .. f_searches.len {
			assert f_dropped[int(f_searches[i].id)] == 1
		}
		fixture_finish(owner)
	}
}

fn test_cursor_task_bar_death_and_pending_cancellation_release_strong_vim() {
	for cancel in [false, true] {
		fixture_reset()
		owner := fixture_vim(VimInit{})
		weak := owner.downgrade()
		move_to_previous(&owner, &MoveToPrevious{})
		drop_owned(owner)
		if cancel {
			drop_owned(f_jobs.pop())
		} else {
			release_bar()
			assert run_once()
			assert f_trace.last().starts_with('error:')
		}
		assert weak.upgrade() == none
		drop_owned(weak)
		fixture_cleanup()
	}
}

fn test_find_command_smartcase_weak_entity_capture_and_search_error_cleanup() {
	for branch in 0 .. 3 {
		fixture_reset()
		f_smartcase = true
		f_strings.query = if branch == 0 { 'lower' } else { 'ΩUpper' }
		f_poll_error = branch == 2
		owner := fixture_vim(VimInit{})
		weak := owner.downgrade()
		find_command(&owner, &FindCommand{ query: '', backwards: true })
		assert owner.strong_count() == 1 && f_jobs.len == 1
		options := f_searches[0].options or { no_search_options() }
		assert options.has(.regex) && options.has(.case_sensitive) == (branch != 0)
		drop_owned(owner)
		assert weak.upgrade() == none
		assert run_once()
		if branch == 2 {
			assert f_selects.len == 0 && f_trace.last().starts_with('error:')
		} else {
			assert f_selects[0].direction == .previous && f_selects[0].count == 1
		}
		drop_owned(weak)
		fixture_cleanup()
	}
}

fn test_replace_range_gdefault_case_and_auto_completion_sequence() {
	for branch in 0 .. 4 {
		fixture_reset()
		f_settings = Settings{ case_sensitive: true, gdefault: branch >= 2 }
		f_smartcase = branch == 1
		owner := fixture_vim(VimInit{})
		value := Replacement{ search: 'lower'.to_owned(), replacement: 'updated'.to_owned(), flag_g: branch % 2 == 1 }
		replace_command(&owner, &ReplaceCommand{ replacement: value })
		assert f_ranges.len == 1 && f_ranges[0].start.offset == 200 && f_ranges[0].start.bias == .before
		assert f_ranges[0].end.offset == 417 && f_ranges[0].end.bias == .after && f_line_row == 4
		assert f_replacement_present && f_strings.replacement == 'updated' && f_jobs.len == 1
		options := f_searches[0].options or { no_search_options() }
		assert options.has(.case_sensitive) == (branch != 1)
		assert options.has(.one_match_per_line) == !((branch >= 2) != (branch % 2 == 1))
		assert run_once()
		assert 'bar:select_last_match' in f_trace && 'bar:replace_all' in f_trace && 'clear_ranges' in f_trace
		assert 'vim:move_start_of_line' in f_trace && !f_last_options.has(.one_match_per_line)
		assert f_searches.len == 2 && f_searches[1].options == none && !f_searches[1].select_match
		fixture_finish(owner)
	}
}

fn test_replace_confirm_and_count_flags_preserve_source_early_returns() {
	for branch in 0 .. 3 {
		fixture_reset()
		f_show = branch != 2
		owner := fixture_vim(VimInit{})
		value := Replacement{ search: '', replacement: 'new', case_sensitive: false, flag_n: branch > 0, flag_c: true }
		replace_command(&owner, &ReplaceCommand{ replacement: value })
		if branch == 0 {
			assert 'bar:focus_replace' in f_trace && f_jobs.len == 1
			assert run_once()
			assert 'bar:select_first_match' in f_trace && 'bar:replace_all' !in f_trace
			assert f_ranges.len == 1 && 'options' !in f_trace && f_searches.len == 1
		} else {
			assert f_jobs.len == 0 && 'vim:move_start_of_line' in f_trace
			if branch == 1 {
				assert f_dropped[int(f_searches[0].id)] == 1
			} else {
				assert f_searches.len == 0
			}
		}
		fixture_finish(owner)
	}
}

fn test_replace_missing_entities_range_errors_weak_vim_and_cancellation() {
	for branch in 0 .. 4 {
		fixture_reset()
		f_missing[0] = branch == 0
		f_range_error = branch == 1
		owner := fixture_vim(VimInit{})
		weak := owner.downgrade()
		replace_command(&owner, &ReplaceCommand{ replacement: Replacement{ search: 'q' } })
		assert f_trace[0..3] == ['find:pane', 'find:workspace', 'find:editor']
		if branch == 0 {
			assert f_searches.len == 0
		} else {
			assert f_jobs.len == 1
		}
		if branch == 1 {
			assert f_notify_count == 1 && f_ranges.len == 0
		}
		drop_owned(owner)
		assert weak.upgrade() == none
		if branch == 3 {
			drop_owned(f_jobs.pop())
		} else if branch > 0 {
			assert run_once()
			assert 'vim:move_start_of_line' !in f_trace && 'bar:replace_all' in f_trace
		}
		drop_owned(weak)
		fixture_cleanup()
	}
}
