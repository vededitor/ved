// SPDX-License-Identifier: Apache-2.0
module linuxplatform

@[markused]
pub fn (mut command Command) drop() {
	command.resource.drop()
	command.graphical_environments.clear()
	command.program.drop()
	command.arguments.clear()
	command.environment.drop()
	unsafe {
		command.graphical_environments.free()
		command.arguments.free()
		command.activation_tokens.free()
	}
}

@[markused]
pub fn (mut call Call) drop() {
	call.subjects.clear()
	call.guards.clear()
	call.commons.clear()
	call.loops.clear()
	call.path.drop()
	call.environment.drop()
	call.startup.drop()
	call.command.drop()
	call.notification.drop()
	call.callback.drop()
	unsafe {
		call.subjects.free()
		call.text.free()
		call.other.free()
		call.strings.free()
		call.bytes.free()
		call.guards.free()
		call.commons.free()
		call.loops.free()
	}
}

@[markused]
pub fn (mut options PathPromptOptions) drop() {
	unsafe { options.prompts.free() }
}

@[markused]
pub fn (mut menu Menu) drop() {
	menu.items.clear()
	unsafe {
		menu.items.free()
		menu.title.free()
	}
}

@[markused]
pub fn (mut item MenuItem) drop() {
	item.action.drop()
	item.children.clear()
	unsafe {
		item.children.free()
		item.label.free()
	}
}

@[markused]
pub fn (mut params WindowParams) drop() { params.native.drop() }

@[markused]
pub fn (mut item ClipboardItem) drop() {
	item.native.drop()
	unsafe { item.text.free() }
}

@[markused]
pub fn (mut notification Notification) drop() {
	notification.native.drop()
	unsafe {
		notification.tag.free()
		notification.title.free()
		notification.body.free()
	}
}

@[markused]
pub fn (mut event CallbackEvent) drop() {
	event.action.drop()
	event.response.drop()
	unsafe { event.urls.free() }
}
