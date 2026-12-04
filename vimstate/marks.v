// SPDX-License-Identifier: GPL-3.0-or-later
module vimstate

import sync.arc

fn anchor_group_index(groups &[]AnchorGroup, id u64) int {
	for i in 0 .. groups.len { if groups[i].entity_id == id { return i } }
	return -1
}

fn text_group_index(groups &[]TextAnchorGroup, id u64) int {
	for i in 0 .. groups.len { if groups[i].buffer_id == id { return i } }
	return -1
}

fn anchors_index(entries &[]NamedAnchors, name &string) int {
	for i in 0 .. entries.len { if entries[i].name == *name { return i } }
	return -1
}

fn text_anchors_index(entries &[]NamedTextAnchors, name &string) int {
	for i in 0 .. entries.len { if entries[i].name == *name { return i } }
	return -1
}

fn points_index(table &PointTable, name &string) int {
	for i in 0 .. table.entries.len { if table.entries[i].name == *name { return i } }
	return -1
}

fn path_index(entries &[]SerializedPath, path &PathValue) int {
	for i in 0 .. entries.len { if entries[i].path.get().raw == path.raw { return i } }
	return -1
}

fn location_index(entries &[]NamedLocation, name &string) int {
	for i in 0 .. entries.len { if entries[i].name == *name { return i } }
	return -1
}

fn watched_index(entries &[]WatchedBuffer, id u64) int {
	for i in 0 .. entries.len { if entries[i].buffer_id == id { return i } }
	return -1
}

fn (mut table PointTable) set(name string, points []Point) {
	i := points_index(table, &name)
	entry := NamedPoints{ name: name, points: points }
	if i < 0 { table.entries << entry } else { table.entries[i] = entry }
}

fn (mut table PointTable) remove(name &string) {
	i := points_index(table, name)
	if i >= 0 { table.entries.delete(i) }
}

fn (table &PointTable) equals(other &PointTable) bool {
	if table.entries.len != other.entries.len { return false }
	for i in 0 .. table.entries.len {
		entry := &table.entries[i]
		j := points_index(other, &entry.name)
		if j < 0 || entry.points != other.entries[j].points { return false }
	}
	return true
}

fn (mut state MarksState) set_location(name string, location MarkLocation) {
	i := location_index(&state.global_marks, &name)
	entry := NamedLocation{ name: name, location: location }
	if i < 0 { state.global_marks << entry } else { state.global_marks[i] = entry }
}

fn (mut state MarksState) set_buffer_marks(id u64, entries []NamedTextAnchors) {
	i := text_group_index(&state.buffer_marks, id)
	group := TextAnchorGroup{ buffer_id: id, entries: entries }
	if i < 0 { state.buffer_marks << group } else { state.buffer_marks[i] = group }
}

fn (mut state MarksState) set_serialized(path arc.Arc[vimstate.PathValue], marks PointTable) {
	i := path_index(&state.serialized_marks, path.get())
	entry := SerializedPath{ path: path, marks: marks }
	if i < 0 { state.serialized_marks << entry } else { state.serialized_marks[i] = entry }
}

pub fn new_marks_state(workspace &arc.Arc[vimstate.Resource], host &Host) arc.Arc[vimstate.Resource] {
	owner := host.new_marks_entity()
	snapshot := host.workspace_snapshot(workspace.get())
	store := host.project_buffer_store(snapshot.project.get())
	subscription := host.subscribe_buffer_store(store.get(), owner.downgrade())
	mut state := MarksState{ owner: owner.downgrade(), workspace: workspace.downgrade(), subscription: subscription }
	state.load(host)
	host.install_marks_state(owner.get(), state)
	drop_owned(store)
	drop_owned(snapshot)
	return owner
}

pub fn (mut state MarksState) on_buffer_added(buffer &arc.Arc[vimstate.Resource], host &Host) {
	state.on_buffer_loaded(buffer, host)
}

pub fn (state &MarksState) workspace_id(host &Host) ?i64 {
	if workspace := state.workspace.upgrade() {
		snapshot := host.workspace_snapshot(workspace.get())
		id := snapshot.database_id
		drop_owned(snapshot)
		drop_owned(workspace)
		return id
	}
	return none
}

pub fn (state &MarksState) project(host &Host) []arc.Arc[vimstate.Resource] {
	if workspace := state.workspace.upgrade() {
		snapshot := host.workspace_snapshot(workspace.get())
		result := [snapshot.project.clone()]
		drop_owned(snapshot)
		drop_owned(workspace)
		return result
	}
	return []arc.Arc[vimstate.Resource]{}
}

