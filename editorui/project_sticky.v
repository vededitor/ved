// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

struct ProjectStickyRows implements Copy {
	anchor int
	count  int
}

struct ProjectRowHit implements Copy {
	index  int
	slot   int
	sticky bool
}

fn (editor &Editor) project_sticky_rows() ProjectStickyRows {
	$if macos {
		rows := &editor.project.rows
		first := editor.project.scroll
		visible := imin(rows.len - first, editor.project_rows())
		if first == 0 || visible < 2 { return ProjectStickyRows{} }
		// Find a row with room above it for its parents. At the end of a
		// branch, the final child may be covered as its parent scrolls away.
		for slot in 0 .. visible {
			index := first + slot
			depth := (*rows)[index].depth
			if depth < slot || (index + 1 < first + visible
				&& (*rows)[index + 1].depth + 1 == depth && depth <= slot + 1) {
				return ProjectStickyRows{ anchor: index, count: imin(depth, visible - 1) }
			}
		}
		// At extreme nesting or small window heights, keep the nearest
		// ancestors while leaving space for at least one ordinary row.
		anchor := first + visible - 1
		return ProjectStickyRows{ anchor: anchor, count: imin((*rows)[anchor].depth, visible - 1) }
	}
	return ProjectStickyRows{}
}

fn (editor &Editor) project_row_in_slot(slot int, sticky ProjectStickyRows) ProjectRowHit {
	if slot >= sticky.count {
		return ProjectRowHit{ index: editor.project.scroll + slot, slot: slot }
	}
	mut index := sticky.anchor
	for _ in slot .. sticky.count {
		index = editor.project.rows[index].parent
	}
	return ProjectRowHit{ index: index, slot: slot, sticky: true }
}
