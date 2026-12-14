// SPDX-License-Identifier: GPL-3.0-or-later
module lspcommand

// Optional native locations own their buffer handle through private zero-or-one
// storage. Callers borrow this slot or explicitly clone its owned value.
pub struct OptionalLocation implements Owned, IClone {
	values []Location
}
pub fn some_location(location Location) OptionalLocation { return OptionalLocation{values: [location]} }
pub fn (slot &OptionalLocation) is_some() bool { return slot.values.len == 1 }
pub fn (slot &OptionalLocation) clone() OptionalLocation {
	if slot.values.len == 0 { return OptionalLocation{} }
	return some_location(slot.values[0].clone())
}
pub fn (slot &OptionalLocation) to_owned() ?Location {
	if slot.values.len == 0 { return none }
	return slot.values[0].clone()
}
pub fn call_hierarchy_item_from_lsp(item LspCallHierarchyItem, server_id u64, host &Host) !CallHierarchyItem {
	buffer := host.open_buffer(&item.uri, server_id)!
	range := anchor_range_from_lsp(item.range, buffer.snapshot())
	selection := anchor_range_from_lsp(item.selection_range, buffer.snapshot())
	return CallHierarchyItem{buffer: buffer, server_id: server_id, name: item.name, kind: item.kind, detail: item.detail, range: range, selection_range: selection, data: item.data}
}
pub fn call_hierarchy_item_to_lsp(item &CallHierarchyItem, path &string, snapshot &Snapshot) !LspCallHierarchyItem {
	return LspCallHierarchyItem{name: item.name.clone(), kind: item.kind, detail: item.detail, uri: file_path_to_lsp_url(path)!, range: range_to_points(item.range, snapshot)!, selection_range: range_to_points(item.selection_range, snapshot)!, data: item.data}
}
pub fn call_hierarchy_item_to_proto(item &CallHierarchyItem, buffer_id u64, host &Host) ProtoCallHierarchyItem {
	// The native language SymbolKind conversion is a typed codec boundary.
	mut data := ?[]u8(none)
	if value := item.data { data = value.encoded.bytes() }
	return ProtoCallHierarchyItem{name: item.name.clone(), kind: host.adapters().symbol_to_proto(host.adapters().symbol_from_lsp(item.kind)), detail: item.detail, buffer_id: buffer_id, server_id: item.server_id, range_start: item.range.start, range_end: item.range.end, selection_range_start: item.selection_range.start, selection_range_end: item.selection_range.end, data: data}
}
pub fn call_hierarchy_item_response_to_proto(item &CallHierarchyItem, host &Host, peer_id u64) ProtoCallHierarchyItem {
	host.share_buffer(&item.buffer, peer_id)
	return call_hierarchy_item_to_proto(item, item.buffer.id(), host)
}
pub fn call_hierarchy_item_fields_from_proto(item ProtoCallHierarchyItem, buffer BufferHandle, host &Host) !CallHierarchyItem {
	range := AnchorRange{start: required_anchor(item.range_start, 'invalid item range')!, end: required_anchor(item.range_end, 'invalid item range')!}
	selection := AnchorRange{start: required_anchor(item.selection_range_start, 'invalid item selection range')!, end: required_anchor(item.selection_range_end, 'invalid item selection range')!}
	mut data := ?JsonData(none)
	if bytes := item.data { data = json_data(bytes.bytestr())! }
	return CallHierarchyItem{buffer: buffer, server_id: item.server_id, name: item.name, kind: host.adapters().symbol_to_lsp(host.adapters().symbol_from_proto(item.kind)), detail: item.detail, range: range, selection_range: selection, data: data}
}
pub fn call_hierarchy_item_from_proto(item ProtoCallHierarchyItem, host &Host) !CallHierarchyItem {
	buffer := host.remote_buffer(item.buffer_id)!
	mut result := call_hierarchy_item_fields_from_proto(item, buffer, host)!
	ready := host.wait_anchors(&result.buffer, [result.range.start, result.range.end, result.selection_range.start, result.selection_range.end])!
	result.buffer = ready
	return result
}
pub fn location_to_proto(location &Location, host &Host, peer_id u64) ProtoLocation {
	host.share_buffer(&location.buffer, peer_id)
	return ProtoLocation{buffer_id: location.buffer.id(), start: location.range.start, end: location.range.end}
}
pub fn location_from_proto(location ProtoLocation, host &Host) !Location {
	buffer := host.remote_buffer(location.buffer_id)!
	start := required_anchor(location.start, 'missing location start')!
	end := required_anchor(location.end, 'missing location end')!
	ready := host.wait_anchors(&buffer, [start, end])!
	return Location{buffer: ready, range: AnchorRange{start: start, end: end}}
}
pub fn location_link_from_proto(link ProtoLocationLink, host &Host) !LocationLink {
	mut origin := OptionalLocation{}
	if from := link.origin {
		buffer := host.remote_buffer(from.buffer_id)!
		start := required_anchor(from.start, 'missing origin start')!
		end := required_anchor(from.end, 'missing origin end')!
		ready := host.wait_anchors(&buffer, [start, end])!
		origin = some_location(Location{buffer: ready, range: AnchorRange{start: start, end: end}})
	}
	target := link.target or { return error('missing target') }
	buffer := host.remote_buffer(target.buffer_id)!
	start := required_anchor(target.start, 'missing target start')!
	end := required_anchor(target.end, 'missing target end')!
	ready := host.wait_anchors(&buffer, [start, end])!
	return LocationLink{origin: origin, target: Location{buffer: ready, range: AnchorRange{start: start, end: end}}}
}
pub fn location_links_from_proto(links []ProtoLocationLink, host &Host) ![]LocationLink {
	mut result := []LocationLink{}
	for link in links { result << location_link_from_proto(link, host)! }
	return result
}
// Scalar, array and LocationLink LSP alternatives normalize to this typed list.
// LocationLink targets use target_selection_range, not target_range.
pub fn definition_locations_from_lsp(message ?LspDefinitionResponse) []DefinitionLocation {
    mut result := []DefinitionLocation{}
    if value := message {
        match value.kind {
            .scalar { if location := value.scalar { result << DefinitionLocation{uri: location.uri.clone(), target_range: location.range} } }
            .array { for location in value.locations { result << DefinitionLocation{uri: location.uri.clone(), target_range: location.range} } }
            .links { for link in value.links { result << DefinitionLocation{origin_range: link.origin_selection_range, uri: link.target_uri.clone(), target_range: link.target_selection_range} } }
        }
    }
    return result
}
pub fn location_link_from_lsp(link LspLocationLink, host &Host, buffer &BufferHandle, server_id u64) !LocationLink {
	server := language_server_for_buffer(host, buffer, server_id)!
	return resolved_location_link(DefinitionLocation{origin_range: link.origin_selection_range, uri: link.target_uri, target_range: link.target_selection_range}, host, buffer, server.id())!
}
fn resolved_location_link(link DefinitionLocation, host &Host, buffer &BufferHandle, server_id u64) !LocationLink {
	target_buffer := host.open_buffer(&link.uri, server_id)!
	mut origin := OptionalLocation{}
	if range := link.origin_range { origin = some_location(Location{buffer: buffer.clone(), range: anchor_range_from_lsp(range, buffer.snapshot())}) }
	target_range := anchor_range_from_lsp(link.target_range, target_buffer.snapshot())
	return LocationLink{origin: origin, target: Location{buffer: target_buffer, range: target_range}}
}
pub fn location_links_from_lsp(locations ?LspDefinitionResponse, host &Host, buffer &BufferHandle, server_id u64) ![]LocationLink {
	server := language_server_for_buffer(host, buffer, server_id)!
	mut links := []LocationLink{}
	for location in definition_locations_from_lsp(locations) { links << resolved_location_link(location, host, buffer, server.id())! }
	return links
}
pub fn location_link_to_proto(link LocationLink, host &Host, peer_id u64) ProtoLocationLink {
	mut origin := ?ProtoLocation(none)
	if link.origin.is_some() { origin = location_to_proto(&link.origin.values[0], host, peer_id) }
	target := location_to_proto(&link.target, host, peer_id)
	return ProtoLocationLink{origin: origin, target: target}
}
pub fn location_links_to_proto(links []LocationLink, host &Host, peer_id u64) []ProtoLocationLink {
	mut result := []ProtoLocationLink{}
	for link in links { result << location_link_to_proto(link, host, peer_id) }
	return result
}
pub fn edit_prediction_definitions_from_lsp(message ?LspDefinitionResponse, host &Host) ![]EditPredictionDefinition {
	adapter := host.adapters()
	mut result := []EditPredictionDefinition{}
	for location in definition_locations_from_lsp(message) {
		// URI-to-native-path conversion and worktree lookup are external; an
		// invalid URI or absent/ineligible worktree contributes no definition.
		match_result := adapter.resolve_worktree(adapter.id, &location.uri)!
		if found := match_result.value { if found.visible && !found.single_file { result << EditPredictionDefinition{path: found.path.clone(), range: location.target_range} } }
	}
	return result
}
pub fn edit_prediction_position_from_proto(position ?Anchor, version Version, buffer &BufferHandle, host &Host) !Point {
	anchor := required_anchor(position, 'invalid position')!
	ready := host.wait_version(buffer, &version)!
	return ready.snapshot().anchor_point(anchor)!
}
pub fn edit_prediction_definitions_to_proto(definitions []EditPredictionDefinition) []ProtoEditPredictionDefinition {
	mut result := []ProtoEditPredictionDefinition{}
	for definition in definitions { result << ProtoEditPredictionDefinition{worktree_id: definition.path.worktree_id, path: definition.path.path.clone(), start: definition.range.start, end: definition.range.end} }
	return result
}
pub fn edit_prediction_definitions_from_proto(definitions []ProtoEditPredictionDefinition) ![]EditPredictionDefinition {
	mut result := []EditPredictionDefinition{}
	for definition in definitions {
		start := definition.start or { return error('missing definition start') }
		end := definition.end or { return error('missing definition end') }
		if definition.path.starts_with('/') || definition.path.split('/').any(it == '..') || definition.path.contains('\x00') { return error('invalid path') }
		result << EditPredictionDefinition{path: ProjectPath{worktree_id: definition.worktree_id, path: definition.path.clone()}, range: PointRange{start: start, end: end}}
	}
	return result
}
pub fn incoming_calls_from_lsp(calls []LspCall, server_id u64, host &Host) ![]Call {
	mut result := []Call{}
	for call in calls {
		item := call_hierarchy_item_from_lsp(call.item, server_id, host)!
		mut ranges := []Location{}
		for range in call.from_ranges { ranges << Location{buffer: item.buffer.clone(), range: anchor_range_from_lsp(range, item.buffer.snapshot())} }
		result << Call{item: item, from_ranges: ranges}
	}
	return result
}
pub fn outgoing_calls_from_lsp(calls []LspCall, server_id u64, buffer &BufferHandle, host &Host) ![]Call {
	mut result := []Call{}
	for call in calls {
		item := call_hierarchy_item_from_lsp(call.item, server_id, host)!
		mut ranges := []Location{}
		for range in call.from_ranges { ranges << Location{buffer: buffer.clone(), range: anchor_range_from_lsp(range, buffer.snapshot())} }
		result << Call{item: item, from_ranges: ranges}
	}
	return result
}
pub fn calls_to_proto(calls []Call, host &Host, peer_id u64) []ProtoCall {
	mut result := []ProtoCall{}
	for call in calls {
		item := call_hierarchy_item_response_to_proto(&call.item, host, peer_id)
		mut ranges := []ProtoLocation{}
		for location in call.from_ranges { ranges << location_to_proto(&location, host, peer_id) }
		result << ProtoCall{item: item, from_ranges: ranges}
	}
	return result
}
pub fn calls_from_proto(calls []ProtoCall, host &Host, incoming bool) ![]Call {
	mut result := []Call{}
	for call in calls {
		item := call.item or { return error(if incoming { 'missing from' } else { 'missing to' }) }
		converted := call_hierarchy_item_from_proto(item, host)!
		mut ranges := []Location{}
		for location in call.from_ranges { ranges << location_from_proto(location, host)! }
		result << Call{item: converted, from_ranges: ranges}
	}
	return result
}
