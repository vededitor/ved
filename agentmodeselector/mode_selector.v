// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/agent_ui/src/mode_selector.rs at 1ee5d079.
module agentmodeselector

import sync.arc

pub struct Mode implements IClone {
pub:
	value string
	name string
	description ?string
}
pub struct NativeOwner implements Drop {
pub:
	id u64
	release fn (u64) @[required]
}
@[markused]
pub fn (mut owner NativeOwner) drop() { owner.release(owner.id) }

pub struct TaskApi implements Drop {
mut:
	disposed bool
pub:
	id u64
	wait fn (u64) ! @[required]
	log_error fn (u64, &string) @[required]
	release fn (u64) @[required]
}
@[markused]
pub fn (mut task TaskApi) drop() { if task.disposed { return }; task.disposed = true; task.release(task.id) }

pub struct SessionApi implements Drop {
pub:
	id u64
	all_modes fn (u64) []Mode @[required]
	current_mode fn (u64) string @[required]
	set_mode fn (u64, string) TaskApi @[required]
	release fn (u64) @[required]
}
@[markused]
pub fn (mut session SessionApi) drop() { session.release(session.id) }

pub struct ServerApi implements Drop {
pub:
	id u64
	set_default_mode fn (u64, ?string, arc.Arc[NativeOwner]) @[required]
	release fn (u64) @[required]
}
@[markused]
pub fn (mut server ServerApi) drop() { server.release(server.id) }

pub struct SelectorState {
	connection arc.Arc[SessionApi]
	agent_server arc.Arc[ServerApi]
	fs arc.Arc[NativeOwner]
	deployed arc.Atomic[bool]
	setting_mode arc.Atomic[bool]
	notifications arc.Atomic[u64]
}
pub struct ModeSelector { state arc.Arc[SelectorState] }

pub fn new_selector(connection arc.Arc[SessionApi], agent_server arc.Arc[ServerApi], fs arc.Arc[NativeOwner]) ModeSelector {
	return ModeSelector{state: arc.new(SelectorState{connection: connection, agent_server: agent_server, fs: fs,
		deployed: arc.new_atomic(false), setting_mode: arc.new_atomic(false), notifications: arc.new_atomic(u64(0))})}
}

pub struct MenuHandle { deployed arc.Atomic[bool] }
pub fn (handle &MenuHandle) is_deployed() bool { return handle.deployed.load() }
pub fn (handle &MenuHandle) set_deployed(value bool) { handle.deployed.store(value) }
pub fn (handle &MenuHandle) clone() MenuHandle { return MenuHandle{deployed: handle.deployed.clone()} }

pub fn (selector &ModeSelector) menu_handle() MenuHandle { return MenuHandle{deployed: selector.state.get().deployed.clone()} }
pub fn (selector &ModeSelector) is_setting_mode() bool { return selector.state.get().setting_mode.load() }
pub fn (selector &ModeSelector) notification_count() u64 { return selector.state.get().notifications.load() }

pub struct PendingMode implements Drop {
mut:
	task TaskApi
	target arc.Weak[SelectorState]
}

@[markused]
pub fn (mut pending PendingMode) drop() {
	pending.task.drop()
	pending.target.drop()
}

// The scheduler owns the pending continuation even if its view has disappeared.
// Completion keeps only a Weak entity, matching cx.spawn(...).detach().
pub interface TaskHost {
mut:
	spawn(PendingMode)
}
pub struct MissingTaskHost {}
pub fn (mut host MissingTaskHost) spawn(_ PendingMode) { panic('missing mode selector task scheduler adapter') }

pub fn (pending PendingMode) complete() {
	mut owned := pending
	defer { owned.drop() }
	owned.task.wait(owned.task.id) or {
		message := 'Failed to set session mode: ${err}'
		owned.task.log_error(owned.task.id, &message)
	}
	if target := owned.target.upgrade() {
		target.get().setting_mode.store(false)
		target.get().notifications.add(1)
	}
}

fn set_mode_on(target &arc.Arc[SelectorState], mode string, mut host TaskHost) {
	state := target.get()
	server := state.agent_server.get()
	server.set_default_mode(server.id, mode.clone(), state.fs.clone())
	session := state.connection.get()
	task := session.set_mode(session.id, mode)
	state.setting_mode.store(true)
	state.notifications.add(1)
	host.spawn(PendingMode{task: task, target: target.downgrade()})
}

