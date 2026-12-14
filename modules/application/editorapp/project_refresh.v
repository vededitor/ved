// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

pub fn (tree &ProjectTree) available() bool { return tree.root_available }

// Visit parents before children, so removed branches stop being watched as
// soon as their parent changes. Collapsed directories have no loaded entries.
pub fn (mut tree ProjectTree) check_disk() bool {
	$if !linux && !macos {
		return false
	}
	if tree.root.len == 0 { return false }
	mut changed := tree.check_directory(-1, false)
	for index := 0; index < tree.entries.len; index++ {
		if tree.entries[index].expanded {
			if tree.check_directory(index, false) { changed = true }
		} else if stamp := tree.entries[index].compact_stamp {
			if disk_stamp(&tree.entries[index].path) != stamp {
				tree.entries[index].compact_stamp = none
				changed = true
			}
		}
	}
	return changed
}

fn (mut tree ProjectTree) check_directory(index int, force bool) bool {
	root := index < 0
	path := if root { tree.root.clone() } else { tree.entries[index].path.clone() }
	defer { drop_owned(path) }
	stamp := disk_stamp(&path)
	previous := if root { tree.root_stamp } else { tree.entries[index].directory_stamp }
	if !force && previous == stamp { return false }
	depth := if root { 0 } else { tree.entries[index].depth + 1 }
	mut available := stamp.is_directory()
	children := if available {
		project_entries(&path, depth, 0) or {
			available = false
			[]ProjectEntry{}
		}
	} else {
		[]ProjectEntry{}
	}
	defer { drop_owned(children) }
	// If the directory moved or changed during listing, leave the previous
	// observation in place so the next poll reads the current directory.
	if disk_stamp(&path) != stamp { return false }
	mut availability_changed := false
	// Retry a failed listing even if the directory's metadata is unchanged.
	observed := if available || !stamp.is_directory() { stamp } else { previous }
	if root {
		availability_changed = tree.root_available != available
		tree.root_available = available
		tree.root_stamp = observed
	} else {
		tree.entries[index].directory_stamp = observed
	}
	end := if root { tree.entries.len } else { tree.descendants_end(index) }
	changed := tree.update_children(index + 1, end, &children)
	return changed || availability_changed
}

// The new listing contains direct children only. Reuse the visible subtree
// of every surviving expanded folder, including its own disk observation.
fn (mut tree ProjectTree) update_children(first int, end int, children &[]ProjectEntry) bool {
	mut expanded := map[string]int{}
	defer { drop_owned(expanded) }
	mut same := true
	mut count := 0
	for index := first; index < end; index = tree.descendants_end(index) {
		old := &tree.entries[index]
		if old.expanded { expanded[old.path] = index }
		if count >= children.len || old.path != children[count].path || old.folder != children[count].folder {
			same = false
		}
		count++
	}
	if same && count == children.len { return false }
	mut rows := []ProjectEntry{cap: children.len}
	defer { drop_owned(rows) }
	for row in 0 .. children.len {
		if children[row].folder && children[row].path in expanded {
			start := expanded[children[row].path]
			for index in start .. tree.descendants_end(start) {
				rows << tree.entries[index].clone()
			}
		} else {
			rows << children[row].clone()
		}
	}
	tree.replace_entries(first, end, &rows)
	return true
}