pub fn (mut state MarksState) load(host &Host) {
	host.schedule_load(LoadMarksJob{ state: state.owner.clone() })
}

fn (job &LoadMarksJob) workspace_id(host &Host) ?i64 {
	if state := job.state.upgrade() {
		result := host.marks_workspace_id(state.get(), host)
		drop_owned(state)
		return result
	}
	return none
}

pub fn (job LoadMarksJob) run(host &Host) {
	defer { drop_owned(job) }
	id := job.workspace_id(host) or { return }
	db := host.global_db()
	defer { drop_owned(db) }
	marks := db.get_marks(id, host) or {
		message := err.msg()
		host.log_error(&message)
		return
	}
	paths := db.get_global_marks_paths(id, host) or {
		message := err.msg()
		host.log_error(&message)
		drop_owned(marks)
		return
	}
	loaded := LoadedMarks{ marks: marks, global_paths: paths }
	if state := job.state.upgrade() {
		host.apply_loaded(state.get(), loaded, host)
		drop_owned(state)
	} else {
		drop_owned(loaded)
	}
}

pub fn (mut state MarksState) loaded(loaded LoadedMarks, host &Host) {
	defer { drop_owned(loaded) }
	projects := state.project(host)
	defer { drop_owned(projects) }
	if projects.len == 0 { return }
	for i in 0 .. loaded.marks.len {
		mark := &loaded.marks[i]
		mut index := path_index(&state.serialized_marks, mark.path.get())
		if index < 0 {
			state.serialized_marks << SerializedPath{ path: mark.path.clone() }
			index = state.serialized_marks.len - 1
		}
		state.serialized_marks[index].marks.set(mark.name.clone(), mark.points.clone())
	}
	for i in 0 .. loaded.global_paths.len {
		entry := &loaded.global_paths[i]
		state.set_location(entry.name.clone(), path_location(entry.path.clone()))
		worktrees := host.project_worktrees(projects[0].get())
		mut project_path := []ProjectPath{}
		for j in 0 .. worktrees.len {
			worktree := &worktrees[j]
			relative := host.strip_prefix(entry.path.get(), worktree.abs_path.get())
			if !relative.present { continue }
			path := host.relative_path(&relative.text, worktree.style) or {
				message := err.msg()
				host.log_error(&message)
				continue
			}
			project_path << ProjectPath{ worktree_id: worktree.id, path: path }
			break
		}
		if project_path.len > 0 {
			path_copy := project_path[0].clone()
			buffers := host.open_buffer(projects[0].get(), &path_copy)
			drop_owned(path_copy)
			if buffers.len > 0 { state.on_buffer_loaded(&buffers[0], host) }
			drop_owned(buffers)
		}
		drop_owned(project_path)
		drop_owned(worktrees)
	}
}

pub fn (mut state MarksState) on_buffer_loaded(buffer &arc.Arc[vimstate.Resource], host &Host) {
	projects := state.project(host)
	defer { drop_owned(projects) }
	if projects.len == 0 { return }
	project_paths := host.buffer_project_path(buffer.get())
	defer { drop_owned(project_paths) }
	if project_paths.len == 0 { return }
	paths := host.absolute_path(projects[0].get(), &project_paths[0])
	defer { drop_owned(paths) }
	if paths.len == 0 { return }
	index := path_index(&state.serialized_marks, paths[0].get())
	if index < 0 { return }
	mut loaded_marks := []NamedTextAnchors{}
	entries := state.serialized_marks[index].marks.entries.clone()
	defer { drop_owned(entries) }
	for i in 0 .. entries.len {
		entry := &entries[i]
		mut anchors := []TextAnchor{}
		for point in entry.points {
			anchors << host.anchor_before(buffer.get(), host.clip_point(buffer.get(), point, .left))
		}
		loaded_marks << NamedTextAnchors{ name: entry.name.clone(), anchors: anchors }
	}
	state.set_buffer_marks(host.buffer_id(buffer.get()), loaded_marks)
	state.watch_buffer(path_location(paths[0].clone()), buffer, host)
}

