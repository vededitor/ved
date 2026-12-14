// SPDX-License-Identifier: GPL-3.0-or-later
module keymapeditor

pub fn search_mode_invert(mode SearchMode) SearchMode {
	return if mode.keystroke { SearchMode{} } else { SearchMode{ keystroke: true, exact: true } }
}

pub fn exact_match(mode SearchMode) bool { return mode.keystroke && mode.exact }

pub fn filter_state_invert(state FilterState) FilterState {
	return if state == .all { .conflicts } else { .all }
}

pub fn allows(filters SourceFilters, source ?KeybindSource) bool {
	value := source or { return filters.zed_defaults }
	return match value {
		.user { filters.user }
		.vim { filters.vim_defaults }
		else { filters.zed_defaults }
	}
}

pub fn source_name(source KeybindSource) string {
	return match source {
		.user { 'User' }
		.vim { 'Vim' }
		.base { 'Base' }
		.defaults { 'Default' }
		.unknown { 'Unknown' }
	}
}

pub fn new_conflict_origin(source KeybindSource, index int) ConflictOrigin {
	return ConflictOrigin{ override_source: source, index: index }
}

pub fn with_overridden_source(origin ConflictOrigin, source KeybindSource) ConflictOrigin {
	return ConflictOrigin{ ...origin, overridden_source: source, has_overridden: true }
}

pub fn get_conflict_with(a ConflictOrigin, b ConflictOrigin) ?ConflictOrigin {
	if a.override_source == .user && b.override_source == .user {
		return with_overridden_source(new_conflict_origin(.user, b.index), a.override_source)
	}
	if int(a.override_source) > int(b.override_source) {
		return with_overridden_source(b, a.override_source)
	}
	return none
}

pub fn is_user_keybind_conflict(origin ConflictOrigin) bool {
	return origin.override_source == .user && origin.has_overridden && origin.overridden_source == .user
}

pub fn keystrokes_match_exactly(a &[]Keystroke, b &[]Keystroke) bool {
	if a.len != b.len { return false }
	for i in 0 .. a.len {
		if a[i].key != b[i].key || a[i].modifiers != b[i].modifiers { return false }
	}
	return true
}

fn modifiers_subset(a Modifiers, b Modifiers) bool {
	return (!a.control || b.control) && (!a.alt || b.alt) && (!a.shift || b.shift) && (!a.platform || b.platform) && (!a.function || b.function)
}

pub fn keystroke_matches_partially(query &Keystroke, candidate &Keystroke) bool {
	// Released modifiers are recorded as keys; their partial-search meaning remains a modifier.
	key_matches := query.key.len == 0 || query.key == candidate.key || match query.key {
		'control' { candidate.modifiers.control }
		'alt' { candidate.modifiers.alt }
		'shift' { candidate.modifiers.shift }
		'platform' { candidate.modifiers.platform }
		'function' { candidate.modifiers.function }
		else { false }
	}
	return modifiers_subset(query.modifiers, candidate.modifiers) && key_matches && (!query.has_key_char || query.key_char == candidate.key)
}

pub fn disabled_binding_matches_context(disabled &NativeBinding, binding &NativeBinding, host &Host) bool {
	if !disabled.has_context { return true }
	if !binding.has_context { return false }
	a := host.parse_predicate(&disabled.context) or { return false }
	b := host.parse_predicate(&binding.context) or { return false }
	return host.predicate_superset(&a, &b)
}

pub fn binding_is_unbound_by_unbind(binding &NativeBinding, index int, all &[]NativeBinding, host &Host) bool {
	for i := all.len - 1; i > index; i-- {
		disabled := all[i].clone()
		if disabled.unbind && keystrokes_match_exactly(&disabled.keystrokes, &binding.keystrokes) && disabled.unbind_action == binding.action_name && disabled_binding_matches_context(&disabled, binding, host) {
			return true
		}
	}
	return false
}

pub fn new_name_cache(actions &[]ActionSpec) HumanizedActionNameCache {
	mut names := map[string]string{}
	for action in actions { names[action.name] = action.humanized_name.clone() }
	return HumanizedActionNameCache{ names: names }
}

pub fn name_cache_get(cache &HumanizedActionNameCache, name &string) string {
	if value := cache.names[*name] { return value.clone() }
	return name.clone()
}

pub fn new_key_binding(binding &NativeBinding, source KeybindSource) KeyBinding {
	return KeyBinding{ keystrokes: binding.keystrokes.clone(), source: source }
}

pub fn information_mapping(info &KeybindInformation) ActionMapping {
	return ActionMapping{ keystrokes: info.binding.keystrokes.clone(), context: info.context.text.clone(), has_context: info.context.local_context }
}

