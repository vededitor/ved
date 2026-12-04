// SPDX-License-Identifier: GPL-3.0-or-later
module predictioncli

import os

fn batch_kind(command &Command) BatchKind {
	return match command.kind {
		.qa { BatchKind.qa }
		.repair { BatchKind.repair }
		else { BatchKind.prediction }
	}
}

fn has_batch_sync(command &Command) bool {
	return command.kind in [.predict, .score, .qa, .repair] || (command.kind == .eval && !command.eval.context_only)
}

fn waits_for_batches(command &Command) bool {
	return match command.kind {
		.predict, .score { command.predict.wait }
		.eval { !command.eval.context_only && command.eval.predict.wait }
		.repair { command.imported.wait }
		else { false }
	}
}

fn with_jsonl_tmp_extension(path &string) string {
	base := os.file_name(*path)
	if dot := base.last_index('.') {
		if dot > 0 { return path[..path.len - base.len + dot] + '.jsonl.tmp' }
	}
	return *path + '.jsonl.tmp'
}

fn run_pipeline(host &Host, config &RunOwner, http &Object, app_state &Object) ! {
	data := config.data()
	examples := load_examples(host, http, &data.args, &data.output)!
	if has_batch_sync(&data.command) {
		host.effect(Request{ op: .sync_batches, batch_kind: batch_kind(&data.command), command: [data.command.clone()] })!
	}
	single := examples.len == 1
	if data.args.markdown {
		if data.output.len == 0 { panic('--markdown requires -o') }
		host.effect(Request{ op: .create_dir_all, path: data.output[0].clone() }) or { panic('Failed to create markdown output directory: ${err.msg()}') }
	}
	mut sender := []Object{}
	mut temporary_path := []string{}
	b := host.native_backend()
	if !data.args.markdown && data.output.len > 0 {
		write_path := if data.args.in_place {
			with_jsonl_tmp_extension(&data.output[0])
		} else {
			data.output[0].clone()
		}
		if data.args.in_place { temporary_path << write_path.clone() }
		mut file := host.open_file(&write_path, true, data.args.in_place, !data.args.in_place) or { panic('Failed to open output file: ${err.msg()}') }
		defer { file.drop() }
		mut channel := host.request(Request{ op: .new_channel })!
		if channel.objects.len != 2 {
			panic('predictioncli: channel adapter must return sender and receiver')
		}
		sender << channel.objects[0].clone()
		writer := TaskJob{
			kind:    .writer
			host:    host.clone()
			config:  config.clone()
			objects: [
				file.clone(),
				channel.objects[1].clone(),
			]
		}
		channel.drop()
		task := b.api.spawn(&b.resource, writer)!
		b.api.detach(&b.resource, task)
	}
	batches := if data.args.group_by_repo {
		b.api.group_examples(&b.resource, examples)
	} else {
		chunk_examples(examples, data.args.max_parallelism)
	}
	queue := new_queue(batches)
	mut tasks := []Object{}
	for _ in 0 .. data.args.max_parallelism {
		mut captures := [app_state.clone()]
		if sender.len > 0 { captures << sender[0].clone() }
		worker := TaskJob{ kind: .worker, host: host.clone(), config: config.clone(), queues: [queue.clone()], objects: captures, failfast_single: single }
		tasks << b.api.spawn(&b.resource, worker)!
	}
	for i in 0 .. tasks.len {
		task := tasks[i].clone()
		b.api.join(&b.resource, &task)!
	}
	host.effect(Request{ op: .progress_finalize })!
	write_path := if temporary_path.len > 0 {
		clone_strings(&temporary_path)
	} else {
		clone_strings(&data.output)
	}
	if has_batch_sync(&data.command) {
		host.effect(Request{ op: .sync_batches, batch_kind: batch_kind(&data.command), command: [data.command.clone()] })!
		if waits_for_batches(&data.command) {
			host.effect(Request{ op: .wait_batches, batch_kind: batch_kind(&data.command), command: [data.command.clone()] })!
			mut finished := queue.take_finished()
			b.api.reprocess(&b.resource, mut finished, &data.command)!
			rewrite_output(host, &finished, &write_path, data.args.markdown)!
			queue.restore_finished(finished)
		}
	}
	if data.command.kind == .eval {
		finished := queue.snapshot()
		filter := data.command.eval.context_source_filter(host)
		host.effect(Request{ op: .eval_report, examples: clone_examples(&finished), command: [data.command.clone()], limit: data.command.eval.related_context_limit * 3, context_filter: ContextFilter{ present: filter.present, sources: filter.sources.clone() } })!
		if data.command.eval.summary_json.len > 0 {
			host.effect(Request{ op: .eval_summary, path: data.command.eval.summary_json[0].clone(), examples: clone_examples(&finished), limit: data.command.eval.related_context_limit * 3, context_filter: ContextFilter{ present: filter.present, sources: filter.sources.clone() } })!
		}
	} else if data.command.kind == .repair {
		host.effect(Request{ op: .repair_report, examples: queue.snapshot(), decimal: data.command.imported.confidence_threshold })!
	}
	if temporary_path.len > 0 {
		if data.output.len == 0 { panic('in_place_temp_path requires output') }
		host.effect(Request{ op: .rename_file, path: temporary_path[0].clone(), other_path: data.output[0].clone() }) or { panic('Failed to rename temp file to final output: ${err.msg()}') }
	}
	host.effect(Request{ op: .quit })!
}

