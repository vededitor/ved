module settingsnumberfield

import sync.arc

pub enum NumberFieldMode {
	read
	edit
}

pub enum ValueChangeDirection {
	increment
	decrement
}

pub struct Modifiers {
pub:
	shift bool
	alt   bool
}

pub struct App {
pub mut:
	changes []Number
	resets  int
}

pub struct ChangeCallback {
pub:
	run fn (&Number, mut Window, mut App) = unchanged
}

fn unchanged(_value &Number, mut _window Window, mut _app App) {}

pub struct EditorState implements IClone {
pub mut:
	text            string
	alive           bool
	focused         bool
	tab_stop        bool
	minimum         Number
	maximum         Number
	step            Number
	large           Number
	small           Number
	keyboard_change ?arc.Arc[ChangeCallback]
}

pub struct FieldState implements IClone {
pub mut:
	mode              NumberFieldMode
	focus_handle      u64
	editor            EditorState
	on_change_state   ?arc.Arc[ChangeCallback]
	last_synced_value ?Number
}

pub struct Window {
pub mut:
	states            map[string]FieldState
	preview_values    map[string]Number
	next_focus_handle u64
	modifiers         Modifiers
	blur_count        int
}

pub struct NumberField implements Owned {
pub mut:
	id               string
	value            Number
	focus_handle     u64
	large_step_value Number
	small_step_value Number
	step             Number
	minimum          Number
	maximum          Number
	change           arc.Arc[ChangeCallback]
	formatter        fn (&Number) string = default_format
	reset            ?fn (mut Window, mut App)
	tab_order        ?int
	label            ?string
	description      ?string
}

pub fn new(id string, value Number, mut window Window) NumberField {
	if id !in window.states {
		window.next_focus_handle++
		window.states[id.clone()] = FieldState{ focus_handle: window.next_focus_handle }
	}
	focus := window.states[id].focus_handle
	spec := numeric_spec(value.kind)
	return NumberField{ id: id, value: value, focus_handle: focus, large_step_value: spec.large, small_step_value: spec.small, step: spec.step, minimum: spec.minimum, maximum: spec.maximum, change: arc.new(ChangeCallback{}) }
}

pub fn (field NumberField) min(value Number) NumberField {
	mut result := field
	result.minimum = value
	return result
}

pub fn (field NumberField) max(value Number) NumberField {
	mut result := field
	result.maximum = value
	return result
}

pub fn (field NumberField) mode(mode NumberFieldMode, mut window Window) NumberField {
	mut state := window.states[field.id].clone()
	state.mode = mode
	window.states[field.id.clone()] = state
	return field
}

pub fn (field NumberField) tab_index(index int) NumberField {
	mut result := field
	result.tab_order = index
	return result
}

pub fn (field NumberField) on_change(handler fn (&Number, mut Window, mut App)) NumberField {
	mut result := field
	result.change = arc.new(ChangeCallback{ run: handler })
	return result
}

pub fn (field NumberField) aria_label(label string) NumberField {
	mut result := field
	result.label = label
	return result
}

pub fn (field NumberField) aria_description(description string) NumberField {
	mut result := field
	result.description = description
	return result
}

pub fn (field &NumberField) sync_on_change_state(mut window Window) {
	mut state := window.states[field.id].clone()
	state.on_change_state = field.change.clone()
	window.states[field.id.clone()] = state
}

pub fn (field &NumberField) clamp(value Number) Number {
	return if value.less(field.minimum) {
		field.minimum
	} else if field.maximum.less(value) {
		field.maximum
	} else {
		value
	}
}

pub fn (field &NumberField) get_step(modifiers Modifiers) Number {
	return if modifiers.shift {
		field.large_step_value
	} else if modifiers.alt {
		field.small_step_value
	} else {
		field.step
	}
}

pub fn (field &NumberField) change_value(value Number, step Number, direction ValueChangeDirection) Number {
	next := if direction == .increment {
		value.saturating_add(step)
	} else {
		value.saturating_sub(step)
	}
	return field.clamp(next)
}

// Typed GPUI rendering placeholder: the exact view properties, accessibility
// values, and event dispatch remain executable without native GPUI widgets.
pub struct Node implements IClone {
pub:
	kind        string
	id          string
	role        string
	label       ?string
	description ?string
	text        string
	properties  map[string]string
	children    []Node
}

pub struct RenderedField implements Owned {
pub:
	field         NumberField
	node          Node
	is_edit_mode  bool
	numeric_value ?f64
	numeric_min   ?f64
	numeric_max   ?f64
	numeric_step  ?f64
}

