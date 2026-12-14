module picker

// Every PickerDelegate default lives here. Required methods are the only
// delegate calls that require an external implementation without an override.
pub fn (delegate &Delegate) match_count(view &Picker) !int {
	reply := delegate.invoke(view, DelegateRequest{ method: .match_count })!
	defer { drop_owned(reply) }
	return reply.count
}

pub fn (delegate &Delegate) selected_index(view &Picker) !int {
	reply := delegate.invoke(view, DelegateRequest{ method: .selected_index })!
	defer { drop_owned(reply) }
	return reply.count
}

pub fn (delegate &Delegate) can_select(view &Picker, index int) !bool {
	if !delegate.has(.can_select) { return true }
	reply := delegate.invoke(view, DelegateRequest{ method: .can_select, index: index })!
	defer { drop_owned(reply) }
	return reply.boolean
}

pub fn (delegate &Delegate) select_on_hover(view &Picker) !bool {
	if !delegate.has(.select_on_hover) { return true }
	reply := delegate.invoke(view, DelegateRequest{ method: .select_on_hover })!
	defer { drop_owned(reply) }
	return reply.boolean
}

pub fn (delegate &Delegate) supports_multi_select(view &Picker) !bool {
	if !delegate.has(.supports_multi_select) { return false }
	reply := delegate.invoke(view, DelegateRequest{ method: .supports_multi_select })!
	defer { drop_owned(reply) }
	return reply.boolean
}

pub fn (delegate &Delegate) is_item_selected(view &Picker, index int) !bool {
	if !delegate.has(.is_item_selected) { return false }
	reply := delegate.invoke(view, DelegateRequest{ method: .is_item_selected, index: index })!
	defer { drop_owned(reply) }
	return reply.boolean
}

pub fn (delegate &Delegate) selected_item_count(view &Picker) !int {
	if !delegate.has(.selected_item_count) { return 0 }
	reply := delegate.invoke(view, DelegateRequest{ method: .selected_item_count })!
	defer { drop_owned(reply) }
	return reply.count
}

pub fn (delegate &Delegate) should_dismiss(view &Picker) !bool {
	if !delegate.has(.should_dismiss) { return true }
	reply := delegate.invoke(view, DelegateRequest{ method: .should_dismiss })!
	defer { drop_owned(reply) }
	return reply.boolean
}

pub fn (delegate &Delegate) has_another_open_menu(view &Picker) !bool {
	if !delegate.has(.has_another_open_menu) { return false }
	reply := delegate.invoke(view, DelegateRequest{ method: .has_another_open_menu })!
	defer { drop_owned(reply) }
	return reply.boolean
}

pub fn (delegate &Delegate) finalize_update_matches(view &Picker, query string, timeout_ms u64) !bool {
	if !delegate.has(.finalize_update_matches) { return false }
	reply := delegate.invoke(view, DelegateRequest{ method: .finalize_update_matches, query: query, timeout_ms: timeout_ms })!
	defer { drop_owned(reply) }
	return reply.boolean
}

pub fn (delegate &Delegate) select_history(view &Picker, direction Direction, query &string) !OptionalText {
	if !delegate.has(.select_history) { return OptionalText{ value: none } }
	reply := delegate.invoke(view, DelegateRequest{ method: .select_history, direction: direction, query: query.clone() })!
	defer { drop_owned(reply) }
	return OptionalText{
		value: if text := reply.optional_text {
			?string(text.clone())
		} else {
			?string(none)
		}
	}
}

pub fn (delegate &Delegate) confirm_update_query(view &Picker) !OptionalText {
	if !delegate.has(.confirm_update_query) { return OptionalText{ value: none } }
	reply := delegate.invoke(view, DelegateRequest{ method: .confirm_update_query })!
	defer { drop_owned(reply) }
	return OptionalText{
		value: if text := reply.optional_text {
			?string(text.clone())
		} else {
			?string(none)
		}
	}
}

pub fn (delegate &Delegate) confirm_completion(view &Picker, query string) !OptionalText {
	if !delegate.has(.confirm_completion) { return OptionalText{ value: none } }
	reply := delegate.invoke(view, DelegateRequest{ method: .confirm_completion, query: query })!
	defer { drop_owned(reply) }
	return OptionalText{
		value: if text := reply.optional_text {
			?string(text.clone())
		} else {
			?string(none)
		}
	}
}

pub fn (delegate &Delegate) select_child(view &Picker) !OptionalText {
	if !delegate.has(.select_child) { return OptionalText{ value: none } }
	reply := delegate.invoke(view, DelegateRequest{ method: .select_child })!
	defer { drop_owned(reply) }
	return OptionalText{
		value: if text := reply.optional_text {
			?string(text.clone())
		} else {
			?string(none)
		}
	}
}

