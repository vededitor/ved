module gitcommitmodal

import sync.arc

// nate: It is a pain to get editors to size correctly and not overflow.
//
// this can get replaced with a simple flex layout with more time/a more thoughtful approach.
pub struct ModalContainerProperties {
pub:
	modal_width f32
	editor_height f32 = 300
	footer_height f32 = 24
	container_padding f32 = 5
	modal_border_radius f32 = 12
}

pub fn new_properties(preferred_char_width int, em_width ?f32) ModalContainerProperties {
	// Calculate width based on character width
	mut width := f32(460)
	if em := em_width { width = f32(preferred_char_width) * em + 10 }
	return ModalContainerProperties{modal_width: width}
}

pub fn (properties &ModalContainerProperties) editor_border_radius() f32 {
	return properties.modal_border_radius - properties.container_padding / 2
}

pub enum ForceMode { amend commit }
pub enum CommandKind { none commit click_commit amend toggle_amend signoff skip_hooks generate_message branch increase_font decrease_font reset_font focus_editor cancel }
pub struct PanelIdentity { pub: id u64 }
pub struct DockIdentity { pub: id u64 }

pub struct RestoreDock {
pub:
	dock arc.Weak[DockIdentity]
	is_open bool
	active_index ?int
}

pub struct CommitOptions {
pub:
	amend bool
	signoff bool
	no_verify bool
}

pub struct PanelSnapshot {
pub:
	amend_pending bool
	signoff_enabled bool
	skip_hooks_enabled bool
	has_previous_commit bool
	can_commit bool
	tooltip string
	commit_label string = 'Commit'
	branch ?string
	co_authors []string
	generate_button bool
	is_generating bool
	commit_message string
	suggested_message ?string
	font_size f32 = 14
}

// Missing GitPanel/Workspace methods are typed host calls. UI code below owns
// every decision; the host supplies repository I/O and native focus/dock work.
pub interface Backend {]
	mut:
	set_modal_open(open bool)
	set_amend_pending(enabled bool)
	load_last_commit_message()
	load_local_committer()
	open_git_panel()
	toggle_modal()
	toggle_amend_pending()
	restore_dock(id u64, active_index ?int, open bool) !
	commit(focus u64) bool
	amend(focus u64) bool
	commit_changes(options CommitOptions)
	toggle_signoff()
	toggle_skip_hooks()
	change_font_size(direction int)
	generate_commit_message()
}

pub struct CommitModal {
pub:
	git_panel arc.Arc[PanelIdentity]
	restore_dock RestoreDock
	properties ModalContainerProperties
pub mut:
	commit_message string
	placeholder string
	commit_editor_focus u64
	branch_focused bool
	branch_deployed bool
	menu_focused bool
	menu_deployed bool
	dismissed bool
	focus_requested bool
	telemetry []string
	errors []string
}

pub struct Node {
pub:
	kind string
	id string
	text string
	style string
	tooltip string
	disabled bool
	selected bool
	width f32
	height f32
	radius f32
	action CommandKind
	children []Node
}

pub fn (modal &CommitModal) focus_handle() u64 { return modal.commit_editor_focus }

pub fn (mut modal CommitModal) on_before_dismiss(mut backend Backend) bool { return restore_modal_dock(mut modal, mut backend) }

fn restore_modal_dock(mut modal CommitModal, mut backend Backend) bool {
	backend.set_modal_open(false)
	if dock := modal.restore_dock.dock.upgrade() {
		backend.restore_dock(dock.get().id, modal.restore_dock.active_index, modal.restore_dock.is_open) or { modal.errors << err.msg() }
	}
	return true
}


pub fn register() []CommandKind { return [.commit, .amend] }

pub fn toggle(panel_present bool, force_mode ?ForceMode, snapshot &PanelSnapshot, mut backend Backend) bool {
	if !panel_present { return false }
	if mode := force_mode {
		match mode {
			.amend { if snapshot.has_previous_commit && !snapshot.amend_pending { backend.set_amend_pending(true); backend.load_last_commit_message() } }
			.commit { if snapshot.amend_pending { backend.set_amend_pending(false) } }
		}
	}
	backend.set_modal_open(true)
	backend.load_local_committer()
	backend.open_git_panel()
	backend.toggle_modal()
	return true
}