pub fn (field NumberField) render(mut window Window) RenderedField {
	// Sync the on_change callback to Entity state so focus_out handlers can access it
	field.sync_on_change_state(mut window)
	mut state := window.states[field.id].clone()
	editing := state.mode == .edit
	mut children := []Node{}
	if field.reset != none {
		children << Node{
			kind:       'icon_button'
			id:         'reset'
			role:       'button'
			label:      'Reset to Default'
			properties: {
				'icon':      'rotate_ccw'
				'icon_size': 'small'
				'tab_index': if field.tab_order != none { '0' } else { 'unset' }
			}
		}
	}
	decrement := Node{ kind: 'button', id: field.id + '_decrement_button', role: 'button', label: 'Decrement', properties: button_properties('dash', 'left', field.tab_order != none) }
	increment := Node{ kind: 'button', id: field.id + '_increment_button', role: 'button', label: 'Increment', properties: button_properties('plus', 'right', field.tab_order != none) }
	mut display := Node{}
	if !editing {
		display = Node{
			kind:       'label'
			text:       field.formatter(&field.value)
			properties: {
				'text_color': 'muted'
				'padding_x':  '1'
				'flex':       '1'
				'justify':    'center'
			}
		}
	} else {
		expected := field.value.display()
		if !state.editor.alive {
			state.editor = EditorState{ text: expected.clone(), alive: true, minimum: field.minimum, maximum: field.maximum, step: field.step, large: field.large_step_value, small: field.small_step_value, keyboard_change: field.change.clone() }
		}
		if !state.editor.focused {
			// Detect if the value changed externally (e.g., reset button)
			external := if last := state.last_synced_value { last != field.value } else { true }
			should_sync := if external {
				true
			} else if parsed := parse_number(&state.editor.text, field.value.kind) {
				parsed == field.value
			} else {
				true
			}
			if should_sync && state.editor.text != expected { state.editor.text = expected.clone() }
			state.last_synced_value = field.value
		}
		state.editor.tab_stop = field.tab_order != none
		display = Node{
			kind:        'single_line_editor'
			id:          field.id + '_editor'
			role:        'text_input'
			label:       field.copied_label()
			description: field.copied_description()
			text:        state.editor.text.clone()
			properties:  {
				'text_color':   'text'
				'text_align':   'center'
				'flex':         '1'
				'height':       'full'
				'tab_stop':     state.editor.tab_stop.str()
				'focus_border': state.editor.focused.str()
				'confirm':      'blur'
			}
		}
	}
	children << Node{
		kind:     'horizontal'
		children: [decrement, Node{
			kind:       'horizontal'
			properties: {
				'min_width':    '16'
				'size':         'full'
				'border_y':     '1'
				'border_color': 'border_variant'
				'background':   'surface_background'
				'focus_border': 'border_focused'
			}
			children:   [display]
		}, increment]
	}
	window.states[field.id.clone()] = state
	node := Node{
		kind:        'horizontal'
		id:          field.id.clone()
		role:        'spin_button'
		label:       field.copied_label()
		description: field.copied_description()
		properties:  {
			'gap':          '1'
			'focus_handle': field.focus_handle.str()
			'a11y_actions': 'set_value,increment,decrement'
		}
		children:    children
	}
	numeric := a11y_numeric_value(&field.value)
	minimum := a11y_numeric_value(&field.minimum)
	maximum := a11y_numeric_value(&field.maximum)
	step := a11y_numeric_value(&field.step)
	return RenderedField{ field: field, node: node, is_edit_mode: editing, numeric_value: numeric, numeric_min: minimum, numeric_max: maximum, numeric_step: step }
}

fn button_properties(icon string, side string, tab bool) map[string]string {
	return {
		'icon':             icon
		'icon_size':        'small'
		'rounded':          side
		'cursor':           'pointer'
		'padding':          '1.5'
		'size':             'full'
		'justify':          'center'
		'overflow':         'hidden'
		'border':           '1'
		'border_color':     'border_variant'
		'background':       'surface_background'
		'hover_background': 'element_hover'
		'focus_background': 'element_hover'
		'focus_border':     'border_focused'
		'tab_index':        if tab { '0' } else { 'unset' }
	}
}

pub fn (rendered &RenderedField) current_value(window &Window) Number {
	if !rendered.is_edit_mode { return rendered.field.value }
	state := window.states[rendered.field.id].clone()
	if state.editor.alive {
		if value := parse_number(&state.editor.text, rendered.field.value.kind) { return value }
	}
	return rendered.field.value
}

