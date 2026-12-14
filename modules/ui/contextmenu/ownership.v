// SPDX-License-Identifier: GPL-3.0-or-later
module contextmenu

import sync.arc

pub fn new_native_handle(id u64, kind HandleKind, release fn (HandleKind, u64)) NativeHandle {
	$if !ownership ? {
		$compile_error('contextmenu requires V -ownership')
	}
	return NativeHandle{ id: id, kind: kind, resource: arc.new(NativeResource{ id: id, kind: kind, release: release }) }
}

pub fn clone_native(handle &NativeHandle) NativeHandle {
	return NativeHandle{ id: handle.id, kind: handle.kind, resource: handle.resource.clone() }
}

pub fn native_strong_count(handle &NativeHandle) u64 { return handle.resource.strong_count() }

pub fn (handle &NativeHandle) clone() NativeHandle { return clone_native(handle) }

@[markused]
pub fn (mut handle NativeHandle) drop() { drop_native(mut handle) }

fn drop_native(mut handle NativeHandle) { handle.resource.drop() }

@[markused]
fn (mut resource NativeResource) drop() { release_native(mut resource) }

fn release_native(mut resource NativeResource) { resource.release(resource.kind, resource.id) }

pub fn clone_menu(menu &MenuRef) MenuRef { return MenuRef{ id: menu.id, core: menu.core.clone() } }

pub fn (menu &MenuRef) clone() MenuRef { return clone_menu(menu) }

pub fn downgrade_menu(menu &MenuRef) WeakMenu {
	return WeakMenu{ id: menu.id, core: menu.core.downgrade() }
}

pub fn clone_weak_menu(menu &WeakMenu) WeakMenu {
	return WeakMenu{ id: menu.id, core: menu.core.clone() }
}

pub fn (menu &WeakMenu) clone() WeakMenu { return clone_weak_menu(menu) }

pub fn upgrade_menu(menu &WeakMenu) []MenuRef {
	if core := menu.core.upgrade() { return [MenuRef{ id: menu.id, core: core }] }
	return []MenuRef{}
}

pub fn menu_strong_count(menu &MenuRef) u64 { return menu.core.strong_count() }

@[markused]
pub fn (mut menu MenuRef) drop() { drop_menu(mut menu) }

fn drop_menu(mut menu MenuRef) { menu.core.drop() }

@[markused]
pub fn (mut menu WeakMenu) drop() { drop_weak_menu(mut menu) }

fn drop_weak_menu(mut menu WeakMenu) { menu.core.drop() }

@[markused]
fn (mut core MenuCore) drop() { drop_menu_core(mut core) }

fn drop_menu_core(mut core MenuCore) {
	lock core.state {
		core.state.values.clear()
	}
}

fn new_geometry() Geometry {
	return Geometry{ core: arc.new(GeometryCore{ state: GeometryData{} }) }
}

fn clone_geometry(geometry &Geometry) Geometry { return Geometry{ core: geometry.core.clone() } }

fn (geometry &Geometry) clone() Geometry { return clone_geometry(geometry) }

@[markused]
fn (mut geometry Geometry) drop() { drop_geometry(mut geometry) }

fn drop_geometry(mut geometry Geometry) { geometry.core.drop() }

@[markused]
fn (mut core GeometryCore) drop() { drop_geometry_core(mut core) }

fn drop_geometry_core(mut core GeometryCore) {
	lock core.state {
		core.state.aside.clear()
		core.state.triggers.clear()
	}
}

pub fn clone_action(action &Action) Action {
	return Action{ name: action.name.clone(), payload: action.payload.clone(), leases: action.leases.clone(), partial_eq: action.partial_eq }
}

pub fn (action &Action) clone() Action { return clone_action(action) }

pub fn clone_handler(handler &Handler) Handler {
	return Handler{ kind: handler.kind, callback: handler.callback, captures: handler.captures.clone(), actions: handler.actions.clone() }
}

pub fn (handler &Handler) clone() Handler { return clone_handler(handler) }

pub fn clone_renderer(render &Renderer) Renderer {
	return Renderer{ callback: render.callback, captures: render.captures.clone() }
}

pub fn (render &Renderer) clone() Renderer { return clone_renderer(render) }

pub fn clone_builder(builder &Builder) Builder {
	return Builder{ callback: builder.callback, captures: builder.captures.clone(), data: builder.data.clone() }
}

pub fn (builder &Builder) clone() Builder { return clone_builder(builder) }

pub fn clone_documentation(aside &DocumentationAside) DocumentationAside {
	return DocumentationAside{ side: aside.side, render: clone_renderer(&aside.render) }
}

pub fn (aside &DocumentationAside) clone() DocumentationAside { return clone_documentation(aside) }