pub fn new_modal(panel arc.Arc[PanelIdentity], restore RestoreDock, snapshot &PanelSnapshot, focus u64, em_width ?f32, mut backend Backend) CommitModal {
	backend.set_modal_open(true)
	mut placeholder := ''
	if snapshot.commit_message == '' { if suggested := snapshot.suggested_message { placeholder = suggested.clone() } }
	return CommitModal{git_panel: panel restore_dock: restore properties: new_properties(50, em_width) commit_message: snapshot.commit_message.clone() placeholder: placeholder commit_editor_focus: focus}
}

pub fn (mut modal CommitModal) on_focus_out() {
	if !modal.branch_focused && !modal.menu_focused { modal.dismissed = true }
}

pub fn (modal &CommitModal) commit_editor_element(snapshot &PanelSnapshot) Node {
	return Node{kind: 'editor' text: modal.commit_message.clone() tooltip: modal.placeholder.clone() style: 'git-commit-editor font-size-${snapshot.font_size} selection-synchronized-with-panel'}
}

pub fn (modal &CommitModal) render_commit_editor(line_height f32, snapshot &PanelSnapshot) Node {
	// magic number for editor not to overflow the container??
	extra_space_hack := f32(1.5) * line_height
	return Node{kind: 'column' height: modal.properties.editor_height + 9 + extra_space_hack radius: modal.properties.editor_border_radius() style: 'full-width flex-none overflow-hidden px-6 pt-3 pb-6' children: [Node{kind: 'editor-container' height: modal.properties.editor_height style: 'full-width' children: [modal.commit_editor_element(snapshot)]}]}
}

pub fn (modal &CommitModal) render_git_commit_menu(id string, disabled bool, snapshot &PanelSnapshot) Node {
	mut entries := []Node{}
	if snapshot.has_previous_commit { entries << Node{kind: 'toggle-entry' text: 'Amend' selected: snapshot.amend_pending action: .toggle_amend} }
	entries << Node{kind: 'toggle-entry' text: 'Signoff' selected: snapshot.signoff_enabled action: .signoff}
	entries << Node{kind: 'toggle-entry' text: 'Skip Hooks' selected: snapshot.skip_hooks_enabled action: .skip_hooks tooltip: 'git commit --no-verify' style: 'documentation-left'}
	return Node{kind: 'popover' id: id style: 'top-right offset-y-2 rounded-right' disabled: disabled selected: modal.menu_deployed children: entries}
}

pub fn (modal &CommitModal) render_footer(snapshot &PanelSnapshot, cancel_keybinding ?string) Node {
	branch := snapshot.branch or { '<no branch>' }
	mut left := [Node{kind: 'popover' id: 'popover-button' text: branch.clone() tooltip: 'Switch Branch' style: 'GitBranch small placeholder bottom-left offset-y-minus-2' action: .branch}]
	if snapshot.generate_button { left << Node{kind: 'generate-message' action: .generate_message} }
	for author in snapshot.co_authors { left << Node{kind: 'co-author' text: author.clone()} }
	mut right := []Node{}
	if keybinding := cancel_keybinding { right << Node{kind: 'keybinding-hint' text: '${keybinding} Cancel' style: 'editor-background' action: .cancel} }
	command := 'git commit${if snapshot.amend_pending { ' --amend' } else { '' }}${if snapshot.signoff_enabled { ' --signoff' } else { '' }}${if snapshot.skip_hooks_enabled { ' --no-verify' } else { '' }}'
	tooltip := if snapshot.can_commit { '${snapshot.tooltip}\n${command}' } else { snapshot.tooltip.clone() }
	right << Node{kind: 'split-button' children: [Node{kind: 'button' id: 'split-button-left-${snapshot.commit_label}' text: snapshot.commit_label.clone() style: 'rounded-left modal-surface compact small-label' disabled: !snapshot.can_commit tooltip: tooltip action: .click_commit}, modal.render_git_commit_menu('split-button-right-${snapshot.commit_label}', snapshot.is_generating, snapshot)]}
	return Node{kind: 'row' id: 'commit_editor_footer' style: 'full-width gap-1 flex-none justify-between' height: modal.properties.footer_height children: [Node{kind: 'row' style: 'gap-1 flex-shrink overflow-x-hidden' children: left}, Node{kind: 'row' style: 'gap-4' children: right}]}
}

