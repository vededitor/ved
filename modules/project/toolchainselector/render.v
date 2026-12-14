// SPDX-License-Identifier: GPL-3.0-or-later
module toolchainselector

import sync.arc

pub enum ElementKind {
	div
	vflex
	hflex
	label
	divider
	button
	icon_button
	list
	list_item
	highlighted_label
	navigable
	native_view
}

pub enum Color {
	normal
	muted
	error
	elevated_surface
	border
	border_variant
}

pub enum Event {
	click
	confirm_action
	cancel_action
	add_action
}

pub enum CallbackKind {
	reset_search
	confirm_toolchain
	select_scope
	delete_toolchain
	add_toolchain
	dispatch
}

pub struct Callback implements Owned {
pub:
	kind       CallbackKind
	owners     []WeakEntity
	scopes     []ToolchainScope
	toolchains []Toolchain
	row_index  int
	action     Action
}

pub struct Binding implements Owned {
pub:
	event    Event
	callback CallbackRef @[required]
}

pub struct CallbackRef implements Owned, IClone, Drop {
	owner arc.Arc[Callback] @[required]
}

fn callback_ref(value Callback) CallbackRef { return CallbackRef{ owner: arc.new(value) } }

pub fn (value &CallbackRef) clone() CallbackRef { return CallbackRef{ owner: value.owner.clone() } }

pub fn (value &'a CallbackRef) get['a]() &'a Callback { return value.owner.get() }

pub fn (mut value CallbackRef) drop() { value.owner.drop() }

pub struct Animation {
pub:
	id               string
	duration_seconds int
	repeating        bool
	minimum          f32
	maximum          f32
	alpha_from_delta bool
}

pub struct Style {
pub:
	full_size             bool
	full_width            bool
	width_rems            f32
	padding               f32
	gap                   f32
	margin_top            f32
	margin_left           f32
	justify_between       bool
	justify_end           bool
	border                int
	border_bottom         int
	border_color          Color
	background            Color
	rounded_large         bool
	rounded_bottom_medium bool
	color                 Color
	small                 bool
	inset                 bool
	sparse                bool
	toggled               bool
	disabled              bool
}

pub struct Element implements Owned {
pub:
	kind              ElementKind
	id                string
	text              string
	icon              string
	style             Style
	positions         []int
	views             []Entity
	focus             []Entity
	navigation        []Entity
	key_binding       ?Action
	key_binding_focus []Entity
	platform_os       string
	key_context       []string
	animation         []Animation
	handlers          []Binding
pub mut:
	children []Element
	end_slot []Element
}

fn label(text string, color Color, small bool) Element {
	return Element{ kind: .label, text: text, style: Style{ color: color, small: small } }
}

fn binding(kind CallbackKind, event Event, owner &WeakEntity) Binding {
	return Binding{ event: event, callback: callback_ref(Callback{ kind: kind, owners: [owner.clone()] }) }
}

pub fn (state State) render() Element {
	mut owned := state
	defer { owned.drop() }
	return Element{ kind: .native_view, views: [owned.view.clone()] }
}

pub fn (selector &ToolchainSelector) render(mut host Host) Element {
	return Element{ kind: .vflex, platform_os: host.platform_os(), key_context: ['ToolchainSelector'], style: Style{ width_rems: 34 }, handlers: [binding(.add_toolchain, .add_action, &selector.identity)], children: [selector.state.clone().render()] }
}

pub fn (delegate &PathBrowserDelegate) render_footer(state ?&AddToolchainState) Element {
	mut loading := false
	mut errors := []SharedText{}
	if mut owner := delegate.footer.upgrade() {
		if value := state {
			if value.kind == .path {
				loading = value.paths[0].input.kind == .resolving
				errors = value.paths[0].error.clone()
			}
		}
		owner.drop()
	}
	mut row := Element{
		kind:     .hflex
		style:    Style{ padding: 1, justify_between: true, gap: 2 }
		children: [Element{
			kind:      .label
			text:      'Select Toolchain Path'
			style:     Style{ color: .muted }
			animation: if loading {
				[Animation{ id: 'select-toolchain-label', duration_seconds: 2, repeating: true, minimum: 0.4, maximum: 0.8, alpha_from_delta: true }]
			} else {
				[]Animation{}
			}
		}]
	}
	if errors.len > 0 { row.children << label(errors[0].text(), .error, false) }
	return Element{ kind: .vflex, children: [Element{ kind: .divider }, row] }
}