pub fn new_action_information(name &string, args []SyntaxHighlightedText, actions &[]ActionSpec, cache &HumanizedActionNameCache) ActionInformation {
	mut documentation := ''
	mut has_documentation := false
	mut schema := false
	for a in actions {
		if a.name == *name {
			documentation = a.documentation.clone()
			has_documentation = a.has_documentation
			schema = a.has_schema
			break
		}
	}
	return ActionInformation{ name: name.clone(), humanized_name: name_cache_get(cache, name), arguments: args, documentation: documentation, has_documentation: has_documentation, has_schema: schema }
}

pub fn new_mapped(text string, binding KeyBinding, context KeybindContextString, source KeybindSource, no_action bool, suppressed bool, action ActionInformation) ProcessedBinding {
	return ProcessedBinding{ mapped: true, info: KeybindInformation{ keystroke_text: text, binding: binding, context: context, source: source, is_no_action: no_action, is_unbound_by_unbind: suppressed }, action_info: action }
}

pub fn is_unbound(binding &ProcessedBinding) bool { return !binding.mapped }

pub fn get_action_mapping(binding &ProcessedBinding) []ActionMapping {
	if !binding.mapped { return []ActionMapping{} }
	return [information_mapping(&binding.info)]
}

pub fn keystrokes(binding &ProcessedBinding) []Keystroke {
	return if binding.mapped { binding.info.binding.keystrokes.clone() } else { []Keystroke{} }
}

pub fn keybind_information(binding &ProcessedBinding) BindingInformationList {
	if !binding.mapped { return BindingInformationList{} }
	return BindingInformationList{ values: [binding.info.clone()] }
}

pub fn keybind_source(binding &ProcessedBinding) ?KeybindSource {
	if !binding.mapped { return none }
	return binding.info.source
}

pub fn binding_context(binding &ProcessedBinding) BindingContextList {
	if !binding.mapped { return BindingContextList{} }
	return BindingContextList{ values: [binding.info.context.clone()] }
}

pub fn key_binding(binding &ProcessedBinding) []KeyBinding {
	if !binding.mapped { return []KeyBinding{} }
	return [binding.info.binding.clone()]
}

pub fn is_no_action(binding &ProcessedBinding) bool {
	return binding.mapped && binding.info.is_no_action
}

pub fn is_unbound_by_unbind(binding &ProcessedBinding) bool {
	return binding.mapped && binding.info.is_unbound_by_unbind
}

pub fn keystroke_text(binding &ProcessedBinding) []string {
	if !binding.mapped { return []string{} }
	return [binding.info.keystroke_text.clone()]
}

pub fn binding_action(binding &ProcessedBinding) ActionInformation {
	return binding.action_info.clone()
}

pub fn binding_cmp(a &ProcessedBinding, b &ProcessedBinding) int {
	if a.mapped && !b.mapped { return -1 }
	if !a.mapped && b.mapped { return 1 }
	if a.mapped && b.mapped && a.info.source != b.info.source {
		return int(a.info.source) - int(b.info.source)
	}
	return if a.action_info.humanized_name < b.action_info.humanized_name {
		-1
	} else if a.action_info.humanized_name == b.action_info.humanized_name {
		0
	} else {
		1
	}
}

pub fn local(context &KeybindContextString) []string {
	if !context.local_context { return []string{} }
	return [context.text.clone()]
}

pub fn local_str(context &KeybindContextString) []string { return local(context) }

pub fn new_syntax_highlighted_text(text string, language NativeHandle) SyntaxHighlightedText {
	return SyntaxHighlightedText{ text: text, language: language }
}

pub fn render_context(context KeybindContextString, host &Host) StyledText {
	if !context.local_context { return muted_styled_text('<global>') }
	if context.languages.len == 0 { return StyledText{ text: context.text.clone() } }
	value := new_syntax_highlighted_text(context.text.clone(), context.languages[0].clone())
	return render_syntax_text(value, host)
}

pub fn muted_styled_text(text string) StyledText { return StyledText{ text: text, muted: true } }

pub fn render_syntax_text(value SyntaxHighlightedText, host &Host) StyledText {
	spans := host.highlight_text(&value.language, &value.text)
	mut offset := 0
	mut runs := []TextRun{}
	for span in spans {
		if span.start > offset { runs << TextRun{ length: span.start - offset } }
		runs << TextRun{ length: span.end - span.start, style: span.style }
		offset = span.end
	}
	if offset < value.text.len { runs << TextRun{ length: value.text.len - offset } }
	return StyledText{ text: value.text.clone(), runs: runs }
}

