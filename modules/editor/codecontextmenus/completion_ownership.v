// SPDX-License-Identifier: GPL-3.0-or-later
module codecontextmenus

// Actual fields are released directly. Clearing arrays first runs element Drop;
// raw backing-allocation release alone would leak captured Arc/native owners.
@[markused]
pub fn (mut value Completions) drop() {
	value.values.clear()
	unsafe {
		value.values.free()
	}
}

@[markused]
pub fn (mut value Entries) drop() {
	value.values.clear()
	unsafe {
		value.values.free()
	}
}

@[markused]
pub fn (mut value LabelMatches) drop() {
	value.values.clear()
	unsafe {
		value.values.free()
	}
}

@[markused]
pub fn (mut value CompletionMatchResults) drop() {
	value.filter_matches.clear()
	value.label_matches.clear()
	unsafe {
		value.filter_matches.free()
		value.label_matches.free()
	}
}

@[markused]
pub fn (mut value LabelMatchState) drop() {
	value.candidates.drop()
	value.label_matches.drop()
}

@[markused]
pub fn (mut value ScrollHandle) drop() {
	value.native.drop()
	value.data.drop()
}

@[markused]
pub fn (mut value MarkdownCache) drop() {
	value.entries.clear()
	unsafe {
		value.entries.free()
	}
}

@[markused]
pub fn (mut value MarkdownResult) drop() {
	value.markdown.clear()
	unsafe {
		value.markdown.free()
	}
}

@[markused]
pub fn (mut value Cancellation) drop() {
	value.state.drop()
}

@[markused]
pub fn (mut value TextSources) drop() {
	value.values.clear()
	unsafe {
		value.values.free()
	}
}

@[markused]
pub fn (mut value MenuInit) drop() {
	value.initial_query.clear()
	value.completions.clear()
	value.scroll_handle.clear()
	value.language_registry.clear()
	value.language.clear()
	value.buffer.drop()
	value.editor.drop()
	value.host.drop()
	unsafe {
		value.initial_query.free()
		value.completions.free()
		value.scroll_handle.free()
		value.language_registry.free()
		value.language.free()
	}
}

@[markused]
pub fn (mut value CompletionOperation) drop() {
	value.selected.clear()
	value.handles.clear()
	unsafe {
		value.selected.free()
		value.handles.free()
		value.text.free()
	}
}

@[markused]
pub fn (mut value FuzzyRequest) drop() {
	value.candidates.clear()
	value.cancel.drop()
	unsafe {
		value.candidates.free()
		value.query.free()
	}
}

@[markused]
pub fn (mut value FuzzyPoll) drop() {
	value.matches.clear()
	unsafe {
		value.matches.free()
	}
}

@[markused]
pub fn (mut value ResolveRequest) drop() {
	value.provider.drop()
	value.candidate_ids.clear()
	value.buffer.drop()
	value.completions.drop()
	unsafe {
		value.candidate_ids.free()
	}
}

@[markused]
pub fn (mut value MarkdownRequest) drop() {
	value.language_registry.clear()
	value.language.clear()
	unsafe {
		value.language_registry.free()
		value.language.free()
		value.source.free()
	}
}

@[markused]
pub fn (mut value CompletionConfirmation) drop() {
	value.tasks.clear()
	unsafe {
		value.tasks.free()
	}
}

@[markused]
pub fn (mut value MarkdownView) drop() {
	value.markdown.drop()
	value.editor.drop()
	value.host.drop()
}

@[markused]
pub fn (mut value CompletionAsideView) drop() {
	value.markdown.clear()
	value.scroll.drop()
	unsafe {
		value.markdown.free()
		value.text.free()
		value.id.free()
	}
}

@[markused]
pub fn (mut value CompletionAsideResult) drop() {
	value.views.clear()
	unsafe {
		value.views.free()
	}
}

@[markused]
pub fn (mut value FilterJob) drop() {
	value.provider.clear()
	unsafe { value.provider.free() }
	value.queries.clear()
	value.pending.clear()
	value.current_matches.clear()
	value.filter_matches.clear()
	value.label_matches.clear()
	value.query.drop()
	value.snapshot.drop()
	value.candidates.drop()
	value.label_candidates.drop()
	value.cancel.drop()
	value.completions.drop()
	value.host.drop()
	unsafe {
		value.queries.free()
		value.pending.free()
		value.current_matches.free()
		value.filter_matches.free()
		value.label_matches.free()
	}
}

@[markused]
pub fn (mut value FilterPoll) drop() {
	value.results.drop()
}

@[markused]
pub fn (mut menu CompletionsMenu) drop() {
	if menu.dropped { return }
	menu.dropped = true
	menu.cancel_filter.cancel()
	menu.initial_query.clear()
	menu.language_registry.clear()
	menu.language.clear()
	menu.filter_task.clear()
	menu.errors.clear()
	menu.buffer.drop()
	menu.editor.drop()
	menu.completions.drop()
	menu.match_candidates.drop()
	menu.label_match_state.drop()
	menu.entries.drop()
	menu.scroll_handle.drop()
	menu.scroll_handle_aside.drop()
	menu.last_rendered_range.drop()
	menu.markdown_cache.drop()
	menu.cancel_filter.drop()
	menu.host.drop()
	unsafe {
		menu.initial_query.free()
		menu.language_registry.free()
		menu.language.free()
		menu.filter_task.free()
		menu.errors.free()
	}
}

@[markused]
pub fn (mut view CompletionMenuView) drop() {
	view.completions.drop()
	view.entries.drop()
	view.label_matches.drop()
	view.last_rendered_range.drop()
	view.scroll.drop()
	view.host.drop()
	view.style.syntax.clear()
	unsafe {
		view.style.syntax.free()
		view.list_id.free()
	}
}

pub fn (value &StringMatch) clone() StringMatch {
	return StringMatch{ candidate_id: value.candidate_id, score: value.score, positions: value.positions.clone(), string: value.string.clone() }
}

pub fn (value &StringMatchCandidate) clone() StringMatchCandidate {
	return StringMatchCandidate{ id: value.id, string: value.string.clone() }
}

pub fn (mut value CodeLabel) drop() {
	value.native.clear()
	value.highlights.clear()
	unsafe {
		value.native.free()
		value.highlights.free()
		value.text.free()
	}
}

pub fn (mut value Documentation) drop() {
	value.plain_text.clear()
	unsafe {
		value.plain_text.free()
		value.text.free()
	}
}

pub fn (mut value Completion) drop() {
	value.label.drop()
	value.documentation.drop()
	value.icon_path.clear()
	value.sort_text.clear()
	value.group.clear()
	value.native.clear()
	unsafe {
		value.icon_path.free()
		value.sort_text.free()
		value.group.free()
		value.native.free()
		value.new_text.free()
		value.filter_text.free()
		value.sort_label.free()
	}
}

pub fn (mut value ProviderCapture) drop() {
	value.values.clear()
	unsafe { value.values.free() }
}

@[markused]
pub fn (mut value Markdown) drop() {
	value.native.drop()
	value.observer.clear()
	value.state.drop()
	unsafe { value.observer.free() }
}

@[markused]
pub fn (mut value MarkdownCacheEntry) drop() {
	value.markdown.drop()
	unsafe {
		value.key.new_text.free()
		value.key.markdown_source.free()
	}
}
