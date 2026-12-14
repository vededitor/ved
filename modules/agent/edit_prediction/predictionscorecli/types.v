module predictionscorecli

import modules.agent.edit_prediction.predictionmetrics

pub const eval_related_context_tokens_limit = 4000
pub const teacher_cursor_marker = '<|user_cursor|>'

pub struct ContextOptions implements IClone {
pub:
	byte_limit    ?int
	source_filter ?[]string
}

// Typed boundaries for the sibling example, prediction, prompt and metric modules.
pub struct PatchCursor implements IClone {
pub:
	patch         string
	cursor_offset ?int
}

pub struct PreparedPatch implements IClone {
pub:
	patch         string
	text          string
	cursor_offset ?int
}

pub struct Excerpt implements IClone {
pub:
	path      string
	start_row u32
	end_row   u32
	content   string
}

pub struct RelatedExcerpt implements IClone {
pub:
	start_row      u32
	end_row        u32
	text           string
	context_source string
}

pub struct RelatedFile implements IClone {
pub:
	path                string
	max_row             u32
	excerpts            []RelatedExcerpt
	in_open_source_repo bool
}

pub struct PromptInputs implements IClone {
pub:
	cursor_excerpt    string
	cursor_path       string
	excerpt_start_row ?u32
	related_files     ?[]RelatedFile
	events            []string
}

pub enum ProviderKind {
	other
	teacher
	teacher_non_batching
}

pub struct Prompt implements IClone {
pub:
	provider ProviderKind
	input    string
}

pub struct PredictionCursor implements Copy {
pub:
	row                    u32
	editable_region_offset int
}

pub struct Prediction implements IClone {
pub:
	actual_patch       ?string
	actual_cursor      ?PredictionCursor
	actual_output      string
	provider           string
	cumulative_logprob ?f64
	avg_logprob        ?f64
}

pub struct Spec implements IClone {
pub:
	name        string
	cursor_path string
	expected    []PatchCursor
}

pub struct Example implements IClone {
pub:
	spec          Spec
	prompt_inputs ?PromptInputs
	prompt        ?Prompt
pub mut:
	predictions []Prediction
	score       []predictionmetrics.PredictionScore
	qa          []?predictionmetrics.QaSummaryData
}

pub struct PredictArgs implements IClone {
pub:
	provider ?string
}

pub struct ScoringInput implements IClone {
pub:
	original_text      string
	expected_patches   []PreparedPatch
	actual_patch       ?string
	actual_cursor      ?PredictionCursor
	edit_history       []string
	excerpt_start_row  ?u32
	cursor_path        string
	cumulative_logprob ?f64
	avg_logprob        ?f64
	context            []Excerpt
}

pub struct ScoringServices implements IClone {
pub:
	run_prediction          fn (mut Example, &PredictArgs) !                                  = missing_prediction
	extract_editable_region fn (&string) !string                                              = missing_editable_region
	prepare_expected        fn (&[]PatchCursor, &string, ?string) ![]PreparedPatch            = missing_expected
	parse_prediction        fn (&Example, &string, &string) !string                           = missing_parse
	score_prediction        fn (&ScoringInput) predictionmetrics.PredictionScore              = missing_score
	coverage                fn (&string, &[]Excerpt) predictionmetrics.LineFileClassification = missing_coverage
	limit_context           fn (&[]RelatedFile, int) []RelatedFile = missing_context_limit
	progress                fn (&string) = ignore_progress
}

fn missing_prediction(mut _ Example, _ &PredictArgs) ! {
	return error('missing predict::run_prediction adapter')
}

fn missing_editable_region(_ &string) !string {
	return error('missing TeacherPrompt::extract_editable_region adapter')
}

fn missing_expected(_ &[]PatchCursor, _ &string, _ ?string) ![]PreparedPatch {
	return error('missing metrics::prepare_expected_patches adapter')
}

fn missing_parse(_ &Example, _ &string, _ &string) !string {
	return error('missing parse_prediction_output adapter')
}

fn missing_score(_ &ScoringInput) predictionmetrics.PredictionScore {
	panic('missing metrics::score_prediction adapter')
}

fn missing_coverage(_ &string, _ &[]Excerpt) predictionmetrics.LineFileClassification {
	panic('missing metrics::editable_context_coverage adapter')
}

fn missing_context_limit(_ &[]RelatedFile, _ int) []RelatedFile {
	panic('missing edit_prediction_context::limit_retrieved_context_to_bytes adapter')
}

fn ignore_progress(_ &string) {}
