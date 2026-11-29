// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

pub struct IndexTextFile implements IClone {
pub mut:
	path_value        string
	full_path_value   string
	path_style_value  PathStyle
	file_name_value   string
	worktree_id_value u64
	private_value     bool
}

pub struct HistoricDiskState {
pub mut:
	is_historic bool = true
	was_deleted bool
}

pub struct IndexFileProto implements IClone {
pub mut:
	worktree_id u64
	entry_id    ?u64
	path        string
	mtime       ?i64
	is_deleted  bool
	is_historic bool = true
	is_private  bool
}

pub fn IndexTextFile.new(file &BufferFile) IndexTextFile {
	return IndexTextFile{ path_value: file.path.clone(), full_path_value: file.full_path.clone(), path_style_value: file.path_style, file_name_value: file.file_name.clone(), worktree_id_value: file.worktree_id, private_value: file.is_private }
}

pub fn (file &IndexTextFile) as_local() ?BufferFile { return none }

pub fn (file &IndexTextFile) disk_state() HistoricDiskState { return HistoricDiskState{} }

pub fn (file &IndexTextFile) path() string { return file.path_value.clone() }

pub fn (file &IndexTextFile) full_path() string { return file.full_path_value.clone() }

pub fn (file &IndexTextFile) path_style() PathStyle { return file.path_style_value }

pub fn (file &IndexTextFile) file_name() string { return file.file_name_value.clone() }

pub fn (file &IndexTextFile) worktree_id() u64 { return file.worktree_id_value }

pub fn (file &IndexTextFile) is_private() bool { return file.private_value }

pub fn (file &IndexTextFile) to_proto() IndexFileProto {
	return IndexFileProto{ worktree_id: file.worktree_id_value, path: file.path_value.clone(), is_private: file.private_value }
}

fn (file &IndexTextFile) buffer_file() BufferFile {
	return BufferFile{ path: file.path_value.clone(), full_path: file.full_path_value.clone(), path_style: file.path_style_value, file_name: file.file_name_value.clone(), worktree_id: file.worktree_id_value, is_private: file.private_value, exists: true }
}
