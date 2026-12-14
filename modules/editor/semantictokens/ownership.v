// SPDX-License-Identifier: GPL-3.0-or-later
module semantictokens

import sync.arc

pub fn new_native(id u64, kind NativeKind, release fn (NativeKind, u64)) Native {
	$if !ownership ? {
		$compile_error('semantictokens requires V -ownership')
	}
	shared parents := NativeParents{}
	return Native{ id: id, kind: kind, core: arc.new(NativeCore{ id: id, kind: kind, release: release, parents: parents }) }
}

pub fn (value &Native) clone() Native { return clone_native(value) }

pub fn clone_native(value &Native) Native {
	return Native{ id: value.id, kind: value.kind, core: value.core.clone() }
}

@[markused]
pub fn (mut value Native) drop() { value.core.drop() }

@[markused]
fn (mut value NativeCore) drop() { release_native(mut value) }

fn release_native(mut value NativeCore) {
	value.release(value.kind, value.id)
	mut retained := Natives{}
	lock value.parents {
		retained.values = value.parents.values.clone()
		value.parents.values.clear()
	}
}

pub fn retain_native(value Native, parent &Native) Native {
	if !arc.ptr_eq(&value.core, &parent.core) {
		core := value.core.get()
		lock core.parents {
			mut found := false
			for p in core.parents.values { if arc.ptr_eq(&p.core, &parent.core) { found = true } }
			if !found { core.parents.values << clone_native(parent) }
		}
	}
	return clone_native(&value)
}

pub fn native_count(value &Native) u64 { return value.core.strong_count() }

pub fn downgrade_native(value &Native) WeakNative {
	return WeakNative{ id: value.id, kind: value.kind, core: value.core.downgrade() }
}

pub fn (value &WeakNative) clone() WeakNative {
	return WeakNative{ id: value.id, kind: value.kind, core: value.core.clone() }
}

@[markused]
pub fn (mut value WeakNative) drop() { value.core.drop() }

pub fn upgrade_native(value &WeakNative) Natives {
	if core := value.core.upgrade() {
		return Natives{ values: [Native{ id: value.id, kind: value.kind, core: core }] }
	}
	return Natives{}
}

pub fn consume_native(value Native) { _ = value.id }

pub fn consume_state(value TokenState) { _ = value.enabled }

pub fn consume_editor(value Editor) { _ = value.lsp_data_enabled }

pub fn consume_tokens(value Tokens) { _ = value.present }

fn missing_request(_ u64, request &Request) !Reply {
	return error('missing semantic-token native adapter: ${request.op}')
}

fn missing_color(_ u64, _ Rgba) !Hsla { return error('missing GPUI Rgba-to-Hsla adapter') }

fn call(host &Host, request Request) Reply {
	raw := host.request(host.owner.id, &request) or { panic(err.msg()) }
	mut handles := []Native{}
	for value in raw.handles { handles << retain_native(clone_native(&value), &host.owner) }
	mut buffers := []Buffer{}
	for buffer in raw.buffers {
		buffers << Buffer{ id: buffer.id, owner: retain_native(clone_native(&buffer.owner), &host.owner) }
	}
	mut stylizers := []Stylizer{}
	for value in raw.stylizers {
		mut owners := []Native{}
		for owner in value.owners { owners << retain_native(clone_native(&owner), &host.owner) }
		stylizers << Stylizer{ owners: owners, server_id: value.server_id, rules: value.rules.clone(), modifiers: value.modifiers.clone() }
	}
	mut theme_owners := []Native{}
	for owner in raw.theme.owners {
		theme_owners << retain_native(clone_native(&owner), &host.owner)
	}
	return Reply{ state: raw.state, available: raw.available, handles: handles, buffers: buffers, info: raw.info.clone(), version: raw.version.clone(), rules: raw.rules.clone(), text: raw.text.clone(), texts: raw.texts.clone(), ids: raw.ids.clone(), int_value: raw.int_value, index: raw.index, bool_value: raw.bool_value, tokens: raw.tokens.clone(), failed: raw.failed, error_text: raw.error_text.clone(), stylizers: stylizers, theme: Theme{ owners: theme_owners, styles: raw.theme.styles.clone() }, anchors: raw.anchors.clone() }
}

fn one_handle(reply &Reply) Native {
	if reply.handles.len != 1 {
		panic('semantic-token adapter must return exactly one owned handle')
	}
	return clone_native(&reply.handles[0])
}

@[markused]
pub fn (mut editor Editor) drop() { drop_editor(mut editor) }

fn drop_editor(mut editor Editor) {
	editor.state.tasks.clear()
	editor.state.fetched.clear()
	editor.state.rules.values.clear()
	editor.state.fetched_ids.clear()
	editor.state.fetched_operations.clear()
	editor.highlights.drop()
	editor.providers.clear()
	editor.projects.clear()
	editor.owner.drop()
	editor.host.owner.drop()
}

