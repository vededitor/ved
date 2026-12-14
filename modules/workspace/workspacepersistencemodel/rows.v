// SPDX-License-Identifier: GPL-3.0-or-later
module workspacepersistencemodel

import sync.arc

pub struct SharedPath implements Owned, Drop {
mut:
	core arc.Arc[NativePath] @[required]
}
pub fn shared_path(bytes []u8) SharedPath { return SharedPath{core: arc.new(NativePath{bytes: bytes})} }
pub fn (path &SharedPath) clone() SharedPath { return SharedPath{core: path.core.clone()} }
pub fn (mut path SharedPath) drop() { path.core.drop() }
pub fn (path &'a SharedPath) view['a]() &'a NativePath { return path.core.get() }

struct PathRows[T] implements Owned {
	path SharedPath @[required]
mut:
	values []T
}
pub struct Rows[T] implements Owned {
mut:
	entries []PathRows[T]
}

// The supplied comparator is the platform Path::Ord adapter. It is borrowed
// only for this call; using raw display-string ordering would change path keys.
pub fn (mut rows Rows[T]) insert(path SharedPath, values []T, compare fn (&NativePath, &NativePath) int) {
	mut at := rows.entries.len
	for index, entry in rows.entries {
		ordering := compare(entry.path.view(), path.view())
		if ordering == 0 { rows.entries[index].values = values; return }
		if ordering > 0 { at = index; break }
	}
	rows.entries.insert(at, PathRows[T]{path: path, values: values})
}

pub fn (rows &Rows[T]) path_count() int { return rows.entries.len }

pub fn add_saved_rows[T](mut rows Rows[T], saved_rows Rows[T], row fn (&T) u32,
	compare fn (&NativePath, &NativePath) int) {
	mut saved := saved_rows
	saved.entries.reverse_in_place()
	for saved.entries.len > 0 {
		mut entry := saved.entries.pop()
		mut at := rows.entries.len
		mut found := false
		for index, existing in rows.entries {
			ordering := compare(existing.path.view(), entry.path.view())
			if ordering == 0 { at = index; found = true; break }
			if ordering > 0 { at = index; break }
		}
		if !found { rows.entries.insert(at, PathRows[T]{path: entry.path.clone()}) }
		entry.values.reverse_in_place()
		for entry.values.len > 0 {
			candidate := entry.values.pop()
			mut duplicate := false
			for existing in rows.entries[at].values {
				if row(&existing) == row(&candidate) { duplicate = true; break }
			}
			if !duplicate { rows.entries[at].values << candidate }
			else { drop_owned(candidate) }
		}
	}
}
