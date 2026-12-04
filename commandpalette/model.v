// SPDX-License-Identifier: GPL-3.0-or-later
module commandpalette

import sync.arc

pub struct Resource implements Owned, Drop {
pub:
	id      u64
	release fn (u64) = no_release
mut:
	released bool
}

fn no_release(_ u64) {}

@[markused]
fn (mut resource Resource) drop() {
	if !resource.released {
		resource.released = true
		if resource.id != 0 { resource.release(resource.id) }
	}
}

struct EntityData implements Owned {
	native Resource
}

pub struct Entity implements Owned, IClone, Drop {
mut:
	owner arc.Arc[commandpalette.EntityData]
}

pub fn new_entity(native Resource) Entity { return Entity{ owner: arc.new(EntityData{native}) } }

pub fn (entity &Entity) clone() Entity { return Entity{ owner: entity.owner.clone() } }

@[markused]
fn (mut entity Entity) drop() { entity.owner.drop() }

pub fn (entity &Entity) id() u64 { return entity.owner.get().native.id }

pub fn (entity &'a Entity) native['a]() &'a Resource { return &entity.owner.get().native }

pub fn (entity &Entity) downgrade() WeakEntity {
	return WeakEntity{ owner: entity.owner.downgrade() }
}

pub struct WeakEntity implements Owned, IClone, Drop {
mut:
	owner arc.Weak[commandpalette.EntityData]
}

pub fn (weak &WeakEntity) clone() WeakEntity { return WeakEntity{ owner: weak.owner.clone() } }

@[markused]
fn (mut weak WeakEntity) drop() { weak.owner.drop() }

pub fn (weak &WeakEntity) upgrade() ?Entity {
	if owner := weak.owner.upgrade() { return Entity{ owner: owner } }
	return none
}

pub struct ActionOps {
pub:
	boxed_clone fn (&Resource) Resource        = missing_action_clone
	partial_eq  fn (&Resource, &Resource) bool = missing_action_eq
}

fn missing_action_clone(_ &Resource) Resource { panic('GPUI Action::boxed_clone adapter missing') }

fn missing_action_eq(_ &Resource, _ &Resource) bool {
	panic('GPUI Action::partial_eq adapter missing')
}

pub struct Action implements Owned, IClone {
pub:
	name   string
	native Resource
	ops    ActionOps
}

pub fn (action &Action) clone() Action {
	return Action{ name: action.name.clone(), native: action.ops.boxed_clone(&action.native), ops: action.ops }
}

pub fn (action &Action) partial_eq(other &Action) bool {
	return action.ops.partial_eq(&action.native, &other.native)
}

pub struct CommandUsage {
pub:
	last_invoked i64
	invocations  u16
}

pub struct UsageEntry implements Owned, IClone {
pub:
	name  string
	usage CommandUsage
}

pub struct Command implements Owned, IClone {
pub:
	name string
pub mut:
	usage ?CommandUsage
mut:
	actions []Action
}

pub fn new_command(name string, action Action, usage ?CommandUsage) Command {
	mut actions := []Action{}
	actions << action
	return Command{ name: name, usage: usage, actions: actions }
}

pub fn (command &Command) clone() Command {
	return new_command(command.name.clone(), command.actions[0].clone(), command.usage)
}

pub fn (command &'a Command) action['a]() &'a Action { return &command.actions[0] }

pub struct DebugRecord implements Owned {
pub:
	type_name      string
	name           string
	non_exhaustive bool
}

pub fn (command &Command) debug_record() DebugRecord {
	return DebugRecord{ type_name: 'Command', name: command.name.clone(), non_exhaustive: true }
}

fn take_action(mut command Command) Action { return command.actions.pop() }

fn clone_commands(commands &[]Command) []Command {
	mut result := []Command{}
	for i in 0 .. commands.len { result << commands[i].clone() }
	return result
}

fn drain_commands(mut commands []Command) []Command {
	mut result := []Command{}
	for commands.len > 0 { result << commands.pop_left() }
	return result
}

pub struct StringMatch implements Owned, IClone {
pub:
	candidate_id int
	text         string
	positions    []int
	score        f64
}

pub struct Candidate implements Owned {
pub:
	id   int
	name string
}

pub struct InterceptItem implements Owned {
pub:
	text      string
	positions []int
mut:
	actions []Action
}

pub fn new_intercept(action Action, text string, positions []int) InterceptItem {
	mut actions := []Action{}
	actions << action
	return InterceptItem{ text: text, positions: positions, actions: actions }
}

pub struct InterceptResult implements Owned {
pub:
	exclusive bool
pub mut:
	items []InterceptItem
}

pub struct MatchPayload implements Owned {
pub mut:
	commands     []Command
	matches      []StringMatch
	interception InterceptResult
}

pub enum Direction {
	up
	down
}

pub struct KeyBinding implements Owned, IClone {
pub:
	present  bool
	label    string
	size_rem f32
}

pub enum UiAction {
	change_keybinding
	secondary_confirm
	confirm
	open_zed_url
}

pub struct UiActionRequest implements Owned {
pub:
	kind UiAction
	text string
}

pub struct PickerConfig {
pub:
	width_rem    f32 = 38
	reopenable   bool
	scrollbar    bool = true
	uniform_list bool = true
}

pub fn delegate_name() string { return 'command palette' }

pub fn placeholder_text() string { return 'Execute a command...' }
