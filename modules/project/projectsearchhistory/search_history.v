module projectsearchhistory

// Source: crates/project/src/search_history.rs (rank 1345).
// Determines the behavior to use when inserting a new query into the search history.
pub enum QueryInsertionBehavior {
	// Always insert the query to the search history.
	always_insert
	// Replace the previous query in the search history, if the new query contains the previous query.
	replace_previous_if_contains
}

// A cursor that stores an index to the currently selected query in the search history.
// This can be passed to the search history to update the selection accordingly,
// e.g. when using the up and down arrow keys to navigate the search history.
//
// Note: The cursor can point to the wrong query, if the maximum length of the history is exceeded
// and the old query is overwritten.
pub struct SearchHistoryCursor implements IClone {
mut:
	selection ?int
	draft ?string
}

// Resets the selection to None and clears the draft.
pub fn (mut cursor SearchHistoryCursor) reset() {
	cursor.selection = none
	cursor.draft = none
}

// Takes the stored draft query, if any.
pub fn (mut cursor SearchHistoryCursor) take_draft() ?string {
	draft := cursor.draft or { return none }
	cursor.draft = none
	return draft
}

pub struct SearchHistory implements IClone {
mut:
	history []string
	max_history_len ?int
	insertion_behavior QueryInsertionBehavior
}

pub fn new(max_history_len ?int, insertion_behavior QueryInsertionBehavior) SearchHistory {
	return SearchHistory{max_history_len: max_history_len, insertion_behavior: insertion_behavior}
}

pub fn (mut history SearchHistory) add(mut cursor SearchHistoryCursor, search_string string) {
	cursor.draft = none
	if history.insertion_behavior == .replace_previous_if_contains && history.history.len > 0 {
		last := history.history.len - 1
		if search_string.contains(history.history[last]) {
			history.history[last] = search_string
			cursor.selection = last
			return
		}
	}
	if maximum := history.max_history_len {
		if history.history.len >= maximum && history.history.len > 0 {
			history.history.delete(0)
		}
	}
	history.history << search_string
	cursor.selection = history.history.len - 1
}

// Rust returns borrowed str slices. These V accessors return independent copies
// so that the caller can continue to navigate and mutate the history.
pub fn (history &SearchHistory) next(mut cursor SearchHistoryCursor) ?string {
	selected := cursor.selection or { return none }
	index := selected + 1
	if index < 0 || index >= history.history.len {
		return none
	}
	cursor.selection = index
	return history.history[index].clone()
}

pub fn (history &SearchHistory) current(cursor &SearchHistoryCursor) ?string {
	selected := cursor.selection or { return none }
	if selected < 0 || selected >= history.history.len {
		return none
	}
	return history.history[selected].clone()
}

// Get the previous history entry using the given SearchHistoryCursor.
// Uses the last element in the history when there is no cursor.
// current_query is the current text in the search editor. If it differs
// from the history entry at the cursor position (or if the cursor has no
// selection), it is saved as a draft so it can be restored later.
pub fn (history &SearchHistory) previous(mut cursor SearchHistoryCursor, current_query &string) ?string {
	mut matches_history := false
	if selected := cursor.selection {
		if selected >= 0 && selected < history.history.len {
			matches_history = history.history[selected] == *current_query
		}
	}
	if !matches_history {
		cursor.draft = current_query.clone()
	}
	index := if selected := cursor.selection { selected - 1 } else { history.history.len - 1 }
	if index < 0 || index >= history.history.len {
		return none
	}
	cursor.selection = index
	return history.history[index].clone()
}

pub fn (history &SearchHistory) len() int {
	return history.history.len
}

// Iterate over history entries from newest to oldest.
pub fn (history &SearchHistory) iter() []string {
	mut result := []string{cap: history.history.len}
	for i := history.history.len - 1; i >= 0; i-- {
		result << history.history[i].clone()
	}
	return result
}
