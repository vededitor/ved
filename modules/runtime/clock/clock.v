// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/clock/src/clock.rs.
module clock

pub type ReplicaId = u16
pub type Seq = u32

pub const local = ReplicaId(0)
pub const remote_server = ReplicaId(1)
pub const agent = ReplicaId(2)
pub const local_branch = ReplicaId(3)
pub const first_collab_id = ReplicaId(8)

pub fn new_replica_id(id u16) ReplicaId { return ReplicaId(id) }

pub fn (id ReplicaId) as_u16() u16 { return u16(id) }

pub fn (id ReplicaId) is_remote() bool {
	return id == remote_server || id >= first_collab_id
}

pub fn (id ReplicaId) fmt() string {
	return match id {
		local { '<local>' }
		remote_server { '<remote>' }
		agent { '<agent>' }
		local_branch { '<branch>' }
		else { u16(id).str() }
	}
}

pub struct Lamport implements Copy {
pub mut:
	value Seq
	replica_id ReplicaId
}

pub const lamport_min = Lamport{}
pub const lamport_max = Lamport{Seq(max_u32), ReplicaId(max_u16)}

pub fn new_lamport(id ReplicaId) Lamport { return Lamport{Seq(1), id} }

pub fn (t Lamport) as_u64() u64 {
	return (u64(t.value) << 32) | u64(t.replica_id)
}

pub fn (t Lamport) cmp(other Lamport) int {
	if t.value < other.value { return -1 }
	if t.value > other.value { return 1 }
	if t.replica_id < other.replica_id { return -1 }
	if t.replica_id > other.replica_id { return 1 }
	return 0
}

pub fn (t Lamport) partial_cmp(other Lamport) ?int { return t.cmp(other) }

pub fn (mut t Lamport) tick() Lamport {
	old := t
	assert t.value < max_u32
	t.value++
	return old
}

pub fn (mut t Lamport) observe(other Lamport) {
	if other.value > t.value { t.value = other.value }
	assert t.value < max_u32
	t.value++
}

pub fn (t Lamport) fmt() string {
	if t == lamport_max { return 'Lamport {MAX}' }
	if t == lamport_min { return 'Lamport {MIN}' }
	return 'Lamport {${t.replica_id.fmt()}: ${t.value}}'
}

pub struct Global implements Owned, IClone {
mut:
	values []Seq
}

pub fn new_global() Global { return Global{} }

pub fn (g &Global) clone() Global { return Global{values: g.values.clone()} }

pub fn (mut g Global) clone_from(source &Global) {
	g.values = source.values.clone()
}

pub fn (g &Global) get(id ReplicaId) Seq {
	return g.values[int(id)] or { Seq(0) }
}

fn (mut g Global) ensure_len(length int) {
	for g.values.len < length { g.values << Seq(0) }
}

pub fn (mut g Global) observe(t Lamport) {
	assert t.replica_id != lamport_max.replica_id
	if t.value == 0 { return }
	i := int(t.replica_id)
	g.ensure_len(i + 1)
	if t.value > g.values[i] { g.values[i] = t.value }
}

pub fn (mut g Global) join(other &Global) {
	g.ensure_len(other.values.len)
	for i, right in other.values {
		if right > g.values[i] { g.values[i] = right }
	}
}

pub fn (mut g Global) meet(other &Global) {
	g.ensure_len(other.values.len)
	mut length := 0
	for i, right in other.values {
		left := g.values[i]
		if left == 0 || (right != 0 && right < left) { g.values[i] = right }
		if g.values[i] != 0 { length = i + 1 }
	}
	if g.values.len == other.values.len { g.values.trim(length) }
}

pub fn (g &Global) observed(t Lamport) bool {
	return g.get(t.replica_id) >= t.value
}

pub fn (g &Global) observed_any(other &Global) bool {
	for i, right in other.values {
		if i >= g.values.len { break }
		if right > 0 && g.values[i] >= right { return true }
	}
	return false
}

pub fn (g &Global) observed_all(other &Global) bool {
	if g.values.len < other.values.len { return false }
	for i, right in other.values {
		if g.values[i] < right { return false }
	}
	return true
}

pub fn (g &Global) changed_since(other &Global) bool {
	return !other.observed_all(g)
}

pub fn (g &Global) most_recent() ?Lamport {
	if g.values.len == 0 { return none }
	mut best := 0
	for i, value in g.values {
		if value >= g.values[best] { best = i }
	}
	return Lamport{g.values[best], ReplicaId(best)}
}

// An owned snapshot keeps iteration valid across source mutation and release.
pub struct ReplicaIterator implements Owned {
	values []Seq
mut:
	index int
}

pub fn (g &Global) iter() ReplicaIterator {
	return ReplicaIterator{values: g.values.clone()}
}

pub fn (mut it ReplicaIterator) next() ?Lamport {
	if it.index >= it.values.len { return none }
	i := it.index
	it.index++
	return Lamport{it.values[i], ReplicaId(i)}
}

pub fn from_iter(times &[]Lamport) Global {
	mut result := new_global()
	for t in times { result.observe(t) }
	return result
}

pub fn (g &Global) fmt() string {
	mut result := 'Global {'
	for i, value in g.values {
		if value == 0 { continue }
		if i > 0 { result += ', ' }
		result += '${ReplicaId(i).fmt()}: ${value}'
	}
	return result + '}'
}
