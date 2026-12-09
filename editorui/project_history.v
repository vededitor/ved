// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import editorapp

enum ProjectChangeKind {
	move
	trash
}

struct ProjectChange implements Owned {
	kind ProjectChangeKind
mut:
	move editorapp.ProjectEntryMove
	trash editorapp.ProjectTrashEntry
}
