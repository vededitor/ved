// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

// QueryHistory is Zed's SearchHistory: queries oldest first, at most limit
// of them. The buffer search bar replaces the newest query with one that
// extends it (ReplacePreviousIfContains); project search always adds.
struct QueryHistory implements Owned {
mut:
	entries             []string
	limit               int = 50
	replace_if_contains bool
}

// QueryHistoryCursor is Zed's SearchHistoryCursor: the entry Up and Down
// reached, or -1, and the query typed before they moved.
struct QueryHistoryCursor implements Owned {
mut:
	selection int = -1
	draft     ?string
}

fn (mut history QueryHistory) add(mut cursor QueryHistoryCursor, query string) {
	cursor.draft = none
	if history.replace_if_contains && history.entries.len > 0 && query.contains(history.entries.last()) {
		history.entries[history.entries.len - 1] = query
		cursor.selection = history.entries.len - 1
		return
	}
	if history.entries.len >= history.limit { history.entries.delete(0) }
	history.entries << query
	cursor.selection = history.entries.len - 1
}

fn (history &QueryHistory) current(cursor &QueryHistoryCursor) ?string {
	if cursor.selection < 0 || cursor.selection >= history.entries.len { return none }
	return history.entries[cursor.selection].clone()
}

// previous is the entry before the cursor's, or the newest without one;
// the current query becomes the draft unless it is the cursor's entry.
fn (history &QueryHistory) previous(mut cursor QueryHistoryCursor, current &string) ?string {
	selected := cursor.selection
	if selected < 0 || selected >= history.entries.len || history.entries[selected] != *current {
		cursor.draft = current.clone()
	}
	previous := if selected >= 0 { selected - 1 } else { history.entries.len - 1 }
	if previous < 0 || previous >= history.entries.len { return none }
	cursor.selection = previous
	return history.entries[previous].clone()
}

fn (history &QueryHistory) next(mut cursor QueryHistoryCursor) ?string {
	if cursor.selection < 0 || cursor.selection + 1 >= history.entries.len { return none }
	cursor.selection++
	return history.entries[cursor.selection].clone()
}

// step recalls a query as Zed's Previous and Next History Query do: an
// empty field recalls the cursor's entry, and Down past the newest brings
// the draft back.
fn (history &QueryHistory) step(mut cursor QueryHistoryCursor, current &string, up bool) ?string {
	if up {
		if current.len == 0 {
			if entry := history.current(&cursor) { return entry }
		}
		return history.previous(mut cursor, current)
	}
	if entry := history.next(mut cursor) { return entry }
	if draft := cursor.draft {
		cursor.draft = none
		return draft.clone()
	}
	return none
}
