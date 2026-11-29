// SPDX-License-Identifier: GPL-3.0-or-later
module gitpanel

// Host snapshots replace GPUI handles, theme globals, and language-model registry
// reads. Rendering owns a declarative tree; callbacks carry stable IDs and owned
// strings instead of borrowing a Rust closure's stack frame.
pub struct UiPoint {
pub mut:
	x f32
	y f32
}

pub struct UiEnvironment implements IClone {
pub mut:
	focused_handle         u64
	context_menu_focused   bool
	active_commit_repo_id  u64
	active_commit_sha      string
	window_width           f32
	buffer_font_family     string = 'monospace'
	buffer_font_fallbacks  []string
	buffer_font_features   []string
	buffer_font_size       f32 = 14
	buffer_font_weight     int = 400
	buffer_line_height     f32 = 1.5
	date_style             string
	commit_model_available bool
	saved_models           []SavedModelSelection
	providers              map[string]ModelProviderSnapshot
	theme                  map[string]string
	git_path_style         string = 'file_name_first'
	file_icons             map[string]string
	folder_icons           map[string]string
	formatted_dates        map[string]string
	pending_focus_toggles  map[u64]bool
	parsed_remotes         map[string]GitRemoteSnapshot
}

pub struct SavedModelSelection implements IClone {
pub:
	provider string
	model    string
}

pub struct ModelProviderSnapshot implements IClone {
pub:
	authenticated bool
	models        []string
}

pub enum TrashCancel {
	trash
	cancel
}

pub struct GitPanelViewOptionsMenuState {
pub mut:
	sort_by   GitPanelSortBy
	group_by  GitPanelGroupBy
	tree_view bool
}

/// Prompts for an optional stash name. Confirming with an empty editor stashes
/// without `--message`, letting git generate its usual "WIP on ..." description.
pub struct StashMessageModal implements IClone {
pub mut:
	message             string
	panel_id            u64
	kind                StashKind
	editor_focus_handle u64
	dismissed           bool
}

pub struct DraggedGitEntryView implements IClone {
pub mut:
	icon         ?string
	filename     string
	entry_count  int
	click_offset UiPoint
}

pub enum GenerateCommitMessageConfigurationTooltip {
	configure_provider
	saved_model_unavailable
}

pub struct GitPanelMessageTooltip implements IClone {
pub mut:
	commit_tooltip ?UiElement
	request_id     u64
	sha            string
	repo_id        u64
	remote_url     string
}

pub struct PanelRepoFooter implements IClone {
pub mut:
	active_repository string
	branch            ?Branch
	head_commit       ?CommitData
	// Getting a GitPanel in previews will be difficult.
	// For now take an option, and do not bind handlers to buttons in previews.
	panel_id         ?u64
	repository_count int = 1
	remote_button    ?UiElement
}

pub struct GitPanelAddon {
pub:
	workspace_id u64
}

pub struct FileHistoryTarget implements IClone {
pub:
	repository Repository
	repo_path  string
}

pub struct GitRemoteSnapshot implements IClone {
pub:
	host  string
	owner string
	repo  string
}

pub struct LogSource implements IClone {
pub:
	kind  string
	value string
}

pub struct UiActionEvent implements IClone {
pub mut:
	action       string
	index        int
	shift        bool
	secondary    bool
	double_click bool
	hovered      bool
	position     UiPoint
	section      Section
	text         string
	data         map[string]string
}

fn ui_label(text string) UiElement { return UiElement{ kind: 'label', text: text } }

fn ui_button(id string, text string, action string) UiElement {
	return UiElement{ kind: 'button', id: id, text: text, action: action }
}

fn ui_menu_item(text string, action string, disabled bool) UiElement {
	return UiElement{ kind: 'menu_item', text: text, action: action, disabled: disabled }
}

fn ui_separator() UiElement { return UiElement{ kind: 'separator' } }

fn ui_toggle(text string, action string, selected bool) UiElement {
	return UiElement{ kind: 'menu_item', text: text, action: action, selected: selected }
}

fn ui_icon(icon string) UiElement { return UiElement{ kind: 'icon', icon: icon } }

