// SPDX-License-Identifier: GPL-3.0-or-later
module predictioncli

import math

struct InputGroup implements Owned {
	kind InputKind
mut:
	stamps []InputStamp
}

fn (g &InputGroup) input_kind() InputKind { return g.kind }

fn compare_stamps(a &InputStamp, b &InputStamp, kind InputKind) int {
	if kind == .rejected && a.explicit != b.explicit { return if a.explicit { 1 } else { -1 } }
	if a.timestamp < b.timestamp { return -1 }
	if a.timestamp > b.timestamp { return 1 }
	if kind == .rated {
		av := a.rating or { -1 }
		bv := b.rating or { -1 }
		if av < bv { return -1 }
		if av > bv { return 1 }
	}
	return 0
}

fn sort_stamps(mut values []InputStamp, kind InputKind) {
	if kind == .rejected {
		values.sort_with_compare(fn (a &InputStamp, b &InputStamp) int {
			return compare_stamps(a, b, .rejected)
		})
	} else if kind == .rated {
		values.sort_with_compare(fn (a &InputStamp, b &InputStamp) int {
			return compare_stamps(a, b, .rated)
		})
	} else {
		values.sort_with_compare(fn (a &InputStamp, b &InputStamp) int {
			return compare_stamps(a, b, .captured)
		})
	}
}

fn clone_stamps(values &[]InputStamp) []InputStamp {
	mut result := []InputStamp{}
	for i in 0 .. values.len { result << values[i].clone() }
	return result
}

pub fn load_examples(host &Host, http &Object, args &EpArgs, output_path &[]string) ![]Example {
	b := host.native_backend()
	mut executor_reply := host.request(Request{ op: .background_executor })!
	defer { executor_reply.drop() }
	mut executor := executor_reply.object()!
	defer { executor.drop() }
	mut groups := [InputGroup{ kind: .captured }, InputGroup{ kind: .rejected },
		InputGroup{ kind: .accepted }, InputGroup{ kind: .requested }, InputGroup{ kind: .settled },
		InputGroup{ kind: .rated }]
	mut files := []string{}
	for i in 0 .. args.inputs.len {
		mut recognized := false
		for g in 0 .. groups.len {
			if stamp := b.api.parse_input(&b.resource, groups[g].input_kind(), &args.inputs[i]) {
				groups[g].stamps << stamp
				recognized = true
				break
			}
		}
		if !recognized { files << args.inputs[i].clone() }
	}
	mut examples := b.api.read_files(&b.resource, &files)
	file_count := examples.len
	mut remaining_offset := 0
	if offset := args.offset {
		if offset >= file_count { remaining_offset = offset - file_count }
		for _ in 0 .. math.min(offset, file_count) {
			item := examples.pop_left()
			drop_owned(item)
		}
	}
	host.progress_total(examples.len)
	mut remaining_limit := ?int(none)
	if limit := args.limit { remaining_limit = math.max(0, limit - examples.len) }
	skip_remote := if limit := remaining_limit { limit == 0 } else { false }
	if skip_remote {
		host.output(.log_info, 'skipping Snowflake inputs because --limit is already satisfied by example files')
	} else {
		// These independent fetches deliberately receive the same remaining limit/offset.
		for g in [1, 2, 3, 0, 4, 5] {
			if groups[g].stamps.len == 0 { continue }
			sort_stamps(mut groups[g].stamps, groups[g].input_kind())
			mut fetched := host.request(Request{
				op:      .fetch_examples
				kind:    groups[g].input_kind()
				stamps:  clone_stamps(&groups[g].stamps)
				limit:   remaining_limit
				offset:  remaining_offset
				objects: [
					http.clone(),
					executor.clone(),
				]
			})!
			for e in 0 .. fetched.examples.len { examples << fetched.examples[e].clone() }
			fetched.drop()
		}
	}
	b.api.sort_examples(&b.resource, mut examples)
	mut filtered := []Example{}
	for examples.len > 0 {
		example := examples.pop_left()
		if args.name.len > 0 && !example.spec.name.contains(args.name[0]) { continue }
		if args.repo.len > 0 && !example.spec.repository_url.contains(args.repo[0]) { continue }
		filtered << example
	}
	if !args.in_place && output_path.len > 0 && args.commands.len > 0 {
		path := output_path[0].clone()
		filtered = resume_from_output(host, &path, &filtered, &args.commands[0])
	}
	if max_duplicates := args.max_duplicates {
		filtered = deduplicate_examples(host, &filtered, max_duplicates)
	}
	mut limited := []Example{}
	limit_count := if limit := args.limit { math.min(limit, filtered.len) } else { filtered.len }
	for i in 0 .. limit_count { limited << filtered[i].clone() }

	host.progress_total(limited.len)
	mut names := []string{}
	for i in 0 .. limited.len { names << limited[i].spec.name.clone() }
	host.effect(Request{ op: .progress_names, strings: names })!
	return limited
}

