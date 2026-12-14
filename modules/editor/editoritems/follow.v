// SPDX-License-Identifier: GPL-3.0-or-later
module editoritems

pub fn (editor &Editor) remote_id() OptionalId { return editor.remote_view }

pub struct StateSlot implements Owned {
pub mut:
	values []ProtoState
}

// The source future owns workspace/project and the taken protocol payload.
// A non-editor state stays in its slot. Running or dropping consumes the future.
pub struct FollowTask implements Owned, Drop {
mut:
	host      Host
	project   Entity
	remote_id u64
	state     ProtoState
}

pub fn from_state_proto(host &Host, _workspace Entity, project Entity, remote_id u64, mut slot StateSlot) ?FollowTask {
	if slot.values.len != 1 || !slot.values[0].is_editor { return none }
	state := slot.values.pop()
	return FollowTask{ host: host.clone(), project: project, remote_id: remote_id, state: state }
}

pub fn (task FollowTask) run() !Editor {
	mut owned := task
	defer { owned.drop() }
	mut ids := []u64{}
	for path in owned.state.path_excerpts {
		if path.buffer_id == 0 { return error('invalid zero BufferId') }
		if path.buffer_id !in ids { ids << path.buffer_id }
	}
	opened := await_request(&owned.host, Request{ kind: .open_buffer_ids, target: owned.project.id(), ids: ids }, [owned.project.clone()])!
	mut buffers := []Entity{}
	for id in opened.ids { buffers << adopt_entity(&owned.host, .buffer, id) }
	paths := deserialize_path_excerpts_and_wait_for_anchors(&owned.host, &owned.state.path_excerpts, &buffers)!
	mut buffer_ids := []u64{}
	for buffer in buffers { buffer_ids << buffer.id() }
	mut buffer_remotes := map[u64]u64{}
	for buffer in buffers {
		loaded := owned.host.snapshot(buffer.id())!
		if loaded.buffers.len == 1 { buffer_remotes[loaded.buffers[0].remote_id] = buffer.id() }
	}
	created := await_request(&owned.host, Request{
		kind:       .create_multibuffer
		target:     owned.project.id()
		ids:        buffer_ids
		flag:       owned.state.singleton && buffers.len == 1
		other_text: owned.state.title.clone()
	}, [owned.project.clone()])!
	if created.ids.len != 1 { return error('create_multibuffer must return one retained identity') }
	multibuffer := adopt_entity(&owned.host, .multibuffer, created.ids[0])
	if !owned.state.singleton || buffers.len != 1 {
		for path in paths {
			if native_id := buffer_remotes[path.buffer_id] {
				owned.host.command(Command{ kind: .update_path_excerpts, target: multibuffer.id(), secondary: native_id, path: path.clone() })!
			}
		}
	}
	result := await_request(&owned.host, Request{ kind: .create_editor, target: owned.project.id(), secondary: multibuffer.id() },
		[owned.project.clone(), multibuffer.clone()])!
	if result.ids.len != 1 { return error('create_editor must return one retained identity') }
	entity := adopt_entity(&owned.host, .editor, result.ids[0])
	mut editor := new_editor(owned.host.clone(), entity, owned.project.clone(), multibuffer)
	editor.remote_view = OptionalId{ present: true, value: owned.remote_id }
	owned.host.command(Command{ kind: .materialize_editor_text, target: editor.entity.id() })!
	message := Update{
		selections:        owned.state.selections.clone()
		pending_selection: owned.state.pending_selection.clone()
		scroll_top_anchor: owned.state.scroll_top_anchor
		scroll_x:          owned.state.scroll_x
		scroll_y:          owned.state.scroll_y
	}
	editor.apply_update_proto(message)!
	return editor
}

pub fn (mut editor Editor) set_leader_id(leader OptionalId) ! {
	editor.leader = leader
	if leader.present {
		editor.host.command(Command{ kind: .remove_active_selections, target: editor.multibuffer.id() })!
	} else if editor.focused {
		editor.host.command(Command{
			kind:       .set_active_selections
			target:     editor.multibuffer.id()
			selections: editor.selections.clone()
			flag:       editor.line_mode
			number:     u64(editor.cursor_shape)
		})!
	}
	editor.host.command(Command{ kind: .notify, target: editor.entity.id() })!
}

