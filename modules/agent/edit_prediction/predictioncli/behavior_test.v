module predictioncli

struct TestEvent implements Owned {
	op         Operation
	text       string
	path       string
	other_path string
	names      []string
	kind       InputKind
	number     int
	offset     int
	limit      int
	create     bool
	truncate   bool
	append     bool
	flag       bool
}

struct TestJob implements Owned {
	id u64
mut:
	jobs     []TaskJob
	detached bool
}

struct Fixture {
mut:
	live           [8192]int
	kinds          [8192]ObjectKind
	allocations    int
	releases       int
	next           int
	events         []TestEvent
	files          []Example
	lines          []ReadLine
	jobs           []TestJob
	channel        []string
	hashes         map[u64]u64
	missing_output bool
	candidates     bool
	inserted       int
	processed      int
	fail_name      string
	fail_import    bool
	reprocessed    int
	sorting        int
	grouping       int
	parsed         int
}

__global (
	pf_fixture Fixture
)

fn pf_release(context voidptr, id u64) {
	assert pf_fixture.live[int(id)] == 1
	pf_fixture.live[int(id)] = 0
	pf_fixture.releases++
	unsafe { free(context) }
}

fn pf_task_release(context voidptr, id u64) {
	for i in 0 .. pf_fixture.jobs.len {
		if pf_fixture.jobs[i].id != id || pf_fixture.jobs[i].detached { continue }
		for pf_fixture.jobs[i].jobs.len > 0 {
			mut job := pf_fixture.jobs[i].jobs.pop()
			job.drop()
		}
	}
	pf_release(context, id)
}

fn pf_resource() Resource {
	pf_fixture.next++
	id := u64(pf_fixture.next)
	pf_fixture.live[int(id)] = 1
	pf_fixture.allocations++
	return Resource{ id: id, context: unsafe { malloc(1) }, release: pf_release }
}

fn pf_object(kind ObjectKind) Object {
	resource := pf_resource()
	pf_fixture.kinds[int(resource.id)] = kind
	return new_object(resource, kind)
}

fn pf_reset() {
	assert pf_fixture.allocations == pf_fixture.releases
	pf_fixture.live = [8192]int{}
	pf_fixture.allocations = 0
	pf_fixture.releases = 0
	pf_fixture.next = 0
	pf_fixture.events = []TestEvent{}
	pf_fixture.files = []Example{}
	pf_fixture.lines = []ReadLine{}
	pf_fixture.jobs = []TestJob{}
	pf_fixture.channel = []string{}
	pf_fixture.hashes = map[u64]u64{}
	pf_fixture.missing_output = false
	pf_fixture.candidates = false
	pf_fixture.inserted = 0
	pf_fixture.processed = 0
	pf_fixture.fail_name = ''
	pf_fixture.fail_import = false
	pf_fixture.reprocessed = 0
	pf_fixture.sorting = 0
	pf_fixture.grouping = 0
	pf_fixture.parsed = 0
}

fn pf_finish() {
	if pf_fixture.allocations != pf_fixture.releases {
		for id in 1 .. pf_fixture.next + 1 {
			if pf_fixture.live[id] != 0 {
				eprintln('retained native resource ${id}: ${pf_fixture.kinds[id]}')
			}
		}
	}
	for i in 0 .. pf_fixture.jobs.len {
		assert pf_fixture.jobs[i].jobs.len == 0
	}
	assert pf_fixture.allocations == pf_fixture.releases
}

fn pf_format_default() ZetaFormat { return ZetaFormat{ id: 1 } }

fn pf_format_parse(s &string) !ZetaFormat {
	if s.to_lower() in ['ordered', 'v0113_ordered'] { return ZetaFormat{ id: 1 } }
	if s.to_lower() == 'other' { return ZetaFormat{ id: 2 } }
	return error('invalid fixture format')
}

fn pf_format_display(f ZetaFormat) string { return if f.id == 1 { 'ordered' } else { 'other' } }

fn pf_format_debug(f ZetaFormat) string { return if f.id == 1 { 'V0113_Ordered' } else { 'Other' } }

fn pf_format_options() string { return 'ordered, other' }

fn pf_format_all() []ZetaFormat { return [ZetaFormat{ id: 1 }, ZetaFormat{ id: 2 }] }

