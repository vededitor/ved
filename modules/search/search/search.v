// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/search/src/search.rs.
module search

import modules.editor.editorsettingscore
import modules.project.projectsearchquery as query

pub interface Host {
mut:
	defer_to_window(window u64, callback DeferredToast)
	workspace_for_window(window u64) ?u64
	show_toast(workspace u64, id string, message string, autohide bool)
}

pub struct SearchOptions implements Copy {
pub:
	bits u8
}

pub fn no_options() SearchOptions { return SearchOptions{} }

pub fn (options SearchOptions) contains(option SearchOption) bool {
	return options.bits & option.as_options() != 0
}

pub fn from_query(value &query.SearchQuery) SearchOptions {
	return from_settings(editorsettingscore.SearchSettings{
		whole_word: value.whole_word()
		case_sensitive: value.case_sensitive()
		include_ignored: value.include_ignored()
		regex: value.is_regex()
	})
}

pub fn from_settings(settings editorsettingscore.SearchSettings) SearchOptions {
	mut bits := u8(0)
	if settings.whole_word { bits |= SearchOption.whole_word.as_options() }
	if settings.case_sensitive { bits |= SearchOption.case_sensitive.as_options() }
	if settings.include_ignored { bits |= SearchOption.include_ignored.as_options() }
	if settings.regex { bits |= SearchOption.regex.as_options() }
	return SearchOptions{bits}
}

/// Build a [`SearchQuery`] from these options, selecting the regex or text
/// constructor based on [`SearchOptions::REGEX`]. Inverse of
/// [`SearchOptions::from_query`].
pub fn (options SearchOptions) build_query(text string, include query.PathMatcher, exclude query.PathMatcher,
	full_paths bool, buffers ?[]query.BufferHandle) !query.SearchQuery {
	regex := options.contains(.regex)
	params := query.QueryOptions{
		whole_word: options.contains(.whole_word)
		case_sensitive: options.contains(.case_sensitive)
		include_ignored: options.contains(.include_ignored)
		one_match_per_line: regex && options.contains(.one_match_per_line)
		files_to_include: include
		files_to_exclude: exclude
		match_full_paths: full_paths
		buffers: buffers
	}
	if regex { return query.regex(text, params)! }
	return query.text(text, params)!
}

pub struct DeferredToast implements Copy {
pub:
	window u64
}

pub fn show_no_more_matches(window u64, mut host Host) {
	host.defer_to_window(window, DeferredToast{window})
}

pub fn (toast DeferredToast) run(mut host Host) {
	workspace := host.workspace_for_window(toast.window) or { return }
	host.show_toast(workspace, 'search.no_more_matches', 'No more matches', true)
}
