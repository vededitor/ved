// SPDX-License-Identifier: GPL-3.0-or-later
module agentthreadimport

pub enum StatusIcon {
	none
	warning
	x_circle
}

pub enum FooterKind {
	none
	fetching
	error
}

pub enum ModalAction {
	cancel
	confirm
	select_next
	select_previous
	import_threads
	mouse_down
	row_click
}

pub struct AgentRowView implements Owned {
pub:
	agent_id              string
	index                 int
	list_id               string = 'thread-import-agent'
	checkbox_id           string = 'thread-import-agent-checkbox'
	display_name          string
	icon_path             ?string
	fallback_sparkle      bool
	icon_small            bool = true
	icon_color            UiColor
	label_color           UiColor
	count_label           ?string
	count_label_small     bool    = true
	count_label_color     UiColor = .muted
	status_icon           StatusIcon
	status_icon_color     UiColor
	tooltip               ?string
	checked               bool
	checkbox_disabled     bool
	focused               bool
	disabled              bool
	rounded               bool = true
	sparse_spacing        bool = true
	full_width            bool = true
	gap                   int  = 2
	pulsating             bool
	animation_id          string = 'pulsating-icon'
	animation_duration_ms u64    = 1000
	animation_repeat      bool   = true
	opacity_min           f32    = 0.2
	opacity_max           f32    = 0.6
}

pub struct ModalView implements Owned {
	modal WeakCell[ThreadImportModal]
	focus Handle @[required]
pub:
	root_id                   string = 'thread-import-modal'
	key_context               string = 'ThreadImportModal'
	width_rem                 f32    = 34
	elevation                 int    = 3
	overflow_hidden           bool   = true
	modal_id                  string = 'import-threads'
	headline                  string = 'Import External Agent Threads'
	description               string = 'Import threads from agents like Claude Agent, Codex, and more, whether started in Zed or another client. Choose which agents to include, and their threads will appear in your thread history.'
	dismiss_button            bool   = true
	list_id                   string = 'thread-import-agent-list'
	list_max_height_px        f32    = 320
	list_padding_bottom       int    = 1
	list_scroll_y             bool   = true
	rows                      []AgentRowView
	empty_label               ?string
	empty_label_small         bool    = true
	empty_label_color         UiColor = .muted
	footer_kind               FooterKind
	footer_label              string
	footer_small              bool = true
	footer_color              UiColor
	footer_truncate           bool
	footer_gap                int = 1
	spinner                   bool
	spinner_rotation_argument int    = 3
	button_id                 string = 'import-threads'
	button_label              string = 'Import Threads'
	button_loading            bool
	button_disabled           bool
	key_binding               []Handle
	key_binding_size_px       f32 = 12
}

fn entry_icon(entry &AgentEntry) ?string {
	if icon := entry.icon_path { return icon.clone() }
	return none
}

pub fn render(owner &SharedCell[ThreadImportModal], mut host Host) ModalView {
	mut guard := read_recover(owner)
	defer { guard.drop() }
	modal := guard.get()
	mut rows := []AgentRowView{}
	for i, entry in modal.agent_entries {
		status := modal.agent_import_statuses[entry.agent_id] or { AgentImportStatus{ kind: .loading } }
		selectable := status.is_selectable()
		checked := selectable && entry.agent_id !in modal.unchecked_agents
		disabled := modal.is_importing || !selectable
		count_label := if status.kind == .ready {
			?string(if status.importable_count == 0 {
				'No threads'.to_owned()
			} else {
				'${status.importable_count} threads'
			})
		} else {
			none
		}
		rows << AgentRowView{
			agent_id:          entry.agent_id.clone()
			index:             i
			display_name:      entry.display_name.clone()
			icon_path:         entry_icon(&entry)
			fallback_sparkle:  entry.icon_path == none
			icon_color:        if checked { .muted } else { .disabled }
			label_color:       if checked { .normal } else { .disabled }
			count_label:       count_label
			status_icon:       match status.kind {
				.unsupported { .warning }
				.failed { .x_circle }
				else { .none }
			}
			status_icon_color: if status.kind == .unsupported { .warning } else { .error }
			tooltip:           status.tooltip_text()
			checked:           checked
			checkbox_disabled: status.kind != .ready || disabled
			focused:           modal.selected_index == ?int(i)
			disabled:          disabled
			pulsating:         status.kind == .loading
		}
	}
	mut footer_kind := if modal.is_fetching_sessions {
		FooterKind.fetching
	} else {
		FooterKind.none
	}
	mut footer_label := if modal.is_fetching_sessions {
		'Fetching Agent Threads…'.to_owned()
	} else {
		''.to_owned()
	}
	if failure := modal.last_error {
		footer_kind = .error
		footer_label = failure.clone()
	}
	return ModalView{
		modal:           owner.downgrade()
		focus:           modal.focus_handle()
		rows:            rows
		empty_label:     if modal.agent_entries.len == 0 {
			?string('No external agents available.'.to_owned())
		} else {
			none
		}
		footer_kind:     footer_kind
		footer_label:    footer_label
		footer_color:    if footer_kind == .error { .error } else { .muted }
		footer_truncate: footer_kind == .error
		spinner:         footer_kind == .fetching
		button_loading:  modal.is_importing
		button_disabled: modal.is_importing || modal.agent_entries.len == 0 || !modal.has_checked_selectable_agent()
		key_binding:     host.secondary_confirm_binding()
	}
}

pub fn (view &ModalView) dispatch(action ModalAction, row int, mut host Host) {
	mut owner := view.modal.upgrade() or { return }
	defer { owner.drop() }
	mut guard := write_recover(&owner)
	defer { guard.drop() }
	mut modal := unsafe { guard.get() }
	match action {
		.cancel { modal.cancel(mut host) }
		.confirm { modal.confirm(mut host) }
		.select_next { modal.select_next(mut host) }
		.select_previous { modal.select_previous(mut host) }
		.import_threads { modal.import_threads(mut host) }
		.mouse_down { host.focus(&modal.focus) }
		.row_click {
			if row >= 0 && row < view.rows.len {
				modal.toggle_agent_checked(view.rows[row].agent_id.clone(), mut host)
			}
		}
	}
}