fn pf_host() Host {
	return new_host(pf_resource(), HostApi{ call: pf_call, parse_args: pf_args, parse_input: pf_input, read_files: pf_files, sort_examples: pf_sort, group_examples: pf_group, context_sources: pf_sources, process_example: pf_process, reprocess: pf_reprocess, spawn: pf_spawn, join: pf_join, detach: pf_detach, run_application: pf_application }, FormatApi{ default_format: pf_format_default, parse: pf_format_parse, display: pf_format_display, debug: pf_format_debug, options: pf_format_options, all: pf_format_all }, Constants{ data_dir: '/data'.to_owned(), cache_db: '/cache'.to_owned(), run_dir: '/run'.to_owned(), failed_examples_dir: '/failed'.to_owned(), eval_related_context_limit: 10, teacher_related_files_budget: 20 })
}

fn pf_example(name string, position string) Example {
	return Example{ spec: ExampleSpec{ name: name, repository_url: 'repo'.to_owned(), revision: 'revision'.to_owned(), cursor_position: position, cursor_path: 'source.v'.to_owned() } }
}

fn pf_args(_ &Resource) !EpArgs {
	pf_fixture.parsed++
	return EpArgs{ printenv: true }
}

fn pf_input(_ &Resource, kind InputKind, text &string) ?InputStamp {
	prefix := kind.str() + ':'
	if !text.starts_with(prefix) { return none }
	value := text[prefix.len..].clone()
	return InputStamp{
		timestamp: value
		explicit:  kind == .rejected
		rating:    if kind == .rated {
			?int(2)
		} else {
			?int(none)
		}
	}
}

fn pf_files(_ &Resource, _ &[]string) []Example { return clone_examples(&pf_fixture.files) }

fn pf_sort(_ &Resource, mut examples []Example) {
	pf_fixture.sorting++
	examples.sort_with_compare(fn (a &Example, b &Example) int {
		if a.spec.name < b.spec.name { return -1 }
		if a.spec.name > b.spec.name { return 1 }
		return 0
	})
}

fn pf_group(_ &Resource, examples []Example) []ExampleBatch {
	pf_fixture.grouping++
	return [ExampleBatch{ examples: examples }]
}

fn pf_sources(_ &Resource, types &[]string) []int { return []int{len: types.len, init: 7} }

fn pf_hash(s &string) u64 {
	mut h := u64(0)
	for byte in s.bytes() { h = h * 31 + u64(byte) }
	return h
}

