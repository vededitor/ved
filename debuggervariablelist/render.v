module debuggervariablelist

import encoding.utf8
import math
import sync.arc

fn trimmed(value &string) string {
	characters := value.runes()
	mut first := 0
	mut last := characters.len
	for first < last && utf8.is_space(characters[first]) { first++ }
	for last > first && utf8.is_space(characters[last - 1]) { last-- }
	return characters[first..last].string()
}

fn number_literal(value &string) bool {
	lower := value.to_lower_ascii()
	mut index := 0
	if lower.len > 0 && lower[0] in [`+`, `-`] { index++ }
	if lower[index..] in ['nan', 'inf', 'infinity'] { return true }
	mut digits := 0
	for index < lower.len && lower[index].is_digit() {
		index++
		digits++
	}
	if index < lower.len && lower[index] == `.` {
		index++
		for index < lower.len && lower[index].is_digit() {
			index++
			digits++
		}
	}
	if digits == 0 { return false }
	if index < lower.len && lower[index] == `e` {
		index++
		if index < lower.len && lower[index] in [`+`, `-`] { index++ }
		start := index
		for index < lower.len && lower[index].is_digit() { index++ }
		if start == index { return false }
	}
	return index == lower.len
}

// pattern match by variable value as types are called different things
pub fn syntax_token_for_value(value &string, type_hint &string, has_hint bool) string {
	if has_hint {
		hint := trimmed(type_hint).to_lower_ascii()
		if hint in ['bool', 'boolean'] { return 'boolean' }
		if hint in ['nonetype', 'null', 'nil', 'none', 'undefined', 'void'] { return 'comment' }
		if hint in ['str', 'string', 'char', '&str', 'string_view', 'std::string'] {
			return 'string'
		}
		if hint in ['int', 'integer', 'long', 'short', 'byte', 'float', 'double', 'number', 'int8',
			'int16', 'int32', 'int64', 'uint8', 'uint16', 'uint32', 'uint64', 'usize', 'isize',
			'size_t', 'f32', 'f64'] {
			return 'number'
		}
	}
	text := trimmed(value)
	if text.len >= 2 && ((text[0] == `"` && text[text.len - 1] == `"`) || (text[0] == `'` && text[text.len - 1] == `'`)) {
		return 'string'
	}
	if text in ['true', 'false', 'True', 'False', 'TRUE', 'FALSE'] { return 'boolean' }
	if text in ['nil', 'null', 'None', 'NULL', 'nullptr', 'undefined', 'NoneType'] {
		return 'comment'
	}
	if text.len > 0 && number_literal(&text) { return 'number' }
	return 'variable.special'
}

pub fn (list &VariableList) variable_color(hint PresentationKind, value &string, type_hint &string, has_type bool, theme &Theme) VariableColor {
	if list.is_disabled { return VariableColor{ name: theme.disabled, value: theme.disabled } }
	name_token := if hint in [.class, .base_class, .inner_class, .most_derived_class] {
		'type'
	} else {
		'variable'
	}
	name := if color := theme.syntax[name_token] { ?Color(color) } else { none }
	token := syntax_token_for_value(value, type_hint, has_type)
	value_color := if color := theme.syntax[token] {
		?Color(color)
	} else if color := theme.syntax['variable.special'] {
		?Color(color)
	} else {
		none
	}
	return VariableColor{ name: name, value: value_color }
}

pub fn center_truncate_string(text &string, limit int) string {
	max_chars := if limit < 3 { 3 } else { limit }
	characters := text.runes()
	if characters.len <= max_chars { return text.clone() }
	if 6 > max_chars { return characters[..3].string() }
	available := max_chars - 3
	start_chars := available / 2
	end_chars := available - start_chars
	skip_chars := characters.len - end_chars
	mut start_boundary := 0
	mut end_boundary := text.len
	mut byte_index := 0
	for index, character in characters {
		if index == start_chars { start_boundary = if byte_index < 3 { 3 } else { byte_index } }
		if index == skip_chars { end_boundary = byte_index }
		byte_index += character.str().len
	}
	if start_boundary >= end_boundary { return characters[..3].string() }
	// Rust string slicing rejects a non-character boundary; preserve that
	// behavior even though V's ordinary byte slices accept that offset.
	assert start_boundary == text.len || ((*text)[start_boundary] & 0xc0) != 0x80
	return '${(*text)[..start_boundary]}...${(*text)[end_boundary..]}'
}