pub fn (editor &Editor) to_state_proto() ![]ProtoState {
	snapshot := editor.host.snapshot(editor.entity.id())!
	if snapshot.singleton && snapshot.buffers.len == 1 && snapshot.buffers[0].file.is_private {
		return []ProtoState{}
	}
	mut paths := []ProtoPathExcerpts{}
	for entry in snapshot.excerpts {
		for range in entry.ranges {
			serialized := serialize_excerpt_range(range)
			if paths.len > 0 && paths.last().buffer_id == entry.buffer_id {
				mut last := paths.pop()
				mut ranges := last.ranges.clone()
				ranges << serialized
				paths << ProtoPathExcerpts{ has_path: last.has_path, path_key: last.path_key.clone(), buffer_id: last.buffer_id, ranges: ranges }
			} else {
				paths << ProtoPathExcerpts{ has_path: true, path_key: serialize_path_key(&entry.path_key), buffer_id: entry.buffer_id, ranges: [serialized] }
			}
		}
	}
	mut selections := []ProtoSelection{}
	for selection in editor.selections { selections << serialize_selection(selection) }
	mut pending := []ProtoSelection{}
	for selection in editor.pending_selection { pending << serialize_selection(selection) }
	return [ProtoState{
		singleton:         snapshot.singleton
		title:             snapshot.explicit_title.clone()
		path_excerpts:     paths
		selections:        selections
		pending_selection: pending
		scroll_top_anchor: serialize_anchor(editor.scroll.anchor)
		scroll_x:          editor.scroll.x
		scroll_y:          editor.scroll.y
	}]
}

pub fn to_follow_event(event &EditorEvent) ?FollowEvent {
	if event.kind == .edited { return .unfollow }
	if event.kind in [.selections_changed, .scroll_position_changed] && event.local {
		return .unfollow
	}
	return none
}

pub fn (editor &Editor) add_event_to_update_proto(event &EditorEvent, mut updates []Update) bool {
	if updates.len == 0 { updates << Update{} }
	match event.kind {
		.buffer_ranges_updated {
			mut ranges := []ProtoExcerptRange{}
			for range in event.path.ranges { ranges << serialize_excerpt_range(range) }
			updates[0].updated_paths << ProtoPathExcerpts{ has_path: true, path_key: serialize_path_key(&event.path.path_key), buffer_id: event.path.buffer_id, ranges: ranges }
			return true
		}
		.buffers_removed {
			updates[0].deleted_buffers << event.removed_buffer_ids
			return true
		}
		.scroll_position_changed {
			if event.autoscroll { return false }
			updates[0].scroll_top_anchor = serialize_anchor(editor.scroll.anchor)
			updates[0].scroll_x = editor.scroll.x
			updates[0].scroll_y = editor.scroll.y
			return true
		}
		.selections_changed {
			mut selections := []ProtoSelection{}
			for selection in editor.selections { selections << serialize_selection(selection) }
			mut pending := []ProtoSelection{}
			for selection in editor.pending_selection { pending << serialize_selection(selection) }
			updates[0].selections = selections
			updates[0].pending_selection = pending
			return true
		}
		else { return false }
	}
}

pub fn (mut editor Editor) apply_update_proto(message Update) ! {
	weak := editor.entity.downgrade()!
	result := update_editor_from_message(&editor.host, weak, editor.project.clone(), message)!
	if result.selections.len > 0 || result.pending.len > 0 {
		editor.selections = result.selections.clone()
		editor.pending_selection = result.pending.clone()
	} else if result.has_scroll {
		editor.scroll = result.scroll
	}
}

pub fn (editor &Editor) is_project_item() bool { return true }

pub fn (editor &Editor) dedup(existing &Editor) !bool {
	one := editor.host.snapshot(editor.entity.id())!
	two := existing.host.snapshot(existing.entity.id())!
	return one.singleton && two.singleton && one.buffers.len == 1 && two.buffers.len == 1 && one.buffers[0].id == two.buffers[0].id
}

pub fn (mut editor Editor) update_agent_location(location TextAnchor) ! {
	snapshot := editor.host.snapshot(editor.entity.id())!
	core := editor.host.core.get()
	position := core.api.resolve_anchor(core.id, &snapshot, location) or { return }
	selection := Selection{ start: position, end: position }
	editor.selections = [selection]
	editor.pending_selection = []Selection{}
	editor.host.command(Command{ kind: .set_remote_selections, target: editor.entity.id(), selections: [selection] })!
	editor.host.command(Command{ kind: .autoscroll_focused, target: editor.entity.id() })!
}

pub struct AppliedUpdate implements IClone {
pub:
	selections []Selection
	pending    []Selection
	has_scroll bool
	scroll     ScrollAnchor
}