pub fn (delegate &Delegate) select_parent(view &Picker) !OptionalText {
	if !delegate.has(.select_parent) { return OptionalText{ value: none } }
	reply := delegate.invoke(view, DelegateRequest{ method: .select_parent })!
	defer { drop_owned(reply) }
	return OptionalText{
		value: if text := reply.optional_text {
			?string(text.clone())
		} else {
			?string(none)
		}
	}
}

pub fn (delegate &Delegate) no_matches_text(view &Picker) !OptionalText {
	if !delegate.has(.no_matches_text) { return OptionalText{ value: 'No matches' } }
	reply := delegate.invoke(view, DelegateRequest{ method: .no_matches_text })!
	defer { drop_owned(reply) }
	return OptionalText{
		value: if text := reply.optional_text {
			?string(text.clone())
		} else {
			?string(none)
		}
	}
}

pub struct OptionalText {
pub:
	value ?string
}

pub fn (delegate &Delegate) set_selected_index(view &Picker, index int) ! {
	delegate.invoke(view, DelegateRequest{ method: .set_selected_index, index: index })!
}

pub fn (delegate &Delegate) confirm(view &Picker, secondary bool) ! {
	delegate.invoke(view, DelegateRequest{ method: .confirm, secondary: secondary })!
}

pub fn (delegate &Delegate) toggle_item_selected(view &Picker, index int) ! {
	if !delegate.has(.toggle_item_selected) { return }
	delegate.invoke(view, DelegateRequest{ method: .toggle_item_selected, index: index })!
}

pub fn (delegate &Delegate) clear_selection(view &Picker) ! {
	if !delegate.has(.clear_selection) { return }
	delegate.invoke(view, DelegateRequest{ method: .clear_selection })!
}

pub fn (delegate &Delegate) confirm_multi(view &Picker, secondary bool) ! {
	if !delegate.has(.confirm_multi) { return }
	delegate.invoke(view, DelegateRequest{ method: .confirm_multi, secondary: secondary })!
}

pub fn (delegate &Delegate) confirm_input(view &Picker, secondary bool) ! {
	if !delegate.has(.confirm_input) { return }
	delegate.invoke(view, DelegateRequest{ method: .confirm_input, secondary: secondary })!
}

pub fn (delegate &Delegate) dismissed(view &Picker) ! {
	delegate.invoke(view, DelegateRequest{ method: .dismissed })!
}

pub fn (delegate &Delegate) preview_layout_changed(view &Picker, horizontal bool) ! {
	if !delegate.has(.preview_layout_changed) { return }
	delegate.invoke(view, DelegateRequest{ method: .preview_layout_changed, horizontal: horizontal })!
}

pub fn (delegate &Delegate) set_hovered_index(view &Picker, index int) ! {
	if !delegate.has(.set_hovered_index) {
		delegate.set_selected_index(view, index)!
		return
	}
	delegate.invoke(view, DelegateRequest{ method: .set_hovered_index, index: index })!
}

pub fn (delegate &Delegate) separators_after_indices(view &Picker) ![]int {
	if !delegate.has(.separators_after_indices) { return []int{} }
	reply := delegate.invoke(view, DelegateRequest{ method: .separators_after_indices })!
	defer { drop_owned(reply) }
	return reply.indices.clone()
}

pub fn (delegate &Delegate) editor_position(view &Picker) !EditorPosition {
	if !delegate.has(.editor_position) { return .start }
	reply := delegate.invoke(view, DelegateRequest{ method: .editor_position })!
	defer { drop_owned(reply) }
	return reply.position
}

pub fn (delegate &Delegate) documentation_aside_index(view &Picker) !OptionalIndex {
	if !delegate.has(.documentation_aside_index) { return OptionalIndex{} }
	reply := delegate.invoke(view, DelegateRequest{ method: .documentation_aside_index })!
	defer { drop_owned(reply) }
	return OptionalIndex{ value: reply.optional_index }
}

pub struct OptionalIndex {
pub:
	value ?int
}

pub fn (delegate &Delegate) placeholder_text(view &Picker) !TextOwner {
	mut reply := delegate.invoke(view, DelegateRequest{ method: .placeholder_text })!
	defer { drop_owned(reply) }
	if reply.texts.len != 1 {
		return error('picker placeholder_text must return exactly one shared string')
	}
	return reply.texts.pop()
}

pub fn (delegate &Delegate) update_matches(view &Picker, query string) !Task {
	mut reply := delegate.invoke(view, DelegateRequest{ method: .update_matches, query: query })!
	defer { drop_owned(reply) }
	if reply.tasks.len != 1 {
		return error('picker update_matches must return exactly one owned task')
	}
	return reply.tasks.pop()
}

pub fn (delegate &Delegate) selected_index_changed(view &Picker, index int) ![]Object {
	if !delegate.has(.selected_index_changed) { return []Object{} }
	mut reply := delegate.invoke(view, DelegateRequest{ method: .selected_index_changed, index: index })!
	defer { drop_owned(reply) }
	if reply.objects.len > 1 {
		return error('picker selected_index_changed returned multiple optional objects')
	}
	mut result := []Object{}
	if reply.objects.len > 0 { result << reply.objects.pop() }
	return result
}

