module codestralclient

import sync.arc

pub const codestral_api_url_default = 'https://codestral.mistral.ai'
pub const codestral_api_key_env_var = 'CODESTRAL_API_KEY'

pub struct NativeResource implements Drop {
pub:
	id u64
	release fn (u64) = empty_release
}
fn empty_release(_ u64) {}
pub fn (mut resource NativeResource) drop() { resource.release(resource.id) }
pub struct HttpClient { pub: resource NativeResource }
pub struct ApiKeyState { pub: resource NativeResource url string env_var string }
pub struct Buffer { pub: resource NativeResource }
pub struct BufferSnapshot implements IClone { pub: text string revision u64 native_id u64 }
pub struct Anchor { pub: id u64 }
pub struct Edit { pub: start Anchor end Anchor text arc.Arc[string] }
pub fn (edit &Edit) clone() Edit { return Edit{start: edit.start, end: edit.end, text: edit.text.clone()} }
pub struct Edits { pub: values []Edit }
pub struct EditPreview { pub: resource arc.Arc[NativeResource] }
pub fn (preview &EditPreview) clone() EditPreview { return EditPreview{resource: preview.resource.clone()} }
pub struct CurrentCompletion { pub: snapshot BufferSnapshot edits arc.Arc[Edits] edit_preview EditPreview }

pub fn (completion &CurrentCompletion) clone() CurrentCompletion { return CurrentCompletion{snapshot:completion.snapshot.clone(),edits:completion.edits.clone(),edit_preview:completion.edit_preview.clone()} }

pub struct Settings { pub: api_url ?string model ?string max_tokens ?u32 }
pub struct App {
pub mut:
	settings Settings
mut:
	global []arc.Arc[ApiKeyState]
}

pub struct CodestralRequest {
pub:
	model string @[required]
	prompt string @[required]
	suffix ?string
	max_tokens ?u32
	temperature ?f32
	top_p ?f32
	stream ?bool
	stop ?[]string
	random_seed ?u32
	min_tokens ?u32
}
pub struct CodestralResponse {
pub:
	id string @[required]
	object string @[required]
	model string @[required]
	usage Usage @[required]
	created u64 @[required]
	choices []Choice @[required]
}
pub struct Usage { pub: prompt_tokens u32 @[required] completion_tokens u32 @[required] total_tokens u32 @[required] }
pub struct Choice { pub: index u32 @[required] message Message @[required] finish_reason string @[required] }
pub struct Message { pub: content string @[required] role string @[required] }
pub struct HttpRequest { pub: method string url string headers map[string]string body string }
pub struct ResponseHead { pub: status u16 status_display string body_handle u64 }
pub struct CursorContext { pub: excerpt string cursor_offset_in_excerpt u64 context_start u64 context_end u64 }
pub struct LocalPrediction { pub: edits []Edit edit_preview EditPreview }

pub interface Host {
mut:
	create_key_state(url string, env_var string) arc.Arc[ApiKeyState]
	key(state &ApiKeyState, url string) ?arc.Arc[string]
	load_cached(state arc.Arc[ApiKeyState], url string) !
	post(client &HttpClient, request HttpRequest) !ResponseHead
	read_text(response ResponseHead) !string
	now_seconds() f64
	log(level string, message string)
	snapshot(buffer &Buffer) BufferSnapshot
	interpolate(old_snapshot &BufferSnapshot, new_snapshot &BufferSnapshot, edits &Edits) ?[]Edit
	cursor_context(snapshot &BufferSnapshot, cursor Anchor, max_editable u64, max_context u64) !CursorContext
	timer(duration_ns u64)
	preview(buffer &Buffer, edits arc.Arc[Edits]) !EditPreview
}

pub struct MissingHost {}
pub fn (mut _ MissingHost) create_key_state(_ string, _ string) arc.Arc[ApiKeyState] { panic('missing GPUI ApiKeyState factory') }
pub fn (mut _ MissingHost) key(_ &ApiKeyState, _ string) ?arc.Arc[string] { panic('missing ApiKeyState.key') }
pub fn (mut _ MissingHost) load_cached(_ arc.Arc[ApiKeyState], _ string) ! { return error('missing credentials provider') }
pub fn (mut _ MissingHost) post(_ &HttpClient, _ HttpRequest) !ResponseHead { return error('missing HttpClient.send') }
pub fn (mut _ MissingHost) read_text(_ ResponseHead) !string { return error('missing UTF-8 AsyncReadExt.read_to_string') }
pub fn (mut _ MissingHost) now_seconds() f64 { panic('missing monotonic clock') }
pub fn (mut _ MissingHost) log(level string, message string) { eprintln('[codestral ${level}] ${message}') }
pub fn (mut _ MissingHost) snapshot(_ &Buffer) BufferSnapshot { panic('missing Buffer.snapshot') }
pub fn (mut _ MissingHost) interpolate(_ &BufferSnapshot, _ &BufferSnapshot, _ &Edits) ?[]Edit { panic('missing edit_prediction_types.interpolate_edits') }
pub fn (mut _ MissingHost) cursor_context(_ &BufferSnapshot, _ Anchor, _ u64, _ u64) !CursorContext { return error('missing cursor_excerpt and zeta_prompt context adapters') }
pub fn (mut _ MissingHost) timer(_ u64) { panic('missing GPUI background timer') }
pub fn (mut _ MissingHost) preview(_ &Buffer, _ arc.Arc[Edits]) !EditPreview { return error('missing Buffer.preview_edits') }
