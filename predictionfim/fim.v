// SPDX-License-Identifier: GPL-3.0-or-later
module predictionfim

import sync.arc

pub const fim_context_tokens = 512

pub enum PromptFormat { zeta2 zeta2_1 sweep code_llama star_coder deepseek_coder qwen code_gemma codestral glm }
pub enum Provider { ollama open_ai_compatible_api unsupported }
pub struct Range { pub: start int end int }
pub struct Point { pub: row int column int }
pub struct PointRange { pub: start Point end Point }
pub struct Anchor { pub: offset int after bool }
pub struct AnchorRange { pub: start Anchor end Anchor }
pub struct Buffer { pub: id u64 }
pub struct BufferSnapshot implements IClone { pub: text string file_path ?string }
pub struct Event implements IClone { pub: description string }
pub struct Trigger implements IClone { pub: name string }
pub struct HttpClient { pub: id u64 }
pub struct ServerSettings implements IClone { pub: api_url string model string max_output_tokens u64 }
pub struct Settings { pub: provider Provider ollama ?ServerSettings open_ai_compatible_api ?ServerSettings }
pub struct ModelInput { pub: buffer arc.Arc[Buffer] snapshot BufferSnapshot position Anchor events []Event trigger Trigger }
pub struct CursorExcerpt { pub: point_range PointRange offset_range Range cursor_offset_in_excerpt int }
pub struct RelatedFile { pub: path string }
pub struct Diagnostic { pub: message string }

pub struct PromptInput {
pub:
	events []Event
	related_files ?[]RelatedFile
	active_buffer_diagnostics []Diagnostic
	cursor_offset_in_excerpt int
	cursor_path arc.Arc[string]
	excerpt_start_row ?int
	cursor_excerpt arc.Arc[string]
	excerpt_ranges []Range
	syntax_ranges ?[]Range
	in_open_source_repo bool
	can_collect_data bool
	repo_url ?string
}

pub struct Edit { pub: range AnchorRange text arc.Arc[string] }
pub struct Response { pub: text string request_id string }
pub struct PredictionResult { pub: request_id string buffer arc.Arc[Buffer] snapshot BufferSnapshot edits []Edit editable_range AnchorRange inputs PromptInput trigger Trigger elapsed_ns i64 }

// UI2/editor, language snapshot, zeta prompt and HTTP boundaries. The host owns
// scheduling and dispatches task.run on its background worker, then installs the
// result through finish_prediction on its UI2 application thread.
pub interface Ui2PredictionHost {
	settings() Settings
	http_client() arc.Arc[HttpClient]
	now_ns() i64
	position_to_point(position Anchor, snapshot &BufferSnapshot) Point
	point_to_offset(point Point, snapshot &BufferSnapshot) int
	compute_cursor_excerpt(snapshot &BufferSnapshot, cursor_offset int) CursorExcerpt
	text_for_range(snapshot &BufferSnapshot, range PointRange) string
	compute_syntax_ranges(snapshot &BufferSnapshot, cursor_offset int, excerpt &Range) []Range
	compute_editable_and_context_ranges(text &string, cursor_offset int, syntax &[]Range, context_tokens int, suffix_tokens int) (Range, Range)
	anchor_after(snapshot &BufferSnapshot, offset int) Anchor
	anchor_range_inside(snapshot &BufferSnapshot, range Range) AnchorRange
mut:
	load_api_key(provider Provider) ?string
	send_custom_server_request(provider Provider, settings &ServerSettings, prompt string, max_tokens u64, stop_tokens []string, api_key ?string, client &arc.Arc[HttpClient]) !Response
	debug(message &string)
	finish_prediction(result PredictionResult) !PredictionResult
}

pub struct PredictionTask {
	input ModelInput
	format PromptFormat
	provider Provider
	settings ?ServerSettings
	api_key ?string
	client arc.Arc[HttpClient]
	cursor_point Point
	request_start i64
	ready_error ?string
}

