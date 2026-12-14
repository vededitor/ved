// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import editorapp

enum ProjectChangeKind {
	move
	trash
	created
}

struct ProjectChange implements Owned {
	kind ProjectChangeKind
mut:
	move editorapp.ProjectEntryMove
	entry editorapp.ProjectTrashEntry
}
