// SPDX-License-Identifier: GPL-3.0-or-later
module panegroup

import sync.arc
import math

pub enum MemberKind {
	pane
	axis
}

// Rust Member's two variants use mutually exclusive owned payload slots.
pub struct Member implements IClone, Drop {
pub mut:
	kind  MemberKind
	panes []arc.Arc[Native]
	axes  []PaneAxis
}

pub fn pane_member(pane arc.Arc[Native]) Member { return Member{ panes: [pane] } }

pub fn axis_member(axis PaneAxis) Member { return Member{ kind: .axis, axes: [axis] } }

fn (mut member Member) replace(value Member) {
	// Replacing through a mutable receiver must release its previous variant.
	// The replacement was already constructed, so it may retain cloned children.
	member.drop()
	member = value
}

@[markused]
pub fn (mut member Member) drop() {
	member.panes = []arc.Arc[Native]{}
	member.axes = []PaneAxis{}
}

pub struct PaneAxis implements IClone, Drop {
pub mut:
	axis           Axis
	members        []Member
	flexes         arc.Arc[Flexes] @[required]
	bounding_boxes arc.Arc[Boxes]  @[required]
}

pub fn new_axis(axis Axis, members []Member) PaneAxis {
	return PaneAxis{ axis: axis, flexes: new_flexes([]f32{len: members.len, init: 1.0}), bounding_boxes: new_boxes(members.len), members: members }
}

pub fn load_axis(axis Axis, members []Member, saved []f32, has_saved bool) PaneAxis {
	mut sum := f32(0)
	for value in saved { sum += value }
	valid := saved.len == members.len && !(math.abs(sum - f32(saved.len)) >= 0.001)
	flexes := if has_saved && valid { saved.clone() } else { []f32{len: members.len, init: 1.0} }
	return PaneAxis{ axis: axis, flexes: new_flexes(flexes), bounding_boxes: new_boxes(members.len), members: members }
}

@[markused]
pub fn (mut axis PaneAxis) drop() {
	axis.members = []Member{}
	axis.flexes.drop()
	axis.bounding_boxes.drop()
}

// The root allocation remains stable while a borrowed pane list is alive.
// The extra owner is a guard for current V's aggregate-loan move/drop gap.
struct PaneTree implements Drop {
mut:
	root Member
}

@[markused]
fn (mut tree PaneTree) drop() { tree.root.drop() }

pub struct PaneGroup implements IClone, Drop {
mut:
	storage arc.Arc[PaneTree] @[required]
}

pub fn with_root(root Member) PaneGroup {
	return PaneGroup{ storage: arc.new(PaneTree{ root: root }) }
}

pub fn new(pane arc.Arc[Native]) PaneGroup { return with_root(pane_member(pane)) }

pub fn (group &PaneGroup) clone() PaneGroup { return with_root(group.storage.get().root.clone()) }

pub fn (group &'a PaneGroup) root['a]() &'a Member { return &group.storage.get().root }

fn (mut group PaneGroup) unique_root() &Member {
	if group.storage.strong_count() > 1 {
		group.storage = arc.new(PaneTree{ root: group.storage.get().root.clone() })
	}
	return &group.storage.get().root
}

@[markused]
pub fn (mut group PaneGroup) drop() { group.storage.drop() }

pub fn member_new_axis(old_pane arc.Arc[Native], new_pane arc.Arc[Native], direction SplitDirection) Member {
	members := if direction.increasing() {
		[pane_member(old_pane), pane_member(new_pane)]
	} else {
		[pane_member(new_pane), pane_member(old_pane)]
	}
	return axis_member(new_axis(direction.axis(), members))
}

pub fn (member &Member) first_pane() arc.Arc[Native] {
	return if member.kind == .pane {
		member.panes[0].clone()
	} else {
		member.axes[0].members[0].first_pane()
	}
}

pub fn (member &Member) last_pane() arc.Arc[Native] {
	return if member.kind == .pane {
		member.panes[0].clone()
	} else {
		member.axes[0].members[member.axes[0].members.len - 1].last_pane()
	}
}

