// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

// Check the captured entry again after the confirmation sheet closes. Open
// the parents without following symlinks, as for the other sidebar edits.
pub fn (source &ProjectCopySource) validate_trash() ! {
	if source.entry.parts.len == 0 { return error('Select a project file or folder first.') }
	root := source.entry.open_project_root()!
	defer { drop_owned(root) }
	parent := source.entry.open_parent(&root, false)!
	defer { drop_owned(parent) }
	name := &source.entry.parts[source.entry.parts.len - 1]
	mut metadata := C.stat{}
	if C.fstatat(parent.fd, &char(name.str), &metadata, C.AT_SYMLINK_NOFOLLOW) != 0
		|| u64(metadata.st_dev) != source.stamp.device || u64(metadata.st_ino) != source.stamp.inode {
		return error('The project entry changed before it could be moved to Trash.')
	}
}
