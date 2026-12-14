// SPDX-License-Identifier: GPL-3.0-or-later
module predictioncli

pub enum FailedHandling {
	keep
	skip
	skip_no_files
}

pub enum TeacherBackend {
	sonnet46
	sonnet45
	gpt52
	gpt54
	gpt55
}

pub enum ProviderKind {
	mercury
	zeta1
	zeta2
	baseten
	teacher
	teacher_jumps
	teacher_non_batching
	teacher_jumps_non_batching
	repair
}

pub enum CommandKind {
	read
	load_project
	context
	format_prompt
	predict
	parse_output
	score
	distill
	eval
	synthesize
	clean
	split_commit
	truncate_patch
	split
	filter_languages
	import_batch
	qa
	repair
	print_zeta_formats
}

pub enum BatchProvider {
	anthropic
	openai
}

pub enum InputKind {
	captured
	rejected
	accepted
	requested
	settled
	rated
	file
}

pub enum ObjectKind {
	background_executor
	prediction_store
	backend
	http_client
	application
	app_state
	project
	file
	task
	provider_client
	hasher
	minhash_index
	progress
	sender
	receiver
}

pub struct ZetaFormat implements Copy {
pub:
	id int
}

pub struct PredictionProvider implements Copy {
pub:
	kind    ProviderKind   = .zeta2
	backend TeacherBackend = .sonnet45
	format  ZetaFormat
}

pub struct CaptureVersion implements Copy {
pub:
	major int
	minor int
	patch int
}

pub const min_capture_version = CaptureVersion{ major: 0, minor: 224, patch: 1 }

pub struct MinhashParams implements Copy {
pub:
	bands int
	width int
}

pub struct TeacherArgs implements Copy {
pub:
	backend TeacherBackend
	format  ZetaFormat
}

pub struct ContextArgs implements Owned {
pub:
	types []string
	force bool
}

pub fn (a &ContextArgs) context_types() []string {
	if a.types.len == 0 { return ['lsp'] }
	return clone_strings(&a.types)
}

fn (a &ContextArgs) clone() ContextArgs {
	return ContextArgs{ types: clone_strings(&a.types), force: a.force }
}

pub struct FormatPromptArgs implements Copy {
pub:
	provider             PredictionProvider
	related_files_budget int
}

pub struct PredictArgs implements Copy {
pub:
	provider    ?PredictionProvider
	repetitions int = 1
	cache_only  bool
	wait        bool
}

pub struct EvalArgs implements Owned {
pub:
	predict               PredictArgs
	context_only          bool
	context_types         []string
	related_context_limit int
	summary_json          []string
	verbose               bool
}

fn (a &EvalArgs) clone() EvalArgs {
	return EvalArgs{ predict: a.predict, context_only: a.context_only, context_types: clone_strings(&a.context_types), related_context_limit: a.related_context_limit, summary_json: clone_strings(&a.summary_json), verbose: a.verbose }
}

pub struct ContextFilter implements Owned {
pub:
	present bool
	sources []int
}

pub fn (a &EvalArgs) context_source_filter(host &Host) ContextFilter {
	if a.context_types.len == 0 { return ContextFilter{} }
	return ContextFilter{ present: true, sources: host.context_sources(&a.context_types) }
}

pub struct SynthesizeArgs implements Owned {
pub:
	repos       []string
	count       int = 5
	max_commits int = 100
	fresh       bool
}

fn (a &SynthesizeArgs) clone() SynthesizeArgs {
	return SynthesizeArgs{ repos: clone_strings(&a.repos), count: a.count, max_commits: a.max_commits, fresh: a.fresh }
}

pub struct ImportBatchArgs implements Owned {
pub:
	batch_ids []string
	provider  BatchProvider
}

fn (a &ImportBatchArgs) clone() ImportBatchArgs {
	return ImportBatchArgs{ batch_ids: clone_strings(&a.batch_ids), provider: a.provider }
}

// Imported argument structs are retained losslessly by the parser adapter.
pub struct ImportedArgs implements Owned {
pub:
	json                 string
	wait                 bool
	confidence_threshold f64
}

fn (a &ImportedArgs) clone() ImportedArgs {
	return ImportedArgs{ json: a.json.clone(), wait: a.wait, confidence_threshold: a.confidence_threshold }
}

pub struct Command implements Owned {
pub:
	kind         CommandKind
	context      ContextArgs
	prompt       FormatPromptArgs
	predict      PredictArgs
	eval         EvalArgs
	synthesize   SynthesizeArgs
	import_batch ImportBatchArgs
	imported     ImportedArgs
}