fn pf_call(_ &Resource, request &Request) !Reply {
	mut names := []string{}
	for i in 0 .. request.stamps.len { names << request.stamps[i].timestamp.clone() }
	pf_fixture.events << TestEvent{ op: request.op, text: request.text.clone(), path: request.path.clone(), other_path: request.other_path.clone(), names: names, kind: request.kind, number: request.number, offset: request.offset, limit: request.limit or { -1 }, create: request.create, truncate: request.truncate, append: request.append, flag: request.flag }
	match request.op {
		.background_executor { return Reply{ objects: [pf_object(.background_executor)] } }
		.state_project { return Reply{ objects: [request.objects[0].clone()] } }
		.try_prediction_store { return Reply{ objects: [pf_object(.prediction_store)] } }
		.new_http { return Reply{ objects: [pf_object(.http_client)] } }
		.headless_application { return Reply{ objects: [pf_object(.application)] } }
		.headless_init { return Reply{ objects: [pf_object(.app_state)] } }
		.new_batch_client { return Reply{ objects: [pf_object(.provider_client)] } }
		.import_batch {
			if pf_fixture.fail_import { return error('batch fixture failure') }
		}
		.progress_group { return Reply{ objects: [pf_object(.progress)] } }
		.open_file {
			if !request.write && pf_fixture.missing_output { return error('not found') }
			return Reply{ objects: [pf_object(.file)] }
		}
		.read_lines {
			mut lines := []ReadLine{}
			for i in 0 .. pf_fixture.lines.len {
				lines << ReadLine{ text: pf_fixture.lines[i].text.clone(), failed: pf_fixture.lines[i].failed }
			}
			return Reply{ lines: lines }
		}
		.encode_example { return Reply{ strings: [request.examples[0].spec.name.clone()] } }
		.decode_example {
			if request.text == 'invalid' { return error('invalid example') }
			parts := request.text.split('|')
			mut predictions := []Prediction{}
			mut qa := []QaEntry{}
			if parts.len > 1 && parts[1] == 'qa' { qa << QaEntry{ present: true, confidence: 0.7 } }
			if parts.len > 1 && parts[1] == 'repair' {
				predictions << Prediction{ provider: PredictionProvider{ kind: .repair }, actual_patch: [''.to_owned()] }
			}
			return Reply{ examples: [Example{ spec: ExampleSpec{ name: parts[0].clone(), cursor_position: parts[0].clone() }, predictions: predictions, qa: qa }] }
		}
		.spec_filename { return Reply{ strings: [request.examples[0].spec.name.clone()] } }
		.spec_markdown { return Reply{ strings: ['# ' + request.examples[0].spec.name] } }
		.repo_cursor_path { return error('no fixture checkout') }
		.fetch_examples {
			return Reply{ examples: [pf_example(request.kind.str(), request.kind.str())] }
		}
		.new_fx_hasher, .new_minhasher { return Reply{ objects: [pf_object(.hasher)] } }
		.hash_spec {
			pf_fixture.hashes[request.objects[0].resource().id] = pf_hash(&request.examples[0].spec.name)
		}
		.finish_hash { return Reply{ value: pf_fixture.hashes[request.objects[0].resource().id] } }
		.minhash_params { return Reply{ params: MinhashParams{ bands: 1, width: 4 } } }
		.new_minhash_index { return Reply{ objects: [pf_object(.minhash_index)] } }
		.minhash_signature {
			joined := join_text(&request.strings, '|')
			return Reply{ signature: [u32(pf_hash(&joined)), 2, 3, 4] }
		}
		.minhash_insert { pf_fixture.inserted++ }
		.minhash_query {
			mut values := []int{}
			if pf_fixture.candidates {
				for i in 0 .. pf_fixture.inserted { values << i }
			}
			return Reply{ numbers: values }
		}
		.minhash_similarity {
			mut equal := 0
			for i in 0 .. request.signature.len {
				if request.signature[i] == request.other_signature[i] { equal++ }
			}
			return Reply{ decimal: f64(equal) / f64(request.signature.len) }
		}
		.current_dir { return Reply{ strings: ['/checkout'.to_owned()] } }
		.path_exists { return Reply{ flag: true } }
		.new_channel { return Reply{ objects: [pf_object(.sender), pf_object(.receiver)] } }
		.send_line { pf_fixture.channel << request.text.clone() }
		.receive_line {
			if pf_fixture.channel.len == 0 { return Reply{} }
			return Reply{ flag: true, strings: [pf_fixture.channel.pop_left()] }
		}
		else {}
	}
	return Reply{}
}

fn pf_process(_ &Resource, mut example Example, command &Command, _ &Object, _ &Object, options &ProcessOptions) ! {
	pf_fixture.processed++
	if example.spec.name == pf_fixture.fail_name { return error('processing failure') }
	if command.kind == .context {
		assert options.context_types.len > 0
	}
	if command.kind == .eval {
		assert options.related_context_limit or { 0 } == command.eval.related_context_limit * 3
	}
	example.state << pf_object(.project)
}

fn pf_reprocess(_ &Resource, mut examples []Example, _ &Command) ! {
	pf_fixture.reprocessed++
	for i in 0 .. examples.len { examples[i].source_json = 'updated'.to_owned() }
}

fn pf_run(id u64) ! {
	for i in 0 .. pf_fixture.jobs.len {
		if pf_fixture.jobs[i].id != id || pf_fixture.jobs[i].jobs.len == 0 { continue }
		mut job := pf_fixture.jobs[i].jobs.pop()
		defer { job.drop() }
		job.run()!
		return
	}
}

fn pf_spawn(_ &Resource, job TaskJob) !Object {
	pf_fixture.next++
	id := u64(pf_fixture.next)
	pf_fixture.live[int(id)] = 1
	pf_fixture.allocations++
	pf_fixture.kinds[int(id)] = .task
	task_resource := Resource{ id: id, context: unsafe { malloc(1) }, release: pf_task_release }
	pf_fixture.jobs << TestJob{ id: id, jobs: [job] }
	return new_object(task_resource, .task)
}

fn pf_join(_ &Resource, task &Object) ! {
	pf_run(task.resource().id)!
	for i in 0 .. pf_fixture.jobs.len {
		if pf_fixture.jobs[i].jobs.len > 0 && pf_fixture.jobs[i].jobs[0].kind == .writer {
			pf_run(pf_fixture.jobs[i].id)!
		}
	}
}