pub enum ClickKind {
	select
	toggle
	context_menu
	remove_watch
	double_click
}

pub struct Click {
pub:
	kind                ClickKind
	target              arc.Weak[Native] @[required]
	path                EntryPath        @[required]
	entry               []ListEntry
	focus               []arc.Arc[Native]
	value               string
	variables_reference i64
	disabled            bool
}

pub struct Ui {
pub mut:
	kind        string
	id          string
	label       string
	tooltip     string
	color       ?Color
	border      ?Color
	hover       ?Color
	styles      []string
	children    []Ui
	clicks      []Click
	actions     []Action
	retained    []arc.Arc[Native]
	disabled    bool
	toggle      ?bool
	depth       int
	indent_step f32
	width_index ?int
	position    Point
}

pub fn (list &VariableList) render_variable_value(entry &ListEntry, color &VariableColor, value string, caps Capabilities, theme &Theme) Ui {
	if value.len == 0 { return Ui{ kind: 'empty' } }
	mut element := Ui{ kind: 'div', id: entry.item_value_id(), styles: ['w_full'] }
	if list.edited_path.len > 0 && list.edited_path[0].path.same(&entry.path) {
		element.children = [Ui{ kind: 'editor', styles: ['size_full', 'px_2'], retained: [list.edited_path[0].editor.clone()] }]
	} else {
		element.color = theme.muted
		if !list.is_disabled && caps.set_variable {
			element.clicks = [Click{ kind: .double_click, target: list.identity.downgrade(), path: entry.path.clone(), value: value.clone() }]
		}
		element.children = [Ui{
			kind:     'h_flex'
			styles:   ['min_w_0']
			children: [
				Ui{
					kind:   'label'
					label:  '=  '
					color:  theme.muted
					styles: [
						'single_line',
						'Small',
						'flex_shrink_0',
					]
				},
				Ui{
					kind:   'label'
					label:  value.clone()
					color:  color.value or { theme.muted }
					styles: [
						'single_line',
						'truncate',
						'Small',
						'flex_1',
					]
				},
			]
		}]
		element.tooltip = value
	}
	return element
}

pub fn (list &VariableList) render_watcher(entry &ListEntry, state EntryState, caps Capabilities, theme &Theme, cx &UiContext) Ui {
	if entry.entry.kind != .watcher { return Ui{ kind: 'div' } }
	watcher := &entry.entry.watcher
	colors := list.variable_color(watcher.presentation_hint, &watcher.value, &watcher.value, false, theme)
	selected := list.selection.len > 0 && list.selection[0].same(&entry.path)
	mut item := Ui{
		kind:        'list_item'
		id:          'watcher-${watcher.expression}'
		disabled:    list.is_disabled
		depth:       state.depth
		indent_step: indent_step_size
		styles:      ['selectable:false', 'always_show_disclosure_icon']
		clicks:      [Click{ kind: .context_menu, target: list.identity.downgrade(), path: entry.path.clone(), entry: [entry.clone()], disabled: list.is_disabled }]
	}
	if watcher.variables_reference > 0 {
		item.toggle = state.is_expanded
		item.clicks << Click{ kind: .toggle, target: list.identity.downgrade(), path: entry.path.clone(), variables_reference: watcher.variables_reference, disabled: list.is_disabled }
	}
	width := int(math.floor(cx.content_width / 12)) - 3
	item.children = [Ui{
		kind:     'h_flex'
		styles:   ['gap_1', 'text_ui_sm', 'w_full']
		children: [
			Ui{
				kind:  'label'
				label: center_truncate_string(&watcher.expression, if width < 0 {
					0
				} else {
					width
				})
				color: colors.name
			},
			list.render_variable_value(entry, &colors, watcher.value.clone(), caps, theme),
		]
	}, Ui{
		kind:    'icon_button'
		id:      'watcher-${watcher.expression}-remove-button'
		label:   'Close'
		tooltip: 'Remove Watch'
		styles:  ['end_slot', 'Indicator', 'action_tooltip_in_focus']
		clicks:  [Click{ kind: .remove_watch, target: list.identity.downgrade(), path: entry.path.clone(), focus: [list.focus.clone()] }]
	}]
	return Ui{
		kind:     'div'
		id:       entry.item_id()
		border:   if selected { theme.marked_active } else { theme.panel }
		hover:    if selected { theme.panel } else { theme.hover }
		styles:   ['group:variable_list_entry', 'pl_2', 'border_1', 'border_r_2', 'flex', 'w_full',
			'h_full']
		clicks:   [Click{ kind: .select, target: list.identity.downgrade(), path: entry.path.clone() }]
		children: [item]
	}
}

