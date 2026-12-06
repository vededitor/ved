// SPDX-License-Identifier: GPL-3.0-or-later
module panegroup

import sync.arc

// Provenance references retain Rust's render-scope loans in V's type checker.
// Current V does not reject every owner move through a borrowed aggregate. The
// operational data therefore lives in stable, retained storage: no method reads
// a provenance reference after construction. Workspace remains a Weak owner.
struct DecoratorStorage implements Drop {
mut:
	active      arc.Arc[Native] @[required]
	workspace   arc.Weak[Native]
	project     []arc.Arc[Native]
	followers   []FollowerState
	active_call []arc.Arc[Native]
	app_state   []arc.Arc[Native]
}

@[markused]
fn (mut storage DecoratorStorage) drop() {
	storage.project = []arc.Arc[Native]{}
	storage.followers = []FollowerState{}
	storage.active_call = []arc.Arc[Native]{}
	storage.app_state = []arc.Arc[Native]{}
	storage.active.drop()
	storage.workspace.drop()
}

@[noinit]
pub struct PaneRenderContext['a] implements Drop {
	project       &'a arc.Arc[Native]
	followers     &'a []FollowerState
	active_call   &'a []arc.Arc[Native]
	active        &'a arc.Arc[Native]
	app_state     &'a arc.Arc[Native]
	workspace_ref &'a arc.Weak[Native]
mut:
	storage arc.Arc[DecoratorStorage] @[required]
}

@[noinit]
pub struct ActivePaneDecorator['a] implements Drop {
	active        &'a arc.Arc[Native]
	workspace_ref &'a arc.Weak[Native]
mut:
	storage arc.Arc[DecoratorStorage] @[required]
}

pub fn new_active_decorator['a](active &'a arc.Arc[Native], workspace &'a arc.Weak[Native]) ActivePaneDecorator['a] {
	return ActivePaneDecorator['a]{
		active:        native_reference(active)
		workspace_ref: weak_reference(workspace)
		storage:       arc.new(DecoratorStorage{ active: active.clone(), workspace: workspace.clone() })
	}
}

// Free reference-returning producers preserve source loans across module calls.
fn native_reference['a](owner &'a arc.Arc[Native]) &'a arc.Arc[Native] { return owner }

fn weak_reference['a](owner &'a arc.Weak[Native]) &'a arc.Weak[Native] { return owner }

fn followers_reference['a](values &'a []FollowerState) &'a []FollowerState { return values }

fn calls_reference['a](values &'a []arc.Arc[Native]) &'a []arc.Arc[Native] { return values }

pub fn new_pane_render_context['a](project &'a arc.Arc[Native], followers &'a []FollowerState, active_call &'a []arc.Arc[Native], active &'a arc.Arc[Native], app_state &'a arc.Arc[Native], workspace &'a arc.Weak[Native]) PaneRenderContext['a] {
	return PaneRenderContext['a]{
		project:       native_reference(project)
		followers:     followers_reference(followers)
		active_call:   calls_reference(active_call)
		active:        native_reference(active)
		app_state:     native_reference(app_state)
		workspace_ref: weak_reference(workspace)
		storage:       arc.new(DecoratorStorage{
			active:      active.clone()
			workspace:   workspace.clone()
			project:     [project.clone()]
			followers:   followers.clone()
			active_call: active_call.clone()
			app_state:   [app_state.clone()]
		})
	}
}