pub fn (selector &ModeSelector) cycle_mode(mut host TaskHost) {
	session := selector.state.get().connection.get()
	all_modes := session.all_modes(session.id)
	if all_modes.len == 0 { return }
	current := session.current_mode(session.id)
	mut current_index := 0
	for index, mode in all_modes {
		if mode.value == current { current_index = index; break }
	}
	next := (current_index+1)%all_modes.len
	selector.set_mode(all_modes[next].value.clone(), mut host)
}

pub fn (selector &ModeSelector) mode() string {
	session := selector.state.get().connection.get()
	return session.current_mode(session.id)
}

pub fn (selector &ModeSelector) set_mode(mode string, mut host TaskHost) { set_mode_on(&selector.state, mode, mut host) }

pub enum AsideSide { left right }
pub struct ModeAction {
	mode_id string
	target arc.Weak[SelectorState]
}
pub fn (action &ModeAction) activate(mut host TaskHost) bool {
	if target := action.target.upgrade() { set_mode_on(&target, action.mode_id.clone(), mut host); return true }
	return false
}
pub struct MenuEntry {
pub:
	label string
	selected bool
	icon_position string = 'end'
	documentation ?string
	documentation_side AsideSide
	action ModeAction
}
pub struct ContextMenu {
pub:
	key_context string = 'ModeSelector'
	entries []MenuEntry
}

fn build_menu(target &arc.Arc[SelectorState], side AsideSide) ContextMenu {
	session := target.get().connection.get()
	modes := session.all_modes(session.id)
	current := session.current_mode(session.id)
	mut entries := []MenuEntry{cap: modes.len}
	for mode in modes {
		mut documentation := ?string(none)
		if description := mode.description { documentation = description.clone() }
		entries << MenuEntry{label: mode.name.clone(), selected: mode.value == current,
			documentation: documentation, documentation_side: side,
			action: ModeAction{mode_id: mode.value.clone(), target: target.downgrade()}}
	}
	return ContextMenu{entries: entries}
}

pub fn (selector &ModeSelector) build_context_menu(side AsideSide) ContextMenu { return build_menu(&selector.state, side) }

pub struct MenuBuilder { target arc.Weak[SelectorState] }
pub fn (builder &MenuBuilder) open(side AsideSide) ?ContextMenu {
	if target := builder.target.upgrade() { return build_menu(&target, side) }
	return none
}

pub struct TooltipRow {
pub:
	label string
	action string
	gap_units int = 2
	justify_between bool = true
	padding_top_units int
	border_top_pixels int
	use_border_variant bool
}
pub struct RenderPlan {
pub:
	id string = 'mode-selector'
	trigger_id string = 'mode-selector-trigger'
	label string
	label_small bool = true
	color_muted bool = true
	icon string
	icon_xsmall bool = true
	icon_muted bool = true
	disabled bool
	tooltip_gap_units int = 1
	tooltip []TooltipRow
	anchor string = 'bottom_right'
	offset_x f32
	offset_y f32 = -2
	handle MenuHandle
	menu MenuBuilder
}

pub fn (selector &ModeSelector) render() RenderPlan {
	session := selector.state.get().connection.get()
	current := session.current_mode(session.id)
	modes := session.all_modes(session.id)
	mut name := 'Unknown'.to_owned()
	for mode in modes { if mode.value == current { name = mode.name.clone(); break } }
	return RenderPlan{label: name,
		icon: if selector.state.get().deployed.load() { 'chevron_up'.to_owned() } else { 'chevron_down'.to_owned() },
		disabled: selector.state.get().setting_mode.load(),
		tooltip: [TooltipRow{label: 'Change Mode', action: 'ToggleProfileSelector'},
			TooltipRow{label: 'Cycle Through Modes', action: 'CycleModeSelector', padding_top_units: 1,
				border_top_pixels: 1, use_border_variant: true}],
		handle: selector.menu_handle(), menu: MenuBuilder{target: selector.state.downgrade()}}
}

pub interface Renderer { render(RenderPlan) ! }
pub struct MissingRenderer {}
pub fn (_ MissingRenderer) render(_ RenderPlan) ! { return error('missing mode selector GPUI popover renderer adapter') }