pub fn scope_equal(a &ToolchainScope, b &ToolchainScope, mut host Host) bool {
	if a.kind != b.kind { return false }
	if a.kind != .subproject { return true }
	return host.path_equal(&a.roots[0], &b.roots[0]) && a.paths[0].value.text() == b.paths[0].value.text()
}

pub fn (state &AddToolchainState) render(mut host Host) Element {
	mut handlers := []Binding{}
	if mut parent := state.weak.upgrade() {
		handlers << binding(.reset_search, .cancel_action, &state.weak)
		parent.drop()
	}
	handlers << binding(.confirm_toolchain, .confirm_action, &state.identity)
	// todo: These modal styles shouldn't be needed as the modal picker already has `elevation_3`
	// They get duplicated in the middle state of adding a virtual env, but then are needed for this last state
	style := Style{ full_size: true, background: .elevated_surface, border: 1, border_color: .border_variant, rounded_large: true }
	if state.kind == .path {
		return Element{ kind: .vflex, style: style, handlers: handlers, children: [Element{ kind: .native_view, views: [state.paths[0].picker.clone()] }] }
	}
	name_state := &state.names[0]
	mut rows := []Element{}
	for ix in 0 .. 3 {
		mut scope := match ix {
			0 { global_scope() }
			1 { project_scope() }
			else { subproject_scope(&state.worktree_root_path, &state.root_path.path) }
		}
		defer { scope.drop() }
		entry := &name_state.scope_picker.entries[ix]
		selected := scope_equal(&scope, &name_state.scope_picker.selected_scope, mut host)
		rows << Element{
			kind:     .div
			id:       'scope-option-${ix}'
			focus:    [entry.clone()]
			handlers: [Binding{ event: .confirm_action, callback: callback_ref(Callback{ kind: .select_scope, owners: [state.identity.clone()], scopes: [scope.clone()] }) }]
			children: [Element{
				kind:     .list_item
				id:       'scope-${ix}'
				style:    Style{ toggled: selected || host.contains_focused(entry), inset: true, sparse: true }
				children: [Element{
					kind:     .hflex
					style:    Style{ gap: 2 }
					children: [
						label(scope.label(), .normal, false),
						label(scope.description(), .muted, true),
					]
				}]
				handlers: [Binding{ event: .click, callback: callback_ref(Callback{ kind: .select_scope, owners: [state.identity.clone()], scopes: [scope.clone()] }) }]
			}]
		}
	}
	mut focus := state.focus_handle(mut host)
	add_button := Element{ kind: .button, id: 'add-toolchain', text: 'Add', style: Style{ disabled: host.editor_is_empty(&name_state.editor) }, key_binding: .confirm, key_binding_focus: [focus.clone()], handlers: [binding(.confirm_toolchain, .click, &state.identity)] }
	focus.drop()
	content := Element{
		kind:     .vflex
		children: [
			Element{ kind: .hflex, style: Style{ full_width: true, padding: 2, border_bottom: 1, border_color: .border }, children: [Element{ kind: .native_view, views: [name_state.editor.clone()] }] },
			Element{
				kind:     .vflex
				children: [
					Element{ kind: .label, text: 'Scope', style: Style{ small: true, color: .muted, margin_top: 1, margin_left: 2 } },
					Element{ kind: .list, children: rows },
					Element{ kind: .divider },
					Element{ kind: .hflex, style: Style{ padding: 1.5, justify_end: true }, children: [add_button] },
				]
			},
		]
	}
	return Element{ kind: .vflex, style: style, handlers: handlers, children: [Element{ kind: .navigable, navigation: name_state.scope_picker.entries.clone(), children: [content] }] }
}