fn pf_detach(_ &Resource, task Object) {
	id := task.resource().id
	mut run_now := false
	for i in 0 .. pf_fixture.jobs.len {
		if pf_fixture.jobs[i].id == id {
			pf_fixture.jobs[i].detached = true
			run_now = pf_fixture.jobs[i].jobs.len > 0 && pf_fixture.jobs[i].jobs[0].kind == .pipeline
		}
	}
	if run_now { pf_run(id) or { panic(err.msg()) } }
}

fn pf_application(_ &Resource, _ &Object, job TaskJob) ! {
	mut holder := TestJob{ jobs: [job] }
	mut active := holder.jobs.pop()
	defer { active.drop() }
	active.run()!
}

fn pf_events(op Operation) int {
	mut count := 0
	for i in 0 .. pf_fixture.events.len { if pf_fixture.events[i].op == op { count++ } }
	return count
}

fn test_provider_aliases_formats_serialization_and_errors() {
	pf_reset()
	pf_case_provider_aliases_formats_serialization_and_errors()!
	pf_finish()
}

fn pf_case_provider_aliases_formats_serialization_and_errors() ! {
	{
		mut host := pf_host()
		defer { host.drop() }
		formats := host.formats()
		assert default_provider(formats).display(formats) == 'zeta2:ordered'
		for alias in ['sonnet', 'claude', 'v0114180editableregion'] {
			assert parse_teacher_backend(&alias)! == .sonnet45
		}
		assert TeacherBackend.gpt55.model_name() == 'gpt-5.5'
		samples := ['TEACHER:other:gpt54', 'teacher_non_batching::sonnet46:ordered',
			'teacher_jumps:gpt55', 'teacher_jumps_non_batching:gpt', 'baseten:other', 'repair']
		expected := ['teacher:gpt54:Other', 'teacher-non-batching:sonnet46:V0113_Ordered',
			'teacher-jumps:gpt55', 'teacher-jumps-non-batching:gpt54', 'baseten:other', 'repair']
		for i in 0 .. samples.len {
			text := samples[i].clone()
			provider := parse_provider(&text, formats)!
			assert provider.display(formats) == expected[i]
			encoded := serialize_provider(provider, formats)
			decoded := deserialize_provider(&encoded, formats)!
			assert decoded == provider
		}
		unknown := 'unknown'
		if _ := parse_provider(&unknown, formats) {
			assert false
		} else {
			assert err.msg().contains('Available zeta versions')
		}
		number := '123'
		if _ := deserialize_provider(&number, formats) {
			assert false
		}
	}
}

fn test_command_display_context_defaults_and_output_selection() {
	pf_reset()
	pf_case_command_display_context_defaults_and_output_selection()!
	pf_finish()
}

fn pf_case_command_display_context_defaults_and_output_selection() ! {
	{
		mut host := pf_host()
		defer { host.drop() }
		context := Command{ kind: .context, context: ContextArgs{ force: true } }
		assert context.display(&host) == 'context --type=lsp --force'
		evaluation := Command{
			kind: .eval
			eval: EvalArgs{
				context_only:          true
				context_types:         [
					'current-file'.to_owned(),
					'edit-history'.to_owned(),
				]
				related_context_limit: 7
			}
		}
		assert evaluation.display(&host) == 'eval --context-only --type=current-file,edit-history --related-context-limit=7'
		filter := evaluation.eval.context_source_filter(&host)
		assert filter.present && filter.sources == [7, 7]
		empty := EvalArgs{}
		assert !empty.context_source_filter(&host).present
		args := EpArgs{ in_place: true, inputs: ['input.jsonl'.to_owned()], output: ['ignored'.to_owned()] }
		output := args.output_path()
		assert output == ['input.jsonl']
		assert with_jsonl_tmp_extension(&output[0]) == 'input.jsonl.tmp'
	}
}

fn test_token_windows_union_find_and_diversity() {
	pf_reset()
	pf_case_token_windows_union_find_and_diversity()!
	pf_finish()
}

