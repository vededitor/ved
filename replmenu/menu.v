// SPDX-License-Identifier: GPL-3.0-or-later
module replmenu

import sync.arc

pub const zed_repl_documentation = 'https://zed.dev/docs/repl'
pub enum KernelPhase { running restarting starting errored shutting_down shutdown }
pub enum ExecutionState { idle busy unknown starting restarting terminating auto_restarting dead other }
pub enum Support { active inactive requires_setup unsupported }
pub enum Color { default muted success error placeholder }
pub enum Action { run interrupt clear_outputs shutdown restart view_sessions open_documentation }
pub enum MenuKind { hidden active launch setup }
pub struct KernelSpecification {
pub:
	key string
	name string
	language string
	has_ipykernel bool
}
pub fn (spec &KernelSpecification) clone() KernelSpecification {
	return KernelSpecification{key: spec.key.clone(), name: spec.name.clone(), language: spec.language.clone(), has_ipykernel: spec.has_ipykernel}
}
pub struct SessionSnapshot {
pub:
	spec KernelSpecification
	phase KernelPhase
	execution ExecutionState
	other_state string
	error_message string
	status string
	connected bool
}
// This owner retains the GPUI Session entity across dropdown callbacks. The
// adapter's release function releases its strong native entity reference.
pub struct SessionOwner implements Drop {
pub:
	id u64
	release fn (u64) @[required]
}
pub fn (mut owner SessionOwner) drop() { owner.release(owner.id) }
pub struct Context {
pub:
	enabled bool
	editor_id ?u64
	workspace_exists bool
	project_via_collab bool
	project_id ?u64
	worktree_id ?u64
	selection_count int
	latest_selection_empty bool = true
	support Support = .unsupported
	session ?arc.Arc[SessionOwner]
	inactive_spec ?KernelSpecification
	setup_language string
	has_python_kernelspecs bool
}
pub interface Services {
	snapshot(session_id u64) !SessionSnapshot
mut:
	refresh_python_kernelspecs(worktree_id u64, project_id u64) !
	dispatch(action Action, editor_id u64, advance bool) !
	assign_kernelspec(spec KernelSpecification, editor_id u64, install_ipykernel bool) !
	open_url(url string) !
}
pub struct MissingServices {}
pub fn (_ &MissingServices) snapshot(_ u64) !SessionSnapshot { return error('REPL session adapter unavailable') }
pub fn (mut _ MissingServices) refresh_python_kernelspecs(_ u64, _ u64) ! { return error('REPL store adapter unavailable') }
pub fn (mut _ MissingServices) dispatch(_ Action, _ u64, _ bool) ! { return error('REPL command adapter unavailable') }
pub fn (mut _ MissingServices) assign_kernelspec(_ KernelSpecification, _ u64, _ bool) ! { return error('REPL kernel assignment adapter unavailable') }
pub fn (mut _ MissingServices) open_url(_ string) ! { return error('open URL adapter unavailable') }

