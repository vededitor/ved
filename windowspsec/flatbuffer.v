// SPDX-License-Identifier: GPL-3.0-or-later
module windowspsec

import encoding.utf8

// This small schema-specific encoder emits real FlatBuffers. Unlike the Rust
// imported backwards builder, it reserves parent slots and patches forward
// offsets. Object ordering is unspecified by FlatBuffers; field widths,
// alignment, vtables, string termination and relative offsets are identical.
struct FlatBuilder implements Owned {
mut:
	bytes []u8
}

struct Field implements Copy {
	size    int
	present bool = true
}

struct TableLocation implements Owned {
	start  int
	fields []int
}

fn (mut builder FlatBuilder) align_to(alignment int) {
	for builder.bytes.len % alignment != 0 { builder.bytes << u8(0) }
}

fn (mut builder FlatBuilder) zeros(count int) {
	for _ in 0 .. count { builder.bytes << u8(0) }
}

fn (mut builder FlatBuilder) number(position int, value u64, width int) {
	for index in 0 .. width { builder.bytes[position + index] = u8(value >> (8 * index)) }
}

fn (mut builder FlatBuilder) offset(position int, target int) {
	assert position >= 0 && target > position
	builder.number(position, u64(target - position), 4)
}

fn (mut builder FlatBuilder) table(fields []Field) TableLocation {
	mut positions := []int{len: fields.len, init: -1}
	mut size := 4
	mut alignment := 4
	for i, field in &fields {
		if !field.present { continue }
		if field.size > alignment { alignment = field.size }
		for size % field.size != 0 { size++ }
		positions[i] = size
		size += field.size
	}
	builder.align_to(2)
	vtable := builder.bytes.len
	vsize := 4 + 2 * fields.len
	builder.zeros(vsize)
	builder.number(vtable, u64(vsize), 2)
	builder.number(vtable + 2, u64(size), 2)
	builder.align_to(alignment)
	start := builder.bytes.len
	builder.zeros(size)
	builder.number(start, u64(start - vtable), 4)
	for i in 0 .. positions.len {
		if positions[i] < 0 { continue }
		builder.number(vtable + 4 + i * 2, u64(positions[i]), 2)
		positions[i] += start
	}
	return TableLocation{ start: start, fields: positions }
}

fn (mut builder FlatBuilder) string_value(text &string) int {
	builder.align_to(4)
	start := builder.bytes.len
	builder.zeros(4)
	builder.number(start, u64(text.len), 4)
	for byte in text.bytes() { builder.bytes << byte }
	builder.bytes << u8(0)
	return start
}

fn (mut builder FlatBuilder) path_vector(paths &[]NativePath) int {
	builder.align_to(4)
	start := builder.bytes.len
	builder.zeros(4 + paths.len * 4)
	builder.number(start, u64(paths.len), 4)
	for i, path in paths {
		text := path.display()
		child := builder.string_value(&text)
		builder.offset(start + 4 + i * 4, child)
	}
	return start
}

// Encode a PSEC 1.0 policy FlatBuffer.
// The layout follows the PSEC FlatBuffers schema:
// <https://github.com/microsoft/mxc/blob/main/external/windows-sdk/ProcessSecurityEnvironment.fbs>.
pub fn encode_spec(paths &PolicyPaths, network NetworkAccess) ![]u8 {
	mut builder := FlatBuilder{ bytes: []u8{cap: 1024} }
	builder.bytes << [u8(0), 0, 0, 0, `P`, `S`, `E`, `C`]
	// Vtable offsets (`4 + 2 * field index`) and enum values from the schema.
	root := builder.table([
		Field{ size: 4 },
		Field{ size: 4, present: network.kind != .none },
		Field{ size: 1, present: false },
		Field{ size: 8 },
		Field{ size: 4, present: paths.read_write.len > 0 },
		Field{ size: 4, present: paths.read_only.len > 0 },
		Field{ size: 4, present: paths.denied.len > 0 },
		Field{ size: 4 },
	])
	builder.offset(0, root.start)
	// The inline `SchemaVersion { major: 1, minor: 0 }` struct: two
	// little-endian `uint16`s, written as one `u32`.
	builder.number(root.fields[0], 1, 4)
	// Block access to the clipboard, which can hold secrets.
	// Win32 JOB_OBJECT_UILIMIT_READCLIPBOARD=2, WRITECLIPBOARD=4.
	builder.number(root.fields[3], 6, 8)
	if paths.read_write.len > 0 {
		child := builder.path_vector(&paths.read_write)
		builder.offset(root.fields[4], child)
	}
	if paths.read_only.len > 0 {
		child := builder.path_vector(&paths.read_only)
		builder.offset(root.fields[5], child)
	}
	if paths.denied.len > 0 {
		child := builder.path_vector(&paths.denied)
		builder.offset(root.fields[6], child)
	}
	if network.kind != .none {
		capabilities := if network.kind == .localhost_port {
			// Reaching a loopback listener in another process needs both of these.
			'privateNetworkClientServer,networkLoopback'
		} else {
			// Without `networkLoopback`, PSEC blocks every loopback connection,
			// whatever the egress policy says.
			'internetClient,privateNetworkClientServer,networkLoopback'
		}
		child := builder.string_value(&capabilities)
		builder.offset(root.fields[1], child)
	}
	if network.kind == .localhost_port {
		// With a proxy set, PSEC only allows connections to the proxy's address and
		// port. A proxy without a package identity also needs a peer name, which can
		// be anything.
		net := builder.table([Field{ size: 4 }, Field{ size: 4, present: false }, Field{ size: 4 }])
		builder.offset(root.fields[7], net.start)
		proxy := builder.table([Field{ size: 4 }])
		builder.offset(net.fields[0], proxy.start)
		url := 'http://127.0.0.1:${network.port}'
		url_offset := builder.string_value(&url)
		builder.offset(proxy.fields[0], url_offset)
		peer := 'Zed'
		peer_offset := builder.string_value(&peer)
		builder.offset(net.fields[2], peer_offset)
	} else {
		net := builder.table([Field{ size: 4, present: false }, Field{ size: 4 }])
		builder.offset(root.fields[7], net.start)
		egress := builder.table([Field{ size: 1, present: network.kind == .all }])
		builder.offset(net.fields[1], egress.start)
		if network.kind == .all { builder.number(egress.fields[0], 1, 1) }
	}
	return builder.bytes
}

