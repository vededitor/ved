module perfcli

import os

pub fn compare_profiles(args &[]string, host &Host) !string {
	mut save_to := ?string(none)
	mut ident_index := 0
	if args.len > 0 && args[0].starts_with('--save') {
		assert args[0].starts_with('--save='), 'FATAL: save param formatted incorrectly'
		save_to = args[0][7..].clone()
		ident_index = 1
	}
	assert args.len > ident_index, 'FATAL: missing identifier for new run'
	assert args.len > ident_index+1, 'FATAL: missing identifier for old run'
	new_ident := args[ident_index].clone()
	old_ident := args[ident_index+1].clone()
	directory := os.join_path(host.manifest_directory.clone(),'..','..',runs_directory)
	mut output_new := Output{}
	mut output_old := Output{}
	entries := host.read_dir(&directory)!
	for entry in entries {
		if !entry.entry_ok || !entry.metadata_ok || !entry.is_file || !entry.utf8_name { continue }
		if entry.name.starts_with(old_ident) {
			read_into(mut output_old,&entry,host)!
		} else if entry.name.starts_with(new_ident) {
			read_into(mut output_new,&entry,host)!
		}
	}
	result := host.compare_output(&output_new,&output_old)!
	if filename := save_to { host.write_file(&filename,&result)! } else { host.stdout(&result) }
	return result
}

fn read_into(mut output Output, entry &DirectoryEntry, host &Host) ! {
	parts := entry.name.split('.')
	assert parts.len == 3 && parts[2] == 'json'
	text := host.read_file(&entry.path)!
	other := host.decode_output(&text)!
	output.merge(other,&parts[1])
}

pub fn next_iterations(count u64) ?u64 {
	if count > u64(0xffffffffffffffff)/iter_count_mul { return none }
	return count*iter_count_mul
}

// run translates the Rust main entry point while leaving argv ownership with
// the caller, as the original iteration over &args does.
pub fn (profiler &Profiler) run(args &[]string, host &Host) !Output {
	assert args.len > 1, "FATAL: No test binary or command; this shouldn't be manually invoked!"
	test_binary := args[1].clone()
	if test_binary == 'compare' {
		remaining := args[2..].clone()
		_ := compare_profiles(&remaining,host)!
		return Output{}
	}
	mut threshold := Importance.iffy
	mut mode := OutputMode.markdown
	mut json_ident := ''
	for index in 2..args.len {
		arg := args[index].clone()
		match arg {
			'--critical' { threshold = .critical }
			'--important' { threshold = .important }
			'--average' { threshold = .average }
			'--iffy' { threshold = .iffy }
			'--fluff' { threshold = .fluff }
			'--quiet' { profiler.quiet.store(true) }
			else {
				if arg.starts_with('--json') {
					assert arg.starts_with('--json='), 'FATAL: Invalid json parameter; pass --json=ident'
					mode = .json
					json_ident = arg[7..].clone()
				}
			}
		}
	}
	if !profiler.quiet.load() { message := 'Starting perf check'; host.stderr(&message) }
	mut output := Output{}
	pairs := get_tests(&test_binary,profiler,host)
	for index,pair in pairs {
		if !profiler.quiet.load() { message := '\rProfiling test ${index+1}/${pairs.len}'; host.stderr(&message) }
		pretty_name := pair.test_name.replace(suffix_normal,'')
		metadata := parse_mdata(&test_binary,&pair.metadata_name,host) or {
			kind := if err is MetadataError { err.kind } else { FailKind.bad_metadata }
			output.failure(pretty_name.clone(),none,none,kind)
			continue
		}
		if int(metadata.importance) < int(threshold) {
			output.failure(pretty_name.clone(),metadata,none,.skipped)
			continue
		}
		mut final_count := metadata.iterations
		if final_count == none {
			warning_name := pretty_name.clone()
			step := fn [host, warning_name] (count u64) ?u64 {
				return next_iterations(count) or {
					message := 'WARNING: Ran nearly usize::MAX iterations of test ${warning_name}; skipping'
					host.stderr(&message)
					return none
				}
			}
			final_count = triage_test(&test_binary,&pair.test_name,noise_cutoff_ns,step,host)
		}
		count := final_count or {
			output.failure(pretty_name.clone(),metadata,none,.triage)
			continue
		}
		if timings := hyp_profile(&test_binary,&pair.test_name,count,host) {
			output.success(pretty_name.clone(),metadata,count,timings)
		} else { output.failure(pretty_name.clone(),metadata,count,.profile) }
	}
	if !profiler.quiet.load() {
		message := if output.is_empty() { 'Nothing to do.' } else { '' }
		host.stderr(&message)
	}
	if output.is_empty() { return output }
	kind := OutputKind{mode:mode,ident:&json_ident}
	kind.log(&output,&test_binary,profiler,host)!
	return output
}
