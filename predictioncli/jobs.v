// SPDX-License-Identifier: GPL-3.0-or-later
module predictioncli

pub enum TaskKind {
	application
	pipeline
	worker
	writer
}

// An executor consumes this unique capture and retains it until completion or
// cancellation. The task body below, including worker loops, remains local.
pub struct TaskJob implements Owned, Drop {
pub:
	kind TaskKind
mut:
	host            Host
	config          RunOwner
	queues          []QueueOwner
	objects         []Object
	failfast_single bool
	started         bool
	released        bool
}

@[markused]
fn (mut job TaskJob) drop() {
	if job.released { return }
	job.released = true
	release_objects(mut job.objects)
	for job.queues.len > 0 {
		mut q := job.queues.pop()
		q.drop()
	}
	unsafe { job.queues.free() }
	job.config.drop()
	job.host.drop()
}

pub fn (mut job TaskJob) run() ! {
	if job.started || job.released {
		return error('predictioncli: task has already run or been cancelled')
	}
	job.started = true
	match job.kind {
		.application { job.run_application_body()! }
		.pipeline { run_pipeline(&job.host, &job.config, &job.objects[0], &job.objects[1])! }
		.worker { job.run_worker()! }
		.writer { job.run_writer()! }
	}
}

fn (mut job TaskJob) run_application_body() ! {
	mut initialized := job.host.request(Request{ op: .headless_init, objects: [job.objects[0].clone()] })!
	defer { initialized.drop() }
	mut app_state := initialized.object()!
	defer { app_state.drop() }
	job.host.effect(Request{ op: .install_prediction_store, objects: [app_state.clone()] })!
	child := TaskJob{
		kind:    .pipeline
		host:    job.host.clone()
		config:  job.config.clone()
		objects: [
			job.objects[1].clone(),
			app_state.clone(),
		]
	}
	b := job.host.native_backend()
	task := b.api.spawn(&b.resource, child)!
	b.api.detach(&b.resource, task)
}

fn (mut job TaskJob) run_writer() ! {
	for {
		mut received := job.host.request(Request{ op: .receive_line, objects: [job.objects[1].clone()] })!
		if !received.flag {
			received.drop()
			break
		}
		line := received.text()
		received.drop()
		job.host.write_line(&job.objects[0], &line) or { panic('Failed to write example: ${err.msg()}') }
		job.host.flush(&job.objects[0]) or { panic('Failed to flush output: ${err.msg()}') }
	}
}

fn process_options(host &Host, command &Command) ProcessOptions {
	match command.kind {
		.load_project { return ProcessOptions{ operation: .load_project } }
		.context {
			return ProcessOptions{ operation: .context_retrieval, context_types: command.context.context_types(), force: command.context.force }
		}
		.format_prompt { return ProcessOptions{ operation: .format_prompt } }
		.predict { return ProcessOptions{ operation: .prediction } }
		.parse_output { return ProcessOptions{ operation: .parse_output } }
		.distill { return ProcessOptions{ operation: .distill } }
		.score { return ProcessOptions{ operation: .scoring } }
		.eval {
			return ProcessOptions{
				operation:             if command.eval.context_only {
					.context_coverage
				} else {
					.scoring
				}
				evaluation:            !command.eval.context_only
				context_only:          command.eval.context_only
				related_context_limit: command.eval.related_context_limit * 3
				context_filter:        command.eval.context_source_filter(host)
			}
		}
		.qa { return ProcessOptions{ operation: .qa } }
		.repair { return ProcessOptions{ operation: .repair } }
		else { panic('unreachable command process operation') }
	}
}

fn (mut job TaskJob) run_worker() ! {
	data := job.config.data()
	b := job.host.native_backend()
	for {
		mut next := job.queues[0].next_batch()
		if next.len == 0 { break }
		mut batch := next.pop()
		for i in 0 .. batch.examples.len {
			mut group := job.host.request(Request{ op: .progress_group, text: batch.examples[i].spec.name.clone() })!
			mut progress := group.object()!
			defer { progress.drop() }
			group.drop()
			mut failed := false
			if data.command.kind != .read {
				if data.command.kind in [.clean, .synthesize, .split_commit, .split, .truncate_patch,
					.filter_languages, .import_batch, .print_zeta_formats] {
					panic('unreachable special command in worker')
				}
				options := process_options(&job.host, &data.command)
				b.api.process_example(&b.resource, mut batch.examples[i], &data.command, &job.objects[0], &progress, &options) or {
					message := err.msg()
					handle_error(&job.host, &message, &data.args, &data.command, &job.objects[0], job.failfast_single, &batch.examples[i])!
					failed = true
				}
			}
			if !failed || data.args.failed == .keep {
				if data.args.markdown {
					if data.output.len == 0 { panic('--markdown requires -o') }
					write_markdown(&job.host, &batch.examples[i], &data.output[0])!
				} else if job.objects.len > 1 {
					line := job.host.encode(&batch.examples[i], false)!
					job.host.effect(Request{ op: .send_line, objects: [job.objects[1].clone()], text: line }) or { panic('Failed to send to output writer: ${err.msg()}') }
				} else if data.args.output.len == 0 && data.command.kind != .eval {
					job.host.output(.stdout, job.host.encode(&batch.examples[i], false)!)
				}
			}
		}
		mut projects := []Object{}
		for i in 0 .. batch.examples.len {
			if batch.examples[i].state.len > 0 {
				mut project := job.host.request(Request{ op: .state_project, objects: [batch.examples[i].state[0].clone()] })!
				projects << project.object()!
				project.drop()
				break
			}
		}
		if projects.len > 0 {
			job.host.effect(Request{ op: .shutdown_language_servers, objects: [projects[0].clone()] })!
			mut store := job.host.request(Request{ op: .try_prediction_store })!
			if store.objects.len > 0 {
				job.host.effect(Request{
					op:      .remove_project
					objects: [
						projects[0].clone(),
						store.objects[0].clone(),
					]
				})!
			}
			store.drop()
		}
		release_objects(mut projects)
		for i in 0 .. batch.examples.len { release_objects(mut batch.examples[i].state) }
		job.queues[0].append_finished(&batch.examples)
	}
}
