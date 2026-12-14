// SPDX-License-Identifier: GPL-3.0-or-later
module elicitation

// A typed GPUI element tree: each style token corresponds to the named upstream
// builder operation. The missing native renderer resolves theme colors and
// layout units, mounts editor entities, and installs these owned callbacks.
pub enum ElementKind {
	empty
	div
	v_flex
	h_flex
	label
	icon
	checkbox
	choice_checkbox
	choice_radio
	button
	editor
}

pub enum Trigger {
	click
	confirm
}

pub enum FocusAction {
	next
	previous
}

pub struct Binding {
pub:
	trigger        Trigger
	handler        Handler
	followup       []Handler
	kind           EventKind
	elicitation_id string
	field_name     string
	value          string
	selected       bool
	disabled       bool
}

pub fn (binding &Binding) invoke(mut window Window, mut app App) ! {
	if binding.disabled { return }
	binding.handler.call(HandlerEvent{
		kind:           binding.kind
		elicitation_id: binding.elicitation_id.clone()
		field_name:     binding.field_name.clone()
		value:          binding.value.clone()
		selected:       binding.selected
	}, mut window, mut app)!
	for i in 0 .. binding.followup.len {
		binding.followup[i].call(HandlerEvent{ kind: .submit, elicitation_id: binding.elicitation_id.clone() }, mut window, mut app)!
	}
}

pub struct Element {
pub mut:
	kind          ElementKind
	id            string
	text          string
	styles        []string
	children      []Element
	description   ?string
	role          string
	aria_label    string
	selected      bool
	invalid       bool
	disabled      bool
	tab_index     ?int
	bindings      []Binding
	editors       []TextEditor
	focus_actions []FocusAction
	key_context   string
	tab_group     bool
}

pub interface NativeRenderer {
	mount(element Element) !
}

pub struct MissingNativeRenderer {}

pub fn (_ &MissingNativeRenderer) mount(_ Element) ! {
	return error('missing GPUI element renderer')
}

fn label(text string, color string) Element {
	return Element{ kind: .label, text: text, styles: ['size:small', 'color:${color}'] }
}

fn icon(name string, color string, size string) Element {
	return Element{ kind: .icon, text: name, styles: ['color:${color}', 'size:${size}'] }
}

fn binding(handler &Handler, kind EventKind, id &string, field &string, value &string, selected bool) Binding {
	return Binding{
		handler:        handler.clone()
		kind:           kind
		elicitation_id: id.clone()
		field_name:     field.clone()
		value:          value.clone()
		selected:       selected
	}
}

pub struct ElicitationCard {
	entry_ix       int
	elicitation    Elicitation
	requester_name string
	form_state     []ElicitationFormState
	handlers       ElicitationCardHandlers
}

pub fn new_card(entry_ix int, request &Elicitation, requester_name string,
	form_state ?&ElicitationFormState, handlers ElicitationCardHandlers) ElicitationCard {
	mut snapshots := []ElicitationFormState{}
	if state := form_state { snapshots << clone_form_state(state) }
	return ElicitationCard{entry_ix, request.clone(), requester_name, snapshots, handlers}
}

pub fn should_render_elicitation(request &Elicitation) bool {
	return (request.status == .pending && request.mode in [.form, .url])
		|| (request.status == .accepted && request.mode == .url)
}

pub fn url_host_presentation(url &string, services &UrlServices) ?UrlHostPresentation {
	host := services.parse_host(url) or { return none }
	scan := services.scan_host(&host)
	suspicious := if scan.suspicious { ?string(scan.decoded_host.clone()) } else { ?string(none) }
	return UrlHostPresentation{ host: host, suspicious_decoded_host: suspicious }
}

pub fn display_url_segments(url &string) []string {
	characters := url.runes()
	mut segments := []string{}
	mut segment := []rune{}
	for i, character in characters {
		segment << character
		at_boundary := segment.len >= 16 && is_url_display_segment_boundary(character)
		at_length := segment.len >= 64
		if i + 1 < characters.len && (at_boundary || at_length) {
			segments << segment.string()
			segment = []rune{}
		}
	}
	if segment.len > 0 { segments << segment.string() }
	return segments
}