pub fn (list &VariableList) render_scope(entry &ListEntry, state EntryState, theme &Theme) Ui {
	if entry.entry.kind != .scope { return Ui{ kind: 'div' } }
	scope := &entry.entry.scope
	selected := list.selection.len > 0 && list.selection[0].same(&entry.path)
	return Ui{
		kind:     'div'
		id:       '${scope.variables_reference}'
		border:   if selected { theme.marked_active } else { theme.panel }
		hover:    if selected { theme.panel } else { theme.hover }
		styles:   ['group:variable_list_entry', 'pl_2', 'border_1', 'border_r_2', 'flex', 'w_full',
			'h_full']
		clicks:   [Click{ kind: .select, target: list.identity.downgrade(), path: entry.path.clone() }]
		children: [Ui{
			kind:        'list_item'
			id:          'scope-${scope.variables_reference}'
			disabled:    list.is_disabled
			depth:       state.depth
			indent_step: 10
			toggle:      state.is_expanded
			styles:      ['selectable:false', 'always_show_disclosure_icon']
			clicks:      [Click{ kind: .toggle, target: list.identity.downgrade(), path: entry.path.clone(), disabled: list.is_disabled }]
			children:    [Ui{
				kind:   'div'
				label:  scope.name.clone()
				color:  if list.is_disabled {
					?Color(theme.disabled)
				} else {
					none
				}
				styles: ['text_ui', 'w_full', 'truncate']
			}]
		}]
	}
}

pub fn (list &VariableList) render_variable(entry &ListEntry, state EntryState, caps Capabilities, theme &Theme, cx &UiContext) Ui {
	if entry.entry.kind != .variable { return Ui{ kind: 'div' } }
	variable := &entry.entry.variable
	colors := list.variable_color(variable.presentation_hint, &variable.value, &variable.type_hint, variable.has_type_hint, theme)
	selected := list.selection.len > 0 && list.selection[0].same(&entry.path)
	mut item := Ui{
		kind:        'list_item'
		id:          'variable-item-${variable.name}-${state.depth}'
		disabled:    list.is_disabled
		depth:       state.depth
		indent_step: indent_step_size
		styles:      ['selectable:false', 'always_show_disclosure_icon']
		clicks:      [Click{ kind: .context_menu, target: list.identity.downgrade(), path: entry.path.clone(), entry: [entry.clone()], disabled: list.is_disabled }]
	}
	if variable.variables_reference > 0 {
		item.toggle = state.is_expanded
		item.clicks << Click{ kind: .toggle, target: list.identity.downgrade(), path: entry.path.clone(), variables_reference: variable.variables_reference, disabled: list.is_disabled }
	}
	item.children = [Ui{
		kind:     'h_flex'
		styles:   ['gap_1', 'text_ui_sm', 'w_full']
		children: [
			Ui{ kind: 'label', label: variable.name.clone(), color: colors.name },
			list.render_variable_value(entry, &colors, variable.value.clone(), caps, theme),
		]
	}]
	return Ui{
		kind:     'div'
		id:       entry.item_id()
		border:   if selected && cx.list_contains_focus { theme.marked_active } else { theme.panel }
		hover:    if selected { theme.panel } else { theme.hover }
		styles:   ['group:variable_list_entry', 'pl_2', 'border_1', 'border_r_2', 'h_4', 'size_full']
		clicks:   [Click{ kind: .select, target: list.identity.downgrade(), path: entry.path.clone() }]
		children: [item]
	}
}

