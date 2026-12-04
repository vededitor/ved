// SPDX-License-Identifier: GPL-3.0-or-later
module vimsearch

import sync.arc

pub fn register(owner &arc.Arc[vimsearch.VimCell]) {
	for action in [ActionKind.move_to_next, .move_to_previous, .search_under_cursor,
		.search_under_cursor_previous, .move_to_next_match, .move_to_previous_match, .search, .deploy,
		.find_command, .replace_command] {
		owner.get().host.bind_action(&owner.get().native, action)
	}
}

pub fn search_under_cursor(owner &arc.Arc[vimsearch.VimCell], action &SearchUnderCursor) {
	move_to_internal(owner, .next, action.case_sensitive, !action.partial_word, action.regex, false)
}

pub fn search_under_cursor_previous(owner &arc.Arc[vimsearch.VimCell], action &SearchUnderCursorPrevious) {
	move_to_internal(owner, .previous, action.case_sensitive, !action.partial_word, action.regex, false)
}

pub fn move_to_next(owner &arc.Arc[vimsearch.VimCell], action &MoveToNext) {
	move_to_internal(owner, .next, action.case_sensitive, !action.partial_word, action.regex, true)
}

pub fn move_to_previous(owner &arc.Arc[vimsearch.VimCell], action &MoveToPrevious) {
	move_to_internal(owner, .previous, action.case_sensitive, !action.partial_word, action.regex, true)
}

pub fn move_to_next_match(owner &arc.Arc[vimsearch.VimCell], _ &MoveToNextMatch) {
	guard := owner.get().borrow_mut()
	direction := guard.data.search[0].direction
	drop_owned(guard)
	move_to_match_internal(owner, direction)
}

pub fn move_to_previous_match(owner &arc.Arc[vimsearch.VimCell], _ &MoveToPreviousMatch) {
	guard := owner.get().borrow_mut()
	direction := guard.data.search[0].direction.opposite()
	drop_owned(guard)
	move_to_match_internal(owner, direction)
}

pub fn search(owner &arc.Arc[vimsearch.VimCell], action &Search) {
	host := owner.get().host
	pane := host.find_entity(&owner.get().native, .pane) or { return }
	defer { drop_owned(pane) }
	direction := if action.backwards { Direction.previous } else { Direction.next }
	count := host.take_count() or { u64(1) }
	host.take_forced_motion()
	prior := host.selections(&owner.get().native)
	bar := host.search_bar(pane.get()) or { return }
	defer { drop_owned(bar) }
	if !host.bar_show(bar.get()) { return }
	host.bar_command(bar.get(), .select_query)
	host.bar_command(bar.get(), .focus_self)
	empty := ''
	host.bar_replacement(bar.get(), false, &empty)
	mut options := no_search_options()
	settings := host.settings()
	if action.regex && settings.use_regex_search { options.set(.regex) }
	if action.backwards { options.set(.backwards) }
	if settings.case_sensitive { options.set(.case_sensitive) }
	host.bar_options(bar.get(), options)
	subscription := host.subscribe_dismissed(bar.get(), DismissHandler{ vim: owner.downgrade() })
	mut guard := owner.get().borrow_mut()
	prior_mode := if guard.data.temp_mode { Mode.insert } else { guard.data.mode }
	mut operators := []Operator{}
	if guard.data.operator_stack.len > 0 { operators << guard.data.operator_stack.last().clone() }
	replace_search(mut guard.data, SearchState{ direction: direction, count: count, prior_selections: prior, prior_operator: operators, prior_mode: prior_mode, dismiss_subscription: [subscription] })
	drop_owned(guard)
}

// hook into the existing to clear out any vim search state on cmd+f or edit -> find.
pub fn search_deploy(owner &arc.Arc[vimsearch.VimCell]) {
	mut guard := owner.get().borrow_mut()
	// Preserve the current mode when resetting search state
	current := guard.data.mode
	replace_search(mut guard.data, SearchState{ prior_mode: current, cmd_f_search: true })
	drop_owned(guard)
	owner.get().host.vim_command(&owner.get().native, .propagate)
}

fn switch_mode(owner &arc.Arc[vimsearch.VimCell], mode Mode, preserve bool) {
	mut guard := owner.get().borrow_mut()
	guard.data.mode = mode
	drop_owned(guard)
	owner.get().host.switch_mode(&owner.get().native, mode, preserve)
}