// The executable adapter supplies clap parsing and applies the returned process
// exit status. Fatal processing failures follow the source's panic path.
pub fn main_with_host(host &Host) int {
	b := host.native_backend()
	args := b.api.parse_args(&b.resource) or { panic(err.msg()) }
	return run_cli(host, args) or { panic('Fatal error: ${err.msg()}') }
}

pub fn run_cli(host &Host, args EpArgs) !int {
	if args.printenv {
		host.effect(Request{ op: .printenv })!
		return 0
	}
	output := args.output_path()
	if args.markdown && output.len == 0 {
		host.output(.stderr, '--markdown requires -o to specify the output directory')
		return 1
	}
	if args.commands.len == 0 {
		host.effect(Request{ op: .print_help })!
		return 0
	}
	command := args.commands[0].clone()
	match command.kind {
		.import_batch {
			mut client_reply := host.request(Request{ op: .new_batch_client, batch_provider: command.import_batch.provider, path: host.constants().cache_db.clone() }) or { panic('Failed to create batch client: ${err.msg()}') }
			defer { client_reply.drop() }
			mut client := client_reply.object()!
			defer { client.drop() }
			host.effect(Request{ op: .import_batch, batch_provider: command.import_batch.provider, objects: [client.clone()], strings: clone_strings(&command.import_batch.batch_ids) }) or {
				provider := if command.import_batch.provider == .anthropic {
					'Anthropic'
				} else {
					'OpenAI'
				}
				host.output(.stderr, 'Error importing ${provider} batches: ${err.msg()}')
				return 1
			}
			host.output(.stdout, 'Successfully imported ${command.import_batch.batch_ids.len} batch(es)')
			return 0
		}
		.clean {
			host.effect(Request{ op: .remove_dir_all, path: host.constants().data_dir.clone() }) or { panic(err.msg()) }
			return 0
		}
		.print_zeta_formats {
			formats := host.formats()
			for format in formats.all() { host.output(.stdout, formats.display(format).to_lower()) }
			return 0
		}
		.synthesize {
			mut directory := ''
			if args.output.len > 0 {
				directory = args.output[0].clone()
			} else {
				mut current := host.request(Request{ op: .current_dir }) or { panic(err.msg()) }
				directory = os.join_path(current.text(), 'crates/edit_prediction_cli/evals-generated')
				current.drop()
				mut exists := host.request(Request{ op: .path_exists, path: os.dir(directory) })!
				present := exists.flag
				exists.drop()
				if !present { panic('output dir is required') }
				host.effect(Request{ op: .create_dir, path: directory.clone() }) or {}
			}
			host.effect(Request{ op: .run_synthesize, path: directory, command: [command.clone()] }) or {
				host.output(.stderr, 'Error: ${err.msg()}')
				return 1
			}
			return 0
		}
		.split_commit, .truncate_patch, .split, .filter_languages {
			op := match command.kind {
				.split_commit { Operation.run_split_commit }
				.truncate_patch { Operation.run_truncate_patch }
				.split { Operation.run_split }
				else { Operation.run_filter_languages }
			}
			selected_output := if command.kind == .filter_languages {
				clone_strings(&args.output)
			} else {
				clone_strings(&output)
			}
			path := if selected_output.len > 0 { selected_output[0].clone() } else { '' }
			host.effect(Request{ op: op, command: [command.clone()], strings: clone_strings(&args.inputs), path: path, flag: selected_output.len > 0, failed: args.failed }) or {
				host.output(.stderr, err.msg())
				return 1
			}
			return 0
		}
		else {}
	}
	mut http_reply := host.request(Request{ op: .new_http })!
	defer { http_reply.drop() }
	mut http := http_reply.object()!
	defer { http.drop() }
	mut application_reply := host.request(Request{ op: .headless_application, objects: [http.clone()] })!
	defer { application_reply.drop() }
	mut application := application_reply.object()!
	defer { application.drop() }
	mut config := new_run(args, command, output)
	defer { config.drop() }
	job := TaskJob{
		kind:    .application
		host:    host.clone()
		config:  config.clone()
		objects: [
			application.clone(),
			http.clone(),
		]
	}
	b := host.native_backend()
	b.api.run_application(&b.resource, &application, job)!
	return 0
}
