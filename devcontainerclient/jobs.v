// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainerclient

pub enum JobKind {
	templates
	features
	apply_template
}

enum ApplyStage {
	start
	environment
	read_existing
	apply
	open_path
	complete
}

pub struct Job implements Owned, Drop {
	host               Host
	modal              WeakModal
	kind               JobKind
	check_for_existing bool
mut:
	workspace         []Object
	entries           []TemplateEntry
	contexts          []DevContainerContext
	environment_tasks []EnvironmentTask
	registry_tasks    []RegistryTask
	operations        []NativeOperation
	tree_id           u64
	stage             ApplyStage
	complete          bool
	released          bool
}

fn new_registry_job(kind RegistryKind, modal WeakModal, host &Host) Job {
	return Job{ host: host.clone(), modal: modal, kind: if kind == .templates {
		JobKind.templates
	} else {
		JobKind.features
	} }
}

pub fn dispatch_apply_templates(entry TemplateEntry, workspace Object, check_for_existing bool, modal &Modal) ! {
	modal.host().spawn(Job{ host: modal.host().clone(), modal: modal.downgrade(), kind: .apply_template, check_for_existing: check_for_existing, workspace: [workspace], entries: [entry] })!
}

pub fn (mut job Job) poll() !bool {
	if job.complete { return true }
	if job.kind != .apply_template { return job.poll_registry() }
	return job.poll_apply()
}

fn (mut job Job) send(message Message) ! {
	modal := job.modal.upgrade() or {
		drop_owned(message)
		return
	}
	defer { drop_owned(modal) }
	modal.accept_message(message)!
}

fn (mut job Job) poll_registry() !bool {
	if job.registry_tasks.len == 0 {
		client := job.host.object(NativeRequest{ op: .http_client }) or {
			if err.code() == 9001 { return err }
			job.complete = true
			return true
		}
		if job.kind == .templates {
			job.registry_tasks << get_ghcr_templates(client, &job.host)
		} else {
			job.registry_tasks << get_ghcr_features(client, &job.host)
		}
	}
	if !job.registry_tasks[0].poll()! { return false }
	mut result := job.registry_tasks[0].take()!
	defer { drop_owned(result) }
	mut registry := job.registry_tasks.pop()
	registry.drop()
	if result.errors.len > 0 {
		if job.kind == .templates {
			job.send(Message{ kind: .error_retrieving_templates, errors: [result.errors.pop()] })!
		} else {
			job.host.log_error(&result.errors[0])
		}
	} else if job.kind == .templates {
		mut values := []DevContainerTemplate{}
		for result.templates.len > 0 { values << result.templates.pop() }
		values.reverse_in_place()
		job.send(Message{ kind: .templates_retrieved, templates: values })!
	} else {
		mut values := []DevContainerFeature{}
		for result.features.len > 0 { values << result.features.pop() }
		values.reverse_in_place()
		job.send(Message{ kind: .features_retrieved, features: values })!
	}
	job.complete = true
	return true
}