pub fn (c &Command) clone() Command {
	return Command{ kind: c.kind, context: c.context.clone(), prompt: c.prompt, predict: c.predict, eval: c.eval.clone(), synthesize: c.synthesize.clone(), import_batch: c.import_batch.clone(), imported: c.imported.clone() }
}

pub struct EpArgs implements Owned {
pub:
	printenv        bool
	max_parallelism int = 10
	group_by_repo   bool
	limit           ?int
	offset          ?int
	name            []string
	repo            []string
	max_duplicates  ?int
	commands        []Command
	inputs          []string
	output          []string
	in_place        bool
	failfast        bool
	failed          FailedHandling
	markdown        bool
}

pub fn (a &EpArgs) clone() EpArgs {
	mut commands := []Command{}
	for i in 0 .. a.commands.len { commands << a.commands[i].clone() }
	return EpArgs{
		printenv:        a.printenv
		max_parallelism: a.max_parallelism
		group_by_repo:   a.group_by_repo
		limit:           a.limit
		offset:          a.offset
		name:            clone_strings(&a.name)
		repo:            clone_strings(&a.repo)
		max_duplicates:  a.max_duplicates
		commands:        commands
		inputs:          clone_strings(&a.inputs)
		output:          clone_strings(&a.output)
		in_place:        a.in_place
		failfast:        a.failfast
		failed:          a.failed
		markdown:        a.markdown
	}
}

pub fn (a &EpArgs) output_path() []string {
	if a.in_place {
		if a.inputs.len != 1 { panic('--in-place requires exactly one input file') }
		return [a.inputs[0].clone()]
	}
	return clone_strings(&a.output)
}

pub struct ExampleSpec implements Owned {
pub:
	name            string
	repository_url  string
	revision        string
	cursor_position string
	cursor_path     string
	source_json     string
}

pub fn (s &ExampleSpec) clone() ExampleSpec {
	return ExampleSpec{ name: s.name.clone(), repository_url: s.repository_url.clone(), revision: s.revision.clone(), cursor_position: s.cursor_position.clone(), cursor_path: s.cursor_path.clone(), source_json: s.source_json.clone() }
}

pub struct Prediction implements Owned {
pub:
	provider     PredictionProvider
	actual_patch []string
}

fn (p &Prediction) clone() Prediction {
	return Prediction{ provider: p.provider, actual_patch: clone_strings(&p.actual_patch) }
}

pub struct QaEntry implements Copy {
pub:
	present    bool
	confidence ?f64
}

pub struct Example implements Owned {
pub mut:
	spec        ExampleSpec
	predictions []Prediction
	qa          []QaEntry
	state       []Object
	source_json string
}

pub fn (e &Example) clone() Example {
	mut predictions := []Prediction{}
	for i in 0 .. e.predictions.len { predictions << e.predictions[i].clone() }
	mut states := []Object{}
	for i in 0 .. e.state.len { states << e.state[i].clone() }
	return Example{ spec: e.spec.clone(), predictions: predictions, qa: e.qa.clone(), state: states, source_json: e.source_json.clone() }
}

pub struct ExampleBatch implements Owned {
pub mut:
	examples []Example
}

pub struct InputStamp implements Owned {
pub:
	timestamp string
	explicit  bool
	rating    ?int
}

fn (s &InputStamp) clone() InputStamp {
	return InputStamp{ timestamp: s.timestamp.clone(), explicit: s.explicit, rating: s.rating }
}

pub struct ReadLine implements Owned {
pub:
	text   string
	failed bool
}

pub struct Constants implements Owned {
pub:
	data_dir                     string
	cache_db                     string
	run_dir                      string
	failed_examples_dir          string
	eval_related_context_limit   int
	teacher_related_files_budget int
}

fn (c &Constants) clone() Constants {
	return Constants{ data_dir: c.data_dir.clone(), cache_db: c.cache_db.clone(), run_dir: c.run_dir.clone(), failed_examples_dir: c.failed_examples_dir.clone(), eval_related_context_limit: c.eval_related_context_limit, teacher_related_files_budget: c.teacher_related_files_budget }
}

fn clone_strings(values &[]string) []string {
	mut result := []string{cap: values.len}
	for i in 0 .. values.len { result << values[i].clone() }
	return result
}

fn clone_examples(values &[]Example) []Example {
	mut result := []Example{cap: values.len}
	for i in 0 .. values.len { result << values[i].clone() }
	return result
}

fn join_text(values &[]string, separator string) string {
	mut text := ''
	for i in 0 .. values.len {
		if i > 0 { text += separator }
		text += values[i]
	}
	return text
}
