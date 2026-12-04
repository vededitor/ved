// SPDX-License-Identifier: GPL-3.0-or-later
module predictioncli

// Only imported modules, platform IO, and executor primitives cross this adapter.
// Selection, ordering, clustering, reporting decisions, and task bodies stay in V.
pub enum Operation {
	log_info
	log_error
	stderr
	stdout
	printenv
	print_help
	remove_dir_all
	current_dir
	create_dir
	create_dir_all
	path_exists
	open_file
	read_lines
	write_line
	flush
	write_text
	rename_file
	new_http
	background_executor
	state_project
	try_prediction_store
	headless_application
	headless_init
	install_prediction_store
	quit
	progress_total
	progress_names
	progress_group
	progress_failed
	progress_finalize
	fetch_examples
	new_fx_hasher
	hash_spec
	finish_hash
	minhash_params
	new_minhasher
	new_minhash_index
	minhash_signature
	minhash_insert
	minhash_query
	minhash_similarity
	tokenize
	encode_example
	decode_example
	spec_filename
	spec_markdown
	repo_cursor_path
	new_batch_client
	import_batch
	run_synthesize
	run_split_commit
	run_truncate_patch
	run_split
	run_filter_languages
	sync_batches
	wait_batches
	eval_report
	eval_summary
	repair_report
	new_channel
	send_line
	receive_line
	shutdown_language_servers
	remove_project
}

pub struct Request implements Owned, Drop {
pub:
	op              Operation
	text            string
	path            string
	other_path      string
	strings         []string
	objects         []Object
	examples        []Example
	stamps          []InputStamp
	signature       []u32
	other_signature []u32
	command         []Command
	kind            InputKind
	failed          FailedHandling
	batch_provider  BatchProvider
	batch_kind      BatchKind
	limit           ?int
	offset          int
	number          int
	second_number   int
	value           u64
	decimal         f64
	create          bool
	write           bool
	truncate        bool
	append          bool
	flag            bool
	min_version     CaptureVersion = min_capture_version
	context_filter  ContextFilter
mut:
	released bool
}

pub struct Reply implements Owned, Drop {
pub mut:
	strings   []string
	objects   []Object
	examples  []Example
	lines     []ReadLine
	stamps    []InputStamp
	numbers   []int
	signature []u32
	number    int
	value     u64
	decimal   f64
	flag      bool
	params    MinhashParams
mut:
	released bool
}

pub enum ProcessOperation {
	load_project
	context_retrieval
	format_prompt
	prediction
	parse_output
	distill
	scoring
	context_coverage
	qa
	repair
}

pub enum BatchKind {
	prediction
	qa
	repair
}

pub struct ProcessOptions implements Owned {
pub:
	operation             ProcessOperation
	context_types         []string
	force                 bool
	evaluation            bool
	context_only          bool
	related_context_limit ?int
	context_filter        ContextFilter
}

pub struct HostApi {
pub:
	call            fn (&Resource, &Request) !Reply                = missing_call
	parse_args      fn (&Resource) !EpArgs                         = missing_parse_args
	parse_input     fn (&Resource, InputKind, &string) ?InputStamp = missing_parse_input
	read_files      fn (&Resource, &[]string) []Example            = missing_read_files
	sort_examples   fn (&Resource, mut []Example)                  = missing_sort_examples
	group_examples  fn (&Resource, []Example) []ExampleBatch       = missing_group_examples
	context_sources fn (&Resource, &[]string) []int                = missing_context_sources
	process_example fn (&Resource, mut Example, &Command, &Object, &Object, &ProcessOptions) ! = missing_process_example
	reprocess       fn (&Resource, mut []Example, &Command) ! = missing_reprocess
	spawn           fn (&Resource, TaskJob) !Object           = missing_spawn
	join            fn (&Resource, &Object) !                 = missing_join
	detach          fn (&Resource, Object)                    = missing_detach
	run_application fn (&Resource, &Object, TaskJob) !        = missing_run_application
}

fn missing_call(_ &Resource, request &Request) !Reply {
	return error('predictioncli: ${request.op} adapter is not installed')
}

fn missing_parse_args(_ &Resource) !EpArgs {
	return error('predictioncli: clap argument parser adapter is not installed')
}

fn missing_parse_input(_ &Resource, _ InputKind, _ &string) ?InputStamp {
	panic('predictioncli: pull_examples input parser adapter is not installed')
}

fn missing_read_files(_ &Resource, _ &[]string) []Example {
	panic('predictioncli: read_example_files adapter is not installed')
}

fn missing_sort_examples(_ &Resource, mut _ []Example) {
	panic('predictioncli: sort_examples_by_repo_and_rev adapter is not installed')
}

fn missing_group_examples(_ &Resource, _ []Example) []ExampleBatch {
	panic('predictioncli: group_examples_by_repo adapter is not installed')
}

fn missing_context_sources(_ &Resource, _ &[]string) []int {
	panic('predictioncli: context_source_filter_from_names adapter is not installed')
}

fn missing_process_example(_ &Resource, mut _ Example, _ &Command, _ &Object, _ &Object, _ &ProcessOptions) ! {
	return error('predictioncli: imported command implementation is not installed')
}

fn missing_reprocess(_ &Resource, mut _ []Example, _ &Command) ! {
	return error('predictioncli: reprocess_after_batch_wait adapter is not installed')
}

fn missing_spawn(_ &Resource, _ TaskJob) !Object {
	return error('predictioncli: executor spawn adapter is not installed')
}

fn missing_join(_ &Resource, _ &Object) ! {
	return error('predictioncli: executor join adapter is not installed')
}

fn missing_detach(_ &Resource, _ Object) {
	panic('predictioncli: executor detach adapter is not installed')
}

fn missing_run_application(_ &Resource, _ &Object, _ TaskJob) ! {
	return error('predictioncli: headless application run adapter is not installed')
}

fn (h &Host) open_file(path &string, create bool, truncate bool, append bool) !Object {
	mut reply := h.request(Request{ op: .open_file, path: path.clone(), create: create, write: true, truncate: truncate, append: append })!
	defer { reply.drop() }
	return reply.object()
}

fn (h &Host) write_line(file &Object, line &string) ! {
	h.effect(Request{ op: .write_line, objects: [file.clone()], text: line.clone() })!
}

fn (h &Host) flush(file &Object) ! { h.effect(Request{ op: .flush, objects: [file.clone()] })! }

fn (h &Host) encode(example &Example, pretty bool) !string {
	mut reply := h.request(Request{ op: .encode_example, examples: [example.clone()], flag: pretty })!
	defer { reply.drop() }
	return reply.text()
}

fn (h &Host) spec_text(spec &ExampleSpec, op Operation) !string {
	mut reply := h.request(Request{ op: op, examples: [Example{ spec: spec.clone() }] })!
	defer { reply.drop() }
	return reply.text()
}

fn (h &Host) output(op Operation, text string) {
	h.effect(Request{ op: op, text: text }) or { panic(err.msg()) }
}

fn (h &Host) progress_total(count int) {
	h.effect(Request{ op: .progress_total, number: count }) or { panic(err.msg()) }
}

fn (h &'a Host) native_backend['a]() &'a Backend { return h.owner.get() }