fn pf_case_token_windows_union_find_and_diversity() ! {
	{
		mut host := pf_host()
		defer { host.drop() }
		code := 'a   b c'
		member := 'a.foo_bar'
		assert code_token_ngrams(&host, &member, 2) == ['a\x00.', '.\x00foo_bar']
		grams := code_token_ngrams(&host, &code, 2)
		assert grams == ['a\x00b', 'b\x00c']
		blank := ' \u2003 '
		empty := code_token_ngrams(&host, &blank, 5)
		assert empty == ['']
		signatures := [[u32(1), 1, 1, 1], [u32(1), 1, 1, 2], [u32(2), 2, 2, 2]]
		members := [0, 1, 2]
		assert greedy_max_min_diverse(&host, &members, &signatures, 2) == [0, 2]
		assert greedy_max_min_diverse(&host, &members, &signatures, 0) == [0]
		mut parent := [0, 0, 1, 2]
		assert find_parent(mut parent, 3) == 0
		assert parent[3] == 1
		pf_fixture.candidates = true
		examples := [pf_example('a'.to_owned(), 'same'.to_owned()),
			pf_example('b'.to_owned(), 'same'.to_owned()),
			pf_example('c'.to_owned(), 'other'.to_owned())]
		deduped := deduplicate_examples(&host, &examples, 1)
		assert deduped.len == 1 && deduped[0].spec.name == 'a'
		assert pf_fixture.inserted == 2
	}
}

fn test_chunk_sizes_and_zero_parallelism() {
	pf_reset()
	pf_case_chunk_sizes_and_zero_parallelism()!
	pf_finish()
}

fn pf_case_chunk_sizes_and_zero_parallelism() ! {
	{
		examples := [pf_example('a'.to_owned(), 'a'.to_owned()),
			pf_example('b'.to_owned(), 'b'.to_owned()), pf_example('c'.to_owned(), 'c'.to_owned()),
			pf_example('d'.to_owned(), 'd'.to_owned()), pf_example('e'.to_owned(), 'e'.to_owned())]
		chunks := chunk_examples(clone_examples(&examples), 3)
		assert chunks.len == 3
		assert chunks[0].examples.len == 2 && chunks[1].examples.len == 2 && chunks[2].examples.len == 1
		zero := chunk_examples(clone_examples(&examples), 0)
		assert zero.len == 0
	}
}

fn test_loading_offset_limit_order_sort_and_filters() {
	pf_reset()
	pf_case_loading_offset_limit_order_sort_and_filters()!
	pf_finish()
}

fn pf_case_loading_offset_limit_order_sort_and_filters() ! {
	{
		mut host := pf_host()
		defer { host.drop() }
		http := pf_object(.http_client)
		pf_fixture.files << pf_example('file-a'.to_owned(), 'a'.to_owned())
		pf_fixture.files << pf_example('file-b'.to_owned(), 'b'.to_owned())
		args := EpArgs{
			inputs: ['captured:2'.to_owned(), 'rejected:4'.to_owned(), 'accepted:3'.to_owned(),
				'requested:5'.to_owned(), 'settled:6'.to_owned(), 'rated:7'.to_owned(),
				'rejected:1'.to_owned(), 'examples.jsonl'.to_owned()]
			offset: 3
			limit:  4
		}
		output := []string{}
		examples := load_examples(&host, &http, &args, &output)!
		assert examples.len == 4
		assert examples[0].spec.name == 'accepted'
		mut fetches := []InputKind{}
		for i in 0 .. pf_fixture.events.len {
			event := &pf_fixture.events[i]
			if event.op == .fetch_examples {
				fetches << event.kind
				assert event.offset == 1 && event.limit == 4
				if event.kind == .rejected {
					assert event.names == ['1', '4']
				}
			}
		}
		assert fetches == [InputKind.rejected, .accepted, .requested, .captured, .settled, .rated]
		assert pf_fixture.sorting == 1
	}
}

fn test_file_limit_skips_remote_and_in_place_skips_resume() {
	pf_reset()
	pf_case_file_limit_skips_remote_and_in_place_skips_resume()!
	pf_finish()
}

fn pf_case_file_limit_skips_remote_and_in_place_skips_resume() ! {
	{
		mut host := pf_host()
		defer { host.drop() }
		http := pf_object(.http_client)
		pf_fixture.files << pf_example('keep'.to_owned(), 'position'.to_owned())
		args := EpArgs{ inputs: ['file.jsonl'.to_owned(), 'captured:1'.to_owned()], limit: 1, in_place: true, name: ['keep'.to_owned()], repo: ['rep'.to_owned()], commands: [Command{ kind: .read }] }
		output := ['file.jsonl'.to_owned()]
		examples := load_examples(&host, &http, &args, &output)!
		assert examples.len == 1
		assert pf_events(.fetch_examples) == 0
		assert pf_events(.open_file) == 0
	}
}