pub fn request_prediction(input ModelInput, format PromptFormat, mut host Ui2PredictionHost) PredictionTask {
	settings := host.settings()
	provider := settings.provider
	client := host.http_client()
	point := host.position_to_point(input.position, &input.snapshot)
	started := host.now_ns()
	mut server := ?ServerSettings(none)
	match provider {
		.ollama { if value := settings.ollama { server = value.clone() } }
		.open_ai_compatible_api { if value := settings.open_ai_compatible_api { server = value.clone() } }
		.unsupported {}
	}
	if server == none {
		return PredictionTask{input: input, format: format, provider: provider, client: client, cursor_point: point, request_start: started, ready_error: 'Unsupported edit prediction provider for FIM'}
	}
	api_key := host.load_api_key(provider)
	return PredictionTask{input: input, format: format, provider: provider, settings: server, api_key: api_key, client: client, cursor_point: point, request_start: started}
}

// By-value receiver consumes the task and all captured Rust async-move inputs.
pub fn (task PredictionTask) run(mut host Ui2PredictionHost) !PredictionResult {
	if message := task.ready_error { return error(message) }
	output := task.run_background(mut host) or { return error('fim edit prediction failed: ${err}') }
	return host.finish_prediction(output)!
}

// Rust str slices require both endpoints to fall on UTF-8 character boundaries.
fn is_text_boundary(text &string, offset int) bool {
	return offset >= 0 && (offset == text.len || (offset < text.len && (*text)[offset] & 0xc0 != 0x80))
}

fn (task PredictionTask) run_background(mut host Ui2PredictionHost) !PredictionResult {
	settings := task.settings or { return error('Unsupported edit prediction provider for FIM') }
	snapshot := &task.input.snapshot
	full_path := arc.new((snapshot.file_path or { 'untitled' }).clone())
	cursor_offset := host.point_to_offset(task.cursor_point, snapshot)
	excerpt := host.compute_cursor_excerpt(snapshot, cursor_offset)
	cursor_excerpt := arc.new(host.text_for_range(snapshot, excerpt.point_range))
	syntax := host.compute_syntax_ranges(snapshot, cursor_offset, &excerpt.offset_range)
	editable, _ := host.compute_editable_and_context_ranges(cursor_excerpt.get(), excerpt.cursor_offset_in_excerpt, &syntax, fim_context_tokens, 0)
	inputs := PromptInput{
		events: task.input.events
		related_files: []RelatedFile{}
		active_buffer_diagnostics: []Diagnostic{}
		cursor_offset_in_excerpt: cursor_offset - excerpt.offset_range.start
		cursor_path: full_path.clone()
		excerpt_start_row: excerpt.point_range.start.row
		cursor_excerpt: cursor_excerpt
	}
	excerpt_text := inputs.cursor_excerpt.get()
	if editable.start < 0 || editable.end < editable.start || editable.end > excerpt_text.len { return error('editable range lies outside cursor excerpt') }
	if !is_text_boundary(excerpt_text, editable.start) || !is_text_boundary(excerpt_text, editable.end)
		|| !is_text_boundary(excerpt_text, excerpt.cursor_offset_in_excerpt) {
		return error('editable range or cursor is not on a UTF-8 boundary')
	}
	editable_text := excerpt_text[editable.start..editable.end]
	cursor_in_editable := if excerpt.cursor_offset_in_excerpt > editable.start { excerpt.cursor_offset_in_excerpt - editable.start } else { 0 }
	if cursor_in_editable > editable_text.len { return error('cursor lies outside editable range') }
	prefix := editable_text[..cursor_in_editable]
	suffix := editable_text[cursor_in_editable..]
	prompt := format_fim_prompt(task.format, &prefix, &suffix)
	stops := fim_stop_tokens(task.format)
	response := host.send_custom_server_request(task.provider, &settings, prompt, settings.max_output_tokens, stops, task.api_key, &task.client)!
	received_at := host.now_ns()
	message := 'fim: completion received (${f64(received_at - task.request_start) / 1e9:.2f}s)'
	host.debug(&message)
	completion := arc.new(clean_fim_completion(&response.text))
	mut edits := []Edit{}
	if completion.get().len > 0 {
		current_offset := host.point_to_offset(task.cursor_point, snapshot)
		anchor := host.anchor_after(snapshot, current_offset)
		edits << Edit{range: AnchorRange{start: anchor, end: anchor}, text: completion}
	}
	editable_anchors := host.anchor_range_inside(snapshot, Range{start: excerpt.offset_range.start + editable.start, end: excerpt.offset_range.start + editable.end})
	return PredictionResult{request_id: response.request_id, buffer: task.input.buffer, snapshot: task.input.snapshot, edits: edits, editable_range: editable_anchors, inputs: inputs, trigger: task.input.trigger, elapsed_ns: host.now_ns() - task.request_start}
}