fn leave_command_find(owner &arc.Arc[vimsearch.VimCell]) {
	mut guard := owner.get().borrow_mut()
	was_command_find := guard.data.search[0].cmd_f_search
	visual := guard.data.mode.is_visual()
	if was_command_find { guard.data.search[0].cmd_f_search = false }
	drop_owned(guard)
	if was_command_find {
		if visual { switch_mode(owner, .normal, false) }
		owner.get().host.vim_command(&owner.get().native, .sync_settings)
	}
}

pub fn search_submit(owner &arc.Arc[vimsearch.VimCell]) {
	host := owner.get().host
	host.vim_command(&owner.get().native, .store_visual_marks)
	pane := host.find_entity(&owner.get().native, .pane) or { return }
	defer { drop_owned(pane) }
	initial_selections := host.selections(&owner.get().native)
	bar := host.search_bar(pane.get()) or { return }
	defer { drop_owned(bar) }
	mut guard := owner.get().borrow_mut()
	if guard.data.search[0].helix_select {
		drop_owned(guard)
		host.bar_command(bar.get(), .select_all_matches)
		return
	}
	mut count := guard.data.search[0].count
	direction := guard.data.search[0].direction
	host.bar_active(bar.get())
	if initial_selections.len == 0 {
		drop_owned(guard)
		return
	}
	head := initial_selections.last().start
	is_different := guard.data.search[0].prior_selections.len == 0 || guard.data.search[0].prior_selections.last().start != head
	if is_different && count > 0 { count-- }
	guard.data.search[0].count = 1
	host.bar_select(bar.get(), direction, count)
	host.bar_command(bar.get(), .focus_editor)
	mut prior := []AnchorRange{}
	take_ranges(mut guard.data.search[0].prior_selections, mut prior)
	prior_mode := guard.data.search[0].prior_mode
	mut operators := []Operator{}
	if guard.data.search[0].prior_operator.len > 0 {
		operators << guard.data.search[0].prior_operator.pop()
	}
	drop_owned(guard)
	host.set_register(`/`, host.bar_query(bar.get()))
	new_selections := host.selections(&owner.get().native)
	// If the active editor has changed during a search, don't panic.
	for selection in prior {
		valid := host.anchor_valid(&owner.get().native, selection.start) or { false }
		if !valid {
			prior.clear()
			break
		}
	}
	current := owner.get().borrow_mut()
	mode := current.data.mode
	drop_owned(current)
	if prior_mode != mode { switch_mode(owner, prior_mode, true) }
	if operators.len > 0 {
		operator := operators.pop()
		host.push_operator(&owner.get().native, &operator)
		mut state := owner.get().borrow_mut()
		state.data.operator_stack << operator
		drop_owned(state)
	}
	host.search_motion(&owner.get().native, SearchMotion{ prior_selections: prior, new_selections: new_selections })
}

pub fn move_to_match_internal(owner &arc.Arc[vimsearch.VimCell], direction Direction) {
	host := owner.get().host
	pane := host.find_entity(&owner.get().native, .pane) or { return }
	defer { drop_owned(pane) }
	count := host.take_count() or { u64(1) }
	host.take_forced_motion()
	leave_command_find(owner)
	prior := host.selections(&owner.get().native)
	bar := host.search_bar(pane.get()) or { return }
	defer { drop_owned(bar) }
	if !host.bar_active(bar.get()) || !host.bar_show(bar.get()) { return }
	host.bar_select(bar.get(), direction, count)
	new_selections := host.selections(&owner.get().native)
	host.search_motion(&owner.get().native, SearchMotion{ prior_selections: prior, new_selections: new_selections })
}

fn rune_utf8_len(value rune) int {
	if value < 0x80 { return 1 }
	if value < 0x800 { return 2 }
	if value < 0x10000 { return 3 }
	return 4
}

