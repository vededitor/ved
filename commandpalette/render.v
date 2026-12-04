// SPDX-License-Identifier: GPL-3.0-or-later
module commandpalette

// The source actions! macro defines the zero-field RemoveSelected action.
pub struct RemoveSelected {}

pub struct RemoveSelectedHandler implements Owned {
	palette WeakPalette
}

pub fn (handler &RemoveSelectedHandler) invoke() {
	if palette := handler.palette.upgrade() {
		palette.remove_selected()
		drop_owned(palette)
	}
}

pub struct PalettePlan implements Owned {
pub:
	vertical_flex      bool   = true
	key_context        string = 'CommandPalette'
	picker             Picker
	on_remove_selected RemoveSelectedHandler
}

pub fn (palette &Palette) render() PalettePlan {
	return PalettePlan{ picker: palette.picker(), on_remove_selected: RemoveSelectedHandler{ palette: palette.downgrade() } }
}

pub struct HistoryButton implements Owned {
pub:
	index                         int
	id                            string = 'command-history'
	debug_selector                string
	group                         string = 'command-history-button'
	button_id                     string = 'remove-command-history'
	aria_label                    string = 'Remove from Command History'
	tooltip                       string = 'Remove from Command History'
	tooltip_remove_selected       bool   = true
	row_horizontal                bool   = true
	icons_relative                bool   = true
	history_icon                  string = 'HistoryRerun'
	history_muted                 bool   = true
	history_small                 bool   = true
	history_hidden_on_group_hover bool   = true
	close_icon                    string = 'Close'
	close_small                   bool   = true
	close_absolute                bool   = true
	close_inset_zero              bool   = true
	close_visible_on_group_hover  bool   = true
mut:
	host         HostOwner
	picker       WeakPicker
	command_name string
}

pub fn (picker &Picker) render_history_button(index int, command_name string) HistoryButton {
	return HistoryButton{ index: index, debug_selector: 'command-history-${index}', host: picker.owner.get().host.clone(), picker: picker.downgrade(), command_name: command_name }
}

pub fn (button &HistoryButton) mouse_down_left() {
	h := button.host.get()
	h.stop_propagation(&h.native)
	h.prevent_default(&h.native)
}

pub fn (button &HistoryButton) mouse_up_right() {
	h := button.host.get()
	h.stop_propagation(&h.native)
	h.prevent_default(&h.native)
}

pub fn (button &HistoryButton) click() {
	if picker := button.picker.upgrade() {
		h := button.host.get()
		h.prevent_default(&h.native)
		task := picker.remove_command_history(button.command_name.clone())
		h.detach(task)
		drop_owned(picker)
	}
}

pub struct MatchRow implements Owned {
pub:
	index                     int
	inset                     bool = true
	sparse                    bool = true
	selected                  bool
	width_full                bool = true
	padding_y_px              f32  = 1
	justify_between           bool = true
	gap                       f32  = 2
	label                     string
	positions                 []int
	truncate                  bool = true
	trailing_flex_shrink_zero bool = true
	trailing_gap              f32  = 2
	key_binding               KeyBinding
	history                   []HistoryButton
}

struct RenderSnapshot implements Owned {
	command   Command
	focus     Entity
	positions []int
}

fn (picker &Picker) row_snapshot(index int, selected bool) []RenderSnapshot {
	guard := picker.owner.get().borrow_mut()
	mut result := []RenderSnapshot{}
	if selected {
		if command := guard.data.selected_command() {
			result << RenderSnapshot{ command: command.clone(), focus: guard.data.previous_focus.clone() }
		}
	} else if index >= 0 && index < guard.data.matches.len {
		matching := &guard.data.matches[index]
		candidate := matching.candidate_id
		if candidate >= 0 && candidate < guard.data.commands.len {
			result << RenderSnapshot{ command: guard.data.commands[candidate].clone(), focus: guard.data.previous_focus.clone(), positions: matching.positions.clone() }
		}
	}
	drop_owned(guard)
	return result
}

pub fn (picker &Picker) render_match(index int, selected bool) ?MatchRow {
	mut snapshots := picker.row_snapshot(index, false)
	if snapshots.len == 0 { return none }
	snapshot := snapshots.pop()
	h := picker.owner.get().host.get()
	binding := h.key_binding(&h.native, snapshot.command.action(), &snapshot.focus)
	mut history := []HistoryButton{}
	if snapshot.command.usage != none {
		history << picker.render_history_button(index, snapshot.command.name.clone())
	}
	result := MatchRow{ index: index, selected: selected, label: snapshot.command.name.clone(), positions: snapshot.positions.clone(), key_binding: binding, history: history }
	drop_owned(snapshot)
	return result
}

pub struct FooterButton implements Owned {
pub:
	id                    string
	label                 string
	key_binding           KeyBinding
	key_binding_size_px   f32  = 12
	convert_pixels_to_rem bool = true
mut:
	host   HostOwner
	action UiAction
}

pub fn (button &FooterButton) click() {
	h := button.host.get()
	action := h.make_action(&h.native, UiActionRequest{ kind: button.action })
	h.dispatch(&h.native, action)
}

pub struct Footer implements Owned {
pub:
	horizontal_flex   bool   = true
	width_full        bool   = true
	padding           f32    = 1.5
	gap               f32    = 1
	justify_end       bool   = true
	border_top_px     f32    = 1
	border_color      string = 'border_variant'
	keybinding_button FooterButton
	run_button        FooterButton
}

pub fn (picker &Picker) render_footer() ?Footer {
	mut snapshots := picker.row_snapshot(0, true)
	if snapshots.len == 0 { return none }
	snapshot := snapshots.pop()
	host := &picker.owner.get().host
	h := host.get()
	keybind := h.key_binding(&h.native, snapshot.command.action(), &snapshot.focus)
	secondary := h.control_binding(&h.native, .secondary_confirm, &snapshot.focus)
	confirm := h.control_binding(&h.native, .confirm, &snapshot.focus)
	result := Footer{
		keybinding_button: FooterButton{
			id:          if keybind.present { 'change' } else { 'add' }
			label:       if keybind.present {
				'Change Keybinding…'
			} else {
				'Add Keybinding…'
			}
			key_binding: secondary
			host:        host.clone()
			action:      .secondary_confirm
		}
		run_button:        FooterButton{ id: 'run-action', label: 'Run', key_binding: confirm, host: host.clone(), action: .confirm }
	}
	drop_owned(snapshot)
	return result
}
