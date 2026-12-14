module mentionset

import modules.agent.acp.acpmention
import sync.arc

pub struct StoredMention implements IClone { pub: id u64 uri acpmention.MentionUri task MentionTask }
pub struct LoadingEntry implements IClone { pub: id u64 loading arc.Arc[LoadingContext] }
pub struct MentionSet {
mut:
	runtime arc.Arc[Runtime]
	project arc.Weak[Entity]
	thread_store []arc.Arc[Entity]
	items []StoredMention
	loading []LoadingEntry
}
pub fn new(runtime &arc.Arc[Runtime], project arc.Weak[Entity], thread_store []arc.Arc[Entity]) MentionSet {
	return MentionSet{ runtime: runtime.clone(), project: project, thread_store: thread_store }
}
pub fn (mut mentions MentionSet) remove_invalid(snapshot &EditorSnapshot) {
	for crease in snapshot.creases { if !crease.start_valid { mentions.remove_without_disambiguation(crease.id) } }
}
pub fn (mut mentions MentionSet) insert_mention(id u64, uri acpmention.MentionUri, task MentionTask,
	loading []arc.Arc[LoadingContext]) {
	mentions.store_mention(StoredMention{ id: id, uri: uri, task: task })
	if loading.len > 0 {
		mut updated := false
		for index in 0 .. mentions.loading.len {
			if mentions.loading[index].id == id { mentions.loading[index] = LoadingEntry{ id: id, loading: loading[0].clone() }; updated = true; break }
		}
		if !updated { mentions.loading << LoadingEntry{ id: id, loading: loading[0].clone() } }
	}
	mentions.recompute_disambiguation()
}
fn (mut mentions MentionSet) store_mention(item StoredMention) {
	for index in 0 .. mentions.items.len {
		if mentions.items[index].id == item.id { mentions.items[index] = item; return }
	}
	mentions.items << item
}
fn (mut mentions MentionSet) remove_without_disambiguation(id u64) {
	for index in 0 .. mentions.items.len { if mentions.items[index].id == id { mentions.items.delete(index); break } }
	for index in 0 .. mentions.loading.len { if mentions.loading[index].id == id { mentions.loading.delete(index); break } }
}
pub fn (mut mentions MentionSet) remove_mention(id u64) { mentions.remove_without_disambiguation(id); mentions.recompute_disambiguation() }
pub fn (mentions &MentionSet) creases() []u64 { return mentions.items.map(it.id) }
pub fn (mentions &MentionSet) is_empty() bool { return mentions.items.len == 0 }
pub fn (mentions &MentionSet) mentions() []acpmention.MentionUri {
	mut result := []acpmention.MentionUri{}
	mut seen := map[string]bool{}
	for item in &mentions.items { key := item.uri.to_json(); if key !in seen { seen[key] = true; result << item.uri.clone() } }
	return result
}
pub fn (mentions &MentionSet) mention_uri_for_crease(id u64) ?acpmention.MentionUri {
	for item in &mentions.items { if item.id == id { return item.uri.clone() } }
	return none
}
pub struct ResolvedMention implements IClone { pub: uri acpmention.MentionUri value []Mention }
pub fn (mentions &MentionSet) resolved_mention_for_crease(id u64) ?ResolvedMention {
	for item in &mentions.items {
		if item.id == id {
			result := item.task.poll()
			return ResolvedMention{ uri: item.uri.clone(), value: if !result.pending && result.failure.len == 0 { result.value } else { []Mention{} } }
		}
	}
	return none
}
pub fn (mut mentions MentionSet) set_mentions(items []StoredMention) {
	ids := items.map(it.id)
	mut index := mentions.loading.len - 1
	for index >= 0 { if mentions.loading[index].id !in ids { mentions.loading.delete(index) }; index-- }
	mentions.items = items
}
pub fn (mut mentions MentionSet) clear() []StoredMention {
	mentions.loading = []LoadingEntry{}
	mut drained := []StoredMention{}
	for mentions.items.len > 0 { drained << mentions.items.pop() }
	return drained
}
pub fn (mentions &MentionSet) recompute_disambiguation() {
	labels := compute_disambiguated_labels(&mentions.items)
	for label in labels {
		for entry in &mentions.loading { if entry.id == label.id { entry.loading.get().set_label(&label.label) } }
	}
}
pub struct CreaseLabel implements IClone { pub: id u64 label string }
pub fn compute_disambiguated_labels(items &[]StoredMention) []CreaseLabel {
	mut uris := []&acpmention.MentionUri{}
	for index in 0 .. items.len { uris << &(*items)[index].uri }
	labels := disambiguated_labels_for_uris(&uris)
	mut result := []CreaseLabel{}
	for index in 0 .. items.len { result << CreaseLabel{ id: (*items)[index].id, label: labels[index].clone() } }
	return result
}
pub fn disambiguated_labels_for_uris(uris &[]&acpmention.MentionUri) []string {
	mut unique := []int{}
	mut original_to_unique := []int{}
	mut seen := map[string]int{}
	for index in 0 .. uris.len {
		key := (*uris)[index].to_json()
		if at := seen[key] { original_to_unique << at } else { seen[key] = unique.len; original_to_unique << unique.len; unique << index }
	}
	mut details := []int{ len: unique.len }
	path_host := acpmention.PathHost{}
	mut names := []string{}
	for index in unique { names << (*uris)[index].disambiguated_name(0, &path_host) }
	for {
		mut collisions := []bool{ len: unique.len }
		for i in 0 .. names.len { for j in i + 1 .. names.len { if names[i] == names[j] { collisions[i] = true; collisions[j] = true } } }
		mut changed := false
		for index in 0 .. names.len {
			if !collisions[index] { continue }
			candidate := (*uris)[unique[index]].disambiguated_name(details[index] + 1, &path_host)
			if candidate != names[index] { details[index]++; names[index] = candidate; changed = true }
		}
		if !changed { break }
	}
	mut result := []string{}
	for index in original_to_unique { result << names[index].clone() }
	return result
}