pub fn (mut state MarksState) serialize_buffer_marks(path arc.Arc[vimstate.PathValue], buffer &arc.Arc[vimstate.Resource], host &Host) {
	defer { drop_owned(path) }
	mut new_points := PointTable{}
	group := text_group_index(&state.buffer_marks, host.buffer_id(buffer.get()))
	if group >= 0 {
		entries := state.buffer_marks[group].entries.clone()
		defer { drop_owned(entries) }
		for i in 0 .. entries.len {
			entry := &entries[i]
			points := host.summaries_for_anchors(buffer.get(), &entry.anchors)
			new_points.set(entry.name.clone(), points)
		}
	}
	old_index := path_index(&state.serialized_marks, path.get())
	if old_index >= 0 && state.serialized_marks[old_index].marks.equals(&new_points) {
		drop_owned(new_points)
		return
	}
	old_points := if old_index >= 0 {
		state.serialized_marks[old_index].marks.clone()
	} else {
		PointTable{}
	}
	defer { drop_owned(old_points) }
	mut to_write := PointTable{}
	for i in 0 .. new_points.entries.len {
		entry := &new_points.entries[i]
		location := location_index(&state.global_marks, &entry.name)
		matches := location >= 0 && state.global_marks[location].location.kind == .path && state.global_marks[location].location.paths[0].get().raw == path.get().raw
		if state.is_global_mark(&entry.name, host) && !matches {
			if id := state.workspace_id(host) {
				db := host.global_db()
				host.schedule_database(DatabaseJob{ kind: .set_global_path, connection: db.connection.clone(), workspace_id: id, path: [path.clone()], name: entry.name.clone() })
				drop_owned(db)
			}
			state.set_location(entry.name.clone(), path_location(path.clone()))
		}
		old := points_index(&old_points, &entry.name)
		if old < 0 || old_points.entries[old].points != entry.points {
			to_write.set(entry.name.clone(), entry.points.clone())
		}
	}
	state.set_serialized(path.clone(), new_points)
	if id := state.workspace_id(host) {
		db := host.global_db()
		host.schedule_database(DatabaseJob{ kind: .set_marks, connection: db.connection.clone(), workspace_id: id, path: [path.clone()], marks: to_write })
		drop_owned(db)
	} else {
		drop_owned(to_write)
	}
}

pub fn (state &MarksState) is_global_mark(key &string, host &Host) bool {
	if key.len == 0 { return false }
	chars := key.runes()
	first := chars[0]
	return host.is_uppercase(first) || first >= `0` && first <= `9`
}

pub fn (mut state MarksState) rename_buffer(old_path MarkLocation, new_path arc.Arc[vimstate.PathValue], buffer &arc.Arc[vimstate.Resource], host &Host) {
	defer { drop_owned(old_path) }
	if old_path.kind == .buffer {
		index := anchor_group_index(&state.multibuffer_marks, old_path.entity_id)
		if index >= 0 {
			entries := state.multibuffer_marks[index].entries.clone()
			state.multibuffer_marks.delete(index)
			mut converted := []NamedTextAnchors{}
			for i in 0 .. entries.len {
				entry := &entries[i]
				mut anchors := []TextAnchor{}
				for anchor in entry.anchors {
					if raw := host.raw_text_anchor(anchor) { anchors << raw }
				}
				converted << NamedTextAnchors{ name: entry.name.clone(), anchors: anchors }
			}
			state.set_buffer_marks(host.buffer_id(buffer.get()), converted)
			drop_owned(entries)
		}
	}
	state.watch_buffer(path_location(new_path.clone()), buffer, host)
	state.serialize_buffer_marks(new_path, buffer, host)
}

pub fn (state &MarksState) path_for_buffer(buffer &arc.Arc[vimstate.Resource], host &Host) []arc.Arc[vimstate.PathValue] {
	paths := host.buffer_project_path(buffer.get())
	defer { drop_owned(paths) }
	if paths.len == 0 { return []arc.Arc[vimstate.PathValue]{} }
	projects := state.project(host)
	defer { drop_owned(projects) }
	if projects.len == 0 { return []arc.Arc[vimstate.PathValue]{} }
	return host.absolute_path(projects[0].get(), &paths[0])
}

pub fn (state &MarksState) points_at(location &MarkLocation, multibuffer &arc.Arc[vimstate.Resource], host &Host) bool {
	if location.kind == .buffer { return location.entity_id == host.entity_id(multibuffer.get()) }
	buffers := host.multibuffer_singleton(multibuffer.get())
	defer { drop_owned(buffers) }
	if buffers.len == 0 { return false }
	paths := state.path_for_buffer(&buffers[0], host)
	defer { drop_owned(paths) }
	return paths.len > 0 && location.paths[0].get().raw == paths[0].get().raw
}

pub fn (mut state MarksState) watch_buffer(location MarkLocation, buffer &arc.Arc[vimstate.Resource], host &Host) {
	changed := host.subscribe_buffer(buffer.get(), state.owner.clone(), .changed)
	released := host.subscribe_buffer(buffer.get(), state.owner.clone(), .released)
	id := host.buffer_id(buffer.get())
	index := watched_index(&state.watched_buffers, id)
	watched := WatchedBuffer{ buffer_id: id, location: location, changed: changed, released: released }
	if index < 0 {
		state.watched_buffers << watched
	} else {
		state.watched_buffers[index] = watched
	}
}

