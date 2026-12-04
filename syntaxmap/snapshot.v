// SPDX-License-Identifier: GPL-3.0-or-later
module syntaxmap

pub fn new_snapshot(_ &BufferSnapshot, host Shared[Host]) SyntaxSnapshot {
	return SyntaxSnapshot{ alive: true, layers: shared(Layers{}), host: host }
}

pub fn (snapshot &SyntaxSnapshot) clone() SyntaxSnapshot {
	return SyntaxSnapshot{ alive: true, layers: snapshot.layers.clone(), parsed_version: snapshot.parsed_version.clone(), interpolated_version: snapshot.interpolated_version.clone(), registry_version: snapshot.registry_version, updates: snapshot.updates, host: snapshot.host.clone() }
}

@[markused]
pub fn (mut snapshot SyntaxSnapshot) drop() {
	if !snapshot.alive { return }
	snapshot.alive = false
	owner := snapshot.layers.clone()
	snapshot.layers.drop()
	h := snapshot.host.get()
	h.background_drop(&h.context, owner) or {
		message := err.msg()
		h.log_error(&h.context, &message)
	}
	snapshot.parsed_version.drop()
	snapshot.interpolated_version.drop()
	snapshot.host.drop()
}

pub fn new_syntax_map(buffer &BufferSnapshot, host Shared[Host]) SyntaxMap {
	return SyntaxMap{ snapshot_value: new_snapshot(buffer, host) }
}

@[markused]
pub fn (mut syntax SyntaxMap) drop() {
	syntax.snapshot_value.drop()
	syntax.registry.clear()
	unsafe { syntax.registry.free() }
}

pub fn (mut syntax SyntaxMap) set_language_registry(registry NativeHandle) {
	syntax.registry = [registry]
}

pub fn (syntax &SyntaxMap) snapshot() SyntaxSnapshot { return syntax.snapshot_value.clone() }

pub fn (syntax &SyntaxMap) language_registry() OwnedList[NativeHandle] {
	return OwnedList[NativeHandle]{ values: syntax.registry.clone() }
}

pub fn (syntax &'a SyntaxMap) deref['a]() &'a SyntaxSnapshot { return &syntax.snapshot_value }

pub fn (mut syntax SyntaxMap) interpolate(buffer &BufferSnapshot) ! {
	syntax.snapshot_value.interpolate(buffer)!
}

pub fn (mut syntax SyntaxMap) did_parse(snapshot SyntaxSnapshot) {
	syntax.snapshot_value = snapshot
}

pub fn (mut syntax SyntaxMap) clear(buffer &BufferSnapshot) {
	updates := syntax.snapshot_value.updates + 1
	mut fresh := new_snapshot(buffer, syntax.snapshot_value.host.clone())
	fresh.updates = updates
	syntax.snapshot_value = fresh
}

pub fn (snapshot &SyntaxSnapshot) is_empty() bool { return snapshot.layers.get().entries.len == 0 }

pub fn (snapshot &SyntaxSnapshot) root_language() OwnedList[Shared[Language]] {
	data := snapshot.layers.get()
	if data.entries.len > 0 && data.entries[0].kind == .parsed {
		return OwnedList[Shared[Language]]{ values: data.entries[0].languages.clone() }
	}
	return OwnedList[Shared[Language]]{}
}

pub fn (snapshot &SyntaxSnapshot) update_count() u64 { return snapshot.updates }

pub fn (snapshot &SyntaxSnapshot) contains_unknown_injections() bool {
	data := snapshot.layers.get()
	for index in 0 .. data.entries.len {
		entry := &data.entries[index]
		if entry.kind == .pending { return true }
	}
	return false
}

pub fn (snapshot &SyntaxSnapshot) contains_wrap_characters() bool {
	data := snapshot.layers.get()
	for index in 0 .. data.entries.len {
		entry := &data.entries[index]
		if entry.summary().contains_wrap_characters { return true }
	}
	return false
}

pub fn (snapshot &SyntaxSnapshot) language_registry_version() u64 {
	return snapshot.registry_version
}

pub fn (snapshot &SyntaxSnapshot) languages(include_hidden bool) OwnedList[Shared[Language]] {
	mut result := []Shared[Language]{}
	data := snapshot.layers.get()
	for index in 0 .. data.entries.len {
		entry := &data.entries[index]
		if entry.kind == .parsed && (include_hidden || !entry.languages[0].get().hidden) {
			result << entry.languages[0].clone()
		}
	}
	return OwnedList[Shared[Language]]{ values: result }
}

pub fn (snapshot &SyntaxSnapshot) layers_for_range(range ByteRange, buffer &BufferSnapshot, include_hidden bool) !OwnedList[SyntaxLayer] {
	start := anchor_at(&snapshot.host, buffer, range.start, .before)!
	end := anchor_at(&snapshot.host, buffer, range.end, .after)!
	mut result := []SyntaxLayer{}
	data := snapshot.layers.get()
	for i in 0 .. data.entries.len {
		entry := &data.entries[i]
		if anchor_cmp(&snapshot.host, buffer, entry.range.end, start)! < 0 || anchor_cmp(&snapshot.host, buffer, entry.range.start, end)! > 0 {
			continue
		}
		if entry.kind != .parsed || (!include_hidden && entry.languages[0].get().hidden) {
			continue
		}
		// Resolve fallible coordinates before acquiring either retained owner.
		byte := anchor_offset(&snapshot.host, buffer, entry.range.start)!
		point := anchor_point(&snapshot.host, buffer, entry.range.start)!
		result << SyntaxLayer{ entry_value: entry.clone(), host: snapshot.host.clone(), offset_byte: byte, offset_point: point }
	}
	return OwnedList[SyntaxLayer]{ values: result }
}

