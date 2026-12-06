// SPDX-License-Identifier: GPL-3.0-or-later
module sandboxendtoend

pub enum FileOperationKind { read write append create_directory delete rename copy symlink hard_link list stat denied_open device }
pub enum DeviceKind { null_device stderr stdout }
pub struct FileOperation implements IClone {
pub:
	kind FileOperationKind
	path RelativePath
	other RelativePath
	contents string
	recursive bool
	temporary bool
	device DeviceKind
}

// Native adapters execute these operations in order and stop at the first
// failure, preserving the source's && sequencing. Paths remain confined to
// the scenario directory (or its own TMPDIR). No shell text is accepted.
pub fn file_operations(action &Action) ![]FileOperation {
	match action.kind {
		.ordinary_file_sequence {
			return [
				FileOperation{ kind: .create_directory, path: relative_path('a/b/c')!, recursive: true },
				FileOperation{ kind: .write, path: relative_path('a/f.txt')!, contents: 'hi\n' },
				FileOperation{ kind: .rename, path: relative_path('a/f.txt')!, other: relative_path('a/g.txt')! },
				FileOperation{ kind: .symlink, path: relative_path('g.txt')!, other: relative_path('a/link')! },
				FileOperation{ kind: .append, path: relative_path('a/link')!, contents: 'x\n' },
				FileOperation{ kind: .hard_link, path: relative_path('a/g.txt')!, other: relative_path('a/hard')! },
				FileOperation{ kind: .delete, path: relative_path('a/b')!, recursive: true },
				FileOperation{ kind: .read, path: relative_path('a/g.txt')! },
				FileOperation{ kind: .read, path: relative_path('a/hard')! },
				FileOperation{ kind: .list, path: relative_path('a')! },
				FileOperation{ kind: .stat, path: relative_path('a/g.txt')! },
			]
		}
		.remembered_writes {
			return [FileOperation{ kind: .write, path: relative_path('ask/remember-a.txt')!, contents: 'x\n' },
				FileOperation{ kind: .write, path: relative_path('ask/remember-b.txt')!, contents: 'x\n' }]
		}
		.write_temp {
			return [FileOperation{ kind: .write, path: action.path.clone(), contents: 'x\n', temporary: true },
				FileOperation{ kind: .read, path: action.path.clone(), temporary: true }]
		}
		.devices {
			return [FileOperation{ kind: .device, device: .null_device, contents: 'x\n' },
				FileOperation{ kind: .device, device: .stderr, contents: 'x\n' },
				FileOperation{ kind: .device, device: .stdout, contents: 'x\n' }]
		}
		.read, .write, .append, .create_directory, .delete, .rename, .copy, .symlink, .list, .stat, .open_denied {
			kind := match action.kind {
				.read { FileOperationKind.read }
				.write { FileOperationKind.write }
				.append { FileOperationKind.append }
				.create_directory { FileOperationKind.create_directory }
				.delete { FileOperationKind.delete }
				.rename { FileOperationKind.rename }
				.copy { FileOperationKind.copy }
				.symlink { FileOperationKind.symlink }
				.list { FileOperationKind.list }
				.stat { FileOperationKind.stat }
				else { FileOperationKind.denied_open }
			}
			return [FileOperation{ kind: kind, path: action.path.clone(), other: action.other.clone(),
				contents: if action.kind in [.write, .append] { 'content\n' } else { '' },
				recursive: action.kind in [.create_directory, .delete] }]
		}
		else { return []FileOperation{} }
	}
}