pub fn spec_hash(host &Host, spec &ExampleSpec) u64 {
	mut reply := host.request(Request{ op: .new_fx_hasher }) or { panic(err.msg()) }
	defer { reply.drop() }
	mut hasher := reply.object() or { panic(err.msg()) }
	defer { hasher.drop() }
	host.effect(Request{ op: .hash_spec, objects: [hasher.clone()], examples: [Example{ spec: spec.clone() }] }) or { panic(err.msg()) }
	mut result := host.request(Request{ op: .finish_hash, objects: [hasher.clone()] }) or { panic(err.msg()) }
	defer { result.drop() }
	return result.value
}

pub fn chunk_examples(examples []Example, max_parallelism int) []ExampleBatch {
	if examples.len == 0 || max_parallelism == 0 { return []ExampleBatch{} }
	chunk_size := (examples.len + max_parallelism - 1) / max_parallelism
	mut result := []ExampleBatch{}
	for start := 0; start < examples.len; start += chunk_size {
		mut chunk := []Example{}
		for i in start .. math.min(start + chunk_size, examples.len) {
			chunk << examples[i].clone()
		}
		result << ExampleBatch{ examples: chunk }
	}
	return result
}

fn completed_output(example &Example, command &Command) bool {
	match command.kind {
		.qa {
			return example.qa.len > 0 && example.qa[0].present && example.qa[0].confidence != none
		}
		.repair {
			for i in 0 .. example.predictions.len {
				if example.predictions[i].provider.kind == .repair && example.predictions[i].actual_patch.len > 0 {
					return true
				}
			}
			return false
		}
		else { return true }
	}
}

pub fn resume_from_output(host &Host, path &string, input &[]Example, command &Command) []Example {
	mut opened := host.request(Request{ op: .open_file, path: path.clone() }) or { return clone_examples(input) }
	defer { opened.drop() }
	mut file := opened.object() or { panic(err.msg()) }
	defer { file.drop() }
	mut hashes := map[u64]bool{}
	for i in 0 .. input.len { hashes[spec_hash(host, &input[i].spec)] = true }
	mut lines := host.request(Request{ op: .read_lines, objects: [file.clone()] }) or { panic(err.msg()) }
	defer { lines.drop() }
	mut kept_lines := []string{}
	mut kept_hashes := map[u64]bool{}
	for i in 0 .. lines.lines.len {
		if lines.lines[i].failed { continue }
		mut decoded := host.request(Request{ op: .decode_example, text: lines.lines[i].text.clone() }) or { continue }
		if decoded.examples.len > 0 {
			hash := spec_hash(host, &decoded.examples[0].spec)
			if hash in hashes && hash !in kept_hashes && completed_output(&decoded.examples[0], command) {
				kept_hashes[hash] = true
				kept_lines << lines.lines[i].text.clone()
			}
		}
		decoded.drop()
	}
	host.output(.stderr, 'Resuming: ${kept_hashes.len}/${input.len} examples already processed')
	mut writer := host.open_file(path, false, true, false) or { panic('Failed to open output file for rewriting: ${err.msg()}') }
	defer { writer.drop() }
	for i in 0 .. kept_lines.len {
		line := kept_lines[i].clone()
		host.write_line(&writer, &line) or { panic('Failed to write to output file: ${err.msg()}') }
	}
	host.flush(&writer) or { panic('Failed to flush output file: ${err.msg()}') }
	mut retained := []Example{}
	for i in 0 .. input.len {
		if spec_hash(host, &input[i].spec) !in kept_hashes { retained << input[i].clone() }
	}
	return retained
}
