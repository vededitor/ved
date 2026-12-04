// SPDX-License-Identifier: GPL-3.0-or-later
module commandpalette

pub struct QueryHistory implements Owned {
mut:
	loaded     bool
	values     []string
	cursor     ?int
	has_prefix bool
	prefix     string
}

pub fn (mut history QueryHistory) history(host &Host) {
	if !history.loaded {
		history.values = host.recent_queries(&host.native) or { []string{} }
		history.loaded = true
	}
}

pub fn (history &'a QueryHistory) entries['a]() &'a []string { return &history.values }

pub fn (mut history QueryHistory) add(query string) {
	for i in 0 .. history.values.len {
		if history.values[i] == query {
			history.values.delete(i)
			break
		}
	}
	history.values << query
	history.reset_cursor()
}

pub fn (mut history QueryHistory) validate_cursor(query &string) ?int {
	if position := history.cursor {
		if position >= history.values.len || history.values[position] != *query {
			history.reset_cursor()
		}
	}
	return history.cursor
}

pub fn (mut history QueryHistory) previous(query &string) ?int {
	if history.validate_cursor(query) == none {
		history.prefix = query.clone()
		history.has_prefix = true
	}
	start := history.cursor or { history.values.len }
	mut index := start - 1
	for index >= 0 {
		if history.values[index].starts_with(history.prefix) {
			history.cursor = index
			return index
		}
		index--
	}
	return none
}

pub fn (mut history QueryHistory) next(query &string) ?int {
	selected := history.validate_cursor(query) or { return none }
	for index in selected + 1 .. history.values.len {
		if history.values[index].starts_with(history.prefix) {
			history.cursor = index
			return index
		}
	}
	return none
}

pub fn (history &'a QueryHistory) entry['a](index int) ?&'a string {
	if index < 0 || index >= history.values.len { return none }
	return &history.values[index]
}

pub fn (mut history QueryHistory) reset_cursor() {
	history.cursor = none
	history.has_prefix = false
	history.prefix = ''
}

pub fn (history &QueryHistory) is_navigating() bool { return history.cursor != none }
