// SPDX-License-Identifier: GPL-3.0-or-later
module vimsearch

import json2
import sync.arc

struct WordOptions implements Copy {
	case_sensitive bool = true
	partial_word   bool
	regex          bool = true
}

fn action_fields(raw &string) !map[string]json2.Any {
	// Decode an object explicitly so JSON null cannot silently become defaults.
	value := json2.decode[json2.Any](raw.clone(), strict: true)!
	if value is map[string]json2.Any { return value.clone() }
	return error('Vim action must be a JSON object')
}

fn deny_unknown(fields &map[string]json2.Any, allowed &[]string) ! {
	for name, _ in fields {
		if name !in *allowed { return error('unknown Vim action field ${name}') }
	}
}

fn action_bool(fields &map[string]json2.Any, name string, fallback bool, required bool) !bool {
	if name !in fields {
		if required { return error('missing Vim action field ${name}') }
		return fallback
	}
	value := fields[name] or { return error('missing Vim action field ${name}') }
	if value is bool { return value }
	return error('Vim action field ${name} must be a boolean')
}

fn word_options(fields &map[string]json2.Any) !WordOptions {
	allowed := ['case_sensitive', 'partial_word', 'regex']
	deny_unknown(fields, &allowed)!
	return WordOptions{ case_sensitive: action_bool(fields, 'case_sensitive', true, false)!, partial_word: action_bool(fields, 'partial_word', false, false)!, regex: action_bool(fields, 'regex', true, false)! }
}

// These six source structs have serde Deserialize + deny_unknown_fields.
// ReplaceCommand is deliberately absent: its action declaration is no_json.
pub fn decode_action(kind ActionKind, raw &string) !Action {
	fields := action_fields(raw)!
	match kind {
		.move_to_next, .move_to_previous, .search_under_cursor, .search_under_cursor_previous {
			options := word_options(&fields)!
			return match kind {
				.move_to_next {
					Action(MoveToNext{ case_sensitive: options.case_sensitive, partial_word: options.partial_word, regex: options.regex })
				}
				.move_to_previous {
					Action(MoveToPrevious{ case_sensitive: options.case_sensitive, partial_word: options.partial_word, regex: options.regex })
				}
				.search_under_cursor {
					Action(SearchUnderCursor{ case_sensitive: options.case_sensitive, partial_word: options.partial_word, regex: options.regex })
				}
				else {
					Action(SearchUnderCursorPrevious{ case_sensitive: options.case_sensitive, partial_word: options.partial_word, regex: options.regex })
				}
			}
		}
		.search {
			allowed := ['backwards', 'regex']
			deny_unknown(&fields, &allowed)!
			return Action(Search{ backwards: action_bool(&fields, 'backwards', false, false)!, regex: action_bool(&fields, 'regex', true, false)! })
		}
		.find_command {
			allowed := ['query', 'backwards']
			deny_unknown(&fields, &allowed)!
			if 'query' !in fields { return error('missing Vim action field query') }
			backwards := action_bool(&fields, 'backwards', false, true)!
			value := fields['query'] or { return error('missing Vim action field query') }
			if value is string {
				return Action(FindCommand{ query: value.clone(), backwards: backwards })
			}
			return error('Vim action field query must be a string')
		}
		else { return error('action has no local JSON struct decoder') }
	}
}

pub fn dispatch(owner &arc.Arc[vimsearch.VimCell], action &Action) {
	match action {
		MoveToNext { move_to_next(owner, action) }
		MoveToPrevious { move_to_previous(owner, action) }
		SearchUnderCursor { search_under_cursor(owner, action) }
		SearchUnderCursorPrevious { search_under_cursor_previous(owner, action) }
		Search { search(owner, action) }
		FindCommand { find_command(owner, action) }
		MoveToNextMatch { move_to_next_match(owner, action) }
		MoveToPreviousMatch { move_to_previous_match(owner, action) }
		SearchSubmit { search_submit(owner) }
	}
}
