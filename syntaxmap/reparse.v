// SPDX-License-Identifier: GPL-3.0-or-later
module syntaxmap

pub fn (mut snapshot SyntaxSnapshot) reparse(buffer &BufferSnapshot, file_path &string, registry []NativeHandle, root_language Shared[Language]) {
	defer { drop_owned(root_language) }
	mut registry_owner := OwnedList[NativeHandle]{ values: registry }
	defer { registry_owner.drop() }
	mut budget := ParseBudget{}
	snapshot.reparse_internal(buffer, file_path, &registry_owner.values, &root_language, mut budget) or { report_error(&snapshot.host, err.msg()) }
}

pub fn (mut snapshot SyntaxSnapshot) reparse_with_timeout(buffer &BufferSnapshot, file_path &string, registry []NativeHandle, root_language Shared[Language], nanoseconds u64) ! {
	defer { drop_owned(root_language) }
	mut registry_owner := OwnedList[NativeHandle]{ values: registry }
	defer { registry_owner.drop() }
	mut budget := ParseBudget{ remaining: nanoseconds }
	snapshot.reparse_internal(buffer, file_path, &registry_owner.values, &root_language, mut budget)!
}

pub fn (mut snapshot SyntaxSnapshot) reparse_internal(buffer &BufferSnapshot, file_path &string, registry &[]NativeHandle, root_language &Shared[Language], mut budget ParseBudget) ! {
	edits := buffer_edits(&snapshot.host, buffer, &snapshot.parsed_version, false)!
	mut ranges := []ByteRange{}
	for edit in edits { ranges << edit.new_bytes }
	snapshot.reparse_with_ranges(buffer, file_path, root_language, &ranges, registry, mut budget)!
	if registry.len > 0 {
		h := snapshot.host.get()
		mut registry_owner := registry[0].clone()
		defer { registry_owner.drop() }
		version := h.registry_version(&h.context, &registry_owner)!
		if version != snapshot.registry_version {
			mut resolved_ranges := []ByteRange{}
			data := snapshot.layers.get()
			for layer_index in 0 .. data.entries.len {
				layer := &data.entries[layer_index]
				if layer.kind != .pending { continue }
				mut resolved := lookup_language(&snapshot.host, &registry_owner, &layer.pending_name)!
				defer { resolved.drop() }
				if resolved.values.len > 0 {
					resolved_ranges << range_offsets(&snapshot.host, buffer, layer.range)!
					if snapshot.host.get().trace_enabled {
						trace(&snapshot.host, 'reparse range ' + log_anchor_range(layer.range, buffer, &snapshot.host)! + ' for language ' + layer.pending_name)
					}
				}
			}
			if resolved_ranges.len > 0 {
				snapshot.reparse_with_ranges(buffer, file_path, root_language, &resolved_ranges, registry, mut budget)!
			}
			snapshot.registry_version = h.registry_version(&h.context, &registry_owner)!
		}
	}
	snapshot.updates++
}

fn expanded_changed_ranges(host &Shared[Host], buffer &BufferSnapshot, changed &[]ByteRange) ![]ByteRange {
	mut ranges := []ByteRange{}
	for range in changed {
		first := offset_point(host, buffer, range.start)!
		last := offset_point(host, buffer, range.end)!
		start_row := saturating_sub(first.row, 1)
		end_row := u64_min(saturating_add(last.row, 2), u64(~u32(0)))
		start := point_offset(host, buffer, Point{ row: start_row })!
		end := u64_min(point_offset(host, buffer, Point{ row: end_row })!, u64(buffer.bytes.len))
		ranges << ByteRange{ start: start, end: end }
	}
	for i in 1 .. ranges.len {
		mut j := i
		for j > 0 && ranges[j].start < ranges[j - 1].start {
			ranges[j], ranges[j - 1] = ranges[j - 1], ranges[j]
			j--
		}
	}
	mut merged := []ByteRange{}
	for range in ranges {
		if merged.len > 0 && range.start <= merged.last().end {
			merged[merged.len - 1].end = u64_max(merged.last().end, range.end)
		} else {
			merged << range
		}
	}
	return merged
}

