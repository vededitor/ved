// SPDX-License-Identifier: GPL-3.0-or-later
module headlessproject

import sync.arc

pub struct ProtoTrust implements IClone {
pub:
	kind        int
	worktree_id u64
	path        string
}

pub struct Host {
pub:
	api             Api
	home            string
	settings_path   string
	extensions_path string
	temp_path       string
	windows         bool
}

// These are typed boundaries for missing GPUI entities, project stores,
// filesystem/OS services, RPC, and executor primitives. A method that creates a
// service or task owns the passed captures until its returned owner is released.
// Blocking methods represent awaiting that external service's future; every
// source-local branch, stream loop, batch threshold and message is implemented V.
pub interface Api {
	initialize(kind InitKind, dependencies []Entity, weak_dependencies []WeakEntity) !
	create(kind ServiceKind, dependencies []Entity, weak_dependencies []WeakEntity, options &CreateOptions) !Entity
	share(resource &Entity, session &Entity, project_id u64) !
	track_worktree_trust(worktree &Entity, session &Entity, project_id u64)
	subscribe_lsp(store &Entity, project arc.Weak[ProjectState])
	subscribe_buffer_store(store &Entity, project arc.Weak[ProjectState])
	subscribe_buffer(buffer &Entity, project arc.Weak[ProjectState])
	subscribe_entity(session &Entity, entity &Entity, project_id u64)
	subscribe_project(session &Entity, project arc.Weak[ProjectState], project_id u64)
	register_handler(session &Entity, registration Registration)
	batch_queue(capacity int) QueueOwner
	spawn(job Job) TaskLease
	detach(job Job)
	await_completion(receiver &CompletionReceiver) !
	send(session &Entity, message &Message) !
	request(session &Entity, message &Message) !Reply
	serialize_operation(operation string) string
	canonicalize(fs &Entity, path &string) !string
	read_dir(fs &Entity, path &string) ![]string
	is_dir(fs &Entity, path &string) bool
	metadata(fs &Entity, path &string) !OptionalMetadata
	valid_utf8(path &string) bool
	// Native std::path operations preserve the host platform's roots, drive
	// prefixes, separators, and final-component semantics without normalization.
	join_path(parent &string, child &string) string
	path_parent(path &string) ?string
	path_name(path &string) ?string
	parse_relative_path(path &string) !string
	worktree_next_id(store &Entity) u64
	create_worktree(fs &Entity, path string, visible bool, next_entry_owner arc.Arc[EntryCounter], worktree_id u64) !Entity
	worktree_info(worktree &Entity) WorktreeInfo
	add_worktree(store &Entity, worktree &Entity)
	remove_worktree(store &Entity, id u64)
	find_worktree(store &Entity, id u64) ?Entity
	load_binary(worktree &Entity, path string) !LoadedFile
	guess_image_format(content &[]u8) ?string
	open_buffer(store &Entity, worktree_id u64, path string) !Entity
	new_buffer(store &Entity, untitled bool) !Entity
	buffer_info(buffer &Entity) BufferInfo
	buffer_shared(store &Entity, buffer_id u64) bool
	transfer_buffer(store Entity, buffer Entity, peer PeerId) TaskLease
	find_or_create_worktree(store &Entity, path &string, visible bool) !WorktreePath
	edit_buffer(buffer &Entity, start int, end int, text string)
	initial_settings_content() string
	trusted_worktrees_available() bool
	decode_trust(value &ProtoTrust) ?PathTrust
	trust_worktrees(store &Entity, paths []PathTrust)
	restrict_worktrees(store WeakEntity, paths []PathTrust)
	log_store_available() bool
	add_language_server(lsp WeakEntity, id u64, name ?string, worktree_id ?u64)
	remove_language_server(lsp WeakEntity, id u64)
	toggle_logs(lsp WeakEntity, server_id u64, peer PeerId, kind LogKind, enabled bool)
	parse_search_query(encoded string) !SearchQuery
	search(fs Entity, buffer_store Entity, worktree_store Entity, query SearchQuery, limit int) !SearchOwner
	register_search(buffer_store &Entity, peer PeerId, handle u64, task TaskLease)
	cancel_search(buffer_store &Entity, peer PeerId, handle u64) !
	bind_loopback() !PortOwner
	uuid() string
	save(fs &Entity, path &string, contents &string, unix_line_endings bool) !
	current_dir() ?string
	environment(name string) ?string
	join_environment_paths(paths &[]string) ?string
	spawn_process(command &KernelCommand) !ChildOwner
	is_file(path &string) bool
	shutdown()
	quit()
	processes(include_tasks bool, refresh_commands bool) []ProcessInfo
	profile_timings(foreground_only bool, completed_only bool) []ProfileThread
	collect_profile_unseen(collector &Entity, timings []ProfileThread) []ProfileThread
	now_nanos() u64
	decode_shell(encoded &Shell) !Shell
	directory_environment(environment &Entity, shell &Shell, directory string) !map[string]string
	terminal_shell(worktree_id ?u64, path string) Shell
	log(level string, message string)
}

pub enum JobKind {
	search_sender
	search
	request
	show_document
	prompt
	add_worktree
	transfer_buffer
	shutdown
}

pub struct Job implements Drop {
pub:
	kind       JobKind
	limit      int
	peer_id    PeerId
	handle     u64
	project_id u64
pub mut:
	message    Message
	query      SearchQuery
	hosts      []arc.Arc[Host]
	projects   []HeadlessProject
	entities   []Entity
	queues     []arc.Arc[QueueOwner]
	responders []arc.Arc[ResponseOwner]
	tasks      []TaskLease
	released   bool
}

@[markused]
pub fn (mut job Job) drop() {
	if job.released { return }
	job.released = true
	job.message = Message{}
	job.query = SearchQuery{}
	for mut task in job.tasks { task.drop() }
	job.tasks = []TaskLease{}
	for mut responder in job.responders { responder.drop() }
	job.responders = []arc.Arc[ResponseOwner]{}
	for mut queue in job.queues { queue.drop() }
	job.queues = []arc.Arc[QueueOwner]{}
	for mut resource in job.entities { resource.drop() }
	job.entities = []Entity{}
	for mut project in job.projects { project.drop() }
	job.projects = []HeadlessProject{}
	for mut host in job.hosts { host.drop() }
	job.hosts = []arc.Arc[Host]{}
}

pub fn (registration &Registration) upgrade() ?HeadlessProject {
	if registration.projects.len == 0 { return none }
	state := registration.projects[0].upgrade() or { return none }
	return HeadlessProject{ state: state }
}

pub fn (input Job) run() ! {
	mut job := input
	defer { job.drop() }
	api := &job.hosts[0].get().api
	match job.kind {
		.search_sender { run_search_sender(&job)! }
		.search { run_search(&job)! }
		.request { api.request(&job.entities[0], &job.message)! }
		.show_document {
			mut success := true
			api.request(&job.entities[0], &job.message) or { success = false }
			job.responders[0].get().documents[0].respond(success)
		}
		.prompt {
			reply := api.request(&job.entities[0], &job.message)!
			if response := reply.action_response {
				job.responders[0].get().prompts[0].respond(int(response))!
			}
		}
		.add_worktree { api.add_worktree(&job.entities[0], &job.entities[1]) }
		.transfer_buffer {
			for index in 0 .. job.tasks.len { job.tasks[index].wait()! }
		}
		.shutdown {
			api.shutdown()
			api.quit()
		}
	}
}
