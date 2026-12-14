// SPDX-License-Identifier: GPL-3.0-or-later
module editorcompletions

pub fn (provider &Provider) completions(buffer &Entity, position Anchor, context CompletionContext, editor_context &Entity) Operation {
	return provider.borrow().completions(buffer, position, context, editor_context)
}

pub fn (provider &Provider) is_completion_trigger(buffer &Entity, position Anchor, text &string, trigger_in_words bool) bool {
	return provider.borrow().is_completion_trigger(buffer, position, text, trigger_in_words)
}

// V interfaces do not provide Rust trait default bodies. A provider may delegate
// to this stateless value for the identical defaults while owning its captures.
pub struct ProviderDefaults {}

pub fn (_ &ProviderDefaults) resolve_completions(buffer Entity, indices []int, completions CompletionList, context &Entity) Operation {
	drop_owned(buffer)
	drop_owned(indices)
	drop_owned(completions)
	return ready_operation(OperationOutput{ resolved: false })
}

pub fn (_ &ProviderDefaults) apply_additional_edits_for_completion(buffer Entity, completions CompletionList, index int, push_to_history bool, ranges []AnchorRange, context &Entity) Operation {
	drop_owned(buffer)
	drop_owned(completions)
	drop_owned(ranges)
	return ready_operation(OperationOutput{ transaction: none })
}

pub fn (_ &ProviderDefaults) selection_changed(mat ?&SnippetStringMatch, context &Entity) {}

pub fn (_ &ProviderDefaults) sort_completions() bool { return true }

pub fn (_ &ProviderDefaults) filter_completions() bool { return true }

pub fn (_ &ProviderDefaults) show_snippets() bool { return false }

pub struct ProjectProvider implements Owned {
pub:
	api     Api
	project Entity
}

pub fn (provider &ProjectProvider) completions(buffer &Entity, position Anchor, context CompletionContext, editor_context &Entity) Operation {
	return provider.api.borrow().project_completions(&provider.project, buffer, position, context)
}

pub fn (provider &ProjectProvider) resolve_completions(buffer Entity, indices []int, completions CompletionList, editor_context &Entity) Operation {
	return provider.api.borrow().resolve_completions(&provider.project, buffer, indices, completions)
}

pub fn (provider &ProjectProvider) apply_additional_edits_for_completion(buffer Entity, completions CompletionList, index int, push_to_history bool, ranges []AnchorRange, editor_context &Entity) Operation {
	return provider.api.borrow().additional_edits(&provider.project, buffer, completions, index, push_to_history, ranges)
}

pub fn (provider &ProjectProvider) is_completion_trigger(buffer &Entity, position Anchor, text &string, trigger_in_words bool) bool {
	characters := text.runes()
	if characters.len != 1 { return false }
	mut snapshot := provider.api.borrow().buffer_snapshot(buffer)
	defer { snapshot.drop() }
	work := provider.api.borrow().snippet_work(&provider.project, buffer, position)
	defer { drop_owned(work) }
	if trigger_in_words && work.classifier.is_word(characters[0]) { return true }
	triggers := snapshot.borrow().completion_triggers()
	return *text in triggers
}

pub fn (_ &ProjectProvider) show_snippets() bool { return true }

pub fn (_ &ProjectProvider) selection_changed(mat ?&SnippetStringMatch, context &Entity) {}

pub fn (_ &ProjectProvider) sort_completions() bool { return true }

pub fn (_ &ProjectProvider) filter_completions() bool { return true }