pub fn (member &Member) contains_pane(needle &arc.Arc[Native]) bool {
	if member.kind == .pane { return same(&member.panes[0], needle) }
	for child in &member.axes[0].members { if child.contains_pane(needle) { return true } }
	return false
}

pub fn (member &Member) full_height_column_count() int {
	return if member.kind == .pane { 1 } else { member.axes[0].full_height_column_count() }
}

pub fn (axis &PaneAxis) full_height_column_count() int {
	mut count := if axis.axis == .horizontal { 0 } else { 1 }
	for child in &axis.members {
		n := child.full_height_column_count()
		if axis.axis == .horizontal {
			count += n
		} else if n > count {
			count = n
		}
	}
	return if count > 0 { count } else { 1 }
}

pub fn (group &PaneGroup) full_height_column_count() int {
	return group.root().full_height_column_count()
}

pub fn (group &PaneGroup) first_pane() arc.Arc[Native] { return group.root().first_pane() }

pub fn (group &PaneGroup) last_pane() arc.Arc[Native] { return group.root().last_pane() }

struct PaneBorrow['a] implements Copy {
	value &'a arc.Arc[Native]
}

// The owned list contains borrowed pane handles. Its explicit root loan keeps
// the tree alive even when the V frontend loses provenance through an array.
pub struct PaneList['a] implements Drop {
	root &'a PaneGroup
mut:
	views   []PaneBorrow['a]
	storage arc.Arc[PaneTree] @[required]
pub:
	len int
}

pub fn (list &'b PaneList['a]) at['a, 'b](index int) &'b arc.Arc[Native] {
	return list.views[index].value
}

fn pane_group_reference['a](group &'a PaneGroup) &'a PaneGroup { return group }