pub fn (rendered &RenderedField) update_editor_text(value Number, mut window Window) {
	if !rendered.is_edit_mode { return }
	mut state := window.states[rendered.field.id].clone()
	if !state.editor.alive { return }
	state.editor.text = value.display()
	window.states[rendered.field.id.clone()] = state
}

pub fn (rendered &RenderedField) step_value(direction ValueChangeDirection, modifiers Modifiers, mut window Window, mut app App) {
	current := rendered.current_value(&window)
	step := rendered.field.get_step(modifiers)
	value := rendered.field.change_value(current, step, direction)
	rendered.update_editor_text(value, mut window)
	rendered.field.change.get().run(&value, mut window, mut app)
}

pub fn (rendered &RenderedField) set_value(raw f64, mut window Window, mut app App) {
	parsed := a11y_value_to_field_value(raw, rendered.field.value.kind) or { return }
	value := rendered.field.clamp(parsed)
	rendered.update_editor_text(value, mut window)
	rendered.field.change.get().run(&value, mut window, mut app)
}

pub fn (rendered &RenderedField) keyboard_step(direction ValueChangeDirection, mut window Window, mut app App) {
	state := window.states[rendered.field.id].clone()
	if !state.editor.alive { return }
	current := parse_number(&state.editor.text, rendered.field.value.kind) or { return }
	value := rendered.field.change_value(current, rendered.field.get_step(window.modifiers), direction)
	rendered.update_editor_text(value, mut window)
	rendered.field.change.get().run(&value, mut window, mut app)
}

pub fn (rendered &RenderedField) focus_out(mut window Window, mut app App) {
	mut state := window.states[rendered.field.id].clone()
	state.editor.focused = false
	parsed := parse_number(&state.editor.text, state.editor.step.kind)
	minimum := state.editor.minimum
	maximum := state.editor.maximum
	callback := if change := state.on_change_state {
		?arc.Arc[ChangeCallback](change.clone())
	} else {
		none
	}
	window.states[rendered.field.id.clone()] = state
	if value := parsed {
		clamped := clamp_number(value, minimum, maximum)
		if change := callback { change.get().run(&clamped, mut window, mut app) }
	}
}

pub fn (rendered &RenderedField) confirm(mut window Window, mut app App) {
	window.blur_count++
	rendered.focus_out(mut window, mut app)
}

pub fn (rendered &RenderedField) reset_value(mut window Window, mut app App) {
	if reset := rendered.field.reset { reset(mut window, mut app) }
}

pub fn scope() string { return 'Input' }

pub fn name() string { return 'Number Field' }

pub fn description() string {
	return 'A numeric input element with increment and decrement buttons.'
}

pub struct PreviewExample implements Owned {
pub:
	title string
	field RenderedField
}

pub struct Preview implements Owned {
pub:
	gap      int
	examples []PreviewExample
}

fn preview_default(value &Number, mut window Window, mut _app App) {
	window.preview_values['default'] = *value
}

fn preview_edit(value &Number, mut window Window, mut _app App) {
	window.preview_values['edit'] = *value
}

pub fn preview(mut window Window) Preview {
	if 'default' !in window.preview_values {
		window.preview_values['default'] = float_number(.f64, 100)
	}
	if 'edit' !in window.preview_values { window.preview_values['edit'] = float_number(.f64, 500) }
	first := new('number-field', window.preview_values['default'], mut window).min(float_number(.f64, 1)).max(float_number(.f64, 100)).on_change(preview_default)
	second := new('editable-number-field', window.preview_values['edit'], mut window).min(float_number(.f64, 100)).max(float_number(.f64, 500)).mode(.edit, mut window).on_change(preview_edit)
	return Preview{
		gap:      6
		examples: [
			PreviewExample{ title: 'Button-Only Number Field', field: first.render(mut window) },
			PreviewExample{ title: 'Editable Number Field', field: second.render(mut window) },
		]
	}
}

fn clamp_number(value Number, minimum Number, maximum Number) Number {
	return if value.less(minimum) {
		minimum
	} else if maximum.less(value) {
		maximum
	} else {
		value
	}
}

fn (field &NumberField) copied_label() ?string {
	if value := field.label { return value.clone() }
	return none
}

fn (field &NumberField) copied_description() ?string {
	if value := field.description { return value.clone() }
	return none
}
