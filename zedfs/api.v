// SPDX-License-Identifier: GPL-3.0-or-later
module zedfs

pub fn start_task(fs &Fs, request FsRequest) FsTask {
	return FsTask{ fs: clone_fs(fs), frames: [Frame{ request: request }] }
}

pub fn create_dir(fs &Fs, path &Path) FsTask {
	return start_task(fs, FsRequest{ operation: .create_dir, path: clone_path(path) })
}

pub fn create_symlink(fs &Fs, path &Path, target Path) FsTask {
	return start_task(fs, FsRequest{ operation: .create_symlink, path: clone_path(path), target: [target] })
}

pub fn create_file(fs &Fs, path &Path, options CreateOptions) FsTask {
	return start_task(fs, FsRequest{ operation: .create_file, path: clone_path(path), create: options })
}

pub fn create_file_with(fs &Fs, path &Path, content AsyncReader) FsTask {
	return start_task(fs, FsRequest{ operation: .create_file_with, path: clone_path(path), input: [clone_handle(&content.owner)] })
}

pub fn extract_tar_file(fs &Fs, path &Path, content Archive) FsTask {
	return start_task(fs, FsRequest{ operation: .extract_tar_file, path: clone_path(path), input: [clone_handle(&content.owner)] })
}

pub fn copy_file(fs &Fs, source &Path, target &Path, options CopyOptions) FsTask {
	return start_task(fs, FsRequest{ operation: .copy_file, path: clone_path(source), target: [clone_path(target)], copy: options })
}

pub fn rename(fs &Fs, source &Path, target &Path, options RenameOptions) FsTask {
	return start_task(fs, FsRequest{ operation: .rename, path: clone_path(source), target: [clone_path(target)], rename: options })
}

pub fn remove_dir(fs &Fs, path &Path, options RemoveOptions) FsTask {
	return start_task(fs, FsRequest{ operation: .remove_dir, path: clone_path(path), remove: options })
}

pub fn remove_file(fs &Fs, path &Path, options RemoveOptions) FsTask {
	return start_task(fs, FsRequest{ operation: .remove_file, path: clone_path(path), remove: options })
}

pub fn lock_file(fs &Fs, path &Path, kind FileLockKind) FsTask {
	return start_task(fs, FsRequest{ operation: .lock_file, path: clone_path(path), lock_kind: kind })
}

pub fn try_lock_file(fs &Fs, path &Path, kind FileLockKind) FsTask {
	return start_task(fs, FsRequest{ operation: .try_lock_file, path: clone_path(path), lock_kind: kind })
}

pub fn trash(fs &Fs, path &Path, options RemoveOptions) FsTask {
	return start_task(fs, FsRequest{ operation: .trash, path: clone_path(path), remove: options })
}

pub fn restore(fs &Fs, id TrashId) FsTask {
	return start_task(fs, FsRequest{ operation: .restore, trash_id: id })
}

pub fn open_sync(fs &Fs, path &Path) FsTask {
	return start_task(fs, FsRequest{ operation: .open_sync, path: clone_path(path) })
}

pub fn open_handle(fs &Fs, path &Path) FsTask {
	return start_task(fs, FsRequest{ operation: .open_handle, path: clone_path(path) })
}

pub fn load(fs &Fs, path &Path) FsTask {
	return start_task(fs, FsRequest{ operation: .load, path: clone_path(path) })
}

pub fn load_bytes(fs &Fs, path &Path) FsTask {
	return start_task(fs, FsRequest{ operation: .load_bytes, path: clone_path(path) })
}

pub fn default_load(fs &Fs, path &Path) FsTask {
	return start_task(fs, FsRequest{ operation: .load_default, path: clone_path(path) })
}

pub fn atomic_write(fs &Fs, path Path, text string) FsTask {
	return start_task(fs, FsRequest{ operation: .atomic_write, path: path, text: text })
}

pub fn save(fs &Fs, path &Path, text &RopeSnapshot, ending LineEnding) FsTask {
	return start_task(fs, FsRequest{ operation: .save, path: clone_path(path), chunks: chunks_with_line_ending(text, ending), byte_len: text.byte_len, line_ending: ending })
}

pub fn write(fs &Fs, path &Path, content &[]u8) FsTask {
	return start_task(fs, FsRequest{ operation: .write, path: clone_path(path), data: content.clone() })
}

pub fn canonicalize(fs &Fs, path &Path) FsTask {
	return start_task(fs, FsRequest{ operation: .canonicalize, path: clone_path(path) })
}

pub fn is_file(fs &Fs, path &Path) FsTask {
	return start_task(fs, FsRequest{ operation: .is_file, path: clone_path(path) })
}

pub fn is_dir(fs &Fs, path &Path) FsTask {
	return start_task(fs, FsRequest{ operation: .is_dir, path: clone_path(path) })
}

pub fn metadata(fs &Fs, path &Path) FsTask {
	return start_task(fs, FsRequest{ operation: .metadata, path: clone_path(path) })
}

pub fn is_symlink(fs &Fs, path &Path) FsTask {
	return start_task(fs, FsRequest{ operation: .is_symlink, path: clone_path(path) })
}

pub fn read_link(fs &Fs, path &Path) FsTask {
	return start_task(fs, FsRequest{ operation: .read_link, path: clone_path(path) })
}

pub fn read_dir(fs &Fs, path &Path) FsTask {
	return start_task(fs, FsRequest{ operation: .read_dir, path: clone_path(path) })
}

pub fn directory_next(fs &Fs, directory &DirectoryStream) FsTask {
	return start_task(fs, FsRequest{ operation: .directory_next, path: clone_path(&directory.path), input: [clone_handle(&directory.owner)] })
}

pub fn watch(fs &Fs, path &Path, latency_ms u64) FsTask {
	return start_task(fs, FsRequest{ operation: .watch, path: clone_path(path), latency_ms: latency_ms })
}

pub fn git_init(fs &Fs, cwd &Path, fallback_branch string) FsTask {
	return start_task(fs, FsRequest{ operation: .git_init, path: clone_path(cwd), text: fallback_branch })
}

pub fn git_clone(fs &Fs, cwd &Path, url &string) FsTask {
	return start_task(fs, FsRequest{ operation: .git_clone, path: clone_path(cwd), text: url.clone() })
}

pub fn git_config(fs &Fs, cwd &Path, args []string) FsTask {
	return start_task(fs, FsRequest{ operation: .git_config, path: clone_path(cwd), args: args })
}

pub fn git_command(fs &Fs, binary &Path, cwd &Path, args []string) FsTask {
	return start_task(fs, FsRequest{ operation: .git_command, path: clone_path(cwd), target: [clone_path(binary)], args: args })
}

pub fn is_case_sensitive(fs &Fs) FsTask {
	return start_task(fs, FsRequest{ operation: .is_case_sensitive })
}

pub fn copy_recursive(fs &Fs, source &Path, target &Path, options CopyOptions) FsTask {
	return start_task(fs, FsRequest{ operation: .copy_recursive, path: clone_path(source), target: [clone_path(target)], copy: options })
}

pub fn read_dir_items(fs &Fs, path &Path) FsTask {
	return start_task(fs, FsRequest{ operation: .read_dir_items, path: clone_path(path) })
}