// Infers the FIM prompt format from an Ollama/OpenAI-compatible model name.
// Returns none if the model isn't a known FIM-capable model.
pub fn infer_prompt_format(model &string) ?PromptFormat {
	base := model.all_before(':')
	return match base {
		'zeta2' { .zeta2 }
		'zeta2.1' { .zeta2_1 }
		'codellama', 'code-llama' { .code_llama }
		'starcoder', 'starcoder2', 'starcoderbase' { .star_coder }
		'deepseek-coder', 'deepseek-coder-v2' { .deepseek_coder }
		'qwen2.5-coder', 'qwen-coder', 'qwen' { .qwen }
		'codegemma' { .code_gemma }
		'codestral', 'mistral' { .codestral }
		'glm', 'glm-4', 'glm-4.5' { .glm }
		else { if base.to_lower_ascii().contains('sweep-next-edit') { PromptFormat.sweep } else { none } }
	}
}

pub fn format_fim_prompt(format PromptFormat, prefix &string, suffix &string) string {
	return match format {
		.code_llama { '<PRE> ${*prefix} <SUF>${*suffix} <MID>' }
		.star_coder { '<fim_prefix>${*prefix}<fim_suffix>${*suffix}<fim_middle>' }
		.deepseek_coder { '<｜fim▁begin｜>${*prefix}<｜fim▁hole｜>${*suffix}<｜fim▁end｜>' }
		.qwen, .code_gemma { '<|fim_prefix|>${*prefix}<|fim_suffix|>${*suffix}<|fim_middle|>' }
		.codestral { '[SUFFIX]${*suffix}[PREFIX]${*prefix}' }
		.glm { '<|code_prefix|>${*prefix}<|code_suffix|>${*suffix}<|code_middle|>' }
		else { '<fim_prefix>${*prefix}<fim_suffix>${*suffix}<fim_middle>' }
	}
}

// OpenAI-compatible servers such as vLLM reject requests with more than 4 stop
// sequences, so each format may only list up to 4 tokens.
pub fn fim_stop_tokens(format PromptFormat) []string {
	return match format {
		.code_llama { ['<PRE>', '<SUF>', '<MID>'] }
		.deepseek_coder { ['<｜fim▁begin｜>', '<｜fim▁hole｜>', '<｜fim▁end｜>'] }
		.qwen { ['<|endoftext|>', '<|fim_prefix|>', '<|fim_middle|>', '<|fim_suffix|>'] }
		.code_gemma { ['<|file_separator|>', '<|fim_prefix|>', '<|fim_middle|>', '<|fim_suffix|>'] }
		.codestral { ['[PREFIX]', '[SUFFIX]'] }
		.glm { ['<|endoftext|>', '<|code_prefix|>', '<|code_suffix|>', '<|code_middle|>'] }
		else { ['<|endoftext|>', '<fim_prefix>', '<fim_middle>', '<fim_suffix>'] }
	}
}

pub fn clean_fim_completion(response &string) string {
	mut result := response.clone()
	end_tokens := ['<|endoftext|>', '<|file_separator|>', '<|fim_pad|>', '<|fim_prefix|>', '<|fim_middle|>', '<|fim_suffix|>', '<fim_prefix>', '<fim_middle>', '<fim_suffix>', '<PRE>', '<SUF>', '<MID>', '[PREFIX]', '[SUFFIX]']
	for token in end_tokens {
		if position := result.index(token) { result = result[..position] }
	}
	return result
}
