module mentionset

import modules.agent.acp.acpmention
import modules.agent.agentdiagnostics
import sync.arc

pub struct DirectoryContent implements IClone { pub: relative_path string full_path string content string }
pub fn collect_files_in_path(runtime &arc.Arc[Runtime], worktree u64, path &string) []Entry {
	mut files := []Entry{}
	for entry in runtime.get().api.child_entries(worktree, path) {
		if entry.kind == .directory { files << collect_files_in_path(runtime, worktree, &entry.path) }
		else if entry.kind == .file { files << entry.clone() }
	}
	return files
}
pub fn full_mention_for_directory(project &arc.Arc[Entity], path &string) MentionTask {
	runtime := project.get().runtime.clone()
	project_path := runtime.get().api.project_path(project.get().id, path) or { return failed_mention('project path not found for directory mention ${*path}') }
	entry := runtime.get().api.entry_for_path(project.get().id, &project_path) or { return failed_mention('project entry not found') }
	worktree := runtime.get().api.worktree(project.get().id, project_path.worktree_id) or { return failed_mention('worktree not found') }
	mut task := TaskMachine{ runtime: runtime.clone(), kind: .directory, project: [project.clone()] }
	for file in collect_files_in_path(&runtime, worktree.id, &entry.path) {
		relative := runtime.get().api.strip_prefix(&file.path, &entry.path, worktree.path_style) or { file.path.clone() }
		file_path := ProjectPath{ worktree_id: worktree.id, path: file.path.clone() }
		task.files << DirectoryFile{ relative_path: relative, full_path: file.full_path.clone(), path: file_path.clone() }
		task.children << start_project_task(&runtime, project, .directory_file,
			Request{ kind: .open_directory_buffer, project_id: project.get().id, path: file_path }, file.full_path.clone(), acpmention.LineRange{})
	}
	return pending_mention(task)
}
pub fn render_directory_contents(_ &arc.Arc[Runtime], entries []DirectoryContent) string {
	mut output := ''
	for entry in entries {
		fence := agentdiagnostics.codeblock_fence_for_path(entry.full_path.clone(), none)
		output += '\n${fence}${entry.content}\n```'
	}
	return output
}

pub struct ContentEntry implements IClone { pub: id u64 uri acpmention.MentionUri mention Mention }
pub struct ContentsPoll implements IClone { pub: pending bool entries []ContentEntry failure string }
pub struct ContentsTask {
mut:
	project []arc.Arc[Entity]
	items []StoredMention
	full bool
	index int
	directory []MentionTask
	entries []ContentEntry
	failure string
	done bool
}
pub fn (mentions &MentionSet) contents(full bool) ContentsTask {
	project := mentions.project.upgrade() or { return ContentsTask{ done: true, failure: 'Project not found' } }
	return ContentsTask{ project: [project], items: mentions.items.clone(), full: full }
}
pub fn (mut task ContentsTask) poll() ContentsPoll {
	if !task.done {
		for task.index < task.items.len {
			item := &task.items[task.index]
			if task.full && item.uri.kind == .directory && task.directory.len == 0 {
				task.directory << full_mention_for_directory(&task.project[0], &item.uri.path)
			}
			result := if task.directory.len > 0 { task.directory[0].poll() } else { item.task.poll() }
			if result.pending { return ContentsPoll{ pending: true } }
			if result.failure.len > 0 { task.failure = result.failure.clone(); task.entries = []ContentEntry{}; task.done = true; break }
			task.entries << ContentEntry{ id: item.id, uri: item.uri.clone(), mention: result.value[0].clone() }
			task.directory = []MentionTask{}
			task.index++
		}
		if task.index == task.items.len { task.done = true }
		if task.done { task.items = []StoredMention{}; task.directory = []MentionTask{}; task.project = []arc.Arc[Entity]{} }
	}
	return ContentsPoll{ pending: !task.done, entries: task.entries.clone(), failure: task.failure.clone() }
}