pub fn (layer &'a SyntaxLayer) entry['a]() &'a LayerEntry { return &layer.entry_value }

@[markused]
pub fn (mut layer SyntaxLayer) drop() {
	layer.entry_value.drop()
	layer.host.drop()
}

pub fn (layer &SyntaxLayer) to_owned() !OwnedSyntaxLayer {
	return OwnedSyntaxLayer{ language: layer.entry_value.languages[0].clone(), tree: clone_tree(&layer.host, &layer.entry_value.parsed_tree)!, offset_byte: layer.offset_byte, offset_point: layer.offset_point, host: layer.host.clone() }
}

pub fn (layer &SyntaxLayer) node() !Node {
	return tree_root(&layer.host, &layer.entry_value.parsed_tree, layer.offset_byte, layer.offset_point)
}

pub fn (layer &OwnedSyntaxLayer) node() !Node {
	return tree_root(&layer.host, &layer.tree, layer.offset_byte, layer.offset_point)
}

pub fn (mut snapshot SyntaxSnapshot) interpolate(buffer &BufferSnapshot) ! {
	edits := buffer_edits(&snapshot.host, buffer, &snapshot.interpolated_version, true)!
	snapshot.interpolated_version = buffer.version.clone()
	if edits.len == 0 { return }
	mut entries := OwnedList[LayerEntry]{ values: snapshot.layers.get().entries.clone() }
	defer { entries.drop() }
	mut output := []LayerEntry{}
	defer {
		output.clear()
		unsafe { output.free() }
	}
	mut first_edit := 0
	mut previous_depth := u64(0)
	for index in 0 .. entries.values.len {
		mut source := entries.values[index].clone()
		defer { source.drop() }
		if source.depth > previous_depth {
			first_edit = 0
			previous_depth = source.depth
		}
		for first_edit < edits.len && anchor_cmp(&snapshot.host, buffer, edits[first_edit].anchors.end, source.range.start)! <= 0 {
			first_edit++
		}
		if first_edit >= edits.len || anchor_cmp(&snapshot.host, buffer, edits[first_edit].anchors.start, source.range.end)! >= 0 {
			output << source.clone()
			continue
		}
		mut layer := source.clone()
		defer { layer.drop() }
		if layer.kind == .parsed {
			// A native Tree-sitter copy gives edited snapshots their own tree object.
			layer.parsed_tree = clone_tree(&snapshot.host, &source.parsed_tree)!
			start_byte := anchor_offset(&snapshot.host, buffer, layer.range.start)!
			start_point := anchor_point(&snapshot.host, buffer, layer.range.start)!
			for edit in edits[first_edit..] {
				if anchor_cmp(&snapshot.host, buffer, edit.anchors.start, layer.range.end)! >= 0 {
					break
				}
				mut tree_edit := InputEdit{}
				if anchor_cmp(&snapshot.host, buffer, edit.anchors.start, layer.range.start)! >= 0 {
					new_start := edit.new_start.sub(start_point)
					tree_edit = InputEdit{ start_byte: edit.new_bytes.start - start_byte, old_end_byte: edit.new_bytes.start - start_byte + edit.old_bytes.end - edit.old_bytes.start, new_end_byte: edit.new_bytes.end - start_byte, start_position: new_start, old_end_position: new_start.add(edit.old_end.sub(edit.old_start)), new_end_position: edit.new_end.sub(start_point) }
				} else {
					mut node := tree_root(&snapshot.host, &layer.parsed_tree, 0, Point{})!
					defer { node.drop() }
					tree_edit = InputEdit{ old_end_byte: node.range.end_byte, old_end_position: node.range.end_point }
				}
				tree_void(&snapshot.host, TreeRequest{ operation: .edit_tree, tree: layer.parsed_tree.clone(), edit: tree_edit })!
			}
			mut node := tree_root(&snapshot.host, &layer.parsed_tree, 0, Point{})!
			defer { node.drop() }
			assert node.range.end_byte <= u64(buffer.bytes.len)
		}
		output << layer.clone()
	}
	snapshot.layers = shared(Layers{ entries: output.clone() })
}

pub fn (snapshot &SyntaxSnapshot) check_invariants(buffer &BufferSnapshot, file_path &string) ! {
	mut depth := u64(0)
	mut previous := ?LayerPosition(none)
	data := snapshot.layers.get()
	for index in 0 .. data.entries.len {
		layer := &data.entries[index]
		mut reason := ''
		if layer.depth < depth {
			reason = 'depth decreased'
		} else if layer.depth == depth {
			if prior := previous {
				start := anchor_cmp(&snapshot.host, buffer, layer.range.start, prior.range.start)!
				if start < 0 {
					reason = 'start decreased'
				} else if start == 0 {
					end := anchor_cmp(&snapshot.host, buffer, layer.range.end, prior.range.end)!
					if end > 0 {
						reason = 'end increased at equal start'
					} else if end == 0 && compare_optional(layer.language_id(), prior.language) < 0 {
						reason = 'language id decreased at equal range'
					}
				}
			}
		}
		if reason.len > 0 {
			mut diagnostic := 'layers out of order: ' + reason + '\nbuffer: ' + buffer.remote_id.str() + '\nfile: ' + *file_path + '\nlayers:\n'
			for item_index in 0 .. data.entries.len {
				item := &data.entries[item_index]
				bytes := range_offsets(&snapshot.host, buffer, item.range)!
				diagnostic += '  depth=' + item.depth.str() + ' range=' + bytes.start.str() + '..' + bytes.end.str() + ' language=' + item.language_name() + ' id=' + language_id_debug(item.language_id()) + '\n'
			}
			panic(diagnostic)
		}
		previous = LayerPosition{ depth: layer.depth, range: layer.range, language: layer.language_id() }
		depth = layer.depth
	}
}