fn start_project_task(runtime &arc.Arc[Runtime], project &arc.Arc[Entity], kind MachineKind,
	request Request, text string, range acpmention.LineRange) MentionTask {
	mut machine := TaskMachine{ runtime: runtime.clone(), project: [project.clone()], kind: kind, text: text, line_range: range }
	machine.start(request) or { if kind == .file { return ready_mention(link_mention()) }; return failed_mention(err.msg()) }
	return pending_mention(machine)
}
pub fn (mentions &MentionSet) confirm_mention_for_uri(uri acpmention.MentionUri, supports_images bool,
	http_client arc.Arc[Entity]) MentionTask {
	return match uri.kind {
		.fetch { mentions.confirm_mention_for_fetch(uri.url.clone(), http_client) }
		.directory { ready_mention(link_mention()) }
		.thread { mentions.confirm_mention_for_thread(uri.thread_id.clone()) }
		.file { mentions.confirm_mention_for_file(uri.path.clone(), supports_images) }
		.symbol { mentions.confirm_mention_for_symbol(uri.path.clone(), uri.line_range) }
		.skill { mentions.confirm_mention_for_skill(uri.source.clone(), uri.path.clone()) }
		.diagnostics { mentions.confirm_mention_for_diagnostics(uri.include_errors, uri.include_warnings) }
		.git_diff { mentions.confirm_mention_for_git_diff(uri.base_ref.clone()) }
		.selection {
			if uri.has_path { mentions.confirm_mention_for_symbol(uri.path.clone(), uri.line_range) } else { failed_mention('Untitled buffer selection mentions are not supported for paste') }
		}
		else { failed_mention('Unsupported mention URI type for paste') }
	}
}
pub fn (mentions &MentionSet) confirm_mention_for_file(path string, supports_images bool) MentionTask {
	mut project := mentions.project.upgrade() or { return failed_mention('project not found') }
	defer { project.drop() }
	project_path := mentions.runtime.get().api.project_path(project.get().id, &path) or { return failed_mention('project path not found for file mention ${path}') }
	if is_raster_image_path(&mentions.runtime, &path) {
		if !supports_images { return failed_mention('This model does not support images yet') }
		return start_project_task(&mentions.runtime, &project, .image, Request{ kind: .open_image, project_id: project.get().id, path: project_path }, path, acpmention.LineRange{})
	}
	return start_project_task(&mentions.runtime, &project, .file, Request{ kind: .open_buffer, project_id: project.get().id, path: project_path }, path, acpmention.LineRange{})
}
pub fn (mentions &MentionSet) confirm_mention_for_fetch(url string, http_client arc.Arc[Entity]) MentionTask { return fetch_url_content(http_client, url) }
pub fn (mentions &MentionSet) confirm_mention_for_symbol(path string, lines acpmention.LineRange) MentionTask {
	mut project := mentions.project.upgrade() or { return failed_mention('project not found') }
	defer { project.drop() }
	project_path := mentions.runtime.get().api.project_path(project.get().id, &path) or { return failed_mention('project path not found for symbol mention ${path}') }
	return start_project_task(&mentions.runtime, &project, .symbol, Request{ kind: .open_buffer, project_id: project.get().id, path: project_path }, path, lines)
}
pub fn project_path_for_skill(project &arc.Arc[Entity], source &string, path &string) ?ProjectPath {
	for worktree in project.get().runtime.get().api.worktrees(project.get().id) {
		if worktree.root_name != *source { continue }
		relative := project.get().runtime.get().api.strip_prefix(path, &worktree.abs_path, worktree.path_style) or { continue }
		if !project.get().runtime.get().api.valid_relative_path(&relative, worktree.path_style) { continue }
		return ProjectPath{ worktree_id: worktree.id, path: relative }
	}
	return none
}
pub fn (mentions &MentionSet) confirm_mention_for_skill(source string, path string) MentionTask {
	if content := mentions.runtime.get().api.builtin_skill(&path) { return ready_mention(text_mention(content, []arc.Arc[Entity]{})) }
	if mut project := mentions.project.upgrade() {
		if source == mentions.runtime.get().api.global_skill_label() && mentions.runtime.get().api.global_skills_are_remote(project.get().id) {
			task := start_project_task(&mentions.runtime, &project, .skill, Request{ kind: .open_local_buffer, project_id: project.get().id, text: path.clone() }, path, acpmention.LineRange{})
			project.drop()
			return task
		}
		if project_path := project_path_for_skill(&project, &source, &path) {
			task := start_project_task(&mentions.runtime, &project, .skill, Request{ kind: .open_buffer, project_id: project.get().id, path: project_path }, path, acpmention.LineRange{})
			project.drop()
			return task
		}
		project.drop()
	}
	mut machine := TaskMachine{ runtime: mentions.runtime.clone(), kind: .skill_local, text: path.clone() }
	machine.start(Request{ kind: .load_skill_file, text: path }) or { return failed_mention('Failed to read skill file ${machine.text}: ${err.msg()}') }
	return pending_mention(machine)
}
pub fn (mentions &MentionSet) confirm_mention_for_thread(id string) MentionTask {
	if mentions.thread_store.len == 0 { return failed_mention('Thread mentions are only supported for the native agent') }
	mut project := mentions.project.upgrade() or { return failed_mention('project not found') }
	defer { project.drop() }
	mut machine := TaskMachine{ runtime: mentions.runtime.clone(), project: [project.clone()], kind: .thread,
		text: id, retained: mentions.thread_store.clone() }
	machine.start(Request{ kind: .thread_connect, project_id: project.get().id, entity_id: mentions.thread_store[0].get().id }) or { return failed_mention(err.msg()) }
	return pending_mention(machine)
}
pub fn (mentions &MentionSet) confirm_mention_for_diagnostics(errors bool, warnings bool) MentionTask {
	mut project := mentions.project.upgrade() or { return failed_mention('project not found') }
	defer { project.drop() }
	return start_project_task(&mentions.runtime, &project, .diagnostics, Request{ kind: .diagnostics, project_id: project.get().id,
		include_errors: errors, include_warnings: warnings }, '', acpmention.LineRange{})
}
pub fn (mentions &MentionSet) confirm_mention_for_git_diff(base_ref string) MentionTask {
	mut project := mentions.project.upgrade() or { return failed_mention('project not found') }
	defer { project.drop() }
	repository_id := mentions.runtime.get().api.active_repository(project.get().id) or { return failed_mention('no active repository') }
	mut machine := TaskMachine{ runtime: mentions.runtime.clone(), project: [project.clone()], kind: .git_diff,
		retained: [own_entity(&mentions.runtime, repository_id, .repository)] }
	machine.start(Request{ kind: .git_diff, entity_id: repository_id, text: base_ref }) or { return failed_mention(err.msg()) }
	return pending_mention(machine)
}