fn test_resume_qa_keeps_only_complete_unique_input_lines() {
	pf_reset()
	pf_case_resume_qa_keeps_only_complete_unique_input_lines()!
	pf_finish()
}

fn pf_case_resume_qa_keeps_only_complete_unique_input_lines() ! {
	{
		mut host := pf_host()
		defer { host.drop() }
		input := [pf_example('a'.to_owned(), 'a'.to_owned()),
			pf_example('b'.to_owned(), 'b'.to_owned())]
		pf_fixture.lines = [ReadLine{ text: 'invalid'.to_owned() }, ReadLine{ text: 'a'.to_owned() },
			ReadLine{ text: 'a|qa'.to_owned() }, ReadLine{ text: 'a|qa'.to_owned() },
			ReadLine{ text: 'outside|qa'.to_owned() },
			ReadLine{ text: 'b|qa'.to_owned(), failed: true }]
		path := 'output.jsonl'
		command := Command{ kind: .qa }
		remaining := resume_from_output(&host, &path, &input, &command)
		assert remaining.len == 1 && remaining[0].spec.name == 'b'
		assert pf_events(.write_line) == 1 && pf_events(.flush) == 1
		for i in 0 .. pf_fixture.events.len {
			event := &pf_fixture.events[i]
			if event.op == .write_line {
				assert event.text == 'a|qa'
			}
			if event.op == .open_file && event.truncate {
				assert !event.create && !event.append
			}
		}
	}
}

fn test_resume_repair_accepts_empty_patch_and_missing_output() {
	pf_reset()
	pf_case_resume_repair_accepts_empty_patch_and_missing_output()!
	pf_finish()
}

fn pf_case_resume_repair_accepts_empty_patch_and_missing_output() ! {
	{
		mut host := pf_host()
		defer { host.drop() }
		input := [pf_example('a'.to_owned(), 'a'.to_owned())]
		pf_fixture.lines = [ReadLine{ text: 'a'.to_owned() }, ReadLine{ text: 'a|repair'.to_owned() }]
		path := 'output.jsonl'
		command := Command{ kind: .repair }
		remaining := resume_from_output(&host, &path, &input, &command)
		assert remaining.len == 0
		pf_fixture.missing_output = true
		all := resume_from_output(&host, &path, &input, &command)
		assert all.len == 1
	}
}

fn test_rewrite_markdown_jsonl_and_stdout() {
	pf_reset()
	pf_case_rewrite_markdown_jsonl_and_stdout()!
	pf_finish()
}

fn pf_case_rewrite_markdown_jsonl_and_stdout() ! {
	{
		mut host := pf_host()
		defer { host.drop() }
		examples := [pf_example('name'.to_owned(), 'code'.to_owned())]
		markdown := ['/markdown'.to_owned()]
		jsonl := ['/out.jsonl'.to_owned()]
		stdout := []string{}
		rewrite_output(&host, &examples, &markdown, true)!
		rewrite_output(&host, &examples, &jsonl, false)!
		rewrite_output(&host, &examples, &stdout, false)!
		assert pf_events(.write_text) == 1 && pf_events(.write_line) == 1 && pf_events(.flush) == 1 && pf_events(.stdout) == 1
		if _ := rewrite_output(&host, &examples, &stdout, true) {
			assert false
		}
	}
}

fn test_early_commands_and_argument_parsing() {
	pf_reset()
	pf_case_early_commands_and_argument_parsing()!
	pf_finish()
}

fn pf_case_early_commands_and_argument_parsing() ! {
	{
		mut host := pf_host()
		defer { host.drop() }
		assert main_with_host(&host) == 0 && pf_fixture.parsed == 1
		assert run_cli(&host, EpArgs{})! == 0
		assert run_cli(&host, EpArgs{ markdown: true })! == 1
		assert run_cli(&host, EpArgs{ commands: [Command{ kind: .print_zeta_formats }] })! == 0
		assert run_cli(&host, EpArgs{ commands: [Command{ kind: .clean }] })! == 0
		assert run_cli(&host, EpArgs{ commands: [Command{ kind: .synthesize, synthesize: SynthesizeArgs{ repos: ['repo'.to_owned()] } }] })! == 0
		assert run_cli(&host, EpArgs{ commands: [Command{ kind: .import_batch, import_batch: ImportBatchArgs{ batch_ids: ['batch'.to_owned()] } }] })! == 0
		pf_fixture.fail_import = true
		assert run_cli(&host, EpArgs{ commands: [Command{ kind: .import_batch, import_batch: ImportBatchArgs{ provider: .openai, batch_ids: ['bad'.to_owned()] } }] })! == 1
		for kind in [CommandKind.split_commit, .truncate_patch, .split, .filter_languages] {
			assert run_cli(&host, EpArgs{ commands: [Command{ kind: kind }], inputs: ['file'.to_owned()] })! == 0
		}
		assert pf_events(.headless_application) == 0
	}
}