pub fn (delegate &ToolchainSelectorDelegate) render_match(index int, selected bool, mut host Host) ?Element {
	if index < 0 || index >= delegate.matches.len { return none }
	mat := &delegate.matches[index]
	if mat.candidate_id < 0 || mat.candidate_id >= delegate.candidates.get().len { return none }
	candidate := &(*delegate.candidates.get())[mat.candidate_id]
	display_name := candidate.toolchain.name.text()
	mut path := relativize_path(candidate.toolchain.path.clone(), &delegate.worktree_abs_path_root, host.path_style(&delegate.project), mut host)
	defer { path.drop() }
	mut name_highlights := []int{}
	mut path_highlights := []int{}
	for position in mat.positions {
		if position < display_name.len {
			name_highlights << position
		} else {
			path_highlights << position - display_name.len
		}
	}
	mut row := Element{
		kind:     .list_item
		id:       'toolchain-${index}'
		style:    Style{ inset: true, sparse: true, toggled: selected }
		children: [
			Element{ kind: .highlighted_label, text: display_name, positions: name_highlights },
			Element{ kind: .highlighted_label, text: path.text(), positions: path_highlights, style: Style{ small: true, color: .muted } },
		]
	}
	if candidate.scopes.len > 0 {
		row.end_slot = [Element{ kind: .icon_button, id: 'delete-custom-toolchain-${candidate.toolchain.name.text()}-${candidate.toolchain.path.text()}', icon: 'Trash', handlers: [Binding{ event: .click, callback: callback_ref(Callback{ kind: .delete_toolchain, owners: [delegate.identity.clone()], row_index: index, toolchains: [candidate.toolchain.clone()], scopes: [candidate.scopes[0].clone()] }) }] }]
	}
	return row
}

pub fn (delegate &ToolchainSelectorDelegate) render_footer() Element {
	return Element{
		kind:     .vflex
		style:    Style{ rounded_bottom_medium: true }
		children: [Element{ kind: .divider }, Element{
			kind:     .hflex
			style:    Style{ padding: 1.5, gap: 0.5, justify_end: true }
			children: [
				Element{ kind: .button, id: 'xd', text: delegate.add_toolchain_text.text(), key_binding: .add_toolchain, key_binding_focus: [delegate.focus.clone()], handlers: [Binding{ event: .click, callback: callback_ref(Callback{ kind: .dispatch, action: .add_toolchain }) }] },
				Element{ kind: .button, id: 'select', text: 'Select', key_binding: .confirm, key_binding_focus: [delegate.focus.clone()], handlers: [Binding{ event: .click, callback: callback_ref(Callback{ kind: .dispatch, action: .confirm }) }] },
			]
		}]
	}
}

fn (callback &Callback) matches(identity &WeakEntity) bool {
	if callback.owners.len == 0 { return false }
	mut captured := callback.owners[0].upgrade() or { return false }
	defer { captured.drop() }
	mut current := identity.upgrade() or { return false }
	defer { current.drop() }
	return captured.get().id == current.get().id
}

pub fn (callback &Callback) fire_global(mut host Host) bool {
	if callback.kind == .dispatch {
		host.dispatch_action(callback.action)
		return true
	}
	if callback.kind == .reset_search {
		if mut parent := callback.owners[0].upgrade() {
			host.update_selector(parent.get(), SelectorUpdate{ kind: .reset_search }) or {}
			parent.drop()
		}
		return true
	}
	return false
}

pub fn (callback &Callback) fire_add(mut state AddToolchainState, mut host Host) {
	if callback.fire_global(mut host) { return }
	if !callback.matches(&state.identity) { return }
	match callback.kind {
		.confirm_toolchain { state.confirm_toolchain(mut host) }
		.select_scope { state.select_scope(callback.scopes[0].clone(), mut host) }
		else {}
	}
}

pub fn (callback &Callback) fire_picker(mut delegate ToolchainSelectorDelegate, mut host Host) {
	if callback.fire_global(mut host) { return }
	if callback.kind == .delete_toolchain && callback.matches(&delegate.identity) {
		delegate.delete_toolchain(callback.row_index, &callback.toolchains[0], &callback.scopes[0], mut host)
	}
}

pub fn (callback &Callback) fire_selector(mut selector ToolchainSelector, mut host Host) {
	if callback.kind == .add_toolchain && callback.matches(&selector.identity) {
		selector.handle_add_toolchain(mut host)
	}
}