pub fn is_url_display_segment_boundary(character rune) bool {
	return character in [`/`, `?`, `&`, `#`]
}

pub fn (card ElicitationCard) render(services &UrlServices) Element {
	return render_card(card, services)
}

fn render_card(card ElicitationCard, services &UrlServices) Element {
	pending := card.elicitation.status == .pending
	accepted_url := card.elicitation.status == .accepted && card.elicitation.mode == .url
	status_text := match card.elicitation.status {
		.pending { 'Waiting for input' }
		.accepted {
			if accepted_url { 'Waiting for completion' } else { 'Submitted' }
		}
		.declined { 'Declined' }
		.canceled { 'Canceled' }
		.completed { 'Completed' }
	}
	status_icon := match card.elicitation.status {
		.pending { 'Info' }
		.accepted {
			if accepted_url { 'Info' } else { 'Check' }
		}
		.declined { 'Close' }
		.canceled { 'Circle' }
		.completed { 'Check' }
	}
	status_color := match card.elicitation.status {
		.pending { 'info' }
		.accepted {
			if accepted_url { 'info' } else { 'success' }
		}
		.declined, .canceled { 'muted' }
		.completed { 'success' }
	}
	mut body := Element{ kind: .v_flex, styles: ['gap:2', 'padding:3'], children: [label(card.elicitation.message.clone(), 'default')] }
	if card.elicitation.mode == .form && pending { body.children << render_form(&card) }
	if card.elicitation.mode == .url && (pending || accepted_url) {
		body.children << render_url_elicitation(&card, services)
	}
	mut result := Element{
		kind:          .v_flex
		key_context:   'Elicitation'
		tab_group:     true
		focus_actions: [.next, .previous]
		styles:        ['mx:5', 'my:1.5', 'rounded:md', 'border:1', 'border:theme.border@0.8',
			'overflow:hidden']
		children:      [Element{
			kind:     .h_flex
			styles:   ['height:8', 'padding:1', 'width:full', 'justify:between',
				'background:blend(element_background,editor_foreground@0.025)']
			children: [Element{
				kind:     .h_flex
				styles:   ['min-width:0', 'gap:1.5', 'px:1']
				children: [
					icon(status_icon, status_color, 'small'),
					Element{ kind: .label, text: 'Input Requested by ${card.requester_name}', styles: [
						'size:13px-in-rems',
						'truncate',
					] },
				]
			}, label(status_text, 'muted')]
		}, body]
	}
	if pending || accepted_url { result.children << render_actions(&card) }
	return result
}

fn render_form(card &ElicitationCard) Element {
	if card.form_state.len == 0 { return Element{} }
	state := &card.form_state[0]
	mut children := []Element{}
	if title := card.elicitation.schema.title { children << label(title.clone(), 'default') }
	if description := card.elicitation.schema.description {
		children << label(description.clone(), 'muted')
	}
	for i in 0 .. card.elicitation.schema.properties.len {
		property := &card.elicitation.schema.properties[i]
		if index := state.field_index(&property.name) {
			error_message := if property.name in state.field_errors {
				?string(state.field_errors[property.name].clone())
			} else {
				?string(none)
			}
			children << render_field(card, &property.name, &property.schema, &state.fields[index], error_message)
		}
	}
	return Element{ kind: .v_flex, styles: ['gap:2'], children: children }
}