// The spec's root table, which [`flatbuffers::root`] verifies before reading.
pub struct SpecTable['a] {
	buffer   &'a []u8
	location int
}

pub fn follow['a](buffer &'a []u8, location int) SpecTable['a] {
	return SpecTable['a]{ buffer: buffer, location: location }
}

fn read_number(buffer &[]u8, at int, width int) !u64 {
	if at < 0 || at > buffer.len || width < 1 || width > buffer.len - at {
		return error('FlatBuffer range is outside the policy')
	}
	mut value := u64(0)
	for i in 0 .. width { value |= u64(buffer[at + i]) << (i * 8) }
	return value
}

fn read_offset(buffer &[]u8, at int) !int {
	if at % 4 != 0 { return error('unaligned FlatBuffer offset') }
	delta := read_number(buffer, at, 4)!
	if delta == 0 || delta > u64(buffer.len - at) { return error('invalid FlatBuffer offset') }
	return at + int(delta)
}

struct FieldPosition implements Copy {
	present  bool
	position int
}

fn table_field(buffer &[]u8, location int, vslot int, width int, alignment int) !FieldPosition {
	if location % 4 != 0 { return error('unaligned FlatBuffer table') }
	delta := i64(i32(u32(read_number(buffer, location, 4)!)))
	vtable64 := i64(location) - delta
	if vtable64 < 0 || vtable64 > buffer.len { return error('invalid FlatBuffer vtable') }
	vtable := int(vtable64)
	if vtable % 2 != 0 { return error('unaligned FlatBuffer vtable') }
	vsize := int(read_number(buffer, vtable, 2)!)
	if vsize < 4 || vsize % 2 != 0 || vsize > buffer.len - vtable {
		return error('invalid FlatBuffer vtable size')
	}
	if vslot >= vsize { return FieldPosition{} }
	offset := int(read_number(buffer, vtable + vslot, 2)!)
	if offset == 0 { return FieldPosition{} }
	position := location + offset
	if position % alignment != 0 { return error('unaligned FlatBuffer field') }
	read_number(buffer, position, width)!
	return FieldPosition{ present: true, position: position }
}

fn read_string(buffer &[]u8, at int) !string {
	start := read_offset(buffer, at)!
	if start % 4 != 0 { return error('unaligned FlatBuffer string') }
	length := read_number(buffer, start, 4)!
	if start > buffer.len - 4 || length >= u64(buffer.len - start - 4) {
		return error('invalid FlatBuffer string length')
	}
	end := start + 4 + int(length)
	if buffer[end] != 0 { return error('unterminated FlatBuffer string') }
	bytes := buffer[start + 4..end].clone()
	text := bytes.bytestr()
	if !utf8.validate_str(text) { return error('invalid UTF-8 in FlatBuffer string') }
	return text.clone()
}

pub fn (root &SpecTable) read_write_paths() ![]string {
	field := table_field(root.buffer, root.location, fs_read_write, 4, 4)!
	if !field.present { return []string{} }
	vector := read_offset(root.buffer, field.position)!
	if vector % 4 != 0 { return error('unaligned FlatBuffer vector') }
	count := read_number(root.buffer, vector, 4)!
	if count > u64((root.buffer.len - vector - 4) / 4) {
		return error('invalid FlatBuffer vector length')
	}
	mut paths := []string{cap: int(count)}
	for i in 0 .. int(count) { paths << read_string(root.buffer, vector + 4 + i * 4)! }
	return paths
}

pub fn run_verifier(buffer &[]u8, position int) ! {
	root := follow(buffer, position)
	root.read_write_paths()!
}

pub fn verified_root['a](buffer &'a []u8) !SpecTable['a] {
	location := read_offset(buffer, 0)!
	run_verifier(buffer, location)!
	return follow(buffer, location)
}