@[markused]
pub fn (mut context PaneRenderContext['a]) drop['a]() { context.storage.drop() }

@[markused]
pub fn (mut decorator ActivePaneDecorator['a]) drop['a]() { decorator.storage.drop() }

@[markused]
pub fn (mut decorator PaneLeaderDecorator['a]) drop['a]() { decorator.storage.drop() }

// The two implementations share an owned storage guard for native dispatch.
// Its private provenance references are used only to preserve source lifetimes.
@[noinit]
pub struct PaneLeaderDecorator['a] implements Drop {
	active        &'a arc.Arc[Native]
	workspace_ref &'a arc.Weak[Native]
mut:
	storage arc.Arc[DecoratorStorage] @[required]
}

pub fn (decorator &ActivePaneDecorator['a]) as_decorator['a]() PaneLeaderDecorator['a] {
	return PaneLeaderDecorator['a]{ active: native_reference(decorator.active), workspace_ref: weak_reference(decorator.workspace_ref), storage: decorator.storage.clone() }
}

pub fn (context &PaneRenderContext['a]) as_decorator['a]() PaneLeaderDecorator['a] {
	return PaneLeaderDecorator['a]{ active: native_reference(context.active), workspace_ref: weak_reference(context.workspace_ref), storage: context.storage.clone() }
}

// A consuming conversion also releases a temporary wrapper's original guard.
pub fn (decorator ActivePaneDecorator['a]) into_decorator['a]() PaneLeaderDecorator['a] {
	mut owned := [decorator]
	result := owned[0].as_decorator()
	owned = []ActivePaneDecorator['a]{}
	return result
}

pub fn (context PaneRenderContext['a]) into_decorator['a]() PaneLeaderDecorator['a] {
	mut owned := [context]
	result := owned[0].as_decorator()
	owned = []PaneRenderContext['a]{}
	return result
}

pub fn (decorator &PaneLeaderDecorator['a]) decorate['a](pane &arc.Arc[Native], api &Host) LeaderDecoration {
	if decorator.storage.get().project.len == 0 { return LeaderDecoration{} }
	return decorate_storage(decorator.storage.get(), pane, api)
}

pub fn (decorator &'b PaneLeaderDecorator['a]) active_pane['a, 'b]() &'b arc.Arc[Native] {
	return &decorator.storage.get().active
}

pub fn (decorator &'b PaneLeaderDecorator['a]) workspace['a, 'b]() &'b arc.Weak[Native] {
	return &decorator.storage.get().workspace
}

pub fn (decorator &ActivePaneDecorator['a]) decorate['a](_ &arc.Arc[Native], _ &Host) LeaderDecoration {
	return LeaderDecoration{}
}

pub fn (decorator &'b ActivePaneDecorator['a]) active_pane['a, 'b]() &'b arc.Arc[Native] {
	return &decorator.storage.get().active
}

pub fn (decorator &'b ActivePaneDecorator['a]) workspace['a, 'b]() &'b arc.Weak[Native] {
	return &decorator.storage.get().workspace
}

pub fn (context &'b PaneRenderContext['a]) active_pane['a, 'b]() &'b arc.Arc[Native] {
	return &context.storage.get().active
}

pub fn (context &'b PaneRenderContext['a]) workspace['a, 'b]() &'b arc.Weak[Native] {
	return &context.storage.get().workspace
}

pub struct JoinAction implements IClone, Drop {
pub mut:
	project_id u64
	user_id    u64
	app_state  arc.Arc[Native] @[required]
}

pub fn (action &JoinAction) activate(api &Host) {
	api.join_project(action.project_id, action.user_id, action.app_state.clone(), 'Failed to join project'.to_owned())
}

@[markused]
pub fn (mut action JoinAction) drop() { action.app_state.drop() }

pub struct LeaderDecoration implements Drop {
pub mut:
	border     ?Color
	status_box []Element
}

@[markused]
pub fn (mut decoration LeaderDecoration) drop() { decoration.status_box = []Element{} }

pub fn (context &PaneRenderContext['a]) decorate['a](pane &arc.Arc[Native], api &Host) LeaderDecoration {
	return decorate_storage(context.storage.get(), pane, api)
}

fn decorate_storage(storage &DecoratorStorage, pane &arc.Arc[Native], api &Host) LeaderDecoration {
	mut found := -1
	for i, state in storage.followers {
		if same(&state.center_pane, pane) {
			found = i
			break
		}
	}
	if found < 0 { return LeaderDecoration{} }
	state := &storage.followers[found]
	mut color := Color{}
	mut status := []Element{}
	if state.leader.kind == .agent {
		color = api.agent_color()
	} else {
		if storage.active_call.len == 0 { return LeaderDecoration{} }
		mut participants := api.participant(&storage.active_call[0], state.leader.peer_id)
		defer { participants = []Participant{} }
		if participants.len == 0 { return LeaderDecoration{} }
		mut leader := participants.pop()
		defer { leader.drop() }
		mut unshared_view := false
		if view := state.active_view { unshared_view = view !in state.shared_views }
		mut label := []string{}
		mut join := []JoinAction{}
		match leader.location {
			.shared_project {
				mut current := false
				if id := api.project_remote_id(&storage.project[0]) {
					current = id == leader.project_id
				}
				if current {
					if unshared_view { label << '${leader.username} is in an unshared pane' }
				} else {
					label << 'Follow ${leader.username} to their active project'
					join << JoinAction{ project_id: leader.project_id, user_id: leader.legacy_id, app_state: storage.app_state[0].clone() }
				}
			}
			.unshared_project { label << '${leader.username} is viewing an unshared Zed project' }
			.external { label << '${leader.username} is viewing a window outside of Zed' }
		}
		if label.len > 0 {
			mut styles := ['absolute', 'w-96', 'bottom-3', 'right-3', 'elevation-2', 'p-1']
			if join.len > 0 {
				styles << 'cursor-pointer'
				styles << 'mouse-down-left'
			}
			status << Element{ kind: .status, label: label.pop(), styles: styles, joins: join }
		}
		color = api.participant_color(leader.index)
	}
	color = api.fade_color(color, if state.dock_panes.len > 0 { 0.75 } else { 0.3 })
	return LeaderDecoration{ border: color, status_box: status }
}
