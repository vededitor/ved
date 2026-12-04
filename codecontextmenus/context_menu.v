// SPDX-License-Identifier: GPL-3.0-or-later
// Completion/code-action dispatch preserves the source's visibility guards.
module codecontextmenus

pub enum ContextMenuKind {
	completions
	code_actions
}

pub struct CodeContextMenu implements Owned, Drop {
pub mut:
	kind        ContextMenuKind
	completions []CompletionsMenu
	actions     []CodeActionsMenu
}

pub fn completion_context_menu(menu CompletionsMenu) CodeContextMenu {
	return CodeContextMenu{ completions: [menu] }
}

pub fn action_context_menu(menu CodeActionsMenu) CodeContextMenu {
	return CodeContextMenu{ kind: .code_actions, actions: [menu] }
}

pub fn (menu &CodeContextMenu) visible() bool {
	return if menu.kind == .completions {
		menu.completions[0].visible()
	} else {
		menu.actions[0].visible()
	}
}

pub fn (menu &CodeContextMenu) origin() ContextMenuOrigin {
	return if menu.kind == .completions {
		menu.completions[0].origin()
	} else {
		menu.actions[0].origin()
	}
}

pub fn (mut menu CodeContextMenu) select_first(provider &[]ActionHandle, host &ActionHost) !bool {
	if !menu.visible() { return false }
	if menu.kind == .completions {
		menu.completions[0].select_first(provider)
	} else {
		menu.actions[0].select_first(host)!
	}
	return true
}

pub fn (mut menu CodeContextMenu) select_last(provider &[]ActionHandle, host &ActionHost) !bool {
	if !menu.visible() { return false }
	if menu.kind == .completions {
		menu.completions[0].select_last(provider)
	} else {
		menu.actions[0].select_last(host)!
	}
	return true
}

pub fn (mut menu CodeContextMenu) select_prev(provider &[]ActionHandle, host &ActionHost) !bool {
	if !menu.visible() { return false }
	if menu.kind == .completions {
		menu.completions[0].select_prev(provider)
	} else {
		menu.actions[0].select_prev(host)!
	}
	return true
}

pub fn (mut menu CodeContextMenu) select_next(provider &[]ActionHandle, host &ActionHost) !bool {
	if !menu.visible() { return false }
	if menu.kind == .completions {
		menu.completions[0].select_next(provider)
	} else {
		menu.actions[0].select_next(host)!
	}
	return true
}

pub struct ContextMenuView implements Owned, Drop {
pub mut:
	completions []CompletionMenuView
	actions     []ActionMenuView
}

pub fn (menu &CodeContextMenu) render(style &CompletionStyle, settings CompletionSettings, max_height u32, line_height f32) ContextMenuView {
	if menu.kind == .completions {
		return ContextMenuView{ completions: [menu.completions[0].render(style, settings, max_height, line_height)] }
	}
	return ContextMenuView{ actions: [menu.actions[0].render(max_height, line_height)] }
}

pub struct ContextAsideView implements Owned, Drop {
pub mut:
	completions []CompletionAsideView
	actions     []ActionAsideView
}

pub fn (menu &CodeContextMenu) render_aside(size ActionSize, host &ActionHost) !ContextAsideView {
	if menu.kind == .completions {
		mut result := menu.completions[0].render_aside(size)!
		defer { result.drop() }
		return ContextAsideView{ completions: result.views.clone() }
	}
	result := menu.actions[0].render_aside(size, host)!
	return ContextAsideView{
		actions: if result.present {
			[result.view.clone()]
		} else {
			[]ActionAsideView{}
		}
	}
}

pub fn (menu &CodeContextMenu) focused() !bool {
	if menu.kind == .code_actions { return false }
	completion := &menu.completions[0]
	mut result := completion.get_or_create_entry_markdown(completion.selected_item)!
	defer { result.drop() }
	if result.markdown.len == 0 { return false }
	state := completion.host.get().markdown_state(completion.host.get().resource.resource(), &result.markdown[0].get().native)!
	return state.focused
}

pub fn (mut menu CodeContextMenu) scroll_aside(amount ScrollAmount, line_height f32) {
	if menu.kind == .completions { menu.completions[0].scroll_aside(amount, line_height) }
}

pub fn (menu &CodeContextMenu) primary_scroll_handle() ActionHandle {
	return if menu.kind == .completions {
		menu.completions[0].scroll_handle.native.clone()
	} else {
		menu.actions[0].scroll_handle.clone()
	}
}

pub fn (mut menu CodeContextMenu) drop() {
	menu.completions.clear()
	menu.actions.clear()
	unsafe {
		menu.completions.free()
		menu.actions.free()
	}
}

pub fn (mut view ContextMenuView) drop() {
	view.completions.clear()
	view.actions.clear()
	unsafe {
		view.completions.free()
		view.actions.free()
	}
}

pub fn (mut view ContextAsideView) drop() {
	view.completions.clear()
	view.actions.clear()
	unsafe {
		view.completions.free()
		view.actions.free()
	}
}