pub fn (delegate &Delegate) try_get_preview_data_for_match(view &Picker) ![]Object {
	if !delegate.has(.try_get_preview_data_for_match) { return []Object{} }
	mut reply := delegate.invoke(view, DelegateRequest{ method: .try_get_preview_data_for_match })!
	defer { drop_owned(reply) }
	if reply.objects.len > 1 {
		return error('picker try_get_preview_data_for_match returned multiple optional objects')
	}
	mut result := []Object{}
	if reply.objects.len > 0 { result << reply.objects.pop() }
	return result
}

pub fn (delegate &Delegate) searchbar_trailer(view &Picker) ![]Element {
	if !delegate.has(.searchbar_trailer) { return []Element{} }
	mut reply := delegate.invoke(view, DelegateRequest{ method: .searchbar_trailer })!
	defer { drop_owned(reply) }
	if reply.elements.len > 1 {
		return error('picker searchbar_trailer returned multiple optional elements')
	}
	mut result := []Element{}
	for reply.elements.len > 0 { result << reply.elements.pop() }
	result.reverse_in_place()
	return result
}

pub fn (delegate &Delegate) render_editor(view &Picker, editor &Object) ![]Element {
	if !delegate.has(.render_editor) { return []Element{} }
	mut reply := delegate.invoke(view, DelegateRequest{ method: .render_editor, objects: [editor.clone()] })!
	defer { drop_owned(reply) }
	if reply.elements.len > 1 {
		return error('picker render_editor returned multiple optional elements')
	}
	mut result := []Element{}
	for reply.elements.len > 0 { result << reply.elements.pop() }
	result.reverse_in_place()
	return result
}

pub fn (delegate &Delegate) render_match(view &Picker, index int, selected bool) ![]Element {
	mut reply := delegate.invoke(view, DelegateRequest{ method: .render_match, index: index, selected: selected })!
	defer { drop_owned(reply) }
	if reply.elements.len > 1 {
		return error('picker render_match returned multiple optional elements')
	}
	mut result := []Element{}
	for reply.elements.len > 0 { result << reply.elements.pop() }
	result.reverse_in_place()
	return result
}

pub fn (delegate &Delegate) render_match_with_checkbox(view &Picker, index int, selected bool, checkbox Element) ![]Element {
	if !delegate.has(.render_match_with_checkbox) {
		drop_owned(checkbox)
		return []Element{}
	}
	mut reply := delegate.invoke(view, DelegateRequest{ method: .render_match_with_checkbox, index: index, selected: selected, elements: [checkbox] })!
	defer { drop_owned(reply) }
	if reply.elements.len > 1 {
		return error('picker render_match_with_checkbox returned multiple optional elements')
	}
	mut result := []Element{}
	for reply.elements.len > 0 { result << reply.elements.pop() }
	result.reverse_in_place()
	return result
}

pub fn (delegate &Delegate) render_header(view &Picker) ![]Element {
	if !delegate.has(.render_header) { return []Element{} }
	mut reply := delegate.invoke(view, DelegateRequest{ method: .render_header })!
	defer { drop_owned(reply) }
	if reply.elements.len > 1 {
		return error('picker render_header returned multiple optional elements')
	}
	mut result := []Element{}
	for reply.elements.len > 0 { result << reply.elements.pop() }
	result.reverse_in_place()
	return result
}

pub fn (delegate &Delegate) render_footer(view &Picker) ![]Element {
	if !delegate.has(.render_footer) { return []Element{} }
	mut reply := delegate.invoke(view, DelegateRequest{ method: .render_footer })!
	defer { drop_owned(reply) }
	if reply.elements.len > 1 {
		return error('picker render_footer returned multiple optional elements')
	}
	mut result := []Element{}
	for reply.elements.len > 0 { result << reply.elements.pop() }
	result.reverse_in_place()
	return result
}

pub fn (delegate &Delegate) actions_menu(view &Picker) ![]PickerAction {
	if !delegate.has(.actions_menu) { return []PickerAction{} }
	mut reply := delegate.invoke(view, DelegateRequest{ method: .actions_menu })!
	defer { drop_owned(reply) }
	mut result := []PickerAction{}
	for reply.actions.len > 0 { result << reply.actions.pop() }
	result.reverse_in_place()
	return result
}

pub fn (delegate &Delegate) documentation_aside(view &Picker) ![]Element {
	if !delegate.has(.documentation_aside) { return []Element{} }
	mut reply := delegate.invoke(view, DelegateRequest{ method: .documentation_aside })!
	defer { drop_owned(reply) }
	if reply.elements.len > 1 {
		return error('picker documentation_aside returned multiple optional elements')
	}
	mut result := []Element{}
	for reply.elements.len > 0 { result << reply.elements.pop() }
	result.reverse_in_place()
	return result
}