fn render_field(card &ElicitationCard, name &string, property &PropertySchema, field &FieldState, error_message ?string) Element {
	empty := ''
	title := property_title(name, property)
	description := property_description(property)
	invalid := error_message != none
	color := if invalid { 'error' } else { 'default' }
	mut children := []Element{}
	if field.kind == .boolean {
		mut details := Element{ kind: .v_flex, styles: ['gap:0.5'], children: [label(title.clone(), color)] }
		if text := description { details.children << label(text.clone(), 'muted') }
		children << Element{
			kind:      .h_flex
			id:        'elicitation-bool-row-${card.entry_ix}-${*name}'
			tab_index: 0
			styles:    ['width:full', 'items:start', 'gap:1', 'cursor:pointer',
				'focus-visible:bg(element_hover)']
			bindings:  [binding(&card.handlers.on_boolean_change, .boolean_change, &card.elicitation.id, name, &empty, !field.boolean)]
			children:  [
				Element{ kind: .div, children: [Element{ kind: .checkbox, id: 'elicitation-bool-${card.entry_ix}-${*name}', selected: field.boolean }] },
				details,
			]
		}
		if text := error_message { children << label(text.clone(), 'error') }
		return Element{ kind: .v_flex, styles: ['gap:1'], children: children }
	}
	children << label(title.clone(), color)
	if text := description { children << label(text.clone(), 'muted') }
	match field.kind {
		.text {
			mut submitting := false
			if card.form_state.len > 0 { submitting = card.form_state[0].is_submitting }
			mut input := Element{
				kind:     .div
				styles:   ['track-editor-focus:tab-stop', 'rounded:sm', 'border:1',
					if invalid { 'border:error' } else { 'border:theme.border@0.8' },
					'focus-visible:border(border_focused)', 'background:editor_background', 'px:1',
					'py:0.5', 'text:xs']
				bindings: [Binding{
					trigger:        .confirm
					handler:        card.handlers.on_submit.clone()
					kind:           .submit
					elicitation_id: card.elicitation.id.clone()
					disabled:       submitting
				}]
			}
			if field.editors.len > 0 {
				input.children << Element{ kind: .editor, editors: [field.editors[0].clone()] }
			}
			children << input
		}
		.single_select {
			options := if property.kind == .string {
				single_select_options(property)
			} else {
				[]ElicitationOption{}
			}
			children << render_single_select(card, name, &title, field.selected, options, invalid)
		}
		.multi_select {
			options := if property.kind == .array {
				multi_select_options(property)
			} else {
				[]ElicitationOption{}
			}
			mut group := Element{ kind: .v_flex, id: 'elicitation-multi-${card.entry_ix}-${*name}', role: 'Group', aria_label: title.clone(), styles: ['gap:1'] }
			for i in 0 .. options.len {
				option := &options[i]
				selected := option.value in field.values
				group.children << Element{
					kind:        .choice_checkbox
					id:          'elicitation-multi-option-${card.entry_ix}-${*name}-${option.value}'
					text:        option.label.clone()
					description: clone_optional_string(option.description)
					selected:    selected
					invalid:     invalid
					bindings:    [binding(&card.handlers.on_multi_select_change, .multi_select_change, &card.elicitation.id, name, &option.value, !selected)]
				}
			}
			children << group
		}
		.boolean { children << Element{} }
	}
	if text := error_message { children << label(text.clone(), 'error') }
	return Element{ kind: .v_flex, styles: ['gap:1'], children: children }
}

fn clone_optional_string(value ?string) ?string {
	if text := value { return text.clone() }
	return none
}

fn render_single_select(card &ElicitationCard, name &string, group_label &string, selected ?string,
	options []ElicitationOption, invalid bool) Element {
	mut result := Element{ kind: .v_flex, id: 'elicitation-select-${card.entry_ix}-${*name}', role: 'RadioGroup', aria_label: group_label.clone(), styles: ['gap:1'] }
	for i in 0 .. options.len {
		option := &options[i]
		is_selected := if current := selected { current == option.value } else { false }
		result.children << Element{
			kind:        .choice_radio
			id:          'elicitation-select-option-${card.entry_ix}-${*name}-${option.value}'
			text:        option.label.clone()
			description: clone_optional_string(option.description)
			selected:    is_selected
			invalid:     invalid
			bindings:    [binding(&card.handlers.on_single_select_change, .single_select_change, &card.elicitation.id, name, &option.value, false)]
		}
	}
	return result
}

