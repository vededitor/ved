// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module clock

fn test_lamport_clock() {
	mut t := new_lamport(agent)
	first := t.tick()
	assert first.value == 1 && t.value == 2
	assert first.fmt() == 'Lamport {<agent>: 1}'
	t.observe(Lamport{9, local})
	assert t.value == 10 && t.replica_id == agent
}

fn test_replica_boundaries_and_formatting() {
	for i, name in ['<local>', '<remote>', '<agent>', '<branch>', '4', '5', '6', '7', '8', '9'] {
		id := new_replica_id(u16(i))
		assert id.as_u16() == u16(i)
		assert id.is_remote() == (i == 1 || i >= 8)
		assert id.fmt() == name
	}
	assert lamport_min.fmt() == 'Lamport {MIN}'
	assert lamport_max.fmt() == 'Lamport {MAX}'
	assert lamport_max.as_u64() == u64(0xffffffff0000ffff)
}

fn test_total_order_and_older_observations() {
	mut t := Lamport{4, first_collab_id}
	other := Lamport{4, agent}
	assert t.cmp(other) == 1 && other.partial_cmp(t)? == -1
	assert t.cmp(t) == 0
	assert t.as_u64() == (u64(4) << 32) + 8
	t.observe(Lamport{1, local})
	assert t.value == 5
	assert t.cmp(Lamport{6, local}) == -1
}

fn test_sparse_iteration_and_tie_breaking() {
	mut g := new_global()
	g.observe(Lamport{0, first_collab_id})
	assert g.most_recent() == none
	assert g.fmt() == 'Global {}'
	assert g.observed(Lamport{0, agent})
	g.observe(Lamport{7, agent})
	g.observe(Lamport{4, agent})
	g.observe(Lamport{7, first_collab_id})
	assert g.most_recent()? == Lamport{7, first_collab_id}
	assert g.fmt() == 'Global {, <agent>: 7, 8: 7}'
	mut it := g.iter()
	for i in 0 .. 9 {
		t := it.next()?
		assert t.replica_id == ReplicaId(i)
		assert t.value == if i in [2, 8] { 7 } else { 0 }
	}
	assert it.next() == none
}

fn test_join_meet_and_clone_independence() {
	a := [Lamport{6, local}, Lamport{2, remote_server}, Lamport{8, first_collab_id}]
	b := [Lamport{4, local}, Lamport{3, agent}, Lamport{1, agent}]
	left := from_iter(&a)
	right := from_iter(&b)
	assert left.observed_any(&right) && !left.observed_all(&right)
	assert left.changed_since(&right) && right.changed_since(&left)
	mut joined := left.clone()
	joined.join(&right)
	assert joined.observed_all(&left) && joined.observed_all(&right)
	assert joined.get(local) == 6 && joined.get(agent) == 3
	assert left.get(agent) == 0
	mut short := right.clone()
	short.meet(&left)
	mut long := left.clone()
	long.meet(&right)
	assert short == long
	assert long.fmt() == 'Global {<local>: 4, <remote>: 2, <agent>: 3, 8: 8}'
	joined.clone_from(&right)
	assert joined == right && !joined.changed_since(&right)
	joined.join(&left)
	assert joined.get(first_collab_id) == 8 && right.get(first_collab_id) == 0
}

fn test_disjoint_and_empty_vectors() {
	mut a := new_global()
	mut b := new_global()
	assert a.observed_all(&b) && !a.observed_any(&b)
	a.observe(Lamport{2, remote_server})
	b.observe(Lamport{4, local_branch})
	assert !a.observed_any(&b) && !b.observed_any(&a)
	a.meet(&b)
	assert a.observed_all(&b) && a.get(remote_server) == 2
	assert !b.observed_all(&a)
}