fn (mut job Job) poll_apply() !bool {
	for {
		match job.stage {
			.start {
				reply := job.host.request(NativeRequest{ op: .visible_worktrees, objects: [job.workspace[0].clone()] })!
				mut found := false
				for i in 0 .. reply.worktrees.len {
					if reply.worktrees[i].root_present && reply.worktrees[i].root_is_directory {
						job.tree_id = reply.worktrees[i].object.id()
						found = true
						break
					}
				}
				drop_owned(reply)
				if !found { return job.finish() }
				mut contexts := context_from_workspace(&job.workspace[0], &job.host)!
				if contexts.len == 0 {
					drop_owned(contexts)
					return job.finish()
				}
				job.contexts << contexts.pop()
				drop_owned(contexts)
				job.environment_tasks << job.contexts[0].environment(&job.host)
				job.stage = .environment
			}
			.environment {
				if !job.environment_tasks[0].poll()! { return false }
				mut environment := job.environment_tasks[0].take()!
				mut task := job.environment_tasks.pop()
				task.drop()
				if job.check_for_existing {
					values := environment.values.move()
					drop_owned(environment)
					job.operations << start_operation(&job.host, NativeRequest{ op: .read_default_configuration, contexts: [job.contexts[0].clone()], environment: values })!
					job.stage = .read_existing
				} else {
					drop_owned(environment)
					job.start_apply()!
				}
			}
			.read_existing {
				if !job.operations[0].poll()! { return false }
				reply := job.operations[0].take()!
				exists := reply.errors.len == 0
				drop_owned(reply)
				job.release_operation()
				if exists {
					job.send(Message{ kind: .need_confirm_write_dev_container, entries: [job.entries.pop()] })!
					return job.finish()
				}
				job.start_apply()!
			}
			.apply {
				if !job.operations[0].poll()! { return false }
				mut reply := job.operations[0].take()!
				job.release_operation()
				if reply.errors.len > 0 {
					detail := reply.errors.pop()
					drop_owned(reply)
					job.send(Message{ kind: .failed_to_write_template, write_errors: [DevContainerError{ kind: .template_apply_failed, detail: detail }] })!
					return job.finish()
				}
				contains_config := '.devcontainer/devcontainer.json' in reply.project_files
				drop_owned(reply)
				if contains_config {
					// The constant is a valid Unix RelPath. The native open adapter
					// receives the source's no-selection, activate=true arguments.
					operation := start_operation(&job.host, NativeRequest{ op: .open_path, objects: [job.workspace[0].clone()], tree_id: job.tree_id, path: '.devcontainer/devcontainer.json'.clone(), flag: true }) or {
						if err.code() == 9001 { return err }
						return job.finish()
					}
					job.operations << operation
					job.stage = .open_path
				} else {
					job.dismiss()!
					return job.finish()
				}
			}
			.open_path {
				if !job.operations[0].poll()! { return false }
				reply := job.operations[0].take()!
				if reply.errors.len > 0 { job.host.log_error(&reply.errors[0]) }
				drop_owned(reply)
				job.release_operation()
				job.dismiss()!
				return job.finish()
			}
			.complete { return true }
		}
	}
	return false
}

fn (mut job Job) start_apply() ! {
	mut reply := job.host.request(NativeRequest{ op: .worktree_for_id, objects: [job.workspace[0].clone()], tree_id: job.tree_id })!
	// The source unwraps this lookup after retaining the chosen tree ID.
	assert reply.objects.len == 1
	worktree := reply.objects.pop()
	drop_owned(reply)
	job.operations << start_operation(&job.host, NativeRequest{ op: .apply_template, objects: [worktree], entries: [job.entries[0].clone()], contexts: [job.contexts[0].clone()] })!
	job.stage = .apply
}

fn (mut job Job) release_operation() {
	mut operation := take_native_operation(mut job.operations)
	operation.drop()
}

fn (mut job Job) dismiss() ! {
	modal := job.modal.upgrade() or { return }
	defer { drop_owned(modal) }
	modal.dismiss()!
}

fn (mut job Job) finish() bool {
	job.stage = .complete
	job.complete = true
	return true
}

@[markused]
pub fn (mut job Job) drop() {
	if job.released { return }
	job.released = true
	for job.environment_tasks.len > 0 {
		mut task := job.environment_tasks.pop()
		task.drop()
	}
	for job.registry_tasks.len > 0 {
		mut task := job.registry_tasks.pop()
		task.drop()
	}
	for job.operations.len > 0 {
		mut task := take_native_operation(mut job.operations)
		task.drop()
	}
	for job.contexts.len > 0 {
		context := job.contexts.pop()
		drop_owned(context)
	}
	release_objects(mut job.workspace)
	release_template_entries(mut job.entries)
	unsafe {
		job.environment_tasks.free()
		job.registry_tasks.free()
		job.operations.free()
		job.contexts.free()
	}
	job.modal.drop()
	job.host.drop()
}