pub struct ReplMenuState {
pub mut:
	tooltip string = 'Nothing running'
	icon string = 'repl_neutral'
	icon_color Color = .default
	icon_is_animating bool
	popover_disabled bool
	indicator ?Color
	status string = 'Shutdown'
	connected bool
	kernel_name string
	kernel_language string
}
pub fn session_state(session &SessionSnapshot) ReplMenuState {
	mut state := ReplMenuState{kernel_name: session.spec.name.clone(), kernel_language: session.spec.language.clone()}
	// TODO: Technically not shutdown, but indeterminate
	// current_delta: Duration::default(),
	mut transition := false
	mut animate := false
	match session.phase {
		.restarting { state.tooltip = 'Restarting ${session.spec.name}'; transition = true; animate = true }
		.starting { state.tooltip = '${session.spec.name} is starting'; transition = true; animate = true }
		.shutting_down { state.tooltip = '${session.spec.name} is shutting down'; transition = true }
		.shutdown {}
		.errored {
			state.tooltip = 'Error with kernel ${session.spec.name}: ${session.error_message}'
			state.indicator = .error
			state.status = session.status.clone()
			state.connected = session.connected
		}
		.running {
			match session.execution {
				.idle { state.tooltip = 'Run code on ${session.spec.name} (${session.spec.language})'; state.indicator = .success; state.status = session.status.clone(); state.connected = session.connected }
				.busy { state.tooltip = 'Interrupt ${session.spec.name} (${session.spec.language})'; state.icon_is_animating = true; state.status = session.status.clone(); state.connected = session.connected }
				.unknown { state.tooltip = '${session.spec.name} state unknown'; transition = true }
				.starting { state.tooltip = '${session.spec.name} is starting'; transition = true; animate = true }
				.restarting { state.tooltip = 'Restarting ${session.spec.name}'; transition = true; animate = true }
				.terminating { state.tooltip = '${session.spec.name} is shutting down'; transition = true }
				.auto_restarting { state.tooltip = 'Auto-restarting ${session.spec.name}'; transition = true; animate = true }
				.dead {}
				.other { state.tooltip = '${session.spec.name} state: ${session.other_state}'; transition = true }
			}
		}
	}
	if transition {
		state.icon_is_animating = animate
		state.popover_disabled = true
		state.icon_color = .muted
		state.indicator = .muted
		state.status = session.status.clone()
		state.connected = session.connected
	}
	return state
}
pub struct KernelSelector {
pub:
	visible bool
	editor_id u64
	worktree_id u64
	label string = 'Select Kernel'
	color Color = .placeholder
	tooltip string = 'Select Kernel'
	id string = 'kernel-selector'
	icon string = 'chevron_down'
	compact bool = true
	subtle bool = true
}
pub fn (selector &KernelSelector) select(spec KernelSpecification, mut services Services) ! {
	install := !spec.has_ipykernel
	services.assign_kernelspec(spec, selector.editor_id, install)!
}
pub struct MenuRow {
pub:
	label string
	action ?Action
	color Color = .default
	small bool
	separator bool
}
pub struct Menu {
pub:
	kind MenuKind
	editor_id u64
	selector KernelSelector
	state ReplMenuState
	session ?arc.Arc[SessionOwner]
	has_nonempty_selection bool
	button_id string = 'toggle_repl_icon'
	dropdown_id string = 'repl-menu-menu'
	dropdown_button_id string = 'repl-menu-dropdown'
	dropdown_tooltip string = 'REPL Menu'
	dropdown_width_rems f32 = 1
	rotation_seconds int = 5
	compact bool = true
	subtle bool = true
	setup_square bool
	toolbar_indicator_border bool = true
}
pub struct QuickActionBar {}
pub fn (_ &QuickActionBar) render_kernel_selector(context &Context, mut services Services) !KernelSelector {
	editor := context.editor_id or { return KernelSelector{} }
	worktree := context.worktree_id or { return KernelSelector{} }
	if !context.has_python_kernelspecs {
		if project := context.project_id {
			services.refresh_python_kernelspecs(worktree, project) or {}
		}
	}
	mut name := 'Select Kernel'.to_owned()
	mut color := Color.placeholder
	if context.support == .active {
		if owner := context.session {
			snapshot := services.snapshot(owner.get().id)!
			name = snapshot.spec.name.clone()
			color = .default
		}
	} else if context.support == .inactive {
		if spec := context.inactive_spec { name = spec.name.clone(); color = .default }
	}
	return KernelSelector{visible: true, editor_id: editor, worktree_id: worktree, label: name, color: color}
}
pub fn (bar &QuickActionBar) render_repl_launch_menu(spec KernelSpecification, context &Context, mut services Services) !Menu {
	selector := bar.render_kernel_selector(context, mut services)!
	return Menu{kind: .launch, editor_id: context.editor_id or { 0 }, selector: selector,
		state: ReplMenuState{tooltip: 'Start REPL for ${spec.name}', icon_color: .muted}}
}
pub fn (bar &QuickActionBar) render_repl_setup(language &string, context &Context, mut services Services) !Menu {
	selector := bar.render_kernel_selector(context, mut services)!
	return Menu{kind: .setup, editor_id: context.editor_id or { 0 }, selector: selector, setup_square: true,
		state: ReplMenuState{tooltip: 'Setup Zed REPL for ${*language}', icon_color: .muted}}
}
pub fn (bar &QuickActionBar) render_repl_menu(context &Context, mut services Services) !Menu {
	if !context.enabled || context.editor_id == none || !context.workspace_exists || context.project_via_collab { return Menu{} }
	match context.support {
		.unsupported { return Menu{} }
		.inactive {
			if spec := context.inactive_spec { return bar.render_repl_launch_menu(spec.clone(), context, mut services) }
			return Menu{}
		}
		.requires_setup { return bar.render_repl_setup(&context.setup_language, context, mut services) }
		.active {
			if owner := context.session {
				snapshot := services.snapshot(owner.get().id)!
				state := session_state(&snapshot)
				selector := bar.render_kernel_selector(context, mut services)!
				return Menu{kind: .active, editor_id: context.editor_id or { 0 }, selector: selector, state: state,
					session: owner.clone(), has_nonempty_selection: context.selection_count > 0 && !context.latest_selection_empty}
			}
			return Menu{}
		}
	}
}
fn (menu &Menu) session_id() ?u64 { if owner := menu.session { return owner.get().id }; return none }
pub fn (menu &Menu) open_dropdown(services &Services) ![]MenuRow {
	if menu.kind != .active { return []MenuRow{} }
	id := menu.session_id() or { return []MenuRow{} }
	current := services.snapshot(id)!
	state := session_state(&current)
	mut rows := []MenuRow{}
	if state.connected {
		rows << MenuRow{label: 'kernel: ${state.kernel_name} (${state.kernel_language})', color: .muted, small: true}
		rows << MenuRow{label: state.status.clone(), color: .muted, small: true}
	} else { rows << MenuRow{label: '${state.status}...', color: .muted, small: true} }
	rows << MenuRow{separator: true}
	rows << MenuRow{label: if menu.has_nonempty_selection { 'Run Selection' } else { 'Run Line' }, action: .run}
	rows << MenuRow{label: 'Interrupt', action: .interrupt, color: .error, small: true}
	rows << MenuRow{label: 'Clear Outputs', action: .clear_outputs, color: .muted, small: true}
	rows << MenuRow{separator: true}
	rows << MenuRow{label: 'Shut Down Kernel', action: .shutdown, color: .error, small: true}
	rows << MenuRow{label: 'Restart Kernel', action: .restart, color: .error, small: true}
	rows << MenuRow{separator: true}
	rows << MenuRow{label: 'View Sessions', action: .view_sessions}
	// TODO: Add shut down all kernels action
	// .action("Shut Down all Kernels", Box::new(gpui::NoAction))
	return rows
}
pub fn (menu &Menu) click(mut services Services) ! {
	if menu.kind == .setup { services.open_url('${zed_repl_documentation}#installation')! }
	else if menu.kind in [.active, .launch] { services.dispatch(.run, menu.editor_id, false)! }
}
pub fn (menu &Menu) activate(action Action, mut services Services) ! {
	if action == .open_documentation { services.open_url('${zed_repl_documentation}#installation')!; return }
	services.dispatch(action, menu.editor_id, action == .run)!
}