pub fn update_editor_from_message(host &Host, weak WeakEntity, project Entity, message Update) !AppliedUpdate {
	// Open all of the buffers of which excerpts were added to the editor.
	mut ids := []u64{}
	for path in message.updated_paths {
		if path.buffer_id == 0 { return error('invalid zero BufferId') }
		if path.buffer_id !in ids { ids << path.buffer_id }
	}
	opened := await_request(host, Request{ kind: .open_buffer_ids, target: project.id(), ids: ids }, [project.clone()])!
	mut buffers := []Entity{}
	for id in opened.ids { buffers << adopt_entity(host, .buffer, id) }
	paths := deserialize_path_excerpts_and_wait_for_anchors(host, &message.updated_paths, &buffers)!
	mut entity := weak.upgrade() or { return error('editor dropped while applying update') }
	// Update the editor's excerpts before taking the snapshot used below.
	core := host.core.get()
	for path in paths {
		if native_id := core.api.buffer_for_id(core.id, project.id(), path.buffer_id) {
			mut buffer := adopt_entity(host, .buffer, native_id)
			defer { buffer.drop() }
			host.command(Command{ kind: .update_path_excerpts, target: entity.id(), secondary: buffer.id(), path: path.clone() })!
		}
	}
	for id in message.deleted_buffers {
		if id != 0 {
			host.command(Command{ kind: .remove_buffer_excerpts, target: entity.id(), number: id })!
		}
	}
	snapshot := host.snapshot(entity.id())!
	// Deserialize the editor state, omitting malformed/unresolvable anchors.
	mut selections := []Selection{}
	for source in message.selections {
		if selection := deserialize_selection(host, source, &snapshot) { selections << selection }
	}
	mut pending := []Selection{}
	for source in message.pending_selection {
		if selection := deserialize_selection(host, source, &snapshot) { pending << selection }
	}
	mut scroll := []Anchor{}
	if anchor := deserialize_anchor(host, message.scroll_top_anchor, &snapshot) { scroll << anchor }
	mut anchors := []Anchor{}
	for selection in selections {
		anchors << selection.start
		anchors << selection.end
	}
	for selection in pending {
		anchors << selection.start
		anchors << selection.end
	}
	anchors << scroll
	// Wait until all referenced buffer operations have arrived before changing
	// the editor's selection or scroll state.
	mut wait := start_task(host, Request{ kind: .wait_editor_anchors, target: entity.id(), editor_anchors: anchors }, []Entity{})!
	entity.drop()
	defer { wait.drop() }
	wait.wait()!
	mut current := weak.upgrade() or { return error('editor dropped while waiting for anchors') }
	defer { current.drop() }
	// Update the editor's state. A selection takes precedence over scroll.
	if selections.len > 0 || pending.len > 0 {
		host.command(Command{ kind: .set_remote_selections, target: current.id(), selections: selections.clone(), pending: pending.clone() })!
		host.command(Command{ kind: .autoscroll_newest, target: current.id() })!
	} else if scroll.len > 0 {
		host.command(Command{ kind: .scroll_remote, target: current.id(), scroll: ScrollAnchor{ anchor: scroll[0], x: message.scroll_x, y: message.scroll_y } })!
	}
	return AppliedUpdate{
		selections: selections
		pending:    pending
		has_scroll: scroll.len > 0
		scroll:     ScrollAnchor{ anchor: if scroll.len > 0 { scroll[0] } else { Anchor{} }, x: message.scroll_x, y: message.scroll_y }
	}
}

pub fn serialize_selection(selection Selection) ProtoSelection {
	return ProtoSelection{ id: selection.id, start: serialize_anchor(selection.start), end: serialize_anchor(selection.end), reversed: selection.reversed }
}

fn serialize_text_anchor(anchor TextAnchor) ProtoAnchor {
	return ProtoAnchor{
		present:    true
		replica_id: anchor.replica_id
		timestamp:  anchor.timestamp
		offset:     anchor.offset
		bias:       if anchor.bias == .left { 0 } else { 1 }
		buffer_id:  OptionalId{ present: anchor.buffer_id != 0, value: anchor.buffer_id }
	}
}