pub fn (mut state MarksState) on_buffer_event(buffer &arc.Arc[vimstate.Resource], event BufferEvent, host &Host) {
	match event {
		.edited {
			paths := state.path_for_buffer(buffer, host)
			if paths.len > 0 { state.serialize_buffer_marks(paths[0].clone(), buffer, host) }
			drop_owned(paths)
		}
		.file_handle_changed {
			index := watched_index(&state.watched_buffers, host.buffer_id(buffer.get()))
			if index < 0 { return }
			old := state.watched_buffers[index].location.clone()
			paths := state.path_for_buffer(buffer, host)
			if paths.len > 0 {
				state.rename_buffer(old, paths[0].clone(), buffer, host)
			} else {
				drop_owned(old)
			}
			drop_owned(paths)
		}
		.other {}
	}
}

pub fn (mut state MarksState) on_buffer_release(buffer_id u64) {
	watched := watched_index(&state.watched_buffers, buffer_id)
	if watched >= 0 { state.watched_buffers.delete(watched) }
	marks := text_group_index(&state.buffer_marks, buffer_id)
	if marks >= 0 { state.buffer_marks.delete(marks) }
}

pub fn (mut state MarksState) set_mark(name string, multibuffer &arc.Arc[vimstate.Resource], anchors []Anchor, host &Host) {
	defer { drop_owned(anchors) }
	snapshot := host.multibuffer_snapshot(multibuffer.get())
	defer { drop_owned(snapshot) }
	buffers := host.multibuffer_singleton(multibuffer.get())
	defer { drop_owned(buffers) }
	paths := if buffers.len > 0 {
		state.path_for_buffer(&buffers[0], host)
	} else {
		[]arc.Arc[vimstate.PathValue]{}
	}
	defer { drop_owned(paths) }
	is_global := state.is_global_mark(&name, host)
	if is_global && location_index(&state.global_marks, &name) >= 0 {
		state.delete_mark(name.clone(), multibuffer, host)
	}
	if paths.len == 0 {
		id := host.entity_id(multibuffer.get())
		mut group := anchor_group_index(&state.multibuffer_marks, id)
		if group < 0 {
			state.multibuffer_marks << AnchorGroup{ entity_id: id }
			group = state.multibuffer_marks.len - 1
		}
		index := anchors_index(&state.multibuffer_marks[group].entries, &name)
		entry := NamedAnchors{ name: name.clone(), anchors: anchors.clone() }
		if index < 0 {
			state.multibuffer_marks[group].entries << entry
		} else {
			state.multibuffer_marks[group].entries[index] = entry
		}
		if is_global { state.set_location(name.clone(), buffer_location(id)) }
		if buffers.len > 0 && watched_index(&state.watched_buffers, host.buffer_id(buffers[0].get())) < 0 {
			state.watch_buffer(buffer_location(id), &buffers[0], host)
		}
		return
	}
	if buffers.len == 0 { return }
	id := host.buffer_id(buffers[0].get())
	mut group := text_group_index(&state.buffer_marks, id)
	if group < 0 {
		state.buffer_marks << TextAnchorGroup{ buffer_id: id }
		group = state.buffer_marks.len - 1
	}
	mut converted := []TextAnchor{}
	for anchor in anchors {
		if text := host.anchor_to_buffer_anchor(snapshot.owner.get(), anchor) { converted << text }
	}
	index := text_anchors_index(&state.buffer_marks[group].entries, &name)
	entry := NamedTextAnchors{ name: name.clone(), anchors: converted }
	if index < 0 {
		state.buffer_marks[group].entries << entry
	} else {
		state.buffer_marks[group].entries[index] = entry
	}
	if watched_index(&state.watched_buffers, id) < 0 {
		state.watch_buffer(path_location(paths[0].clone()), &buffers[0], host)
	}
	if is_global { state.set_location(name.clone(), path_location(paths[0].clone())) }
	state.serialize_buffer_marks(paths[0].clone(), &buffers[0], host)
}

pub fn (state &MarksState) get_mark(name &string, multibuffer &arc.Arc[vimstate.Resource], host &Host) []Mark {
	mut output := []Mark{}
	state.append_mark(name, multibuffer, host, mut output)
	return output
}

