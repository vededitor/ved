// SPDX-License-Identifier: GPL-3.0-or-later
module remoteconnectionapi
import sync.arc

pub enum ConnectionKind { ssh wsl docker mock }
pub struct RemoteConnectionOptions implements IClone {
pub:
	kind ConnectionKind
	connection_string string
	nickname ?string
	password ?string
	mock_id u64
}
pub fn connection_info(options &RemoteConnectionOptions) ConnectionInfo {
	return match options.kind {
		.ssh { ConnectionInfo{ connection_string: options.connection_string.clone(), nickname: if nickname := options.nickname { ?string(nickname.clone()) } else { ?string(none) } } }
		.wsl { ConnectionInfo{ connection_string: options.connection_string.clone(), is_wsl: true } }
		.docker { ConnectionInfo{ connection_string: options.connection_string.clone(), is_devcontainer: true } }
		.mock { ConnectionInfo{ connection_string: 'mock-${options.mock_id}' } }
	}
}
// This is the imported GPUI Entity interface. A native implementation owns the
// prompt and serializes all methods onto its UI context. Weak handles below
// use real Arc/Weak reference counts and do not keep the prompt alive.
pub interface PromptEntity {
	info() ConnectionInfo
	confirm()
	cancel_connection()
	focus_handle() u64
	set_prompt(text string, tx PasswordSender, cancellation CancellationReceiver)
	set_status(status ?string)
	set_cancellation_tx(tx CancellationSender)
}
pub struct PromptEntityBinding { pub: entity PromptEntity }
pub struct PromptHandle { owner arc.Arc[PromptEntityBinding] }
pub struct WeakPrompt { owner arc.Weak[PromptEntityBinding] }
pub fn prompt_handle(entity PromptEntity) PromptHandle { return PromptHandle{ owner: arc.new(PromptEntityBinding{ entity: entity }) } }
pub fn (handle &PromptHandle) clone() PromptHandle { return PromptHandle{ owner: handle.owner.clone() } }
pub fn (handle &PromptHandle) downgrade() WeakPrompt { return WeakPrompt{ owner: handle.owner.downgrade() } }
pub fn (weak &WeakPrompt) clone() WeakPrompt { return WeakPrompt{ owner: weak.owner.clone() } }
pub fn (weak &WeakPrompt) upgrade() ?PromptHandle { if owner := weak.owner.upgrade() { return PromptHandle{ owner: owner } }; return none }
pub interface ModalUi {
	create_prompt(info ConnectionInfo) PromptHandle
	emit_dismiss(modal_id u64)
}
pub struct RemoteConnectionModal {
pub:
	prompt PromptHandle
	paths []string
	id u64
mut:
	finished_value bool
}
pub fn new_modal(options &RemoteConnectionOptions, paths []string, ui &ModalUi, id u64) RemoteConnectionModal { return RemoteConnectionModal{ prompt: ui.create_prompt(connection_info(options)), paths: paths, id: id } }
pub fn (modal &RemoteConnectionModal) confirm() { modal.prompt.owner.get().entity.confirm() }
pub fn (mut modal RemoteConnectionModal) finished(ui &ModalUi) { modal.finished_value = true; ui.emit_dismiss(modal.id) }
pub fn (mut modal RemoteConnectionModal) dismiss(ui &ModalUi) { modal.prompt.owner.get().entity.cancel_connection(); modal.finished(ui) }
pub fn (modal &RemoteConnectionModal) focus_handle() u64 { return modal.prompt.owner.get().entity.focus_handle() }
pub fn (modal &RemoteConnectionModal) on_before_dismiss() bool { return modal.finished_value }
pub fn (modal &RemoteConnectionModal) fade_out_background() bool { return true }
pub struct SshConnectionHeader {
pub:
	connection_string string
	paths []string
	nickname ?string
	is_wsl bool
	is_devcontainer bool
}
pub struct HeaderView {
pub:
	icon string
	main_label string
	meta_label ?string
	paths []string
	padding_x int = 12
	padding_top int = 8
	padding_bottom int = 4
	gap f32 = 1.5
	rounded_top bool = true
	main_max_width int = 96
	truncate bool = true
}
pub fn (header SshConnectionHeader) render() HeaderView {
	label := if nickname := header.nickname { nickname.clone() } else { header.connection_string.clone() }
	meta := if header.nickname != none { ?string('(${header.connection_string})') } else { ?string(none) }
	return HeaderView{ icon: if header.is_wsl { 'Linux' } else if header.is_devcontainer { 'Box' } else { 'Server' }, main_label: label, meta_label: meta, paths: header.paths }
}
pub struct ModalView {
pub:
	key_context string = 'SshConnectionModal'
	width_rems f32 = 34
	elevation int = 3
	border_width int = 1
	border_color string
	body_color string
	body_border_color string
	focus_handle u64
	header HeaderView
	cancel_label string = 'Cancel'
	cancel_icon string = 'Close'
	cancel_action string = 'dismiss'
	confirm_action string = 'confirm'
	cancel_shortcut_size_px int = 12
	cancel_item_id string = 'li-devcontainer-go-back'
}
pub fn (modal &RemoteConnectionModal) render(theme &Theme) ModalView {
	info := modal.prompt.owner.get().entity.info()
	return ModalView{ border_color: theme.border.clone(), body_color: theme.editor_background.clone(), body_border_color: theme.border_variant.clone(), focus_handle: modal.focus_handle(), header: SshConnectionHeader{ connection_string: info.connection_string, nickname: info.nickname, is_wsl: info.is_wsl, is_devcontainer: info.is_devcontainer, paths: modal.paths.clone() }.render() }
}
