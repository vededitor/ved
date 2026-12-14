// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

pub struct ProjectTrashEntry implements Owned {
pub:
	source ProjectCopySource
pub mut:
	trash_path string
mut:
	parent_stamp DiskStamp
	identity     FileIdentity
}