pub fn process_bindings(catalog &Catalog, cache &HumanizedActionNameCache, host &Host) !ProcessedBindings {
	if catalog.languages.len != 2 {
		return error('catalog requires JSON and Zed Keybind Context languages')
	}
	mut schemas := []string{}
	mut unmapped := []string{}
	for a in catalog.actions {
		unmapped << a.name.clone()
		if a.has_schema { schemas << a.name.clone() }
	}
	mut bindings := []ProcessedBinding{}
	mut candidates := []StringCandidate{}
	for index in 0 .. catalog.bindings.len {
		raw := &catalog.bindings[index]
		if raw.unbind { continue }
		mut context := KeybindContextString{}
		if raw.has_context {
			context = KeybindContextString{ local_context: true, text: raw.context.clone(), languages: [catalog.languages[1].clone()] }
		}
		mut args := []SyntaxHighlightedText{}
		if raw.has_arguments {
			args << new_syntax_highlighted_text(raw.arguments.clone(), catalog.languages[0].clone())
		}
		action := new_action_information(&raw.action_name, args, &catalog.actions, cache)
		candidates << StringCandidate{ id: bindings.len, text: action.humanized_name.clone() }
		bindings << new_mapped(host.keystroke_text(&raw.keystrokes), new_key_binding(raw, raw.source), context, raw.source, raw.no_action, binding_is_unbound_by_unbind(raw, index, &catalog.bindings, host), action)
		mut rest := []string{}
		for name in unmapped { if name != raw.action_name { rest << name.clone() } }
		unmapped = rest.clone()
	}
	for name in unmapped {
		action := new_action_information(&name, []SyntaxHighlightedText{}, &catalog.actions, cache)
		candidates << StringCandidate{ id: bindings.len, text: action.humanized_name.clone() }
		bindings << ProcessedBinding{ action_info: action }
	}
	return ProcessedBindings{ bindings: bindings, candidates: candidates, schemas: schemas }
}

pub fn new_conflict_state(bindings &[]ProcessedBinding, host &Host) ConflictState {
	mut groups := []ConflictGroup{}
	mut largest_index := 0
	for index in 0 .. bindings.len {
		binding := bindings[index].clone()
		if !binding.mapped { continue }
		info := &binding.info
		ctx := parsed_context(&info.context.text, info.context.local_context, host)
		origin := new_conflict_origin(info.source, index)
		mut found := false
		for gi in 0 .. groups.len {
			if groups[gi].keystrokes == info.binding.keystrokes && same_context(&groups[gi].context, &ctx) {
				groups[gi].origins << origin
				found = true
				break
			}
		}
		if !found {
			groups << ConflictGroup{ keystrokes: info.binding.keystrokes.clone(), context: ctx, origins: [origin] }
		}
		largest_index = index
	}
	mut conflicts := []?ConflictOrigin{len: largest_index + 1, init: none}
	mut has_user := false
	for gi in 0 .. groups.len {
		groups[gi].origins.sort_with_compare(fn (a &ConflictOrigin, b &ConflictOrigin) int {
			return int(a.override_source) - int(b.override_source)
		})
		if groups[gi].origins.len < 2 { continue }
		first := copy_origin(&groups[gi].origins[0])
		second := copy_origin(&groups[gi].origins[1])
		for origin in groups[gi].origins {
			conflicts[origin.index] = get_conflict_with(origin, if origin == first {
				second
			} else {
				first
			})
		}
		has_user = has_user || (first.override_source == .user && second.override_source == .user)
	}
	return ConflictState{ conflicts: conflicts, groups: groups, has_user_conflicts: has_user }
}

pub fn conflicting_indices_for_mapping(state &ConflictState, mapping &ActionMapping, exclude ?int, host &Host) ?KeybindConflict {
	ctx := parsed_context(&mapping.context, mapping.has_context, host)
	for group in state.groups {
		if group.keystrokes != mapping.keystrokes || !same_context(&group.context, &ctx) {
			continue
		}
		mut ids := []int{}
		for origin in group.origins {
			if (exclude or { -1 }) != origin.index { ids << origin.index }
		}
		if ids.len == 0 { return none }
		return KeybindConflict{ first_conflict_index: ids[0], remaining_conflict_amount: ids.len - 1 }
	}
	return none
}

pub fn conflict_for_idx(state &ConflictState, index int) ?ConflictOrigin {
	if index < 0 || index >= state.conflicts.len { return none }
	return state.conflicts[index]
}

pub fn has_user_conflict(state &ConflictState, index int) bool {
	if origin := conflict_for_idx(state, index) { return is_user_keybind_conflict(origin) }
	return false
}

pub fn any_user_binding_conflicts(state &ConflictState) bool { return state.has_user_conflicts }

fn copy_origin(origin &ConflictOrigin) ConflictOrigin {
	return ConflictOrigin{ override_source: origin.override_source, overridden_source: origin.overridden_source, has_overridden: origin.has_overridden, index: origin.index }
}