pub fn serialize_anchor(anchor Anchor) ProtoEditorAnchor {
	return match anchor.kind {
		.min { ProtoEditorAnchor{ present: true, anchor: ProtoAnchor{ present: true, bias: 0 } } }
		.max {
			ProtoEditorAnchor{ present: true, anchor: ProtoAnchor{ present: true, replica_id: ~u32(0), timestamp: ~u32(0), offset: ~u64(0), bias: 1 } }
		}
		.excerpt { ProtoEditorAnchor{ present: true, anchor: serialize_text_anchor(anchor.text) } }
	}
}

pub fn serialize_excerpt_range(range ExcerptRange) ProtoExcerptRange {
	return ProtoExcerptRange{
		context_start: serialize_text_anchor(range.context.start)
		context_end:   serialize_text_anchor(range.context.end)
		primary_start: serialize_text_anchor(range.primary.start)
		primary_end:   serialize_text_anchor(range.primary.end)
	}
}

pub fn deserialize_path_excerpts_and_wait_for_anchors(host &Host, source &[]ProtoPathExcerpts, buffers &[]Entity) ![]PathExcerpts {
	mut paths := []PathExcerpts{}
	for entry in source {
		if !entry.has_path || entry.buffer_id == 0 { continue }
		key := deserialize_path_key(host, entry.path_key.clone()) or { continue }
		mut ranges := []ExcerptRange{}
		for value in entry.ranges {
			if range := deserialize_excerpt_range(value) { ranges << range }
		}
		paths << PathExcerpts{ path_key: key, buffer_id: entry.buffer_id, ranges: ranges }
	}
	mut waits := []Task{}
	for buffer in buffers {
		snapshot := host.snapshot(buffer.id())!
		if snapshot.buffers.len != 1 { return error('buffer snapshot missing remote BufferId') }
		remote_id := snapshot.buffers[0].remote_id
		mut anchors := []TextAnchor{}
		for path in paths {
			if path.buffer_id != remote_id { continue }
			for range in path.ranges {
				anchors << range.context.start
				anchors << range.context.end
				anchors << range.primary.start
				anchors << range.primary.end
			}
		}
		waits << start_task(host, Request{ kind: .wait_text_anchors, target: buffer.id(), anchors: anchors }, []Entity{})!
	}
	// Without this wait, anchor resolution can race ahead of the leader's
	// pending operations and trip panic_bad_anchor on a stale snapshot.
	for mut wait in waits {
		wait.wait()!
		wait.drop()
	}
	return paths
}

fn deserialize_text_anchor(anchor ProtoAnchor) ?TextAnchor {
	if !anchor.present || anchor.bias !in [0, 1] || !anchor.buffer_id.present || anchor.buffer_id.value == 0 {
		return none
	}
	return TextAnchor{
		replica_id: anchor.replica_id
		timestamp:  anchor.timestamp
		offset:     anchor.offset
		bias:       if anchor.bias == 0 { .left } else { .right }
		buffer_id:  anchor.buffer_id.value
	}
}

pub fn deserialize_excerpt_range(range ProtoExcerptRange) ?ExcerptRange {
	start := deserialize_text_anchor(range.context_start) or { return none }
	end := deserialize_text_anchor(range.context_end) or { return none }
	context := TextAnchorRange{ start: start, end: end }
	mut primary := context
	if a := deserialize_text_anchor(range.primary_start) {
		if b := deserialize_text_anchor(range.primary_end) {
			primary = TextAnchorRange{ start: a, end: b }
		}
	}
	return ExcerptRange{ context: context, primary: primary }
}

pub fn deserialize_selection(host &Host, selection ProtoSelection, snapshot &Snapshot) ?Selection {
	start := deserialize_anchor(host, selection.start, snapshot) or { return none }
	end := deserialize_anchor(host, selection.end, snapshot) or { return none }
	return Selection{ id: selection.id, start: start, end: end, reversed: selection.reversed }
}

pub fn deserialize_anchor(host &Host, editor_anchor ProtoEditorAnchor, snapshot &Snapshot) ?Anchor {
	if !editor_anchor.present || !editor_anchor.anchor.present { return none }
	anchor := editor_anchor.anchor
	if anchor.buffer_id.present && anchor.buffer_id.value != 0 {
		text := deserialize_text_anchor(anchor) or { return none }
		core := host.core.get()
		return core.api.resolve_anchor(core.id, snapshot, text)
	}
	return match anchor.bias {
		0 { Anchor{ kind: .min } }
		1 { Anchor{ kind: .max } }
		else { none }
	}
}

@[markused]
pub fn (mut owner FollowTask) drop() {
	owner.state = ProtoState{}
	owner.project.drop()
	owner.host.drop()
}