pub fn clone_entry(entry &ContextMenuEntry) ContextMenuEntry {
	return ContextMenuEntry{ toggle: entry.toggle, label: entry.label.clone(), icon: entry.icon.clone(), custom_icon_path: entry.custom_icon_path.clone(), custom_icon_svg: entry.custom_icon_svg.clone(), has_custom_icon_path: entry.has_custom_icon_path, has_custom_icon_svg: entry.has_custom_icon_svg, icon_position: entry.icon_position, icon_size: entry.icon_size, icon_color: entry.icon_color, handler: clone_handler(&entry.handler), secondary_handler: entry.secondary_handler.clone(), action: entry.action.clone(), disabled: entry.disabled, documentation_aside: entry.documentation_aside.clone(), end_slot_icon: entry.end_slot_icon.clone(), end_slot_title: entry.end_slot_title.clone(), end_slot_handler: entry.end_slot_handler.clone(), show_end_slot_on_hover: entry.show_end_slot_on_hover }
}

pub fn (entry &ContextMenuEntry) clone() ContextMenuEntry { return clone_entry(entry) }

pub fn clone_submenu(submenu &ContextMenuSubmenu) ContextMenuSubmenu {
	return ContextMenuSubmenu{ id: submenu.id.clone(), has_id: submenu.has_id, label: submenu.label.clone(), trigger_render: submenu.trigger_render.clone(), icon: submenu.icon.clone(), icon_color: submenu.icon_color, disabled: submenu.disabled, builder: clone_builder(&submenu.builder) }
}

pub fn (submenu &ContextMenuSubmenu) clone() ContextMenuSubmenu { return clone_submenu(submenu) }

pub fn clone_item(item &ContextMenuItem) ContextMenuItem {
	return ContextMenuItem{ kind: item.kind, text: item.text.clone(), entry: clone_entry(&item.entry), submenu: clone_submenu(&item.submenu), entry_render: clone_renderer(&item.entry_render), handler: clone_handler(&item.handler), selectable: item.selectable, documentation_aside: item.documentation_aside.clone(), view: item.view.clone() }
}

pub fn (item &ContextMenuItem) clone() ContextMenuItem { return clone_item(item) }

fn missing_create(_ HandleKind) !NativeHandle {
	return error('missing GPUI adapter: retained native handle')
}

fn missing_subscribe(_ SubscriptionRequest) !NativeHandle {
	return error('missing GPUI adapter: event subscription')
}

fn missing_effect(_ Effect) ! { return error('missing GPUI adapter: window/context effect') }

fn missing_binding(_ &Action, _ ?u64) !string { return error('missing GPUI adapter: key binding') }

fn missing_renderer(_ u64, mut _ Host) !Element {
	return error('missing external element renderer')
}

fn missing_builder(_ ContextMenu, _ &Builder, mut _ Host) !ContextMenu {
	return error('missing external menu builder')
}

fn noop_handler(_ u64, _ ?u64, mut _ Host) ! {}

fn same_focus(container u64, focused u64) bool { return container == focused }

fn capture_id(handles &[]NativeHandle) u64 {
	return if handles.len > 0 { handles[0].id } else { 0 }
}

fn focus_id(handles &[]NativeHandle) ?u64 {
	if handles.len == 0 { return none }
	return handles[0].id
}

fn invoke_handler(handler &Handler, context &[]NativeHandle, mut host Host) ! {
	if handler.kind == .external_callback {
		handler.callback(capture_id(&handler.captures), no_focus(), mut host)!
		return
	}
	if handler.kind == .link {
		handler.callback(capture_id(&handler.captures), no_focus(), mut host)!
	}
	if handler.kind == .dispatch && context.len > 0 { host_focus(context[0].id, mut host)! }
	if handler.actions.len > 0 {
		host.effect(Effect{ kind: .dispatch, action: [clone_action(&handler.actions[0])] })!
	}
}

fn invoke_renderer(render &Renderer, mut host Host) !Element {
	return render.callback(capture_id(&render.captures), mut host)
}

fn host_focus(id u64, mut host Host) ! {
	host.effect(Effect{ kind: .focus, target: id })!
	host.focused = id
}

fn notify(menu &ContextMenu, mut host Host) ! {
	host.effect(Effect{ kind: .notify, target: menu.identity[0].id })!
}

fn emit_dismiss(menu &ContextMenu, mut host Host) ! {
	host.effect(Effect{ kind: .dismiss, target: menu.identity[0].id })!
}

fn propagate(mut host Host) ! { host.effect(Effect{ kind: .propagate })! }

fn action_equal(a &Action, b &Action) bool { return a.partial_eq(a, b) }

fn canonical_action_equal(a &Action, b &Action) bool {
	return a.name == b.name && a.payload == b.payload
}

pub fn bounds_contains(bounds Bounds, point Point) bool {
	return point.x >= bounds.origin.x && point.y >= bounds.origin.y && point.x < bounds.origin.x + bounds.size.width && point.y < bounds.origin.y + bounds.size.height
}

fn no_focus() ?u64 { return none }
