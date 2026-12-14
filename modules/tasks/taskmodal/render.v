// SPDX-License-Identifier: GPL-3.0-or-later
module taskmodal

import sync.arc

pub const max_tags_line_len = 30
pub struct IconSpec {
pub:
	name string
	path ?string
	muted bool = true
	small bool = true
	bolt_indicator bool
	indicator_small bool = true
	indicator_border_transparent bool = true
}
pub struct DeleteButton implements Drop {
pub:
	id string = 'delete'
	icon string = 'Close'
	square bool = true
	muted bool = true
	button_size_none bool = true
	icon_xsmall bool = true
	tooltip string = 'Delete from Recent Tasks'
pub mut:
	handler DeleteHandler
}
@[markused]
fn (mut button DeleteButton) drop() { button.handler.drop() }
pub struct DeleteHandler implements Drop {
pub:
	candidate_index int
pub mut:
	picker arc.Weak[NativeHandle]
}
pub fn (handler &DeleteHandler) invoke(mut host Host) bool {
	owner := handler.picker.upgrade() or { return false }
	host.dispatch_delete(DeleteCommand{owner: owner, candidate_index: handler.candidate_index})
	return true
}
@[markused]
fn (mut handler DeleteHandler) drop() { handler.picker.drop() }
pub struct DeleteCommand {
pub:
	owner arc.Arc[NativeHandle]
	candidate_index int
}
pub fn (command &DeleteCommand) apply(mut delegate TasksModalDelegate, mut host Host) {
	host.stop_propagation(); host.prevent_default()
	delegate.delete_previously_used(command.candidate_index, mut host)
	last := delegate.last_used_candidate_index or { 0 }
	delegate.last_used_candidate_index = if last > 0 { ?int(last - 1) } else { ?int(none) }
	host.refresh_picker(command.owner.get().id)
}
pub struct MatchRow {
pub:
	id string
	inset bool = true
	sparse bool = true
	selected bool
	icons []IconSpec
	tooltip ?string
	text string
	highlight_positions []int
	default_text_color bool = true
	tags string
	end_slot_horizontal bool = true
	end_slot_gap_1 bool = true
	end_slot_flex_none bool = true
	history_icon bool
	history_muted bool = true
	history_small bool = true
	history_placeholder_vertical bool = true
	history_placeholder_flex_none bool = true
	history_placeholder_small_rems bool = true
	delete_on_hover []DeleteButton
}
pub fn (delegate &TasksModalDelegate) render_match(index int, selected bool, picker arc.Weak[NativeHandle], mut host Host) ?MatchRow {
	if !delegate.candidates_loaded || index < 0 || index >= delegate.matches.len { return none }
	hit := &delegate.matches[index]
	if hit.candidate_id < 0 || hit.candidate_id >= delegate.candidates.len { return none }
	candidate := &delegate.candidates[hit.candidate_id]
	template := &candidate.task.value.original_task
	display_label := candidate.task.display_label()
	mut tooltip := if *display_label != template.label || candidate.source.kind == .user_input { candidate.task.value.resolved_label.clone() } else { ''.to_owned() }
	if candidate.task.value.resolved.command_label != candidate.task.value.resolved_label {
		if !rust_whitespace_only(&tooltip) { tooltip += '\n' }
		tooltip += candidate.task.value.resolved.command_label
	}
	mut tag_labels := []string{}
	if template.tags.len > 0 {
		tooltip += '\n'
		for tag in template.tags { tooltip += '\n#${tag}'; tag_labels << '#${tag}' }
	}
	mut tooltip_label := ?string(none)
	if !rust_whitespace_only(&tooltip) { tooltip_label = tooltip }
	mut icons := []IconSpec{}
	match candidate.source.kind {
		.user_input { icons << IconSpec{name: 'Terminal'} }
		.abs_path { icons << IconSpec{name: 'Settings'} }
		.worktree { icons << IconSpec{name: 'FileTree'} }
		.lsp, .language {
			lower := host.unicode_lowercase(&candidate.source.name)
			if path := host.icon_for_language(&lower) { icons << IconSpec{path: path, bolt_indicator: candidate.source.kind == .lsp} }
		}
	}
	recent := if divider := delegate.divider_index { index <= divider } else { false }
	mut delete_buttons := []DeleteButton{}
	if candidate.source.kind == .user_input || recent { delete_buttons << DeleteButton{handler: DeleteHandler{picker: picker.clone(), candidate_index: hit.candidate_id}} }
	tags := tag_labels.join(' ')
	return MatchRow{id: 'tasks-modal-${index}', selected: selected, icons: icons, tooltip: tooltip_label, text: hit.text.clone(), highlight_positions: hit.positions.clone(), tags: host.truncate_and_trailoff(&tags, max_tags_line_len), history_icon: recent, delete_on_hover: delete_buttons}
}
pub enum FooterActionKind { rerun confirm_input secondary_confirm confirm }
pub struct FooterAction implements Copy {
pub:
	kind FooterActionKind
	secondary bool
}
pub struct FooterButton {
pub:
	id string
	label string
	action FooterAction
	key_binding []arc.Arc[NativeHandle]
}
pub fn (button &FooterButton) invoke(mut host Host) { host.dispatch_footer(button.action) }
pub struct Footer {
pub:
	horizontal bool = true
	w_full bool = true
	p_1p5 bool = true
	justify_between bool = true
	border_t_1 bool = true
	border_variant bool = true
	left []FooterButton
	left_placeholder_horizontal bool = true
	right FooterButton
}
fn footer_button(id string, label string, action FooterAction, mut host Host) FooterButton {
	mut binding := []arc.Arc[NativeHandle]{}
	if value := host.key_binding(action) { binding << value }
	return FooterButton{id: id, label: label, action: action, key_binding: binding}
}
pub fn (delegate &TasksModalDelegate) render_footer(mut host Host) ?Footer {
	recent := if divider := delegate.divider_index { divider >= delegate.selected } else { false }
	modifiers := host.current_modifiers()
	status := host.inventory_status(delegate.task_store.get().id)
	if !status.available { return none }
	mut left := []FooterButton{}
	if status.has_last { left << footer_button('edit-current-task', 'Rerun Last Task', FooterAction{kind: .rerun}, mut host) }
	mut right := []FooterButton{}
	// Footer visibility intentionally tests the untrimmed prompt. Whitespace-only
	// input can display the button while spawn_oneshot declines to run it.
	if (modifiers.alt || delegate.matches.len == 0) && delegate.prompt.get().len > 0 {
		label := if modifiers.secondary { 'Spawn Oneshot Without History' } else { 'Spawn Oneshot' }
		right << footer_button('spawn-onehshot', label, FooterAction{kind: .confirm_input, secondary: modifiers.secondary}, mut host)
	} else if modifiers.secondary {
		label := if recent { 'Rerun Without History' } else { 'Spawn Without History' }
		right << footer_button('spawn', label, FooterAction{kind: .secondary_confirm}, mut host)
	} else {
		label := if recent { 'Rerun' } else { 'Spawn' }
		right << footer_button('spawn', label, FooterAction{kind: .confirm}, mut host)
	}
	return Footer{left: left, right: right.pop()}
}
