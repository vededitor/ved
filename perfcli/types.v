module perfcli

import sync.arc

pub const default_iter_count = u64(3)
pub const iter_count_mul = u64(4)
pub const suffix_normal = '__ZED_PERF_FN'
pub const suffix_metadata = '__ZED_PERF_MDATA'
pub const iteration_env_var = 'ZED_PERF_ITER'
pub const metadata_prefix = 'ZED_MDATA_'
pub const metadata_version = u32(0)
pub const weight_default = u8(50)
pub const noise_cutoff_ns = u64(250_000_000)
pub const runs_directory = '.perf-runs'

pub enum Importance { fluff iffy average important critical }
pub enum FailKind { triage profile version_mismatch bad_metadata skipped }

pub struct MetadataError {
pub:
	kind FailKind
}
fn (e MetadataError) msg() string { return e.kind.str() }
fn (e MetadataError) code() int { return int(e.kind) }

pub struct TestMdata implements Copy {
pub mut:
	version u32
	iterations ?u64
	importance Importance = .average
	weight u8 = weight_default
}

pub struct Timings implements Copy {
pub:
	mean_ns u64
	stddev_ns u64
}

pub struct TestPair implements Owned, IClone {
pub:
	test_name string
	metadata_name string
}

pub struct TestResult implements Owned, IClone {
pub:
	name string
	metadata ?TestMdata
	timings ?Timings
	failure ?FailKind
}

pub struct Output implements Owned, IClone {
pub mut:
	tests []TestResult
}

pub fn (mut output Output) success(name string, metadata TestMdata, iterations u64, timings Timings) {
	assert iterations > 0
	mut updated := metadata
	updated.iterations = iterations
	output.tests << TestResult{name:name,metadata:updated,timings:timings}
}
pub fn (mut output Output) failure(name string, metadata ?TestMdata, iterations ?u64, kind FailKind) {
	mut updated := metadata
	if value := metadata { mut updated_value := value; updated_value.iterations = iterations; updated = updated_value }
	output.tests << TestResult{name:name,metadata:updated,failure:kind}
}
pub fn (output &Output) is_empty() bool { return output.tests.len == 0 }
pub fn (mut output Output) merge(other Output, prefix &string) {
	for result in other.tests {
		output.tests << TestResult{name:'crates/${*prefix}::${result.name}',metadata:result.metadata,timings:result.timings,failure:result.failure}
	}
}

pub enum OutputMode { markdown json }
pub struct OutputKind['a] {
pub:
	mode OutputMode
	ident &'a string
}

pub struct ProcessSpec implements Owned, IClone {
pub:
	command string
	args []string
	env map[string]string
	null_stdin bool
	null_stdout bool
	null_stderr bool
}

pub struct ProcessOutput implements Owned, IClone {
pub:
	success bool
	wait_ok bool = true
	stdout string
	stderr string
	elapsed_ns u64
}

pub struct DirectoryEntry implements Owned, IClone {
pub:
	name string
	path string
	entry_ok bool = true
	metadata_ok bool = true
	utf8_name bool = true
	is_file bool = true
}

pub struct Host implements Owned {
pub:
	manifest_directory string
	run fn (&ProcessSpec) !ProcessOutput = missing_run
	read_dir fn (&string) ![]DirectoryEntry = missing_read_dir
	read_file fn (&string) !string = missing_read_file
	write_file fn (&string, &string) ! = missing_write_file
	create_dir_all fn (&string) ! = missing_create_dir
	decode_output fn (&string) !Output = missing_decode
	encode_output fn (&Output) !string = missing_encode
	render_output fn (&Output) !string = missing_render
	compare_output fn (&Output, &Output) !string = missing_compare
	stdout fn (&string) = standard_output
	stderr fn (&string) = standard_error
}

pub struct Profiler implements Owned {
	quiet arc.Atomic[bool]
}
pub fn new_profiler() Profiler { return Profiler{quiet:arc.new_atomic(false)} }
fn missing_run(_ &ProcessSpec) !ProcessOutput { return error('process host unavailable') }
fn missing_read_dir(_ &string) ![]DirectoryEntry { return error('directory host unavailable') }
fn missing_read_file(_ &string) !string { return error('read host unavailable') }
fn missing_write_file(_ &string, _ &string) ! { return error('write host unavailable') }
fn missing_create_dir(_ &string) ! { return error('directory create host unavailable') }
fn missing_decode(_ &string) !Output { return error('implementation::Output JSON decoder unavailable') }
fn missing_encode(_ &Output) !string { return error('implementation::Output JSON encoder unavailable') }
fn missing_render(_ &Output) !string { return error('implementation::Output Markdown renderer unavailable') }
fn missing_compare(_ &Output, _ &Output) !string { return error('implementation::Output comparison unavailable') }
fn standard_output(message &string) { println(*message) }
fn standard_error(message &string) { eprintln(*message) }
