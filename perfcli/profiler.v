module perfcli

import os
import strconv
import math

pub fn (kind &OutputKind['a]) log['a](output &Output, test_binary &string, profiler &Profiler, host &Host) ! {
	if kind.mode == .markdown {
		text := host.render_output(output)!
		host.stdout(&text)
		return
	}
	directory := os.join_path(host.manifest_directory.clone(), '..', '..', runs_directory)
	host.create_dir_all(&directory)!
	assert kind.ident.len > 0, 'FATAL: Empty filename specified!'
	file_name := os.file_name(test_binary.clone())
	dash := file_name.last_index('-') or { panic('test binary has no crate hash') }
	crate_name := file_name[..dash]
	file_path := os.join_path(directory, *kind.ident) + '.${crate_name}.json'
	encoded := host.encode_output(output)!
	host.write_file(&file_path, &encoded)!
	if !profiler.quiet.load() {
		message := 'JSON output written to ${file_path}'
		host.stderr(&message)
	}
}

pub fn parse_mdata(test_binary &string, metadata_function &string, host &Host) !TestMdata {
	spec := ProcessSpec{command:test_binary.clone(),args:[metadata_function.clone(),'--exact','--nocapture']}
	out := host.run(&spec) or { panic('FATAL: Could not run test binary ${*test_binary}: ${err}') }
	assert out.success
	return parse_metadata_stdout(&out.stdout)
}

pub fn parse_metadata_stdout(stdout &string) !TestMdata {
	mut version := ?u32(none)
	mut iterations := ?u64(none)
	mut importance := Importance.average
	mut weight := weight_default
	for line in stdout.split_into_lines() {
		if !line.starts_with(metadata_prefix) { continue }
		items := line[metadata_prefix.len..].fields()
		if items.len < 2 { return MetadataError{kind:.bad_metadata} }
		match items[0] {
			'version' {
				value := strconv.parse_uint(items[1],10,32) or { return MetadataError{kind:.bad_metadata} }
				if value > metadata_version { return MetadataError{kind:.version_mismatch} }
				version = u32(value)
			}
			'iter_count' {
				value := strconv.parse_uint(items[1],10,64) or { return MetadataError{kind:.bad_metadata} }
				if value == 0 { return MetadataError{kind:.bad_metadata} }
				iterations = value
			}
			'importance' {
				importance = match items[1] {
					'critical' { Importance.critical }
					'important' { Importance.important }
					'average' { Importance.average }
					'iffy' { Importance.iffy }
					'fluff' { Importance.fluff }
					else { return MetadataError{kind:.bad_metadata} }
				}
			}
			'weight' { weight = u8(strconv.parse_uint(items[1],10,8) or { return MetadataError{kind:.bad_metadata} }) }
			else { panic('unreachable metadata identifier') }
		}
	}
	return TestMdata{version:version or { return MetadataError{kind:.bad_metadata} },iterations:iterations,importance:importance,weight:weight}
}

pub fn get_tests(test_binary &string, profiler &Profiler, host &Host) []TestPair {
	spec := ProcessSpec{command:test_binary.clone(),args:['--list','--format=terse']}
	out := host.run(&spec) or { panic('FATAL: Could not run test binary ${*test_binary}: ${err}') }
	assert out.success, 'FATAL: Cannot do perf check - test binary ${*test_binary} returned an error'
	if !profiler.quiet.load() { message := 'Test binary ran successfully; starting profile...'; host.stderr(&message) }
	return parse_test_list(&out.stdout)
}

pub fn parse_test_list(stdout &string) []TestPair {
	mut names := []string{}
	for line in stdout.split_into_lines() {
		parts := line.fields()
		if parts.len != 2 || parts[1] != 'test' { continue }
		assert parts[0].len > 0
		name := parts[0][..parts[0].len-1]
		if name.ends_with(suffix_normal) || name.ends_with(suffix_metadata) { names << name }
	}
	names.sort()
	mut unique := []string{}
	for name in names { if unique.len == 0 || unique.last() != name { unique << name.clone() } }
	assert unique.len % 2 == 0, 'Malformed tests in test binary'
	mut pairs := []TestPair{}
	for i:=0;i<unique.len;i+=2 {
		if suffix_normal < suffix_metadata { pairs << TestPair{test_name:unique[i].clone(),metadata_name:unique[i+1].clone()} }
		else { pairs << TestPair{test_name:unique[i+1].clone(),metadata_name:unique[i].clone()} }
	}
	return pairs
}

pub fn spawn_and_iterate(test_binary &string, test_name &string, count u64, host &Host) ?u64 {
	assert count > 0
	spec := ProcessSpec{command:test_binary.clone(),args:[test_name.clone(),'--exact'],env:{iteration_env_var:count.str()},null_stdin:true,null_stdout:true,null_stderr:true}
	out := host.run(&spec) or { panic(err) }
	if out.wait_ok && out.success { return out.elapsed_ns }
	return none
}

pub fn triage_test(test_binary &string, test_name &string, threshold_ns u64, step fn(u64)?u64, host &Host) ?u64 {
	mut count := default_iter_count
	once := spawn_and_iterate(test_binary,test_name,1,host) or { return none }
	for {
		duration := spawn_and_iterate(test_binary,test_name,count,host) or { return none }
		adjusted := if duration > once { duration-once } else { u64(0) }
		if adjusted > threshold_ns { return count }
		next := step(count) or { return none }
		assert next > count, 'FATAL: step must be monotonically increasing'
		count = next
	}
	return none
}

pub fn hyp_binary(host &Host) ?string {
	for binary in ['hyperfine','~/.cargo/bin/hyperfine'] {
		spec := ProcessSpec{command:binary.clone()}
		_ := host.run(&spec) or { continue }
		return binary.clone()
	}
	return none
}

pub fn hyp_profile(test_binary &string, test_name &string, iterations u64, host &Host) ?Timings {
	assert iterations > 0
	binary := hyp_binary(host) or { panic("Couldn't find the Hyperfine binary on the system") }
	spec := ProcessSpec{command:binary,args:['--style','none','--warmup','1','--export-markdown','-','--time-unit','millisecond','${*test_binary} --exact ${*test_name}'],env:{iteration_env_var:iterations.str()}}
	output := host.run(&spec) or { panic(err) }
	if !output.success { return none }
	return parse_hyperfine_markdown(&output.stdout)
}

pub fn parse_hyperfine_markdown(output &string) Timings {
	lines := output.split_into_lines()
	assert lines.len >= 4
	parts := lines[3].fields()
	assert parts.len >= 8
	mean_ms := strconv.atof64(parts[5].clone()) or { panic(err) }
	stddev_ms := strconv.atof64(parts[7].clone()) or { panic(err) }
	assert !math.is_nan(mean_ms) && !math.is_inf(mean_ms,0) && mean_ms >= 0
	assert !math.is_nan(stddev_ms) && !math.is_inf(stddev_ms,0) && stddev_ms >= 0
	return Timings{mean_ns:u64(math.round(mean_ms*1_000_000.0)),stddev_ns:u64(math.round(stddev_ms*1_000_000.0))}
}
