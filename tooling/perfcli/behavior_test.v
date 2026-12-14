module perfcli

fn quiet_output(_ &string) {}
fn fake_render(output &Output) !string { return 'records=${output.tests.len}' }
fn fake_encode(output &Output) !string { return 'json-records=${output.tests.len}' }
fn fake_write(path &string, text &string) ! { assert path.ends_with('trial.gpui.json'); assert *text == 'json-records=4' }
fn fake_mkdir(path &string) ! { assert path.ends_with('.perf-runs') }
fn fake_process(spec &ProcessSpec) !ProcessOutput {
	if spec.args.len == 0 && spec.command == 'hyperfine' { return ProcessOutput{success:false} }
	if spec.args.len > 0 && spec.args[0] == '--list' {
		return ProcessOutput{success:true,stdout:'ordinary: test\nbad__ZED_PERF_FN: test\nbad__ZED_PERF_MDATA: test\nfluff__ZED_PERF_FN: test\nfluff__ZED_PERF_MDATA: test\ngood__ZED_PERF_FN: test\ngood__ZED_PERF_MDATA: test\nfailed__ZED_PERF_FN: test\nfailed__ZED_PERF_MDATA: test\n'}
	}
	if spec.args.len == 3 && spec.args[2] == '--nocapture' {
		if spec.args[0].starts_with('bad') { return ProcessOutput{success:true,stdout:'ZED_MDATA_version 2'} }
		if spec.args[0].starts_with('fluff') { return ProcessOutput{success:true,stdout:'ZED_MDATA_version 0\nZED_MDATA_importance fluff'} }
		return ProcessOutput{success:true,stdout:'ZED_MDATA_version 0\nZED_MDATA_importance critical\nZED_MDATA_iter_count 5'}
	}
	if spec.command == 'hyperfine' {
		assert spec.env[iteration_env_var] == '5'
		if spec.args.last().contains('failed') { return ProcessOutput{success:false} }
		return ProcessOutput{success:true,stdout:'a\nb\nc\n| `bin --exact name` | 120 ± 6 |\n'}
	}
	return error('unexpected process')
}
fn triage_process(spec &ProcessSpec) !ProcessOutput {
	assert spec.null_stdin && spec.null_stdout && spec.null_stderr
	assert spec.args == ['test','--exact']
	count := spec.env[iteration_env_var].u64()
	return ProcessOutput{success:true,elapsed_ns:100_000_000+count*30_000_000}
}
fn failing_process(_ &ProcessSpec) !ProcessOutput { return ProcessOutput{success:false} }
fn no_hyperfine(_ &ProcessSpec) !ProcessOutput { return error('not found') }
fn metadata_failure(stdout string, expected FailKind) {
	parse_metadata_stdout(&stdout) or { assert err is MetadataError; if err is MetadataError { assert err.kind == expected }; return }
	assert false
}

fn test_metadata_protocol_and_bounds() {
	text := 'ignored\nZED_MDATA_version 0 extra\nZED_MDATA_iter_count 7\nZED_MDATA_importance important\nZED_MDATA_weight 255'
	metadata := parse_metadata_stdout(&text) or { panic(err) }
	assert metadata.version == 0 && metadata.iterations == ?u64(7)
	assert metadata.importance == .important && metadata.weight == 255
	default_text := 'ZED_MDATA_version 0'
	defaults := parse_metadata_stdout(&default_text) or { panic(err) }
	assert defaults.iterations == none && defaults.importance == .average && defaults.weight == 50
	metadata_failure('ZED_MDATA_version 1',.version_mismatch)
	metadata_failure('ZED_MDATA_version nope',.bad_metadata)
	metadata_failure('ZED_MDATA_version 0\nZED_MDATA_iter_count 0',.bad_metadata)
	metadata_failure('ZED_MDATA_version 0\nZED_MDATA_weight 256',.bad_metadata)
	metadata_failure('ZED_MDATA_version 0\nZED_MDATA_importance unknown',.bad_metadata)
	metadata_failure('missing',.bad_metadata)
}

fn test_test_list_pairing_deduplication_and_filtering() {
	text := 'z__ZED_PERF_MDATA: test\nordinary: test\na__ZED_PERF_FN: test\nz__ZED_PERF_FN: test\na__ZED_PERF_MDATA: test\na__ZED_PERF_FN: test\nbench: benchmark\ninvalid too many fields\n'
	pairs := parse_test_list(&text)
	assert pairs.len == 2
	assert pairs[0].test_name == 'a__ZED_PERF_FN' && pairs[0].metadata_name == 'a__ZED_PERF_MDATA'
	assert pairs[1].test_name == 'z__ZED_PERF_FN'
}

fn test_triage_subtracts_warmup_and_handles_failure_overflow() {
	host := Host{run:triage_process}
	binary := 'bin'; name := 'test'
	assert triage_test(&binary,&name,noise_cutoff_ns,next_iterations,&host) or { 0 } == 12
	assert next_iterations(u64(0xffffffffffffffff)) == none
	failed := Host{run:failing_process}
	assert triage_test(&binary,&name,noise_cutoff_ns,next_iterations,&failed) == none
	not_found := Host{run:no_hyperfine}
	assert hyp_binary(&not_found) == none
}

fn test_hyperfine_units_and_full_cli_classification() {
	text := 'a\nb\nc\n| `bin --exact name` | 1.25 ± 0.125 |\n'
	timing := parse_hyperfine_markdown(&text)
	assert timing.mean_ns == 1_250_000 && timing.stddev_ns == 125_000
	profiler := new_profiler()
	host := Host{manifest_directory:'/repo/tooling/perf',run:fake_process,render_output:fake_render,encode_output:fake_encode,write_file:fake_write,create_dir_all:fake_mkdir,stdout:quiet_output,stderr:quiet_output}
	argv := ['perf','target/release-fast/deps/gpui-hash','--important','--quiet','--json=trial']
	output := profiler.run(&argv,&host) or { panic(err) }
	assert output.tests.len == 4
	assert output.tests[0].failure == ?FailKind(.version_mismatch)
	assert output.tests[1].failure == ?FailKind(.profile)
	assert output.tests[2].failure == ?FailKind(.skipped)
	assert output.tests[3].timings or { panic('timings') }.mean_ns == 120_000_000
	assert output.tests[3].metadata or { panic('metadata') }.iterations == ?u64(5)
	assert profiler.quiet.load()
}

fn comparison_entries(_ &string) ![]DirectoryEntry { return [DirectoryEntry{name:'new.gpui.json',path:'new'},DirectoryEntry{name:'old.gpui.json',path:'old'},DirectoryEntry{name:'ignored',path:'none',is_file:false},DirectoryEntry{name:'new.skip.json',path:'none',metadata_ok:false}] }
fn comparison_read(path &string) !string { return path.clone() }
fn comparison_decode(text &string) !Output { return Output{tests:[TestResult{name:text.clone()}]} }
fn comparison_render(new_output &Output, old_output &Output) !string { assert new_output.tests[0].name == 'crates/gpui::new'; assert old_output.tests[0].name == 'crates/gpui::old'; return 'comparison' }
fn test_comparison_file_filtering_and_prefixes() {
	host := Host{manifest_directory:'/repo/tooling/perf',read_dir:comparison_entries,read_file:comparison_read,decode_output:comparison_decode,compare_output:comparison_render,stdout:quiet_output}
	args := ['new','old']
	assert compare_profiles(&args,&host) or { panic(err) } == 'comparison'
}