pub fn (list &VariableList) render_entries(start int, end int, caps Capabilities, theme &Theme, cx &UiContext) []Ui {
	mut elements := []Ui{}
	for index in start .. end {
		if index < 0 || index >= list.entries.len { continue }
		entry := &list.entries[index]
		state := list.entry_states[entry.path.key()] or { continue }
		elements << match entry.entry.kind {
			.watcher { list.render_watcher(entry, state, caps, theme, cx) }
			.scope { list.render_scope(entry, state, theme) }
			.variable { list.render_variable(entry, state, caps, theme, cx) }
		}
	}
	return elements
}

pub fn (list &VariableList) render(mut host Host, theme &Theme, cx &UiContext) Ui {
	caps := host.capabilities(&list.session)
	mut children := [Ui{
		kind:        'uniform_list'
		id:          'variable-list'
		width_index: list.max_width_index
		styles:      [
			'track_scroll',
			'sizing:Auto',
			'horizontal:Unconstrained',
			'gap_1_5',
			'size_full',
			'flex_grow_1',
		]
		children:    list.render_entries(0, list.entries.len, caps, theme, cx)
	}]
	if list.open_context_menu.len > 0 {
		children << Ui{
			kind:     'deferred_anchored'
			position: list.open_context_menu[0].position
			retained: [list.open_context_menu[0].menu.clone()]
			styles:   [
				'TopLeft',
				'priority:1',
			]
		}
	}
	// .vertical_scrollbar_for(&self.list_handle, window, cx)
	return Ui{
		kind:     'v_flex'
		id:       'variable-list'
		styles:   ['track_focus', 'key_context:VariableList', 'group:variable-list', 'size_full',
			'custom_scrollbars:Both', 'track_along:Both,panel_background', 'tracked_entity']
		retained: [list.focus.clone()]
		actions:  [.first, .last, .previous, .next, .cancel, .confirm, .expand, .collapse, .copy_name,
			.copy_value, .edit, .add_watch, .remove_watch, .toggle_data, .go_memory]
		children: children
	}
}

pub fn (click &Click) apply(mut list VariableList, click_count int, position Point, mut host Host, mut cx UiContext) ! {
	if click.disabled { return }
	mut owner := click.target.upgrade() or { return }
	defer { owner.drop() }
	if owner.get().id != list.identity.get().id { return }
	match click.kind {
		.select {
			list.selection = [click.path.clone()]
			cx.notifications++
		}
		.toggle {
			if click.variables_reference > 0 {
				host.variables(&list.session, click.variables_reference)
			}
			list.toggle_entry(&click.path, mut host, mut cx)
		}
		.context_menu {
			list.selection = [click.path.clone()]
			if click.entry.len > 0 {
				list.deploy_list_entry_context_menu(click.entry[0].clone(), position, mut host, mut cx)!
			}
			cx.propagations_stopped++
		}
		.remove_watch {
			list.selection = [click.path.clone()]
			list.remove_watcher(mut host, mut cx)!
		}
		.double_click {
			if click_count < 2 { return }
			editor := create_variable_editor(&click.value, mut host, mut cx)!
			list.edited_path = [EditedPath{ path: click.path.clone(), editor: editor }]
			cx.notifications++
		}
	}
}

pub fn (mut list VariableList) dispatch(action Action, access []Access, mut host Host, mut cx UiContext) ! {
	match action {
		.first { list.select_first(mut host, mut cx)! }
		.last { list.select_last(mut host, mut cx)! }
		.previous { list.select_prev(mut host, mut cx)! }
		.next { list.select_next(mut host, mut cx)! }
		.cancel { list.cancel(mut host, mut cx)! }
		.confirm { list.confirm(mut host)! }
		.expand { list.expand_selected_entry(mut host, mut cx)! }
		.collapse { list.collapse_selected_entry(mut host, mut cx)! }
		.copy_name { list.copy_variable_name(mut host)! }
		.copy_value { list.copy_variable_value(mut host, mut cx)! }
		.edit { list.edit_variable(mut host, mut cx)! }
		.add_watch { list.add_watcher(mut host, mut cx)! }
		.remove_watch { list.remove_watcher(mut host, mut cx)! }
		.toggle_data { list.toggle_data_breakpoint(access, mut host, mut cx)! }
		.go_memory { list.jump_to_variable_memory(mut host, mut cx)! }
	}
}
