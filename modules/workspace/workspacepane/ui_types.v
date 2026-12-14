// SPDX-License-Identifier: GPL-3.0-or-later
module workspacepane

// The host renders these primitive UI nodes and calls the V binding dispatchers.
// Pane-specific conditions, ordering, menus, event handlers and drag styling are
// computed here; an adapter never receives an opaque "render pane" operation.
pub struct ContentParams {
pub:
	detail                ?int
	selected              bool
	preview               bool
	deemphasized          bool
	max_title_len         ?int
	truncate_title_middle bool
}

pub struct Tooltip implements IClone {
pub:
	text              string
	meta              string
	action            ?Action
	fallback_focus    ?StrongHandle
	use_current_focus bool
	custom            ?StrongHandle
}

pub enum UiCallback {
	action
	tab_click
	tab_aux_click
	toggle_read_only
	close_item
	pin_item
	unpin_item
	drop_tab
	drop_selection
	drop_entry
	drop_paths
	double_click
	scroll
	drag_move
	navigate_back
	navigate_forward
	menu_operation
}

pub enum MenuOperation {
	close
	close_others
	close_multibuffers
	close_left
	close_right
	close_clean
	close_all
	pin
	unpin
	toggle_read_only
	copy_path
	copy_relative_path
	open_permalink
	copy_permalink
	reveal_file
	reveal_project
	open_terminal
	extra
}

pub struct UiBinding implements IClone {
pub:
	event              string
	callback           UiCallback
	index              int
	item_id            u64
	item               ?Item
	is_pinned          bool
	clear_split        bool
	use_current_length bool
	use_pinned_count   bool
	use_active_index   bool
	pane_target        bool
	optional_target    ?int
	op                 MenuOperation
	action             ?Action
	text               string
	path               ?ProjectPath
	entry_id           u64
	menu_context       ?StrongHandle
}

pub struct DragRule implements IClone {
pub:
	payload_kind string
	group        string
	visible      bool
	tab_index    ?int
	styles       map[string]string
}

pub struct TabMenuSpec implements IClone {
pub:
	pane                 WeakHandle
	item                 Item
	index                int
	item_id              u64
	total_items          int
	has_multibuffers     bool
	has_left             bool
	has_right            bool
	has_clean            bool
	is_pinned            bool
	single_entry         ?u64
	can_toggle_read_only bool
	capability           Capability
	menu_context         StrongHandle
}

pub struct Element implements IClone {
pub mut:
	focus_follows_mouse ?FocusFollowsMouse
	font                ?OpaqueData
	kind                string
	id                  string
	text                string
	styles              map[string]string
	attributes          map[string]string
	children            []Element
	start_children      []Element
	end_children        []Element
	bindings            []UiBinding
	actions             []string
	key_context         []string
	focus               ?StrongHandle
	native              ?StrongHandle
	item                ?Item
	content_params      ?ContentParams
	tooltip             ?Tooltip
	context_menu        ?TabMenuSpec
	menu                ?Menu
	dragged_tab         ?DraggedTab
	drag_rules          []DragRule
	can_drop            ?CanDrop
}

pub struct MenuEntry implements IClone {
pub:
	label     string
	separator bool
	disabled  bool
	action    ?Action
	binding   ?UiBinding
}

pub struct Menu implements IClone {
pub mut:
	entries []MenuEntry
	context ?StrongHandle
}

pub struct UiInput implements IClone {
pub:
	click_count  int
	middle_click bool
	long_click   bool
	action       ?Action
	payload      ?DragPayload
	drag_move    ?DragMove
}

pub struct ResolvedTooltip implements IClone {
pub:
	text     string
	meta     string
	action   ?Action
	focus_id ?u64
	custom   ?StrongHandle
}

pub fn resolve_tooltip(tooltip &Tooltip, window &Window) ResolvedTooltip {
	mut focus := ?u64(none)
	if fallback := tooltip.fallback_focus { focus = fallback.id }
	if tooltip.use_current_focus {
		if current := window.focused { focus = current }
	}
	return ResolvedTooltip{ text: tooltip.text.clone(), meta: tooltip.meta.clone(), action: tooltip.action, focus_id: focus, custom: tooltip.custom }
}

pub fn can_accept_drop(node &Element, payload DragPayload, mut window Window, mut cx Context) bool {
	if callback := node.can_drop { return callback(payload.clone(), mut window, mut cx) }
	return true
}

fn element(kind string, id string) Element { return Element{ kind: kind.clone(), id: id.clone() } }

fn icon_button(id string, icon string, callback &UiBinding, tooltip &Tooltip) Element {
	return Element{
		kind:       'icon_button'
		id:         id.clone()
		attributes: {
			'icon':      icon.clone()
			'icon_size': 'small'
		}
		bindings:   [callback.clone()]
		tooltip:    tooltip.clone()
	}
}

fn (mut menu Menu) separator() { menu.entries << MenuEntry{ separator: true } }

fn (mut menu Menu) entry(label string, action ?Action, binding &UiBinding, disabled bool) {
	menu.entries << MenuEntry{ label: label.clone(), action: action, binding: binding.clone(), disabled: disabled }
}

fn (mut menu Menu) action(label string, action &Action) {
	menu.entry(label, action.clone(), UiBinding{ callback: .action, action: action.clone() }, false)
}

pub fn apply_drag_style(node &Element, payload DragPayload) Element {
	mut result := node.clone()
	for rule in node.drag_rules {
		matches := match payload {
			DraggedTab { rule.payload_kind == 'DraggedTab' }
			DraggedSelection { rule.payload_kind == 'DraggedSelection' }
			ExternalPaths { rule.payload_kind == 'ExternalPaths' }
			EntryDrop { rule.payload_kind == 'ProjectEntryId' }
		}
		if !matches { continue }
		for key, value in rule.styles { result.styles[key] = value.clone() }
		if rule.visible { result.styles['visibility'] = 'visible' }
		if index := rule.tab_index {
			if payload is DraggedTab {
				result.styles['border'] = '0'
				if index < payload.ix {
					result.styles['border_left'] = '2px'
				} else if index > payload.ix {
					result.styles['border_right'] = '2px'
				}
			}
		}
	}
	return result
}