@[markused]
fn (mut task RefreshTask) drop() { drop_task(mut task) }

fn drop_task(mut task RefreshTask) {
	task.timers.clear()
	task.fetches.clear()
	task.buffers.clear()
	task.invalidate_ids.clear()
	task.editor.drop()
	task.project.drop()
	task.provider.drop()
	task.host.owner.drop()
}

fn consume_task(task RefreshTask) { _ = task.phase }

pub fn new_highlight_map() HighlightMap {
	shared data := MapData{}
	return HighlightMap{ core: arc.new(MapCore{ data: data }) }
}

pub fn (value &HighlightMap) clone() HighlightMap {
	return HighlightMap{ core: value.core.clone() }
}

@[markused]
pub fn (mut value HighlightMap) drop() { value.core.drop() }

@[markused]
fn (mut value MapCore) drop() { drop_map_core(mut value) }

fn drop_map_core(mut value MapCore) {
	mut retained := MapEntries{}
	lock value.data {
		retained.values = value.data.entries.clone()
		value.data.entries.clear()
		value.data.history.clear()
		value.data.operations.clear()
	}
}

pub fn (value &HighlightSet) clone() HighlightSet {
	return HighlightSet{ core: value.core.clone() }
}

@[markused]
pub fn (mut value HighlightSet) drop() { value.core.drop() }

@[markused]
fn (mut value HighlightSetCore) drop() { drop_highlight_set(mut value) }

fn drop_highlight_set(mut value HighlightSetCore) {
	value.highlights.clear()
	value.interner.drop()
}

pub fn highlight_map_count(value &HighlightMap) u64 { return value.core.strong_count() }

fn make_unique(mut value HighlightMap) {
	if value.core.strong_count() == 1 { return }
	replacement := copied_highlight_map(&value)
	value.core = replacement.core.clone()
}

fn copied_highlight_map(value &HighlightMap) HighlightMap {
	old := value.core.get()
	replacement := new_highlight_map()
	core := replacement.core.get()
	mut entries := MapEntries{}
	mut history := []u64{}
	mut operations := []int{}
	rlock old.data {
		entries.values = old.data.entries.clone()
		history = old.data.history.clone()
		operations = old.data.operations.clone()
	}
	lock core.data {
		core.data.entries = entries.values.clone()
		core.data.history = history.clone()
		core.data.operations = operations.clone()
	}
	return replacement.clone()
}

pub fn clear_highlights(mut value HighlightMap) {
	if value.core.strong_count() != 1 {
		replacement := new_highlight_map()
		value.core = replacement.core.clone()
		return
	}
	core := value.core.get()
	lock core.data {
		core.data.entries.clear()
		core.data.history << u64(0)
		core.data.operations << 2
	}
}

pub fn invalidate_highlights(mut value HighlightMap, buffer_id u64) {
	make_unique(mut value)
	core := value.core.get()
	lock core.data {
		for i := 0; i < core.data.entries.len; i++ {
			if core.data.entries[i].buffer_id == buffer_id {
				core.data.entries.delete(i)
				break
			}
		}
		core.data.history << buffer_id
		core.data.operations << 1
	}
}

pub fn insert_highlights(mut value HighlightMap, buffer_id u64, highlights Highlights, interner Native) {
	make_unique(mut value)
	set := HighlightSet{ core: arc.new(HighlightSetCore{ highlights: highlights.values.clone(), interner: clone_native(&interner) }) }
	core := value.core.get()
	lock core.data {
		mut replaced := false
		for i := 0; i < core.data.entries.len; i++ {
			if core.data.entries[i].buffer_id == buffer_id {
				core.data.entries[i] = MapEntry{ buffer_id: buffer_id, set: set.clone() }
				replaced = true
				break
			}
		}
		if !replaced { core.data.entries << MapEntry{ buffer_id: buffer_id, set: set.clone() } }
		core.data.history << buffer_id
		core.data.operations << 0
	}
}

pub fn snapshot_highlights(value &HighlightMap) HighlightSnapshots {
	core := value.core.get()
	mut entries := []MapEntry{}
	rlock core.data {
		entries = core.data.entries.clone()
	}
	mut snapshots := []HighlightSnapshot{}
	for entry in entries {
		set := entry.set.core.get()
		snapshots << HighlightSnapshot{ buffer_id: entry.buffer_id, values: set.highlights.clone(), interner: [clone_native(&set.interner)] }
	}
	return HighlightSnapshots{ values: snapshots }
}

pub fn editor_highlights(editor &Editor) HighlightMap { return editor.highlights.clone() }