fn test_pipeline_workers_writer_cleanup_and_batch_wait() {
	pf_reset()
	pf_case_pipeline_workers_writer_cleanup_and_batch_wait()!
	pf_finish()
}

fn pf_case_pipeline_workers_writer_cleanup_and_batch_wait() ! {
	{
		mut host := pf_host()
		defer { host.drop() }
		pf_fixture.missing_output = true
		pf_fixture.files = [pf_example('a'.to_owned(), 'a'.to_owned()),
			pf_example('b'.to_owned(), 'b'.to_owned())]
		args := EpArgs{ max_parallelism: 3, inputs: ['data.jsonl'.to_owned()], in_place: true, commands: [Command{ kind: .predict, predict: PredictArgs{ wait: true } }] }
		assert run_cli(&host, args)! == 0
		assert pf_fixture.processed == 2 && pf_fixture.reprocessed == 1
		assert pf_events(.sync_batches) == 2 && pf_events(.wait_batches) == 1
		assert pf_events(.shutdown_language_servers) == 2 && pf_events(.remove_project) == 2
		assert pf_events(.write_line) == 4 && pf_events(.rename_file) == 1 && pf_events(.quit) == 1
		for i in 0 .. pf_fixture.events.len {
			event := &pf_fixture.events[i]
			if event.op == .rename_file {
				assert event.path == 'data.jsonl.tmp' && event.other_path == 'data.jsonl'
			}
		}
	}
}

fn test_pipeline_eval_context_only_report_and_skipped_failures() {
	pf_reset()
	pf_case_pipeline_eval_context_only_report_and_skipped_failures()!
	pf_finish()
}

fn pf_case_pipeline_eval_context_only_report_and_skipped_failures() ! {
	{
		mut host := pf_host()
		defer { host.drop() }
		pf_fixture.files = [pf_example('a'.to_owned(), 'a'.to_owned()),
			pf_example('b'.to_owned(), 'b'.to_owned())]
		pf_fixture.fail_name = 'b'.to_owned()
		args := EpArgs{ max_parallelism: 2, group_by_repo: true, failed: .skip_no_files, commands: [Command{ kind: .eval, eval: EvalArgs{ context_only: true, related_context_limit: 5, summary_json: ['/summary'.to_owned()] } }] }
		assert run_cli(&host, args)! == 0
		assert pf_fixture.grouping == 1
		assert pf_events(.sync_batches) == 0 && pf_events(.stdout) == 0
		assert pf_events(.eval_report) == 1 && pf_events(.eval_summary) == 1
		assert pf_events(.progress_failed) == 1 && pf_events(.log_error) == 1
		assert pf_events(.write_text) == 0
	}
}

fn test_failed_example_artifacts_and_canceled_task_owners() {
	pf_reset()
	pf_case_failed_example_artifacts_and_canceled_task_owners()!
	pf_finish()
}

fn pf_case_failed_example_artifacts_and_canceled_task_owners() ! {
	{
		mut host := pf_host()
		defer { host.drop() }
		app := pf_object(.app_state)
		example := pf_example('broken'.to_owned(), 'code'.to_owned())
		command := Command{ kind: .context }
		args := EpArgs{ failed: .skip }
		message := 'failure'
		handle_error(&host, &message, &args, &command, &app, false, &example)!
		assert pf_events(.write_text) == 2 && pf_events(.write_line) == 1
		assert pf_events(.log_error) == 1
		config := new_run(EpArgs{}, Command{ kind: .read }, []string{})
		queue := new_queue([]ExampleBatch{})
		b := host.native_backend()
		mut task := b.api.spawn(&b.resource, TaskJob{ kind: .worker, host: host.clone(), config: config.clone(), queues: [queue.clone()], objects: [app.clone()] })!
		assert app.strong_count() == 2
		task.drop()
		assert app.strong_count() == 1
	}
}