fn cursor_query(owner &arc.Arc[vimsearch.VimCell], move_cursor bool, mut queries []string) {
	host := owner.get().host
	snapshot := host.query_snapshot(&owner.get().native) or { return }
	defer { drop_owned(snapshot) }
	// A selection, such as a visual one, is used as the query
	// as is.
	// Returning `None` leaves that to the search bar's
	// `query_suggestion` further down.
	if snapshot.selection.start != snapshot.selection.end { return }
	// Like vim, search for the first word at or after the cursor
	// on its line, falling back to the first run of punctuation
	// when no word follows. The scan only locates the first
	// character of that run, `surrounding_word` then expands it
	// in both directions.
	//
	// The offsets stored are the ones right after the character
	// rather than before it because, at a boundary,
	// `surrounding_word` picks the higher kind of its two
	// neighbors, so from the start of `(` in `function_call(` it
	// would return `function_call` instead of `(`.
	mut punctuation := ?int(none)
	mut word := ?int(none)
	for character in snapshot.characters {
		if character.value == `\n` { break }
		match host.classify(&snapshot, character.value) {
			.word {
				// A word always wins over punctuation, so the scan
				// can stop at the first one. Punctuation can't stop
				// it, since a word may still follow.
				word = character.offset + rune_utf8_len(character.value)
				break
			}
			.punctuation {
				if punctuation == none {
					punctuation = character.offset + rune_utf8_len(character.value)
				}
			}
			.whitespace {}
		}
	}
	offset := word or { punctuation or { return } }
	range := host.surrounding_word(&snapshot, offset)
	// When the run starts to the right of the cursor, vim jumps
	// past that occurrence instead of to it.
	// As such, we move the cursor onto it first as that makes the
	// search treat it as the current match and we avoid scrolling
	// as the search will deal with that already.
	if move_cursor && range.start > snapshot.selection.start {
		host.select_offset_no_scroll(&owner.get().native, range.start)
	}
	queries << host.text_for_range(&snapshot, range)
}

struct CursorSearch implements Owned {
mut:
	bar    []arc.Arc[vimsearch.Entity]
	future []Resource
}

fn start_cursor_search(owner &arc.Arc[vimsearch.VimCell], pane &Entity, options SearchOptions, mut queries []string, mut started CursorSearch) {
	host := owner.get().host
	bar := host.search_bar(pane) or { return }
	if !host.bar_show(bar.get()) { return }
	if queries.len == 0 {
		if suggestion := host.bar_suggestion(bar.get()) {
			queries << suggestion
		} else {
			empty := ''
			task := host.bar_search(bar.get(), &empty, none, false)
			drop_owned(task)
			return
		}
	}
	raw := queries.pop()
	query := escape_regex(&raw)
	future := host.bar_search(bar.get(), &query, options, true)
	started.bar << bar
	started.future << future
}

pub fn move_to_internal(owner &arc.Arc[vimsearch.VimCell], direction Direction, case_sensitive bool, whole_word bool, regex bool, move_cursor bool) {
	host := owner.get().host
	pane := host.find_entity(&owner.get().native, .pane) or { return }
	defer { drop_owned(pane) }
	count := host.take_count() or { u64(1) }
	host.take_forced_motion()
	leave_command_find(owner)
	mut prior := host.selections(&owner.get().native)
	mut strong_vim := [owner.clone()]
	mut queries := []string{}
	cursor_query(owner, move_cursor, mut queries)
	mut guard := owner.get().borrow_mut()
	guard.data.search[0].direction = direction
	drop_owned(guard)
	mut options := no_search_options()
	if case_sensitive { options.set(.case_sensitive) }
	if regex { options.set(.regex) }
	if whole_word { options.set(.whole_word) }
	mut started := CursorSearch{}
	start_cursor_search(owner, pane.get(), options, mut queries, mut started)
	searched := started.future.len > 0
	if searched && move_cursor {
		bar := started.bar.pop()
		mut job := Job{ kind: .cursor, host: host, futures: [started.future.pop()], bar: [bar.downgrade()], strong_vim: [strong_vim.pop()], direction: direction, count: count }
		take_ranges(mut prior, mut job.prior_selections)
		drop_owned(bar)
		host.schedule(job)
	}
	drop_owned(started)
	if !searched {
		mut state := owner.get().borrow_mut()
		for state.data.operator_stack.len > 0 { drop_owned(state.data.operator_stack.pop()) }
		drop_owned(state)
		host.vim_command(&owner.get().native, .clear_operator)
	}
	current := owner.get().borrow_mut()
	visual := current.data.mode.is_visual()
	drop_owned(current)
	if visual { switch_mode(owner, .normal, false) }
}