pub fn (mut snapshot SyntaxSnapshot) reparse_with_ranges(buffer &BufferSnapshot, file_path &string, root_language &Shared[Language], invalidated_ranges &[]ByteRange, registry &[]NativeHandle, mut budget ParseBudget) ! {
	if snapshot.host.get().trace_enabled {
		trace(&snapshot.host, 'reparse. file:' + *file_path + ', invalidated ranges:' + log_offset_ranges(invalidated_ranges, buffer, &snapshot.host)!)
	}
	mut old := snapshot.layers.clone()
	defer { old.drop() }
	mut entry_guard := OwnedList[LayerEntry]{ values: old.get().entries.clone() }
	defer { entry_guard.drop() }
	max_depth := if entry_guard.values.len > 0 {
		entry_guard.values[entry_guard.values.len - 1].depth
	} else {
		u64(0)
	}
	mut cursor := 0
	mut layers := []LayerEntry{}
	defer {
		layers.clear()
		unsafe { layers.free() }
	}
	mut changed_regions := ChangeRegionSet{}
	mut queue := [ParseStep{ depth: 0, languages: [root_language.clone()], range: full_anchor_range(buffer.remote_id), included_ranges: [TsRange{ start_byte: 0, end_byte: u64(buffer.bytes.len), end_point: buffer.max_point }] }]
	defer {
		queue.clear()
		unsafe { queue.free() }
	}
	for {
		// A linear cursor preserves the SumTree ordering/seek contract. It changes
		// traversal complexity, not which prior layers survive invalidation.
		mut steps := []ParseStep{}
		defer {
			steps.clear()
			unsafe { steps.free() }
		}
		if next := pop_step(mut queue) { steps << next }
		position := if steps.len > 0 {
			LayerPosition{ depth: steps[0].depth, range: steps[0].range, language: steps[0].id() }
		} else {
			LayerPosition{ depth: max_depth + 1, range: full_anchor_range(buffer.remote_id) }
		}
		for cursor < entry_guard.values.len && position.compare(entry_guard.values[cursor].summary(), buffer, &snapshot.host)! > 0 {
			mut prior := entry_guard.values[cursor].clone()
			defer { prior.drop() }
			if changed_regions.intersects(prior, buffer, &snapshot.host)! {
				if prior.kind == .parsed && snapshot.host.get().trace_enabled {
					trace(&snapshot.host, 'discard layer. language:' + prior.language_name() + ', range:' + log_anchor_range(prior.range, buffer, &snapshot.host)! + '. changed_regions:' + log_changed_regions(&changed_regions, buffer, &snapshot.host)!)
				}
				changed_regions.insert(ChangedRegion{ depth: prior.depth + 1, range: prior.range }, buffer, &snapshot.host)!
			} else {
				layers << prior.clone()
			}
			cursor++
			if cursor < entry_guard.values.len {
				changed_regions.prune(entry_guard.values[cursor].summary(), buffer, &snapshot.host)!
			}
		}
		if steps.len == 0 { break }
		mut step := steps[0].clone()
		defer { step.drop() }
		if snapshot.host.get().trace_enabled {
			trace(&snapshot.host, 'parse step depth:' + step.depth.str() + ', range:' + log_anchor_range(step.range, buffer, &snapshot.host)! + ', language:' + step.name() + ' (' + language_id_debug(step.id()) + ')')
		}
		start_byte := anchor_offset(&snapshot.host, buffer, step.range.start)!
		start_point := anchor_point(&snapshot.host, buffer, step.range.start)!
		end_byte := anchor_offset(&snapshot.host, buffer, step.range.end)!
		mut prior_layers := []LayerEntry{}
		defer {
			prior_layers.clear()
			unsafe { prior_layers.free() }
		}
		if cursor < entry_guard.values.len {
			mut prior := entry_guard.values[cursor].clone()
			defer { prior.drop() }
			if range_offsets(&snapshot.host, buffer, prior.range)! == (ByteRange{ start: start_byte, end: end_byte }) && prior.language_id() == step.id() {
				prior_layers << prior.clone()
				cursor++
			}
		}
		if step.languages.len == 0 {
			layers << LayerEntry{ depth: step.depth, range: step.range, kind: .pending, pending_name: step.pending_name.clone() }
			continue
		}
		language := step.languages[0].get()
		if language.grammars.len == 0 { continue }
		grammar := language.grammars[0].get()
		mut included := step.included_ranges.clone()
		for i in 0 .. included.len {
			included[i].start_byte -= start_byte
			included[i].end_byte -= start_byte
			included[i].start_point = from_ts_point(included[i].start_point).sub(start_point).to_ts_point()
			included[i].end_point = from_ts_point(included[i].end_point).sub(start_point).to_ts_point()
		}
		mut old_trees := []Tree{}
		defer {
			old_trees.clear()
			unsafe { old_trees.free() }
		}
		if prior_layers.len > 0 && prior_layers[0].kind == .parsed {
			old_trees << prior_layers[0].parsed_tree.clone()
		}
		if old_trees.len > 0 && snapshot.host.get().trace_enabled {
			mut old_tree := old_trees[0].clone()
			defer { old_tree.drop() }
			prior_ranges := tree_ranges(&snapshot.host, &old_tree, &Tree{}, false)!
			trace(&snapshot.host, 'existing layer. language:' + language.name + ', range:' + log_anchor_range(prior_layers[0].range, buffer, &snapshot.host)! + ', included_ranges:' + log_included_ranges(&prior_ranges))
		}
		if old_trees.len > 0 && step.mode == .combined {
			mut old_tree := old_trees[0].clone()
			defer { old_tree.drop() }
			mut parent_changed := step.parent_layer_changed_ranges.clone()
			for i in 0 .. parent_changed.len {
				parent_changed[i].start = saturating_sub(parent_changed[i].start, start_byte)
				parent_changed[i].end = saturating_sub(parent_changed[i].end, start_byte)
			}
			old_included := tree_ranges(&snapshot.host, &old_tree, &Tree{}, false)!
			spliced := splice_included_ranges(old_included, &parent_changed, &included)
			included = spliced.ranges.clone()
			insert_newlines_between_ranges(spliced.changed, mut included, buffer, &snapshot.host, start_byte, start_point)!
		} else if old_trees.len == 0 && step.mode == .combined {
			insert_newlines_between_ranges(IndexRange{ end: included.len }, mut included, buffer, &snapshot.host, start_byte, start_point)!
		}
		if included.len == 0 { included << TsRange{} }
		if snapshot.host.get().trace_enabled {
			trace(&snapshot.host, (if old_trees.len > 0 {
				'update layer. language:'
			} else {
				'create layer. language:'
			}) + language.name + ', range:' + log_anchor_range(step.range, buffer, &snapshot.host)! + ', included_ranges:' + log_included_ranges(&included))
		}
		mut parsed := parse_text(&snapshot.host, grammar, buffer, start_byte, &included, &old_trees, mut budget) or {
			if err is ParseTimeout { return err }
			report_error(&snapshot.host, 'error parsing text: ' + err.msg())
			continue
		}
		defer { parsed.drop() }
		mut changed := []ByteRange{}
		if old_trees.len > 0 {
			mut old_tree := old_trees[0].clone()
			defer { old_tree.drop() }
			mut invalidated := []ByteRange{}
			for range in invalidated_ranges {
				if range.start <= end_byte && range.end >= start_byte { invalidated << range }
			}
			tree_changed := tree_ranges(&snapshot.host, &old_tree, &parsed, true)!
			mut native_changed := []ByteRange{}
			for range in tree_changed {
				native_changed << ByteRange{ start: start_byte + range.start_byte, end: start_byte + range.end_byte }
			}
			changed = join_ranges(&invalidated, &native_changed)
		} else {
			changed << ByteRange{ start: start_byte, end: end_byte }
		}
		if grammar.injections.len > 0 && registry.len > 0 && changed.len > 0 {
			expanded := expanded_changed_ranges(&snapshot.host, buffer, &changed)!
			for range in expanded {
				changed_regions.insert(ChangedRegion{ depth: step.depth + 1, range: range_anchors(&snapshot.host, buffer, range)! }, buffer, &snapshot.host)!
			}
			mut node := tree_root(&snapshot.host, &parsed, start_byte, start_point)!
			defer { node.drop() }
			mut registry_owner := registry[0].clone()
			defer { registry_owner.drop() }
			get_injections(&snapshot.host, &grammar.injections[0], buffer, step.range, &node, &registry_owner, step.depth + 1, &expanded, mut queue)!
		}
		has_sub_ranges := step.mode == .combined || included.len > 1
		mut sub_ranges := []AnchorRange{}
		if has_sub_ranges {
			for range in included {
				if range.start_byte < range.end_byte {
					sub_ranges << range_anchors(&snapshot.host, buffer, ByteRange{ start: range.start_byte + start_byte, end: range.end_byte + start_byte })!
				}
			}
		}
		layers << LayerEntry{ depth: step.depth, range: step.range, kind: .parsed, parsed_tree: parsed.clone(), languages: [step.languages[0].clone()], has_included_sub_ranges: has_sub_ranges, included_sub_ranges: sub_ranges }
	}
	snapshot.layers = shared(Layers{ entries: layers.clone() })
	snapshot.interpolated_version = buffer.version.clone()
	snapshot.parsed_version = buffer.version.clone()
	$if test || !prod {
		snapshot.check_invariants(buffer, file_path)!
	}
}
