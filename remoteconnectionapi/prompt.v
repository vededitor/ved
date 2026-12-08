// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/remote_connection/src/remote_connection.rs.
module remoteconnectionapi

import sync.arc

pub struct EncryptedPassword implements IClone { pub: ciphertext []u8 }
pub interface PasswordEncryptor { encrypt(plaintext &string) !EncryptedPassword }
pub interface PasswordSender {
mut:
	send(password EncryptedPassword) !
	drop()
}
pub interface CancellationTask { mut: drop() }
pub interface Editor {
	set_masked(masked bool)
	text() string
	clear()
	focus_handle() u64
	render() string
}
pub struct EditorBinding { pub: editor Editor }
pub interface PromptUi {
	focus(handle u64)
	notify(prompt_id u64)
	watch_cancellation(prompt_id u64, generation u64, receiver CancellationReceiver) CancellationTask
	log_debug(message &string)
}
pub struct PromptEnvironment { pub: ui PromptUi encryptor PasswordEncryptor }
pub struct CancellationSender implements Drop {
	flag arc.Atomic[bool]
mut:
	dropped bool
}
pub struct CancellationReceiver implements IClone { flag arc.Atomic[bool] }
pub fn cancellation_channel() (CancellationSender, CancellationReceiver) {
	flag := arc.new_atomic(false)
	return CancellationSender{ flag: flag.clone() }, CancellationReceiver{ flag: flag }
}
pub fn (receiver &CancellationReceiver) clone() CancellationReceiver { return CancellationReceiver{ flag: receiver.flag.clone() } }
pub fn (receiver &CancellationReceiver) is_cancelled() bool { return receiver.flag.load() }
pub fn (mut sender CancellationSender) send() { sender.flag.store(true) }
pub fn (mut sender CancellationSender) drop() {
	if sender.dropped { return }
	sender.dropped = true
	sender.flag.store(true)
	sender.flag.drop()
}
pub struct ConnectionInfo implements IClone {
pub:
	connection_string string
	nickname ?string
	is_wsl bool
	is_devcontainer bool
}
struct PromptData {
	info ConnectionInfo
	editor arc.Arc[EditorBinding]
	environment arc.Arc[PromptEnvironment]
	id u64
mut:
	status_message ?string
	prompt_markdown ?string
	responses []PasswordSender
	watchers []CancellationTask
	prompt_cancellations []CancellationReceiver
	generation u64
	is_password_prompt bool
	is_masked bool = true
}
pub struct RemoteConnectionPrompt implements Drop {
mut:
	data PromptData
	cancellations []CancellationSender
	dropped bool
}
pub fn new_prompt(info ConnectionInfo, editor arc.Arc[EditorBinding], environment arc.Arc[PromptEnvironment], id u64) RemoteConnectionPrompt {
	return RemoteConnectionPrompt{ data: PromptData{ info: info, editor: editor, environment: environment, id: id } }
}
pub fn (mut prompt RemoteConnectionPrompt) drop() {
	if prompt.dropped { return }
	prompt.dropped = true
	if prompt.cancellations.len > 0 { message := 'cancelling remote connection'; prompt.data.environment.get().ui.log_debug(&message) }
	prompt.cancellations.clear()
	unsafe { prompt.cancellations.free() }
	prompt.data.responses.clear()
	prompt.data.watchers.clear()
	prompt.data.prompt_cancellations.clear()
	prompt.data.editor.drop()
	prompt.data.environment.drop()
	if nickname := prompt.data.info.nickname { unsafe { nickname.free() } }
	if status := prompt.data.status_message { unsafe { status.free() } }
	if markdown := prompt.data.prompt_markdown { unsafe { markdown.free() } }
	unsafe {
		prompt.data.info.connection_string.free()
		prompt.data.responses.free()
		prompt.data.watchers.free()
		prompt.data.prompt_cancellations.free()
	}
}
pub fn (mut prompt RemoteConnectionPrompt) set_cancellation_tx(tx CancellationSender) { prompt.cancellations.clear(); prompt.cancellations << tx }
pub fn (mut prompt RemoteConnectionPrompt) set_prompt(text string, tx PasswordSender, cancellation CancellationReceiver) {
	is_yes_no := text.contains('yes/no')
	prompt.data.is_password_prompt = !is_yes_no
	prompt.data.is_masked = !is_yes_no
	prompt.data.editor.get().editor.set_masked(!is_yes_no)
	prompt.data.prompt_markdown = text
	prompt.data.responses.clear()
	prompt.data.responses << tx
	prompt.data.watchers.clear()
	prompt.data.prompt_cancellations.clear()
	prompt.data.generation++
	prompt.data.watchers << prompt.data.environment.get().ui.watch_cancellation(prompt.data.id, prompt.data.generation, cancellation.clone())
	prompt.data.prompt_cancellations << cancellation
	prompt.data.status_message = none
	prompt.data.environment.get().ui.focus(prompt.data.editor.get().editor.focus_handle())
	prompt.data.environment.get().ui.notify(prompt.data.id)
}
// Native cancellation tasks dispatch this on the UI thread. The generation
// additionally protects a replacement prompt from a queued stale callback.
pub fn (mut prompt RemoteConnectionPrompt) cancel_prompt_generation(generation u64) {
	if generation != prompt.data.generation { return }
	prompt.data.prompt_markdown = none
	prompt.data.responses.clear()
	prompt.data.environment.get().ui.notify(prompt.data.id)
}
pub fn (mut prompt RemoteConnectionPrompt) poll_prompt_cancellation() {
	if prompt.data.prompt_cancellations.len > 0 && prompt.data.prompt_cancellations[0].is_cancelled() { prompt.cancel_prompt_generation(prompt.data.generation) }
}
pub fn (mut prompt RemoteConnectionPrompt) set_status(status ?string) { prompt.data.status_message = status; prompt.data.environment.get().ui.notify(prompt.data.id) }
pub fn (mut prompt RemoteConnectionPrompt) confirm() {
	if prompt.data.responses.len == 0 { return }
	mut sender := prompt.data.responses.pop()
	defer { drop_owned(sender) }
	prompt.data.prompt_markdown = none
	prompt.data.watchers.clear()
	prompt.data.prompt_cancellations.clear()
	prompt.data.status_message = 'Connecting'
	password := prompt.data.editor.get().editor.text()
	if secure := prompt.data.environment.get().encryptor.encrypt(&password) { sender.send(secure) or {} }
	prompt.data.editor.get().editor.clear()
}
pub fn (mut prompt RemoteConnectionPrompt) toggle_mask() {
	prompt.data.is_masked = !prompt.data.is_masked
	prompt.data.editor.get().editor.set_masked(prompt.data.is_masked)
	prompt.data.environment.get().ui.focus(prompt.data.editor.get().editor.focus_handle())
	prompt.data.environment.get().ui.notify(prompt.data.id)
}
pub fn (mut prompt RemoteConnectionPrompt) cancel_connection() {
	if prompt.cancellations.len > 0 { mut sender := prompt.cancellations.pop(); sender.send(); message := 'cancelling remote connection'; prompt.data.environment.get().ui.log_debug(&message) }
}
pub fn (prompt &RemoteConnectionPrompt) generation() u64 { return prompt.data.generation }
pub fn (prompt &RemoteConnectionPrompt) has_prompt() bool { return prompt.data.responses.len > 0 }
pub fn (prompt &RemoteConnectionPrompt) is_masked() bool { return prompt.data.is_masked }
pub fn (prompt &RemoteConnectionPrompt) focus_handle() u64 { return prompt.data.editor.get().editor.focus_handle() }
pub struct Theme {
pub:
	font_family string
	font_size f32
	editor_foreground string
	selection_background string
	editor_background string
	border string
	border_variant string
}
pub struct PromptView {
pub:
	key_context string = 'PasswordPrompt'
	padding int = 2
	full_size bool = true
	markdown ?string
	editor string
	font_family string
	font_size f32
	font_ligatures bool
	foreground string
	background string = 'transparent'
	selection_background string
	mask_button bool
	mask_icon string
	mask_tooltip string
	mask_action string = 'toggle_mask'
	caps_lock_warning bool
	caps_lock_text string = 'Caps lock is on.'
	status ?string
	status_spinner string = 'LoadCircle'
	spinner_rotation_seconds int = 2
}
pub fn (prompt &RemoteConnectionPrompt) render(theme &Theme, caps_lock bool) PromptView {
	visible := prompt.data.responses.len > 0
	return PromptView{ markdown: if value := prompt.data.prompt_markdown { ?string(value.clone()) } else { ?string(none) }, editor: if visible { prompt.data.editor.get().editor.render() } else { '' }, font_family: theme.font_family.clone(), font_size: theme.font_size, foreground: theme.editor_foreground.clone(), selection_background: theme.selection_background.clone(), mask_button: visible && prompt.data.is_password_prompt, mask_icon: if prompt.data.is_masked { 'Eye' } else { 'EyeOff' }, mask_tooltip: if prompt.data.is_masked { 'Toggle to Unmask Password' } else { 'Toggle to Mask Password' }, caps_lock_warning: visible && caps_lock, status: if value := prompt.data.status_message { ?string('${value}…') } else { ?string(none) } }
}
