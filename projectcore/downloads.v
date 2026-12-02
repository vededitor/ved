// SPDX-License-Identifier: GPL-3.0-or-later
module projectcore

pub enum FileMessageKind {
	state
	chunk
	absent
}

pub struct FileMessage implements Owned, IClone {
pub:
	kind         FileMessageKind
	file_present bool
	worktree_id  u64
	path         string
	file_id      u64
	content_size u64
	bytes        []u8
}

// project.rs adapted L3314:C119
// For SSH remote projects, use REMOTE_SERVER_PROJECT_ID instead of remote_id()
// end project.rs adapted L3314:C119
// project.rs adapted L3315:C120
// because SSH projects have client_state: Local but still need to communicate with remote server
// end project.rs adapted L3315:C120
// project.rs adapted L3323:C121
// Register BEFORE sending request to avoid race condition
// end project.rs adapted L3323:C121
// project.rs adapted L3356:C122
// The file_id is set from the State message, we just confirm the request succeeded
// end project.rs adapted L3356:C122
pub fn (project &Project) download_file(worktree_id u64, path string, destination_path string) ! {
	if !project.is_via_remote_server() { return error('not a remote project') }
	remote := project.remote_id()
	project_id := if remote.present { remote.value } else { remote_server_project_id }
	id := project.host_api.next_file_id()
	core := project.downloads.core.get()
	// Pre-register before issuing the request, since State can arrive before the
	// request response. SSH uses project ID zero despite local client state.
	lock core.state {
		mut replaced := false
		for index in 0 .. core.state.files.len {
			file := core.state.files[index].clone()
			if file.worktree_id == worktree_id && file.path == path {
				core.state.files[index] = DownloadingFile{ worktree_id: worktree_id, path: path.clone(), destination_path: destination_path.clone(), file_id: some_number(id) }
				replaced = true
				break
			}
		}
		if !replaced {
			core.state.files << DownloadingFile{ worktree_id: worktree_id, path: path.clone(), destination_path: destination_path.clone(), file_id: some_number(id) }
		}
	}
	project.call(.remote, .download_file_by_path, NativeRequest{ id: project_id, id2: worktree_id, id3: id, text: path })!
	// State supplies the authoritative file id; the response only confirms success.
}

// project.rs adapted L6407:C210
// Extract worktree_id and path from the File field
// end project.rs adapted L6407:C210
// project.rs adapted L6437:C211
// No chunks will arrive for an empty file; write it now.
// end project.rs adapted L6437:C211
// project.rs adapted L6471:C212
// Extract data while holding the lock, then release it before await
// end project.rs adapted L6471:C212
// project.rs adapted L6501:C213
// MutexGuard is dropped here
// end project.rs adapted L6501:C213
// project.rs adapted L6503:C214
// Perform the async write outside the lock
// end project.rs adapted L6503:C214
// project.rs adapted L6522:C215
// Remove the completed entry
// end project.rs adapted L6522:C215
pub fn (project &Project) handle_create_file_for_peer(message &FileMessage) ! {
	downloads := project.downloads.clone()
	core := downloads.core.get()
	match message.kind {
		.state {
			if !message.file_present {
				project.log('CreateFileForPeer State has no file')
				return
			}
			mut destination := Text{}
			lock core.state {
				mut index := -1
				for i, file in core.state.files {
					if file.worktree_id == message.worktree_id && file.path == message.path {
						index = i
						break
					}
				}
				if index >= 0 {
					core.state.files[index].total_size = message.content_size
					core.state.files[index].file_id = some_number(message.file_id)
					// Empty files never receive a chunk and must be written immediately.
					if message.content_size == 0 {
						destination = some_text(core.state.files[index].destination_path.clone())
						core.state.files.delete(index)
					}
				}
			}
			if destination.present {
				project.call(.filesystem, .write_file, NativeRequest{ text: destination.value.clone(), data: []u8{} }) or { project.log(err.msg()) }
			}
		}
		.chunk {
			mut destination := Text{}
			mut content := []u8{}
			mut worktree_id := u64(0)
			mut path := ''
			lock core.state {
				for index in 0 .. core.state.files.len {
					file := core.state.files[index].clone()
					if file.file_id.present && file.file_id.value == message.file_id {
						core.state.files[index].chunks << message.bytes
						if u64(core.state.files[index].chunks.len) >= file.total_size && file.total_size > 0 {
							destination = some_text(file.destination_path.clone())
							content = core.state.files[index].chunks.clone()
							core.state.files[index].chunks.clear()
							worktree_id = file.worktree_id
							path = file.path.clone()
						}
						break
					}
				}
			}
			// Release the mutex before the filesystem await, then remove the completed
			// entry even if writing failed; the original handler reports write errors.
			if destination.present {
				project.call(.filesystem, .write_file, NativeRequest{ text: destination.value.clone(), data: content }) or { project.log(err.msg()) }
				lock core.state {
					mut index := -1
					for i, file in core.state.files {
						if file.worktree_id == worktree_id && file.path == path {
							index = i
							break
						}
					}
					if index >= 0 { core.state.files.delete(index) }
				}
			}
		}
		.absent { project.log('CreateFileForPeer has no variant') }
	}
}