fn ui_checkbox(id string, state ToggleState, disabled bool, action string, index int) UiElement {
	return UiElement{
		kind:     'checkbox'
		id:       id
		selected: state == .selected
		disabled: disabled
		action:   action
		data:     {
			'state': state.str()
			'index': index.str()
		}
		styles:   {
			'fill':      'true'
			'elevation': 'surface'
		}
	}
}

// Rust: git_panel.rs:226 StashKind::title
pub fn (kind StashKind) title() string {
	return match kind {
		.all { 'Stash All' }
		.tracked { 'Stash Tracked' }
		.staged { 'Stash Staged' }
	}
}

// Rust: git_panel.rs:234 StashKind::error_action
pub fn (kind StashKind) error_action() string {
	return match kind {
		.all { 'stash' }
		.tracked { 'stash tracked' }
		.staged { 'stash staged' }
	}
}

// Rust: git_panel.rs:252 StashMessageModal::new
pub fn StashMessageModal.new(panel_id u64, kind StashKind, editor_focus_handle u64) StashMessageModal {
	return StashMessageModal{ panel_id: panel_id, kind: kind, editor_focus_handle: editor_focus_handle }
}

// Rust: git_panel.rs:270 StashMessageModal::cancel
pub fn (mut modal StashMessageModal) cancel(mut cx PanelContext) {
	modal.dismissed = true
	cx.emit(HostEffect{ kind: 'dismiss_modal' })
}

// Rust: git_panel.rs:274 StashMessageModal::confirm
pub fn (mut modal StashMessageModal) confirm(mut panel GitPanel, mut cx PanelContext) {
	trimmed := modal.message.trim_space()
	message := if trimmed == '' { ?string(none) } else { ?string(trimmed.clone()) }
	panel.perform_stash(modal.kind, message, mut cx)
	modal.cancel(mut cx)
}

// Rust: git_panel.rs:288 StashMessageModal::focus_handle
pub fn (modal &StashMessageModal) focus_handle() u64 { return modal.editor_focus_handle }

// Rust: git_panel.rs:294 StashMessageModal::render
pub fn (modal &StashMessageModal) render() UiElement {
	return UiElement{
		kind:     'column'
		id:       'stash-message-modal'
		styles:   {
			'width_rem': '34'
			'elevation': '2'
		}
		data:     {
			'key_context': 'StashMessageModal'
			'cancel':      'stash_modal_cancel'
			'confirm':     'stash_modal_confirm'
		}
		children: [
			UiElement{ kind: 'row', children: [ui_icon('git_branch'), ui_label(modal.kind.title())] },
			UiElement{
				kind: 'editor'
				text: modal.message.clone()
				data: {
					'placeholder': 'Optionally provide a stash message'
					'mode':        'single_line'
				}
			},
		]
	}
}

// Rust: git_panel.rs:323 DraggedGitEntryView::render
pub fn (view &DraggedGitEntryView) render() UiElement {
	mut content := UiElement{
		kind:   'row'
		styles: {
			'gap':        '1'
			'padding_x':  '2'
			'padding_y':  '1'
			'rounded':    'large'
			'background': 'background'
		}
	}
	if view.entry_count > 1 {
		content.children << ui_label('${view.entry_count} entries')
	} else {
		if icon := view.icon { content.children << ui_icon(icon.clone()) }
		content.children << ui_label(view.filename.clone())
	}
	return UiElement{
		kind:     'row'
		styles:   {
			'padding_left_px': '${view.click_offset.x + 12}'
			'padding_top_px':  '${view.click_offset.y + 12}'
			'font':            'ui'
		}
		children: [content]
	}
}

// Rust: git_panel.rs:10834 commit_title_exceeds_limit
pub fn commit_title_exceeds_limit(title string, max_length int) bool {
	return max_length > 0 && title.runes().len > max_length
}

// Inspect owning optional state through immutable borrows. Pattern matching an
// owning Option on a mutable receiver transfers its payload in ownership mode;
// Rust's as_ref()/clone() reads must instead retain the original panel value.
fn ui_context_menu_snapshot(p &GitPanel) ?GitPanelContextMenu {
	if menu := p.context_menu { return menu.clone() }
	return none
}

fn ui_workspace_commit_sha_snapshot(p &GitPanel) ?string {
	if sha := p.workspace.active_commit_sha { return sha.clone() }
	return none
}

fn ui_room_snapshot(cx &PanelContext) ?Room {
	if room := cx.room { return room.clone() }
	return none
}
