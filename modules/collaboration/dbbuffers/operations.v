// SPDX-License-Identifier: GPL-3.0-or-later
module dbbuffers

import sync.arc

pub fn operation_to_storage(operation &Operation, buffer Buffer, _format int, mut host Host) ?OperationRow {
	_ = _format
	if operation.kind !in [.edit, .undo] { return none }
	stored := StoredOperation{
		version:     version_to_storage(&operation.version)
		is_undo:     operation.kind == .undo
		edit_ranges: if operation.kind == .edit { operation.ranges.clone() } else { []Range{} }
		edit_texts:  if operation.kind == .edit { operation.new_text.clone() } else { []string{} }
		undo_counts: if operation.kind == .undo { operation.counts.clone() } else { []UndoCount{} }
	}
	return OperationRow{ buffer_id: buffer.id, epoch: buffer.epoch, replica_id: int(operation.replica_id), lamport_timestamp: int(operation.lamport_timestamp), value: host.encode_operation(&stored) }
}

pub fn operation_from_storage(row OperationRow, _format_version int, mut host Host) !Operation {
	_ = _format_version
	stored := host.decode_operation(&row.value)!
	return Operation{
		kind:              if stored.is_undo { .undo } else { .edit }
		replica_id:        u32(row.replica_id)
		lamport_timestamp: u32(row.lamport_timestamp)
		version:           version_from_storage(&stored.version)
		ranges:            if stored.is_undo { []Range{} } else { stored.edit_ranges.clone() }
		new_text:          if stored.is_undo { []string{} } else { stored.edit_texts.clone() }
		counts:            if stored.is_undo { stored.undo_counts.clone() } else { []UndoCount{} }
	}
}

pub fn version_to_storage(version &[]ClockEntry) []StoredClockEntry {
	mut result := []StoredClockEntry{}
	for entry in version {
		result << StoredClockEntry{ replica_id: entry.replica_id, timestamp: entry.timestamp }
	}
	return result
}

pub fn version_from_storage(version &[]StoredClockEntry) []ClockEntry {
	mut result := []ClockEntry{}
	for entry in version {
		result << ClockEntry{ replica_id: entry.replica_id, timestamp: entry.timestamp }
	}
	return result
}

// This is currently a manual copy of the deserialization code in the client's language crate
pub fn operation_from_wire(operation Operation) ?TextOperation {
	if operation.kind !in [.edit, .undo] { return none }
	mut texts := []arc.Arc[string]{}
	mut counts := map[u64]u32{}
	if operation.kind == .edit {
		for text in operation.new_text { texts << arc.new(text.clone()) }
	} else {
		for item in operation.counts {
			counts[(u64(u16(item.replica_id)) << 32) | u64(item.lamport_timestamp)] = item.count
		}
	}
	return TextOperation{
		kind:              operation.kind
		replica_id:        u16(operation.replica_id)
		lamport_timestamp: operation.lamport_timestamp
		version:           version_from_wire(&operation.version)
		ranges:            if operation.kind == .edit {
			operation.ranges.clone()
		} else {
			[]Range{}
		}
		new_text:          texts
		counts:            counts
	}
}

pub fn version_from_wire(message &[]ClockEntry) GlobalVersion {
	mut version := GlobalVersion{}
	for entry in message { version.observe(u16(entry.replica_id), entry.timestamp) }
	return version
}

pub fn version_to_wire(version &GlobalVersion) []ClockEntry {
	mut highest := -1
	for replica, timestamp in version.values {
		if timestamp > 0 && int(replica) > highest { highest = int(replica) }
	}
	mut result := []ClockEntry{}
	// clock::Global::iter includes unobserved replicas below the highest observed id.
	for replica in 0 .. highest + 1 {
		result << ClockEntry{ replica_id: u32(replica), timestamp: version.values[u16(replica)] }
	}
	return result
}