fn (state &MarksState) append_mark(name &string, multibuffer &arc.Arc[vimstate.Resource], host &Host, mut result []Mark) {
	target := location_index(&state.global_marks, name)
	if !state.is_global_mark(name, host) || target >= 0 && state.points_at(&state.global_marks[target].location, multibuffer, host) {
		group := anchor_group_index(&state.multibuffer_marks, host.entity_id(multibuffer.get()))
		if group >= 0 {
			index := anchors_index(&state.multibuffer_marks[group].entries, name)
			if index < 0 { return }
			result << Mark{ kind: .local, anchors: state.multibuffer_marks[group].entries[index].anchors.clone() }
			return
		}
		snapshot := host.multibuffer_snapshot(multibuffer.get())
		defer { drop_owned(snapshot) }
		id := snapshot.singleton_id or { return }
		group2 := text_group_index(&state.buffer_marks, id)
		if group2 >= 0 {
			index := text_anchors_index(&state.buffer_marks[group2].entries, name)
			if index < 0 { return }
			mut anchors := []Anchor{}
			for text in state.buffer_marks[group2].entries[index].anchors {
				if anchor := host.anchor_in_excerpt(snapshot.owner.get(), text) {
					anchors << anchor
				}
			}
			result << Mark{ kind: .local, anchors: anchors }
			return
		}
	}
	if target < 0 { return }
	location := &state.global_marks[target].location
	if location.kind == .buffer {
		group := anchor_group_index(&state.multibuffer_marks, location.entity_id)
		if group < 0 { return }
		index := anchors_index(&state.multibuffer_marks[group].entries, name)
		if index < 0 { return }
		result << Mark{ kind: .buffer, entity_id: location.entity_id, anchors: state.multibuffer_marks[group].entries[index].anchors.clone() }
		return
	}
	path := path_index(&state.serialized_marks, location.paths[0].get())
	if path < 0 { return }
	index := points_index(&state.serialized_marks[path].marks, name)
	if index < 0 { return }
	result << Mark{ kind: .path, paths: [location.paths[0].clone()], points: state.serialized_marks[path].marks.entries[index].points.clone() }
	return
}

pub fn (mut state MarksState) delete_mark(name string, multibuffer &arc.Arc[vimstate.Resource], host &Host) {
	target := location_index(&state.global_marks, &name)
	mut paths := []arc.Arc[vimstate.PathValue]{}
	if target >= 0 {
		location := state.global_marks[target].location.clone()
		defer { drop_owned(location) }
		if id := state.workspace_id(host) {
			db := host.global_db()
			host.schedule_database(DatabaseJob{ kind: .delete_global_path, connection: db.connection.clone(), workspace_id: id, name: name.clone() })
			drop_owned(db)
		}
		for i in 0 .. state.buffer_marks.len {
			j := text_anchors_index(&state.buffer_marks[i].entries, &name)
			if j >= 0 { state.buffer_marks[i].entries.delete(j) }
		}
		if location.kind == .buffer {
			group := anchor_group_index(&state.multibuffer_marks, location.entity_id)
			if group >= 0 {
				index := anchors_index(&state.multibuffer_marks[group].entries, &name)
				if index >= 0 { state.multibuffer_marks[group].entries.delete(index) }
			}
			return
		}
		paths << location.paths[0].clone()
	} else {
		group := anchor_group_index(&state.multibuffer_marks, host.entity_id(multibuffer.get()))
		if group >= 0 {
			index := anchors_index(&state.multibuffer_marks[group].entries, &name)
			if index >= 0 { state.multibuffer_marks[group].entries.delete(index) }
		}
		buffers := host.multibuffer_singleton(multibuffer.get())
		defer { drop_owned(buffers) }
		if buffers.len == 0 { return }
		buffer_group := text_group_index(&state.buffer_marks, host.buffer_id(buffers[0].get()))
		if buffer_group >= 0 {
			index := text_anchors_index(&state.buffer_marks[buffer_group].entries, &name)
			if index >= 0 { state.buffer_marks[buffer_group].entries.delete(index) }
		}
		paths = state.path_for_buffer(&buffers[0], host)
		if paths.len == 0 { return }
	}
	defer { drop_owned(paths) }
	global_index := location_index(&state.global_marks, &name)
	if global_index >= 0 { state.global_marks.delete(global_index) }
	serialized := path_index(&state.serialized_marks, paths[0].get())
	if serialized >= 0 { state.serialized_marks[serialized].marks.remove(&name) }
	if id := state.workspace_id(host) {
		db := host.global_db()
		host.schedule_database(DatabaseJob{ kind: .delete_mark, connection: db.connection.clone(), workspace_id: id, path: [paths[0].clone()], name: name.clone() })
		drop_owned(db)
	}
}