fn render_url_elicitation(card &ElicitationCard, services &UrlServices) Element {
	mut children := []Element{}
	if presentation := url_host_presentation(&card.elicitation.url, services) {
		mut destination := Element{
			kind:     .v_flex
			styles:   ['gap:1']
			children: [Element{
				kind:     .h_flex
				styles:   ['gap:1']
				children: [label('Destination', 'muted'), label(presentation.host.clone(), 'default')]
			}]
		}
		if decoded := presentation.suspicious_decoded_host {
			destination.children << Element{
				kind:     .h_flex
				styles:   ['items:start', 'gap:1']
				children: [icon('Warning', 'warning', 'xsmall'),
					label('This internationalized address displays as ${decoded}. Verify it carefully.', 'warning')]
			}
		}
		children << destination
	}
	children << render_url_summary(&card.elicitation.url)
	return Element{ kind: .v_flex, styles: ['gap:2'], children: children }
}

pub fn render_url_summary(url &string) Element {
	mut segments := Element{ kind: .h_flex, styles: ['min-width:0', 'flex:1', 'flex-wrap'] }
	for segment in display_url_segments(url) {
		segments.children << label(segment.clone(), 'muted')
	}
	return Element{
		kind:     .h_flex
		styles:   ['gap:1', 'width:full', 'min-width:0', 'items:start']
		children: [
			Element{ kind: .div, styles: ['height:16px-in-rems', 'flex', 'items:center'], children: [icon('Link', 'muted', 'xsmall')] },
			segments,
		]
	}
}

fn render_actions(card &ElicitationCard) Element {
	empty := ''
	url_mode := card.elicitation.mode == .url
	accepted_url := url_mode && card.elicitation.status == .accepted
	mut submitting := false
	if card.form_state.len > 0 { submitting = card.form_state[0].is_submitting }
	accept_label := if accepted_url {
		'Open Again'
	} else if url_mode {
		'Open'
	} else {
		'Submit'
	}
	accept_icon := if url_mode { 'ArrowUpRight' } else { 'Check' }
	accept_color := if url_mode { 'muted' } else { 'success' }
	mut accept_binding := Binding{
		handler:        card.handlers.on_submit.clone()
		kind:           .submit
		elicitation_id: card.elicitation.id.clone()
		disabled:       submitting
	}
	if url_mode {
		mut followup := []Handler{}
		if !accepted_url { followup << card.handlers.on_submit.clone() }
		accept_binding = Binding{
			handler:        card.handlers.on_open_url.clone()
			kind:           .open_url
			elicitation_id: card.elicitation.id.clone()
			value:          card.elicitation.url.clone()
			disabled:       submitting
			followup:       followup
		}
	}
	mut result := Element{
		kind:     .h_flex
		styles:   ['width:full', 'padding:1', 'gap:1', 'justify:end', 'border-top:1',
			'border:theme.border@0.8']
		children: [Element{
			kind:      .button
			id:        'elicitation-accept:${card.entry_ix}'
			text:      accept_label
			tab_index: 0
			disabled:  submitting
			styles:    ['label-size:small']
			children:  [icon(accept_icon, accept_color, 'xsmall')]
			bindings:  [accept_binding]
		}]
	}
	if !accepted_url {
		result.children << Element{
			kind:      .button
			id:        'elicitation-decline:${card.entry_ix}'
			text:      'Decline'
			tab_index: 0
			styles:    ['label-size:small']
			children:  [icon('Close', 'error', 'xsmall')]
			bindings:  [binding(&card.handlers.on_decline, .decline, &card.elicitation.id, &empty, &empty, false)]
		}
		result.children << Element{
			kind:      .button
			id:        'elicitation-cancel:${card.entry_ix}'
			text:      'Cancel'
			tab_index: 0
			styles:    ['label-size:small']
			bindings:  [binding(&card.handlers.on_cancel, .cancel, &card.elicitation.id, &empty, &empty, false)]
		}
	} else {
		result.children << Element{
			kind:      .button
			id:        'elicitation-dismiss-url:${card.entry_ix}'
			text:      'Cancel'
			tab_index: 0
			styles:    ['label-size:small']
			bindings:  [binding(&card.handlers.on_dismiss_url, .dismiss_url, &card.elicitation.id, &empty, &empty, false)]
		}
	}
	return result
}