@[markused]
fn (mut list PaneList['a]) drop['a]() {
	list.views = []PaneBorrow['a]{}
	list.storage.drop()
}

fn (member &'a Member) collect_panes['a](mut panes []PaneBorrow['a]) {
	if member.kind == .pane {
		panes << PaneBorrow['a]{ value: &member.panes[0] }
		return
	}
	for child in &member.axes[0].members { child.collect_panes(mut panes) }
}

pub fn (group &'a PaneGroup) panes['a]() PaneList['a] {
	mut panes := []PaneBorrow['a]{}
	group.root().collect_panes(mut panes)
	return PaneList['a]{ root: pane_group_reference(group), len: panes.len, views: panes, storage: group.storage.clone() }
}

pub fn (mut group PaneGroup) split(old_pane &arc.Arc[Native], new_pane &arc.Arc[Native], direction SplitDirection) {
	mut root := group.unique_root()

	mut found := false
	if root.kind == .pane {
		if same(&root.panes[0], old_pane) {
			root.replace(member_new_axis(old_pane.clone(), new_pane.clone(), direction))
			found = true
		}
	} else {
		found = root.axes[0].split(old_pane, new_pane, direction)
	}
	if !found {
		mut first := root.first_pane()
		if root.kind == .pane {
			root.replace(member_new_axis(first.clone(), new_pane.clone(), direction))
		} else {
			root.axes[0].split(&first, new_pane, direction)
		}
		first.drop()
	}
}

pub fn (mut axis PaneAxis) split(old_pane &arc.Arc[Native], new_pane &arc.Arc[Native], direction SplitDirection) bool {
	for i in 0 .. axis.members.len {
		if axis.members[i].kind == .axis {
			if axis.members[i].axes[0].split(old_pane, new_pane, direction) { return true }
		} else if same(&axis.members[i].panes[0], old_pane) {
			if direction.axis() == axis.axis {
				axis.insert_pane(i + if direction.increasing() { 1 } else { 0 }, new_pane)
			} else {
				axis.members[i] = member_new_axis(old_pane.clone(), new_pane.clone(), direction)
			}
			return true
		}
	}
	return false
}

pub fn (mut axis PaneAxis) insert_pane(index int, pane &arc.Arc[Native]) {
	axis.members.insert(index, pane_member(pane.clone()))
	axis.flexes.get().reset(axis.members.len)
}

pub fn (axis &'a PaneAxis) find_pane_at_border['a](direction SplitDirection) ?&'a arc.Arc[Native] {
	if axis.axis != direction.axis() || axis.members.len == 0 { return none }
	index := if direction.increasing() { axis.members.len - 1 } else { 0 }
	if axis.members[index].kind != .pane { return none }
	return &axis.members[index].panes[0]
}

pub fn (group &'a PaneGroup) find_pane_at_border['a](direction SplitDirection) ?&'a arc.Arc[Native] {
	if group.root().kind == .pane { return &group.root().panes[0] }
	return group.root().axes[0].find_pane_at_border(direction)
}

pub struct Removal implements Drop {
pub mut:
	members []Member
}

pub fn (mut removal Removal) take() Member { return removal.members.pop() }

@[markused]
pub fn (mut removal Removal) drop() { removal.members = []Member{} }

pub fn (mut axis PaneAxis) remove(pane &arc.Arc[Native]) !Removal {
	mut found := false
	mut removed_index := -1
	for i in 0 .. axis.members.len {
		if axis.members[i].kind == .axis {
			mut collapsed := axis.members[i].axes[0].remove(pane) or {
				drop_owned(err)
				continue
			}
			if collapsed.members.len > 0 { axis.members[i] = collapsed.take() }
			collapsed.drop()
			found = true
			break
		} else if same(&axis.members[i].panes[0], pane) {
			found = true
			removed_index = i
			break
		}
	}
	if !found { return error('Pane not found') }
	if removed_index >= 0 {
		axis.members.delete(removed_index)
		axis.flexes.get().reset(axis.members.len)
	}
	if axis.members.len == 1 {
		member := axis.members.pop()
		axis.flexes.get().reset(axis.members.len)
		return Removal{ members: [member] }
	}
	return Removal{}
}

pub fn (mut group PaneGroup) remove(pane &arc.Arc[Native]) !bool {
	mut root := group.unique_root()

	if root.kind == .pane { return false }
	mut collapsed := root.axes[0].remove(pane)!
	if collapsed.members.len > 0 { root.replace(collapsed.take()) }
	collapsed.drop()
	return true
}

pub fn (mut group PaneGroup) move_to_border(pane &arc.Arc[Native], direction SplitDirection) !bool {
	if border := group.find_pane_at_border(direction) {
		if same(border, pane) { return false }
	}
	if !group.remove(pane)! { return false }
	mut root := group.unique_root()
	if root.kind == .axis && root.axes[0].axis == direction.axis() {
		index := if direction.increasing() { root.axes[0].members.len } else { 0 }
		root.axes[0].insert_pane(index, pane)
		return true
	}
	members := if direction.increasing() {
		[root.clone(), pane_member(pane.clone())]
	} else {
		[pane_member(pane.clone()), root.clone()]
	}
	root.replace(axis_member(new_axis(direction.axis(), members)))
	return true
}

pub fn (axis &PaneAxis) reset_pane_sizes() {
	axis.flexes.get().reset(axis.members.len)
	for member in &axis.members { if member.kind == .axis { member.axes[0].reset_pane_sizes() } }
}

pub fn (mut group PaneGroup) reset_pane_sizes() {
	if group.root().kind == .axis { group.root().axes[0].reset_pane_sizes() }
}

pub fn (mut axis PaneAxis) swap(from &arc.Arc[Native], to &arc.Arc[Native]) {
	for i in 0 .. axis.members.len {
		if axis.members[i].kind == .axis {
			axis.members[i].axes[0].swap(from, to)
		} else if same(&axis.members[i].panes[0], from) {
			axis.members[i] = pane_member(to.clone())
		} else if same(&axis.members[i].panes[0], to) {
			axis.members[i] = pane_member(from.clone())
		}
	}
}

pub fn (mut group PaneGroup) swap(from &arc.Arc[Native], to &arc.Arc[Native]) {
	mut root := group.unique_root()

	if root.kind == .axis { root.axes[0].swap(from, to) }
}

pub fn (mut member Member) invert_pane_axies() {
	if member.kind == .axis {
		member.axes[0].axis = member.axes[0].axis.invert()
		for i in 0 .. member.axes[0].members.len { member.axes[0].members[i].invert_pane_axies() }
	}
}

pub fn (mut group PaneGroup) invert_axies() {
	mut root := group.unique_root()
	root.invert_pane_axies()
}