pub fn (mut modal CommitModal) dismiss(amend_pending bool, mut backend Backend) {
	if amend_pending { backend.set_amend_pending(false) } else { modal.dismissed = true }
}

pub fn (mut modal CommitModal) on_commit(amend_pending bool, mut backend Backend) {
	if backend.commit(modal.focus_handle()) {
		modal.telemetry << if amend_pending { 'Git Amended:Git Modal' } else { 'Git Committed:Git Modal' }
		modal.dismissed = true
	}
}

pub fn (mut modal CommitModal) click_commit(options CommitOptions, mut backend Backend) {
	modal.telemetry << 'Git Committed:Git Modal'
	backend.commit_changes(options)
	modal.dismissed = true
}

pub fn (mut modal CommitModal) on_toggle_skip_hooks(mut backend Backend) { backend.toggle_skip_hooks() }
pub fn (mut modal CommitModal) on_amend(mut backend Backend) {
	if backend.amend(modal.focus_handle()) { modal.telemetry << 'Git Amended:Git Modal'; modal.dismissed = true }
}
pub fn (mut modal CommitModal) toggle_branch_selector() {
	if modal.branch_focused { modal.focus_requested = true } else { modal.branch_deployed = !modal.branch_deployed }
}
pub fn (mut modal CommitModal) increase_font_size(mut backend Backend) { backend.change_font_size(1) }
pub fn (mut modal CommitModal) decrease_font_size(mut backend Backend) { backend.change_font_size(-1) }
pub fn (mut modal CommitModal) reset_font_size(mut backend Backend) { backend.change_font_size(0) }

pub fn (modal &CommitModal) render(line_height f32, max_title_length int, disable_ai bool, snapshot &PanelSnapshot, cancel_keybinding ?string) Node {
	title := modal.commit_message.all_before('\n')
	title_exceeds_limit := max_title_length > 0 && title.runes().len > max_title_length
	mut children := [modal.render_commit_editor(line_height, snapshot)]
	if title_exceeds_limit { children << Node{kind: 'warning' text: 'Commit message title exceeds ${max_title_length}-character limit.' style: 'absolute bottom-48 full-width py-1 px-2 gap-1 centered Warning xsmall small-label'} }
	children << modal.render_footer(snapshot, cancel_keybinding)
	return Node{kind: 'modal' id: 'commit-modal' width: modal.properties.modal_width radius: modal.properties.modal_border_radius style: 'GitCommit min-height-448 padding-${modal.properties.container_padding} elevation-3 overflow-hidden flex-none relative elevated-surface border ${if disable_ai { 'ai-action-disabled' } else { 'ai-action-enabled' }}' children: [Node{kind: 'column' id: 'editor-container' style: 'cursor-text p-2 flex-1 gap-2 justify-between overflow-hidden editor-background border-${if title_exceeds_limit { 'warning' } else { 'variant' }}' radius: modal.properties.editor_border_radius() action: .focus_editor children: children}]}
}

pub fn (mut modal CommitModal) dispatch(action CommandKind, snapshot &PanelSnapshot, disable_ai bool, mut backend Backend) {
	match action {
		.none {}
		.click_commit { modal.click_commit(CommitOptions{amend: snapshot.amend_pending signoff: snapshot.signoff_enabled no_verify: snapshot.skip_hooks_enabled}, mut backend) }
		.toggle_amend { backend.toggle_amend_pending() }
		.commit { modal.on_commit(snapshot.amend_pending, mut backend) }
		.amend { modal.on_amend(mut backend) }
		.signoff { backend.toggle_signoff() }
		.skip_hooks { modal.on_toggle_skip_hooks(mut backend) }
		.generate_message { if !disable_ai { backend.generate_commit_message() } }
		.branch { modal.toggle_branch_selector() }
		.increase_font { modal.increase_font_size(mut backend) }
		.decrease_font { modal.decrease_font_size(mut backend) }
		.reset_font { modal.reset_font_size(mut backend) }
		.focus_editor { modal.focus_requested = true }
		.cancel { modal.dismiss(snapshot.amend_pending, mut backend) }
	}
}
